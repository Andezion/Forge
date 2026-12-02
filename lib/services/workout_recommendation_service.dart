import 'package:flutter/foundation.dart';
import '../l10n/l10n.dart';
import '../models/workout.dart';
import '../models/workout_recommendation.dart';
import '../models/workout_history.dart';
import '../models/wellness_entry.dart';
import '../models/user.dart';
import '../models/exercise.dart';
import '../models/injury_assessment.dart';
import 'progression_service.dart';
import 'wellness_service.dart';
import 'data_manager.dart';
import 'profile_service.dart';
import 'muscle_recovery_tracker.dart';
import 'muscle_balance_service.dart';

class WorkoutRecommendationService extends ChangeNotifier {
  final ProgressionService _progressionService = ProgressionService();
  final WellnessService _wellnessService;
  final DataManager _dataManager;
  final ProfileService _profileService;
  final MuscleRecoveryTracker _recoveryTracker = MuscleRecoveryTracker();
  final MuscleBalanceService _muscleBalanceService = MuscleBalanceService();

  WorkoutRecommendation? _todaysRecommendation;
  DateTime? _lastRecommendationDate;

  WorkoutRecommendationService({
    required WellnessService wellnessService,
    required DataManager dataManager,
    required ProfileService profileService,
  })  : _wellnessService = wellnessService,
        _dataManager = dataManager,
        _profileService = profileService;

  WorkoutRecommendation? get todaysRecommendation => _todaysRecommendation;

  Future<WorkoutRecommendation?> generateTodaysRecommendation() async {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);

    if (_lastRecommendationDate != null &&
        _lastRecommendationDate!.year == todayDate.year &&
        _lastRecommendationDate!.month == todayDate.month &&
        _lastRecommendationDate!.day == todayDate.day &&
        _todaysRecommendation != null) {
      return _todaysRecommendation;
    }

    final workouts = _dataManager.workouts;
    if (workouts.isEmpty) {
      return null;
    }

    final histories = _dataManager.workoutHistory;
    final recentWellness = _wellnessService.entries;

    await _profileService.load();
    final goals = _profileService.goals
        .map((g) => TrainingGoal.values.firstWhere((e) => e.name == g,
            orElse: () => TrainingGoal.generalFitness))
        .toList();
    final experience = _profileService.experienceLevel != null
        ? ExperienceLevel.values.firstWhere(
            (e) => e.name == _profileService.experienceLevel,
            orElse: () => ExperienceLevel.intermediate)
        : ExperienceLevel.intermediate;
    final intensity = _profileService.preferredIntensity != null
        ? TrainingIntensity.values.firstWhere(
            (e) => e.name == _profileService.preferredIntensity,
            orElse: () => TrainingIntensity.moderate)
        : TrainingIntensity.moderate;

    final gender = _profileService.gender != null
        ? Gender.values.firstWhere((e) => e.name == _profileService.gender,
            orElse: () => Gender.other)
        : null;
    final sessionDuration = _profileService.sessionDuration != null
        ? SessionDuration.values.firstWhere(
            (e) => e.name == _profileService.sessionDuration,
            orElse: () => SessionDuration.sixtyMin)
        : null;

    final profile = UserProfile(
      goals: goals,
      experienceLevel: experience,
      trainingFocus: _profileService.trainingFocus,
      preferredIntensity: intensity,
      age: _profileService.age,
      weightKg: _profileService.weightKg,
      yearsTraining: _profileService.yearsTraining,
      gender: gender,
      trainingDaysPerWeek: _profileService.trainingDaysPerWeek,
      sessionDuration: sessionDuration,
      injuries: _profileService.injuries,
      injuryMuscleCoefficients: _profileService.injuryMuscleCoefficients,
    );

    final factors = _analyzeFactors(histories, recentWellness, profile);

    final selectedWorkout = _selectBestWorkout(workouts, histories, factors);

    final adjustedResult = await _progressionService.suggestNextWorkout(
      selectedWorkout,
      histories,
      profile: profile,
      dropContraindicated: true,
    );

    final adjustedWorkout = adjustedResult['workout'] as Workout;
    final reasons = adjustedResult['reasons'] as Map<String, String>;
    final needsDeload = adjustedResult['needsDeload'] as bool;

    final level = _determineLevel(factors, needsDeload);

