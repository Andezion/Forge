import '../models/user.dart';
import '../models/wellness_entry.dart';

class TrainingParameters {
  final int minReps;
  final int maxReps;
  final int targetSets;

  final int targetRir;

  final double weightIncreaseCoefficient;

  final double weightDecreaseCoefficient;
  final int restSeconds;

  const TrainingParameters({
    required this.minReps,
    required this.maxReps,
    required this.targetSets,
    required this.targetRir,
    required this.weightIncreaseCoefficient,
    required this.weightDecreaseCoefficient,
    required this.restSeconds,
  });

  TrainingParameters copyWith({
    int? minReps,
    int? maxReps,
    int? targetSets,
    int? targetRir,
    double? weightIncreaseCoefficient,
    double? weightDecreaseCoefficient,
    int? restSeconds,
  }) =>
      TrainingParameters(
        minReps: minReps ?? this.minReps,
        maxReps: maxReps ?? this.maxReps,
        targetSets: targetSets ?? this.targetSets,
        targetRir: targetRir ?? this.targetRir,
        weightIncreaseCoefficient:
            weightIncreaseCoefficient ?? this.weightIncreaseCoefficient,
        weightDecreaseCoefficient:
            weightDecreaseCoefficient ?? this.weightDecreaseCoefficient,
        restSeconds: restSeconds ?? this.restSeconds,
      );
}

class WellnessModifiers {
  final double weightMultiplier;
  final double volumeMultiplier;
  final double recoveryMultiplier;

  const WellnessModifiers({
    required this.weightMultiplier,
    required this.volumeMultiplier,
    required this.recoveryMultiplier,
  });
}

class GoalCoefficientsService {
  TrainingParameters getParametersForGoal(TrainingGoal goal) {
    switch (goal) {
      case TrainingGoal.strength:
        return const TrainingParameters(
          minReps: 3,
          maxReps: 6,
          targetSets: 5,
          targetRir: 2,
          weightIncreaseCoefficient: 0.025,
          weightDecreaseCoefficient: 0.10,
          restSeconds: 180,
        );

      case TrainingGoal.hypertrophy:
        return const TrainingParameters(
          minReps: 8,
          maxReps: 12,
          targetSets: 4,
          targetRir: 2,
          weightIncreaseCoefficient: 0.025,
          weightDecreaseCoefficient: 0.075,
          restSeconds: 90,
        );

      case TrainingGoal.endurance:
        return const TrainingParameters(
          minReps: 15,
          maxReps: 20,
          targetSets: 3,
          targetRir: 3,
          weightIncreaseCoefficient: 0.015,
          weightDecreaseCoefficient: 0.075,
          restSeconds: 60,
        );

      case TrainingGoal.fatLoss:
        return const TrainingParameters(
          minReps: 10,
          maxReps: 15,
          targetSets: 3,
          targetRir: 2,
          weightIncreaseCoefficient: 0.015,
          weightDecreaseCoefficient: 0.075,
          restSeconds: 45,
        );

      case TrainingGoal.generalFitness:
        return const TrainingParameters(
          minReps: 8,
          maxReps: 15,
          targetSets: 3,
          targetRir: 3,
          weightIncreaseCoefficient: 0.02,
          weightDecreaseCoefficient: 0.075,
          restSeconds: 75,
        );
    }
  }

  TrainingParameters getCombinedParameters(List<TrainingGoal> goals) {
    if (goals.isEmpty) {
      return getParametersForGoal(TrainingGoal.generalFitness);
    }

    final primary = getParametersForGoal(goals.first);
    if (goals.length == 1) return primary;

    final others = goals.skip(1).map(getParametersForGoal).toList();
    final avgRest =
        others.map((p) => p.restSeconds).reduce((a, b) => a + b) /
            others.length;
    final avgSets =
        others.map((p) => p.targetSets).reduce((a, b) => a + b) /
            others.length;

    return primary.copyWith(
      restSeconds: (primary.restSeconds * 0.7 + avgRest * 0.3).round(),
      targetSets: (primary.targetSets * 0.7 + avgSets * 0.3).round(),
    );
  }

  TrainingParameters applyExperienceModifiers(
    TrainingParameters params,
    ExperienceLevel experience,
  ) {
    switch (experience) {
      case ExperienceLevel.beginner:
        return params.copyWith(
          targetSets: (params.targetSets * 0.75).round().clamp(2, 5),
          weightIncreaseCoefficient: params.weightIncreaseCoefficient * 2.0,
          restSeconds: (params.restSeconds * 1.2).round(),
        );

      case ExperienceLevel.intermediate:
        return params;

      case ExperienceLevel.advanced:
        return params.copyWith(
          targetSets: (params.targetSets * 1.2).round().clamp(3, 6),
          weightIncreaseCoefficient: params.weightIncreaseCoefficient * 0.6,
          weightDecreaseCoefficient: params.weightDecreaseCoefficient * 0.8,
        );
    }
  }

