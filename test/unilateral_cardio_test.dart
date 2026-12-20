import 'package:flutter_test/flutter_test.dart';
import 'package:dyplom/models/exercise.dart';
import 'package:dyplom/models/user.dart';
import 'package:dyplom/models/workout.dart';
import 'package:dyplom/models/workout_history.dart';
import 'package:dyplom/models/workout_session.dart';
import 'package:dyplom/services/progression_service.dart';

Exercise _exercise({
  String id = 'ex',
  ExerciseType type = ExerciseType.weightAndReps,
  bool unilateral = false,
}) =>
    Exercise(
      id: id,
      name: id,
      description: '',
      difficulty: ExerciseDifficulty.medium,
      exerciseType: type,
      createdAt: DateTime(2026),
      isUnilateral: unilateral,
      muscleGroups: const [
        MuscleGroupTag(
            group: MuscleGroup.cardio, intensity: MuscleGroupIntensity.primary),
      ],
    );

ExerciseSetResult _set(int reps, double weight,
        {int? minutes, double? kcal}) =>
    ExerciseSetResult(
      setNumber: 1,
      actualReps: reps,
      weight: weight,
      timestamp: DateTime(2026),
      durationMinutes: minutes,
      calories: kcal,
    );

final _run = _exercise(id: 'run', type: ExerciseType.cardio);

WorkoutHistory _cardioHistory(
  DateTime date, {
  required int minutes,
  double? kcal,
  int? targetMinutes,
  double? targetKcal,
  ExerciseDifficulty effort = ExerciseDifficulty.medium,
}) =>
    WorkoutHistory(
      id: 'h_${date.millisecondsSinceEpoch}',
      date: date,
      session: WorkoutSession(
        id: 's_${date.millisecondsSinceEpoch}',
        workoutId: 'w',
        workoutName: 'W',
        startTime: date,
        exerciseResults: [
          ExerciseResult(
            exercise: _run,
            targetSets: 1,
            targetReps: 0,
            targetWeight: 0,
            setResults: [_set(0, 0, minutes: minutes, kcal: kcal)],
            perceivedDifficulty: effort,
            targetDurationMinutes: targetMinutes,
            targetCalories: targetKcal,
          ),
        ],
        status: WorkoutSessionStatus.completed,
        totalDurationSeconds: minutes * 60,
      ),
    );

Workout _cardioWorkout({int minutes = 30, double? kcal, int sets = 1}) =>
    Workout(
      id: 'w',
      name: 'W',
      exercises: [
        WorkoutExercise(
          exercise: _run,
          sets: sets,
          targetReps: 0,
          weight: 0,
          targetDurationMinutes: minutes,
          targetCalories: kcal,
        ),
      ],
      createdAt: DateTime(2026),
    );

final _profile = UserProfile(
  goals: [TrainingGoal.endurance],
  experienceLevel: ExperienceLevel.intermediate,
  trainingFocus: const [],
  preferredIntensity: TrainingIntensity.moderate,
  age: 30,
);

void main() {
  group('unilateral volume', () {
    test('one-arm exercise counts weight × reps × 2', () {
      final result = ExerciseResult(
        exercise: _exercise(unilateral: true),
        targetSets: 2,
        targetReps: 10,
        targetWeight: 20,
        setResults: [_set(10, 20), _set(8, 20)],
      );
      expect(result.totalVolume(), (10 * 20 + 8 * 20) * 2);
    });

    test('two-arm exercise counts weight × reps once', () {
      final result = ExerciseResult(
        exercise: _exercise(),
        targetSets: 1,
        targetReps: 5,
        targetWeight: 100,
        setResults: [_set(5, 100)],
      );
      expect(result.totalVolume(), 500);
    });

    test('flag survives JSON round trip and defaults to bilateral', () {
      final ex = _exercise(unilateral: true);
      expect(Exercise.fromJson(ex.toJson()).isUnilateral, isTrue);
      expect(Exercise.fromJson(_exercise().toJson()).isUnilateral, isFalse);
    });
  });

  group('cardio', () {
    final service = ProgressionService();
    final now = DateTime.now();

    Future<WorkoutExercise> plan(Workout w, List<WorkoutHistory> h) async {
      final result = await service.suggestNextWorkout(w, h,
          profile: _profile, applyDailyAdjustments: false, now: now);
      return (result['plan'] as Workout).exercises.single;
    }

    test('cardio always has exactly one set', () {
      expect(_cardioWorkout(sets: 4).exercises.single.sets, 1);
      expect(_cardioWorkout(sets: 0).exercises.single.sets, 1);
    });

    test('reached duration target grows the duration, not sets', () async {
      final we = await plan(_cardioWorkout(minutes: 30), [
        _cardioHistory(now.subtract(const Duration(days: 2)),
            minutes: 30, targetMinutes: 30),
      ]);
      expect(we.sets, 1);
      expect(we.targetDurationMinutes, 33);
    });

    test('missed target keeps it', () async {
      final we = await plan(_cardioWorkout(minutes: 30), [
        _cardioHistory(now.subtract(const Duration(days: 2)),
            minutes: 22, targetMinutes: 30),
      ]);
      expect(we.targetDurationMinutes, 30);
    });

    test('hard session keeps the target', () async {
      final we = await plan(_cardioWorkout(minutes: 30), [
        _cardioHistory(now.subtract(const Duration(days: 2)),
            minutes: 30,
            targetMinutes: 30,
            effort: ExerciseDifficulty.hard),
      ]);
      expect(we.targetDurationMinutes, 30);
    });

    test('progression is based on the stored target, so it is idempotent',
        () async {
      final history = [
        _cardioHistory(now.subtract(const Duration(days: 2)),
            minutes: 30, targetMinutes: 30),
      ];
      final first = await plan(_cardioWorkout(minutes: 30), history);
      final again = await plan(
          _cardioWorkout(minutes: first.targetDurationMinutes!), history);
      expect(again.targetDurationMinutes, first.targetDurationMinutes);
    });

    test('calorie target grows calories and leaves duration alone', () async {
      final we = await plan(_cardioWorkout(minutes: 30, kcal: 300), [
        _cardioHistory(now.subtract(const Duration(days: 2)),
            minutes: 30, kcal: 320, targetMinutes: 30, targetKcal: 300),
      ]);
      expect(we.sets, 1);
      expect(we.targetCalories, 330);
      expect(we.targetDurationMinutes, 30);
    });

    test('calorie target without logged calories stays', () async {
      final we = await plan(_cardioWorkout(minutes: 30, kcal: 300), [
        _cardioHistory(now.subtract(const Duration(days: 2)),
            minutes: 30, targetMinutes: 30, targetKcal: 300),
      ]);
      expect(we.targetCalories, 300);
    });
  });
}
