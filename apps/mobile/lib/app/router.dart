import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/course_home/presentation/course_home_screen.dart';
import '../features/papers/presentation/papers_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/progress/presentation/progress_screen.dart';
import 'routes.dart';
import 'shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: Routes.home,
    routes: [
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
  ref.onDispose(router.dispose);
  return router;
});
