// F076: links leave the app only as web pages, a maps pin, the dialer or an email draft, through the app's own
// channel (no package, Q-35); the channel's answer decides whether the screen says it couldn't.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/platform/links.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('admissionaid/links');
  final calls = <MethodCall>[];
  Object? Function(MethodCall) answer = (_) => true;

  setUp(() {
    calls.clear();
    answer = (_) => true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
  );

  test('opens through the channel with the link as text', () async {
    expect(await const PlatformLinkOpener().open(Uri.parse('https://example.ac.bd/a')), isTrue);
    expect(calls.single.method, 'open');
    expect(calls.single.arguments, {'url': 'https://example.ac.bd/a'});
  });

  test('any other scheme is refused before the channel', () async {
    for (final url in ['javascript:alert(1)', 'file:///etc/hosts', 'intent://x', 'sms:123']) {
      expect(await const PlatformLinkOpener().open(Uri.parse(url)), isFalse, reason: url);
    }
    expect(calls, isEmpty);
  });

  test('nothing could open it, a platform error or no channel → false', () async {
    answer = (_) => false;
    expect(await const PlatformLinkOpener().open(Uri.parse('geo:23.7,90.4')), isFalse);
    answer = (_) => throw PlatformException(code: 'x');
    expect(await const PlatformLinkOpener().open(Uri.parse('tel:123')), isFalse);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    expect(await const PlatformLinkOpener().open(Uri.parse('mailto:test@example.com')), isFalse);
  });

  test('maps: a geo: pin with the name on Android, Apple Maps on iOS', () {
    final android = mapsUri(23.734, 90.3929, 'University of Dhaka', platform: TargetPlatform.android);
    expect(android.scheme, 'geo');
    expect(android.toString(), 'geo:23.734000,90.392900?q=23.734000%2C90.392900%28University+of+Dhaka%29');
    final ios = mapsUri(23.734, 90.3929, 'ঢাকা বিশ্ববিদ্যালয়', platform: TargetPlatform.iOS);
    expect((ios.scheme, ios.host), ('https', 'maps.apple.com'));
    expect(ios.queryParameters, {'ll': '23.734000,90.392900', 'q': 'ঢাকা বিশ্ববিদ্যালয়'});
  });

  test('tel: keeps only digits and a leading +; mailto: the address', () {
    expect(telUri('+880 2-9661920 (ext)').toString(), 'tel:+88029661920');
    expect(mailUri('test@example.com').toString(), 'mailto:test@example.com');
  });
}
