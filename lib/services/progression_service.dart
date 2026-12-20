import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import '../l10n/l10n.dart';
import '../utils/units.dart';
import '../models/workout.dart';
import '../models/workout_history.dart';
import '../models/workout_session.dart';
import '../models/user.dart';
import '../models/exercise.dart';
import '../models/wellness_entry.dart';
import '../models/injury_assessment.dart';
import 'profile_service.dart';
import 'goal_coefficients_service.dart';
import 'data_manager.dart';
import 'muscle_recovery_tracker.dart';
import 'exercise_progress_state.dart';
import 'profile_coefficients.dart';

class ProgressMetrics {
  final double completionRate;
  final double avgWeight;
  final double avgRepsPerSet;
  final int sessionsCount;
  final ExerciseDifficulty? lastPerceivedDifficulty;
  final double weightTrend;
  final double performanceTrend;
  final double estimated1RM;
  final int daysSinceLastSession;
  final double lastActualWeight;
  final double lastActualReps;

  ProgressMetrics({
    required this.completionRate,
    required this.avgWeight,
    required this.avgRepsPerSet,
    required this.sessionsCount,
    required this.lastPerceivedDifficulty,
    this.weightTrend = 0.0,
    this.performanceTrend = 0.0,
    this.estimated1RM = 0.0,
    this.daysSinceLastSession = 0,
    this.lastActualWeight = 0.0,
    this.lastActualReps = 0.0,
  });
}

class SuggestedExerciseAdjustment {
  final double weight;
  final int reps;
  final int sets;
  final String reason;

  SuggestedExerciseAdjustment({
    required this.weight,
    required this.reps,
    required this.sets,
    required this.reason,
  });
}

class ProgressionService {
  final GoalCoefficientsService _goalService = GoalCoefficientsService();

  double calculate1RM(double weight, int reps) {
    if (weight <= 0 || reps <= 0) return 0.0;
    if (reps == 1) return weight;
    return weight * (1 + reps / 30.0);
  }

  double calculateWeightForReps(double oneRM, int targetReps) {
    if (oneRM <= 0 || targetReps <= 0) return 0.0;
    if (targetReps == 1) return oneRM;
    return oneRM / (1 + targetReps / 30.0);
  }

  double _linearSlope(List<double> values) {
    final n = values.length;
    if (n < 2) return 0.0;
    double xMean = (n - 1) / 2.0;
    double yMean = values.fold(0.0, (a, b) => a + b) / n;
    double num = 0.0, den = 0.0;
    for (var i = 0; i < n; i++) {
      final dx = i - xMean;
      num += dx * (values[i] - yMean);
      den += dx * dx;
    }
    return den == 0.0 ? 0.0 : num / den;
  }

  bool shouldDeload(List<WorkoutHistory> histories, {DateTime? now}) =>
      musclesNeedingDeload(histories, now: now).isNotEmpty;

  static const int _deloadWindowDays = 28;

