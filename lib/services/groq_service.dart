import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/exercise.dart';
import '../models/workout.dart';
import '../models/workout_history.dart';
import '../models/ai_suggested_workout.dart';
import '../models/injury_assessment.dart';
import '../models/nutrition_profile.dart';
import '../models/overall_rank_result.dart';
import '../models/strength_rank.dart';
import '../models/user.dart';
import '../models/workout_session.dart';
import 'ranking_service.dart';

const String _groqApiUrl = 'https://api.groq.com/openai/v1/chat/completions';
const String _model = 'openai/gpt-oss-120b';

enum TrainingDirection {
  fullBody,
  powerlifting,
  armWrestling,
  streetlifting,
}

extension TrainingDirectionDetails on TrainingDirection {
  String get displayName {
    switch (this) {
      case TrainingDirection.fullBody:
        return 'Full Body';
      case TrainingDirection.powerlifting:
        return 'Powerlifting';
      case TrainingDirection.armWrestling:
        return 'Arm Wrestling';
      case TrainingDirection.streetlifting:
        return 'Streetlifting';
    }
  }

  String get contextPrompt {
    switch (this) {
      case TrainingDirection.fullBody:
        return '''
TRAINING DIRECTION: Full Body
Goal: Balanced development of all major muscle groups.
Muscle Group Priorities (high → low): chest, back, legs, shoulders, core, biceps, triceps
Rules:
- Equal attention to upper body, lower body, and core
- Mix of compound and isolation exercises
- Aim for 2 exercises per major muscle group
- Include both bilateral and unilateral movements
''';
      case TrainingDirection.powerlifting:
        return '''
TRAINING DIRECTION: Powerlifting
Goal: Maximum strength in squat, bench press, and deadlift.
Muscle Group Priorities (high → low): legs, back, chest, core, triceps, shoulders
Rules:
- Squat, bench press, deadlift are MANDATORY if in library
- Accessory work must directly support the big 3
- Low reps (3-6), heavy weights
- Minimal isolation work — only what increases main lifts
''';
      case TrainingDirection.armWrestling:
        return '''
TRAINING DIRECTION: Arm Wrestling
Goal: Arm wrestling-specific strength.
Muscle Group Priorities (high → low): forearms, wrists, biceps, back, shoulders, triceps
Rules:
- MAXIMUM forearms/wrists/grip exercises — this is the #1 priority
- Include pronation, supination, wrist flexion/extension movements
- Back (lats/traps) and biceps are secondary priority
- Legs: MAXIMUM 1-2 exercises, only for general fitness
- Include hammer curls, wrist curls, pronation training if available
''';
      case TrainingDirection.streetlifting:
        return '''
TRAINING DIRECTION: Streetlifting / Calisthenics
Goal: Bodyweight strength and weighted calisthenics.
Muscle Group Priorities (high → low): back, chest, core, biceps, triceps, legs
Rules:
- Foundation: pull-ups, dips, push-ups, squats, core — these are base movements
- Progress toward skills: muscle-up, front lever, back lever, planche
- Add weight to basic movements for progression
- Balance push and pull movements
- Core stability is critical for skills
''';
    }
  }
}

class GroqService {
  final String? _apiKey;

  GroqService({String? apiKey}) : _apiKey = apiKey;

  String get _resolvedKey => _apiKey?.isNotEmpty == true
      ? _apiKey!
      : (dotenv.env['key'] ?? '');

  String? lastError;

  bool _hasApiKey() {
    if (_resolvedKey.isEmpty) {
      lastError = 'No Groq API key configured. Add one in Settings → AI.';
      debugPrint('[GROQ] $lastError');
      return false;
    }
    return true;
  }

