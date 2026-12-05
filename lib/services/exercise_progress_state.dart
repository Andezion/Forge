import 'dart:math' as math;

import '../models/exercise.dart';
import '../models/workout_history.dart';
import '../models/workout_session.dart';

class SessionRecord {
  final DateTime date;

  final double weight;

  final int minReps;
  final int sets;
  final int targetReps;
  final ExerciseDifficulty? effort;

  final double e1RM;

  const SessionRecord({
    required this.date,
    required this.weight,
    required this.minReps,
    required this.sets,
    required this.targetReps,
    required this.effort,
    required this.e1RM,
  });
}

class ExerciseProgressState {
  static const int defaultLookbackDays = 180;
  static const double emaAlpha = 0.3;

  final List<SessionRecord> sessions;

  const ExerciseProgressState(this.sessions);

  bool get hasHistory => sessions.isNotEmpty;
  SessionRecord get last => sessions.last;

  static int rirFor(ExerciseDifficulty? effort) => switch (effort) {
        ExerciseDifficulty.easy => 4,
        ExerciseDifficulty.medium => 2,
        ExerciseDifficulty.hard => 0,
        null => 1,
      };

  static double estimate1RM(double weight, int reps, int rir) {
    if (weight <= 0 || reps <= 0) return 0.0;
    return weight * (1 + (reps + rir) / 30.0);
  }

  static double weightForReps(double e1RM, int reps, int rir) {
    if (e1RM <= 0 || reps <= 0) return 0.0;
    return e1RM / (1 + (reps + rir) / 30.0);
  }

  double get e1RM {
    double? ema;
    for (final s in sessions) {
      if (s.e1RM <= 0) continue;
      ema = ema == null ? s.e1RM : emaAlpha * s.e1RM + (1 - emaAlpha) * ema;
    }
    return ema ?? 0.0;
  }

  double get bestE1RM =>
      sessions.fold(0.0, (best, s) => s.e1RM > best ? s.e1RM : best);

  int daysSinceLast(DateTime now) =>
      hasHistory ? now.difference(last.date).inDays : 0;

  bool get isRegressing {
    final values = sessions.where((s) => s.e1RM > 0).toList();
    if (values.length < 3) return false;
    final n = values.length;
    return values[n - 1].e1RM < values[n - 2].e1RM &&
        values[n - 2].e1RM < values[n - 3].e1RM;
  }

  int trailingCount(bool Function(SessionRecord s) test) {
    var count = 0;
    for (var i = sessions.length - 1; i >= 0 && test(sessions[i]); i--) {
      count++;
    }
    return count;
  }

  static bool _matches(Exercise a, Exercise b) =>
      a.id == b.id || a.name.toLowerCase() == b.name.toLowerCase();

  static ExerciseProgressState fromHistory(
    Exercise exercise,
    List<WorkoutHistory> histories, {
    int lookbackDays = defaultLookbackDays,
    DateTime? now,
  }) {
    final from =
        (now ?? DateTime.now()).subtract(Duration(days: lookbackDays));
    final records = <SessionRecord>[];

    for (final h in histories) {
      if (h.date.isBefore(from)) continue;
      for (final er in h.session.exerciseResults) {
        if (!_matches(er.exercise, exercise)) continue;
        records.add(_record(h.date, er));
      }
    }
    records.sort((a, b) => a.date.compareTo(b.date));
    return ExerciseProgressState(records);
  }

  static SessionRecord _record(DateTime date, ExerciseResult er) {
    final rir = rirFor(er.perceivedDifficulty);

    if (er.setResults.isEmpty) {
      return SessionRecord(
        date: date,
        weight: er.targetWeight,
        minReps: er.targetReps,
        sets: er.targetSets,
        targetReps: er.targetReps,
        effort: er.perceivedDifficulty,
        e1RM: estimate1RM(er.targetWeight, er.targetReps, rir),
      );
    }

    final top = er.setResults.map((s) => s.weight).reduce(math.max);
    final working =
        er.setResults.where((s) => s.weight >= top * 0.95).toList();

    final minReps = working.map((s) => s.actualReps).reduce(math.min);
    final best = working
        .map((s) => estimate1RM(s.weight, s.actualReps, rir))
        .reduce(math.max);

    return SessionRecord(
      date: date,
      weight: top,
      minReps: minReps,
      sets: working.length,
      targetReps: er.targetReps,
      effort: er.perceivedDifficulty,
      e1RM: best,
    );
  }
}
