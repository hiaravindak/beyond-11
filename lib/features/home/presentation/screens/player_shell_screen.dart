import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/updates/app_update_dialog.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/beyond_logo.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../matches/presentation/screens/matches_screen.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../../notifications/presentation/screens/notifications_screen.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../players/presentation/screens/player_detail_screen.dart';
import '../../../players/presentation/screens/players_directory_screen.dart';
import '../../../statistics/presentation/screens/statistics_screen.dart';
import '../../../announcements/presentation/providers/announcement_providers.dart';
import 'player_home_tab.dart';

/// Player-facing 5-tab navigation shell (Home, Players, Matches, Statistics, Profile).
class PlayerShellScreen extends ConsumerStatefulWidget {
  const PlayerShellScreen({
    super.key,
    this.onExitApp,
  });

  final Future<void> Function()? onExitApp;

  @override
  ConsumerState<PlayerShellScreen> createState() => _PlayerShellScreenState();
}

class _PlayerShellScreenState extends ConsumerState<PlayerShellScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;

  static const _tabTitles = [
    'Home',
    'Players',
    'Matches',
    'Statistics',
    'Profile',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdatePromptDialog.showIfAvailable(context, ref);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.invalidate(playersListProvider);
      ref.invalidate(matchesListProvider);
      ref.invalidate(announcementsListProvider);
      ref.invalidate(userNotificationsProvider);
      ref.invalidate(signedStorageUrlProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final theme = Theme.of(context);

    Widget body;
    switch (_currentIndex) {
      case 0:
        body = PlayerHomeTab(
          onNavigateTab: (index) => setState(() => _currentIndex = index),
        );
      case 1:
        body = const PlayersDirectoryScreen();
      case 2:
        body = const MatchesScreen(embedded: true);
      case 3:
        body = const StatisticsScreen(embedded: true);
      case 4:
        final currentPlayerAsync = ref.watch(currentPlayerProfileProvider);
        body = currentPlayerAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text('Unable to load profile: $err'),
            ),
          ),
          data: (player) {
            if (player == null) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    'Your player profile is not linked yet.\nContact Super Admin AK (#33).',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return PlayerDetailScreen(playerId: player.id, embedded: true);
          },
        );
      default:
        body = Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Statistics & Leaderboards',
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Team leaderboards and performance cards will be unlocked in Phases 4–5.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    }

    final useRail = AppBreakpoints.useNavigationRail(context);
    final screenWidth = MediaQuery.sizeOf(context).width;

    return DashboardBackScope(
      onExitApp: widget.onExitApp,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const BeyondLogo(size: 34),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${AppConstants.appName} • ${_tabTitles[_currentIndex]}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsScreen(),
                  ),
                );
              },
              icon: Badge(
                isLabelVisible: unreadCount > 0,
                label: Text('$unreadCount'),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
            IconButton(
              tooltip: 'Sign Out',
              onPressed: () => confirmAndSignOut(context, ref),
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: useRail
            ? Row(
                children: [
                  SafeArea(
                    top: false,
                    right: false,
                    child: NavigationRail(
                    selectedIndex: _currentIndex,
                    extended: AppBreakpoints.isExpanded(screenWidth),
                    onDestinationSelected: (index) =>
                        setState(() => _currentIndex = index),
                    labelType: AppBreakpoints.isExpanded(screenWidth)
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: Text('Home'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.groups_outlined),
                        selectedIcon: Icon(Icons.groups),
                        label: Text('Players'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.sports_cricket_outlined),
                        selectedIcon: Icon(Icons.sports_cricket),
                        label: Text('Matches'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.bar_chart_outlined),
                        selectedIcon: Icon(Icons.bar_chart),
                        label: Text('Statistics'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: Text('Profile'),
                      ),
                    ],
                  ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: ResponsiveContent(
                      maxWidth: 920,
                      child: body,
                    ),
                  ),
                ],
              )
            : body,
        bottomNavigationBar: useRail
            ? null
            : NavigationBar(
                selectedIndex: _currentIndex,
                onDestinationSelected: (index) =>
                    setState(() => _currentIndex = index),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.groups_outlined),
                    selectedIcon: Icon(Icons.groups),
                    label: 'Players',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.sports_cricket_outlined),
                    selectedIcon: Icon(Icons.sports_cricket),
                    label: 'Matches',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bar_chart_outlined),
                    selectedIcon: Icon(Icons.bar_chart),
                    label: 'Statistics',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: 'Profile',
                  ),
                ],
              ),
      ),
    );
  }
}