  TrainingParameters applyIntensityModifiers(
    TrainingParameters params,
    TrainingIntensity intensity,
  ) {
    switch (intensity) {
      case TrainingIntensity.light:
        return params.copyWith(
          targetSets: (params.targetSets * 0.8).round().clamp(2, 5),
          targetRir: (params.targetRir + 1).clamp(0, 4),
          weightIncreaseCoefficient: params.weightIncreaseCoefficient * 0.7,
          weightDecreaseCoefficient: params.weightDecreaseCoefficient * 0.8,
          restSeconds: (params.restSeconds * 1.2).round(),
        );

      case TrainingIntensity.moderate:
        return params;

      case TrainingIntensity.intense:
        return params.copyWith(
          targetSets: (params.targetSets * 1.2).round().clamp(3, 6),
          targetRir: (params.targetRir - 1).clamp(0, 4),
          weightIncreaseCoefficient: params.weightIncreaseCoefficient * 1.3,
          weightDecreaseCoefficient: params.weightDecreaseCoefficient * 1.2,
          restSeconds: (params.restSeconds * 1.1).round(),
        );
    }
  }

  TrainingParameters applyYearsModifiers(
      TrainingParameters params, double years) {
    if (years < 1) {
      return applyExperienceModifiers(params, ExperienceLevel.beginner);
    }
    if (years < 3) return params;
    if (years < 5) {
      return params.copyWith(
        weightIncreaseCoefficient: params.weightIncreaseCoefficient * 0.6,
        weightDecreaseCoefficient: params.weightDecreaseCoefficient * 0.8,
      );
    }
    return params.copyWith(
      targetSets: (params.targetSets * 1.2).round().clamp(3, 6),
      weightIncreaseCoefficient: params.weightIncreaseCoefficient * 0.4,
      weightDecreaseCoefficient: params.weightDecreaseCoefficient * 0.8,
    );
  }

  TrainingParameters calculateFinalParameters({
    required UserProfile profile,
    WellnessEntry? wellness,
  }) {
    var params = getCombinedParameters(profile.goals);
    final years = profile.yearsTraining;
    params = years != null
        ? applyYearsModifiers(params, years)
        : applyExperienceModifiers(params, profile.experienceLevel);
    params = applyIntensityModifiers(params, profile.preferredIntensity);
    return params;
  }

  static TrainingParameters forIsolation(TrainingParameters params) {
    if (params.minReps >= 6) return params;
    return params.copyWith(
      minReps: 6,
      maxReps: params.maxReps < 10 ? 10 : params.maxReps,
    );
  }

  WellnessModifiers calculateWellnessModifiers(WellnessEntry? wellness) {
    if (wellness == null) {
      return const WellnessModifiers(
        weightMultiplier: 1.0,
        volumeMultiplier: 1.0,
        recoveryMultiplier: 1.0,
      );
    }

    final energy = wellness.answers['Energy'] ?? 3;
    final mood = wellness.answers['Mood'] ?? 3;
    final tiredness = wellness.answers['Tiredness'] ?? 3;
    final stress = wellness.answers['Stress'] ?? 3;
    final muscleSoreness = wellness.answers['Muscle soreness'] ?? 3;

    final readiness = ((energy +
                mood +
                (5 - tiredness) +
                (5 - stress) +
                (5 - muscleSoreness)) /
            25.0)
        .clamp(0.0, 1.0);

    double weightMult = 0.7 + (readiness * 0.4);
    double volumeMult = 0.75 + (readiness * 0.35);
    double recoveryMult = 0.8 + ((5 - tiredness) / 5.0) * 0.4;

    if (muscleSoreness >= 4) {
      weightMult *= 0.85;
      volumeMult *= 0.85;
      recoveryMult *= 1.3;
    }

    if (energy <= 2) {
      weightMult *= 0.85;
      volumeMult *= 0.90;
    }

    return WellnessModifiers(
      weightMultiplier: weightMult.clamp(0.7, 1.1),
      volumeMultiplier: volumeMult.clamp(0.7, 1.1),
      recoveryMultiplier: recoveryMult.clamp(0.8, 1.3),
    );
  }
}
