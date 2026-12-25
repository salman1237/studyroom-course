import 'package:sentry_flutter/sentry_flutter.dart';

/// What a crash report may carry (FR-18, NFR-S3, Rule B2, D-061): the error's type and stack, the app's release and
/// the operating system's name and version. Everything else the SDK gathers is dropped: the user, breadcrumbs, tags,
/// extra data, the request, the device's name and id, route names, screenshots. An event is rebuilt from this list
/// instead of cleaned field by field, so a field a newer SDK adds is left out rather than sent.
SentryEvent scrubEvent(SentryEvent event) => SentryEvent(
  eventId: event.eventId,
  timestamp: event.timestamp,
  platform: event.platform,
  release: event.release,
  dist: event.dist,
  environment: event.environment,
  level: event.level,
  type: event.type,
  sdk: event.sdk,
  // the build's debug images, which map an obfuscated stack back to code; no data about the student
  debugMeta: event.debugMeta,
  message: switch (event.message) {
    final SentryMessage m => SentryMessage(scrubText(m.formatted)),
    null => null,
  },
  exceptions: [for (final e in event.exceptions ?? const <SentryException>[]) _exception(e)],
  threads: [
    for (final t in event.threads ?? const <SentryThread>[])
      SentryThread(id: t.id, crashed: t.crashed, current: t.current, stacktrace: _stack(t.stacktrace)),
  ],
  contexts: Contexts(
    operatingSystem: switch (event.contexts.operatingSystem) {
      final SentryOperatingSystem os => SentryOperatingSystem(name: os.name, version: os.version, build: os.build),
      null => null,
    },
    app: switch (event.contexts.app) {
      final SentryApp app => SentryApp(
        name: app.name,
        version: app.version,
        identifier: app.identifier,
        build: app.build,
      ),
      null => null,
    },
    runtimes: [for (final r in event.contexts.runtimes) SentryRuntime(key: r.key, name: r.name, version: r.version)],
  ),
);

SentryException _exception(SentryException e) => SentryException(
  type: e.type,
  value: switch (e.value) {
    final String v => scrubText(v),
    null => null,
  },
  module: e.module,
  threadId: e.threadId,
  stackTrace: _stack(e.stackTrace),
  mechanism: switch (e.mechanism) {
    // how it was caught (`FlutterError`, handled or not); its free-form data and meta maps are dropped
    final Mechanism m => Mechanism(type: m.type, handled: m.handled, synthetic: m.synthetic),
    null => null,
  },
);

/// The frames' code locations only: no source lines around them and no variables.
SentryStackTrace? _stack(SentryStackTrace? stack) => switch (stack) {
  final SentryStackTrace s => SentryStackTrace(
    frames: [
      for (final f in s.frames)
        SentryStackFrame(
          absPath: f.absPath,
          fileName: f.fileName,
          function: f.function,
          module: f.module,
          lineNo: f.lineNo,
          colNo: f.colNo,
          inApp: f.inApp,
          package: f.package,
          native: f.native,
          platform: f.platform,
          imageAddr: f.imageAddr,
          symbolAddr: f.symbolAddr,
          instructionAddr: f.instructionAddr,
        ),
    ],
    lang: s.lang,
    snapshot: s.snapshot,
  ),
  null => null,
};

// any characters but spaces, quotes, brackets and separators before the `@` (a Bangla local part too), then a domain
final _email = RegExp(r'[^\s@<>()\[\]"\x27,;:]+@[^\s@<>()\[\]"\x27,;:]+\.[^\s@<>()\[\]"\x27,;:]+');
final _jwt = RegExp(r'eyJ[\w\-]+\.[\w\-]+\.[\w\-]*');
// `Bearer x` on its own
final _bearer = RegExp(r'\b(bearer\s+)[^\s"\x27,;}]+', caseSensitive: false);
// `token=x`, `Authorization: Bearer x`, `password=x`, `{"api_key": "x"}`, `session=x`: the value after the key and
// its `:` or `=` (a quoted value up to its closing quote; after a `Bearer` scheme); a key word in a sentence ("Password is too short") is left alone
final _secret = RegExp(
  r'\b(token|access_token|refresh_token|authorization|password|passwd|pwd|secret|api[_\-]?key|session(?:_?id)?|'
  r'cookie|sid|otp)(["\x27]?\s*[:=]\s*)(?:"[^"]*"|\x27[^\x27]*\x27|(bearer\s+)?[^\s"\x27,;}]+)',
  caseSensitive: false,
);
final _query = RegExp(r'(https?://[^\s?#"\x27]+)[?#][^\s"\x27]*');
// 24 or more letters, digits, `_` or `-` with at least one digit: a token or id, not a word or a class name
final _longToken = RegExp(r'(?=[A-Za-z_\-]*[0-9])[A-Za-z0-9_\-]{24,}');
// a phone number (Bangladesh `01XXXXXXXXX`, `+8801…`, `017.1234.5678`) or any run of 7 or more digits, in Latin or Bangla digits (U+09E6-U+09EF)
final _digits = RegExp(r'\+?[0-9\u09E6-\u09EF](?:[ .\-]?[0-9\u09E6-\u09EF]){6,}');

/// The longest message kept: a long one is a dump of data, not an error's description.
const maxScrubbedLength = 500;

/// [text] with anything that could identify a student replaced: email addresses, tokens and JWTs, the value after
/// `password`, `secret`, `api_key`, `session`, `cookie`, `otp` and the like, URL queries and fragments, long opaque
/// ids, phone numbers and other numbers of 7 or more digits; then cut to [maxScrubbedLength]. A short number (a
/// 6-digit code with no word before it, a small id) is kept: it can't be told apart from a line number or a count.
String scrubText(String text) {
  var out = text
      .replaceAll(_email, '[email]')
      .replaceAll(_jwt, '[token]')
      .replaceAllMapped(_secret, (m) => '${m[1]}${m[2]}${m[3] ?? ''}[token]')
      .replaceAllMapped(_bearer, (m) => '${m[1]}[token]')
      .replaceAllMapped(_query, (m) => '${m[1]}?[query]')
      .replaceAll(_longToken, '[id]')
      .replaceAll(_digits, '[number]');
  if (out.length > maxScrubbedLength) out = '${out.substring(0, maxScrubbedLength)}…';
  return out;
}
