import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../features/animal/animal_card_screen.dart';
import '../features/auth/auth_providers.dart';
import '../features/auth/screens/camera_screen.dart';
import '../features/capture/screens/capture_camera_screen.dart';
import '../features/capture/screens/capture_confirm_screen.dart';
import '../features/capture/screens/capture_details_screen.dart';
import '../features/auth/screens/location_screen.dart';
import '../features/auth/screens/profile_setup_screen.dart';
import '../features/auth/screens/sign_in_screen.dart';
import '../features/auth/screens/splash_screen.dart';
import '../features/auth/screens/welcome_screen.dart';
import '../features/discoveries/discoveries_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/friends/friends_screen.dart';
import '../features/profile/profile_screen.dart';
import 'go_router_refresh_stream.dart';
import '../features/profile/privacy_screen.dart';
import '../features/notifications/notification_settings_screen.dart';
import '../features/discoveries/widgets/badge_celebration_host.dart';

/// Root navigator key, kept outside the router so it survives rebuilds.
final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// Where to send someone, given who they are and where they are heading.
///
/// Returns null to allow the navigation. Pure and synchronous, and kept
/// outside [appRouterProvider] so it can be tested without pumping a
/// widget. The onboarding flag is loaded once at startup rather than
/// awaited here, because an async redirect runs on every navigation.
String? authRedirect({
  required bool signedIn,
  required bool onboardingDone,
  required String location,
}) {
  const preAuth = {'/welcome', '/signin'};
  final inOnboarding = location.startsWith('/onboarding');

  if (!signedIn) return preAuth.contains(location) ? null : '/welcome';
  if (!onboardingDone) return inOnboarding ? null : '/onboarding/location';
  return (inOnboarding || preAuth.contains(location) || location == '/splash')
      ? '/explore'
      : null;
}

/// Spotly's top-level router.
///
/// Four bottom-nav tabs live inside a [StatefulShellRoute.indexedStack] so
/// each tab keeps its own navigation stack and scroll/state position when
/// switching away and back.
///
/// Opens on `/splash` rather than `/explore` so the first frame is never a
/// flash of the map before the redirect resolves.
final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);

  // The redirect depends on TWO things -- who you are, and whether onboarding
  // is finished -- so the router has to listen to both. Listening only to auth
  // left the app visibly stuck on the profile step: the flag flipped, but
  // nothing asked the router to re-evaluate.
  //
  // `ref.watch(onboardingCompleteProvider)` here would rebuild the whole
  // GoRouter and hand _rootNavigatorKey to a second instance, which throws.
  final onboardingChanged = ValueNotifier<int>(0);
  ref.listen<bool>(
    onboardingCompleteProvider,
    (_, _) => onboardingChanged.value++,
  );

  final authRefresh = GoRouterRefreshStream(auth.authStateChanges());
  ref.onDispose(() {
    authRefresh.dispose();
    onboardingChanged.dispose();
  });

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: Listenable.merge([authRefresh, onboardingChanged]),
    redirect: (context, state) => authRedirect(
      signedIn: auth.currentUser != null,
      onboardingDone: ref.read(onboardingCompleteProvider),
      location: state.matchedLocation,
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/signin', builder: (_, _) => const SignInScreen()),
      // Capture. `authRedirect` already returns null for any signed-in,
      // onboarded path outside onboarding and pre-auth, so these need no
      // redirect change -- verified, not edited.
      GoRoute(path: '/capture', builder: (_, _) => const CaptureCameraScreen()),
      // Outside the shell, so the card covers the bottom nav -- it is a
      // full-screen card, not a fifth tab. authRedirect already returns null
      // for any signed-in, onboarded path outside onboarding and pre-auth, so
      // this needs no redirect change -- read, not edited.
      // Outside the shell, like the animal card: a friend's guide is a place
      // you go and come back from, not a fifth tab.
      GoRoute(
        path: '/friends/:id',
        builder: (_, state) =>
            DiscoveriesScreen(userId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/animal/:id',
        builder: (_, state) =>
            AnimalCardScreen(animalId: state.pathParameters['id']!),
      ),
      // Outside the shell, like the animal card and a friend's guide:
      // somewhere you go and come back from.
      GoRoute(
        path: '/settings/privacy',
        builder: (_, _) => const PrivacyScreen(),
      ),
      GoRoute(
        path: '/settings/notifications',
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: '/capture/details',
        builder: (_, _) => const CaptureDetailsScreen(),
      ),
      GoRoute(
        path: '/capture/confirm',
        builder: (_, _) => const CaptureConfirmScreen(),
      ),
      GoRoute(
        path: '/onboarding/location',
        builder: (_, _) => const LocationScreen(),
      ),
      GoRoute(
        path: '/onboarding/camera',
        builder: (_, _) => const CameraScreen(),
      ),
      GoRoute(
        path: '/onboarding/profile',
        builder: (_, _) => const ProfileSetupScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            _AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discoveries',
                builder: (context, state) => const DiscoveriesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/friends',
                builder: (context, state) => const FriendsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// The persistent app chrome: the current tab's content plus the bottom
/// [NavigationBar] used to switch between the four branches.
class _AppShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const _AppShell({required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Wrapped at the shell, not on one tab: a badge unlocks from whatever
      // you were doing -- confirming a sighting on the map, opening your
      // guide -- and the celebration should meet you where you are.
      body: BadgeCelebrationHost(child: navigationShell),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(28),
            topRight: Radius.circular(28),
          ),
          // A hairline, not a shadow. A 10%-black blur was doing real work
          // over a light page; on #0F1613 it paints nothing at all, and the
          // bar floated with no edge. Separation on a dark ground comes from
          // a border.
          border: const Border(top: BorderSide(color: AppColors.border)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(28),
            topRight: Radius.circular(28),
          ),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: AppColors.surface,
              indicatorColor: AppColors.primary.withValues(alpha: 0.16),
              indicatorShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  color: states.contains(WidgetState.selected)
                      ? AppColors.primary
                      : AppColors.muted,
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => TextStyle(
                  fontSize: 12,
                  fontWeight: states.contains(WidgetState.selected)
                      ? FontWeight.w700
                      : FontWeight.w600,
                  color: states.contains(WidgetState.selected)
                      ? AppColors.primary
                      : AppColors.muted,
                ),
              ),
            ),
            child: NavigationBar(
              height: 68,
              elevation: 0,
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: (index) => navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              ),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.map_outlined),
                  selectedIcon: Icon(Icons.map),
                  label: 'Explore',
                ),
                NavigationDestination(
                  icon: Icon(Icons.collections_bookmark_outlined),
                  selectedIcon: Icon(Icons.collections_bookmark),
                  label: 'Discoveries',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'Friends',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
