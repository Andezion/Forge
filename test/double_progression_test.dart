import 'package:flutter_test/flutter_test.dart';
import 'package:dyplom/models/exercise.dart';
import 'package:dyplom/models/user.dart';
import 'package:dyplom/models/workout.dart';
import 'package:dyplom/models/workout_history.dart';
import 'package:dyplom/models/workout_session.dart';
import 'package:dyplom/services/exercise_progress_state.dart';
import 'package:dyplom/services/progression_service.dart';

Exercise _ex(String id, List<(MuscleGroup, MuscleGroupIntensity)> tags,
        {ExerciseType type = ExerciseType.weightAndReps}) =>
    Exercise(
      id: id,
      name: id,
      description: '',
      difficulty: ExerciseDifficulty.medium,
      exerciseType: type,
      createdAt: DateTime(2026),
      muscleGroups: [
        for (final (g, i) in tags) MuscleGroupTag(group: g, intensity: i),
      ],
    );

const _p = MuscleGroupIntensity.primary;
const _s = MuscleGroupIntensity.secondary;

final _bench = _ex('bench', [
  (MuscleGroup.chest, _p),
  (MuscleGroup.triceps, _s),
  (MuscleGroup.shoulders, _s),
]);
final _squat = _ex('squat', [(MuscleGroup.legs, _p), (MuscleGroup.glutes, _s)]);
final _curl = _ex('curl', [(MuscleGroup.biceps, _p)]);
final _run = _ex('run', [(MuscleGroup.cardio, _p)], type: ExerciseType.cardio);

WorkoutHistory _session(
  Exercise exercise,
  DateTime date, {
  required double weight,
  required int target,
  required List<int> reps,
  ExerciseDifficulty effort = ExerciseDifficulty.medium,
}) {
  return WorkoutHistory(
    id: 'h_${exercise.id}_${date.millisecondsSinceEpoch}',
    date: date,
    session: WorkoutSession(
      id: 's_${date.millisecondsSinceEpoch}',
      workoutId: 'w',
      workoutName: 'W',
      startTime: date,
      exerciseResults: [
        ExerciseResult(
          exercise: exercise,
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
          perceivedDifficulty: effort,
        ),
      ],
      status: WorkoutSessionStatus.completed,
      totalDurationSeconds: 3600,
    ),
  );
}

UserProfile _profile(TrainingGoal goal) => UserProfile(
      goals: [goal],
      experienceLevel: ExperienceLevel.intermediate,
      trainingFocus: const [],
      preferredIntensity: TrainingIntensity.moderate,
      age: 30,
    );

