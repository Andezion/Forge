import 'package:flutter_test/flutter_test.dart';
import 'package:dyplom/models/exercise.dart';
import 'package:dyplom/models/user.dart';
import 'package:dyplom/models/wellness_entry.dart';
import 'package:dyplom/models/workout.dart';
import 'package:dyplom/models/workout_history.dart';
import 'package:dyplom/models/workout_session.dart';
import 'package:dyplom/services/muscle_recovery_tracker.dart';
import 'package:dyplom/services/progression_service.dart';
import 'package:dyplom/services/wellness_service.dart';

final _bench = Exercise(
  id: 'bench',
  name: 'Bench Press',
  description: '',
  difficulty: ExerciseDifficulty.medium,
  createdAt: DateTime(2026),
  muscleGroups: const [
    MuscleGroupTag(
        group: MuscleGroup.chest, intensity: MuscleGroupIntensity.primary),
    MuscleGroupTag(
        group: MuscleGroup.core, intensity: MuscleGroupIntensity.stabilizer),
  ],
);

final _squat = Exercise(
  id: 'squat',
  name: 'Squat',
  description: '',
  difficulty: ExerciseDifficulty.medium,
  createdAt: DateTime(2026),
  muscleGroups: const [
    MuscleGroupTag(
        group: MuscleGroup.legs, intensity: MuscleGroupIntensity.primary),
  ],
);

WorkoutHistory _history(
  Exercise exercise,
  DateTime date, {
  double weight = 80,
  int reps = 10,
  int sets = 3,
  ExerciseDifficulty difficulty = ExerciseDifficulty.medium,
}) {
  return WorkoutHistory(
    id: 'h_${exercise.id}_${date.millisecondsSinceEpoch}',
    date: date,
    session: WorkoutSession(
      id: 's_${date.millisecondsSinceEpoch}',
      workoutId: 'w1',
      workoutName: 'W',
      startTime: date,
      exerciseResults: [
        ExerciseResult(
          exercise: exercise,
          targetSets: sets,
          targetReps: reps,
          targetWeight: weight,
          setResults: List.generate(
            sets,
            (i) => ExerciseSetResult(
              setNumber: i + 1,
              actualReps: reps,
              weight: weight,
              timestamp: date,
              durationSeconds: 60,
            ),
          ),
          perceivedDifficulty: difficulty,
        ),
      ],
      status: WorkoutSessionStatus.completed,
      totalDurationSeconds: 3600,
    ),
  );
}

Workout _workout({int sets = 3, double weight = 80}) => Workout(
      id: 'w1',
      name: 'W',
      exercises: [
        WorkoutExercise(
            exercise: _bench, sets: sets, targetReps: 10, weight: weight),
      ],
      createdAt: DateTime(2026),
    );

final _profile = UserProfile(
  goals: [TrainingGoal.hypertrophy],
  experienceLevel: ExperienceLevel.intermediate,
  trainingFocus: const [],
  preferredIntensity: TrainingIntensity.moderate,
  age: 30,
);

WellnessEntry _wellness(DateTime at, {bool bad = false}) => WellnessEntry(
      timestamp: at,
      answers: bad
          ? {
              'Energy': 1,
              'Mood': 1,
              'Tiredness': 5,
              'Stress': 5,
              'Muscle soreness': 5,
            }
          : {
              'Energy': 4,
              'Mood': 4,
              'Tiredness': 2,
              'Stress': 2,
              'Muscle soreness': 2,
            },
    );

