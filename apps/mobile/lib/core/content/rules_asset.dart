import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/grading.dart';
import '../../domain/readiness.dart';

/// `assets/grading/rules.json`, the file course-service grades with (a synced copy of content/grading), read once.
/// `cache: false`: `rootBundle`'s cache kept a future from an earlier widget test and hung the next one (D-033).
final rulesFileProvider = FutureProvider<Map<String, Object?>>((ref) async {
  final text = await rootBundle.loadString('assets/grading/rules.json', cache: false);
  return jsonDecode(text) as Map<String, Object?>;
}, retry: (_, _) => null); // a bundled file that fails once fails every time

/// How mocks are marked (Exam_Engine_Spec §2).
final gradingRulesProvider = FutureProvider<GradingRules>(
  (ref) async => GradingRules.fromJson(await ref.watch(rulesFileProvider.future)),
  retry: (_, _) => null,
);

/// How readiness is estimated (Exam_Engine_Spec §6).
final readinessRulesProvider = FutureProvider<ReadinessRules>(
  (ref) async => ReadinessRules.fromJson(await ref.watch(rulesFileProvider.future)),
  retry: (_, _) => null,
);
