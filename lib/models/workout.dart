import 'exercise.dart';

class WorkoutExercise {
  final Exercise exercise;
  final int sets;
  final int targetReps;
  final double weight;

  final int? targetDurationMinutes;

  final double? targetCalories;

  final List<Exercise> alternativeExercises;

  WorkoutExercise({
    required this.exercise,
    required int sets,
    required this.targetReps,
    required this.weight,
    this.targetDurationMinutes,
    this.targetCalories,
    this.alternativeExercises = const [],
  }) : sets = exercise.exerciseType == ExerciseType.cardio ? 1 : sets;

  bool get isCardio => exercise.exerciseType == ExerciseType.cardio;

  bool get progressesByCalories =>
      isCardio && targetCalories != null && targetCalories! > 0;

  Map<String, dynamic> toJson() {
    return {
      'exercise': exercise.toJson(),
      'sets': sets,
      'targetReps': targetReps,
      'weight': weight,
      'targetDurationMinutes': targetDurationMinutes,
      if (targetCalories != null) 'targetCalories': targetCalories,
      'alternativeExercises':
          alternativeExercises.map((e) => e.toJson()).toList(),
    };
  }

  factory WorkoutExercise.fromJson(Map<String, dynamic> json) {
    return WorkoutExercise(
      exercise: Exercise.fromJson(json['exercise']),
      sets: json['sets'] ?? 0,
      targetReps: json['targetReps'] ?? 0,
      weight: (json['weight'] as num?)?.toDouble() ?? 0.0,
      targetDurationMinutes: (json['targetDurationMinutes'] as num?)?.toInt(),
      targetCalories: (json['targetCalories'] as num?)?.toDouble(),
      alternativeExercises: json['alternativeExercises'] != null
          ? (json['alternativeExercises'] as List)
              .map((e) => Exercise.fromJson(e))
              .toList()
          : json['alternativeExercise'] != null
              ? [Exercise.fromJson(json['alternativeExercise'])]
              : [],
    );
  }

  WorkoutExercise copyWith({
    Exercise? exercise,
    int? sets,
    int? targetReps,
    double? weight,
    int? targetDurationMinutes,
    bool clearDuration = false,
    double? targetCalories,
    bool clearCalories = false,
    List<Exercise>? alternativeExercises,
  }) {
    return WorkoutExercise(
      exercise: exercise ?? this.exercise,
      sets: sets ?? this.sets,
      targetReps: targetReps ?? this.targetReps,
      weight: weight ?? this.weight,
      targetDurationMinutes: clearDuration
          ? null
          : targetDurationMinutes ?? this.targetDurationMinutes,
      targetCalories:
          clearCalories ? null : targetCalories ?? this.targetCalories,
      alternativeExercises:
          alternativeExercises ?? this.alternativeExercises,
    );
  }
}

class Workout {
  final String id;
  final String name;
  final List<WorkoutExercise> exercises;
  final DateTime createdAt;
  final String? userId;

  final String? sourcePublicId;

  Workout({
    required this.id,
    required this.name,
    required this.exercises,
    required this.createdAt,
    this.userId,
    this.sourcePublicId,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'exercises': exercises.map((e) => e.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'userId': userId,
      if (sourcePublicId != null) 'sourcePublicId': sourcePublicId,
    };
  }

  factory Workout.fromJson(Map<String, dynamic> json) {
    return Workout(
      id: json['id'],
      name: json['name'],
      exercises: (json['exercises'] as List)
          .map((e) => WorkoutExercise.fromJson(e))
          .toList(),
      createdAt: DateTime.parse(json['createdAt']),
      userId: json['userId'],
      sourcePublicId: json['sourcePublicId'] as String?,
    );
  }

  Workout copyWith({
    String? id,
    String? name,
    List<WorkoutExercise>? exercises,
    DateTime? createdAt,
    String? userId,
    String? sourcePublicId,
  }) {
    return Workout(
      id: id ?? this.id,
      name: name ?? this.name,
      exercises: exercises ?? this.exercises,
      createdAt: createdAt ?? this.createdAt,
      userId: userId ?? this.userId,
      sourcePublicId: sourcePublicId ?? this.sourcePublicId,
    );
  }
}
