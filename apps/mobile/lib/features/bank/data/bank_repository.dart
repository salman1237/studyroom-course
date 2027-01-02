import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/api/course_call.dart';
import '../../../core/auth/session.dart';
import '../../papers/data/catalog.dart' show CatalogShapeError, Label;
import '../domain/bank.dart';

/// The question bank on course-service, for a signed-in student (F112). Nothing is kept on the phone: 25,000 questions are
/// not a download, and a corrected answer must reach the next practice.
abstract interface class BankRepository {
  Future<BankUniversities> universities();

  /// The subjects with their chapters, of one university or of all ([university] null), with the questions [repeat] asks.
  Future<List<BankSubject>> subjects(String? university, BankRepeat repeat);

  /// Page [page] (from 1) of the questions that fit [choice], [BankChoice.count] a page, in [seed]'s order.
  Future<BankPage> questions(BankChoice choice, {required String seed, required int page});

  /// Hands in a finished practice ([payload], a `BankPracticeIn`) and returns the XP it earned. Sending the same one
  /// again is fine. [mine]: false when its student is no longer the one signed in: then nothing is sent.
  Future<int> handIn(String payload, {required bool Function() mine});
}

/// Every call carries the token the session holds; one course-service refuses is renewed once and the call repeated;
/// refused again, the session ends (Rule I4).
class RemoteBankRepository implements BankRepository {
  RemoteBankRepository({required this._api, required this._session});

  final CourseApi _api;
  final SessionController _session;

  Future<T> _read<T>(String part, Map<String, Object?> query, T Function(Map<Object?, Object?> json) parse) async {
    final json = await courseCall(_session, 'bank', (token) => _api.bank(part, query: query, token: token));
    try {
      return parse(json);
    } on BankShapeError {
      throw const CourseApiRequestError('bank', 200);
    }
  }

  @override
  Future<BankUniversities> universities() => _read('universities', const {}, BankUniversities.fromJson);

  @override
  Future<List<BankSubject>> subjects(String? university, BankRepeat repeat) =>
      _read('subjects', {'university': ?university, 'asked': ?repeat.code}, subjectsFromJson);

  @override
  Future<BankPage> questions(BankChoice choice, {required String seed, required int page}) =>
      _read('questions', {...choice.query, 'seed': seed, 'page': page, 'per_page': choice.count}, BankPage.fromJson);

  @override
  Future<int> handIn(String payload, {required bool Function() mine}) async {
    final json = await courseCall(
      _session,
      'bank_practice',
      (token) => _api.handInBankPractice(payload, token: token),
      still: mine,
    );
    return switch (json['xp']) {
      final int xp => xp,
      _ => throw const CourseApiRequestError('bank_practice', 200),
    };
  }
}

final bankRepositoryProvider = Provider<BankRepository>(
  (ref) => RemoteBankRepository(api: ref.watch(courseApiProvider), session: ref.read(sessionProvider.notifier)),
);

final bankUniversitiesProvider = FutureProvider.autoDispose<BankUniversities>(
  (ref) => ref.watch(bankRepositoryProvider).universities(),
  retry: (_, _) => null, // the student retries with the button
);

/// Whose questions (null: all), and which by how often they came.
typedef BankScope = ({String? university, BankRepeat repeat});

final bankSubjectsProvider = FutureProvider.autoDispose.family<List<BankSubject>, BankScope>(
  (ref, scope) => ref.watch(bankRepositoryProvider).subjects(scope.university, scope.repeat),
  retry: (_, _) => null,
);

/// The names of the bank's universities and admission tests, a file in the app, so a chosen one is named offline too.
final bankNamesProvider = FutureProvider<Map<String, Label>>((ref) async {
  final text = await rootBundle.loadString('assets/catalog/bank_universities.json', cache: false);
  final data = jsonDecode(text);
  if (data is! Map || data['universities'] is! Map) throw const CatalogShapeError('bank_universities');
  return {
    for (final e in (data['universities'] as Map).entries)
      e.key as String: Label.fromJson(e.value, 'bank_universities.${e.key}'),
  };
}, retry: (_, _) => null); // a bundled file that fails once fails every time

/// The code as words on screen ("BSc Nursing"), for the small places a name is too long for.
String bankCodeWords(String code) => code.replaceAll('_', ' ');
