import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';

import '../constants/app_colors.dart';
import '../services/tour_service.dart';
import '../services/leaderboard_service.dart';
import '../services/data_manager.dart';
import '../services/settings_service.dart';
import '../services/profile_service.dart';
import '../services/public_program_service.dart';
import '../widgets/moderation_result_dialog.dart';
import '../widgets/tour_overlay.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'friends_screen.dart';
import 'programs_screen.dart';
import 'workshop_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const HomeScreen(),
    const ProfileScreen(),
    const FriendsScreen(),
    const ProgramsScreen(),
    const WorkshopScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final tourService = Provider.of<TourService>(context, listen: false);
      tourService.addListener(_onTourChanged);
      await tourService.checkAndStartTour();

      if (!mounted) return;
      _syncStatsOnStartup();
      _showModerationResults();
    });
  }

  Future<void> _showModerationResults() async {
    final service = PublicProgramService();
    final reviews = await service.fetchUnseenReviews();
    for (final program in reviews) {
      if (!mounted) return;
      if (Provider.of<TourService>(context, listen: false).isActive) return;
      await showDialog<void>(
        context: context,
        builder: (_) => ModerationResultDialog(program: program),
      );
      await service.markAuthorNotified(program.id);
    }
  }

  @override
  void dispose() {
    final tourService = Provider.of<TourService>(context, listen: false);
    tourService.removeListener(_onTourChanged);
    super.dispose();
  }

  Future<void> _syncStatsOnStartup() async {
    if (!mounted) return;
    try {
      final leaderboardService =
          Provider.of<LeaderboardService>(context, listen: false);
      final settingsService =
          Provider.of<SettingsService>(context, listen: false);
      final profileService =
          Provider.of<ProfileService>(context, listen: false);
      final dataManager = DataManager();

      await leaderboardService.syncUserStats(
        workoutHistory: dataManager.workoutHistory,
        isProfileHidden: settingsService.isProfileHidden,
        userBodyWeight: profileService.weightKg,
        country: profileService.country,
        city: profileService.city,
        displayName: settingsService.nickname,
      );
      await profileService.syncAvatar();
    } catch (e) {
      debugPrint('[MAIN] Error syncing stats on startup: $e');
    }
  }

  void _onTourChanged() {
    if (!mounted) return;
    final tourService = Provider.of<TourService>(context, listen: false);
    if (tourService.isActive) {
      final targetTab = tourService.currentStep.tabIndex;
      if (targetTab != _currentIndex) {
        setState(() => _currentIndex = targetTab);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tourService = Provider.of<TourService>(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Scaffold(
          body: _screens[_currentIndex],
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) {
              setState(() => _currentIndex = index);
            },
            type: BottomNavigationBarType.fixed,
            backgroundColor: colorScheme.surface,
            selectedItemColor: colorScheme.primary,
            unselectedItemColor: AppColors.getTextSecondary(context),
            selectedFontSize: 12,
            unselectedFontSize: 12,
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.home_outlined),
                activeIcon: const Icon(Icons.home),
                label: AppLocalizations.of(context)!.home,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.person_outlined),
                activeIcon: const Icon(Icons.person),
                label: AppLocalizations.of(context)!.profile,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.people_outlined),
                activeIcon: const Icon(Icons.people),
                label: AppLocalizations.of(context)!.friends,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.fitness_center_outlined),
                activeIcon: const Icon(Icons.fitness_center),
                label: AppLocalizations.of(context)!.programs,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.build_outlined),
                activeIcon: const Icon(Icons.build),
                label: AppLocalizations.of(context)!.workshop,
              ),
            ],
          ),
        ),
        if (tourService.isActive) const TourOverlay(),
      ],
    );
  }
}
