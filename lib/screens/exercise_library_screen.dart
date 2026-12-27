import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../models/exercise.dart';
import '../services/data_manager.dart';
import '../utils/muscle_group_utils.dart';
import 'create_exercise_screen.dart';

class ExerciseLibraryScreen extends StatefulWidget {
  final Function(Exercise)? onExerciseSelected;

  final bool embedded;

  const ExerciseLibraryScreen({
    super.key,
    this.onExerciseSelected,
    this.embedded = false,
  });

  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final _dataManager = DataManager();
  List<Exercise> _filteredExercises = [];
  MuscleGroup? _primaryFilter;
  MuscleGroup? _secondaryFilter;
  MuscleGroup? _stabilizerFilter;

  @override
  void initState() {
    super.initState();
    _loadExercises();
    _dataManager.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    _dataManager.removeListener(_onDataChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) _applyFilters();
  }

  void _loadExercises() {
    _filteredExercises = List.from(_dataManager.exercises);
  }

  void _applyFilters() {
    final query = _searchController.text;
    setState(() {
      _filteredExercises = _dataManager.exercises.where((exercise) {
        if (query.isNotEmpty &&
            !exercise.name.toLowerCase().contains(query.toLowerCase())) {
          return false;
        }
        if (_primaryFilter != null) {
          final hasPrimary = exercise.muscleGroups.any(
            (mg) =>
                mg.intensity == MuscleGroupIntensity.primary &&
                mg.group == _primaryFilter,
          );
          if (!hasPrimary) return false;
        }
        if (_secondaryFilter != null) {
          final hasSecondary = exercise.muscleGroups.any(
            (mg) =>
                mg.intensity == MuscleGroupIntensity.secondary &&
                mg.group == _secondaryFilter,
          );
          if (!hasSecondary) return false;
        }
        if (_stabilizerFilter != null) {
          final hasStabilizer = exercise.muscleGroups.any(
            (mg) =>
                mg.intensity == MuscleGroupIntensity.stabilizer &&
                mg.group == _stabilizerFilter,
          );
          if (!hasStabilizer) return false;
        }
        return true;
      }).toList();
    });
  }

  void _filterExercises(String query) => _applyFilters();

