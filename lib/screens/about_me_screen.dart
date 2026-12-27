import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import '../services/profile_service.dart';
import '../services/settings_service.dart';
import '../services/injury_assessment_service.dart';
import '../services/workout_recommendation_service.dart';
import '../models/user.dart';
import '../models/injury_assessment.dart';
import '../utils/muscle_group_utils.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../utils/units.dart';

class AboutMeScreen extends StatefulWidget {
  const AboutMeScreen({super.key});

  @override
  State<AboutMeScreen> createState() => _AboutMeScreenState();
}

class _AboutMeScreenState extends State<AboutMeScreen> {
  final _focusController = TextEditingController();
  final _injuryController = TextEditingController();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _heightInchesController = TextEditingController();
  final _weightController = TextEditingController();
  final _yearsTrainingController = TextEditingController();
  final _countryController = TextEditingController();
  final _cityController = TextEditingController();

  final List<String> _focusList = [];
  final List<String> _injuryList = [];
  final Map<String, String> _injuryDetails = {};
  final Map<String, InjuryAssessment> _injuryAssessments = {};
  final Set<String> _assessingInjuries = {};

  static const List<String> _suggestedFocus = [
    'legs',
    'upper body',
    'core',
    'glutes',
    'back',
    'chest',
    'shoulders',
    'arms',
    'cardio',
  ];

  static const List<String> _suggestedInjuries = [
    'knee',
    'lower back',
    'shoulder',
    'wrist',
    'elbow',
    'ankle',
    'hip',
    'neck',
    'hamstring',
    'groin',
  ];

  final Map<TrainingGoal, bool> _selectedGoals = {};
  ExperienceLevel? _experience;
  TrainingIntensity? _intensity;
  Gender? _gender;
  int _trainingDaysPerWeek = 3;
  SessionDuration? _sessionDuration;

  @override
  void initState() {
    super.initState();
    final profile = Provider.of<ProfileService>(context, listen: false);

    for (var g in TrainingGoal.values) {
      _selectedGoals[g] = profile.goals.contains(g.name);
    }
    _experience = profile.experienceLevel != null
        ? ExperienceLevel.values.firstWhere(
            (e) => e.name == profile.experienceLevel,
            orElse: () => ExperienceLevel.intermediate)
        : ExperienceLevel.intermediate;
    _intensity = profile.preferredIntensity != null
        ? TrainingIntensity.values.firstWhere(
            (e) => e.name == profile.preferredIntensity,
            orElse: () => TrainingIntensity.moderate)
        : TrainingIntensity.moderate;
    _focusList.addAll(profile.trainingFocus);
    _injuryList.addAll(profile.injuries);
    _injuryDetails.addAll(profile.injuryDetails);
    _injuryAssessments.addAll(profile.injuryAssessments);

    _gender = profile.gender != null
        ? Gender.values.firstWhere((e) => e.name == profile.gender,
            orElse: () => Gender.other)
        : null;
    _trainingDaysPerWeek = profile.trainingDaysPerWeek ?? 3;
    _sessionDuration = profile.sessionDuration != null
        ? SessionDuration.values.firstWhere(
            (e) => e.name == profile.sessionDuration,
            orElse: () => SessionDuration.sixtyMin)
        : SessionDuration.sixtyMin;

    if (profile.age != null) {
      _ageController.text = profile.age.toString();
    }
    final units = Units.of(context, listen: false);
    if (profile.heightCm != null) {
      if (units.isImperialLength) {
        final (feet, inches) = Units.cmToFeetInches(profile.heightCm!);
        _heightController.text = '$feet';
        _heightInchesController.text = '$inches';
      } else {
        _heightController.text = profile.heightCm!.toStringAsFixed(0);
      }
    }
    if (profile.weightKg != null) {
      _weightController.text = units.weightValue(profile.weightKg!);
    }
    if (profile.yearsTraining != null) {
      _yearsTrainingController.text = profile.yearsTraining!.toStringAsFixed(1);
    }
    if (profile.country != null) _countryController.text = profile.country!;
    if (profile.city != null) _cityController.text = profile.city!;
  }

