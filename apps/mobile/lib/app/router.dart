import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/auth/session.dart';
import '../features/auth/presentation/change_password_screen.dart';
import '../features/auth/presentation/email_link_screen.dart';
import '../features/auth/presentation/launch_screen.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/auth/presentation/sign_up_screen.dart';
import '../features/bank/domain/bank.dart' show BankRepeat;
import '../features/bank/presentation/bank_run_screen.dart';
import '../features/bank/presentation/bank_screen.dart';
import '../features/bank/presentation/bank_setup_screen.dart';
import '../features/course_home/presentation/course_home_screen.dart';
import '../features/downloads/presentation/downloads_screen.dart';
import '../features/exam/presentation/answer_sheet_screen.dart';
import '../features/exam/presentation/exam_screen.dart';
import '../features/exam/presentation/start_sheet_screen.dart';
import '../features/flashcards/presentation/flashcards_screen.dart';
import '../features/leaderboard/presentation/leaderboard_screen.dart';
import '../features/onboarding/data/onboarding_controller.dart';
import '../features/onboarding/data/target_controller.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/onboarding/presentation/target_screen.dart';
import '../features/papers/presentation/paper_details_screen.dart';
import '../features/papers/presentation/papers_screen.dart';
import '../features/practice/presentation/drill_screen.dart';
import '../features/practice/presentation/practice_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/progress/presentation/progress_screen.dart';
import '../features/result/presentation/result_screen.dart';
import '../features/review/presentation/review_screen.dart';
import '../features/settings/presentation/about_screen.dart';
import '../features/settings/presentation/delete_account_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/universities/presentation/universities_screen.dart';
import '../features/universities/presentation/university_screen.dart';
import 'routes.dart';
import 'shell.dart';

/// Where the session, the chosen target and the introduction allow this location to be, or null to stay (FR-1.1–FR-1.3,
/// FR-2.1, F091). The introduction ([onboarded] false) comes once, before the target: before sign-in, or before the
/// picker for a student signed in without a target.
String? appRedirect(
  AsyncValue<Session> session,
  AsyncValue<String?> target,
  String location, {
  AsyncValue<bool> onboarded = const AsyncData(true),
}) {
  String? go(String to) => location == to ? null : to;
  final current = session.value;
  if (current == null && !session.hasError) return go(Routes.launch); // the launch check is running
  if (onboarded.isLoading) return go(Routes.launch); // reading whether the introduction was seen
  final introduce = !(onboarded.value ?? true);
  // signed out, or a launch check that failed without a session (it shouldn't: D-028): sign in
  if (current == null || current is SignedOut) {
    if (introduce) return go(Routes.onboarding);
    return Routes.isSignIn(location) ? null : Routes.signIn;
  }
  if (target.isLoading) {
    // reading the chosen target
    return Routes.isSignIn(location) || location == Routes.onboarding ? Routes.launch : null;
  }
  if (target.value == null) return go(introduce ? Routes.onboarding : Routes.target); // first run: choose one
  if (Routes.isSignIn(location) || location == Routes.launch || location == Routes.onboarding) return Routes.home;
  return null;
}

/// The email typed on the sign-in page, for the account page opened from it.
String _typed(GoRouterState state) => switch (state.extra) {
  final String email => email,
  _ => '',
};

