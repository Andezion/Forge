import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../models/exercise.dart';
import '../models/strength_rank.dart';
import '../services/data_manager.dart';
import '../services/profile_service.dart';
import '../services/rank_service.dart';
import '../services/settings_service.dart';
import '../services/world_records_service.dart';
import '../services/groq_service.dart';
import '../utils/strength_coefficients.dart';
import '../utils/units.dart';
import '../widgets/rank_badge_widget.dart';

class PersonalRecordsScreen extends StatefulWidget {
  const PersonalRecordsScreen({super.key});

  @override
  State<PersonalRecordsScreen> createState() => _PersonalRecordsScreenState();
}

class _PersonalRecordsScreenState extends State<PersonalRecordsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Exercise? _selectedExercise;
  String _selectedFederation = 'IPF';

  final _worldRecordsService = WorldRecordsService();
  late final GroqService _groqService = GroqService(
      apiKey: Provider.of<SettingsService>(context, listen: false).groqApiKey);

  final Map<String, String?> _exerciseMatches = {};
  final Map<String, double?> _worldRecordWeights = {};
  bool _loadingRanks = false;

  final List<String> _federations = ['IPF', 'WRPF', 'GPA', 'WPC', 'IPA'];

  AppLocalizations get _l10n => AppLocalizations.of(context)!;
  Units get _units => Units.of(context, listen: false);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRankData());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRankData() async {
    if (_loadingRanks) return;
    setState(() => _loadingRanks = true);

    final dataManager = Provider.of<DataManager>(context, listen: false);
    final profile = Provider.of<ProfileService>(context, listen: false);
    final records = _getPersonalRecords(dataManager);
    final gender = profile.gender ?? 'male';
    final weightClass = _getWeightClass(profile.weightKg ?? 75.0);

    String? aiError;
    for (final entry in records.entries) {
      final exercise = _getExerciseById(entry.key, dataManager);
      if (exercise == null) continue;

      final match = await _groqService.matchExerciseToRecord(
          exercise.id, exercise.name);
      _exerciseMatches[exercise.id] = match;
      if (match == null && _groqService.lastError != null) {
        aiError = _groqService.lastError;
      }

      if (match != null) {
        final wr = await _worldRecordsService.getRecord(
          exercise: match,
          weightClass: weightClass,
          gender: gender,
          equipped: false,
        );
        _worldRecordWeights[exercise.id] = wr?.weight;
      }
    }

    if (mounted) setState(() => _loadingRanks = false);
    if (aiError != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_l10n.worldRecordMatchingUnavailable(aiError)),
          backgroundColor: AppColors.warning,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataManager = Provider.of<DataManager>(context);
    final profile = Provider.of<ProfileService>(context);
    Units.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        title: Text(
          _l10n.personalRecords,
          style: AppTextStyles.h4.copyWith(color: AppColors.textOnPrimary),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.textOnPrimary,
          unselectedLabelColor: AppColors.textOnPrimary.withValues(alpha: 0.7),
          indicatorColor: AppColors.textOnPrimary,
          tabs: [
            Tab(text: _l10n.myRecords),
            Tab(text: _l10n.worldRecords),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMyRecordsTab(dataManager),
          _buildWorldRecordsTab(profile),
        ],
      ),
    );
  }

  Widget _buildMyRecordsTab(DataManager dataManager) {
    final records = _getPersonalRecords(dataManager);
    final profile = Provider.of<ProfileService>(context, listen: false);
    final userWeight = profile.weightKg ?? 75.0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildExerciseSelector(dataManager),
          const SizedBox(height: 24),
          if (_selectedExercise != null) ...[
            _buildRecordCard(records[_selectedExercise!.id], _selectedExercise!),
            const SizedBox(height: 16),
            _buildRankCard(_selectedExercise!),
            const SizedBox(height: 16),
            _buildStrengthCoefficientCard(
                records[_selectedExercise!.id], userWeight),
            const SizedBox(height: 16),
            _buildRecordHistory(_selectedExercise!, dataManager),
          ] else ...[
            _buildTotalStrengthCard(records, userWeight),
            const SizedBox(height: 24),
            _buildAllRecordsList(records, dataManager),
          ],
          const SizedBox(height: 32),
          _buildRankLadder(),
        ],
      ),
    );
  }

  Widget _buildRankCard(Exercise exercise) {
    final records = _getPersonalRecords(
        Provider.of<DataManager>(context, listen: false));
    final summary = records[exercise.id];
    final best = summary?.estimated1RM ?? summary?.actualMax;
    final worldRecord = _worldRecordWeights[exercise.id];
    final match = _exerciseMatches[exercise.id];

    if (_loadingRanks && !_exerciseMatches.containsKey(exercise.id)) {
      return Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (best == null) return const SizedBox.shrink();

    if (match == null || worldRecord == null) {
      return Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              RankBadgeWidget(rank: StrengthRank.wooden, size: 56),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_l10n.yourRank, style: AppTextStyles.caption),
                    const SizedBox(height: 2),
                    Text(
                      StrengthRank.wooden.displayName,
                      style: AppTextStyles.h2
                          .copyWith(color: StrengthRank.wooden.color),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _l10n.worldRecordDataUnavailable,
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final rank = RankService.calculateRank(best, worldRecord);
    final percent = RankService.percentOfWorldRecord(best, worldRecord);
    final progress = RankService.progressWithinRank(best, worldRecord);
    final kgToNext = RankService.kgToNextRank(best, worldRecord);
    final nextRank = rank.next;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RankBadgeWidget(rank: rank, size: 56),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_l10n.yourRank, style: AppTextStyles.caption),
                      const SizedBox(height: 2),
                      Text(
                        rank.displayName,
                        style: AppTextStyles.h2.copyWith(color: rank.color),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: rank.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${percent.toStringAsFixed(1)}%',
                    style: AppTextStyles.body1.copyWith(
                      color: rank.color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _l10n.yourBest(_units.weight(best)),
                  style: AppTextStyles.body2,
                ),
                Text(
                  _l10n.worldRecordFederation('IPF', _units.weight(worldRecord)),
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: rank.color.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(rank.color),
              ),
            ),
            const SizedBox(height: 8),
            if (nextRank != null && kgToNext != null)
              Row(
                children: [
                  RankBadgeWidget(rank: nextRank, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    _l10n.weightToNextRank(
                        _units.weight(kgToNext), nextRank.displayName),
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.textSecondary),
                  ),
                ],
              )
            else
              Text(
                _l10n.maxRankAchieved,
                style: AppTextStyles.caption
                    .copyWith(color: rank.color, fontWeight: FontWeight.bold),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRankLadder() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_l10n.rankSystem, style: AppTextStyles.h3),
            const SizedBox(height: 4),
            Text(
              _l10n.rankSystemDesc,
              style: AppTextStyles.caption
                  .copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ...StrengthRank.values.reversed.map((rank) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      RankBadgeWidget(rank: rank, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rank.displayName,
                              style: AppTextStyles.body1.copyWith(
                                color: rank.color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _l10n.rankPercentRange(
                                  rank.minPercent.toStringAsFixed(0),
                                  rank.maxPercent.toStringAsFixed(0)),
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 80,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: rank.minPercent / 105.0,
                            minHeight: 6,
                            backgroundColor:
                                rank.color.withValues(alpha: 0.15),
                            valueColor:
                                AlwaysStoppedAnimation<Color>(rank.color),
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }

  Widget _buildWorldRecordsTab(ProfileService profile) {
    final userWeight = profile.weightKg ?? 75.0;
    final weightClass = _getWeightClass(userWeight);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFederationSelector(),
          const SizedBox(height: 16),
          _buildWeightClassInfo(userWeight, weightClass),
          const SizedBox(height: 24),
          Text(_l10n.worldRecords, style: AppTextStyles.h3),
          const SizedBox(height: 16),
          _buildWorldRecordsList(weightClass),
        ],
      ),
    );
  }

  Widget _buildExerciseSelector(DataManager dataManager) {
    final exercises = _getSystemExercises(dataManager);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_l10n.selectExercise, style: AppTextStyles.h3),
            const SizedBox(height: 12),
            DropdownButtonFormField<Exercise?>(
              key: ValueKey(_selectedExercise?.id),
              initialValue: _selectedExercise,
              decoration: InputDecoration(
                hintText: _l10n.allExercises,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
              ),
              items: [
                DropdownMenuItem<Exercise?>(
                  value: null,
                  child: Text(_l10n.allExercises),
                ),
                ...exercises.map((ex) => DropdownMenuItem<Exercise?>(
                      value: ex,
                      child: Text(ex.name),
                    )),
              ],
              onChanged: (value) {
                setState(() => _selectedExercise = value);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordCard(ExerciseSummary? summary, Exercise exercise) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                    child: Text(exercise.name, style: AppTextStyles.h2)),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _l10n.last30Days,
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (summary != null && summary.hasAnyRecord) ...[
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_l10n.actualMax, style: AppTextStyles.caption),
                          const SizedBox(height: 6),
                          if (summary.actualMax != null) ...[
                            Text(
                              _units.weight(summary.actualMax!),
                              style: AppTextStyles.h2
                                  .copyWith(color: AppColors.primary),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _l10n.oneRepOnDate(
                                  _formatDate(summary.actualMaxDate!)),
                              style: AppTextStyles.caption,
                            ),
                          ] else
                            Text(
                              _l10n.noOneRepSets,
                              style: AppTextStyles.body2.copyWith(
                                  color: AppColors.textSecondary),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_l10n.estimated1RM,
                              style: AppTextStyles.caption),
                          const SizedBox(height: 6),
                          if (summary.estimated1RM != null) ...[
                            Text(
                              _units.weight(summary.estimated1RM!),
                              style: AppTextStyles.h2
                                  .copyWith(color: AppColors.accent),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_units.weight(summary.bestSetWeight!)} × ${summary.bestSetReps} · ${_formatDate(summary.estimated1RMDate!)}',
                              style: AppTextStyles.caption,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ] else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    _l10n.noWorkoutsLast30Days,
                    style: AppTextStyles.body1
                        .copyWith(color: AppColors.textSecondary),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordHistory(Exercise exercise, DataManager dataManager) {
    final history = _getRecordHistory(exercise, dataManager);
    if (history.isEmpty) return const SizedBox.shrink();

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_l10n.recordHistory, style: AppTextStyles.h3),
            const SizedBox(height: 16),
            ...history.map((record) => _buildHistoryItem(record)),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryItem(PersonalRecord record) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: AppColors.primary, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_units.weight(record.weight)} × ${record.reps}',
                  style: AppTextStyles.body1
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                Text(_formatDate(record.date),
                    style: AppTextStyles.caption),
              ],
            ),
          ),
          Text(
            _l10n.oneRmValue(_units.weight(record.estimated1RM)),
            style: AppTextStyles.body2
                .copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildAllRecordsList(
    Map<String, ExerciseSummary> records,
    DataManager dataManager,
  ) {
    if (records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(Icons.emoji_events_outlined,
                  size: 64,
                  color: AppColors.textSecondary.withValues(alpha: 0.5)),
              const SizedBox(height: 16),
              Text(_l10n.noRecordsYet,
                  style: AppTextStyles.h3
                      .copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              Text(
                _l10n.completeWorkoutsForRecords,
                style: AppTextStyles.body2
                    .copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final sorted = records.entries.toList()
      ..sort((a, b) {
        final wrA = _worldRecordWeights[a.key];
        final wrB = _worldRecordWeights[b.key];
        final bestA = a.value.estimated1RM ?? a.value.actualMax ?? 0;
        final bestB = b.value.estimated1RM ?? b.value.actualMax ?? 0;
        final rankA = (wrA != null && bestA > 0)
            ? RankService.calculateRank(bestA, wrA).index
            : -1;
        final rankB = (wrB != null && bestB > 0)
            ? RankService.calculateRank(bestB, wrB).index
            : -1;
        return rankB.compareTo(rankA);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_l10n.allPersonalRecords, style: AppTextStyles.h3),
        const SizedBox(height: 16),
        ...sorted.map((entry) {
          final exercise = _getExerciseById(entry.key, dataManager);
          if (exercise == null) return const SizedBox.shrink();
          return _buildRecordListItem(exercise, entry.value);
        }),
      ],
    );
  }

  Widget _buildRecordListItem(Exercise exercise, ExerciseSummary record) {
    final worldRecord = _worldRecordWeights[exercise.id];
    final best = record.estimated1RM ?? record.actualMax;
    final rank = best != null
        ? (worldRecord != null
            ? RankService.calculateRank(best, worldRecord)
            : StrengthRank.wooden)
        : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: rank != null
            ? RankBadgeWidget(rank: rank, size: 40)
            : CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                child: Icon(Icons.fitness_center, color: AppColors.primary),
              ),
        title: Text(exercise.name),
        subtitle: Text(
          record.estimated1RMDate != null
              ? _formatDate(record.estimated1RMDate!)
              : '',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (record.actualMax != null)
              Text(
                _units.weight(record.actualMax!),
                style: AppTextStyles.body1.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            Text(
              _l10n.estimatedShort(_units.weight(record.estimated1RM ?? 0)),
              style: AppTextStyles.caption,
            ),
          ],
        ),
        onTap: () => setState(() => _selectedExercise = exercise),
      ),
    );
  }

  Widget _buildFederationSelector() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_l10n.federation, style: AppTextStyles.h3),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedFederation,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
              ),
              items: _federations
                  .map((f) =>
                      DropdownMenuItem<String>(value: f, child: Text(f)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedFederation = v);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeightClassInfo(double userWeight, String weightClass) {
    return Card(
      elevation: 2,
      color: AppColors.primary.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.monitor_weight, color: AppColors.primary, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_l10n.yourWeightClass, style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text(weightClass,
                      style:
                          AppTextStyles.h2.copyWith(color: AppColors.primary)),
                ],
              ),
            ),
            Text(_units.weight(userWeight), style: AppTextStyles.h3),
          ],
        ),
      ),
    );
  }

  Widget _buildStrengthCoefficientCard(
      ExerciseSummary? summary, double bodyWeight) {
    if (summary == null || summary.estimated1RM == null) {
      return const SizedBox.shrink();
    }

    final wilks = _calculateWilksCoefficient(bodyWeight, summary.estimated1RM!);
    final dots = _calculateDotsCoefficient(bodyWeight, summary.estimated1RM!);


    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_l10n.strengthCoefficients, style: AppTextStyles.h3),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildCoefficientItem(_l10n.wilks, wilks,
                      _getWilksRating(wilks), AppColors.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildCoefficientItem(_l10n.dots, dots,
                      _getDotsRating(dots), AppColors.accent),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _l10n.coefficientsDesc,
              style: AppTextStyles.caption
                  .copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoefficientItem(
      String label, double value, String rating, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(label, style: AppTextStyles.caption),
          const SizedBox(height: 8),
          Text(value.toStringAsFixed(1),
              style: AppTextStyles.h2.copyWith(color: color)),
          const SizedBox(height: 4),
          Text(rating,
              style: AppTextStyles.caption.copyWith(
                  fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildTotalStrengthCard(
      Map<String, ExerciseSummary> records, double bodyWeight) {
    final bigThree = ['Squat', 'Bench Press', 'Deadlift'];
    double total = 0;
    int foundLifts = 0;

    for (final entry in records.entries) {
      final exercise = _getExerciseById(
          entry.key, Provider.of<DataManager>(context, listen: false));
      if (exercise != null && bigThree.contains(exercise.name)) {
        total += entry.value.estimated1RM ?? 0;
        foundLifts++;
      }
    }

    if (foundLifts == 0) return const SizedBox.shrink();

    final wilks = _calculateWilksCoefficient(bodyWeight, total);
    final dots = _calculateDotsCoefficient(bodyWeight, total);

    return Card(
      elevation: 2,
      color: AppColors.primary.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.emoji_events, color: AppColors.primary, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_l10n.totalStrength, style: AppTextStyles.h3),
                      Text(
                          foundLifts == 3
                              ? _l10n.big3Total
                              : _l10n.liftsOutOfThree(foundLifts),
                          style: AppTextStyles.caption),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(children: [
                  Text(_l10n.total, style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text(_units.weight(total),
                      style: AppTextStyles.h2
                          .copyWith(color: AppColors.primary)),
                ]),
                Container(width: 1, height: 40, color: AppColors.divider),
                Column(children: [
                  Text(_l10n.wilks, style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text(wilks.toStringAsFixed(1),
                      style: AppTextStyles.h2
                          .copyWith(color: AppColors.primary)),
                ]),
                Container(width: 1, height: 40, color: AppColors.divider),
                Column(children: [
                  Text(_l10n.dots, style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text(dots.toStringAsFixed(1),
                      style: AppTextStyles.h2
                          .copyWith(color: AppColors.primary)),
                ]),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorldRecordsList(String weightClass) {
    final records = _getWorldRecords(weightClass, _selectedFederation);
    return Column(
      children: records.entries.map((entry) {
        return _buildWorldRecordCard(entry.key, entry.value);
      }).toList(),
    );
  }

  Widget _buildWorldRecordCard(
      String exercise, Map<String, double> records) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        title: Text(_liftLabel(exercise), style: AppTextStyles.body1),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: records.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(_getWeightClassIcon(entry.key),
                              size: 20,
                              color: AppColors.textSecondary),
                          const SizedBox(width: 8),
                          Text(entry.key, style: AppTextStyles.body2),
                        ],
                      ),
                      Text(
                        _units.weight(entry.value),
                        style: AppTextStyles.body1.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Map<String, ExerciseSummary> _getPersonalRecords(DataManager dataManager) {
    final thirtyDaysAgo =
        DateTime.now().subtract(const Duration(days: 30));
    final actualMaxWeight = <String, double>{};
    final actualMaxDate = <String, DateTime>{};
    final bestEstimated = <String, double>{};
    final bestEstimatedDate = <String, DateTime>{};
    final bestSetWeight = <String, double>{};
    final bestSetReps = <String, int>{};

    for (final workout in dataManager.workoutHistory) {
      if (workout.date.isBefore(thirtyDaysAgo)) continue;
      for (final exercise in workout.session.exerciseResults) {
        final id = exercise.exercise.id;
        for (final set in exercise.setResults) {
          if (set.weight <= 0 || set.actualReps <= 0) continue;
          if (set.actualReps == 1) {
            if (!actualMaxWeight.containsKey(id) ||
                set.weight > actualMaxWeight[id]!) {
              actualMaxWeight[id] = set.weight;
              actualMaxDate[id] = workout.date;
            }
          }
          final e1rm = _calculate1RM(set.weight, set.actualReps);
          if (!bestEstimated.containsKey(id) || e1rm > bestEstimated[id]!) {
            bestEstimated[id] = e1rm;
            bestEstimatedDate[id] = workout.date;
            bestSetWeight[id] = set.weight;
            bestSetReps[id] = set.actualReps;
          }
        }
      }
    }

    final allIds = <String>{
      ...actualMaxWeight.keys,
      ...bestEstimated.keys
    };
    return {
      for (final id in allIds)
        id: ExerciseSummary(
          actualMax: actualMaxWeight[id],
          actualMaxDate: actualMaxDate[id],
          estimated1RM: bestEstimated[id],
          estimated1RMDate: bestEstimatedDate[id],
          bestSetWeight: bestSetWeight[id],
          bestSetReps: bestSetReps[id],
        ),
    };
  }

  List<PersonalRecord> _getRecordHistory(
      Exercise exercise, DataManager dataManager) {
    final history = <PersonalRecord>[];
    for (final workout in dataManager.workoutHistory) {
      for (final ex in workout.session.exerciseResults) {
        if (ex.exercise.id == exercise.id) {
          for (final set in ex.setResults) {
            if (set.weight > 0 && set.actualReps > 0) {
              history.add(PersonalRecord(
                weight: set.weight,
                reps: set.actualReps,
                date: workout.date,
                estimated1RM: _calculate1RM(set.weight, set.actualReps),
                isTheoretical: set.actualReps > 1,
              ));
            }
          }
        }
      }
    }
    history.sort((a, b) => b.estimated1RM.compareTo(a.estimated1RM));
    return history.take(10).toList();
  }

  List<Exercise> _getSystemExercises(DataManager dataManager) =>
      dataManager.exercises;

  Exercise? _getExerciseById(String id, DataManager dataManager) {
    try {
      return dataManager.exercises.firstWhere((ex) => ex.id == id);
    } catch (_) {
      return null;
    }
  }

  double _calculate1RM(double weight, int reps) {
    if (reps == 1) return weight;
    return weight * (1 + reps / 30.0);
  }

  bool get _isMale =>
      Provider.of<ProfileService>(context, listen: false).gender != 'female';

  double _calculateWilksCoefficient(double bodyWeight, double totalLifted) =>
      StrengthCoefficients.wilks(bodyWeight, totalLifted, isMale: _isMale);

  double _calculateDotsCoefficient(double bodyWeight, double totalLifted) =>
      StrengthCoefficients.dots(bodyWeight, totalLifted, isMale: _isMale);

  String _formatDate(DateTime date) =>
      '${date.day}.${date.month}.${date.year}';

  String _getWilksRating(double wilks) {
    if (wilks < 250) return _l10n.ratingBeginner;
    if (wilks < 350) return _l10n.ratingIntermediate;
    if (wilks < 450) return _l10n.ratingAdvanced;
    if (wilks < 550) return _l10n.ratingElite;
    return _l10n.ratingWorldClass;
  }

  String _getDotsRating(double dots) {
    if (dots < 300) return _l10n.ratingBeginner;
    if (dots < 400) return _l10n.ratingIntermediate;
    if (dots < 500) return _l10n.ratingAdvanced;
    if (dots < 600) return _l10n.ratingElite;
    return _l10n.ratingWorldClass;
  }

  String _liftLabel(String key) => switch (key) {
        'Squat' => _l10n.liftSquat,
        'Bench Press' => _l10n.liftBenchPress,
        'Deadlift' => _l10n.liftDeadlift,
        'Total' => _l10n.total,
        _ => key,
      };

  String _getWeightClass(double weight) {
    if (weight <= 59) return '-59 kg';
    if (weight <= 66) return '-66 kg';
    if (weight <= 74) return '-74 kg';
    if (weight <= 83) return '-83 kg';
    if (weight <= 93) return '-93 kg';
    if (weight <= 105) return '-105 kg';
    if (weight <= 120) return '-120 kg';
    return '+120 kg';
  }

  Map<String, Map<String, double>> _getWorldRecords(
      String weightClass, String federation) {
    return {
      'Squat': {
        _getLowerWeightClass(weightClass): 280.0,
        weightClass: 310.0,
        _getHigherWeightClass(weightClass): 340.0,
      },
      'Bench Press': {
        _getLowerWeightClass(weightClass): 210.0,
        weightClass: 240.0,
        _getHigherWeightClass(weightClass): 270.0,
      },
      'Deadlift': {
        _getLowerWeightClass(weightClass): 320.0,
        weightClass: 360.0,
        _getHigherWeightClass(weightClass): 400.0,
      },
      'Total': {
        _getLowerWeightClass(weightClass): 810.0,
        weightClass: 910.0,
        _getHigherWeightClass(weightClass): 1010.0,
      },
    };
  }

  String _getLowerWeightClass(String current) {
    final classes = [
      '-59 kg', '-66 kg', '-74 kg', '-83 kg',
      '-93 kg', '-105 kg', '-120 kg', '+120 kg'
    ];
    final index = classes.indexOf(current);
    if (index <= 0) return classes[0];
    return classes[index - 1];
  }

  String _getHigherWeightClass(String current) {
    final classes = [
      '-59 kg', '-66 kg', '-74 kg', '-83 kg',
      '-93 kg', '-105 kg', '-120 kg', '+120 kg'
    ];
    final index = classes.indexOf(current);
    if (index >= classes.length - 1) return classes[classes.length - 1];
    return classes[index + 1];
  }

  IconData _getWeightClassIcon(String weightClass) {
    if (weightClass.contains('-')) return Icons.arrow_downward;
    if (weightClass.contains('+')) return Icons.arrow_upward;
    return Icons.remove;
  }
}

class PersonalRecord {
  final double weight;
  final int reps;
  final DateTime date;
  final double estimated1RM;
  final bool isTheoretical;

  PersonalRecord({
    required this.weight,
    required this.reps,
    required this.date,
    required this.estimated1RM,
    required this.isTheoretical,
  });
}

class ExerciseSummary {
  final double? actualMax;
  final DateTime? actualMaxDate;
  final double? estimated1RM;
  final DateTime? estimated1RMDate;
  final double? bestSetWeight;
  final int? bestSetReps;

  ExerciseSummary({
    this.actualMax,
    this.actualMaxDate,
    this.estimated1RM,
    this.estimated1RMDate,
    this.bestSetWeight,
    this.bestSetReps,
  });

  bool get hasAnyRecord => actualMax != null || estimated1RM != null;
}
