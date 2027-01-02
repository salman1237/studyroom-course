// F128, F132: whoever signs in joins the Admission Aid StudyRoom on Campus365 in the background, once per account, told so
// on the sign-in and sign-up pages; nothing at all while the room isn't set.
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

AppConfig _room(String ways) =>
    AppConfig(courseApiBase: 'http://course.test', c365ApiBase: 'https://c365.test', demoMode: true, studyRoomId: ways);

final _both = _room('invite,room-id');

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

  Future<void> makeAccount(WidgetTester tester, {String username = 'Test-Student'}) async {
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
    await tap(tester, find.text('Go to sign in'));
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

  testWidgets('whoever signs in joins, once: not again at the next launch nor after signing out and in', (
    tester,
  ) async {
    await launch(tester);
    expect(joins(), isEmpty);
    await signIn(tester);
    expect(joins(), ['join room-1 test-token']);
    await launch(tester);
    tokens.token = null;
    await launch(tester);
    await signIn(tester);
    expect(joins(), hasLength(1));
  });

  testWidgets('signed in already when the app is updated: joined at the launch', (tester) async {
    tokens.token = 'test-token';
    await launch(tester);
    expect(joins(), ['join room-1 test-token']);
  });

  testWidgets('an account made here joins once it signs in, not before', (tester) async {
    await launch(tester);
    await makeAccount(tester);
    expect(joins(), isEmpty, reason: 'only once the email is confirmed and the student signs in');
    await signIn(tester);
    expect(joins(), hasLength(1));
  });

  testWidgets('two students on one phone: each joins once, however often they take turns; none is named', (
    tester,
  ) async {
    const another = Campus365User(uid: 'another-uid', username: 'another');
    await launch(tester);
    for (final user in [testUser, another, testUser, another]) {
      tokens.token = null;
      api.meByToken['test-token'] = () async => user;
      await launch(tester);
      await signIn(tester);
    }
    expect(joins(), hasLength(2));
    final kept = await db.preference(Preference.joinedRoom);
    for (final name in [testUser.username, testUser.uid, another.username, another.uid]) {
      expect(kept, isNot(contains(name)));
    }
  });

  testWidgets('another account on this phone, or another room, joins too', (tester) async {
    await launch(tester);
    await signIn(tester);
    tokens.token = null;
    api.meByToken['test-token'] = () async => const Campus365User(uid: 'another-uid', username: 'another');
    await launch(tester);
    await signIn(tester);
    expect(joins(), hasLength(2));
    await launch(
      tester,
      config: const AppConfig(
        courseApiBase: 'http://course.test',
        c365ApiBase: 'https://c365.test',
        demoMode: true,
        studyRoomId: 'room-2',
      ),
    );
    expect(joins().last, 'join room-2 test-token');
  });

  testWidgets('a join that fails is tried again at the next launch; the student sees nothing of it', (tester) async {
    api.onJoin = () async => throw const Campus365Unavailable('join_room', 503);
    await launch(tester);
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
    await signIn(tester);
    await launch(tester);
    expect(joins(), hasLength(1));
  });

  testWidgets('two ways in: the second is tried when the first is refused, and only then', (tester) async {
    await launch(tester, config: _both);
    await signIn(tester);
    expect(joins(), ['join invite test-token']);

    for (final refusal in const <Campus365Exception>[
      Campus365RequestError('join_room', 404),
      Campus365Unauthorized('join_room', 403),
    ]) {
      db = memoryDatabase();
      api.calls.clear();
      tokens.token = null;
      api.onJoin = () async {
        if (api.calls.last.contains('invite')) throw refusal;
      };
      await launch(tester, config: _both);
      await signIn(tester);
      expect(joins(), ['join invite test-token', 'join room-id test-token'], reason: '$refusal');
      await launch(tester, config: _both);
      expect(joins(), hasLength(2));
    }

    db = memoryDatabase();
    api.calls.clear();
    tokens.token = null;
    api.onJoin = () async => throw const Campus365Unavailable('join_room');
    await launch(tester, config: _both);
    await signIn(tester);
    expect(joins(), ['join invite test-token'], reason: 'no connection: later, from the first again');
    api.onJoin = () async {};
    await launch(tester, config: _both);
    expect(joins(), ['join invite test-token', 'join invite test-token']);
  });

  testWidgets('two ways in, none of them done: tried again at the next launch', (tester) async {
    for (final (refusal, calls) in <(Campus365Exception, int)>[
      (const Campus365RequestError('join_room', 404), 2),
      (const Campus365Unauthorized('join_room', 403), 2),
      (const Campus365Unauthorized('join_room', 401), 1), // the token is refused, not the way in
    ]) {
      db = memoryDatabase();
      api.calls.clear();
      tokens.token = null;
      api.onJoin = () async => throw refusal;
      await launch(tester, config: _both);
      await signIn(tester);
      expect(joins(), hasLength(calls), reason: '$refusal');
      await launch(tester, config: _both);
      expect(joins(), hasLength(calls * 2), reason: '$refusal');
    }
    db = memoryDatabase();
    api.calls.clear();
    tokens.token = null;
    api.onJoin = () async => throw api.calls.last.contains('invite')
        ? const Campus365RequestError('join_room', 404)
        : const Campus365Unavailable('join_room');
    await launch(tester, config: _both);
    await signIn(tester);
    await launch(tester, config: _both);
    expect(joins(), hasLength(4), reason: 'refused, then no connection');
  });

  testWidgets('two ways in, a member already (409) by either: done', (tester) async {
    for (final member in ['invite', 'room-id']) {
      db = memoryDatabase();
      api.calls.clear();
      tokens.token = null;
      api.onJoin = () async => throw Campus365RequestError('join_room', api.calls.last.contains(member) ? 409 : 404);
      await launch(tester, config: _both);
      await signIn(tester);
      await launch(tester, config: _both);
      expect(joins(), hasLength(member == 'invite' ? 1 : 2), reason: member);
    }
  });

  testWidgets('joined before the second way was added, or after the first is gone: not joined again', (tester) async {
    for (final (before, after) in [
      (_room('invite'), _both),
      (_both, _room('room-id')),
      (_both, _room('new-invite,room-id')),
    ]) {
      db = memoryDatabase();
      api.calls.clear();
      tokens.token = null;
      await launch(tester, config: before);
      await signIn(tester);
      await launch(tester, config: after);
      expect(joins(), ['join invite test-token'], reason: after.studyRoomId);
    }
  });

  testWidgets('a sign-in that is refused, and the demo, join nothing', (tester) async {
    api.onLogin = () async => throw const Campus365InvalidCredentials('login', 401);
    await launch(tester);
    await signIn(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    await tap(tester, find.text('Look around first'));
    expect(joins(), isEmpty);
  });

  for (final (locale, words) in [
    (const Locale('en'), 'free Admission Aid StudyRoom'),
    (const Locale('bn'), 'ফ্রি Admission Aid StudyRoom'),
  ]) {
    testWidgets('the sign-in and sign-up pages say so, and nothing without a room (${locale.languageCode})', (
      tester,
    ) async {
      await launch(tester, locale: locale);
      expect(find.textContaining(words), findsOneWidget);
      await tap(tester, find.byKey(const Key('create-account')));
      expect(find.textContaining(words).hitTestable(), findsWidgets);
      await launch(tester, locale: locale, config: testConfig);
      expect(find.byKey(const Key('sign-in-room')), findsNothing);
      await tap(tester, find.byKey(const Key('create-account')));
      expect(find.byKey(const Key('sign-up-room')), findsNothing);
    });
  }

  testWidgets('without a room nothing is joined', (tester) async {
    await launch(tester, config: testConfig);
    await signIn(tester);
    await launch(tester, config: testConfig);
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
