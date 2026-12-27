import 'package:material_ui/material_ui.dart';
import 'package:dyplom/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import '../utils/units.dart';
import '../constants/app_colors.dart';
import '../constants/app_text_styles.dart';
import '../services/friends_service.dart';
import '../models/friend.dart';
import '../widgets/friend_rank_badge.dart';
import '../widgets/user_avatar.dart';
import 'community_leaderboard_screen.dart';
import 'challenges_screen.dart';
import 'user_profile_screen.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final friendsService =
          Provider.of<FriendsService>(context, listen: false);
      friendsService.loadFriends();
      friendsService.loadReceivedRequests();
      friendsService.loadSentRequests();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        title: Text(
          AppLocalizations.of(context)!.friends,
          style: AppTextStyles.h4.copyWith(color: AppColors.textOnPrimary),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.emoji_events),
            tooltip: AppLocalizations.of(context)!.challenges,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const ChallengesScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.leaderboard),
            tooltip: AppLocalizations.of(context)!.communityRankings,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const CommunityLeaderboardScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.person_add),
            onPressed: _showAddFriendDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.textOnPrimary,
          labelColor: AppColors.textOnPrimary,
          unselectedLabelColor: AppColors.textOnPrimary.withValues(alpha: 0.7),
          tabs: [
            Tab(text: AppLocalizations.of(context)!.friends),
            Tab(text: AppLocalizations.of(context)!.requests),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFriendsTab(),
          _buildRequestsTab(),
        ],
      ),
    );
  }

  Widget _buildFriendsTab() {
    return Consumer<FriendsService>(
      builder: (context, friendsService, child) {
        if (friendsService.loading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (friendsService.friends.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.people_outline,
                  size: 80,
                  color: AppColors.textSecondary.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 16),
                Text(
                  AppLocalizations.of(context)!.noFriendsYet,
                  style: AppTextStyles.h3.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.noFriendsDesc,
                  style: AppTextStyles.body2.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _showAddFriendDialog,
                  icon: Icon(Icons.person_add, color: AppColors.textOnPrimary),
                  label: Text(AppLocalizations.of(context)!.addFriend),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.textOnPrimary,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: friendsService.friends.length,
          itemBuilder: (context, index) {
            final friend = friendsService.friends[index];
            return _buildFriendCard(friend, friendsService);
          },
        );
      },
    );
  }

  Widget _buildRequestsTab() {
    return Consumer<FriendsService>(
      builder: (context, friendsService, child) {
        final receivedRequests = friendsService.receivedRequests;
        final sentRequests = friendsService.sentRequests;

        if (receivedRequests.isEmpty && sentRequests.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.mail_outline,
                  size: 80,
                  color: AppColors.textSecondary.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 16),
                Text(
                  AppLocalizations.of(context)!.noPendingRequests,
                  style: AppTextStyles.h3.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (receivedRequests.isNotEmpty) ...[
              Text(
                AppLocalizations.of(context)!.receivedRequests,
                style: AppTextStyles.h3.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...receivedRequests.map((request) =>
                  _buildReceivedRequestCard(request, friendsService)),
              const SizedBox(height: 24),
            ],
            if (sentRequests.isNotEmpty) ...[
              Text(
                AppLocalizations.of(context)!.sentRequests,
                style: AppTextStyles.h3.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...sentRequests.map(
                  (request) => _buildSentRequestCard(request, friendsService)),
            ],
          ],
        );
      },
    );
  }

  Widget _buildFriendCard(Friend friend, FriendsService friendsService) {
    final daysSinceWorkout = friend.lastWorkoutDate != null
        ? DateTime.now().difference(friend.lastWorkoutDate!).inDays
        : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: UserAvatar(
          userId: friend.userId,
          radius: 28,
          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
          fallback: Text(
            friend.name.isNotEmpty ? friend.name[0].toUpperCase() : '?',
            style: AppTextStyles.h3.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          friend.name,
          style: AppTextStyles.body1.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              friend.email,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.access_time,
                    size: 12, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Text(
                  daysSinceWorkout != null
                      ? AppLocalizations.of(context)!.lastWorkoutDaysAgo(daysSinceWorkout)
                      : AppLocalizations.of(context)!.noWorkoutsYetFriend,
                  style: AppTextStyles.caption,
                ),
              ],
            ),
            if (friend.weight != null) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.fitness_center,
                      size: 12, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    AppLocalizations.of(context)!.weightKgDisplay(
                        Units.of(context).weight(friend.weight!)),
                    style: AppTextStyles.caption,
                  ),
                  const SizedBox(width: 12),
                  FriendRankBadge(userId: friend.userId, size: 12),
                ],
              ),
            ],
          ],
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (value) async {
            if (value == 'remove') {
              final confirmed = await _showRemoveFriendDialog(friend.name);
              if (confirmed == true && mounted) {
                final result = await friendsService.removeFriend(friend.userId);
                if (result == 'success' && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(AppLocalizations.of(context)!.friendRemoved(friend.name)),
                      backgroundColor: AppColors.success,
                    ),
                  );
                } else if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'remove',
              child: Row(
                children: [
                  const Icon(Icons.person_remove, color: AppColors.error),
                  const SizedBox(width: 8),
                  Text(AppLocalizations.of(context)!.removeFriend),
                ],
              ),
            ),
          ],
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => UserProfileScreen(friend: friend),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReceivedRequestCard(
      FriendRequest request, FriendsService friendsService) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatar(
                  userId: request.fromUserId,
                  radius: 24,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  fallback: Text(
                    request.fromUserName.isNotEmpty
                        ? request.fromUserName[0].toUpperCase()
                        : '?',
                    style: AppTextStyles.body1.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.fromUserName,
                        style: AppTextStyles.body1
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        request.fromUserEmail,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final result =
                        await friendsService.rejectFriendRequest(request);
                    if (result == 'success' && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(AppLocalizations.of(context)!.requestDeclined),
                          backgroundColor: AppColors.info,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.close),
                  label: Text(AppLocalizations.of(context)!.decline),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.error,
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () async {
                    final result =
                        await friendsService.acceptFriendRequest(request);
                    if (result == 'success' && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                              AppLocalizations.of(context)!.nowFriendsWith(request.fromUserName)),
                          backgroundColor: AppColors.success,
                        ),
                      );
                    } else if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(result),
                          backgroundColor: AppColors.error,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.check),
                  label: Text(AppLocalizations.of(context)!.accept),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSentRequestCard(
      FriendRequest request, FriendsService friendsService) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: AppColors.textSecondary.withValues(alpha: 0.1),
          child: Icon(Icons.schedule, color: AppColors.textSecondary),
        ),
        title: Text(
          request.toUserEmail,
          style: AppTextStyles.body1.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          AppLocalizations.of(context)!.pending,
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.cancel_outlined, color: AppColors.error),
          onPressed: () async {
            final result = await friendsService.cancelSentRequest(request.id);
            if (result == 'success' && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppLocalizations.of(context)!.requestCancelled),
                  backgroundColor: AppColors.info,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  void _showAddFriendDialog() {
    final emailController = TextEditingController();

    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (context) {
        final dialogL10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(dialogL10n.addFriend),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dialogL10n.addFriendDesc,
                style: AppTextStyles.body2.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: dialogL10n.emailLabel,
                  hintText: dialogL10n.friendEmailHint,
                  prefixIcon: const Icon(Icons.email),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(dialogL10n.cancel),
            ),
            ElevatedButton(
              onPressed: () async {
                final email = emailController.text.trim();
                if (email.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(dialogL10n.pleaseEnterEmail),
                      backgroundColor: AppColors.error,
                    ),
                  );
                  return;
                }

                final messenger = ScaffoldMessenger.of(context);
                final friendsService =
                    Provider.of<FriendsService>(context, listen: false);
                Navigator.of(context).pop();

                final result = await friendsService.sendFriendRequest(email);

                if (mounted) {
                  if (result == 'success') {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(l10n.friendRequestSent),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  } else {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(result),
                        backgroundColor: AppColors.error,
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textOnPrimary,
              ),
              child: Text(dialogL10n.sendRequest),
            ),
          ],
        );
      },
    );
  }

  Future<bool?> _showRemoveFriendDialog(String friendName) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.removeFriend),
        content: Text(AppLocalizations.of(context)!.removeFriendConfirm(friendName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: Text(AppLocalizations.of(context)!.remove),
          ),
        ],
      ),
    );
  }
}
