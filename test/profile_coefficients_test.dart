import 'package:flutter_test/flutter_test.dart';
import 'package:dyplom/models/exercise.dart';
import 'package:dyplom/models/user.dart';
import 'package:dyplom/models/workout.dart';
import 'package:dyplom/models/workout_history.dart';
import 'package:dyplom/models/workout_session.dart';
import 'package:dyplom/services/goal_coefficients_service.dart';
import 'package:dyplom/services/profile_coefficients.dart';
import 'package:dyplom/services/progression_service.dart';

const _p = MuscleGroupIntensity.primary;
const _s = MuscleGroupIntensity.secondary;

Exercise _ex(String id, List<(MuscleGroup, MuscleGroupIntensity)> tags) =>
    Exercise(
      id: id,
      name: id,
      description: '',
      difficulty: ExerciseDifficulty.medium,
      createdAt: DateTime(2026),
      muscleGroups: [
        for (final (g, i) in tags) MuscleGroupTag(group: g, intensity: i),
      ],
    );

final _bench = _ex('bench', [(MuscleGroup.chest, _p), (MuscleGroup.triceps, _s)]);
final _squat = _ex('squat', [(MuscleGroup.legs, _p), (MuscleGroup.glutes, _s)]);

UserProfile _profile({
  int? age = 30,
  Gender? gender = Gender.male,
  double? heightCm = 175,
  double? weightKg = 70,
  double? years,
  int? days,
  SessionDuration? duration,
  List<String> focus = const [],
  ExperienceLevel level = ExperienceLevel.intermediate,
}) =>
    UserProfile(
      goals: [TrainingGoal.hypertrophy],
      experienceLevel: level,
      trainingFocus: focus,
      preferredIntensity: TrainingIntensity.moderate,
      age: age,
      gender: gender,
      heightCm: heightCm,
      weightKg: weightKg,
      yearsTraining: years,
      trainingDaysPerWeek: days,
      sessionDuration: duration,
    );

WorkoutHistory _session(Exercise e, DateTime date,
        {double weight = 80, int target = 12, List<int> reps = const [12, 12, 12]}) =>
    WorkoutHistory(
      id: 'h_${e.id}_${date.millisecondsSinceEpoch}',
      date: date,
      session: WorkoutSession(
        id: 's_${date.millisecondsSinceEpoch}',
        workoutId: 'w',
        workoutName: 'W',
        startTime: date,
        exerciseResults: [
          ExerciseResult(
            exercise: e,
            targetSets: reps.length,
            targetReps: target,
            targetWeight: weight,
            setResults: [
              for (var i = 0; i < reps.length; i++)
                ExerciseSetResult(
                  setNumber: i + 1,
                  actualReps: reps[i],
                  weight: weight,
                  timestamp: date,
                  durationSeconds: 60,
                ),
            ],
            perceivedDifficulty: ExerciseDifficulty.medium,
          ),
        ],
        status: WorkoutSessionStatus.completed,
        totalDurationSeconds: 3600,
      ),
    );