    final exerciseRecommendations = <ExerciseRecommendation>[];
    for (var exercise in adjustedWorkout.exercises) {
      final reason = reasons[exercise.exercise.id] ?? L10n.current.standardProgression;
      final confidence = _calculateExerciseConfidence(
        exercise.exercise.id,
        histories,
        factors,
      );

      exerciseRecommendations.add(ExerciseRecommendation(
        exercise: exercise,
        reason: reason,
        confidenceScore: confidence,
      ));
    }

    final overallReason = _buildOverallReason(factors, level, needsDeload);

    final overallConfidence = exerciseRecommendations.isEmpty
        ? 0.5
        : exerciseRecommendations
                .map((e) => e.confidenceScore)
                .reduce((a, b) => a + b) /
            exerciseRecommendations.length;

    _todaysRecommendation = WorkoutRecommendation(
      workoutId: adjustedWorkout.id,
      workoutName: adjustedWorkout.name,
      exercises: exerciseRecommendations,
      level: level,
      overallReason: overallReason,
      generatedAt: today,
      overallConfidence: overallConfidence,
      factors: factors,
    );

    _lastRecommendationDate = todayDate;
    notifyListeners();

    return _todaysRecommendation;
  }

  Map<String, dynamic> _analyzeFactors(
    List<WorkoutHistory> histories,
    List<WellnessEntry> wellness,
    UserProfile profile,
  ) {
    final factors = <String, dynamic>{};

    final lastWorkout = histories.isNotEmpty ? histories.last.date : null;
    final daysSinceLastWorkout = lastWorkout != null
        ? DateTime.now().difference(lastWorkout).inDays
        : 14;
    factors['daysSinceLastWorkout'] = daysSinceLastWorkout;

    final daysSinceTraining = _recoveryTracker.calculateDaysSinceLastTraining(
        histories,
        currentExercises: _buildCurrentExercisesMap());
    final recoveryPriorities =
        _recoveryTracker.calculateRecoveryPriority(daysSinceTraining);

    factors['daysSinceTraining'] = daysSinceTraining;
    factors['recoveryPriorities'] = recoveryPriorities;
    factors['musclesToTrain'] =
        _recoveryTracker.getMusclesToTrain(recoveryPriorities);
    factors['musclesToRest'] =
        _recoveryTracker.getMusclesToRest(recoveryPriorities);

    if (wellness.isNotEmpty) {
      final latest = wellness.last;
      final avgScore = latest.averageScore;

      final energy = latest.answers['Energy'] ?? 3;
      final mood = latest.answers['Mood'] ?? 3;
      final tiredness = latest.answers['Tiredness'] ?? 3;
      final stress = latest.answers['Stress'] ?? 3;
      final muscleSoreness = latest.answers['Muscle soreness'] ?? 3;

      factors['wellnessAverage'] = avgScore;
      factors['energy'] = energy;
      factors['mood'] = mood;
      factors['tiredness'] = tiredness;
      factors['stress'] = stress;
      factors['muscleSoreness'] = muscleSoreness;

      final readiness = ((energy +
                  mood +
                  (5 - tiredness) +
                  (5 - stress) +
                  (5 - muscleSoreness)) /
              25.0)
          .clamp(0.0, 1.0);
      factors['readiness'] = readiness;
    } else {
      factors['wellnessAverage'] = 3.0;
      factors['readiness'] = 0.6;
    }

    if (histories.isNotEmpty) {
      final last30Days = histories.where((h) {
        final diff = DateTime.now().difference(h.date).inDays;
        return diff <= 30;
      }).toList();

      factors['workoutsLast30Days'] = last30Days.length;
      factors['avgWorkoutsPerWeek'] =
          (last30Days.length / 4.3).toStringAsFixed(1);
    } else {
      factors['workoutsLast30Days'] = 0;
      factors['avgWorkoutsPerWeek'] = '0.0';
    }

    final needsDeload = _progressionService.shouldDeload(histories);
    factors['needsDeload'] = needsDeload;

    factors['experienceLevel'] = profile.experienceLevel.name;
    factors['preferredIntensity'] = profile.preferredIntensity.name;
    factors['age'] = profile.age ?? 30;
    factors['trainingFocus'] = profile.trainingFocus;
    factors['gender'] = profile.gender?.name;
    factors['injuries'] = profile.injuries;
    factors['injuryMuscleCoefficients'] = profile.injuryMuscleCoefficients;
    factors['sessionDuration'] = profile.sessionDuration;
    factors['trainingDaysPerWeek'] = profile.trainingDaysPerWeek ?? 3;

    if (histories.isNotEmpty) {
      final last7Days = histories.where((h) {
        return DateTime.now().difference(h.date).inDays <= 7;
      }).length;
      final targetDays = profile.trainingDaysPerWeek ?? 3;
      factors['workoutsLast7Days'] = last7Days;
      factors['remainingSessionsThisWeek'] = targetDays - last7Days;
    } else {
      factors['workoutsLast7Days'] = 0;
      factors['remainingSessionsThisWeek'] = (profile.trainingDaysPerWeek ?? 3);
    }

    return factors;
  }

  double _scoreWorkout(Workout workout, Map<String, dynamic> factors) {
    double score = 0.0;

    final recoveryPriorities =
        factors['recoveryPriorities'] as Map<MuscleGroup, double>;
    final musclesToTrain = factors['musclesToTrain'] as List<MuscleGroup>;
    final musclesToRest = factors['musclesToRest'] as List<MuscleGroup>;

    final allMuscleGroups = <MuscleGroupTag>[];
    for (var exercise in workout.exercises) {
      allMuscleGroups.addAll(exercise.exercise.muscleGroups);
    }

    final recoveryScore = _recoveryTracker.calculateWorkoutPriority(
      allMuscleGroups,
      recoveryPriorities,
    );
    score += recoveryScore * 100;

    int trainableCount = 0;
    int restingCount = 0;
    for (var muscleTag in allMuscleGroups) {
      if (musclesToTrain.contains(muscleTag.group)) {
        trainableCount += muscleTag.score;
      }
      if (musclesToRest.contains(muscleTag.group)) {
        restingCount += muscleTag.score;
      }
    }
    score += trainableCount * 5.0;
    score -= restingCount * 10.0;

    final readiness = factors['readiness'] as double;
    final exerciseCount = workout.exercises.length;

    final sessionDuration = factors['sessionDuration'] as SessionDuration?;
    if (sessionDuration != null) {
      final (minEx, maxEx) = sessionDuration.exerciseRange;
      if (exerciseCount >= minEx && exerciseCount <= maxEx) {
        score += 30.0;
      } else if (exerciseCount >= minEx - 1 && exerciseCount <= maxEx + 1) {
        score += 15.0;
      } else if (exerciseCount > maxEx) {
        score -= (exerciseCount - maxEx) * 8.0;
      } else {
        score -= (minEx - exerciseCount) * 4.0;
      }
    } else {
      if (exerciseCount >= 8) {
        score += 30.0;
      } else if (exerciseCount >= 6) {
        score += 15.0;
      } else if (exerciseCount >= 4) {
        score += 5.0;
      }
    }

    if (readiness < 0.5) {
      if (exerciseCount <= 4) score += 15.0;
      if (exerciseCount >= 8) score -= 15.0;
    } else if (readiness >= 0.7) {
      if (exerciseCount >= 8) {
        score += 10.0;
      } else if (exerciseCount >= 6) {
        score += 5.0;
      }
    }

    final injuryCoefs =
        factors['injuryMuscleCoefficients'] as Map<MuscleGroup, double>? ??
            const {};
    if (injuryCoefs.isNotEmpty) {
      for (var exercise in workout.exercises) {
        final k = InjuryCoefficients.forExercise(exercise.exercise, injuryCoefs);
        score -= (1.0 - k) * 40.0;
        if (InjuryCoefficients.isContraindicated(k)) score -= 30.0;
      }
    }

    final trainingFocus = factors['trainingFocus'] as List<String>? ?? [];
    if (trainingFocus.isNotEmpty) {
      final focusPriorities =
          _muscleBalanceService.getMuscleGroupPriorities(trainingFocus);
      if (focusPriorities.isNotEmpty) {
        final focusScore = _muscleBalanceService.evaluateWorkoutForGoals(
          workout,
          trainingFocus,
        );
        score += focusScore * 50.0;
      }
    }

    return score;
  }

  Workout _selectBestWorkout(
    List<Workout> workouts,
    List<WorkoutHistory> histories,
    Map<String, dynamic> factors,
  ) {
    if (workouts.isEmpty) {
      throw Exception('No workouts available');
    }

    if (workouts.length == 1) {
      return workouts.first;
    }

    final lastWorkoutIds =
        histories.reversed.take(3).map((h) => h.session.workoutId).toList();

    final freshWorkouts =
        workouts.where((w) => !lastWorkoutIds.contains(w.id)).toList();

    final workoutsToConsider =
        freshWorkouts.isNotEmpty ? freshWorkouts : workouts;

    final workoutScores = <Workout, double>{};
    for (var workout in workoutsToConsider) {
      workoutScores[workout] = _scoreWorkout(workout, factors);
    }

    final sortedWorkouts = workoutScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (sortedWorkouts.isEmpty) {
      return workouts.first;
    }

    return sortedWorkouts.first.key;
  }

  Future<List<(Workout, double)>> scoreAllWorkoutsForToday() async {
    final workouts = _dataManager.workouts;
    if (workouts.isEmpty) return [];

    final histories = _dataManager.workoutHistory;
    final recentWellness = _wellnessService.entries;

    await _profileService.load();
    final goals = _profileService.goals
        .map((g) => TrainingGoal.values.firstWhere((e) => e.name == g,
            orElse: () => TrainingGoal.generalFitness))
        .toList();
    final experience = _profileService.experienceLevel != null
        ? ExperienceLevel.values.firstWhere(
            (e) => e.name == _profileService.experienceLevel,
            orElse: () => ExperienceLevel.intermediate)
        : ExperienceLevel.intermediate;
    final intensity = _profileService.preferredIntensity != null
        ? TrainingIntensity.values.firstWhere(
            (e) => e.name == _profileService.preferredIntensity,
            orElse: () => TrainingIntensity.moderate)
        : TrainingIntensity.moderate;
    final gender = _profileService.gender != null
        ? Gender.values.firstWhere((e) => e.name == _profileService.gender,
            orElse: () => Gender.other)
        : null;
    final sessionDuration = _profileService.sessionDuration != null
        ? SessionDuration.values.firstWhere(
            (e) => e.name == _profileService.sessionDuration,
            orElse: () => SessionDuration.sixtyMin)
        : null;

    final profile = UserProfile(
      goals: goals,
      experienceLevel: experience,
      trainingFocus: _profileService.trainingFocus,
      preferredIntensity: intensity,
      age: _profileService.age,
      weightKg: _profileService.weightKg,
      yearsTraining: _profileService.yearsTraining,
      gender: gender,
      trainingDaysPerWeek: _profileService.trainingDaysPerWeek,
      sessionDuration: sessionDuration,
      injuries: _profileService.injuries,
      injuryMuscleCoefficients: _profileService.injuryMuscleCoefficients,
    );

    final factors = _analyzeFactors(histories, recentWellness, profile);

    final rawScores = <Workout, double>{};
    for (final workout in workouts) {
      rawScores[workout] = _scoreWorkout(workout, factors);
    }

    final scores = rawScores.values.toList();
    final maxScore = scores.reduce((a, b) => a > b ? a : b);
    final minScore = scores.reduce((a, b) => a < b ? a : b);
    final range = maxScore - minScore;

    final readiness = factors['readiness'] as double;

    final result = <(Workout, double)>[];
    for (final workout in workouts) {
      double normalized;
      if (range < 0.01) {
        normalized = 50 + readiness * 30;
      } else {
        final position = (rawScores[workout]! - minScore) / range;
        normalized = 30 + position * 60 + readiness * 10;
      }
      result.add((workout, normalized.clamp(0, 100)));
    }

    result.sort((a, b) => b.$2.compareTo(a.$2));
    return result;
  }

  RecommendationLevel _determineLevel(
    Map<String, dynamic> factors,
    bool needsDeload,
  ) {
    if (needsDeload) {
      return RecommendationLevel.light;
    }

    final readiness = factors['readiness'] as double;
    final daysSince = factors['daysSinceLastWorkout'] as int;

    if (daysSince < 1) {
      return RecommendationLevel.rest;
    }

    if (readiness < 0.4) {
      return RecommendationLevel.rest;
    }

    final muscleSoreness = factors['muscleSoreness'] as int? ?? 3;
    final tiredness = factors['tiredness'] as int? ?? 3;

    if (muscleSoreness >= 4 && tiredness >= 4) {
      return RecommendationLevel.rest;
    }

    final remaining = factors['remainingSessionsThisWeek'] as int? ?? 0;
    final onSchedule = remaining > 0;

    if (readiness >= 0.75 && daysSince >= 2) {
      return RecommendationLevel.intense;
    } else if (readiness >= 0.6 || (onSchedule && readiness >= 0.5)) {
      return RecommendationLevel.moderate;
    } else {
      return RecommendationLevel.light;
    }
  }

  double _calculateExerciseConfidence(
    String exerciseId,
    List<WorkoutHistory> histories,
    Map<String, dynamic> factors,
  ) {
    double confidence = 0.5;

    int timesPerformed = 0;
    for (var h in histories) {
      for (var er in h.session.exerciseResults) {
        if (er.exercise.id == exerciseId) {
          timesPerformed++;
        }
      }
    }

    if (timesPerformed >= 10) {
      confidence += 0.3;
    } else if (timesPerformed >= 5) {
      confidence += 0.2;
    } else if (timesPerformed >= 2) {
      confidence += 0.1;
    }

    final readiness = factors['readiness'] as double;
    confidence += (readiness - 0.5) * 0.4;

    return confidence.clamp(0.0, 1.0);
  }

  String _buildOverallReason(
    Map<String, dynamic> factors,
    RecommendationLevel level,
    bool needsDeload,
  ) {
    final reasons = <String>[];

    if (needsDeload) {
      reasons.add(L10n.current.reasonDeloadRecommended);
    }

    final readiness = factors['readiness'] as double;
    final daysSince = factors['daysSinceLastWorkout'] as int;

    final musclesToTrain = factors['musclesToTrain'] as List<MuscleGroup>;
    final musclesToRest = factors['musclesToRest'] as List<MuscleGroup>;
    final daysSinceTraining =
        factors['daysSinceTraining'] as Map<MuscleGroup, int>;

    if (level == RecommendationLevel.rest) {
      if (daysSince < 1) {
        reasons.add(L10n.current.reasonRestTrainedYesterday);
      } else if (readiness < 0.4) {
        reasons.add(L10n.current.reasonRestWellness);
      } else {
        reasons.add(L10n.current.reasonRestOverall);
      }
    } else {
      if (readiness >= 0.75) {
        reasons.add(L10n.current.reasonHighReadiness);
      } else if (readiness >= 0.6) {
        reasons.add(L10n.current.reasonGoodReadiness);
      } else {
        reasons.add(L10n.current.reasonLightTraining);
      }

      if (daysSince >= 3) {
        reasons.add(L10n.current.reasonDaysSinceWorkout(daysSince));
      } else if (daysSince >= 2) {
        reasons.add(L10n.current.reasonWellRecovered);
      } else if (daysSince == 1) {
        reasons.add(L10n.current.reasonOneDayRecovery);
      }

      if (musclesToTrain.isNotEmpty) {
        final topMuscles = musclesToTrain.take(2).map((m) {
          final days = daysSinceTraining[m] ?? 0;
          return '${MuscleRecoveryTracker.getMuscleGroupDisplayName(m)} (${L10n.current.durationDaysCount(days)})';
        }).join(', ');
        reasons.add(L10n.current.reasonReadyToTrain(topMuscles));
      }

      if (musclesToRest.isNotEmpty) {
        final restingMuscles = musclesToRest.take(2).map((m) {
          return MuscleRecoveryTracker.getMuscleGroupDisplayName(m);
        }).join(', ');
        reasons.add(L10n.current.reasonRequireRest(restingMuscles));
      }
    }

    final muscleSoreness = factors['muscleSoreness'] as int? ?? 3;
    if (muscleSoreness >= 4) {
      reasons.add(L10n.current.reasonHighSoreness);
    }

    final energy = factors['energy'] as int? ?? 3;
    if (energy <= 2) {
      reasons.add(L10n.current.reasonLowEnergy);
    } else if (energy >= 4) {
      reasons.add(L10n.current.reasonGoodEnergy);
    }

    return '${reasons.join('. ')}.';
  }

  bool shouldRestToday(Map<String, dynamic> factors) {
    final readiness = factors['readiness'] as double;
    final daysSince = factors['daysSinceLastWorkout'] as int;

    if (daysSince < 1) return true;
    if (readiness < 0.4) return true;

    final muscleSoreness = factors['muscleSoreness'] as int? ?? 3;
    final tiredness = factors['tiredness'] as int? ?? 3;

    if (muscleSoreness >= 4 && tiredness >= 4) return true;

    return false;
  }

  void clearTodaysRecommendation() {
    _todaysRecommendation = null;
    _lastRecommendationDate = null;
    notifyListeners();
  }

  Future<WorkoutRecommendation?> regenerateRecommendation() async {
    _lastRecommendationDate = null;
    return await generateTodaysRecommendation();
  }

  Map<String, Exercise> _buildCurrentExercisesMap() {
    return {for (var e in _dataManager.exercises) e.id: e};
  }

  Map<MuscleGroup, String> getMuscleRecoveryStatus() {
    final histories = _dataManager.workoutHistory;
    final daysSinceTraining = _recoveryTracker.calculateDaysSinceLastTraining(
        histories,
        currentExercises: _buildCurrentExercisesMap());
    return _recoveryTracker.getRecoveryRecommendations(daysSinceTraining);
  }

  Map<MuscleGroup, double> getMuscleRecoveryPriorities() {
    final histories = _dataManager.workoutHistory;
    final daysSinceTraining = _recoveryTracker.calculateDaysSinceLastTraining(
        histories,
        currentExercises: _buildCurrentExercisesMap());
    return _recoveryTracker.calculateRecoveryPriority(daysSinceTraining);
  }

  Map<MuscleGroup, int> getDaysSinceLastTraining() {
    final histories = _dataManager.workoutHistory;
    return _recoveryTracker.calculateDaysSinceLastTraining(histories,
        currentExercises: _buildCurrentExercisesMap());
  }

  Future<Workout> getAdjustedWorkout(Workout workout) async {
    if (_todaysRecommendation != null &&
        _todaysRecommendation!.workoutId == workout.id &&
        _todaysRecommendation!.exercises.isNotEmpty) {
      return workout.copyWith(
        exercises:
            _todaysRecommendation!.exercises.map((e) => e.exercise).toList(),
      );
    }

    final histories = _dataManager.workoutHistory;
    await _profileService.load();
    final goals = _profileService.goals
        .map((g) => TrainingGoal.values.firstWhere((e) => e.name == g,
            orElse: () => TrainingGoal.generalFitness))
        .toList();
    final experience = _profileService.experienceLevel != null
        ? ExperienceLevel.values.firstWhere(
            (e) => e.name == _profileService.experienceLevel,
            orElse: () => ExperienceLevel.intermediate)
        : ExperienceLevel.intermediate;
    final intensity = _profileService.preferredIntensity != null
        ? TrainingIntensity.values.firstWhere(
            (e) => e.name == _profileService.preferredIntensity,
            orElse: () => TrainingIntensity.moderate)
        : TrainingIntensity.moderate;
    final gender2 = _profileService.gender != null
        ? Gender.values.firstWhere((e) => e.name == _profileService.gender,
            orElse: () => Gender.other)
        : null;
    final sessionDuration2 = _profileService.sessionDuration != null
        ? SessionDuration.values.firstWhere(
            (e) => e.name == _profileService.sessionDuration,
            orElse: () => SessionDuration.sixtyMin)
        : null;
    final profile = UserProfile(
      goals: goals,
      experienceLevel: experience,
      trainingFocus: _profileService.trainingFocus,
      preferredIntensity: intensity,
      age: _profileService.age,
      weightKg: _profileService.weightKg,
      yearsTraining: _profileService.yearsTraining,
      gender: gender2,
      trainingDaysPerWeek: _profileService.trainingDaysPerWeek,
      sessionDuration: sessionDuration2,
      injuries: _profileService.injuries,
      injuryMuscleCoefficients: _profileService.injuryMuscleCoefficients,
    );

    final todayWellness = _wellnessService.entries.isNotEmpty
        ? _wellnessService.entries.last
        : null;

    final result = await _progressionService.suggestNextWorkout(
      workout,
      histories,
      profile: profile,
      todayWellness: todayWellness,
      dropContraindicated: true,
    );
    return result['workout'] as Workout;
  }
}
