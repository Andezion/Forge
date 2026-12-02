import 'exercise.dart';

enum InjuryAssessmentSource { ai, heuristic, manual }

class InjuryAssessment {
  final String injury;
  final String details;
  final double coefficient;
  final Map<MuscleGroup, double> muscleCoefficients;
  final String reasoning;
  final InjuryAssessmentSource source;
  final DateTime assessedAt;

  final Map<String, double> regions;

  const InjuryAssessment({
    required this.injury,
    required this.details,
    required this.coefficient,
    required this.muscleCoefficients,
    required this.reasoning,
    required this.source,
    required this.assessedAt,
    this.regions = const {},
  });

  Map<String, dynamic> toJson() => {
        'injury': injury,
        'details': details,
        'coefficient': coefficient,
        'muscles': {
          for (final e in muscleCoefficients.entries) e.key.name: e.value,
        },
        'reasoning': reasoning,
        'source': source.name,
        'assessedAt': assessedAt.toIso8601String(),
        if (regions.isNotEmpty) 'regions': regions,
      };

  factory InjuryAssessment.fromJson(Map<String, dynamic> json) {
    final muscles = <MuscleGroup, double>{};
    final raw = json['muscles'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final group = MuscleGroup.values
            .where((g) => g.name == e.key.toString())
            .firstOrNull;
        if (group != null && e.value is num) {
          muscles[group] = (e.value as num).toDouble().clamp(0.0, 1.0);
        }
      }
    }
    return InjuryAssessment(
      injury: json['injury'] as String? ?? '',
      details: json['details'] as String? ?? '',
      coefficient:
          ((json['coefficient'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      muscleCoefficients: muscles,
      reasoning: json['reasoning'] as String? ?? '',
      source: InjuryAssessmentSource.values.firstWhere(
          (s) => s.name == json['source'],
          orElse: () => InjuryAssessmentSource.heuristic),
      assessedAt: DateTime.tryParse(json['assessedAt'] as String? ?? '') ??
          DateTime.now(),
      regions: {
        if (json['regions'] is Map)
          for (final e in (json['regions'] as Map).entries)
            if (e.value is num)
              e.key.toString(): (e.value as num).toDouble().clamp(0.0, 1.0),
      },
    );
  }
}

class InjuryCoefficients {
  static const double excludeThreshold = 0.25;

  static Map<MuscleGroup, double> combine(
      Iterable<InjuryAssessment> assessments) {
    final result = <MuscleGroup, double>{};
    for (final a in assessments) {
      for (final e in a.muscleCoefficients.entries) {
        final prev = result[e.key] ?? 1.0;
        if (e.value < prev) result[e.key] = e.value;
      }
    }
    return result;
  }

  static double forExercise(
      Exercise exercise, Map<MuscleGroup, double> muscleCoefficients) {
    if (muscleCoefficients.isEmpty) return 1.0;
    double k = 1.0;
    for (final tag in exercise.muscleGroups) {
      final c = muscleCoefficients[tag.group];
      if (c == null) continue;
      final weight = switch (tag.intensity) {
        MuscleGroupIntensity.primary => 1.0,
        MuscleGroupIntensity.secondary => 0.6,
        MuscleGroupIntensity.stabilizer => 0.3,
      };
      final effective = 1.0 - (1.0 - c) * weight;
      if (effective < k) k = effective;
    }
    return k.clamp(0.0, 1.0);
  }

  static bool isContraindicated(double k) => k < excludeThreshold;
}
