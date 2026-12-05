import 'dart:math' as math;

import '../l10n/l10n.dart';
import '../models/exercise.dart';
import '../models/user.dart';
import '../utils/muscle_group_utils.dart';
import '../models/workout_history.dart';

enum RecoveryStatus { rest, recovering, almostReady, ready }

class MuscleRecoveryTracker {
  final int? age;
  final Gender? gender;

  MuscleRecoveryTracker({this.age, this.gender});

  factory MuscleRecoveryTracker.forProfile(UserProfile? profile) =>
      MuscleRecoveryTracker(age: profile?.age, gender: profile?.gender);

  static const Map<MuscleGroup, double> baseHalfLifeHours = {
    MuscleGroup.legs: 36,
    MuscleGroup.back: 36,
    MuscleGroup.glutes: 36,
    MuscleGroup.chest: 30,
    MuscleGroup.shoulders: 30,
    MuscleGroup.biceps: 20,
    MuscleGroup.triceps: 20,
    MuscleGroup.calves: 20,
    MuscleGroup.core: 20,
    MuscleGroup.forearms: 16,
    MuscleGroup.wrists: 16,
    MuscleGroup.cardio: 12,
  };

  static const int windowDays = 14;

  static const int untrainedDays = 14;

  static const double referenceFatigue = 10.0;

  static const double recoveringThreshold = 0.35;
  static const double almostReadyThreshold = 0.6;
  static const double readyThreshold = 0.85;

  static double roleWeight(MuscleGroupIntensity role) => switch (role) {
        MuscleGroupIntensity.primary => 1.0,
        MuscleGroupIntensity.secondary => 0.5,
        MuscleGroupIntensity.stabilizer => 0.2,
      };

  static double effortWeight(ExerciseDifficulty? effort) => switch (effort) {
        ExerciseDifficulty.easy => 0.7,
        ExerciseDifficulty.hard => 1.3,
        _ => 1.0,
      };

  static double ageRecoveryFactor(int? age) {
    final a = age ?? 30;
    if (a <= 30) return 1.0;
    if (a <= 40) return 1.1;
    if (a <= 50) return 1.2;
    if (a <= 60) return 1.35;
    return 1.5;
  }

  static double sexRecoveryFactor(Gender? gender) =>
      gender == Gender.female ? 0.9 : 1.0;

  double halfLifeHours(MuscleGroup group) =>
      (baseHalfLifeHours[group] ?? 24) *
      ageRecoveryFactor(age) *
      sexRecoveryFactor(gender);

  static RecoveryStatus statusFor(double priority) {
    if (priority >= readyThreshold) return RecoveryStatus.ready;
    if (priority >= almostReadyThreshold) return RecoveryStatus.almostReady;
    if (priority >= recoveringThreshold) return RecoveryStatus.recovering;
    return RecoveryStatus.rest;
  }

  static List<MuscleGroupTag> _tagsOf(
      Exercise exercise, Map<String, Exercise>? currentExercises) {
    if (exercise.muscleGroups.isNotEmpty || currentExercises == null) {
      return exercise.muscleGroups;
    }
    return currentExercises[exercise.id]?.muscleGroups ?? const [];
  }

  Map<MuscleGroup, double> calculateFatigue(
    List<WorkoutHistory> histories, {
    Map<String, Exercise>? currentExercises,
    DateTime? now,
  }) {
    final n = now ?? DateTime.now();
    final from = n.subtract(const Duration(days: windowDays));
    final fatigue = {for (final g in MuscleGroup.values) g: 0.0};

    for (final history in histories) {
      if (history.date.isBefore(from)) continue;
      final hoursAgo =
          math.max(0.0, n.difference(history.date).inMinutes / 60.0);

      for (final result in history.session.exerciseResults) {
        final sets = result.setResults.isNotEmpty
            ? result.setResults.length
            : result.targetSets;
        if (sets <= 0) continue;
        final effort = effortWeight(result.perceivedDifficulty);

        for (final tag in _tagsOf(result.exercise, currentExercises)) {
          final decay =
              math.pow(0.5, hoursAgo / halfLifeHours(tag.group)).toDouble();
          fatigue[tag.group] = fatigue[tag.group]! +
              sets * roleWeight(tag.intensity) * effort * decay;
        }
      }
    }
    return fatigue;
  }

  Map<MuscleGroup, double> calculateRecovery(
    List<WorkoutHistory> histories, {
    Map<String, Exercise>? currentExercises,
    DateTime? now,
  }) {
    final fatigue = calculateFatigue(histories,
        currentExercises: currentExercises, now: now);
    return {
      for (final e in fatigue.entries)
        e.key: (1.0 - e.value / referenceFatigue).clamp(0.0, 1.0),
    };
  }

