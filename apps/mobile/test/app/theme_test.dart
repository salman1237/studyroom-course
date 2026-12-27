// F047: the Campus365 web's look (D-045). Bundled fonts with their licences, the brand colours, WCAG AA contrast for
// every text colour on the surface it is used on (NFR-A3), and Reduce Motion.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/font_licenses.dart';
import 'package:studyroom_course/app/theme/motion.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/widgets/gradient_hero.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/features/progress/presentation/progress_screen.dart'
    show chosenBarColors, otherBarAlpha;
import 'package:studyroom_course/features/universities/presentation/university_monogram.dart';
import 'package:studyroom_course/features/universities/presentation/university_screen.dart' show heroChipShade;

double _luminance(Color c) {
  double channel(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// WCAG 2 contrast ratio; a translucent foreground or background is first laid over [under].
double contrast(Color fg, Color bg, {Color under = Colors.white}) {
  final solidBg = Color.alphaBlend(bg, under);
  final solidFg = Color.alphaBlend(fg, solidBg);
  final a = _luminance(solidFg), b = _luminance(solidBg);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void main() {
  group('fonts', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    test('every declared font file and licence is in the app', () {
      final assets = RegExp(r'asset: (assets/fonts/\S+)').allMatches(pubspec).map((m) => m[1]!).toList();
      expect(assets, hasLength(10));
      for (final path in [...assets, ...fontLicenseAssets.values]) {
        expect(File(path).existsSync(), isTrue, reason: path);
        expect(pubspec, contains(path), reason: '$path is bundled');
      }
      expect(pubspec, contains('family: ${AppFonts.sans}'));
      expect(pubspec, contains('family: ${AppFonts.bangla}'));
    });

    test('both licences are the SIL Open Font License and reach the licence page', () async {
      final entries = await fontLicenses().toList();
      expect(entries.map((e) => e.packages.single), ['Plus Jakarta Sans', 'Hind Siliguri']);
      for (final entry in entries) {
        final text = entry.paragraphs.map((p) => p.text).join('\n');
        expect(text, contains('SIL Open Font License, Version 1.1'));
      }
      registerFontLicenses();
      final registered = await LicenseRegistry.licenses.expand((e) => e.packages).toList();
      expect(registered, containsAll(['Plus Jakarta Sans', 'Hind Siliguri']));
    });

    for (final theme in [lightTheme, darkTheme]) {
      test('${theme.brightness.name}: Plus Jakarta Sans with Hind Siliguri for Bangla, 800 headlines', () {
        for (final style in [
          theme.textTheme.headlineSmall!,
          theme.textTheme.titleLarge!,
          theme.textTheme.bodyMedium!,
          theme.textTheme.labelLarge!,
        ]) {
          expect(style.fontFamily, AppFonts.sans);
          expect(style.fontFamilyFallback, contains(AppFonts.bangla));
        }
        expect(theme.textTheme.headlineSmall!.fontWeight, FontWeight.w800);
        expect(theme.textTheme.headlineSmall!.letterSpacing, lessThan(0));
        expect(theme.textTheme.bodyMedium!.height, 1.5);
      });
    }
  });

  group('brand colours', () {
    test('light: indigo primary on a cool grey ground with white cards', () {
      expect(lightTheme.colorScheme.primary, AppPalette.indigo);
      expect(lightTheme.scaffoldBackgroundColor, AppPalette.groundLight);
      expect(lightTheme.colorScheme.surface, AppPalette.cardLight);
      expect(lightTheme.extension<BrandColors>(), BrandColors.light);
      expect(lightTheme.extension<AnswerColors>(), AnswerColors.light);
    });

    test('dark: the web dark theme', () {
      expect(darkTheme.scaffoldBackgroundColor, AppPalette.groundDark);
      expect(darkTheme.colorScheme.surface, AppPalette.cardDark);
      expect(darkTheme.extension<BrandColors>(), BrandColors.dark);
      expect(darkTheme.extension<AnswerColors>(), AnswerColors.dark);
    });

    test('the hero gradient runs indigo -> violet -> fuchsia', () {
      final hero = BrandColors.light.heroGradient as LinearGradient;
      expect(hero.colors, [AppPalette.indigo, AppPalette.violet, AppPalette.fuchsiaDeep]);
      final accent = BrandColors.light.accentGradient as LinearGradient;
      expect(accent.colors.last, AppPalette.fuchsia);
    });
  });

  group('contrast 4.5:1 (NFR-A3)', () {
    test('white text on every stop of the hero gradient', () {
      for (final stop in (BrandColors.light.heroGradient as LinearGradient).colors) {
        expect(contrast(Colors.white, stop), greaterThanOrEqualTo(4.5), reason: '$stop');
        // Under either decorative circle, which lightens the gradient with a little white.
        for (final alpha in [GradientHero.circleAlphas.$1, GradientHero.circleAlphas.$2]) {
          final under = Color.alphaBlend(Colors.white.withValues(alpha: alpha), stop);
          expect(contrast(Colors.white, under), greaterThanOrEqualTo(4.5), reason: '$stop under a $alpha circle');
        }
      }
    });

    for (final theme in [lightTheme, darkTheme]) {
      final name = theme.brightness.name;
      final s = theme.colorScheme;
      final brand = theme.extension<BrandColors>()!;
      final answers = theme.extension<AnswerColors>()!;
      final surfaces = {'card': brand.card, 'ground': brand.ground};

      test('$name: text, muted text, links and answer states on cards and the ground', () {
        final texts = {
          'ink': s.onSurface,
          'muted': s.onSurfaceVariant,
          'primary': s.primary,
          'correct': answers.correct,
          'wrong': answers.wrong,
          'blank': answers.blank,
          'held': answers.held,
        };
        for (final MapEntry(key: surface, value: bg) in surfaces.entries) {
          for (final MapEntry(key: text, value: fg) in texts.entries) {
            expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $text on $surface');
          }
        }
      });

      test('$name: on-colours on their colours', () {
        final pairs = {
          'onPrimary': (s.onPrimary, s.primary),
          'onPrimaryContainer': (s.onPrimaryContainer, s.primaryContainer),
          'onSecondaryContainer': (s.onSecondaryContainer, s.secondaryContainer),
          'onTertiaryContainer': (s.onTertiaryContainer, s.tertiaryContainer),
          'onError': (s.onError, s.error),
          'onErrorContainer (Notice)': (s.onErrorContainer, s.errorContainer),
          'snack bar': (theme.snackBarTheme.contentTextStyle!.color!, theme.snackBarTheme.backgroundColor!),
        };
        for (final MapEntry(key: name2, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $name2');
        }
      });

      test('$name: the bottom bar labels', () {
        // Unselected labels on the bar; the selected one is white on the pill (F090: the next test).
        expect(contrast(brand.navInactive, brand.navSurface, under: brand.ground), greaterThanOrEqualTo(4.5));
      });

      test('$name: white labels on every stop of the bottom bar\'s pill (F090)', () {
        final pill = BrandColors.navPill;
        for (final t in [0.0, 0.25, 0.5, 0.75, 1.0]) {
          final stop = Color.lerp(pill.colors.first, pill.colors.last, t)!;
          expect(contrast(Colors.white, stop), greaterThanOrEqualTo(4.5), reason: '$stop');
        }
      });

      test('$name: muted words on the segmented control\'s track (F090)', () {
        final track = theme.brightness == Brightness.dark ? brand.border : AppPalette.trackLight;
        expect(contrast(brand.muted, track), greaterThanOrEqualTo(4.5));
        expect(contrast(theme.colorScheme.primary, brand.card), greaterThanOrEqualTo(4.5));
      });

      testWidgets('$name: chip words on their own background, on a card or on the ground', (tester) async {
        late BuildContext context;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        );
        for (final fg in [answers.correct, answers.wrong, answers.held, s.primary, brand.muted]) {
          final background = StatusChip.backgroundOf(context, fg);
          expect(background.a, 1, reason: 'opaque, so the surface under the chip does not matter');
          expect(contrast(fg, background), greaterThanOrEqualTo(4.5), reason: '$name $fg');
        }
      });

      test('$name: the exam and answer sheet colours (F094)', () {
        final amber = answers.held;
        final pairs = {
          'answered cell and tile ink on primary': (s.onPrimary, s.primary),
          'flagged tile and flag pill: amber on its 12% tint': (
            amber,
            Color.alphaBlend(amber.withValues(alpha: .12), brand.card),
          ),
          'subject chip: primary on its 10% tint': (
            s.primary,
            Color.alphaBlend(s.primary.withValues(alpha: .10), brand.card),
          ),
          'timer: primary on its 10% tint': (s.primary, Color.alphaBlend(s.primary.withValues(alpha: .10), brand.card)),
          'timer, last 5 minutes: error on its 14% tint': (
            s.error,
            Color.alphaBlend(s.error.withValues(alpha: .14), brand.card),
          ),
          'blank cell letter and legend: muted on a card': (brand.muted, brand.card),
          'subject tabs: muted on the track': (
            brand.muted,
            theme.brightness == Brightness.dark ? brand.border : AppPalette.trackLight,
          ),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
        }
        // The header's Submit: white words on the hero gradient (every stop), never the accent one.
        for (final stop in (brand.heroGradient as LinearGradient).colors) {
          expect(contrast(Colors.white, stop), greaterThanOrEqualTo(4.5), reason: '$name Submit on $stop');
        }
      });

      test('$name: the result and review colours (F095)', () {
        final pairs = {
          'review tags: correct on its 12% tint': (
            answers.correct,
            Color.alphaBlend(answers.correct.withValues(alpha: .12), brand.card),
          ),
          'review tags: wrong on its 12% tint': (
            answers.wrong,
            Color.alphaBlend(answers.wrong.withValues(alpha: .12), brand.card),
          ),
          'review tags: primary (held or bonus) on its 12% tint': (
            s.primary,
            Color.alphaBlend(s.primary.withValues(alpha: .12), brand.card),
          ),
          'explanation: primary on the violet end': (
            s.primary,
            Color.alphaBlend(AppPalette.violet.withValues(alpha: .08), brand.card),
          ),
          'explanation: primary on the indigo end': (
            s.primary,
            Color.alphaBlend(s.primary.withValues(alpha: .08), brand.card),
          ),
          'result tiles: right on a card': (answers.correct, brand.card),
          'result tiles: wrong on a card': (answers.wrong, brand.card),
          'result tiles: not answered on a card': (answers.blank, brand.card),
          'result tiles: held on a card': (answers.held, brand.card),
          'result tiles: time on a card': (s.primary, brand.card),
          'personal best pill': (AppPalette.bestInk, AppPalette.bestFill),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
        }
        // The result hero's words: white on every stop of the gradient.
        for (final stop in (brand.heroGradient as LinearGradient).colors) {
          expect(contrast(Colors.white, stop), greaterThanOrEqualTo(4.5), reason: '$name hero on $stop');
        }
      });

      test('$name: progress and the leaderboard (F097)', () {
        final track = theme.brightness == Brightness.dark ? brand.border : AppPalette.trackLight;
        final pairs = {
          "chart: the chosen bar's count on its ink bubble": (brand.ground, brand.ink),
          "chart: the chosen bar's day in the brand colour": (s.primary, brand.card),
          'chart and readiness: muted words on a card': (brand.muted, brand.card),
          'readiness and chart: ink on a card': (brand.ink, brand.card),
          'segmented choice: the chosen label on its raised segment': (s.primary, brand.card),
          'segmented choice: the other labels on the track': (brand.muted, track),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
        }
        // Graphics (3:1): the chosen bar's gradient ends and the other bars, on the card.
        for (final end in chosenBarColors(dark: theme.brightness == Brightness.dark)) {
          expect(contrast(end, brand.card), greaterThanOrEqualTo(3), reason: '$name chosen bar $end on the card');
        }
        final other = Color.alphaBlend(s.primary.withValues(alpha: otherBarAlpha), brand.card);
        expect(contrast(other, brand.card), greaterThanOrEqualTo(3), reason: '$name other bars on the card');
      });

      test('$name: universities (F098)', () {
        final pairs = {
          'monogram: the short name on its tint': (s.onPrimaryContainer, s.primaryContainer),
          'header monogram: the short name on its white square': (UniversityMonogram.heroInk, Colors.white),
          'rows and facts: muted words on a card': (brand.muted, brand.card),
          'facts and links: the brand colour on a card': (s.primary, brand.card),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
        }
        // The header's chips and website button: white words on the shade over every stop of the gradient.
        for (final stop in (brand.heroGradient as LinearGradient).colors) {
          final under = Color.alphaBlend(heroChipShade, stop);
          expect(contrast(Colors.white, under), greaterThanOrEqualTo(4.5), reason: '$name hero chip on $stop');
        }
        // Graphics (3:1): a route's mode icon on its tint.
        expect(contrast(s.onPrimaryContainer, s.primaryContainer), greaterThanOrEqualTo(3), reason: '$name route icon');
      });

      test('$name: profile, settings, downloads and about (F099)', () {
        final pairs = {
          'profile: the letter in indigo on its white disc': (AppPalette.indigo, Colors.white),
          'rows: the muted line under a title, on a card': (brand.muted, brand.card),
          'delete my data: the danger colour on a card': (s.error, brand.card),
          'downloads legend and version: the text colour on a card': (brand.ink, brand.card),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
        }
        // Graphics (3:1): the storage bar's two parts on the card, and the rows' icons on their squares.
        final graphics = {
          'storage bar: the target part': (s.primary, brand.card),
          'storage bar: the other courses part': (s.tertiary, brand.card),
          'row icon on its tint': (s.primary, s.primaryContainer),
          'sync: all sent, on the tint': (answers.correct, s.primaryContainer),
          'sync: waiting, on the tint': (answers.held, s.primaryContainer),
          'sync: unknown, on the tint': (answers.blank, s.primaryContainer),
          'danger icon on its tint': (s.error, s.errorContainer),
          'not downloaded: the muted icon on its square': (brand.muted, s.surfaceContainerHighest),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in graphics.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(3), reason: '$name $what');
        }
      });

      test('$name: the practice hub and flash cards (F096)', () {
        final recommendedRow = Color.alphaBlend(brand.ground.withValues(alpha: .08), brand.ink);
        final pairs = {
          'recommended: the page colour on the ink card': (brand.ground, brand.ink),
          'recommended: the page colour on a row of it': (brand.ground, recommendedRow),
          'tiles: the subtitle on a card': (brand.muted, brand.card),
          'flash card: Question on its 12% tint': (
            s.primary,
            Color.alphaBlend(s.primary.withValues(alpha: .12), brand.card),
          ),
          'flash card: Answer on its 12% tint': (
            answers.correct,
            Color.alphaBlend(answers.correct.withValues(alpha: .12), brand.card),
          ),
          'Again on its 10% tint': (answers.wrong, Color.alphaBlend(answers.wrong.withValues(alpha: .10), brand.card)),
          'Know it on its 10% tint': (
            answers.correct,
            Color.alphaBlend(answers.correct.withValues(alpha: .10), brand.card),
          ),
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $what');
        }
        // Icons (graphics, 3:1): the target on the ink card, the flash cards tile on its 12% tint.
        final target = theme.brightness == Brightness.dark ? AppPalette.heldLight : AppPalette.bestFill;
        expect(contrast(target, brand.ink), greaterThanOrEqualTo(3), reason: '$name target icon on the ink card');
        expect(
          contrast(s.secondary, Color.alphaBlend(s.secondary.withValues(alpha: .12), brand.card)),
          greaterThanOrEqualTo(3),
          reason: '$name flash cards icon on its tint',
        );
      });

      test('$name: answer words on a 10% tint of themselves (review and drill tags), on a card or the ground', () {
        for (final fg in [answers.correct, answers.wrong, answers.held, answers.blank]) {
          for (final MapEntry(key: surface, value: bg) in surfaces.entries) {
            final tint = Color.alphaBlend(fg.withValues(alpha: 0.1), bg);
            expect(contrast(fg, tint), greaterThanOrEqualTo(4.5), reason: '$name $fg on $surface');
          }
        }
      });
    }
  });

  testWidgets('Reduce Motion: every animation takes no time', (tester) async {
    late Duration normal, reduced;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          normal = AppMotion.of(context, AppDurations.navSpring);
          return MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                reduced = AppMotion.of(context, AppDurations.navSpring);
                return const SizedBox();
              },
            ),
          );
        },
      ),
    );
    expect(normal, AppDurations.navSpring);
    expect(reduced, Duration.zero);
  });
}
