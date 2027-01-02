// F128: an account made in this app joins the Admission Aid StudyRoom on Campus365 at its first sign-in here, told so on
// the sign-up page; no other account does; nothing at all while the room's id isn't set.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/fake_http.dart';

const _withRoom = AppConfig(
  courseApiBase: 'http://course.test',
  c365ApiBase: 'https://c365.test',
  demoMode: true,
  studyRoomId: 'room-1',
);

void main() {
  late FakeCampus365Api api;
  late MemoryTokenStore tokens;
  late AppDatabase db;

  setUp(() {
    api = FakeCampus365Api();
    tokens = MemoryTokenStore();
    db = memoryDatabase();
  });

  Future<void> launch(WidgetTester tester, {AppConfig config = _withRoom, Locale locale = const Locale('en')}) async {
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, api: api, tokens: tokens, database: db, config: config, locale: locale);
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> makeAccount(WidgetTester tester, {String username = 'Test-Student', bool answered = true}) async {
    await tap(tester, find.byKey(const Key('create-account')));
    for (final (label, value) in [
      ('First name', 'Test'),
      ('Last name', 'Learner'),
      ('Username', username),
      ('Email', testEmail),
      ('Password', testPassword),
      ('Password again', testPassword),
    ]) {
      await tester.enterText(field(label), value);
    }
    await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    if (answered) await tap(tester, find.text('Go to sign in'));
  }

  Future<void> signIn(WidgetTester tester) async {
    expect(find.byType(SignInScreen), findsOneWidget);
    await tester.enterText(field('Email'), testEmail);
    await tester.enterText(field('Password'), testPassword);
    await tap(tester, find.widgetWithText(FilledButton, 'Sign in'));
  }

  List<String> joins() => [
    for (final c in api.calls)
      if (c.startsWith('join')) c,
  ];

  testWidgets('made here, then signed in: joined once, not again at the next launch', (tester) async {
    await launch(tester);
    await makeAccount(tester);
    expect(joins(), isEmpty, reason: 'only once the email is confirmed and the student signs in');
    await signIn(tester);
    expect(joins(), ['join room-1 test-token']);
    await launch(tester);
    expect(joins(), hasLength(1));
  });

  testWidgets('a join that fails is tried again at the next launch; the student sees nothing of it', (tester) async {
    api.onJoin = () async => throw const Campus365Unavailable('join_room', 503);
    await launch(tester);
    await makeAccount(tester);
    await signIn(tester);
    expect(joins(), hasLength(1));
    expect(find.byType(SignInScreen), findsNothing);
    api.onJoin = () async {};
    await launch(tester);
    expect(joins(), hasLength(2));
    await launch(tester);
    expect(joins(), hasLength(2));
  });

  testWidgets('a member already (409): done', (tester) async {
    api.onJoin = () async => throw const Campus365RequestError('join_room', 409);
    await launch(tester);
    await makeAccount(tester);
    await signIn(tester);
    await launch(tester);
    expect(joins(), hasLength(1));
  });

  testWidgets('no answer to the sign-up: the account may be there, and joins once it signs in', (tester) async {
    api.onSignUp = () async => throw const Campus365NoReply('signup');
    await launch(tester);
    await makeAccount(tester, answered: false);
    await launch(tester);
    await signIn(tester);
    expect(joins(), ['join room-1 test-token']);
  });

  testWidgets('a sign-up that was refused or never sent joins nothing', (tester) async {
    for (final error in const [
      Campus365Refused('signup', 409),
      Campus365Unavailable('signup'),
      Campus365Unavailable('signup', 429),
    ]) {
      tokens.token = null;
      api.onSignUp = () async => throw error;
      await launch(tester);
      await makeAccount(tester, answered: false);
      await launch(tester);
      await signIn(tester);
      expect(joins(), isEmpty, reason: '$error');
    }
  });

  testWidgets('an account that was there before never joins, nor does another than the one made here', (tester) async {
    await launch(tester);
    await signIn(tester);
    expect(joins(), isEmpty);
    await tester.pumpWidget(const SizedBox());
    tokens.token = null;
    await launch(tester);
    await makeAccount(tester, username: 'somebody-else');
    await signIn(tester);
    expect(joins(), isEmpty);
  });

  for (final (locale, words) in [
    (const Locale('en'), 'free Admission Aid StudyRoom'),
    (const Locale('bn'), 'ফ্রি Admission Aid StudyRoom'),
  ]) {
    testWidgets('the sign-up page says so, and nothing without a room (${locale.languageCode})', (tester) async {
      await launch(tester, locale: locale);
      await tap(tester, find.byKey(const Key('create-account')));
      expect(find.textContaining(words), findsOneWidget);
      await launch(tester, locale: locale, config: testConfig);
      await tap(tester, find.byKey(const Key('create-account')));
      expect(find.byKey(const Key('sign-up-room')), findsNothing);
    });
  }

  testWidgets('without a room nothing is joined', (tester) async {
    await launch(tester, config: testConfig);
    await makeAccount(tester);
    await signIn(tester);
    await launch(tester);
    expect(joins(), isEmpty);
  });

  for (final (what, room, path) in [
    (
      'its id',
      '00000000-0000-4000-8000-000000000009',
      '/api/v1/study-libraries/00000000-0000-4000-8000-000000000009/join',
    ),
    ("its invite link's code", 'Test_Invite-Code0123456789', '/api/v1/study-libraries/join/Test_Invite-Code0123456789'),
  ]) {
    test('the call by $what: the documented path, the token, no body; a refusal is an error', () async {
      final http = FakeAdapter(json(200, {'anything': true}));
      final real = Campus365Api.forBase('https://c365.test');
      real.dio.httpClientAdapter = http;
      await real.joinStudyRoom('test-token', room);
      final sent = http.requests.single;
      expect((sent.method, sent.uri.path), ('POST', path));
      expect((sent.headers['Authorization'], sent.data), ('Bearer test-token', null));
      http.reply = json(404, {});
      await expectLater(real.joinStudyRoom('test-token', room), throwsA(isA<Campus365RequestError>()));
    });
  }

  test('the app uses the main Campus365 server unless a build says otherwise', () {
    expect(AppConfig.fromEnvironment().c365ApiBase, 'https://api.campus365.app');
  });
}