  Future<AiSuggestedWorkout?> generateProgram({
    required List<WorkoutHistory> history,
    required List<Exercise> exercises,
    required TrainingDirection direction,
  }) async {
    lastError = null;
    if (!_hasApiKey()) return null;
    try {
      final prompt = _buildPrompt(history, exercises, direction);

      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'temperature': 0.7,
          'max_tokens': 2000,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are an expert fitness coach. You analyze workout history and create personalized training programs. Always respond with valid JSON only, no extra text.',
            },
            {
              'role': 'user',
              'content': prompt,
            },
          ],
        }),
      ).timeout(const Duration(seconds: 25));

      if (response.statusCode != 200) {
        lastError = 'Groq API error ${response.statusCode}';
        debugPrint('[GROQ] Error ${response.statusCode}: ${response.body}');
        return null;
      }

      final data = jsonDecode(response.body);
      final content = data['choices'][0]['message']['content'] as String;

      return _parseResponse(content, exercises);
    } on TimeoutException {
      lastError = 'Groq request timed out. Check your connection and try again.';
      debugPrint('[GROQ] Exception: timeout');
      return null;
    } catch (e) {
      lastError = 'Groq request failed: $e';
      debugPrint('[GROQ] Exception: $e');
      return null;
    }
  }

  String _buildPrompt(List<WorkoutHistory> history, List<Exercise> exercises,
      TrainingDirection direction) {
    final recentHistory = history.reversed.take(10).toList();
    final historySummary = recentHistory.map((h) {
      final date = '${h.date.day}.${h.date.month}.${h.date.year}';
      final exercisesSummary = h.session.exerciseResults.map((er) {
        final sets = er.setResults;
        if (sets.isEmpty) {
          return '${er.exercise.name}: ${er.targetSets}x${er.targetReps} @ ${er.targetWeight}kg (target)';
        }
        final avgReps = sets.isEmpty
            ? er.targetReps
            : (sets.map((s) => s.actualReps).reduce((a, b) => a + b) /
                    sets.length)
                .round();
        final avgWeight = sets.isEmpty
            ? er.targetWeight
            : sets.map((s) => s.weight).reduce((a, b) => a + b) / sets.length;
        return '${er.exercise.name}: ${sets.length}x$avgReps @ ${avgWeight.toStringAsFixed(1)}kg'
            '${er.exercise.isUnilateral ? ' (per side, each side trained separately)' : ''}';
      }).join(', ');
      return '[$date] ${h.session.workoutName}: $exercisesSummary';
    }).join('\n');

    final exerciseList = exercises.map((e) {
      final muscles = e.muscleGroups
          .map((mg) => '${mg.group.name}(${mg.intensity.name})')
          .join(', ');
      return '{"id":"${e.id}","name":"${e.name}","muscles":"$muscles","difficulty":"${e.difficulty.name}"}';
    }).join(',\n');

    return '''
You are an expert strength & conditioning coach. Your task is to design a workout program for an athlete.

${direction.contextPrompt}

WORKOUT HISTORY (last ${recentHistory.length} sessions):
${historySummary.isEmpty ? 'No history yet — this is a beginner session.' : historySummary}

AVAILABLE EXERCISES:
[$exerciseList]

RESEARCH INSTRUCTIONS:
For each exercise you select, do the following analysis before including it:
1. Identify which muscle groups it actually activates (primary, secondary, stabilizers)
2. Assess its difficulty — does the difficulty tag in the library match your knowledge?
3. Consider which exercises pair well with it in the same session
4. If an exercise name is unfamiliar or unclear, reason carefully from its name and any clues in the muscle tag data to estimate its purpose and difficulty
5. Avoid pairing exercises that heavily fatigue the same muscle group back-to-back

Based on the athlete's history and training direction above:
- Identify progression trends (weights, reps)
- Prioritize muscle groups according to the training direction rules
- Select exercises that complement each other well within the session

Return ONLY a JSON object (no markdown, no extra text):
{
  "name": "Program name (short, max 40 chars)",
  "exercises": [
    {
      "exerciseId": "id from the library above",
      "sets": 3,
      "targetReps": 8,
      "weight": 60.0
    }
  ],
  "reasoning": "3-4 sentences: explain why these specific exercises were chosen for this training direction, and how they support the athlete's current progression"
}

Rules:
- Include 6-8 exercises
- Use ONLY exerciseIds from the provided library
- Follow the muscle group priorities from the training direction
- Set realistic weights based on history (slightly progressive — about 2-5% more than last session)
- weight: 0.0 for bodyweight exercises
''';
  }

  Future<double?> estimateWorkoutCalories({
    required WorkoutSession session,
    required double bodyWeightKg,
  }) async {
    lastError = null;

    double userKcal = 0;
    int userKcalMinutes = 0;
    final toEstimate = <ExerciseResult>[];
    for (final er in session.exerciseResults) {
      final kcal = er.setResults.fold<double>(0, (s, r) => s + (r.calories ?? 0));
      if (er.exercise.exerciseType == ExerciseType.cardio && kcal > 0) {
        userKcal += kcal;
        userKcalMinutes +=
            er.setResults.fold<int>(0, (s, r) => s + (r.durationMinutes ?? 0));
      } else {
        toEstimate.add(er);
      }
    }
    if (toEstimate.isEmpty) return userKcal > 0 ? userKcal : null;

    if (!_hasApiKey()) return null;
    try {
      final summary = toEstimate.map((er) {
        final sets = er.setResults;
        if (er.exercise.exerciseType == ExerciseType.cardio) {
          final minutes =
              sets.fold<int>(0, (s, r) => s + (r.durationMinutes ?? 0));
          return '${er.exercise.name} (cardio): $minutes min';
        }
        if (sets.isEmpty) {
          return '${er.exercise.name}: ${er.targetSets}x${er.targetReps} @ ${er.targetWeight}kg';
        }
        final totalReps = sets.map((s) => s.actualReps).reduce((a, b) => a + b) *
            er.exercise.sidesMultiplier;
        if (er.exercise.exerciseType == ExerciseType.repsOnly) {
          return '${er.exercise.name}: ${sets.length} sets, $totalReps total reps (bodyweight)';
        }
        final avgWeight =
            sets.map((s) => s.weight).reduce((a, b) => a + b) / sets.length;
        return '${er.exercise.name}: ${sets.length}x$totalReps total reps @ ${avgWeight.toStringAsFixed(1)}kg';
      }).join('\n');

      final durationMin =
          (session.totalDurationSeconds ~/ 60 - userKcalMinutes).clamp(1, 1 << 20);

      final prompt = '''
Estimate the total calories burned during the following workout (strength and/or cardio).
Athlete body weight: ${bodyWeightKg.toStringAsFixed(1)} kg
Workout duration: $durationMin minutes

Exercises performed:
$summary

Return ONLY a JSON object (no markdown, no extra text):
{"caloriesBurned": 320, "reasoning": "Brief 1-sentence explanation"}
''';

      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'temperature': 0.3,
          'max_tokens': 800,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a sports science expert. Estimate calorie expenditure accurately. Respond with valid JSON only.',
            },
            {'role': 'user', 'content': prompt},
          ],
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        lastError = 'Groq API error ${response.statusCode}';
        return null;
      }

      final data = jsonDecode(response.body);
      final content = data['choices'][0]['message']['content'] as String;
      var jsonStr = content.trim();
      if (jsonStr.startsWith('```')) {
        jsonStr = jsonStr
            .replaceFirst(RegExp(r'^```[a-z]*\n?'), '')
            .replaceFirst(RegExp(r'\n?```$'), '')
            .trim();
      }
      final parsed = jsonDecode(jsonStr) as Map<String, dynamic>;
      return (parsed['caloriesBurned'] as num).toDouble() + userKcal;
    } on TimeoutException {
      lastError = 'Groq request timed out. Check your connection and try again.';
      debugPrint('[GROQ] estimateWorkoutCalories error: timeout');
      return null;
    } catch (e) {
      lastError = 'Groq request failed: $e';
      debugPrint('[GROQ] estimateWorkoutCalories error: $e');
      return null;
    }
  }

  Future<
      ({
        MacroTargets targets,
        List<MealSlot> mealSchedule,
        String reasoning
      })?> generateNutritionPlan({
    required double weightKg,
    required double heightCm,
    required int age,
    required Gender gender,
    required int trainingDaysPerWeek,
    required NutritionGoal goal,
    double workoutCaloriesBurned = 0,
  }) async {
    lastError = null;
    if (!_hasApiKey()) return null;
    try {
      final genderStr = gender.name;
      final prompt = '''
You are a certified sports nutritionist. Create a personalized daily nutrition plan.

ATHLETE PROFILE:
- Weight: ${weightKg.toStringAsFixed(1)} kg
- Height: ${heightCm.toStringAsFixed(0)} cm
- Age: $age years
- Gender: $genderStr
- Training days per week: $trainingDaysPerWeek
- Nutrition goal: ${goal.name} (calorie adjustment: ${goal.calorieAdjustment > 0 ? '+' : ''}${goal.calorieAdjustment} kcal/day)
- Calories burned in today's workout: ${workoutCaloriesBurned.toStringAsFixed(0)} kcal

Calculate:
1. Daily calorie target (TDEE-based with goal adjustment)
2. Protein, carbs, fat in grams
3. Daily water intake in ml
4. A meal schedule (3-5 meals) that distributes the macros throughout the day

Return ONLY a JSON object (no markdown, no extra text):
{
  "calories": 2200,
  "proteinG": 175,
  "carbsG": 230,
  "fatG": 70,
  "waterMl": 2800,
  "mealSchedule": [
    {"name": "Breakfast", "hour": 8, "minute": 0, "calories": 550, "proteinG": 44, "carbsG": 58, "fatG": 18},
    {"name": "Lunch", "hour": 13, "minute": 0, "calories": 770, "proteinG": 61, "carbsG": 80, "fatG": 24},
    {"name": "Dinner", "hour": 19, "minute": 0, "calories": 660, "proteinG": 53, "carbsG": 69, "fatG": 21},
    {"name": "Evening Snack", "hour": 21, "minute": 30, "calories": 220, "proteinG": 17, "carbsG": 23, "fatG": 7}
  ],
  "reasoning": "2-3 sentences explaining the rationale for these targets and meal timing"
}
''';

      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'temperature': 0.4,
          'max_tokens': 2000,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a certified sports nutritionist. Respond with valid JSON only, no extra text.',
            },
            {'role': 'user', 'content': prompt},
          ],
        }),
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        lastError = 'Groq API error ${response.statusCode}';
        debugPrint('[GROQ] nutrition plan error ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body);
      final content = data['choices'][0]['message']['content'] as String;
      var jsonStr = content.trim();
      if (jsonStr.startsWith('```')) {
        jsonStr = jsonStr
            .replaceFirst(RegExp(r'^```[a-z]*\n?'), '')
            .replaceFirst(RegExp(r'\n?```$'), '')
            .trim();
      }

      final parsed = jsonDecode(jsonStr) as Map<String, dynamic>;

      final targets = MacroTargets(
        calories: (parsed['calories'] as num).toDouble(),
        proteinG: (parsed['proteinG'] as num).toDouble(),
        carbsG: (parsed['carbsG'] as num).toDouble(),
        fatG: (parsed['fatG'] as num).toDouble(),
        waterMl: (parsed['waterMl'] as num).toDouble(),
      );

      final mealSchedule = (parsed['mealSchedule'] as List)
          .map((m) => MealSlot.fromJson(m as Map<String, dynamic>))
          .toList();

      final reasoning = parsed['reasoning'] as String? ?? '';

      return (
        targets: targets,
        mealSchedule: mealSchedule,
        reasoning: reasoning,
      );
    } on TimeoutException {
      lastError = 'Groq request timed out. Check your connection and try again.';
      debugPrint('[GROQ] generateNutritionPlan error: timeout');
      return null;
    } catch (e) {
      lastError = 'Groq request failed: $e';
      debugPrint('[GROQ] generateNutritionPlan error: $e');
      return null;
    }
  }

  Future<String?> matchExerciseToRecord(String exerciseId, String exerciseName) async {
    const cachePrefix = 'rankMatch_';
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('$cachePrefix$exerciseId');
    if (cached != null) return cached == 'none' ? null : cached;

    lastError = null;
    if (!_hasApiKey()) return null;

    try {
      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'temperature': 0.1,
          'max_tokens': 400,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a powerlifting expert. Match exercise names to standard competition lifts. Respond with valid JSON only.',
            },
            {
              'role': 'user',
              'content': '''
Does the exercise "$exerciseName" correspond to one of the 3 standard powerlifting competition lifts?
Rules:
- "squat" = back squat, low bar squat, high bar squat, competition squat
- "bench" = flat bench press, competition bench press
- "deadlift" = conventional deadlift, sumo deadlift, competition deadlift
- Variations like Romanian Deadlift, Pause Squat, Close Grip Bench are NOT competition lifts → null
- If unsure or it's a variation → null

Return ONLY JSON: {"match": "squat"|"bench"|"deadlift"|null, "confidence": 0.0-1.0}''',
            },
          ],
        }),
      ).timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        lastError = 'Groq API error ${response.statusCode}';
        return null;
      }

      final data = jsonDecode(response.body);
      var content = (data['choices'][0]['message']['content'] as String).trim();
      if (content.startsWith('```')) {
        content = content
            .replaceFirst(RegExp(r'^```[a-z]*\n?'), '')
            .replaceFirst(RegExp(r'\n?```$'), '')
            .trim();
      }
      final parsed = jsonDecode(content) as Map<String, dynamic>;
      final match = parsed['match'] as String?;
      final confidence = (parsed['confidence'] as num?)?.toDouble() ?? 0.0;

      final result = (match != null && confidence >= 0.75) ? match : null;
      await prefs.setString('$cachePrefix$exerciseId', result ?? 'none');
      return result;
    } on TimeoutException {
      lastError = 'Groq request timed out. Check your connection and try again.';
      debugPrint('[GROQ] matchExerciseToRecord error: timeout');
      return null;
    } catch (e) {
      lastError = 'Groq request failed: $e';
      debugPrint('[GROQ] matchExerciseToRecord error: $e');
      return null;
    }
  }

  Future<OverallRankResult?> estimateRankFromPartialProfile({
    double? bodyWeightKg,
    String? gender,
    String? experienceLevel,
    required int workoutCount,
    required Map<String, double> knownLifts,
  }) async {
    lastError = null;
    if (!_hasApiKey()) return null;
    try {
      final liftsSummary = knownLifts.isEmpty
          ? 'none recorded'
          : knownLifts.entries
              .map((e) => '${e.key}: ${e.value.toStringAsFixed(1)}kg')
              .join(', ');

      final prompt = '''
You are a strength-training coach estimating a coarse overall rank for a user with limited data.
Ranks (low to high): wooden, stone, iron, bronze, silver, gold, diamond.

ATHLETE PROFILE (partial — some fields may be unknown):
- Body weight: ${bodyWeightKg?.toStringAsFixed(1) ?? 'unknown'} kg
- Gender: ${gender ?? 'unknown'}
- Self-reported experience: ${experienceLevel ?? 'unknown'}
- Logged workouts: $workoutCount
- Known lift bests: $liftsSummary

Estimate a conservative overall rank. With this little data, default toward LOWER ranks unless evidence (heavy known lifts, advanced experience) clearly supports higher.

Return ONLY JSON: {"rank": "wooden"|"stone"|"iron"|"bronze"|"silver"|"gold"|"diamond", "confidence": 0.0-1.0, "reason": "one short sentence"}''';

      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'temperature': 0.2,
          'max_tokens': 600,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a conservative strength-training rank estimator. Respond with valid JSON only, no extra text.',
            },
            {'role': 'user', 'content': prompt},
          ],
        }),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        lastError = 'Groq API error ${response.statusCode}';
        return null;
      }

      final data = jsonDecode(response.body);
      var content = (data['choices'][0]['message']['content'] as String).trim();
      if (content.startsWith('```')) {
        content = content
            .replaceFirst(RegExp(r'^```[a-z]*\n?'), '')
            .replaceFirst(RegExp(r'\n?```$'), '')
            .trim();
      }
      final parsed = jsonDecode(content) as Map<String, dynamic>;
      final rankStr = parsed['rank'] as String?;
      final rank = StrengthRank.values.firstWhere(
        (r) => r.name == rankStr,
        orElse: () => StrengthRank.wooden,
      );
      final confidence =
          ((parsed['confidence'] as num?)?.toDouble() ?? 0.3).clamp(0.0, 0.6);
      final reason =
          parsed['reason'] as String? ?? 'Estimated from limited profile data.';

      return OverallRankResult(
        rank: rank,
        score: rank.minPercent,
        percentile: RankingAlgorithm.percentileForScore(rank.minPercent),
        dataSource: RankDataSource.aiEstimated,
        confidence: confidence,
        reason: reason,
        computedAt: DateTime.now(),
      );
    } on TimeoutException {
      lastError = 'Groq request timed out. Check your connection and try again.';
      debugPrint('[GROQ] estimateRankFromPartialProfile error: timeout');
      return null;
    } catch (e) {
      lastError = 'Groq request failed: $e';
      debugPrint('[GROQ] estimateRankFromPartialProfile error: $e');
      return null;
    }
  }

  Future<InjuryAssessment?> assessInjury({
    required String injury,
    String details = '',
    int? age,
    String? experienceLevel,
    String languageCode = 'en',
  }) async {
    lastError = null;
    if (!_hasApiKey()) return null;

    final groups = MuscleGroup.values
        .where((g) => g != MuscleGroup.cardio)
        .map((g) => g.name)
        .join(', ');
    final language = switch (languageCode) {
      'ru' => 'Russian',
      'pl' => 'Polish',
      _ => 'English',
    };

    final prompt = '''
Assess how an injury or physical limitation should restrict strength training.

INJURY / LIMITATION: "$injury"
USER'S DESCRIPTION: ${details.trim().isEmpty ? 'none given — assume a typical, moderate, currently healed-but-sensitive case' : '"${details.trim()}"'}
Athlete age: ${age ?? 'unknown'}
Experience: ${experienceLevel ?? 'unknown'}

Output a LOAD COEFFICIENT from 0.0 to 1.0:
- 1.0 = no real limitation, train normally
- 0.8-0.9 = minor discomfort, slightly reduce load on affected areas
- 0.5-0.7 = moderate injury, noticeably reduced load, avoid heavy/max efforts
- 0.2-0.4 = severe / recent injury or post-surgery, only light rehab-style work
- 0.0-0.1 = the area cannot be loaded at all (missing limb, amputation, paralysis, acute fracture)

Then give a coefficient for EACH affected muscle group (same 0.0-1.0 scale).
Allowed muscle groups: $groups
Only list groups that are actually affected; unaffected groups are assumed 1.0.
Example: a missing arm → biceps, triceps, forearms, wrists ≈ 0.0; chest, shoulders ≈ 0.1; back ≈ 0.5.
Example: mild knee pain → legs 0.7, glutes 0.85, calves 0.85.

Return ONLY JSON (no markdown):
{"coefficient": 0.6, "muscles": {"legs": 0.5, "glutes": 0.7}, "reasoning": "1-2 sentences in $language explaining the rating and what to avoid"}''';

    try {
      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'temperature': 0.2,
          'max_tokens': 800,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a sports physiotherapist and strength coach. Rate injury severity conservatively. Respond with valid JSON only.',
            },
            {'role': 'user', 'content': prompt},
          ],
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        lastError = 'Groq API error ${response.statusCode}';
        debugPrint('[GROQ] assessInjury ${response.statusCode}: ${response.body}');
        return null;
      }

      final data = jsonDecode(response.body);
      var content = (data['choices'][0]['message']['content'] as String).trim();
      if (content.startsWith('```')) {
        content = content
            .replaceFirst(RegExp(r'^```[a-z]*\n?'), '')
            .replaceFirst(RegExp(r'\n?```$'), '')
            .trim();
      }
      final parsed = jsonDecode(content) as Map<String, dynamic>;
      final overall =
          ((parsed['coefficient'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0);

      final muscles = <MuscleGroup, double>{};
      final rawMuscles = parsed['muscles'];
      if (rawMuscles is Map) {
        for (final e in rawMuscles.entries) {
          final group = MuscleGroup.values
              .where((g) => g.name == e.key.toString().toLowerCase())
              .firstOrNull;
          if (group == null || group == MuscleGroup.cardio) continue;
          if (e.value is! num) continue;
          muscles[group] = (e.value as num).toDouble().clamp(0.0, 1.0);
        }
      }

      return InjuryAssessment(
        injury: injury,
        details: details,
        coefficient: overall,
        muscleCoefficients: muscles,
        reasoning: parsed['reasoning'] as String? ?? '',
        source: InjuryAssessmentSource.ai,
        assessedAt: DateTime.now(),
      );
    } on TimeoutException {
      lastError = 'Groq request timed out. Check your connection and try again.';
      debugPrint('[GROQ] assessInjury error: timeout');
      return null;
    } catch (e) {
      lastError = 'Groq request failed: $e';
      debugPrint('[GROQ] assessInjury error: $e');
      return null;
    }
  }

  AiSuggestedWorkout? _parseResponse(String content, List<Exercise> exercises) {
    try {
      var jsonStr = content.trim();
      if (jsonStr.startsWith('```')) {
        jsonStr = jsonStr
            .replaceFirst(RegExp(r'^```[a-z]*\n?'), '')
            .replaceFirst(RegExp(r'\n?```$'), '')
            .trim();
      }

      final Map<String, dynamic> json = jsonDecode(jsonStr);

      final exerciseMap = {for (var e in exercises) e.id: e};

      final workoutExercises = <WorkoutExercise>[];
      for (final item in json['exercises'] as List) {
        final exerciseId = item['exerciseId'] as String;
        final exercise = exerciseMap[exerciseId];
        if (exercise == null) {
          debugPrint('[GROQ] Unknown exerciseId: $exerciseId, skipping');
          continue;
        }
        workoutExercises.add(WorkoutExercise(
          exercise: exercise,
          sets: (item['sets'] as num).toInt(),
          targetReps: (item['targetReps'] as num).toInt(),
          weight: (item['weight'] as num).toDouble(),
        ));
      }

      if (workoutExercises.isEmpty) {
        debugPrint('[GROQ] No valid exercises in response');
        return null;
      }

      final now = DateTime.now();
      final workout = Workout(
        id: 'ai_suggested_${now.millisecondsSinceEpoch}',
        name: json['name'] as String,
        exercises: workoutExercises,
        createdAt: now,
      );

      return AiSuggestedWorkout(
        id: 'suggestion_${now.millisecondsSinceEpoch}',
        workout: workout,
        reasoning: json['reasoning'] as String,
        generatedAt: now,
      );
    } catch (e) {
      lastError = 'Failed to parse the AI response.';
      debugPrint('[GROQ] Parse error: $e\nContent: $content');
      return null;
    }
  }

  Future<GroqTestResult> testConnection() async {
    if (_resolvedKey.isEmpty) {
      return const GroqTestResult(
        success: false,
        message: 'No API key configured.',
      );
    }

    try {
      final response = await http.post(
        Uri.parse(_groqApiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_resolvedKey',
        },
        body: jsonEncode({
          'model': _model,
          'reasoning_effort': 'low',
          'max_tokens': 200,
          'messages': [
            {'role': 'user', 'content': 'Reply with just: OK'},
          ],
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return const GroqTestResult(
          success: true,
          message: 'Connected — the key works.',
        );
      }
      if (response.statusCode == 401) {
        return const GroqTestResult(
          success: false,
          message: 'Invalid API key (401 Unauthorized).',
        );
      }
      if (response.statusCode == 429) {
        return const GroqTestResult(
          success: false,
          message: 'Key is valid, but rate-limited (429) right now.',
        );
      }
      debugPrint('[GROQ] testConnection ${response.statusCode}: ${response.body}');
      String? detail;
      try {
        detail = jsonDecode(response.body)['error']?['message'] as String?;
      } catch (_) {}
      return GroqTestResult(
        success: false,
        message: 'Groq API error ${response.statusCode}'
            '${detail != null ? ': $detail' : '.'}',
      );
    } on TimeoutException {
      return const GroqTestResult(
        success: false,
        message: 'Request timed out. Check your internet connection.',
      );
    } catch (e) {
      return GroqTestResult(
        success: false,
        message: 'Request failed: $e',
      );
    }
  }
}

class GroqTestResult {
  final bool success;
  final String message;

  const GroqTestResult({required this.success, required this.message});
}
