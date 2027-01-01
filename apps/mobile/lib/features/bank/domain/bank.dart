/// The question bank as course-service serves it (docs/API_Design.md §2, F111), read for practice (F112). Nothing here is
/// graded by the exam engine or stored: a bank question never counts in a mark, readiness or the mistakes to fix.
library;

import '../../../core/content/rich_field.dart';
import '../../exam/domain/exam_paper.dart' show choices;
import '../../papers/data/catalog.dart' show Label;

/// The bank's codes that the admission guide writes another way: another spelling, or the university's name since it was
/// renamed. Matched by name (test/features/bank/bank_test.dart reads both lists); a code in neither has no page there.
const _guideIds = {
  'JnU': 'JNU',
  'CoU': 'COU',
  'BSFMSTU': 'JSTU',
  'BSMRAAU': 'AAUB',
  'BSMRAU': 'GAU',
  'BSMRMU': 'BMARU',
  'BSMRSTU': 'GSTU',
  'BSMRU': 'KGU',
};

/// The guide's id of the bank's [code].
String guideIdOf(String code) => _guideIds[code] ?? code;

/// A response that isn't what the contract says.
final class BankShapeError implements Exception {
  const BankShapeError(this.what);

  final String what;

  @override
  String toString() => 'BankShapeError($what)';
}

int _count(Object? value, String what) => value is int && value >= 0 ? value : throw BankShapeError(what);
String _text(Object? value, String what) => value is String && value.isNotEmpty ? value : throw BankShapeError(what);
List<Object?> _list(Object? value, String what) => value is List ? value : throw BankShapeError(what);
Map<Object?, Object?> _map(Object? value, String what) => value is Map ? value : throw BankShapeError(what);

/// A university or admission test with ready questions.
final class BankUniversity {
  const BankUniversity({required this.code, required this.name, required this.questions});

  factory BankUniversity.fromJson(Object? json) {
    final item = _map(json, 'university');
    final name = _map(item['name'], 'name');
    return BankUniversity(
      code: _text(item['code'], 'code'),
      name: Label(en: _text(name['en'], 'name.en'), bn: _text(name['bn'], 'name.bn')),
      questions: _count(item['questions'], 'questions'),
    );
  }

  final String code;
  final Label name;
  final int questions;
}

/// Every university of the bank, most questions first, and how many questions there are in all (one asked at two
/// universities counts once).
final class BankUniversities {
  const BankUniversities({required this.items, required this.questions});

  factory BankUniversities.fromJson(Map<Object?, Object?> json) => BankUniversities(
    items: [for (final item in _list(json['items'], 'items')) BankUniversity.fromJson(item)],
    questions: _count(json['questions'], 'questions'),
  );

  final List<BankUniversity> items;
  final int questions;
}

final class BankChapter {
  const BankChapter({required this.name, required this.questions});

  /// As the bank names it: sent back unchanged. [chapterName] is what the student reads.
  final String name;
  final int questions;
}

final class BankSubject {
  const BankSubject({required this.id, required this.questions, required this.verified, required this.chapters});

  factory BankSubject.fromJson(Object? json) {
    final item = _map(json, 'subject');
    return BankSubject(
      id: _text(item['id'], 'id'),
      questions: _count(item['questions'], 'questions'),
      verified: _count(item['verified'], 'verified'),
      chapters: [
        for (final c in _list(item['chapters'], 'chapters'))
          BankChapter(
            name: _text(_map(c, 'chapter')['name'], 'chapter.name'),
            questions: _count(_map(c, 'chapter')['questions'], 'chapter.questions'),
          ),
      ],
    );
  }

  final String id;
  final int questions;

  /// Of [questions], those whose answer is Campus365's own.
  final int verified;
  final List<BankChapter> chapters;
}

List<BankSubject> subjectsFromJson(Map<Object?, Object?> json) => [
  for (final item in _list(json['items'], 'items')) BankSubject.fromJson(item),
];

final _bothNames = RegExp(r'^(.*[^\x00-\x7F].*?)\s*\(([\x20-\x27\x2A-\x7E]+)\)$');

/// A chapter's name in [language]: the bank writes the Bangla name and the English one after it in brackets, so Bangla reads
/// the first part and English the words in brackets. One written in a single language is shown as it is.
String chapterName(String name, String language) {
  final both = _bothNames.firstMatch(name.trim());
  if (both == null) return name.trim();
  return (language == 'bn' ? both[1]! : both[2]!).trim();
}

/// Where a question was asked.
final class BankAsked {
  const BankAsked({required this.university, required this.unit, required this.session});

  final String university;
  final String unit;
  final String session;

  Iterable<String> get _parts => [university, unit, session].where((part) => part.isNotEmpty);

  /// The tag on the question: "DU · A · 2019-20".
  String get tag => _parts.join(' · ').replaceAll('_', ' ');

  /// "DU A 2019-20", read out.
  @override
  String toString() => _parts.join(' ').replaceAll('_', ' ');
}

/// One practice question with its answer.
final class BankQuestion {
  const BankQuestion({
    required this.id,
    required this.subject,
    required this.language,
    required this.stem,
    required this.options,
    required this.right,
    required this.verified,
    this.passage,
    this.explanation,
    this.asked = const [],
    this.timesAsked = 1,
  });

