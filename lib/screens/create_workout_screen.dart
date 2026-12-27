import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../models/exercise.dart';
import '../models/workout.dart';
import '../utils/units.dart';
import '../utils/workout_format.dart';
import 'exercise_library_screen.dart';

class CreateWorkoutScreen extends StatefulWidget {
  final Workout? existingWorkout;

  const CreateWorkoutScreen({
    super.key,
    this.existingWorkout,
  });

  @override
  State<CreateWorkoutScreen> createState() => _CreateWorkoutScreenState();
}

class _CreateWorkoutScreenState extends State<CreateWorkoutScreen>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  List<WorkoutExercise> _workoutExercises = [];
  static const String _draftKey = 'workout_draft';
  bool _isDraft = false;
  Timer? _draftDebounceTimer;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.existingWorkout != null) {
      _nameController.text = widget.existingWorkout!.name;
      _workoutExercises = List.from(widget.existingWorkout!.exercises);
    } else {
      _loadDraft();
    }
    _nameController.addListener(_scheduleDraftSave);
  }

  @override
  void dispose() {
    _draftDebounceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _nameController.removeListener(_scheduleDraftSave);
    _nameController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _saveDraft();
    }
  }

  Future<void> _loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final draftJson = prefs.getString(_draftKey);

      if (draftJson != null && draftJson.isNotEmpty) {
        final draft = jsonDecode(draftJson);
        setState(() {
          _isDraft = true;
          _nameController.text = draft['name'] ?? '';
          _workoutExercises = (draft['exercises'] as List?)
                  ?.map((e) => WorkoutExercise.fromJson(e))
                  .toList() ??
              [];
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context)!.draftRestored),
              backgroundColor: AppColors.success,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error loading draft: $e');
    }
  }

  void _scheduleDraftSave() {
    _draftDebounceTimer?.cancel();
    _draftDebounceTimer = Timer(const Duration(seconds: 2), () {
      _saveDraft();
    });
  }

  Future<void> _saveDraft() async {
    if (widget.existingWorkout != null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final draft = {
        'name': _nameController.text,
        'exercises': _workoutExercises.map((e) => e.toJson()).toList(),
      };
      await prefs.setString(_draftKey, jsonEncode(draft));
    } catch (e) {
      debugPrint('Error saving draft: $e');
    }
  }

  Future<void> _clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
      _isDraft = false;
    } catch (e) {
      debugPrint('Error clearing draft: $e');
    }
  }

  void _addExercise() async {
    final selectedExercise = await showDialog<Exercise>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: ExerciseLibraryScreen(
          onExerciseSelected: (exercise) {
            Navigator.of(dialogContext).pop(exercise);
          },
        ),
      ),
    );

    if (selectedExercise != null && mounted) {
      _showExerciseConfigDialog(selectedExercise);
    }
  }

  void _showExerciseConfigDialog(Exercise exercise,
      [WorkoutExercise? existing]) async {
    final type = exercise.exerciseType;
    final setsController = TextEditingController(
      text: existing?.sets.toString() ?? '3',
    );
    final repsController = TextEditingController(
      text: existing?.targetReps.toString() ?? '10',
    );
    final units = Units.of(context, listen: false);
    final weightController = TextEditingController(
      text: existing != null ? units.weightValue(existing.weight) : '0',
    );
    final durationController = TextEditingController(
      text: existing?.targetDurationMinutes?.toString() ?? '30',
    );
    final caloriesController = TextEditingController(
      text: existing?.targetCalories?.round().toString() ?? '',
    );

    final result = await showDialog<WorkoutExercise>(
        context: context,
        builder: (dialogContext) => Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.75,
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.configureExercise(exercise.name),
                          style: AppTextStyles.h4,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: _buildExerciseTypeChip(type),
                        ),
                        const SizedBox(height: 20),
                        if (type == ExerciseType.cardio) ...[
                          TextFormField(
                            controller: durationController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)!.durationMinutes,
                              prefixIcon: const Icon(Icons.timer_outlined),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: caloriesController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)!
                                  .targetCaloriesOptional,
                              helperText: AppLocalizations.of(context)!
                                  .targetCaloriesHelper,
                              helperMaxLines: 3,
                              prefixIcon:
                                  const Icon(Icons.local_fire_department),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ] else ...[
                          TextFormField(
                            controller: setsController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)!.sets,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: repsController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)!.targetRepsLabel,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          if (type == ExerciseType.weightAndReps) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: weightController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText: AppLocalizations.of(context)!
                                    .weightWithUnit(units.weightLabel),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                style: OutlinedButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(AppLocalizations.of(context)!.cancel),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {
                                  final workoutExercise = WorkoutExercise(
                                    exercise: exercise,
                                    sets: type != ExerciseType.cardio
                                        ? int.tryParse(setsController.text) ?? 0
                                        : 1,
                                    targetReps: type != ExerciseType.cardio
                                        ? int.tryParse(repsController.text) ?? 0
                                        : 0,
                                    weight: type == ExerciseType.weightAndReps
                                        ? units.parseWeight(
                                                weightController.text,
                                                originalKg: existing?.weight) ??
                                            0
                                        : 0,
                                    targetDurationMinutes:
                                        type == ExerciseType.cardio
                                            ? int.tryParse(
                                                durationController.text)
                                            : null,
                                    targetCalories: type == ExerciseType.cardio
                                        ? switch (double.tryParse(
                                            caloriesController.text)) {
                                            final kcal? when kcal > 0 => kcal,
                                            _ => null,
                                          }
                                        : null,
                                    alternativeExercises:
                                        existing?.alternativeExercises ?? [],
                                  );
                                  Navigator.of(dialogContext)
                                      .pop(workoutExercise);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: AppColors.textOnPrimary,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(AppLocalizations.of(context)!.save),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ));

    if (result != null && mounted) {
      setState(() {
        if (existing != null) {
          final index = _workoutExercises.indexOf(existing);
          _workoutExercises[index] = result;
        } else {
          _workoutExercises.add(result);
        }
      });

      _saveDraft();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing != null
                ? AppLocalizations.of(context)!.exerciseUpdatedName(result.exercise.name)
                : AppLocalizations.of(context)!.exerciseAddedName(result.exercise.name),
          ),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildExerciseTypeChip(ExerciseType type) {
    switch (type) {
      case ExerciseType.weightAndReps:
        return Chip(
          avatar: const Icon(Icons.fitness_center, size: 16, color: Colors.white),
          label: Text(AppLocalizations.of(context)!.typeWeightReps,
              style: const TextStyle(color: Colors.white, fontSize: 12)),
          backgroundColor: AppColors.primary,
        );
      case ExerciseType.repsOnly:
        return Chip(
          avatar: const Icon(Icons.repeat, size: 16, color: Colors.white),
          label: Text(AppLocalizations.of(context)!.typeRepsOnly,
              style: const TextStyle(color: Colors.white, fontSize: 12)),
          backgroundColor: AppColors.warning,
        );
      case ExerciseType.cardio:
        return Chip(
          avatar: const Icon(Icons.directions_walk, size: 16, color: Colors.white),
          label: Text(AppLocalizations.of(context)!.typeCardio,
              style: const TextStyle(color: Colors.white, fontSize: 12)),
          backgroundColor: AppColors.success,
        );
    }
  }

  void _addAlternativeExercise(
      WorkoutExercise workoutExercise, int index) async {
    final selectedExercise = await showDialog<Exercise>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: ExerciseLibraryScreen(
          onExerciseSelected: (exercise) {
            Navigator.of(dialogContext).pop(exercise);
          },
        ),
      ),
    );

    if (selectedExercise != null && mounted) {
      final alreadyAdded = workoutExercise.alternativeExercises
          .any((e) => e.id == selectedExercise.id);
      final isSameAsMain =
          workoutExercise.exercise.id == selectedExercise.id;

      if (alreadyAdded || isSameAsMain) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.exerciseAlreadyInList),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }

      setState(() {
        _workoutExercises[index] = workoutExercise.copyWith(
          alternativeExercises: [
            ...workoutExercise.alternativeExercises,
            selectedExercise,
          ],
        );
      });

      _saveDraft();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.alternativeAdded(selectedExercise.name)),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _saveWorkout() async {
    if (_formKey.currentState!.validate() && _workoutExercises.isNotEmpty) {
      final workout = Workout(
        id: widget.existingWorkout?.id ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        name: _nameController.text,
        exercises: _workoutExercises,
        createdAt: widget.existingWorkout?.createdAt ?? DateTime.now(),
        userId: widget.existingWorkout?.userId,
        sourcePublicId: widget.existingWorkout?.sourcePublicId,
      );

      await _clearDraft();
      if (mounted) {
        Navigator.of(context).pop(workout);
      }
    } else if (_workoutExercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.addAtLeastOneExercise),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.existingWorkout != null
                  ? AppLocalizations.of(context)!.editWorkout
                  : AppLocalizations.of(context)!.createWorkout,
              style: AppTextStyles.h4.copyWith(color: AppColors.textOnPrimary),
            ),
            if (_isDraft)
              Text(
                AppLocalizations.of(context)!.draft,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textOnPrimary.withValues(alpha: 0.7),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _saveWorkout,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            _buildAddExerciseButton(),
            Container(
              padding: const EdgeInsets.all(16),
              color: AppColors.surface,
              child: TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.workoutName,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return AppLocalizations.of(context)!.errorFieldRequired;
                  }
                  return null;
                },
              ),
            ),
            Expanded(
              child: _workoutExercises.isEmpty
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
                            AppLocalizations.of(context)!.noExercisesAddedYet,
                            style: AppTextStyles.body1.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppLocalizations.of(context)!.tapPlusToAddExercises,
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: EdgeInsets.only(
                        left: 16,
                        right: 16,
                        top: 16,
                        bottom: 16 + MediaQuery.of(context).padding.bottom,
                      ),
                      itemCount: _workoutExercises.length,
                      onReorderItem: (oldIndex, newIndex) {
                        setState(() {
                          final item = _workoutExercises.removeAt(oldIndex);
                          _workoutExercises.insert(newIndex, item);
                        });
                        _saveDraft();
                      },
                      itemBuilder: (context, index) {
                        final workoutExercise = _workoutExercises[index];
                        return _buildExerciseCard(workoutExercise, index,
                            key: ValueKey(workoutExercise.exercise.id));
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _exerciseSubtitle(WorkoutExercise we) {
    switch (we.exercise.exerciseType) {
      case ExerciseType.cardio:
        final l10n = AppLocalizations.of(context)!;
        return formatCardioTarget(l10n, we) ?? l10n.minutesShort(0);
      case ExerciseType.repsOnly:
      case ExerciseType.weightAndReps:
        return formatSetsRepsWeight(AppLocalizations.of(context)!, Units.of(context),
            sets: we.sets,
            reps: we.targetReps,
            weightKg: we.exercise.exerciseType == ExerciseType.weightAndReps
                ? we.weight
                : 0);
    }
  }

  Widget _buildExerciseCard(WorkoutExercise workoutExercise, int index,
      {required Key key}) {
    Color difficultyColor;
    switch (workoutExercise.exercise.difficulty) {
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
      key: key,
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.all(12),
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.drag_handle, color: AppColors.textSecondary),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: difficultyColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.fitness_center,
                    color: difficultyColor,
                  ),
                ),
              ],
            ),
            title: Text(
              workoutExercise.exercise.name,
              style: AppTextStyles.body1.copyWith(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              _exerciseSubtitle(workoutExercise),
              style: AppTextStyles.body2,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: AppLocalizations.of(context)!.editExercise,
                  onPressed: () => _showExerciseConfigDialog(
                      workoutExercise.exercise, workoutExercise),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: AppLocalizations.of(context)!.deleteExercise,
                  onPressed: () {
                    setState(() {
                      _workoutExercises.removeAt(index);
                    });
                    _saveDraft();
                  },
                ),
              ],
            ),
          ),
          if (workoutExercise.alternativeExercises.isNotEmpty)
            Container(
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.05),
                border: Border(
                  top: BorderSide(
                    color: AppColors.textSecondary.withValues(alpha: 0.2),
                  ),
                ),
              ),
              child: Column(
                children: workoutExercise.alternativeExercises
                    .asMap()
                    .entries
                    .map((entry) {
                  final altIndex = entry.key;
                  final alt = entry.value;
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.swap_horiz,
                            size: 16, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context)!.alternativeN(altIndex + 1, alt.name),
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            final newList = List<Exercise>.from(
                                workoutExercise.alternativeExercises)
                              ..removeAt(altIndex);
                            setState(() {
                              _workoutExercises[index] =
                                  workoutExercise.copyWith(
                                alternativeExercises: newList,
                              );
                            });
                            _saveDraft();
                          },
                          child: Icon(Icons.close,
                              size: 16,
                              color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () =>
                    _addAlternativeExercise(workoutExercise, index),
                icon: const Icon(Icons.add, size: 18),
                label: Text(
                  AppLocalizations.of(context)!.addAlternative,
                  style: AppTextStyles.caption,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddExerciseButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _addExercise,
          icon: Icon(Icons.add, color: AppColors.textOnPrimary),
          label: Text(AppLocalizations.of(context)!.addExercise),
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
}