  Set<MuscleGroup> musclesNeedingDeload(List<WorkoutHistory> histories,
      {DateTime? now}) {
    final at = now ?? DateTime.now();
    final from = at.subtract(const Duration(days: _deloadWindowDays));
    final recent = histories.where((h) => !h.date.isBefore(from)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final efforts = <MuscleGroup, List<ExerciseDifficulty?>>{};
    final exercises = <MuscleGroup, Map<String, Exercise>>{};
    for (final h in recent) {
      for (final er in h.session.exerciseResults) {
        for (final tag in er.exercise.muscleGroups) {
          if (tag.intensity != MuscleGroupIntensity.primary) continue;
          efforts.putIfAbsent(tag.group, () => []).add(er.perceivedDifficulty);
          exercises.putIfAbsent(tag.group, () => {})[er.exercise.id] =
              er.exercise;
        }
      }
    }

    final result = <MuscleGroup>{};
    for (final group in efforts.keys) {
      final last = efforts[group]!.take(6).toList();
      final hard = last.where((e) => e == ExerciseDifficulty.hard).length;
      if (last.length >= 4 && hard / last.length > 0.6) {
        result.add(group);
        continue;
      }

      final states = exercises[group]!
          .values
          .map((e) => ExerciseProgressState.fromHistory(e, histories,
              lookbackDays: _deloadWindowDays, now: at))
          .where((s) => s.sessions.where((x) => x.e1RM > 0).length >= 3)
          .toList();
      if (states.isNotEmpty &&
          states.where((s) => s.isRegressing).length / states.length >= 0.5) {
        result.add(group);
      }
    }
    return result;
  }

  bool exerciseNeedsDeload(Exercise exercise, ExerciseProgressState state,
      Set<MuscleGroup> deloadMuscles) {
    final primary = exercise.muscleGroups
        .where((t) => t.intensity == MuscleGroupIntensity.primary)
        .map((t) => t.group);
    if (primary.isNotEmpty) return primary.any(deloadMuscles.contains);

    final last = state.sessions.reversed.take(4).toList();
    final hard =
        last.where((s) => s.effort == ExerciseDifficulty.hard).length;
    return state.isRegressing || (last.length >= 4 && hard >= 3);
  }

  double detrainingModifier(int daysSinceLastSession) {
    const freeDays = 14;
    if (daysSinceLastSession <= freeDays) return 1.0;
    final weeksOver = (daysSinceLastSession - freeDays) / 7.0;
    return (1.0 - weeksOver * 0.05).clamp(0.80, 1.0);
  }

  ProgressMetrics analyzeExerciseHistory(
    String exerciseId,
    List<WorkoutHistory> histories, {
    int lookbackDays = 30,
    String? exerciseName,
  }) {
    final cutoff = DateTime.now().subtract(Duration(days: lookbackDays));

    final sortedHistories = histories.toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final sessions = <ExerciseResult>[];
    final sessionDates = <DateTime>[];

    for (var h in sortedHistories) {
      if (h.date.isBefore(cutoff)) continue;
      for (var er in h.session.exerciseResults) {
        final matchById = er.exercise.id == exerciseId;
        final matchByName = exerciseName != null &&
            er.exercise.name.toLowerCase() == exerciseName.toLowerCase();
        if (matchById || matchByName) {
          sessions.add(er);
          sessionDates.add(h.date);
        }
      }
    }

    if (sessions.isEmpty) {
      return ProgressMetrics(
        completionRate: 0.0,
        avgWeight: 0.0,
        avgRepsPerSet: 0.0,
        sessionsCount: 0,
        lastPerceivedDifficulty: null,
        weightTrend: 0.0,
        performanceTrend: 0.0,
        estimated1RM: 0.0,
        daysSinceLastSession: 0,
        lastActualWeight: 0.0,
        lastActualReps: 0.0,
      );
    }

    double totalCompletion = 0.0;
    double totalWeight = 0.0;
    double totalReps = 0.0;
    ExerciseDifficulty? lastPerceived;

    final weightPerSession = <double>[];
    final repsPerSession = <double>[];
    double maxEstimated1RM = 0.0;

    for (var er in sessions) {
      final int sets = er.setResults.length;

      final double completion;
      final double avgWeightThisSession;
      final double repsThisSession;

      if (sets == 0) {
        completion = 1.0;
        avgWeightThisSession = er.targetWeight;
        repsThisSession = er.targetReps.toDouble();
        if (er.targetWeight > 0) {
          final estimated = calculate1RM(er.targetWeight, er.targetReps);
          if (estimated > maxEstimated1RM) maxEstimated1RM = estimated;
        }
      } else {
        final int achievedReps =
            er.setResults.fold(0, (s, r) => s + r.actualReps);
        final int possibleReps = er.targetReps * sets;
        completion = possibleReps > 0
            ? (achievedReps / possibleReps).clamp(0.0, 1.0)
            : 1.0;
        avgWeightThisSession =
            er.setResults.fold(0.0, (s, r) => s + r.weight) / sets;
        repsThisSession = achievedReps / sets;
        for (var setResult in er.setResults) {
          final estimated =
              calculate1RM(setResult.weight, setResult.actualReps);
          if (estimated > maxEstimated1RM) maxEstimated1RM = estimated;
        }
      }

      totalCompletion += completion;
      weightPerSession.add(avgWeightThisSession);
      repsPerSession.add(repsThisSession);
      totalWeight += avgWeightThisSession;
      totalReps += repsThisSession;
      lastPerceived = er.perceivedDifficulty ?? lastPerceived;
    }

    final count = sessions.length;

    final weightSlope = _linearSlope(weightPerSession);
    final repsSlope = _linearSlope(repsPerSession);

    final daysSince = sessionDates.isNotEmpty
        ? DateTime.now().difference(sessionDates.last).inDays
        : 0;

    return ProgressMetrics(
      completionRate: (totalCompletion / count).clamp(0.0, 1.0),
      avgWeight: totalWeight / count,
      avgRepsPerSet: count == 0 ? 0.0 : (totalReps / count),
      sessionsCount: count,
      lastPerceivedDifficulty: lastPerceived,
      weightTrend: weightSlope,
      performanceTrend: repsSlope,
      estimated1RM: maxEstimated1RM,
      daysSinceLastSession: daysSince,
      lastActualWeight: weightPerSession.last,
      lastActualReps: repsPerSession.last,
    );
  }

  static const double _deloadWeightFactor = 0.90;
  static const double _deloadVolumeFactor = 0.60;

  static double _roundWeight(double w) => (w * 2).round() / 2.0;

  Future<Map<String, dynamic>> suggestNextWorkout(
    Workout workout,
    List<WorkoutHistory> histories, {
    UserProfile? profile,
    WellnessEntry? todayWellness,
    bool dropContraindicated = false,
    bool applyDailyAdjustments = true,
    DateTime? now,
  }) async {
    if (profile == null) {
      final ps = ProfileService();
      await ps.load();
      profile = ps.toUserProfile();
    }
    final prof = profile;
    final at = now ?? DateTime.now();

    final goalParams = _goalService.calculateFinalParameters(profile: prof);
    final coef = ProfileCoefficients.from(prof, histories: histories, now: at);

    final wellnessModifiers =
        _goalService.calculateWellnessModifiers(todayWellness);
    final muscleRecovery = applyDailyAdjustments
        ? MuscleRecoveryTracker.forProfile(prof)
            .calculateRecovery(histories, now: at)
        : const <MuscleGroup, double>{};
    final deloadMuscles = applyDailyAdjustments
        ? musclesNeedingDeload(histories, now: at)
        : const <MuscleGroup>{};

    final planExercises = <WorkoutExercise>[];
    final todayExercises = <WorkoutExercise>[];
    final reasons = <String, String>{};
    final excluded = <String>[];
    var anyDeload = false;

    for (final we in workout.exercises) {
      final injuryK = InjuryCoefficients.forExercise(
          we.exercise, prof.injuryMuscleCoefficients);

      if (InjuryCoefficients.isContraindicated(injuryK)) {
        if (dropContraindicated) {
          excluded.add(we.exercise.id);
          continue;
        }
        planExercises.add(we);
        todayExercises.add(we);
        reasons[we.exercise.id] = L10n.current.progInjuryContraindicated;
        continue;
      }

      if (we.isCardio) {
        final plan = _planCardio(we, histories, at, injuryK);
        planExercises.add(plan.we);
        final volume = applyDailyAdjustments
            ? math.min(1.0, wellnessModifiers.volumeMultiplier)
            : 1.0;
        todayExercises.add(_scaleCardio(plan.we, volume));
        reasons[we.exercise.id] = plan.reason +
            (volume < 0.95 ? L10n.current.progWellnessConsidered : '');
        continue;
      }

      final state =
          ExerciseProgressState.fromHistory(we.exercise, histories, now: at);

      final params = coef.apply(
          _isIsolation(we.exercise)
              ? GoalCoefficientsService.forIsolation(goalParams)
              : goalParams,
          we.exercise);

      var plan = _planExercise(we, state, params, coef, at);
      String injuryNote = '';
      if (injuryK < 1.0) {
        plan = _applyInjuryLimit(
            plan, we, state, histories, params, injuryK, at);
        injuryNote = L10n.current
            .progInjuryLimited((injuryK * 100).round().toString());
      }

      final planned = we.copyWith(
        sets: plan.sets,
        targetReps: plan.reps,
        weight: _roundWeight(plan.weight),
      );
      planExercises.add(planned);

      if (!applyDailyAdjustments) {
        todayExercises.add(planned);
        reasons[we.exercise.id] = plan.reason + injuryNote;
        continue;
      }

      final deload =
          state.hasHistory && exerciseNeedsDeload(we.exercise, state, deloadMuscles);
      anyDeload |= deload;

      final today = _applyDailyAdjustments(
        plan,
        state,
        wellness: wellnessModifiers,
        deload: deload,
        muscleRecoveryFactor: MuscleRecoveryTracker.exerciseRecoveryFactor(
            we.exercise, muscleRecovery),
      );
      todayExercises.add(we.copyWith(
        sets: today.sets,
        targetReps: today.reps,
        weight: _roundWeight(today.weight),
      ));
      reasons[we.exercise.id] = today.reason + injuryNote;
    }

    if (todayExercises.isEmpty && excluded.isNotEmpty) {
      for (final we in workout.exercises) {
        planExercises.add(we);
        todayExercises.add(we);
        reasons[we.exercise.id] = L10n.current.progInjuryContraindicated;
      }
      excluded.clear();
    }

    // Cardio is always a single set and is not part of the set budget.
    final strength = [
      for (var i = 0; i < planExercises.length; i++)
        if (!planExercises[i].isCardio) i
    ];
    final cappedStrength =
        coef.capSessionSets([for (final i in strength) planExercises[i].sets]);
    final capped = [for (final e in planExercises) e.sets];
    for (var k = 0; k < strength.length; k++) {
      capped[strength[k]] = cappedStrength[k];
    }
    for (var i = 0; i < planExercises.length; i++) {
      if (capped[i] >= planExercises[i].sets) continue;
      planExercises[i] = planExercises[i].copyWith(sets: capped[i]);
      todayExercises[i] = todayExercises[i].copyWith(
          sets: math.min(todayExercises[i].sets, capped[i]));
      final id = planExercises[i].exercise.id;
      reasons[id] = (reasons[id] ?? '') + L10n.current.progDurationCap;
    }

    return {
      'workout': workout.copyWith(exercises: todayExercises),
      'plan': workout.copyWith(exercises: planExercises),
      'reasons': reasons,
      'needsDeload': anyDeload,
      'excludedByInjury': excluded,
    };
  }

  static bool _isIsolation(Exercise e) =>
      e.muscleGroups
          .where((t) => t.intensity != MuscleGroupIntensity.stabilizer)
          .length ==
      1;

  static bool _isLowerBody(Exercise e) => e.muscleGroups.any((t) =>
      t.intensity == MuscleGroupIntensity.primary &&
      (t.group == MuscleGroup.legs || t.group == MuscleGroup.glutes));

  static int _nextSets(int current, int target, {required bool newCycle}) {
    if (newCycle && current < target) return current + 1;
    if (current > target + 1) return current - 1;
    return current;
  }

  double _weightStep(double weight, TrainingParameters params, Exercise e,
      ProfileCoefficients coef, ExerciseDifficulty? effort) {
    final minStep = coef.minStep(e, lowerBody: _isLowerBody(e));
    var step = math.max(minStep, weight * params.weightIncreaseCoefficient);
    if (effort == ExerciseDifficulty.easy) step *= 1.5;
    return math.max(minStep, _roundWeight(step));
  }

  _Prescription _planExercise(
    WorkoutExercise we,
    ExerciseProgressState state,
    TrainingParameters params,
    ProfileCoefficients coef,
    DateTime now,
  ) {
    final lo = params.minReps;
    final hi = params.maxReps;
    final rir = params.targetRir;

    final isBodyweight =
        we.weight <= 0 && (!state.hasHistory || state.last.weight <= 0);

    if (!state.hasHistory) {
      if (isBodyweight) {
        return (
          weight: 0.0,
          reps: we.targetReps,
          sets: params.targetSets,
          reason: L10n.current.progNewExercise,
        );
      }
      final reps = we.targetReps.clamp(lo, hi);
      final weight = reps == we.targetReps
          ? we.weight
          : ExerciseProgressState.weightForReps(
              ExerciseProgressState.estimate1RM(we.weight, we.targetReps, rir),
              reps,
              rir);
      return (
        weight: weight,
        reps: reps,
        sets: params.targetSets,
        reason: L10n.current.progNewExercise,
      );
    }

    final last = state.last;
    final detraining = detrainingModifier(state.daysSinceLast(now));

    if (isBodyweight) {
      return _planBodyweight(we, last, params, detraining);
    }

    final w = last.weight;
    final prevTarget = last.targetReps;

    if (prevTarget < lo || prevTarget > hi) {
      final reps = prevTarget.clamp(lo, hi);
      return (
        weight: ExerciseProgressState.weightForReps(state.e1RM, reps, rir) *
            detraining,
        reps: reps,
        sets: _nextSets(we.sets, params.targetSets, newCycle: false),
        reason: L10n.current.progGoalRange(lo, hi),
      );
    }

    if (detraining < 1.0) {
      return (
        weight: w * detraining,
        reps: prevTarget,
        sets: we.sets,
        reason: L10n.current.progDetraining,
      );
    }

    if (last.minReps < lo) {
      final fails = state.trailingCount(
          (s) => s.minReps < lo && s.weight >= w * 0.98);
      if (fails >= 2) {
        return (
          weight: w * (1 - params.weightDecreaseCoefficient),
          reps: lo,
          sets: we.sets,
          reason: L10n.current.progLoadReduced,
        );
      }
      return (
        weight: w,
        reps: prevTarget,
        sets: we.sets,
        reason: L10n.current.progRetry,
      );
    }

    if (last.effort == ExerciseDifficulty.hard) {
      return (
        weight: w,
        reps: prevTarget,
        sets: we.sets,
        reason: L10n.current.progMaintainReps,
      );
    }

    if (last.minReps >= hi) {
      final step = _weightStep(w, params, we.exercise, coef, last.effort);
      return (
        weight: w + step,
        reps: lo,
        sets: _nextSets(we.sets, params.targetSets, newCycle: true),
        reason: L10n.current.progWeightUp(Units.current.weightDelta(step)),
      );
    }

    if (last.minReps >= prevTarget) {
      final add = last.effort == ExerciseDifficulty.easy ? 2 : 1;
      final reps = math.min(prevTarget + add, hi);
      return (
        weight: w,
        reps: reps,
        sets: _nextSets(we.sets, params.targetSets, newCycle: false),
        reason: L10n.current.progExcellentReps('${reps - prevTarget}'),
      );
    }

    return (
      weight: w,
      reps: prevTarget,
      sets: we.sets,
      reason: L10n.current.progStable,
    );
  }

  static const int _maxCardioMinutes = 300;
  static const double _maxCardioCalories = 3000;
  static const double _cardioStep = 0.10;
  static const double _cardioEasyStep = 0.15;

  static (ExerciseResult, DateTime)? _lastPerformed(
      Exercise exercise, List<WorkoutHistory> histories) {
    (ExerciseResult, DateTime)? best;
    for (final h in histories) {
      if (best != null && !h.date.isAfter(best.$2)) continue;
      for (final er in h.session.exerciseResults) {
        if (er.exercise.id == exercise.id && er.setResults.isNotEmpty) {
          best = (er, h.date);
        }
      }
    }
    return best;
  }

  ({WorkoutExercise we, String reason}) _planCardio(
    WorkoutExercise we,
    List<WorkoutHistory> histories,
    DateTime now,
    double injuryK,
  ) {
    final byCalories = we.progressesByCalories;
    final lastSession = _lastPerformed(we.exercise, histories);
    if (lastSession == null) {
      return (we: we, reason: L10n.current.progCardioKept);
    }
    final (last, date) = lastSession;

    final double? target = byCalories
        ? (last.targetCalories ?? we.targetCalories)
        : (last.targetDurationMinutes ?? we.targetDurationMinutes)?.toDouble();
    final double? achieved = byCalories
        ? last.totalCalories
        : (last.totalMinutes > 0 ? last.totalMinutes.toDouble() : null);

    WorkoutExercise withTarget(double value) => byCalories
        ? we.copyWith(
            targetCalories:
                ((value / 5).round() * 5.0).clamp(10.0, _maxCardioCalories))
        : we.copyWith(
            targetDurationMinutes:
                value.round().clamp(1, _maxCardioMinutes));

    if (achieved == null) {
      return (
        we: we,
        reason: byCalories
            ? L10n.current.progCardioNoCalories
            : L10n.current.progCardioKept,
      );
    }
    final base = target ?? achieved;

    final detraining = detrainingModifier(now.difference(date).inDays);
    if (detraining < 1.0) {
      return (
        we: withTarget(base * detraining),
        reason: L10n.current.progDetraining,
      );
    }

    if (achieved < base) {
      return (we: withTarget(base), reason: L10n.current.progCardioRetry);
    }
    if (last.perceivedDifficulty == ExerciseDifficulty.hard) {
      return (we: withTarget(base), reason: L10n.current.progCardioHard);
    }

    final easy = last.perceivedDifficulty == ExerciseDifficulty.easy;
    final minStep = byCalories ? (easy ? 15.0 : 10.0) : (easy ? 2.0 : 1.0);
    var step =
        math.max(minStep, base * (easy ? _cardioEasyStep : _cardioStep));
    step = byCalories ? (step / 5).round() * 5.0 : step.roundToDouble();
    if (injuryK < 1.0) {
      step = byCalories
          ? (step * injuryK / 5).floor() * 5.0
          : (step * injuryK).floorToDouble();
      if (step <= 0) {
        return (we: withTarget(base), reason: L10n.current.progStable);
      }
    }

    final next = withTarget(base + step);
    return (
      we: next,
      reason: byCalories
          ? L10n.current.progCardioCaloriesUp(
              (next.targetCalories! - base).round().toString())
          : L10n.current.progCardioMinutesUp(
              (next.targetDurationMinutes! - base.round()).toString()),
    );
  }

  static WorkoutExercise _scaleCardio(WorkoutExercise we, double factor) {
    if (factor >= 1.0) return we;
    final minutes = we.targetDurationMinutes;
    return we.copyWith(
      targetDurationMinutes:
          minutes != null ? math.max(1, (minutes * factor).round()) : null,
      targetCalories: we.progressesByCalories
          ? math.max(5.0, ((we.targetCalories! * factor) / 5).round() * 5.0)
          : null,
    );
  }

  _Prescription _planBodyweight(
    WorkoutExercise we,
    SessionRecord last,
    TrainingParameters params,
    double detraining,
  ) {
    final prevTarget = last.targetReps;

    if (detraining < 1.0) {
      return (
        weight: 0.0,
        reps: math.max(1, (prevTarget * detraining).round()),
        sets: we.sets,
        reason: L10n.current.progDetraining,
      );
    }

    final success = last.minReps >= prevTarget &&
        last.effort != ExerciseDifficulty.hard;
    if (!success) {
      return (
        weight: 0.0,
        reps: prevTarget,
        sets: we.sets,
        reason: last.minReps < prevTarget
            ? L10n.current.progRetry
            : L10n.current.progBodyweightMaintain,
      );
    }

    final add = last.effort == ExerciseDifficulty.easy ? 2 : 1;
    final highReps = prevTarget >= math.max(params.maxReps, 12);
    return (
      weight: 0.0,
      reps: math.min(prevTarget + add, 200),
      sets: _nextSets(we.sets, params.targetSets, newCycle: highReps),
      reason: L10n.current.progExcellentReps('$add'),
    );
  }

  _Prescription _applyInjuryLimit(
    _Prescription plan,
    WorkoutExercise we,
    ExerciseProgressState state,
    List<WorkoutHistory> histories,
    TrainingParameters params,
    double injuryK,
    DateTime now,
  ) {
    final baseWeight = state.hasHistory ? state.last.weight : we.weight;
    final baseReps = state.hasHistory ? state.last.targetReps : we.targetReps;

    var weight = plan.weight;
    var reps = plan.reps;
    if (weight > baseWeight) {
      weight = baseWeight + (weight - baseWeight) * injuryK;
    }
    if (reps > baseReps) {
      reps = (baseReps + (reps - baseReps) * injuryK).round();
    }

    if (weight > 0) {
      final best1RM = ExerciseProgressState.fromHistory(
              we.exercise, histories,
              lookbackDays: 3650, now: now)
          .bestE1RM;
      if (best1RM > 0) {
        final cap = ExerciseProgressState.weightForReps(
            best1RM * injuryK, reps, params.targetRir);
        if (weight > cap) weight = cap;
      }
    }

    final setCap = math.max(1, (params.targetSets * injuryK).ceil());
    return (
      weight: weight,
      reps: reps,
      sets: math.min(plan.sets, setCap),
      reason: plan.reason,
    );
  }

  _Prescription _applyDailyAdjustments(
    _Prescription plan,
    ExerciseProgressState state, {
    required WellnessModifiers wellness,
    required bool deload,
    required double muscleRecoveryFactor,
  }) {
    final wellnessWeight = math.min(1.0, wellness.weightMultiplier);
    final wellnessVolume = math.min(1.0, wellness.volumeMultiplier);

    var weight = plan.weight;
    var volume = wellnessVolume;
    if (deload) {
      weight = math.min(weight, state.last.weight) * _deloadWeightFactor;
      volume *= _deloadVolumeFactor;
    }
    weight *= wellnessWeight * muscleRecoveryFactor;
    final sets = math.max(1, (plan.sets * volume).round());

    var reason = plan.reason;
    if (deload) {
      reason = L10n.current.progDeload;
    } else if (muscleRecoveryFactor < 1.0 && plan.weight > 0) {
      reason = L10n.current.progLimitedRecovery;
    }
    if (wellnessWeight < 0.95 || wellnessVolume < 0.95) {
      reason += L10n.current.progWellnessConsidered;
    }

    return (weight: weight, reps: plan.reps, sets: sets, reason: reason);
  }

  Future<void> applyProgressionToProgram(String workoutId) async {
    final dataManager = DataManager();
    final workout = dataManager.getWorkoutById(workoutId);
    if (workout == null) {
      debugPrint('[PROGRESSION] Workout not found: $workoutId');
      return;
    }

    final profileService = ProfileService();
    await profileService.load();

    final result = await suggestNextWorkout(
      workout,
      dataManager.workoutHistory,
      profile: profileService.toUserProfile(),
      applyDailyAdjustments: false,
    );

    final plan = result['plan'] as Workout;
    final reasons = result['reasons'] as Map<String, String>;

    dataManager.updateWorkoutById(workoutId, plan);

    debugPrint('[PROGRESSION] Applied progression to program: ${workout.name}');
    for (var entry in reasons.entries) {
      debugPrint('[PROGRESSION]   ${entry.key}: ${entry.value}');
    }
  }
}

typedef _Prescription = ({double weight, int reps, int sets, String reason});
