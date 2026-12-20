import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../../data/models/app_user.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/bawh/presentation/bawh_screen.dart';
import '../../features/mursal/presentation/mursal_screen.dart';
import '../../features/messages/presentation/chat_screen.dart';

import '../../features/explore/presentation/explore_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/home/presentation/post_link_screen.dart';
import '../../features/messages/presentation/messages_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/requests/presentation/requests_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/shell/presentation/main_shell.dart';
import '../../features/welcome/presentation/welcome_screen.dart';

/// وجهة تُفتح بعد تسجيل الدخول (مثلاً رابط منشور فُتح قبل الدخول).
class PendingLink {
  const PendingLink._();
  static String? value;

  static String? take() {
    final v = value;
    value = null;
    return v;
  }
}

class AppRoutes {
  const AppRoutes._();

  static const welcome = '/';
  static const home = '/home';
  static const explore = '/explore';
  static const messages = '/messages';
  static const profile = '/profile';
  static const notifications = '/notifications';
  static const requests = '/requests';
  static const search = '/search';
  static const auth = '/auth';
  static const chat = '/chat';
  static const post = '/p';
  static const bawh = '/bawh';
  static const mursal = '/mursal';
  static const settings = '/settings';
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.welcome,
    redirect: (context, state) {
      if (!SupabaseConfig.isConfigured) return null;
      final loggedIn = Supabase.instance.client.auth.currentSession != null;
      final loc = state.matchedLocation;
      final open = loc == AppRoutes.welcome || loc == AppRoutes.auth;
      final isPostLink = loc.startsWith('${AppRoutes.post}/');
      // رابط بوح للزوار: يسجّلون من المتصفح ثم يعودون لبوح
      if (!loggedIn && loc == AppRoutes.bawh) {
        PendingLink.value = AppRoutes.bawh;
        return '${AppRoutes.auth}?consent=1&bawh=1';
      }
      if (!loggedIn && !open && !isPostLink) return AppRoutes.welcome;
      if (loggedIn && open && state.uri.queryParameters['add'] != '1') return PendingLink.value ?? AppRoutes.home;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.auth,
        builder: (context, state) => AuthScreen(
          startInLogin: state.uri.queryParameters['login'] == '1',
          preAccepted: state.uri.queryParameters['consent'] == '1',
          bawh: state.uri.queryParameters['bawh'] == '1',
        ),
      ),
      GoRoute(
        path: '${AppRoutes.post}/:id',
        builder: (context, state) =>
            PostLinkScreen(postId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: AppRoutes.chat,
        builder: (context, state) => ChatScreen(user: state.extra! as AppUser),
      ),
      GoRoute(
        path: AppRoutes.bawh,
        builder: (context, state) => const BawhScreen(),
      ),
      GoRoute(
        path: AppRoutes.mursal,
        builder: (context, state) => const MursalScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: AppRoutes.requests,
        builder: (context, state) => const RequestsScreen(),
      ),
      GoRoute(
        path: AppRoutes.search,
        builder: (context, state) => const SearchScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.home,
              builder: (context, state) => const HomeScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.explore,
              builder: (context, state) => const ExploreScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.messages,
              builder: (context, state) => const MessagesScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.profile,
              builder: (context, state) => const ProfileScreen(),
            ),
          ]),
        ],
      ),
    ],
  );
});