void main() {
  final service = ProgressionService();
  final now = DateTime.now();

  group('plan vs today', () {
    final histories = [
      for (var i = 1; i <= 3; i++)
        _history(_bench, now.subtract(Duration(days: i * 3))),
    ];

    test('bad wellness lowers today but not the plan', () async {
      final result = await service.suggestNextWorkout(
        _workout(),
        histories,
        profile: _profile,
        todayWellness: _wellness(now, bad: true),
      );
      final today = (result['workout'] as Workout).exercises.first;
      final plan = (result['plan'] as Workout).exercises.first;

      expect(plan.weight, 80);
      expect(plan.targetReps, 11);
      expect(today.weight, lessThan(80), reason: 'a bad day may go below last');
      expect(today.targetReps, plan.targetReps);
      expect(today.sets, lessThan(plan.sets));
    });

    test('saving right after a workout does not bake in recovery', () async {
      final justTrained = [...histories, _history(_bench, now)];
      final result = await service.suggestNextWorkout(
        _workout(),
        justTrained,
        profile: _profile,
        applyDailyAdjustments: false,
      );
      final saved = (result['workout'] as Workout).exercises.first;
      expect(saved.weight, 80);
      expect(saved.targetReps, 11);
    });

    test('sets do not ratchet past the goal target', () async {
      final result = await service.suggestNextWorkout(
        _workout(sets: 4),
        histories,
        profile: _profile,
        applyDailyAdjustments: false,
      );
      expect((result['plan'] as Workout).exercises.first.sets, 4);
    });

    test('completed but hard sessions hold the weight', () async {
      final hard = [
        for (var i = 1; i <= 3; i++)
          _history(_bench, now.subtract(Duration(days: i * 3)),
              difficulty: ExerciseDifficulty.hard),
      ];
      final result = await service.suggestNextWorkout(
        _workout(),
        hard,
        profile: _profile,
        applyDailyAdjustments: false,
      );
      expect((result['plan'] as Workout).exercises.first.weight, 80);
    });
  });

  group('shouldDeload', () {
    test('looks at the newest workouts regardless of list order', () {
      final oldHard = [
        for (var i = 0; i < 6; i++)
          _history(_bench, now.subtract(Duration(days: 60 + i)),
              difficulty: ExerciseDifficulty.hard),
      ];
      final recentEasy = [
        for (var i = 0; i < 6; i++)
          _history(_bench, now.subtract(Duration(days: 1 + i)),
              difficulty: ExerciseDifficulty.easy),
      ];
      expect(service.shouldDeload([...oldHard, ...recentEasy]), isFalse);
      expect(service.shouldDeload([...recentEasy, ...oldHard]), isFalse);
    });
  });

  group('WellnessService.todayFrom', () {
    test('ignores an entry from yesterday', () {
      final yesterday = now.subtract(const Duration(days: 1));
      expect(WellnessService.todayFrom([_wellness(yesterday)], now: now),
          isNull);
    });

    test('picks the newest entry whatever the list order', () {
      final morning = DateTime(now.year, now.month, now.day, 8);
      final evening = DateTime(now.year, now.month, now.day, 20);
      final older = _wellness(morning);
      final newer = _wellness(evening, bad: true);
      expect(WellnessService.todayFrom([older, newer], now: evening), newer);
      expect(WellnessService.todayFrom([newer, older], now: evening), newer);
    });
  });

  group('MuscleRecoveryTracker fatigue model', () {
    final tracker = MuscleRecoveryTracker(age: 25);

    WorkoutHistory heavyLegs(DateTime at) => _history(_squat, at,
        sets: 6, weight: 100, difficulty: ExerciseDifficulty.hard);

    RecoveryStatus legsAfter(MuscleRecoveryTracker t, int hours) {
      final trained = now.subtract(Duration(hours: hours));
      final priority = t.calculateRecoveryPriority([heavyLegs(trained)],
          now: now)[MuscleGroup.legs]!;
      return MuscleRecoveryTracker.statusFor(priority);
    }

    test('6 hard leg sets go red -> orange -> yellow -> green', () {
      expect(legsAfter(tracker, 0), RecoveryStatus.rest);
      expect(legsAfter(tracker, 24), RecoveryStatus.recovering);
      expect(legsAfter(tracker, 48), RecoveryStatus.almostReady);
      expect(legsAfter(tracker, 96), RecoveryStatus.ready);
    });

    test('a light session tires less than a heavy one', () {
      final light = tracker.calculateRecovery(
          [_history(_bench, now, sets: 2, difficulty: ExerciseDifficulty.easy)],
          now: now)[MuscleGroup.chest]!;
      final heavy = tracker.calculateRecovery(
          [_history(_bench, now, sets: 6, difficulty: ExerciseDifficulty.hard)],
          now: now)[MuscleGroup.chest]!;
      expect(light, greaterThan(heavy));
      expect(MuscleRecoveryTracker.statusFor(light), RecoveryStatus.ready);
    });

    test('stabilizer adds little fatigue and does not count as trained', () {
      final history = [_history(_bench, now, sets: 3)];
      final recovery = tracker.calculateRecovery(history, now: now);
      final days = tracker.calculateDaysSinceLastTraining(history, now: now);
      expect(recovery[MuscleGroup.core], greaterThan(0.9));
      expect(days[MuscleGroup.chest], 0);
      expect(days[MuscleGroup.core], MuscleRecoveryTracker.untrainedDays);
    });

    test('older people recover more slowly', () {
      final older = MuscleRecoveryTracker(age: 62);
      final trained = now.subtract(const Duration(hours: 48));
      final young = tracker.calculateRecovery([heavyLegs(trained)],
          now: now)[MuscleGroup.legs]!;
      final old = older.calculateRecovery([heavyLegs(trained)],
          now: now)[MuscleGroup.legs]!;
      expect(old, lessThan(young));
    });

    test('only the recent window is read', () {
      final old = heavyLegs(now.subtract(const Duration(days: 20)));
      expect(tracker.calculateFatigue([old], now: now)[MuscleGroup.legs], 0);
    });

    test('a long-untrained recovered muscle gets extra priority', () {
      final p = tracker.calculateRecoveryPriority([], now: now);
      expect(p[MuscleGroup.chest], greaterThan(1.0));
    });

    test('exercise factor follows its least recovered primary muscle', () {
      final recovery = tracker.calculateRecovery(
          [_history(_bench, now, sets: 8, difficulty: ExerciseDifficulty.hard)],
          now: now);
      expect(MuscleRecoveryTracker.exerciseRecoveryFactor(_bench, recovery),
          0.85);
      expect(MuscleRecoveryTracker.exerciseRecoveryFactor(_squat, recovery),
          1.0);
    });
  });

  test('today is lowered when the muscles are still tired', () async {
    final histories = [
      for (var i = 1; i <= 3; i++)
        _history(_bench, now.subtract(Duration(days: i * 3))),
      _history(_bench, now.subtract(const Duration(hours: 2)),
          sets: 8, difficulty: ExerciseDifficulty.hard),
    ];
    final result = await service.suggestNextWorkout(
      _workout(),
      histories,
      profile: _profile,
    );
    final today = (result['workout'] as Workout).exercises.first;
    final plan = (result['plan'] as Workout).exercises.first;
    expect(today.weight, lessThan(plan.weight));
  });

  test('detraining only after two weeks off', () {
    expect(service.detrainingModifier(10), 1.0);
    expect(service.detrainingModifier(21), closeTo(0.95, 1e-9));
    expect(service.detrainingModifier(200), 0.8);
  });
}
