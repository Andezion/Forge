import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../models/workout.dart';
import '../models/workout_recommendation.dart';
import '../services/workout_recommendation_service.dart';
import '../models/exercise.dart';
import '../utils/muscle_group_utils.dart';
import '../widgets/workout_preview_sheet.dart';
import 'quick_workout_screen.dart';

class WorkoutSelectionScreen extends StatefulWidget {
  final void Function(Workout) onWorkoutSelected;

  const WorkoutSelectionScreen({
    super.key,
    required this.onWorkoutSelected,
  });

  @override
  State<WorkoutSelectionScreen> createState() => _WorkoutSelectionScreenState();
}

class _WorkoutSelectionScreenState extends State<WorkoutSelectionScreen> {
  List<(Workout, double)>? _scoredWorkouts;
  WorkoutRecommendation? _recommendation;
  bool _isLoading = true;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadScores();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadScores() async {
    final service = Provider.of<WorkoutRecommendationService>(
      context,
      listen: false,
    );
    final scored = await service.scoreAllWorkoutsForToday();
    final rec = await service.generateTodaysRecommendation();
    if (mounted) {
      setState(() {
        _scoredWorkouts = scored;
        _recommendation = rec;
        _isLoading = false;
      });
    }
  }

  Color _matchColor(double percent) {
    if (percent < 20) return const Color(0xFFF44336);
    if (percent < 40) return const Color(0xFFFF9800);
    if (percent < 60) return const Color(0xFFFFEB3B);
    if (percent < 80) return const Color(0xFF8BC34A);
    return const Color(0xFF4CAF50);
  }

  String _matchLabel(double percent) {
    final l10n = AppLocalizations.of(context)!;
    if (percent < 20) return l10n.matchPoor;
    if (percent < 40) return l10n.matchFair;
    if (percent < 60) return l10n.matchModerate;
    if (percent < 80) return l10n.matchGood;
    return l10n.matchGreat;
  }

  Set<String> _getMuscleGroupNames(Workout workout) {
    final groups = <String>{};
    for (final ex in workout.exercises) {
      for (final mg in ex.exercise.muscleGroups) {
        if (mg.intensity == MuscleGroupIntensity.primary) {
          groups.add(MuscleGroupUtils.getLabel(mg.group));
        }
      }
    }
    return groups;
  }

  Widget _buildQuickWorkoutCard() {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: AppColors.primary.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => const QuickWorkoutScreen(),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.bolt,
                  size: 30,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.quickWorkout,
                      style: AppTextStyles.h4.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppLocalizations.of(context)!.quickWorkoutDesc,
                      style: AppTextStyles.body2.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.play_arrow,
                color: AppColors.primary,
                size: 28,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        title: Text(
          AppLocalizations.of(context)!.selectWorkout,
          style: AppTextStyles.h4.copyWith(color: AppColors.textOnPrimary),
        ),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _buildContent(),
    );
  }

  Widget _buildContent() {
    final scored = _scoredWorkouts ?? [];

    final recommendedId = _recommendation?.workoutId;
    final recommended = recommendedId != null
        ? scored.where((s) => s.$1.id == recommendedId).firstOrNull
        : null;
    final query = _searchController.text.toLowerCase();
    final others = scored
        .where((s) => s.$1.id != recommendedId)
        .where((s) => query.isEmpty || s.$1.name.toLowerCase().contains(query))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        _buildQuickWorkoutCard(),
        const SizedBox(height: 8),
        if (scored.isEmpty) ...[
          const SizedBox(height: 16),
          Center(
            child: Column(
              children: [
                Icon(Icons.fitness_center, size: 48, color: AppColors.textHint),
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context)!.noSavedWorkoutsYet,
                  style: AppTextStyles.body1
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context)!.createInWorkshopOrQuick,
                  style: AppTextStyles.body2,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ] else ...[
          if (recommended != null) ...[
            _buildSectionHeader(AppLocalizations.of(context)!.recommendedForToday, AppColors.primary),
            const SizedBox(height: 8),
            _buildWorkoutCard(recommended.$1, recommended.$2,
                isRecommended: true),
            if (_recommendation?.overallReason.isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(
                    top: 8, bottom: 16, left: 4, right: 4),
                child: Text(
                  _recommendation!.overallReason,
                  style: AppTextStyles.caption.copyWith(
                    fontStyle: FontStyle.italic,
                    color: AppColors.textSecondary,
                  ),
                ),
              )
            else
              const SizedBox(height: 16),
          ],
          _buildSectionHeader(AppLocalizations.of(context)!.allWorkouts, AppColors.textSecondary),
          const SizedBox(height: 8),
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.searchWorkouts,
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 16),
          if (others.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  AppLocalizations.of(context)!.noWorkoutsFound,
                  style: AppTextStyles.body2
                      .copyWith(color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...others.map((entry) => _buildWorkoutCard(entry.$1, entry.$2)),
        ],
      ],
    );
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        title,
        style: AppTextStyles.body1.copyWith(
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildWorkoutCard(Workout workout, double matchPercent,
      {bool isRecommended = false}) {
    final color = _matchColor(matchPercent);
    final muscles = _getMuscleGroupNames(workout);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: isRecommended ? 4 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isRecommended
            ? BorderSide(
                color: AppColors.primary.withValues(alpha: 0.5), width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).pop();
          widget.onWorkoutSelected(workout);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: isRecommended
                          ? AppColors.primary.withValues(alpha: 0.15)
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.fitness_center,
                      size: 28,
                      color: isRecommended
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          workout.name,
                          style: AppTextStyles.h4.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocalizations.of(context)!.exercisesCount(workout.exercises.length),
                          style: AppTextStyles.body2,
                        ),
                      ],
                    ),
                  ),
                  _buildMatchBadge(matchPercent, color),
                ],
              ),
              if (muscles.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children:
                      muscles.take(6).map((m) => _buildMuscleChip(m)).toList(),
                ),
              ],
              const SizedBox(height: 16),
              _buildMatchBar(matchPercent, color),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _matchLabel(matchPercent),
                      style: AppTextStyles.body2.copyWith(
                          color: color, fontWeight: FontWeight.w500),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showWorkoutPreviewSheet(
                      context,
                      title: workout.name,
                      exercises: workout.exercises,
                    ),
                    icon: Icon(Icons.visibility_outlined,
                        size: 16, color: AppColors.textSecondary),
                    label: Text(
                      AppLocalizations.of(context)!.preview,
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textSecondary),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppColors.divider),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    children: [
                      Text(
                        AppLocalizations.of(context)!.start,
                        style: AppTextStyles.body2.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.play_arrow,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMatchBadge(double percent, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '${percent.round()}%',
        style: AppTextStyles.body2.copyWith(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
    );
  }

  Widget _buildMatchBar(double percent, Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: percent / 100,
        backgroundColor: color.withValues(alpha: 0.15),
        valueColor: AlwaysStoppedAnimation<Color>(color),
        minHeight: 20,
      ),
    );
  }

  Widget _buildMuscleChip(String muscle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        muscle,
        style: AppTextStyles.caption.copyWith(
          color: AppColors.primary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
