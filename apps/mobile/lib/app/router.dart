import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/session.dart';
import '../features/auth/presentation/launch_screen.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/course_home/presentation/course_home_screen.dart';
import '../features/papers/presentation/papers_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/progress/presentation/progress_screen.dart';
import 'routes.dart';
import 'shell.dart';

/// Where the session allows this location to be, or null to stay (FR-1.1–FR-1.3).
String? sessionRedirect(AsyncValue<Session> session, String location) {
  final current = session.value;
  if (current == null && !session.hasError) {
    return location == Routes.launch ? null : Routes.launch; // the launch check is running
  }
  // signed out, or a launch check that failed without a session (it shouldn't: D-028): sign in
  if (current == null || current is SignedOut) return location == Routes.signIn ? null : Routes.signIn;
  if (location == Routes.signIn || location == Routes.launch) return Routes.home;
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final sessionChanged = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => sessionChanged.value++);
  final router = GoRouter(
    initialLocation: Routes.home,
    refreshListenable: sessionChanged,
    redirect: (context, state) => sessionRedirect(ref.read(sessionProvider), state.matchedLocation),
    routes: [
      GoRoute(path: Routes.launch, builder: (context, state) => const LaunchScreen()),
      GoRoute(path: Routes.signIn, builder: (context, state) => const SignInScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.home, builder: (context, state) => const CourseHomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.papers, builder: (context, state) => const PapersScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.practice, builder: (context, state) => const PracticeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.progress, builder: (context, state) => const ProgressScreen())],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    sessionChanged.dispose();
  });
  return router;
});