final routerProvider = Provider<GoRouter>((ref) {
  final sessionChanged = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => sessionChanged.value++);
  // Only what the redirect depends on: a target appearing, disappearing or being read. Replacing one target with
  // another (from Settings) must not re-route: the picker navigates back itself.
  ref.listen(targetProvider, (previous, next) {
    if ((previous?.value == null) != (next.value == null) || previous?.isLoading != next.isLoading) {
      sessionChanged.value++;
    }
  });
  ref.listen(onboardingProvider, (previous, next) {
    if (previous?.value != next.value || previous?.isLoading != next.isLoading) sessionChanged.value++;
  });
  final router = GoRouter(
    initialLocation: Routes.home,
    refreshListenable: sessionChanged,
    redirect: (context, state) => appRedirect(
      ref.read(sessionProvider),
      ref.read(targetProvider),
      state.matchedLocation,
      onboarded: ref.read(onboardingProvider),
    ),
    routes: [
      GoRoute(path: Routes.launch, builder: (context, state) => const LaunchScreen()),
      GoRoute(path: Routes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(
        path: Routes.signIn,
        builder: (context, state) => const SignInScreen(),
        routes: [
          GoRoute(
            path: 'create',
            builder: (context, state) => SignUpScreen(email: _typed(state)),
          ),
          GoRoute(
            path: 'forgot',
            builder: (context, state) => EmailLinkScreen(link: EmailLink.resetPassword, email: _typed(state)),
          ),
          GoRoute(
            path: 'confirm',
            builder: (context, state) => EmailLinkScreen(link: EmailLink.confirmEmail, email: _typed(state)),
          ),
        ],
      ),
      GoRoute(path: Routes.target, builder: (context, state) => const TargetScreen()),
      // Above the tabs (no bottom bar): a paper's details, the start sheet, the running exam, its answer sheet and the
      // result.
      GoRoute(
        path: '/papers/:noteCode', // F093
        builder: (context, state) => PaperDetailsScreen(noteCode: state.pathParameters['noteCode']!),
      ),
      GoRoute(
        path: '/papers/:noteCode/start', // Mobile_Guidelines §3; above the tabs, so it has no bottom bar
        builder: (context, state) => StartSheetScreen(noteCode: state.pathParameters['noteCode']!),
      ),
      GoRoute(
        path: '/exam/:attemptId',
        builder: (context, state) => ExamScreen(attemptId: state.pathParameters['attemptId']!),
        routes: [
          GoRoute(
            path: 'omr',
            builder: (context, state) => AnswerSheetScreen(
              attemptId: state.pathParameters['attemptId']!,
              current: int.tryParse(state.uri.queryParameters['at'] ?? ''),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/result/:attemptId',
        builder: (context, state) => ResultScreen(attemptId: state.pathParameters['attemptId']!),
      ),
      GoRoute(
        path: '/review/:attemptId',
        builder: (context, state) => ReviewScreen(
          attemptId: state.pathParameters['attemptId']!,
          filter: ReviewScreen.filterFrom(state.uri.queryParameters['filter']),
          subject: state.uri.queryParameters['subject'],
          question: int.tryParse(state.uri.queryParameters['question'] ?? ''),
        ),
      ),
      GoRoute(path: Routes.drill, builder: (context, state) => const DrillScreen()),
      GoRoute(path: Routes.flashcards, builder: (context, state) => const FlashcardsScreen()),
      GoRoute(path: Routes.bank, builder: (context, state) => const BankScreen()),
      GoRoute(
        path: '/practice/bank/setup',
        builder: (context, state) => BankSetupScreen(
          subject: state.uri.queryParameters['subject'],
          university: state.uri.queryParameters['university'],
          repeat: BankRepeat.of(state.uri.queryParameters['asked']),
        ),
      ),
      GoRoute(path: Routes.bankRun, builder: (context, state) => const BankRunScreen()),
      GoRoute(path: Routes.leaderboard, builder: (context, state) => const LeaderboardScreen()),
      GoRoute(path: Routes.settings, builder: (context, state) => const SettingsScreen()),
      GoRoute(
        path: Routes.newPasswordPage,
        // not in the demo: it has no account
        redirect: (context, state) => ref.read(sessionProvider).value is SignedIn ? null : Routes.settings,
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: Routes.deleteAccount,
        // not in the demo: it has no account
        redirect: (context, state) => ref.read(sessionProvider).value is SignedIn ? null : Routes.settings,
        builder: (context, state) => const DeleteAccountScreen(),
      ),
      GoRoute(path: Routes.downloads, builder: (context, state) => const DownloadsScreen()),
      GoRoute(path: Routes.profile, builder: (context, state) => const ProfileScreen()),
      GoRoute(path: Routes.about, builder: (context, state) => const AboutScreen()),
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
            routes: [
              GoRoute(
                path: Routes.practice,
                builder: (context, state) => PracticeScreen(subject: state.uri.queryParameters['subject']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.progress, builder: (context, state) => const ProgressScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.universities,
                builder: (context, state) => const UniversitiesScreen(),
                routes: [
                  GoRoute(
                    path: ':universityId',
                    builder: (context, state) => UniversityScreen(universityId: state.pathParameters['universityId']!),
                  ),
                ],
              ),
            ],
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