void main() {
  final service = ProgressionService();
  final now = DateTime(2026, 12, 5, 18);
  DateTime ago(int days) => now.subtract(Duration(days: days));

  Future<WorkoutExercise> plan(
    Exercise exercise,
    List<WorkoutHistory> histories, {
    TrainingGoal goal = TrainingGoal.hypertrophy,
    int sets = 3,
    int reps = 10,
    double weight = 80,
  }) async {
    final result = await service.suggestNextWorkout(
      Workout(
        id: 'w',
        name: 'W',
        exercises: [
          WorkoutExercise(
              exercise: exercise, sets: sets, targetReps: reps, weight: weight),
        ],
        createdAt: DateTime(2026),
      ),
      histories,
      profile: _profile(goal),
      applyDailyAdjustments: false,
      now: now,
    );
    return (result['plan'] as Workout).exercises.first;
  }

  group('double progression (hypertrophy 8–12)', () {
    test('all sets on target -> one more rep, same weight', () async {
      final p = await plan(_bench, [
        _session(_bench, ago(3), weight: 80, target: 10, reps: [10, 10, 10]),
      ]);
      expect(p.weight, 80);
      expect(p.targetReps, 11);
    });

    test('top of the range -> more weight, reps back to the bottom', () async {
      final p = await plan(_bench, [
        _session(_bench, ago(3), weight: 80, target: 12, reps: [12, 12, 12]),
      ], reps: 12);
      expect(p.weight, 82); 
      expect(p.targetReps, 8);
      expect(p.sets, 4, reason: 'a new cycle adds a set up to the goal');
    });

    test('easy top sets get a bigger jump', () async {
      final p = await plan(_bench, [
        _session(_bench, ago(3),
            weight: 80,
            target: 12,
            reps: [12, 12, 12],
            effort: ExerciseDifficulty.easy),
      ], reps: 12);
      expect(p.weight, 83);
    });

    test('lower body moves in at least 2.5 kg', () async {
      final p = await plan(_squat, [
        _session(_squat, ago(4), weight: 60, target: 12, reps: [12, 12, 12]),
      ], reps: 12, weight: 60);
      expect(p.weight, 62.5);
    });

    test('one failed session -> retry the same weight', () async {
      final p = await plan(_bench, [
        _session(_bench, ago(3), weight: 80, target: 10, reps: [10, 8, 7]),
      ]);
      expect(p.weight, 80);
      expect(p.targetReps, 10);
    });

    test('two failed sessions in a row -> weight down, reps to bottom',
        () async {
      final p = await plan(_bench, [
        _session(_bench, ago(6), weight: 80, target: 10, reps: [10, 8, 7]),
        _session(_bench, ago(3), weight: 80, target: 10, reps: [9, 7, 6]),
      ]);
      expect(p.weight, 74); 
      expect(p.targetReps, 8);
    });

    test('target met but hard -> hold', () async {
      final p = await plan(_bench, [
        _session(_bench, ago(3),
            weight: 80,
            target: 10,
            reps: [10, 10, 10],
            effort: ExerciseDifficulty.hard),
      ]);
      expect(p.weight, 80);
      expect(p.targetReps, 10);
    });

    test('a long break lowers the weight', () async {
      final p = await plan(_bench, [
        _session(_bench, ago(28), weight: 80, target: 10, reps: [10, 10, 10]),
      ]);
      expect(p.weight, lessThan(80));
    });
  });

  group('goal profiles', () {
    test('switching to strength converts weight through e1RM', () async {
      final p = await plan(
        _bench,
        [_session(_bench, ago(3), weight: 80, target: 10, reps: [10, 10, 10])],
        goal: TrainingGoal.strength,
      );
      
      expect(p.targetReps, 6);
      expect(p.weight, 88.5);
    });

    test('isolation keeps at least 6 reps even for strength', () async {
      final p = await plan(
        _curl,
        [_session(_curl, ago(3), weight: 20, target: 8, reps: [8, 8, 8])],
        goal: TrainingGoal.strength,
        reps: 8,
        weight: 20,
      );
      expect(p.targetReps, 9);
      expect(p.weight, 20);
    });

    test('new exercise is moved into the goal range', () async {
      final p = await plan(_bench, const [], reps: 5, weight: 100);
      expect(p.targetReps, 8);
      expect(p.weight, 92.5);
    });

    test('cardio is left as programmed', () async {
      final p = await plan(_run, [
        _session(_run, ago(2), weight: 0, target: 1, reps: [1]),
      ], reps: 1, weight: 0, sets: 1);
      expect((p.weight, p.targetReps, p.sets), (0.0, 1, 1));
    });
  });

  group('e1RM', () {
    test('an easy set means more strength than a hard one', () {
      final easy = ExerciseProgressState.estimate1RM(
          80, 10, ExerciseProgressState.rirFor(ExerciseDifficulty.easy));
      final hard = ExerciseProgressState.estimate1RM(
          80, 10, ExerciseProgressState.rirFor(ExerciseDifficulty.hard));
      expect(easy, greaterThan(hard));
    });

    test('weightForReps inverts estimate1RM', () {
      final e = ExerciseProgressState.estimate1RM(100, 5, 2);
      expect(ExerciseProgressState.weightForReps(e, 5, 2), closeTo(100, 1e-9));
    });

    test('two drops in a row count as regression', () {
      final state = ExerciseProgressState.fromHistory(
          _bench,
          [
            _session(_bench, ago(9), weight: 80, target: 10, reps: [10, 10]),
            _session(_bench, ago(6), weight: 80, target: 10, reps: [9, 9]),
            _session(_bench, ago(3), weight: 80, target: 10, reps: [8, 8]),
          ],
          now: now);
      expect(state.isRegressing, isTrue);
    });
  });

  group('deload per muscle group', () {
    final histories = [
      for (final d in [2, 4, 6, 8])
        _session(_squat, ago(d),
            weight: 100,
            target: 8,
            reps: [8, 8, 8],
            effort: ExerciseDifficulty.hard),
      _session(_bench, ago(3), weight: 80, target: 10, reps: [10, 10, 10]),
    ];

    test('only the overloaded group needs a deload', () {
      final groups = service.musclesNeedingDeload(histories, now: now);
      expect(groups, contains(MuscleGroup.legs));
      expect(groups, isNot(contains(MuscleGroup.chest)));
    });

    test('today: squat is deloaded, bench is not', () async {
      final result = await service.suggestNextWorkout(
        Workout(
          id: 'w',
          name: 'W',
          exercises: [
            WorkoutExercise(
                exercise: _squat, sets: 3, targetReps: 8, weight: 100),
            WorkoutExercise(
                exercise: _bench, sets: 3, targetReps: 10, weight: 80),
          ],
          createdAt: DateTime(2026),
        ),
        histories,
        profile: _profile(TrainingGoal.hypertrophy),
        now: now,
      );
      final today = (result['workout'] as Workout).exercises;
      expect(result['needsDeload'], isTrue);
      expect(today[0].weight, lessThanOrEqualTo(90));
      expect(today[0].sets, 2);
      expect(today[1].weight, 80);
      expect(today[1].sets, 3);
    });
  });
}