  /// Null for a question this build can't show whole (an option that can't be read, a key that isn't an option): it is
  /// left out, never shown broken or with a guessed answer.
  static BankQuestion? tryParse(Object? json) {
    try {
      final q = _map(json, 'question');
      final options = <String, RichField>{};
      final given = _map(q['options'], 'options');
      for (final letter in choices) {
        if (given.containsKey(letter)) options[letter] = RichField.fromJson(given[letter]);
      }
      // A-D or A-E, and nothing else: the letters on screen go by place.
      if (options.length < 4 ||
          options.length != given.length ||
          options.keys.join() != choices.take(options.length).join()) {
        return null;
      }
      final accepted = q['accepted'];
      final right = {
        _text(q['answer'], 'answer'),
        if (accepted != null)
          for (final letter in _list(accepted, 'accepted')) _text(letter, 'accepted'),
      };
      if (!right.every(options.containsKey)) return null;
      final times = q['times_asked'];
      final language = q['language'];
      if (language != 'bn' && language != 'en') return null;
      final verified = q['verified'];
      return BankQuestion(
        id: _text(q['id'], 'id'),
        subject: _text(q['subject'], 'subject'),
        language: language! as String,
        stem: RichField.fromJson(q['stem']),
        options: options,
        right: right,
        verified: verified == true, // anything else says "not verified yet"
        passage: q['passage'] == null ? null : RichField.fromJson(q['passage']),
        explanation: q['explanation'] == null ? null : RichField.fromJson(q['explanation']),
        asked: [
          for (final a in _list(q['asked'] ?? const <Object?>[], 'asked'))
            BankAsked(
              university: _text(_map(a, 'asked')['university'], 'asked.university'),
              unit: '${_map(a, 'asked')['unit'] ?? ''}',
              session: '${_map(a, 'asked')['session'] ?? ''}',
            ),
        ],
        timesAsked: times is int && times > 0 ? times : 1, // an older server doesn't say: never called repeated
      );
    } on BankShapeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  final String id;
  final String subject;

  /// `bn` (Bangla option letters) or `en` (A-D).
  final String language;
  final RichField? passage;
  final RichField stem;

  /// Letter → text, A-D or A-E, in order.
  final Map<String, RichField> options;

  /// Every right option: the key, or all the paper accepts.
  final Set<String> right;

  /// Whether the answer is Campus365's own. When false the screen says "answer not verified yet", always.
  final bool verified;
  final RichField? explanation;
  final List<BankAsked> asked;

  /// In how many different tests it came, as course-service counts them: 2 or more is a repeated question.
  final int timesAsked;
}

/// One page of practice questions.
final class BankPage {
  const BankPage({required this.questions, required this.served, required this.total});

  factory BankPage.fromJson(Map<Object?, Object?> json) {
    final items = _list(json['items'], 'items');
    return BankPage(
      questions: [for (final item in items) ?BankQuestion.tryParse(item)],
      served: items.length,
      total: _count(json['total'], 'total'),
    );
  }

  final List<BankQuestion> questions;

  /// How many the page held, the ones this build leaves out among them.
  final int served;

  /// How many questions fit the choices in all.
  final int total;
}

/// Which questions by how often they came (F121, D-092): a question is repeated when it came in two or more different
/// tests (university, unit and session); course-service decides, the app only asks.
enum BankRepeat {
  all(null),
  repeated('repeated'),
  once('once');

  const BankRepeat(this.code);

  /// As course-service and the app's address write it; null for all.
  final String? code;

  static BankRepeat of(String? code) => values.firstWhere((r) => r.code == code, orElse: () => all);
}

/// What the student chose to practise. A null is "all".
final class BankChoice {
  const BankChoice({
    this.university,
    this.subject,
    this.chapter,
    this.language,
    this.verifiedOnly = false,
    this.repeat = BankRepeat.all,
    this.count = 10,
  });

  final String? university;
  final String? subject;
  final String? chapter;
  final String? language;
  final bool verifiedOnly;
  final BankRepeat repeat;
  final int count;

  Map<String, Object?> get query => {
    'university': ?university,
    'subject': ?subject,
    'chapter': ?chapter,
    'language': ?language,
    if (verifiedOnly) 'verified_only': true,
    'asked': ?repeat.code,
  };
}

/// How the questions of one practice are counted.
enum BankOutcome { right, wrong, skipped }

/// A practice from the bank in progress or just finished. In memory only.
final class BankRun {
  const BankRun({
    required this.choice,
    required this.seed,
    required this.page,
    required this.total,
    required this.questions,
    this.index = 0,
    this.answers = const {},
    this.finished = false,
  });

  final BankChoice choice;

  /// The order of the questions: pages of one seed never repeat one.
  final String seed;
  final int page;
  final int total;
  final List<BankQuestion> questions;
  final int index;

  /// Question index → the option chosen (null: skipped).
  final Map<int, String?> answers;
  final bool finished;

  BankQuestion get current => questions[index];
  bool get currentDone => answers.containsKey(index);
  bool get last => index == questions.length - 1;

  BankOutcome? outcome(int i) {
    if (!answers.containsKey(i)) return null;
    final choice = answers[i];
    if (choice == null) return BankOutcome.skipped;
    return questions[i].right.contains(choice) ? BankOutcome.right : BankOutcome.wrong;
  }

  int get right => [for (final i in answers.keys) outcome(i)].where((o) => o == BankOutcome.right).length;

  /// Questions whose answer isn't verified yet, among those answered.
  int get unverified => answers.keys.where((i) => !questions[i].verified).length;

  BankRun copyWith({int? index, Map<int, String?>? answers, bool? finished}) => BankRun(
    choice: choice,
    seed: seed,
    page: page,
    total: total,
    questions: questions,
    index: index ?? this.index,
    answers: answers ?? this.answers,
    finished: finished ?? this.finished,
  );
}
