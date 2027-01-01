/// Route paths (docs/Mobile_Guidelines.md §3).
abstract final class Routes {
  /// Shown while the stored token is checked at launch (FR-1.3).
  static const String launch = '/launch';
  static const String signIn = '/signin';

  /// The account pages opened from sign-in (F116), for a signed-out student only.
  static const String createAccount = '/signin/create';
  static const String forgot = '/signin/forgot';
  static const String confirmEmail = '/signin/confirm';

  /// Sign-in and the pages under it.
  static bool isSignIn(String location) => location == signIn || location.startsWith('$signIn/');

  /// The three-step introduction (F091): once per phone, before the target (and before sign-in on a fresh install).
  static const String onboarding = '/welcome';

  /// Choose university → unit → language (FR-2.1): first run, and from Settings.
  static const String target = '/target';
  static const String home = '/';
  static const String papers = '/papers';
  static const String practice = '/practice';

  /// Practice with [subject] chosen (FR-7.3's "Practise" button).
  static String practiceIn(String subject) => Uri(path: practice, queryParameters: {'subject': subject}).toString();

  /// A subject drill in progress (FR-6.1, FR-4.7): full screen, no bottom bar.
  static const String drill = '/practice/drill';

  /// Flash cards in progress (FR-6.3): full screen, no bottom bar.
  static const String flashcards = '/practice/flashcards';

  /// The question bank (F112): choose where the questions are from and a subject; signed in only.
  static const String bank = '/practice/bank';

  /// How to practise [subject] of the bank (null: every subject mixed), of [university] or of all; [asked] `repeated` or
  /// `once` (F121), null for both.
  static String bankSetup({String? subject, String? university, String? asked}) => Uri(
    path: '/practice/bank/setup',
    queryParameters: {'subject': ?subject, 'university': ?university, 'asked': ?asked},
  ).toString();

  /// A practice from the bank in progress: full screen, no bottom bar.
  static const String bankRun = '/practice/bank/run';
  static const String progress = '/progress';

  /// The university admission guide (F076, FR-21): the fifth tab (Q-33), the admission routine and every university.
  static const String universities = '/universities';

  /// A university's page in the guide (F076).
  static String university(String id) => '/universities/${Uri.encodeComponent(id)}';

  /// The Campus365 Study Room leaderboard (FR-8.1): signed in only, opened from Progress and Course home's tile.
  static const String leaderboard = '/leaderboard';

  /// Language, theme, the reminder and crash reports, the target, sign out and delete my data (FR-9.1): full screen,
  /// opened from Profile.
  static const String settings = '/settings';

  /// Change the Campus365 password (F117): signed in only. From Settings.
  static const String newPasswordPage = '/settings/password';

  /// Delete my account (F119): signed in only. From Settings.
  static const String deleteAccount = '/settings/delete-account';

  /// Downloads (FR-3.5): the papers stored on this phone, their storage, delete or download one. From Profile.
  static const String downloads = '/settings/downloads';

  /// The student's name, target, numbers, sync state and links (F099): opened from Course home's avatar.
  static const String profile = '/profile';

  /// The version, the disclaimer, where the questions come from and the licences (F099). From Profile.
  static const String about = '/profile/about';

  /// A paper's details (F093): its facts, subjects, best and last mark, bookmark, Start and Practise. From Past papers.
  static String paper(String noteCode) => '/papers/${Uri.encodeComponent(noteCode)}';

  /// A paper's start sheet (FR-4.1): its rules, then Start.
  static String startPaper(String noteCode) => '/papers/${Uri.encodeComponent(noteCode)}/start';

  /// The running exam (FR-4.2): full screen, no bottom bar.
  static String exam(String attemptId) => '/exam/$attemptId';

  /// The running exam's answer sheet (FR-4.3); [at] is the index of the question the exam shows, ringed there as the
  /// current one (F094).
  static String answerSheet(String attemptId, {int? at}) => '/exam/$attemptId/omr${at == null ? '' : '?at=$at'}';

  /// A submitted attempt's result (FR-5.1): full screen, no bottom bar.
  static String result(String attemptId) => '/result/$attemptId';

  /// A submitted attempt's questions with answers and explanations (FR-5.2), optionally filtered (FR-5.3) or opened at
  /// the question numbered [question].
  static String review(String attemptId, {String? filter, String? subject, int? question}) {
    final query = {'filter': ?filter, 'subject': ?subject, 'question': ?question?.toString()};
    return Uri(path: '/review/$attemptId', queryParameters: query.isEmpty ? null : query).toString();
  }
}
