import '../l10n/l10n.dart';
import 'exercise.dart';
import 'workout.dart';

class ExerciseSetResult {
  final int setNumber;
  final int actualReps;
  final double weight;
  final DateTime timestamp;

  final int? durationMinutes;

  final double? calories;

  ExerciseSetResult({
    required this.setNumber,
    required this.actualReps,
    required this.weight,
    required this.timestamp,
    this.durationMinutes,
    this.calories,
  });

  Map<String, dynamic> toJson() {
    return {
      'setNumber': setNumber,
      'actualReps': actualReps,
      'weight': weight,
      'timestamp': timestamp.toIso8601String(),
      if (durationMinutes != null) 'durationMinutes': durationMinutes,
      if (calories != null) 'calories': calories,
    };
  }

  factory ExerciseSetResult.fromJson(Map<String, dynamic> json) {
    return ExerciseSetResult(
      setNumber: json['setNumber'],
      actualReps: json['actualReps'],
      weight: (json['weight'] as num).toDouble(),
      timestamp: DateTime.parse(json['timestamp']),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ??
          _legacyCardioMinutes(json),
      calories: (json['calories'] as num?)?.toDouble(),
    );
  }
}

int? _legacyCardioMinutes(Map<String, dynamic> json) {
  final seconds = json['durationSeconds'] as num?;
  final isCardioSet = (json['actualReps'] ?? 0) == 0 &&
      ((json['weight'] as num?) ?? 0) == 0;
  if (seconds == null || seconds <= 0 || !isCardioSet) return null;
  return (seconds / 60).round();
}

class ExerciseResult {
  final Exercise exercise;
  final int targetSets;
  final int targetReps;
  final double targetWeight;
  final List<ExerciseSetResult> setResults;
  final ExerciseDifficulty? perceivedDifficulty;

  final int? targetDurationMinutes;
  final double? targetCalories;

  ExerciseResult({
    required this.exercise,
    required this.targetSets,
    required this.targetReps,
    required this.targetWeight,
    required this.setResults,
    this.perceivedDifficulty,
    this.targetDurationMinutes,
    this.targetCalories,
  });

  factory ExerciseResult.start(WorkoutExercise we) => ExerciseResult(
        exercise: we.exercise,
        targetSets: we.sets,
        targetReps: we.targetReps,
        targetWeight: we.weight,
        setResults: [],
        targetDurationMinutes: we.targetDurationMinutes,
        targetCalories: we.targetCalories,
      );

  int get totalMinutes =>
      setResults.fold(0, (s, r) => s + (r.durationMinutes ?? 0));

  double? get totalCalories => setResults.any((r) => r.calories != null)
      ? setResults.fold<double>(0, (s, r) => s + (r.calories ?? 0))
      : null;

  double setVolume(ExerciseSetResult set, {double bodyWeight = 0}) {
    final w = set.weight > 0 ? set.weight : bodyWeight;
    return w * set.actualReps * exercise.sidesMultiplier;
  }

  double totalVolume({double bodyWeight = 0}) => setResults.fold(
      0.0, (sum, s) => sum + setVolume(s, bodyWeight: bodyWeight));

  Map<String, dynamic> toJson() {
    return {
      'exercise': exercise.toJson(),
      'targetSets': targetSets,
      'targetReps': targetReps,
      'targetWeight': targetWeight,
      'setResults': setResults.map((e) => e.toJson()).toList(),
      'perceivedDifficulty': perceivedDifficulty?.name,
      if (targetDurationMinutes != null)
        'targetDurationMinutes': targetDurationMinutes,
      if (targetCalories != null) 'targetCalories': targetCalories,
    };
  }

  factory ExerciseResult.fromJson(Map<String, dynamic> json) {
    return ExerciseResult(
      exercise: Exercise.fromJson(json['exercise']),
      targetSets: json['targetSets'],
      targetReps: json['targetReps'],
      targetWeight: (json['targetWeight'] as num).toDouble(),
      setResults: (json['setResults'] as List)
          .map((e) => ExerciseSetResult.fromJson(e))
          .toList(),
      perceivedDifficulty: json['perceivedDifficulty'] != null
          ? ExerciseDifficulty.values.firstWhere(
              (e) => e.name == json['perceivedDifficulty'],
              orElse: () => ExerciseDifficulty.medium,
            )
          : null,
      targetDurationMinutes: (json['targetDurationMinutes'] as num?)?.toInt(),
      targetCalories: (json['targetCalories'] as num?)?.toDouble(),
    );
  }

  ExerciseResult copyWith({
    Exercise? exercise,
    int? targetSets,
    int? targetReps,
    double? targetWeight,
    List<ExerciseSetResult>? setResults,
    ExerciseDifficulty? perceivedDifficulty,
  }) {
    return ExerciseResult(
      exercise: exercise ?? this.exercise,
      targetSets: targetSets ?? this.targetSets,
      targetReps: targetReps ?? this.targetReps,
      targetWeight: targetWeight ?? this.targetWeight,
      setResults: setResults ?? this.setResults,
      perceivedDifficulty: perceivedDifficulty ?? this.perceivedDifficulty,
      targetDurationMinutes: targetDurationMinutes,
      targetCalories: targetCalories,
    );
  }
}

enum WorkoutSessionStatus {
  notStarted,
  inProgress,
  completed,
}

class WorkoutSession {
  final String id;
  final String workoutId;
  final String workoutName;
  final DateTime startTime;
  final DateTime? endTime;
  final List<ExerciseResult> exerciseResults;
  final WorkoutSessionStatus status;
  final int totalDurationSeconds;
  final String? userId;

  WorkoutSession({
    required this.id,
    required this.workoutId,
    required this.workoutName,
    required this.startTime,
    this.endTime,
    required this.exerciseResults,
    required this.status,
    required this.totalDurationSeconds,
    this.userId,
  });

  String get displayName =>
      workoutId.startsWith('quick_') ? L10n.current.quickWorkout : workoutName;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'workoutId': workoutId,
      'workoutName': workoutName,
      'startTime': startTime.toIso8601String(),
      'endTime': endTime?.toIso8601String(),
      'exerciseResults': exerciseResults.map((e) => e.toJson()).toList(),
      'status': status.name,
      'totalDurationSeconds': totalDurationSeconds,
      'userId': userId,
    };
  }

  factory WorkoutSession.fromJson(Map<String, dynamic> json) {
    return WorkoutSession(
      id: json['id'],
      workoutId: json['workoutId'],
      workoutName: json['workoutName'],
      startTime: DateTime.parse(json['startTime']),
      endTime: json['endTime'] != null ? DateTime.parse(json['endTime']) : null,
      exerciseResults: (json['exerciseResults'] as List)
          .map((e) => ExerciseResult.fromJson(e))
          .toList(),
      status: WorkoutSessionStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => WorkoutSessionStatus.notStarted,
      ),
      totalDurationSeconds: json['totalDurationSeconds'],
      userId: json['userId'],
    );
  }

  WorkoutSession copyWith({
    String? id,
    String? workoutId,
    String? workoutName,
    DateTime? startTime,
    DateTime? endTime,
    List<ExerciseResult>? exerciseResults,
    WorkoutSessionStatus? status,
    int? totalDurationSeconds,
    String? userId,
  }) {
    return WorkoutSession(
      id: id ?? this.id,
      workoutId: workoutId ?? this.workoutId,
      workoutName: workoutName ?? this.workoutName,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      exerciseResults: exerciseResults ?? this.exerciseResults,
      status: status ?? this.status,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      userId: userId ?? this.userId,
    );
  }
}