  @override
  void dispose() {
    _focusController.dispose();
    _injuryController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _heightInchesController.dispose();
    _weightController.dispose();
    _yearsTrainingController.dispose();
    _countryController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final units = Units.of(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.aboutMe),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 16.0 + bottomInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionCard(
              title: l10n.basicInformation,
              icon: Icons.person,
              children: [
                _buildTextField(
                  controller: _ageController,
                  label: l10n.age,
                  hint: l10n.hintAge,
                  keyboardType: TextInputType.number,
                  suffixText: l10n.years,
                ),
                const SizedBox(height: 12),
                if (units.isImperialLength)
                  Row(
                    children: [
                      Expanded(
                        child: _buildTextField(
                          controller: _heightController,
                          label: l10n.heightLabel,
                          hint: '5',
                          keyboardType: TextInputType.number,
                          suffixText: l10n.unitFt,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(
                          controller: _heightInchesController,
                          label: ' ',
                          hint: '9',
                          keyboardType: TextInputType.number,
                          suffixText: l10n.unitIn,
                        ),
                      ),
                    ],
                  )
                else
                  _buildTextField(
                    controller: _heightController,
                    label: l10n.heightLabel,
                    hint: l10n.hintHeight,
                    keyboardType: TextInputType.number,
                    suffixText: units.cmLabel,
                  ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _weightController,
                  label: l10n.weight,
                  hint: units.isLb ? l10n.hintWeightLb : l10n.hintWeight,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  suffixText: units.weightLabel,
                ),
                const SizedBox(height: 16),
                Text(l10n.gender, style: AppTextStyles.body1),
                const SizedBox(height: 8),
                _buildGenderSelector(l10n),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: l10n.location,
              icon: Icons.location_on,
              children: [
                Text(
                  l10n.locationDesc,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _countryController,
                  label: l10n.country,
                  hint: l10n.hintCountry,
                  keyboardType: TextInputType.text,
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _cityController,
                  label: l10n.city,
                  hint: l10n.hintCity,
                  keyboardType: TextInputType.text,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: l10n.trainingGoals,
              icon: Icons.flag,
              children: [
                Text(
                  l10n.trainingGoalsDesc,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: TrainingGoal.values.map((g) {
                    final selected = _selectedGoals[g] ?? false;
                    return FilterChip(
                      label: Text(_goalLabel(g, l10n)),
                      selected: selected,
                      onSelected: (v) => setState(() => _selectedGoals[g] = v),
                      selectedColor: AppColors.primary.withValues(alpha: 0.2),
                      checkmarkColor: AppColors.primary,
                    );
                  }).toList(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: l10n.trainingSchedule,
              icon: Icons.calendar_month,
              children: [
                Text(l10n.trainingExperience, style: AppTextStyles.body1),
                const SizedBox(height: 4),
                _buildTextField(
                  controller: _yearsTrainingController,
                  label: '',
                  hint: l10n.hintYearsTraining,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  suffixText: l10n.years,
                ),
                const SizedBox(height: 16),
                Text(l10n.daysPerWeek, style: AppTextStyles.body1),
                const SizedBox(height: 4),
                Text(
                  l10n.daysPerWeekDesc,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                _buildDaysPicker(),
                const SizedBox(height: 16),
                Text(l10n.sessionDurationLabel, style: AppTextStyles.body1),
                const SizedBox(height: 4),
                Text(
                  l10n.sessionDurationDesc,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                _buildSessionDurationSelector(),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: l10n.trainingPreferences,
              icon: Icons.fitness_center,
              children: [
                Text(l10n.experienceLevel, style: AppTextStyles.body1),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: AppColors.textSecondary.withValues(alpha: 0.3)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: DropdownButton<ExperienceLevel>(
                    value: _experience,
                    isExpanded: true,
                    underline: const SizedBox(),
                    items: ExperienceLevel.values
                        .map((e) => DropdownMenuItem(
                              value: e,
                              child: Text(e.name.capitalize()),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _experience = v),
                  ),
                ),
                const SizedBox(height: 16),
                Text(l10n.preferredIntensity, style: AppTextStyles.body1),
                const SizedBox(height: 8),
                RadioGroup<TrainingIntensity>(
                  groupValue: _intensity,
                  onChanged: (v) => setState(() => _intensity = v),
                  child: Column(
                    children: TrainingIntensity.values.map((i) {
                      return RadioListTile<TrainingIntensity>(
                        title: Text(i.name.capitalize()),
                        subtitle: Text(_getIntensityDescription(i, l10n)),
                        value: i,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: l10n.trainingFocus,
              icon: Icons.track_changes,
              children: [
                Text(
                  l10n.trainingFocusDesc,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                if (_focusList.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _focusList
                        .map((f) => Chip(
                              label: Text(_chipLabel(f, l10n)),
                              onDeleted: () =>
                                  setState(() => _focusList.remove(f)),
                              deleteIconColor: AppColors.textSecondary,
                            ))
                        .toList(),
                  ),
                const SizedBox(height: 8),
                _buildAutocompleteChipInput(
                  controller: _focusController,
                  suggestions: _suggestedFocus,
                  labelOf: (s) => _chipLabel(s, l10n),
                  currentList: _focusList,
                  hint: l10n.hintFocus,
                  onAdd: (val) => setState(() => _focusList.add(val)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSectionCard(
              title: l10n.injuriesLimitations,
              icon: Icons.healing,
              children: [
                Text(
                  l10n.injuriesDesc,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                if (_injuryList.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _injuryList
                        .map((f) => _buildInjuryChip(f, l10n))
                        .toList(),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.injuryTapToEdit,
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  _buildInjuryDisclaimer(l10n),
                ],
                const SizedBox(height: 8),
                _buildAutocompleteChipInput(
                  controller: _injuryController,
                  suggestions: _suggestedInjuries,
                  labelOf: (s) => _chipLabel(s, l10n),
                  currentList: _injuryList,
                  hint: l10n.hintInjuries,
                  onAdd: (val) {
                    setState(() => _injuryList.add(val));
                    _assessInjury(val, showErrors: false);
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.textOnPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  l10n.save,
                  style: AppTextStyles.button,
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  InjuryAssessment _assessmentFor(String injury) =>
      _injuryAssessments[injury] ??
      InjuryAssessmentService.heuristic(
          injury: injury, details: _injuryDetails[injury] ?? '');

  static Color _coefColor(double k) {
    if (k >= 0.75) return AppColors.success;
    if (k >= 0.45) return Colors.orange;
    return Colors.red;
  }

  String _coefLevel(double k, AppLocalizations l10n) {
    if (k >= 0.95) return l10n.injuryLevelNone;
    if (k >= 0.75) return l10n.injuryLevelMild;
    if (k >= 0.45) return l10n.injuryLevelModerate;
    if (k >= InjuryCoefficients.excludeThreshold) return l10n.injuryLevelSevere;
    return l10n.injuryLevelExcluded;
  }

  Future<void> _assessInjury(String injury, {bool showErrors = true}) async {
    if (_assessingInjuries.contains(injury)) return;
    final settings = Provider.of<SettingsService>(context, listen: false);
    if (!showErrors && (settings.groqApiKey?.isEmpty ?? true)) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _assessingInjuries.add(injury));
    final service = InjuryAssessmentService(apiKey: settings.groqApiKey);
    final result = await service.assess(
      injury: _chipLabel(injury, l10n),
      details: _injuryDetails[injury] ?? '',
      age: int.tryParse(_ageController.text.trim()),
      experienceLevel: _experience?.name,
      languageCode: l10n.localeName,
    );
    if (!mounted) return;
    setState(() {
      _assessingInjuries.remove(injury);
      if (_injuryList.contains(injury) &&
          result.source == InjuryAssessmentSource.ai) {
        _injuryAssessments[injury] = InjuryAssessment(
          injury: injury,
          details: _injuryDetails[injury] ?? '',
          coefficient: result.coefficient,
          muscleCoefficients: result.muscleCoefficients,
          reasoning: result.reasoning,
          source: result.source,
          assessedAt: result.assessedAt,
        );
      }
    });
    if (showErrors && result.source != InjuryAssessmentSource.ai) {
      messenger.showSnackBar(SnackBar(
        content: Text(l10n.injuryAssessFailed(service.lastError ?? '')),
      ));
    }
  }

  Widget _buildInjuryChip(String injury, AppLocalizations l10n) {
    final assessment = _assessmentFor(injury);
    final k = assessment.coefficient;
    final color = _coefColor(k);
    final busy = _assessingInjuries.contains(injury);
    return InputChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_chipLabel(injury, l10n)),
          const SizedBox(width: 6),
          if (busy)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${k.toStringAsFixed(2)}'
                '${switch (assessment.source) {
                  InjuryAssessmentSource.ai => ' AI',
                  InjuryAssessmentSource.manual => ' ✎',
                  InjuryAssessmentSource.heuristic => '',
                }}',
                style: AppTextStyles.caption
                    .copyWith(color: color, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      backgroundColor: Colors.red.withValues(alpha: 0.1),
      side: BorderSide(color: Colors.red.withValues(alpha: 0.4)),
      onPressed: () => _openInjurySheet(injury),
      onDeleted: () => setState(() {
        _injuryList.remove(injury);
        _injuryDetails.remove(injury);
        _injuryAssessments.remove(injury);
      }),
      deleteIconColor: Colors.red,
    );
  }

  Future<void> _openInjurySheet(String injury) async {
    final l10n = AppLocalizations.of(context)!;
    final detailsController =
        TextEditingController(text: _injuryDetails[injury] ?? '');
    var sheetOpen = true;

    final apiKey =
        Provider.of<SettingsService>(context, listen: false).groqApiKey;
    final hasAiKey = apiKey != null && apiKey.isNotEmpty;
    final existing = _injuryAssessments[injury];
    final isManual = existing?.source == InjuryAssessmentSource.manual;
    var showManual = !hasAiKey || isManual;
    var acknowledged = isManual;
    final Map<String, double> manualRegions = isManual
        ? Map.of(existing!.regions)
        : {
            for (final r in InjuryAssessmentService.guessRegions(
                '$injury ${_injuryDetails[injury] ?? ''}'))
              r: _assessmentFor(injury).coefficient,
          };

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final assessment = _assessmentFor(injury);
            final k = assessment.coefficient;
            final color = _coefColor(k);
            final busy = _assessingInjuries.contains(injury);
            final muscles = assessment.muscleCoefficients.entries.toList()
              ..sort((a, b) => a.value.compareTo(b.value));

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                20 + MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.healing, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _chipLabel(injury, l10n),
                            style: AppTextStyles.h3
                                .copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(l10n.injuryDetailsLabel, style: AppTextStyles.body1),
                    const SizedBox(height: 6),
                    TextField(
                      controller: detailsController,
                      minLines: 2,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        hintText: l10n.injuryDetailsHint,
                        hintStyle: AppTextStyles.body2
                            .copyWith(color: AppColors.textSecondary),
                      ),
                      onChanged: (v) {
                        setState(() {
                          final text = v.trim();
                          if (text.isEmpty) {
                            _injuryDetails.remove(injury);
                          } else {
                            _injuryDetails[injury] = text;
                          }
                          final existing = _injuryAssessments[injury];
                          if (existing != null &&
                              existing.source == InjuryAssessmentSource.ai &&
                              existing.details != text) {
                            _injuryAssessments.remove(injury);
                          }
                        });
                        setSheetState(() {});
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(l10n.injuryCoefficient, style: AppTextStyles.body1),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          k.toStringAsFixed(2),
                          style: AppTextStyles.h1.copyWith(
                              color: color, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 10),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            _coefLevel(k, l10n),
                            style: AppTextStyles.body1.copyWith(color: color),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: k,
                        minHeight: 8,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.15),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.injuryCoefHint,
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          switch (assessment.source) {
                            InjuryAssessmentSource.ai => Icons.auto_awesome,
                            InjuryAssessmentSource.manual => Icons.edit,
                            InjuryAssessmentSource.heuristic => Icons.rule,
                          },
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            switch (assessment.source) {
                              InjuryAssessmentSource.ai => l10n.injurySourceAi,
                              InjuryAssessmentSource.manual =>
                                l10n.injurySourceManual,
                              InjuryAssessmentSource.heuristic => hasAiKey
                                  ? l10n.injurySourceHeuristic
                                  : l10n.injurySourceHeuristicNoKey,
                            },
                            style: AppTextStyles.caption
                                .copyWith(color: AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                    if (assessment.reasoning.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(assessment.reasoning, style: AppTextStyles.body2),
                    ],
                    const SizedBox(height: 16),
                    Text(l10n.injuryAffectedMuscles,
                        style: AppTextStyles.body1),
                    const SizedBox(height: 6),
                    if (muscles.isEmpty)
                      Text(
                        l10n.injuryNoMuscles,
                        style: AppTextStyles.body2
                            .copyWith(color: AppColors.textSecondary),
                      )
                    else
                      ...muscles.map((e) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    MuscleGroupUtils.getLabel(e.key),
                                    style: AppTextStyles.body2,
                                  ),
                                ),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: e.value,
                                      minHeight: 6,
                                      color: _coefColor(e.value),
                                      backgroundColor: _coefColor(e.value)
                                          .withValues(alpha: 0.15),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  e.value.toStringAsFixed(2),
                                  style: AppTextStyles.caption,
                                ),
                              ],
                            ),
                          )),
                    const SizedBox(height: 20),
                    if (!hasAiKey)
                      Text(
                        l10n.injuryNoAiKey,
                        style: AppTextStyles.body2
                            .copyWith(color: AppColors.textSecondary),
                      ),
                    if (showManual)
                        _buildManualEditor(
                          injury: injury,
                          l10n: l10n,
                          regions: manualRegions,
                          acknowledged: acknowledged,
                          onChanged: () => setSheetState(() {}),
                          onAcknowledged: (v) =>
                              setSheetState(() => acknowledged = v),
                          onSave: () {
                            setState(() {
                              _injuryAssessments[injury] =
                                  InjuryAssessmentService.manual(
                                injury: injury,
                                details: _injuryDetails[injury] ?? '',
                                regions: manualRegions,
                              );
                            });
                            setSheetState(() {});
                          },
                          onReset: assessment.source ==
                                  InjuryAssessmentSource.manual
                              ? () {
                                  setState(() =>
                                      _injuryAssessments.remove(injury));
                                  setSheetState(() {});
                                }
                              : null,
                        ),
                    if (hasAiKey && !showManual)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () =>
                              setSheetState(() => showManual = true),
                          icon: const Icon(Icons.tune),
                          label: Text(l10n.injurySetManually),
                        ),
                      ),
                    const SizedBox(height: 12),
                    _buildInjuryDisclaimer(l10n),
                    if (hasAiKey) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final future = _assessInjury(injury);
                                setSheetState(() {});
                                await future;
                                if (sheetOpen) setSheetState(() {});
                              },
                        icon: busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_awesome),
                        label: Text(
                            busy ? l10n.injuryAssessing : l10n.injuryAssessAi),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.textOnPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    sheetOpen = false;
    detailsController.dispose();
  }

  String _regionLabel(String key, AppLocalizations l10n) => switch (key) {
        'arm' => l10n.injuryRegionArm,
        'leg' => l10n.injuryRegionLeg,
        _ => _chipLabel(key, l10n),
      };

  Widget _buildInjuryDisclaimer(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l10n.injuryDisclaimer, style: AppTextStyles.caption),
          ),
        ],
      ),
    );
  }

  Widget _buildManualEditor({
    required String injury,
    required AppLocalizations l10n,
    required Map<String, double> regions,
    required bool acknowledged,
    required VoidCallback onChanged,
    required ValueChanged<bool> onAcknowledged,
    required VoidCallback onSave,
    VoidCallback? onReset,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.injuryManualTitle,
            style: AppTextStyles.body1.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(
          l10n.injuryManualDesc,
          style: AppTextStyles.body2.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: InjuryAssessmentService.regionKeys.map((key) {
            final selected = regions.containsKey(key);
            return FilterChip(
              label: Text(_regionLabel(key, l10n)),
              selected: selected,
              selectedColor: Colors.red.withValues(alpha: 0.15),
              checkmarkColor: Colors.red,
              onSelected: (v) {
                if (v) {
                  regions[key] = 0.5;
                } else {
                  regions.remove(key);
                }
                onChanged();
              },
            );
          }).toList(),
        ),
        ...regions.entries.map((e) {
          final color = _coefColor(e.value);
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(_regionLabel(e.key, l10n),
                          style: AppTextStyles.body2),
                    ),
                    Text(
                      '${e.value.toStringAsFixed(2)} · ${_coefLevel(e.value, l10n)}',
                      style: AppTextStyles.caption.copyWith(
                          color: color, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Slider(
                  value: e.value,
                  min: 0,
                  max: 1,
                  divisions: 20,
                  activeColor: color,
                  label: e.value.toStringAsFixed(2),
                  onChanged: (v) {
                    regions[e.key] = v;
                    onChanged();
                  },
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 4),
        CheckboxListTile(
          value: acknowledged,
          onChanged: (v) => onAcknowledged(v ?? false),
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(l10n.injuryAcknowledge, style: AppTextStyles.caption),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    acknowledged && regions.isNotEmpty ? onSave : null,
                icon: const Icon(Icons.save_outlined),
                label: Text(l10n.injuryManualSave),
              ),
            ),
            if (onReset != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onReset,
                child: Text(l10n.injuryManualReset),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildGenderSelector(AppLocalizations l10n) {
    return Row(
      children: Gender.values.map((g) {
        final selected = _gender == g;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => setState(() => _gender = g),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? AppColors.primary
                        : AppColors.textSecondary.withValues(alpha: 0.3),
                    width: selected ? 1.5 : 1.0,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    _genderLabel(g, l10n),
                    style: AppTextStyles.body2.copyWith(
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDaysPicker() {
    return Row(
      children: List.generate(6, (i) {
        final days = i + 2;
        final selected = _trainingDaysPerWeek == days;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: GestureDetector(
              onTap: () => setState(() => _trainingDaysPerWeek = days),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? AppColors.primary
                        : AppColors.textSecondary.withValues(alpha: 0.3),
                    width: selected ? 1.5 : 1.0,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    '$days',
                    style: AppTextStyles.body1.copyWith(
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildSessionDurationSelector() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: SessionDuration.values.map((d) {
        final selected = _sessionDuration == d;
        return GestureDetector(
          onTap: () => setState(() => _sessionDuration = d),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.15)
                  : Colors.transparent,
              border: Border.all(
                color: selected
                    ? AppColors.primary
                    : AppColors.textSecondary.withValues(alpha: 0.3),
                width: selected ? 1.5 : 1.0,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              d.label,
              style: AppTextStyles.body2.copyWith(
                color: selected ? AppColors.primary : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAutocompleteChipInput({
    required TextEditingController controller,
    required List<String> suggestions,
    required String Function(String) labelOf,
    required List<String> currentList,
    required String hint,
    required void Function(String) onAdd,
  }) {
    String toKey(String typed) => suggestions.firstWhere(
          (s) => labelOf(s).toLowerCase() == typed,
          orElse: () => typed,
        );

    return Autocomplete<String>(
      displayStringForOption: labelOf,
      optionsBuilder: (textEditingValue) {
        final input = textEditingValue.text.toLowerCase();
        if (input.isEmpty) return const Iterable<String>.empty();
        return suggestions.where((s) =>
            (labelOf(s).toLowerCase().contains(input) ||
                s.contains(input)) &&
            !currentList.contains(s));
      },
      fieldViewBuilder:
          (context, fieldController, focusNode, onFieldSubmitted) {
        return TextField(
          controller: fieldController,
          focusNode: focusNode,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: hint,
            hintStyle:
                AppTextStyles.body2.copyWith(color: AppColors.textSecondary),
            suffixIcon: IconButton(
              icon: const Icon(Icons.add),
              onPressed: () {
                final val = toKey(fieldController.text.trim().toLowerCase());
                if (val.isNotEmpty && !currentList.contains(val)) {
                  onAdd(val);
                  fieldController.clear();
                }
              },
            ),
          ),
          onSubmitted: (v) {
            final val = toKey(v.trim().toLowerCase());
            if (val.isNotEmpty && !currentList.contains(val)) {
              onAdd(val);
              fieldController.clear();
            }
          },
        );
      },
      onSelected: (selection) {
        if (!currentList.contains(selection)) {
          onAdd(selection);
        }
      },
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 24),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: AppTextStyles.h3.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required TextInputType keyboardType,
    String? suffixText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(label, style: AppTextStyles.body1),
          const SizedBox(height: 4),
        ],
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: hint,
            hintStyle:
                AppTextStyles.body2.copyWith(color: AppColors.textSecondary),
            suffixText: suffixText,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }

  String _chipLabel(String key, AppLocalizations l10n) {
    return switch (key) {
      'legs' => l10n.focusLegs,
      'upper body' => l10n.focusUpperBody,
      'core' => l10n.focusCore,
      'glutes' => l10n.focusGlutes,
      'back' => l10n.focusBack,
      'chest' => l10n.focusChest,
      'shoulders' => l10n.focusShoulders,
      'arms' => l10n.focusArms,
      'cardio' => l10n.focusCardio,
      'knee' => l10n.injuryKnee,
      'lower back' => l10n.injuryLowerBack,
      'shoulder' => l10n.injuryShoulder,
      'wrist' => l10n.injuryWrist,
      'elbow' => l10n.injuryElbow,
      'ankle' => l10n.injuryAnkle,
      'hip' => l10n.injuryHip,
      'neck' => l10n.injuryNeck,
      'hamstring' => l10n.injuryHamstring,
      'groin' => l10n.injuryGroin,
      _ => key,
    };
  }

  String _genderLabel(Gender g, AppLocalizations l10n) {
    switch (g) {
      case Gender.male:
        return l10n.male;
      case Gender.female:
        return l10n.female;
      case Gender.other:
        return l10n.other;
    }
  }

  String _goalLabel(TrainingGoal g, AppLocalizations l10n) {
    switch (g) {
      case TrainingGoal.strength:
        return l10n.strengthGoal;
      case TrainingGoal.hypertrophy:
        return l10n.hypertrophyGoal;
      case TrainingGoal.endurance:
        return l10n.enduranceGoal;
      case TrainingGoal.fatLoss:
        return l10n.fatLossGoal;
      case TrainingGoal.generalFitness:
        return l10n.generalFitnessGoal;
    }
  }

  String _getIntensityDescription(TrainingIntensity intensity, AppLocalizations l10n) {
    switch (intensity) {
      case TrainingIntensity.light:
        return l10n.intensityLight;
      case TrainingIntensity.moderate:
        return l10n.intensityModerate;
      case TrainingIntensity.intense:
        return l10n.intensityIntense;
    }
  }

  void _save() async {
    final l10n = AppLocalizations.of(context)!;
    final units = Units.of(context, listen: false);
    final profile = Provider.of<ProfileService>(context, listen: false);
    final recommendations =
        Provider.of<WorkoutRecommendationService>(context, listen: false);
    final selectedGoals = _selectedGoals.entries
        .where((e) => e.value)
        .map((e) => e.key.name)
        .toList();

    if (selectedGoals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pleaseSelectGoal)),
      );
      return;
    }

    await profile.setGoals(selectedGoals);
    await profile.setExperienceLevel(_experience?.name);
    await profile.setTrainingFocus(_focusList);
    await profile.setPreferredIntensity(_intensity?.name);
    await profile.setGender(_gender?.name);
    await profile.setTrainingDaysPerWeek(_trainingDaysPerWeek);
    await profile.setSessionDuration(_sessionDuration?.name);
    await profile.setInjuries(_injuryList);
    await profile.setInjuryData(
      details: _injuryDetails,
      assessments: _injuryAssessments,
    );
    recommendations.clearTodaysRecommendation();

    final age = int.tryParse(_ageController.text.trim());
    await profile.setAge(age);

    final double? height;
    if (units.isImperialLength) {
      final feet = int.tryParse(_heightController.text.trim());
      final inches = int.tryParse(_heightInchesController.text.trim()) ?? 0;
      final previous = profile.heightCm;
      final unchanged = previous != null &&
          Units.cmToFeetInches(previous) == (feet, inches);
      height = unchanged
          ? previous
          : feet == null
              ? null
              : Units.feetInchesToCm(feet, inches);
    } else {
      height = double.tryParse(_heightController.text.trim());
    }
    await profile.setHeightCm(height);

    final weight = units.parseWeight(_weightController.text,
        originalKg: profile.weightKg);
    await profile.setWeightKg(weight);

    final yearsTraining = double.tryParse(_yearsTrainingController.text.trim());
    await profile.setYearsTraining(yearsTraining);

    final country = _countryController.text.trim();
    await profile.setCountry(country.isEmpty ? null : country);

    final city = _cityController.text.trim();
    await profile.setCity(city.isEmpty ? null : city);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.profileSavedSuccessfully),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop();
    }
  }
}

extension _StringExt on String {
  String capitalize() {
    if (isEmpty) return this;
    return this[0].toUpperCase() + substring(1);
  }
}
