import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'firebase_options.dart';

import 'services/auth_service.dart';
import 'services/tour_service.dart';
import 'constants/app_strings.dart';
import 'screens/login_screen.dart';
import 'services/data_manager.dart';
import 'services/theme_service.dart';
import 'services/profile_service.dart';
import 'services/wellness_service.dart';
import 'services/friends_service.dart';
import 'services/challenge_service.dart';
import 'services/settings_service.dart';
import 'services/workout_recommendation_service.dart';
import 'services/leaderboard_service.dart';
import 'services/ranking_service.dart';
import 'services/nutrition_service.dart';
import 'services/personal_challenge_service.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final dataManager = DataManager();
  await dataManager.initialize();

  final appColor = AppColor();
  await appColor.load();

  final profileService = ProfileService();
  await profileService.load();

  final wellnessService = WellnessService();
  await wellnessService.load();

  final authService = AuthService();

  final friendsService = FriendsService();

  final challengeService = ChallengeService();

  final personalChallengeService = PersonalChallengeService();
  await personalChallengeService.load();

  final settingsService = SettingsService();
  await settingsService.load();

  final workoutRecommendationService = WorkoutRecommendationService(
    wellnessService: wellnessService,
    dataManager: dataManager,
    profileService: profileService,
  );

  final leaderboardService = LeaderboardService();

  final rankingService = RankingService();

  final tourService = TourService();

  final nutritionService = NutritionService();
  await nutritionService.load();
  nutritionService.updateApiKey(settingsService.groqApiKey);
  settingsService.addListener(() {
    nutritionService.updateApiKey(settingsService.groqApiKey);
  });

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: dataManager),
        ChangeNotifierProvider.value(value: appColor),
        ChangeNotifierProvider.value(value: profileService),
        ChangeNotifierProvider.value(value: wellnessService),
        ChangeNotifierProvider.value(value: authService),
        ChangeNotifierProvider.value(value: friendsService),
        ChangeNotifierProvider.value(value: challengeService),
        ChangeNotifierProvider.value(value: personalChallengeService),
        ChangeNotifierProvider.value(value: settingsService),
        ChangeNotifierProvider.value(value: workoutRecommendationService),
        ChangeNotifierProvider.value(value: leaderboardService),
        ChangeNotifierProvider.value(value: rankingService),
        ChangeNotifierProvider.value(value: tourService),
        ChangeNotifierProvider.value(value: nutritionService),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppColor _appColor;

  @override
  void initState() {
    super.initState();
    _appColor = Provider.of<AppColor>(context, listen: false);
    _appColor.addListener(_onAppearanceChanged);
  }

  @override
  void dispose() {
    _appColor.removeListener(_onAppearanceChanged);
    super.dispose();
  }

  void _onAppearanceChanged() {
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    final appColor = Provider.of<AppColor>(context);
    final settings = Provider.of<SettingsService>(context);

    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: appColor.lightTheme,
      darkTheme: appColor.darkTheme,
      themeMode: appColor.themeMode,
      themeAnimationDuration: Duration.zero,
      locale: Locale(settings.language.code),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      // table_calendar and fl_chart still use package:flutter/material.dart;
      // the bridge passes our theme and localizations down to them.
      // ignore: deprecated_member_use
      builder: (context, child) => MaterialUiCompatibilityBridge(child: child!),
      supportedLocales: const [
        Locale('en'),
        Locale('ru'),
        Locale('pl'),
      ],
      home: const LoginScreen(),
    );
  }
}
