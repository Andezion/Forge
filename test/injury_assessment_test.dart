import 'package:flutter_test/flutter_test.dart';
import 'package:dyplom/models/exercise.dart';
import 'package:dyplom/models/injury_assessment.dart';
import 'package:dyplom/services/injury_assessment_service.dart';

Exercise _exercise(List<MuscleGroupTag> tags) => Exercise(
      id: 'e',
      name: 'e',
      description: '',
      difficulty: ExerciseDifficulty.medium,
      createdAt: DateTime(2026),
      muscleGroups: tags,
    );

void main() {
  final squat = _exercise(const [
    MuscleGroupTag(group: MuscleGroup.legs, intensity: MuscleGroupIntensity.primary),
    MuscleGroupTag(group: MuscleGroup.glutes, intensity: MuscleGroupIntensity.secondary),
    MuscleGroupTag(group: MuscleGroup.core, intensity: MuscleGroupIntensity.stabilizer),
  ]);
  final bench = _exercise(const [
    MuscleGroupTag(group: MuscleGroup.chest, intensity: MuscleGroupIntensity.primary),
    MuscleGroupTag(group: MuscleGroup.triceps, intensity: MuscleGroupIntensity.secondary),
  ]);

  group('InjuryAssessmentService.heuristic', () {
    test('no injury keywords for unrelated text → no muscles', () {
      final a = InjuryAssessmentService.heuristic(injury: 'xyz');
      expect(a.muscleCoefficients, isEmpty);
    });

    test('knee with default severity limits legs', () {
      final a = InjuryAssessmentService.heuristic(injury: 'knee');
      expect(a.coefficient, closeTo(0.6, 1e-9));
      expect(a.muscleCoefficients[MuscleGroup.legs], closeTo(0.6, 1e-9));
      expect(a.muscleCoefficients.containsKey(MuscleGroup.chest), isFalse);
    });

    test('missing leg gives coefficient 0', () {
      final a = InjuryAssessmentService.heuristic(injury: 'нет левой ноги');
      expect(a.coefficient, 0.0);
      expect(a.muscleCoefficients[MuscleGroup.legs], 0.0);
    });

    test('mild description raises coefficient', () {
      final a = InjuryAssessmentService.heuristic(
          injury: 'shoulder', details: 'mild pain sometimes');
      expect(a.coefficient, closeTo(0.8, 1e-9));
    });
  });

  group('InjuryAssessmentService.manual', () {
    test('user-set regions drive muscles and overall = strictest', () {
      final a = InjuryAssessmentService.manual(
        injury: 'old crash',
        regions: const {'elbow': 0.3, 'knee': 0.8},
      );
      expect(a.source, InjuryAssessmentSource.manual);
      expect(a.coefficient, closeTo(0.3, 1e-9));
      expect(a.muscleCoefficients[MuscleGroup.biceps], closeTo(0.37, 1e-9));
      expect(a.muscleCoefficients[MuscleGroup.legs], closeTo(0.8, 1e-9));
    });

    test('manual assessment survives json round trip', () {
      final a = InjuryAssessmentService.manual(
          injury: 'x', regions: const {'arm': 0.0});
      final b = InjuryAssessment.fromJson(a.toJson());
      expect(b.source, InjuryAssessmentSource.manual);
      expect(b.regions, {'arm': 0.0});
      expect(b.muscleCoefficients[MuscleGroup.biceps], 0.0);
    });
  });

  group('InjuryCoefficients', () {
    test('no injuries → exercise coefficient 1', () {
      expect(InjuryCoefficients.forExercise(squat, const {}), 1.0);
    });

    test('primary muscle takes full coefficient', () {
      final k = InjuryCoefficients.forExercise(
          squat, const {MuscleGroup.legs: 0.5});
      expect(k, closeTo(0.5, 1e-9));
    });

    test('secondary muscle is softened', () {
      final k = InjuryCoefficients.forExercise(
          bench, const {MuscleGroup.triceps: 0.0});
      expect(k, closeTo(0.4, 1e-9));
    });

    test('missing leg makes squat contraindicated, bench untouched', () {
      final coefs = InjuryCoefficients.combine([
        InjuryAssessmentService.heuristic(injury: 'missing leg'),
      ]);
      expect(InjuryCoefficients.isContraindicated(
          InjuryCoefficients.forExercise(squat, coefs)), isTrue);
      expect(InjuryCoefficients.forExercise(bench, coefs), 1.0);
    });

    test('combine keeps the strictest value per muscle', () {
      final coefs = InjuryCoefficients.combine([
        InjuryAssessmentService.heuristic(injury: 'knee'),
        InjuryAssessmentService.heuristic(injury: 'ankle'),
      ]);
      expect(coefs[MuscleGroup.calves], closeTo(0.6, 1e-9));
      expect(coefs[MuscleGroup.legs], closeTo(0.6, 1e-9));
    });
  });
}
