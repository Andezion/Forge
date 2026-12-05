import 'dart:math' as math;

import '../models/exercise.dart';
import '../models/user.dart';
import '../models/workout_history.dart';
import 'goal_coefficients_service.dart';

class ProfileCoefficients {
  final double age;

  final double sex;

  final double joint;

  final int frequencySetDelta;

  final int ageSetDelta;

  final int? sessionSetCap;
  final bool isFemale;
  final Set<MuscleGroup> focus;

  const ProfileCoefficients({
    this.age = 1.0,
    this.sex = 1.0,
    this.joint = 1.0,
    this.frequencySetDelta = 0,
    this.ageSetDelta = 0,
    this.sessionSetCap,
    this.isFemale = false,
    this.focus = const {},
  });

  static double ageFactor(int? age) {
    final a = age ?? 30;
    if (a <= 30) return 1.0;
    if (a <= 40) return 0.95;
    if (a <= 50) return 0.9;
    if (a <= 60) return 0.82;
    return 0.75;
  }

  static double sexFactor(Gender? gender) =>
      gender == Gender.female ? 0.85 : 1.0;

  static double heightFactor(double? heightCm) {
    final h = heightCm ?? 175;
    if (h < 180) return 1.0;
    if (h <= 190) return 0.93;
    return 0.87;
  }

  static double bmiFactor(double? weightKg, double? heightCm,
      {double? yearsTraining}) {
    if (weightKg == null || heightCm == null || heightCm <= 0) return 1.0;
    final bmi = weightKg / math.pow(heightCm / 100, 2);
    final double factor;
    if (bmi < 25) {
      factor = 1.0;
    } else if (bmi < 30) {
      factor = 0.92;
    } else if (bmi < 35) {
      factor = 0.8;
    } else {
      factor = 0.7;
    }
    final muscular = (yearsTraining ?? 0) >= 3;
    return muscular ? 1.0 - (1.0 - factor) / 2 : factor;
  }

  static int frequencyDelta(double sessionsPerWeek) {
    if (sessionsPerWeek <= 2) return 1;
    if (sessionsPerWeek >= 5) return -1;
    return 0;
  }

  static int? setCapFor(SessionDuration? duration) => switch (duration) {
        SessionDuration.thirtyMin => 10,
        SessionDuration.fortyFiveMin => 15,
        SessionDuration.sixtyMin => 20,
        SessionDuration.ninetyMin => 28,
        null => null,
      };

  static double actualSessionsPerWeek(
    List<WorkoutHistory> histories,
    int? plannedPerWeek, {
    DateTime? now,
  }) {
    final from = (now ?? DateTime.now()).subtract(const Duration(days: 28));
    final days = histories
        .where((h) => !h.date.isBefore(from))
        .map((h) => DateTime(h.date.year, h.date.month, h.date.day))
        .toSet()
        .length;
    if (days >= 2) return days / 4.0;
    return (plannedPerWeek ?? 3).toDouble();
  }

  factory ProfileCoefficients.from(
    UserProfile profile, {
    List<WorkoutHistory> histories = const [],
    DateTime? now,
  }) {
    final age = ageFactor(profile.age);
    return ProfileCoefficients(
      age: age,
      sex: sexFactor(profile.gender),
      joint: math.min(
        heightFactor(profile.heightCm),
        bmiFactor(profile.weightKg, profile.heightCm,
            yearsTraining: profile.yearsTraining),
      ),
      frequencySetDelta: frequencyDelta(actualSessionsPerWeek(
          histories, profile.trainingDaysPerWeek,
          now: now)),
      ageSetDelta: age < 0.85 ? -1 : 0,
      sessionSetCap: setCapFor(profile.sessionDuration),
      isFemale: profile.gender == Gender.female,
      focus: focusGroups(profile.trainingFocus),
    );
  }

  static bool loadsSpineOrKnees(Exercise e) => e.muscleGroups.any((t) =>
      (t.intensity != MuscleGroupIntensity.stabilizer &&
          (t.group == MuscleGroup.legs || t.group == MuscleGroup.glutes)) ||
      (t.intensity == MuscleGroupIntensity.primary &&
          t.group == MuscleGroup.back));

  static Set<MuscleGroup> focusGroups(List<String> focus) {
    final result = <MuscleGroup>{};
    for (final f in focus.map((s) => s.toLowerCase())) {
      switch (f) {
        case 'arms':
        case 'руки':
          result.addAll([
            MuscleGroup.biceps,
            MuscleGroup.triceps,
            MuscleGroup.forearms,
            MuscleGroup.wrists,
          ]);
        case 'upper body':
        case 'верх тела':
          result.addAll([
            MuscleGroup.chest,
            MuscleGroup.back,
            MuscleGroup.shoulders,
            MuscleGroup.biceps,
            MuscleGroup.triceps,
          ]);
        case 'legs':
        case 'ноги':
          result.addAll(
              [MuscleGroup.legs, MuscleGroup.glutes, MuscleGroup.calves]);
        default:
          final g = MuscleGroup.values.where((g) => g.name == f).firstOrNull;
          if (g != null) result.add(g);
      }
    }
    return result;
  }

  bool isFocused(Exercise e) => e.muscleGroups.any((t) =>
      t.intensity == MuscleGroupIntensity.primary && focus.contains(t.group));

  double minStep(Exercise e, {required bool lowerBody}) => isFemale
      ? (lowerBody ? 1.0 : 0.5)
      : (lowerBody ? 2.5 : 1.0);

  TrainingParameters apply(TrainingParameters params, Exercise e) {
    final joints = loadsSpineOrKnees(e);
    final rate = params.weightIncreaseCoefficient *
        age *
        sex *
        (joints ? joint : 1.0);
    final rir = joints && joint < 0.9 ? params.targetRir + 1 : params.targetRir;
    final sets = params.targetSets +
        frequencySetDelta +
        ageSetDelta +
        (isFocused(e) ? 1 : 0);

    return params.copyWith(
      weightIncreaseCoefficient: rate,
      targetRir: rir.clamp(0, 4),
      targetSets: sets.clamp(2, 6),
    );
  }

  List<int> capSessionSets(List<int> sets) {
    final cap = sessionSetCap;
    final total = sets.fold(0, (a, b) => a + b);
    if (cap == null || total <= cap) return sets;
    final scaled = [for (final s in sets) math.max(1, (s * cap / total).floor())];
    return scaled;
  }
}