  void _showCreateExerciseDialog() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => CreateExerciseScreen(
          onExerciseCreated: (exercise) {
            _dataManager.addExercise(exercise);
            setState(() {
              _filteredExercises = List.from(_dataManager.exercises);
            });
          },
        ),
      ),
    );
  }

  Widget _buildMuscleGroupFilters() {
    final l10n = AppLocalizations.of(context)!;
    final items = [
      DropdownMenuItem<MuscleGroup>(value: null, child: Text(l10n.any)),
      ...MuscleGroup.values.map(
        (g) => DropdownMenuItem<MuscleGroup>(
          value: g,
          child: Text(MuscleGroupUtils.getLabel(g)),
        ),
      ),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      color: AppColors.surface,
      child: Row(
        children: [
          Expanded(
            child: _buildFilterDropdown(
              label: l10n.primaryMuscle,
              value: _primaryFilter,
              items: items,
              color: AppColors.primary,
              onChanged: (v) {
                _primaryFilter = v;
                _applyFilters();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildFilterDropdown(
              label: l10n.secondaryMuscle,
              value: _secondaryFilter,
              items: items,
              color: AppColors.warning,
              onChanged: (v) {
                _secondaryFilter = v;
                _applyFilters();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildFilterDropdown(
              label: l10n.stabilizerMuscle,
              value: _stabilizerFilter,
              items: items,
              color: AppColors.textSecondary,
              onChanged: (v) {
                _stabilizerFilter = v;
                _applyFilters();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterDropdown({
    required String label,
    required MuscleGroup? value,
    required List<DropdownMenuItem<MuscleGroup>> items,
    required Color color,
    required ValueChanged<MuscleGroup?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.caption.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: value != null ? color : AppColors.background,
              width: value != null ? 1.5 : 1,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<MuscleGroup>(
              value: value,
              isExpanded: true,
              isDense: true,
              style: AppTextStyles.caption,
              items: items,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCreateExerciseButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _showCreateExerciseDialog,
          icon: Icon(Icons.add, color: AppColors.textOnPrimary),
          label: Text(AppLocalizations.of(context)!.createExercise),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.textOnPrimary,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent();
    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        title: Text(
          AppLocalizations.of(context)!.exerciseLibrary,
          style: AppTextStyles.h4.copyWith(color: AppColors.textOnPrimary),
        ),
      ),
      body: content,
    );
  }

  Widget _buildContent() {
    return Column(
      children: [
        _buildCreateExerciseButton(),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          color: AppColors.surface,
          child: TextField(
            controller: _searchController,
            onChanged: _filterExercises,
            decoration: InputDecoration(
              hintText: '${AppLocalizations.of(context)!.search}...',
              hintStyle: AppTextStyles.body2,
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: AppColors.background,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ),
        _buildMuscleGroupFilters(),
        Expanded(
          child: _filteredExercises.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.fitness_center_outlined,
                        size: 64,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        AppLocalizations.of(context)!.noExercisesFound,
                        style: AppTextStyles.body1.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _filteredExercises.length,
                  itemBuilder: (context, index) {
                    final exercise = _filteredExercises[index];
                    return _buildExerciseCard(exercise);
                  },
                ),
        ),
      ],
    );
  }

  void _showEditExerciseDialog(Exercise exercise) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => CreateExerciseScreen(
          existingExercise: exercise,
          onExerciseCreated: (updatedExercise) {
            _dataManager.updateExercise(updatedExercise);
            setState(() {
              _filteredExercises = List.from(_dataManager.exercises);
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    AppLocalizations.of(
                      context,
                    )!.exerciseUpdated(updatedExercise.name),
                  ),
                  backgroundColor: AppColors.success,
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  void _deleteExercise(Exercise exercise) async {
    final isUsed = _dataManager.isExerciseUsed(exercise.id);

    if (isUsed) {
      final shouldDelete = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.exerciseInUse),
          content: Text(
            AppLocalizations.of(context)!.exerciseInUseConfirm(exercise.name),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: Text(AppLocalizations.of(context)!.delete),
            ),
          ],
        ),
      );

      if (shouldDelete != true) return;
    } else {
      final shouldDelete = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.deleteExerciseTitle),
          content: Text(
            AppLocalizations.of(context)!.deleteExerciseConfirm(exercise.name),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: Text(AppLocalizations.of(context)!.delete),
            ),
          ],
        ),
      );

      if (shouldDelete != true) return;
    }

    _dataManager.removeExercise(exercise.id);
    setState(() {
      _filteredExercises = List.from(_dataManager.exercises);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.exerciseDeleted(exercise.name),
          ),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildExerciseCard(Exercise exercise) {
    Color difficultyColor;
    switch (exercise.difficulty) {
      case ExerciseDifficulty.easy:
        difficultyColor = AppColors.success;
        break;
      case ExerciseDifficulty.medium:
        difficultyColor = AppColors.warning;
        break;
      case ExerciseDifficulty.hard:
        difficultyColor = AppColors.error;
        break;
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: difficultyColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.fitness_center, color: difficultyColor, size: 24),
        ),
        title: Text(
          exercise.name,
          style: AppTextStyles.body1.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(exercise.description, style: AppTextStyles.body2),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              color: AppColors.primary,
              onPressed: () => _showEditExerciseDialog(exercise),
              tooltip: AppLocalizations.of(context)!.edit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              color: AppColors.error,
              onPressed: () => _deleteExercise(exercise),
              tooltip: AppLocalizations.of(context)!.delete,
            ),
            if (widget.onExerciseSelected != null)
              const Icon(Icons.add_circle_outline),
          ],
        ),
        onTap: () {
          final onSelected = widget.onExerciseSelected;
          if (onSelected != null) {
            onSelected(exercise);
          } else {
            _showEditExerciseDialog(exercise);
          }
        },
      ),
    );
  }
}
