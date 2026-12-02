import '../models/exercise.dart';
import '../models/injury_assessment.dart';
import 'groq_service.dart';

class InjuryAssessmentService {
  final GroqService _groq;

  InjuryAssessmentService({String? apiKey})
      : _groq = GroqService(apiKey: apiKey);

  String? get lastError => _groq.lastError;

  Future<InjuryAssessment> assess({
    required String injury,
    String details = '',
    int? age,
    String? experienceLevel,
    String languageCode = 'en',
  }) async {
    final ai = await _groq.assessInjury(
      injury: injury,
      details: details,
      age: age,
      experienceLevel: experienceLevel,
      languageCode: languageCode,
    );
    if (ai != null) {
      if (ai.muscleCoefficients.isEmpty) {
        final regions = _regionsFor('$injury $details');
        if (regions.isNotEmpty) {
          return InjuryAssessment(
            injury: ai.injury,
            details: ai.details,
            coefficient: ai.coefficient,
            muscleCoefficients: _spread(regions, ai.coefficient),
            reasoning: ai.reasoning,
            source: ai.source,
            assessedAt: ai.assessedAt,
          );
        }
      }
      return ai;
    }
    return heuristic(injury: injury, details: details);
  }

  static const Map<String, Map<MuscleGroup, double>> _regionMuscles = {
    'knee': {MuscleGroup.legs: 1.0, MuscleGroup.glutes: 0.6, MuscleGroup.calves: 0.5},
    'lower back': {
      MuscleGroup.back: 0.9,
      MuscleGroup.core: 0.7,
      MuscleGroup.legs: 0.5,
      MuscleGroup.glutes: 0.5,
    },
    'shoulder': {
      MuscleGroup.shoulders: 1.0,
      MuscleGroup.chest: 0.8,
      MuscleGroup.triceps: 0.5,
      MuscleGroup.back: 0.5,
      MuscleGroup.biceps: 0.3,
    },
    'wrist': {
      MuscleGroup.wrists: 1.0,
      MuscleGroup.forearms: 0.9,
      MuscleGroup.biceps: 0.5,
      MuscleGroup.triceps: 0.5,
      MuscleGroup.chest: 0.4,
    },
    'elbow': {
      MuscleGroup.biceps: 0.9,
      MuscleGroup.triceps: 0.9,
      MuscleGroup.forearms: 0.8,
      MuscleGroup.wrists: 0.4,
    },
    'ankle': {MuscleGroup.calves: 1.0, MuscleGroup.legs: 0.7, MuscleGroup.glutes: 0.3},
    'hip': {MuscleGroup.glutes: 1.0, MuscleGroup.legs: 0.8, MuscleGroup.core: 0.4},
    'neck': {MuscleGroup.shoulders: 0.6, MuscleGroup.back: 0.5},
    'hamstring': {MuscleGroup.legs: 0.9, MuscleGroup.glutes: 0.6},
    'groin': {MuscleGroup.legs: 0.8, MuscleGroup.glutes: 0.5, MuscleGroup.core: 0.3},
    'arm': {
      MuscleGroup.biceps: 1.0,
      MuscleGroup.triceps: 1.0,
      MuscleGroup.forearms: 1.0,
      MuscleGroup.wrists: 1.0,
      MuscleGroup.shoulders: 0.9,
      MuscleGroup.chest: 0.9,
      MuscleGroup.back: 0.5,
    },
    'leg': {
      MuscleGroup.legs: 1.0,
      MuscleGroup.glutes: 1.0,
      MuscleGroup.calves: 1.0,
      MuscleGroup.core: 0.3,
    },
  };

  static const Map<String, List<String>> _regionKeywords = {
    'knee': ['knee', 'колен', 'kolan', 'acl', 'menisc', 'мениск', 'łąkot'],
    'lower back': ['lower back', 'back', 'спин', 'поясниц', 'грыж', 'plec', 'kręgosłup', 'hernia', 'przepuklin'],
    'shoulder': ['shoulder', 'плеч', 'ramie', 'bark', 'rotator', 'ротатор'],
    'wrist': ['wrist', 'запяст', 'кист', 'nadgarst'],
    'elbow': ['elbow', 'локт', 'łok', 'lokie'],
    'ankle': ['ankle', 'голеност', 'лодыж', 'kostk', 'stopa', 'стоп'],
    'hip': ['hip', 'тазобедр', 'бедр', 'biodr'],
    'neck': ['neck', 'шея', 'шеи', 'шейн', 'szyj', 'kark'],
    'hamstring': ['hamstring', 'бицепс бедра', 'подколен', 'dwugłow'],
    'groin': ['groin', 'пах', 'pachwin'],
    'arm': ['arm', 'hand', 'рук', 'кисть', 'ręk', 'ręce', 'dłoń'],
    'leg': ['leg', 'foot', 'ног', 'nog', 'noga'],
  };

