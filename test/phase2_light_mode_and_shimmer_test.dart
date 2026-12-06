import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swimming_school_app/shared/widgets/premium_shimmer_skeleton.dart';
import 'package:swimming_school_app/shared/widgets/totp_qr_sheet.dart';

class _DiskJsonAssetLoader extends AssetLoader {
  const _DiskJsonAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('1. PremiumListSkeleton & PremiumChipSkeleton rendering', () {
    testWidgets(
      'renders all 4 variants + chip skeleton in dark and light modes with 0 overflow and 0 BackdropFilter',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final isDark in [true, false]) {
          for (final variant in SkeletonCardVariant.values) {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  backgroundColor: isDark
                      ? const Color(0xFF040D1A)
                      : const Color(0xFFF0F7FF),
                  body: Column(
                    children: [
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          children: [
                            PremiumChipSkeleton(isDark: isDark),
                            const SizedBox(width: 8),
                            PremiumChipSkeleton(isDark: isDark, width: 112),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: PremiumListSkeleton(
                          isDark: isDark,
                          variant: variant,
                          itemCount: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 200));

            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow/exception for isDark=$isDark variant=$variant',
            );
            expect(find.byType(BackdropFilter), findsNothing);
            expect(find.byType(PremiumListSkeleton), findsOneWidget);
            expect(find.byType(PremiumChipSkeleton), findsNWidgets(2));
          }
        }
      },
    );

    testWidgets('stops shimmer animation when TickerMode is disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: false,
              child: PremiumListSkeleton(isDark: false, scrollable: false),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: true,
              child: PremiumListSkeleton(isDark: false, scrollable: false),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
    });
  });

  group('2. TotpQrSetupBox Light Mode rendering', () {
    testWidgets(
      'renders cleanly in light mode on 360x780 without BackdropFilter or overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [
              Locale('uk'),
              Locale('en'),
              Locale('de'),
              Locale('ru'),
            ],
            path: 'assets/translations',
            fallbackLocale: const Locale('uk'),
            startLocale: const Locale('uk'),
            assetLoader: const _DiskJsonAssetLoader(),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                home: const Scaffold(
                  backgroundColor: Color(0xFFF5FAFF),
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: TotpQrSetupBox(
                      isDark: false,
                      loginId: 'admin_kyiv',
                      displayName: 'Admin Kyiv',
                      secret: 'JBSWY3DPEHPK3PXP',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(TotpQrSetupBox), findsOneWidget);
        expect(find.textContaining('JBSW Y3DP EHPK 3PXP'), findsOneWidget);
      },
    );
  });

  group('3. Phase 2 codebase guardrails', () {
    test(
      'lib/ has 0 Colors.cyanAccent, 0 TextOverflow.ellipsis, files <= 2000 lines, and only whitelisted #00E5FF',
      () {
        final libDir = Directory('lib');
        final dartFiles = libDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();

        const whitelistedPaths = <String>{
          'organization.dart',
          'white_label_config.dart',
          'aquatix_lab_super_admin_screen.dart',
          'app_theme_provider.dart',
        };

        final hexNeonPattern = RegExp(r'0x[0-9A-Fa-f]{2}00E5FF');
        final cyanAccentViolations = <String>[];
        final ellipsisViolations = <String>[];
        final sizeViolations = <String>[];
        final neonViolations = <String>[];

        for (final file in dartFiles) {
          final normalizedPath = file.path.replaceAll('\\', '/');
          final baseName = normalizedPath.split('/').last;
          final lines = file.readAsLinesSync();

          if (lines.length > 2000) {
            sizeViolations.add('$normalizedPath (${lines.length} lines)');
          }

          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            if (line.contains('Colors.cyanAccent')) {
              cyanAccentViolations.add('$normalizedPath:${i + 1}');
            }
            if (line.contains('TextOverflow.ellipsis')) {
              ellipsisViolations.add('$normalizedPath:${i + 1}');
            }
            if (!whitelistedPaths.contains(baseName) &&
                hexNeonPattern.hasMatch(line)) {
              // Exclude quoted brand-swatch color string literals such as '0xFF00E5FF'
              final strippedQuotes = line
                  .replaceAll("'0xFF00E5FF'", '')
                  .replaceAll('"0xFF00E5FF"', '');
              if (hexNeonPattern.hasMatch(strippedQuotes)) {
                neonViolations.add('$normalizedPath:${i + 1}: ${line.trim()}');
              }
            }
          }
        }

        expect(cyanAccentViolations, isEmpty);
        expect(ellipsisViolations, isEmpty);
        expect(sizeViolations, isEmpty);
        expect(neonViolations, isEmpty);
      },
    );
  });
}
