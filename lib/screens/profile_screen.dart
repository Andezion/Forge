import 'dart:math' as math;
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import '../services/profile_service.dart';
import '../services/theme_service.dart';
import '../services/settings_service.dart';
import '../models/user.dart' as app_user;
import '../services/auth_service.dart';
import '../services/data_manager.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../utils/units.dart';
import 'login_screen.dart';
import 'customization_screen.dart';
import 'weight_screen.dart';
import 'measurements_screen.dart';
import 'wellness_screen.dart';
import 'about_me_screen.dart';
import 'progress_charts_screen.dart';
import 'personal_records_screen.dart';
import 'achievements_screen.dart';
import 'challenges_hub_screen.dart';
import 'settings_screen.dart';
import 'nutrition_screen.dart';
import 'ai_config_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  app_user.User? _cachedUser;
  bool _isLoadingUser = false;

  @override
  void initState() {
    super.initState();
    _animController =
        AnimationController(vsync: this, duration: const Duration(seconds: 4))
          ..repeat();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    if (_isLoadingUser) return;

    final auth = Provider.of<AuthService>(context, listen: false);
    final firebaseUser = auth.firebaseUser;

    if (firebaseUser != null &&
        (firebaseUser.displayName == null ||
            firebaseUser.displayName!.trim().isEmpty)) {
      setState(() => _isLoadingUser = true);
      try {
        final user = await auth.getUserProfile(firebaseUser.uid);
        if (mounted) {
          setState(() {
            _cachedUser = user;
            _isLoadingUser = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoadingUser = false);
        }
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = Provider.of<ProfileService>(context);
    final auth = Provider.of<AuthService>(context);
    final firebaseUser = auth.firebaseUser;
    final dataManager = Provider.of<DataManager>(context);

    return Consumer<AppColor>(
      builder: (context, appColor, _) => Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: appColor.color,
          foregroundColor: AppColors.textOnPrimary,
          title: Text(
            AppLocalizations.of(context)!.profile,
            style: AppTextStyles.h4.copyWith(color: AppColors.textOnPrimary),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                color: AppColors.primary,
                padding: const EdgeInsets.only(bottom: 32, top: 16),
                child: Column(
                  children: [
                    _buildFramedAvatar(profile),
                    const SizedBox(height: 16),
                    Consumer<SettingsService>(
                      builder: (context, settingsService, _) {
                        final nickname = settingsService.nickname;
                        final displayText =
                            (nickname != null && nickname.isNotEmpty)
                                ? nickname
                                : (firebaseUser?.displayName?.isNotEmpty == true
                                    ? firebaseUser!.displayName!
                                    : (_cachedUser?.name ??
                                        AppLocalizations.of(context)!.userNamePlaceholder));

                        return Text(
                          displayText,
                          style: AppTextStyles.h3.copyWith(
                            color: AppColors.textOnPrimary,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      firebaseUser?.email ?? '—',
                      style: AppTextStyles.body2.copyWith(
                        color: AppColors.textOnPrimary.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.progress,
                      style: AppTextStyles.h3,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatCard(
                            AppLocalizations.of(context)!.bodyWeight,
                            profile.weightKg != null
                                ? Units.of(context).weight(profile.weightKg!)
                                : '—',
                            Icons.monitor_weight,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildStatCard(
                            AppLocalizations.of(context)!.workouts,
                            dataManager.totalWorkouts().toString(),
                            Icons.fitness_center,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.progressCharts,
                      Icons.show_chart,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const ProgressChartsScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.aboutMe,
                      Icons.fitness_center,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const AboutMeScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.oneRepMaxFull,
                      Icons.fitness_center,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const PersonalRecordsScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.wellness,
                      Icons.favorite,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const WellnessScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.customisation,
                      Icons.color_lens,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const CustomizationScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.challenges,
                      Icons.flag,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const ChallengesHubScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.achievements,
                      Icons.emoji_events,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const AchievementsScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.bodyWeight,
                      Icons.monitor_weight,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const WeightScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.measurements,
                      Icons.straighten,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const MeasurementsScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.nutrition,
                      Icons.restaurant_menu,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const NutritionScreen(),
                          ),
                        );
                      },
                    ),
                    _buildMenuItem(
                      context,
                      AppLocalizations.of(context)!.aiConfig,
                      Icons.smart_toy,
                      () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => const AiConfigScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          final authService =
                              Provider.of<AuthService>(context, listen: false);
                          await authService.signOut();
                          if (!context.mounted) return;
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (context) => const LoginScreen(),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: AppColors.textOnPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          AppLocalizations.of(context)!.logout,
                          style: AppTextStyles.button,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon) {
    final appColor = Provider.of<AppColor>(context, listen: false);
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: appColor.color, size: 32),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTextStyles.h3.copyWith(color: appColor.color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppTextStyles.caption,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFramedAvatar(ProfileService profile) {
    final appColor = Provider.of<AppColor>(context, listen: false);
    final imagePath = profile.imagePath;
    final idx = profile.frameIndex;

    Widget content;
    if (imagePath != null) {
      content = ClipOval(
        child: Image.file(
          File(imagePath),
          width: 100,
          height: 100,
          fit: BoxFit.cover,
        ),
      );
    } else {
      content = CircleAvatar(
        radius: 50,
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: Icon(
          Icons.person,
          size: 50,
          color: appColor.color,
        ),
      );
    }

    if (idx == 1) {
      return AnimatedBuilder(
        animation: _animController,
        builder: (context, child) {
          final rotation = _animController.value * 2 * math.pi;
          return Container(
            width: 110,
            height: 110,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [appColor.color, Colors.pink, appColor.color],
                transform: GradientRotation(rotation),
              ),
            ),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
              ),
              child: ClipOval(
                  child: SizedBox(width: 100, height: 100, child: content)),
            ),
          );
        },
      );
    }

    final decor = _avatarFrameDecoration(idx, appColor.color);
    return Container(
      width: 110,
      height: 110,
      padding: const EdgeInsets.all(4),
      decoration: decor,
      child: ClipOval(child: SizedBox(width: 100, height: 100, child: content)),
    );
  }

  BoxDecoration _avatarFrameDecoration(int idx, Color primary) {
    switch (idx) {
      case 0:
        return BoxDecoration(
          shape: BoxShape.circle,
          color: primary.withValues(alpha: 0.85),
        );
      case 2:
        return BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black,
          border: Border.all(color: primary, width: 4),
        );
      case 3:
        return BoxDecoration(
          shape: BoxShape.circle,
          color: primary.withValues(alpha: 0.6),
        );
      default:
        return BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: [
            primary.withValues(alpha: 0.8),
            primary.withValues(alpha: 0.4)
          ]),
        );
    }
  }

  Widget _buildMenuItem(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback onTap,
  ) {
    final appColor = Provider.of<AppColor>(context, listen: false);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(icon, color: appColor.color),
        title: Text(title, style: AppTextStyles.body1),
        trailing: Icon(Icons.chevron_right, color: AppColors.textSecondary),
        onTap: onTap,
      ),
    );
  }
}