void main() {
  final now = DateTime(2026, 12, 5, 18);
  final base = GoalCoefficientsService()
      .getParametersForGoal(TrainingGoal.hypertrophy);

  group('single factors', () {
    test('age slows progression', () {
      expect(ProfileCoefficients.ageFactor(25), 1.0);
      expect(ProfileCoefficients.ageFactor(45), 0.9);
      expect(ProfileCoefficients.ageFactor(65), 0.75);
    });

    test('height only matters from 180 cm', () {
      expect(ProfileCoefficients.heightFactor(178), 1.0);
      expect(ProfileCoefficients.heightFactor(185), 0.93);
      expect(ProfileCoefficients.heightFactor(195), 0.87);
    });

    test('high BMI is penalised, less so for experienced lifters', () {
      expect(ProfileCoefficients.bmiFactor(100, 180), 0.8);
      expect(ProfileCoefficients.bmiFactor(100, 180, yearsTraining: 5), 0.9);
      expect(ProfileCoefficients.bmiFactor(70, 180), 1.0);
    });

    test('height and BMI are not multiplied: the stricter one wins', () {
      final c = ProfileCoefficients.from(
          _profile(heightCm: 195, weightKg: 120));
      expect(c.joint, 0.8);
    });

    test('actual frequency beats the planned one', () {
      final twicePerWeek = [
        for (var i = 0; i < 8; i++)
          _session(_bench, now.subtract(Duration(days: 1 + i * 3))),
      ];
      expect(
          ProfileCoefficients.actualSessionsPerWeek(twicePerWeek, 6, now: now),
          2.0);
      expect(ProfileCoefficients.actualSessionsPerWeek(const [], 5, now: now),
          5.0, reason: 'new users fall back to the plan');
    });
  });

  group('apply to an exercise', () {
    test('a tall heavy person gets a slower, safer squat but a normal bench',
        () {
      final c = ProfileCoefficients.from(
          _profile(heightCm: 195, weightKg: 120));
      final squat = c.apply(base, _squat);
      final bench = c.apply(base, _bench);

      expect(squat.weightIncreaseCoefficient,
          lessThan(bench.weightIncreaseCoefficient));
      expect(squat.targetRir, base.targetRir + 1);
      expect(bench.targetRir, base.targetRir);
    });

    test('focus adds a set to focused muscles only', () {
      final c = ProfileCoefficients.from(_profile(focus: ['chest']));
      expect(c.apply(base, _bench).targetSets, base.targetSets + 1);
      expect(c.apply(base, _squat).targetSets, base.targetSets);
    });

    test('older age removes a set', () {
      final c = ProfileCoefficients.from(_profile(age: 65));
      expect(c.apply(base, _bench).targetSets, base.targetSets - 1);
    });

    test('session length caps the whole workout', () {
      const c = ProfileCoefficients(sessionSetCap: 10);
      final capped = c.capSessionSets([4, 4, 4, 4]);
      expect(capped.fold(0, (a, b) => a + b), lessThanOrEqualTo(10));
      expect(capped.every((s) => s >= 1), isTrue);
      expect(c.capSessionSets([3, 3]), [3, 3]);
    });
  });

  group('years of training', () {
    test('years override the coarse experience level', () {
      final service = GoalCoefficientsService();
      final byLevel = service.calculateFinalParameters(
          profile: _profile(level: ExperienceLevel.beginner));
      final byYears = service.calculateFinalParameters(
          profile: _profile(level: ExperienceLevel.beginner, years: 6));
      expect(byYears.weightIncreaseCoefficient,
          lessThan(byLevel.weightIncreaseCoefficient));
    });
  });

  group('end to end: top of the range on bench, 80 kg', () {
    final service = ProgressionService();

    Future<WorkoutExercise> next(UserProfile profile) async {
      final result = await service.suggestNextWorkout(
        Workout(
          id: 'w',
          name: 'W',
          exercises: [
            WorkoutExercise(
                exercise: _bench, sets: 3, targetReps: 12, weight: 80),
          ],
          createdAt: DateTime(2026),
        ),
        [_session(_bench, now.subtract(const Duration(days: 3)))],
        profile: profile,
        applyDailyAdjustments: false,
        now: now,
      );
      return (result['plan'] as Workout).exercises.first;
    }

    test('man, 30, 2 years -> +2 kg', () async {
      expect((await next(_profile(years: 2))).weight, 82);
    });

    test('woman, 30, 2 years -> smaller jump', () async {
      expect((await next(_profile(years: 2, gender: Gender.female))).weight,
          81.5);
    });

    test('man, 6 years -> minimal step', () async {
      expect((await next(_profile(years: 6))).weight, 81);
    });

    test('30-minute sessions trim sets', () async {
      final result = await service.suggestNextWorkout(
        Workout(
          id: 'w',
          name: 'W',
          exercises: [
            for (final id in ['a', 'b', 'c', 'd'])
              WorkoutExercise(
                  exercise: _ex(id, [(MuscleGroup.chest, _p)]),
                  sets: 4,
                  targetReps: 10,
                  weight: 50),
          ],
          createdAt: DateTime(2026),
        ),
        const [],
        profile: _profile(duration: SessionDuration.thirtyMin),
        applyDailyAdjustments: false,
        now: now,
      );
      final sets = (result['plan'] as Workout)
          .exercises
          .fold(0, (a, e) => a + e.sets);
      expect(sets, lessThanOrEqualTo(10));
    });
  });
}
