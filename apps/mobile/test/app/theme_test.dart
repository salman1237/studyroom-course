// F047, F109: the app's look (Redesign 3.0). Bundled fonts with their licences, the paper, the pen, the five sheets and
// the subjects' colours, WCAG AA contrast for every text colour on the surface it is used on (NFR-A3), Reduce Motion.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/font_licenses.dart';
import 'package:studyroom_course/app/theme/motion.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/core/subjects/subject_look.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';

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
      expect(assets, hasLength(5));
      for (final path in [...assets, ...fontLicenseAssets.values]) {
        expect(File(path).existsSync(), isTrue, reason: path);
        expect(pubspec, contains(path), reason: '$path is bundled');
      }
      expect(pubspec, contains('family: ${AppFonts.bangla}'));
      expect(pubspec, contains('family: ${AppFonts.display}'));
    });

    test('both licences are the SIL Open Font License and reach the licence page', () async {
      final entries = await fontLicenses().toList();
      expect(entries.map((e) => e.packages.single), ['Baloo Da 2', 'Hind Siliguri']);
      for (final entry in entries) {
        final text = entry.paragraphs.map((p) => p.text).join('\n');
        expect(text, contains('SIL Open Font License, Version 1.1'));
      }
      registerFontLicenses();
      final registered = await LicenseRegistry.licenses.expand((e) => e.packages).toList();
      expect(registered, containsAll(['Baloo Da 2', 'Hind Siliguri']));
    });

    for (final theme in [lightTheme, darkTheme]) {
      test('${theme.brightness.name}: Baloo Da 2 names and counts, Hind Siliguri reads; nothing under 13', () {
        final t = theme.textTheme;
        final titles = [
          t.displayLarge!,
          t.displayMedium!,
          t.displaySmall!,
          t.headlineLarge!,
          t.headlineMedium!,
          t.headlineSmall!,
          t.titleLarge!,
          t.titleMedium!,
          t.titleSmall!,
          t.labelLarge!,
          t.labelMedium!,
          t.labelSmall!,
        ];
        final reading = [t.bodyLarge!, t.bodyMedium!, t.bodySmall!];
        for (final style in titles) {
          expect(style.fontFamily, AppFonts.display);
          expect(style.fontFamilyFallback, contains(AppFonts.bangla));
          expect(style.fontWeight!.value, greaterThanOrEqualTo(600));
        }
        for (final style in reading) {
          expect(style.fontFamily, AppFonts.bangla);
          expect(style.height, greaterThanOrEqualTo(1.45), reason: "room for Bangla's marks");
        }
        for (final style in [...titles, ...reading]) {
          expect(style.fontSize, greaterThanOrEqualTo(13));
        }
      });
    }
  });

  group('the paper, the pen and the sheet', () {
    test('light: white paper, quiet panels, the pen as the one main action', () {
      expect(lightTheme.colorScheme.primary, PenColors.body);
      expect(lightTheme.scaffoldBackgroundColor, AppPalette.groundLight);
      expect(lightTheme.cardTheme.color, AppPalette.cardLight);
      expect(lightTheme.extension<BrandColors>(), BrandColors.light);
      expect(lightTheme.extension<AnswerColors>(), AnswerColors.light);
    });

    test('dark: its own ground, panels, inks and pen', () {
      expect(darkTheme.scaffoldBackgroundColor, AppPalette.groundDark);
      expect(darkTheme.cardTheme.color, AppPalette.cardDark);
      expect(darkTheme.colorScheme.primary, isNot(PenColors.body));
      expect(darkTheme.extension<BrandColors>(), BrandColors.dark);
      expect(darkTheme.extension<AnswerColors>(), AnswerColors.dark);
    });

    test('five sheets: loud by day, in the bubbles by night; everything else the same', () {
      expect(SheetColor.values, hasLength(5));
      for (final sheet in SheetColor.values) {
        expect(themeFor(Brightness.light, sheet).extension<SheetColors>()!.hero, sheet.color);
        final night = themeFor(Brightness.dark, sheet).extension<SheetColors>()!;
        expect(night.heroDot, sheet.color);
        expect(_luminance(night.hero), lessThan(0.05));
        for (final brightness in Brightness.values) {
          expect(
            themeFor(brightness, sheet).colorScheme.primary,
            themeFor(brightness, SheetColor.pencil).colorScheme.primary,
          );
        }
      }
      expect(SheetColor.byName('sky'), SheetColor.sky);
      expect(SheetColor.byName('gold'), SheetColor.pencil, reason: "a name the app doesn't know");
      expect(SheetColor.byName(null), SheetColor.pencil);
    });

    test("a subject's look by its id in the catalogue; one without its own is general knowledge's", () {
      expect(SubjectLook.of('physics'), SubjectLook.physics);
      expect(SubjectLook.of('math'), SubjectLook.maths);
      expect(SubjectLook.of('english_elective'), SubjectLook.english);
      expect(SubjectLook.of('economics'), SubjectLook.commerce);
      expect(SubjectLook.of('analytical_ability'), SubjectLook.reasoning);
      expect(SubjectLook.of('general_knowledge'), SubjectLook.knowledge);
      expect(SubjectLook.of('something_new'), SubjectLook.knowledge);
    });
  });

  group('contrast 4.5:1 (NFR-A3)', () {
    const looks = {
      'physics': SubjectLook.physics,
      'chemistry': SubjectLook.chemistry,
      'maths': SubjectLook.maths,
      'biology': SubjectLook.biology,
      'bangla': SubjectLook.bangla,
      'english': SubjectLook.english,
      'knowledge': SubjectLook.knowledge,
      'ict': SubjectLook.ict,
      'commerce': SubjectLook.commerce,
      'reasoning': SubjectLook.reasoning,
    };

    test('the ink on every cover and every sheet by day', () {
      for (final cover in [...SheetPalette.covers, for (final sheet in SheetColor.values) sheet.color]) {
        expect(contrast(SheetPalette.onSheet, cover), greaterThanOrEqualTo(4.5), reason: '$cover');
      }
    });

    for (final sheet in SheetColor.values) {
      for (final brightness in Brightness.values) {
        final dark = brightness == Brightness.dark;
        test('${brightness.name}, the ${sheet.name} sheet: words, bubbles and the red dot of a flag', () {
          final c = themeFor(brightness, sheet).extension<SheetColors>()!;
          expect(contrast(c.onHero, c.hero), greaterThanOrEqualTo(4.5), reason: 'words');
          // Home's streak, and the answer sheet's row of the question on screen: a light ground laid on the sheet.
          for (final alpha in dark ? [0.1, 0.12] : [0.45, 0.6]) {
            final ground = Color.alphaBlend(Colors.white.withValues(alpha: alpha), c.hero);
            expect(contrast(c.onHero, ground), greaterThanOrEqualTo(4.5), reason: 'words on $alpha white');
            expect(contrast(c.heroDot, ground), greaterThanOrEqualTo(3), reason: 'a filled bubble on $alpha white');
          }
          expect(contrast(c.heroDot, c.hero), greaterThanOrEqualTo(3), reason: 'a filled bubble');
          expect(contrast(c.onPen, c.pen), greaterThanOrEqualTo(4.5), reason: 'the pen');
        });
      }
    }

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
          'pen ink': theme.extension<SheetColors>()!.penInk,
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
          'onTertiary (the Demo badge)': (s.onTertiary, s.tertiary),
          'onError': (s.onError, s.error),
          'a right answer in its filled bubble': (answers.onFill, answers.correctFill),
          'a wrong answer in its filled bubble, and a danger button': (answers.onFill, answers.wrongFill),
          'right on its soft ground': (answers.correct, answers.correctSoft),
          'wrong on its soft ground': (answers.wrong, answers.wrongSoft),
          'held and flagged on their soft ground': (answers.held, answers.heldSoft),
          'an option on right and wrong ground': (brand.ink, answers.correctSoft),
          'an option on wrong ground': (brand.ink, answers.wrongSoft),
          "an option on the pen's soft ground": (brand.ink, theme.extension<SheetColors>()!.penSoft),
          'onErrorContainer (Notice)': (s.onErrorContainer, s.errorContainer),
          'snack bar': (theme.snackBarTheme.contentTextStyle!.color!, theme.snackBarTheme.backgroundColor!),
        };
        for (final MapEntry(key: name2, value: (fg, bg)) in pairs.entries) {
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name $name2');
        }
      });

      test('$name: the bottom bar', () {
        final sheet = theme.extension<SheetColors>()!;
        expect(contrast(brand.navInactive, brand.navSurface), greaterThanOrEqualTo(4.5));
        expect(contrast(sheet.penInk, brand.navSurface), greaterThanOrEqualTo(4.5), reason: "the open tab's name");
        expect(contrast(brand.ink, brand.navSurface), greaterThanOrEqualTo(3), reason: 'the icons');
        expect(contrast(sheet.onPen, sheet.pen), greaterThanOrEqualTo(3), reason: "the open tab's icon");
      });

      test('$name: what can be tapped is outlined at 3:1', () {
        final sheet = theme.extension<SheetColors>()!;
        expect(contrast(sheet.control, brand.ground), greaterThanOrEqualTo(3));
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
        for (final tone in ChipTone.values) {
          final ground = StatusChip.groundOf(context, tone);
          expect(ground.a, 1, reason: 'opaque, so the surface under the chip does not matter');
          expect(
            contrast(StatusChip.colorOf(context, tone), ground),
            greaterThanOrEqualTo(4.5),
            reason: '$name ${tone.name}',
          );
        }
      });

      testWidgets('$name: each subject: its words on the paper, a panel and its own soft ground; ink on that ground', (
        tester,
      ) async {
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
        for (final MapEntry(key: subject, value: look) in looks.entries) {
          final c = look.colors(context);
          for (final ground in [brand.ground, brand.card, c.soft]) {
            expect(contrast(c.text, ground), greaterThanOrEqualTo(4.5), reason: '$name $subject on $ground');
          }
          expect(contrast(brand.ink, c.soft), greaterThanOrEqualTo(4.5), reason: '$name ink on $subject');
          expect(contrast(brand.ground, c.text), greaterThanOrEqualTo(4.5), reason: '$name $subject filled bubble');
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
