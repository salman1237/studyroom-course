import 'package:studyroom_course/core/content/rich_field.dart';
import 'package:studyroom_course/features/bank/data/bank_repository.dart';
import 'package:studyroom_course/features/bank/domain/bank.dart';

Map<String, Object?> rich(String html) => {'html': html, 'latex_ok': true};

/// A question as `GET /api/v1/bank/questions` serves it (made-up content).
Map<String, Object?> bankQuestionJson(
  String id, {
  String answer = 'B',
  List<String>? accepted,
  bool verified = true,
  String language = 'en',
  String subject = 'physics',
  String? passage,
  String? explanation = 'Because of this.',
  List<Map<String, Object?>>? asked,
  int? timesAsked,
  Map<String, Object?>? options,
}) => {
  'id': id,
  'subject': subject,
  'chapter': 'তরঙ্গ (Waves)',
  'language': language,
  'stem': rich('Stem of $id'),
  'passage': passage == null ? null : rich(passage),
  'options':
      options ??
      {
        for (final letter in ['A', 'B', 'C', 'D']) letter: rich('$id option $letter'),
      },
  'answer': answer,
  'accepted': accepted,
  'explanation': explanation == null ? null : rich(explanation),
  'verified': verified,
  'asked':
      asked ??
      [
        {'university': 'RU', 'unit': 'C', 'session': '2019-20'},
      ],
  'times_asked': ?timesAsked,
};

BankQuestion bankQuestion(String id, {bool verified = true, String language = 'en', String? passage}) =>
    BankQuestion.tryParse(bankQuestionJson(id, verified: verified, language: language, passage: passage))!;

const bankUniversitiesJson = {
  'items': [
    {
      'code': 'DU',
      'name': {'en': 'University of Dhaka', 'bn': 'ঢাকা বিশ্ববিদ্যালয়'},
      'questions': 1200,
      'verified': 900,
    },
    {
      'code': 'RU',
      'name': {'en': 'University of Rajshahi', 'bn': 'রাজশাহী বিশ্ববিদ্যালয়'},
      'questions': 800,
      'verified': 100,
    },
  ],
  'questions': 1900,
};

/// The repeated questions only (F121).
const bankRepeatedJson = {
  'items': [
    {
      'id': 'physics',
      'questions': 60,
      'verified': 40,
      'chapters': [
        {'name': 'তরঙ্গ (Waves)', 'questions': 9},
      ],
    },
    {'id': 'bangla', 'questions': 15, 'verified': 5, 'chapters': <Object?>[]},
  ],
};

const bankSubjectsJson = {
  'items': [
    {
      'id': 'physics',
      'questions': 700,
      'verified': 500,
      'chapters': [
        {'name': 'গতিবিদ্যা (Dynamics)', 'questions': 90},
        {'name': 'তরঙ্গ (Waves)', 'questions': 40},
      ],
    },
    {'id': 'bangla', 'questions': 500, 'verified': 300, 'chapters': <Object?>[]},
  ],
};

/// The bank in memory. Every call is recorded; [failWith] makes the next ones throw.
class FakeBankRepository implements BankRepository {
  final calls = <String>[];
  Object? failWith;

  /// Page → its questions (from 1); a page that isn't here is empty.
  Map<int, List<BankQuestion>> pages = {
    1: [bankQuestion('q1'), bankQuestion('q2', verified: false), bankQuestion('q3')],
  };
  int total = 3;

  /// No repeated question anywhere (F121).
  bool noneRepeated = false;

  /// Holds [questions] until completed.
  Future<void>? gate;

  void _call(String what) {
    calls.add(what);
    if (failWith case final error?) throw error;
  }

  @override
  Future<BankUniversities> universities() async {
    _call('universities');
    return BankUniversities.fromJson(bankUniversitiesJson);
  }

  @override
  Future<List<BankSubject>> subjects(String? university, BankRepeat repeat) async {
    _call(['subjects', '$university', ?repeat.code].join(' '));
    return switch (repeat) {
      BankRepeat.all => subjectsFromJson(bankSubjectsJson),
      BankRepeat.repeated => noneRepeated ? const [] : subjectsFromJson(bankRepeatedJson),
      BankRepeat.once => subjectsFromJson(bankSubjectsJson),
    };
  }

  @override
  Future<BankPage> questions(BankChoice choice, {required String seed, required int page}) async {
    _call('questions ${choice.query} x${choice.count} $seed p$page');
    await gate;
    final found = pages[page] ?? const [];
    return BankPage(questions: found, served: found.length, total: total);
  }

  /// Every practice handed in (F130), and the XP it earns; throw a CourseApiException to fail it.
  final handedIn = <String>[];
  Future<int> Function(String payload) onHandIn = (payload) async => 0;

  @override
  Future<int> handIn(String payload, {required bool Function() mine}) {
    handedIn.add(payload);
    return onHandIn(payload);
  }
}

/// A rich text, for a comparison.
RichField field(String html) => RichField(html: html, latexOk: true);