  Map<MuscleGroup, double> calculateRecoveryPriority(
    List<WorkoutHistory> histories, {
    Map<String, Exercise>? currentExercises,
    DateTime? now,
  }) {
    final recovery = calculateRecovery(histories,
        currentExercises: currentExercises, now: now);
    final days = calculateDaysSinceLastTraining(histories,
        currentExercises: currentExercises, now: now);

    return {
      for (final g in MuscleGroup.values)
        g: recovery[g]! +
            (recovery[g]! >= readyThreshold
                ? ((days[g]! - 4) / 10.0).clamp(0.0, 0.5)
                : 0.0),
    };
  }

  static double exerciseRecoveryFactor(
      Exercise exercise, Map<MuscleGroup, double> recovery) {
    var tags = exercise.muscleGroups
        .where((t) => t.intensity == MuscleGroupIntensity.primary);
    if (tags.isEmpty) {
      tags = exercise.muscleGroups
          .where((t) => t.intensity != MuscleGroupIntensity.stabilizer);
    }
    if (tags.isEmpty) return 1.0;

    final worst =
        tags.map((t) => recovery[t.group] ?? 1.0).reduce(math.min);
    return switch (statusFor(worst)) {
      RecoveryStatus.ready => 1.0,
      RecoveryStatus.almostReady => 0.95,
      RecoveryStatus.recovering => 0.9,
      RecoveryStatus.rest => 0.85,
    };
  }

  Map<MuscleGroup, DateTime> lastTrainedAt(
    List<WorkoutHistory> histories, {
    Map<String, Exercise>? currentExercises,
  }) {
    final result = <MuscleGroup, DateTime>{};
    for (final history in histories) {
      for (final er in history.session.exerciseResults) {
        for (final tag in _tagsOf(er.exercise, currentExercises)) {
          if (tag.intensity == MuscleGroupIntensity.stabilizer) continue;
          final prev = result[tag.group];
          if (prev == null || history.date.isAfter(prev)) {
            result[tag.group] = history.date;
          }
        }
      }
    }
    return result;
  }

  Map<MuscleGroup, int> calculateDaysSinceLastTraining(
    List<WorkoutHistory> histories, {
    Map<String, Exercise>? currentExercises,
    DateTime? now,
  }) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final last = lastTrainedAt(histories, currentExercises: currentExercises);

    return {
      for (final group in MuscleGroup.values)
        group: last[group] == null
            ? untrainedDays
            : today
                .difference(DateTime(
                    last[group]!.year, last[group]!.month, last[group]!.day))
                .inDays
                .clamp(0, 9999),
    };
  }

  double calculateWorkoutPriority(
    List<MuscleGroupTag> muscleGroups,
    Map<MuscleGroup, double> recoveryPriorities,
  ) {
    if (muscleGroups.isEmpty) return 0.5;

    double totalPriority = 0.0;
    int totalWeight = 0;

    for (var muscleTag in muscleGroups) {
      final priority = recoveryPriorities[muscleTag.group] ?? 0.5;
      totalPriority += priority * muscleTag.score;
      totalWeight += muscleTag.score;
    }

    return totalWeight > 0 ? totalPriority / totalWeight : 0.5;
  }

  Map<MuscleGroup, String> getRecoveryRecommendations(
    Map<MuscleGroup, int> daysSinceTraining,
    Map<MuscleGroup, double> recoveryPriorities,
  ) {
    final result = <MuscleGroup, String>{};

    for (final entry in daysSinceTraining.entries) {
      final days = entry.value;
      final priority = recoveryPriorities[entry.key] ?? 1.0;

      if (statusFor(priority) != RecoveryStatus.ready) {
        result[entry.key] = days < 1
            ? L10n.current.recoveryTrainedToday
            : L10n.current
                .recoveryPercent((priority.clamp(0.0, 1.0) * 100).round());
      } else if (days >= 10) {
        result[entry.key] = L10n.current.recoveryReallyNeedTrain;
      } else if (days >= 7) {
        result[entry.key] = L10n.current.recoveryDefinitelyTime;
      } else if (days >= 4) {
        result[entry.key] = L10n.current.recoveryGoodTime;
      } else {
        result[entry.key] = L10n.current.readyToTrain;
      }
    }

    return result;
  }

  List<MuscleGroup> getMusclesToTrain(
      Map<MuscleGroup, double> recoveryPriorities) {
    return recoveryPriorities.entries
        .where((e) => statusFor(e.value) == RecoveryStatus.ready)
        .map((e) => e.key)
        .toList()
      ..sort(
          (a, b) => recoveryPriorities[b]!.compareTo(recoveryPriorities[a]!));
  }

  List<MuscleGroup> getMusclesToRest(
      Map<MuscleGroup, double> recoveryPriorities) {
    return recoveryPriorities.entries
        .where((e) => statusFor(e.value) == RecoveryStatus.rest)
        .map((e) => e.key)
        .toList()
      ..sort(
          (a, b) => recoveryPriorities[a]!.compareTo(recoveryPriorities[b]!));
  }

  static String getMuscleGroupDisplayName(MuscleGroup group) =>
      MuscleGroupUtils.getLabel(group);
}