  static const _missingKeywords = [
    'missing', 'amputat', 'no arm', 'no leg', 'no hand', 'no foot', 'no left',
    'no right', 'lost', 'paraly',
    'нет руки', 'нет ноги', 'нет кисти', 'нет стопы', 'нет лев', 'нет прав',
    'без руки', 'без ноги', 'отсутств', 'ампутац', 'парал',
    'brak', 'amputac', 'parali',
  ];
  static const _severeKeywords = [
    'tear', 'torn', 'rupture', 'surgery', 'fracture', 'broken', 'acute', 'hernia',
    'разрыв', 'операц', 'перелом', 'остр', 'грыж',
    'zerwan', 'operac', 'złaman', 'ostry', 'przepuklin',
  ];
  static const _mildKeywords = [
    'mild', 'slight', 'minor', 'old injury', 'healed', 'sometimes',
    'лёгк', 'легк', 'немного', 'слегка', 'стар', 'зажил', 'иногда',
    'lekk', 'trochę', 'stara', 'wyleczon', 'czasem',
  ];

  static List<String> _regionsFor(String text) {
    final t = text.toLowerCase();
    if (_regionMuscles.containsKey(t.trim())) return [t.trim()];
    final found = <String>[];
    for (final e in _regionKeywords.entries) {
      if (e.value.any(t.contains)) found.add(e.key);
    }
    if (found.contains('knee') || found.contains('ankle') ||
        found.contains('hip') || found.contains('hamstring')) {
      found.remove('leg');
    }
    if (found.contains('wrist') || found.contains('elbow') ||
        found.contains('shoulder')) {
      found.remove('arm');
    }
    return found;
  }

  static double _severityFor(String text) {
    final t = text.toLowerCase();
    if (_missingKeywords.any(t.contains)) return 0.0;
    if (_severeKeywords.any(t.contains)) return 0.3;
    if (_mildKeywords.any(t.contains)) return 0.8;
    return 0.6;
  }

  static Map<MuscleGroup, double> _spread(
      List<String> regions, double severity) {
    final result = <MuscleGroup, double>{};
    for (final region in regions) {
      final muscles = _regionMuscles[region] ?? const {};
      for (final e in muscles.entries) {
        final c = (1.0 - (1.0 - severity) * e.value).clamp(0.0, 1.0);
        final prev = result[e.key] ?? 1.0;
        if (c < prev) result[e.key] = c;
      }
    }
    return result;
  }

  static List<String> get regionKeys => _regionMuscles.keys.toList();

  static List<String> guessRegions(String text) => _regionsFor(text);

  static InjuryAssessment manual({
    required String injury,
    String details = '',
    required Map<String, double> regions,
  }) {
    final muscles = <MuscleGroup, double>{};
    for (final e in regions.entries) {
      final spread = _spread([e.key], e.value.clamp(0.0, 1.0));
      for (final m in spread.entries) {
        final prev = muscles[m.key] ?? 1.0;
        if (m.value < prev) muscles[m.key] = m.value;
      }
    }
    final overall = regions.isEmpty
        ? 1.0
        : regions.values.reduce((a, b) => a < b ? a : b).clamp(0.0, 1.0);
    return InjuryAssessment(
      injury: injury,
      details: details,
      coefficient: overall,
      muscleCoefficients: muscles,
      reasoning: '',
      source: InjuryAssessmentSource.manual,
      assessedAt: DateTime.now(),
      regions: Map.of(regions),
    );
  }

  static InjuryAssessment heuristic({
    required String injury,
    String details = '',
  }) {
    final text = '$injury $details';
    final severity = _severityFor(text);
    final regions = _regionsFor(injury).isNotEmpty
        ? _regionsFor(injury)
        : _regionsFor(text);
    return InjuryAssessment(
      injury: injury,
      details: details,
      coefficient: severity,
      muscleCoefficients: _spread(regions, severity),
      reasoning: '',
      source: InjuryAssessmentSource.heuristic,
      assessedAt: DateTime.now(),
    );
  }
}
