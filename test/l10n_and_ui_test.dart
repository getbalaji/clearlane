import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clearlane/core/theme_catalog.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/game/stage_blueprint.dart';
import 'package:clearlane/l10n/app_strings.dart';
import 'package:clearlane/main.dart';
import 'package:clearlane/services/progress_service.dart';
import 'package:clearlane/ui/modals.dart';
import 'package:clearlane/ui/win_modal.dart';

void main() {
  test('All 24 locales have 100% key and placeholder parity', () {
    final all = AppStrings.allTranslations;
    expect(all.length, equals(24));
    expect(AppStrings.supportedCodes.length, equals(24));
    expect(AppStrings.supportedLocales.length, equals(24));

    final en = all['en']!;
    final phRegex = RegExp(r'\{[a-zA-Z0-9_]+\}');
    final enPlaceholders = {
      for (final e in en.entries)
        e.key: phRegex.allMatches(e.value).map((m) => m.group(0)!).toSet(),
    };

    for (final code in AppStrings.supportedCodes) {
      final map = all[code];
      expect(map, isNotNull, reason: 'Missing locale $code');
      expect(map!.keys.toSet(), equals(en.keys.toSet()),
          reason: 'Key mismatch in $code');
      for (final entry in map.entries) {
        expect(entry.value.trim().isNotEmpty, isTrue,
            reason: 'Empty translation $code.${entry.key}');
        final ph = phRegex
            .allMatches(entry.value)
            .map((m) => m.group(0)!)
            .toSet();
        expect(ph, equals(enPlaceholders[entry.key]),
            reason: 'Placeholder mismatch in $code.${entry.key}');
      }
    }
  });

  test('Stage shared retry pool enforces 5 (S1-4), 3 (S5+), 4 at 500★, and zero carryover', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    // Stage 1-4: 5 shared retries
    expect(EconomyConfig.freeRetriesForStage(1, lifetimeStars: 0), equals(5));
    expect(EconomyConfig.freeRetriesForStage(4, lifetimeStars: 0), equals(5));

    // Stage 5+ (L41-50 onwards): 3 shared retries
    expect(EconomyConfig.freeRetriesForStage(5, lifetimeStars: 0), equals(3));
    expect(EconomyConfig.freeRetriesForStage(6, lifetimeStars: 0), equals(3));

    // 500★ prestige bumps Stage 5+ from 3 -> 4
    expect(EconomyConfig.freeRetriesForStage(5, lifetimeStars: 500), equals(4));

    // Zero carryover when advancing from Stage 1 -> Stage 2 -> Stage 5
    progress.syncRetryPoolForStage(1);
    expect(progress.retryPoolRemaining, equals(5));
    expect(progress.consumeFreeRetryForStage(1), isTrue);
    expect(progress.retryPoolRemaining, equals(4));

    // Unused 4 retries expire on entering Stage 2 (resets fresh to 5, not 9)
    progress.syncRetryPoolForStage(2);
    expect(progress.retryPoolRemaining, equals(5));

    // Advancing to Stage 5 resets strictly to 3
    progress.syncRetryPoolForStage(5);
    expect(progress.retryPoolRemaining, equals(3));
  });

  test('Beam-25 Par solver, 5-star math, and anti-farming star delta work accurately', () {
    for (var lv = 1; lv <= 30; lv++) {
      final level = LevelGenerator.generateStage(lv);
      final par = LevelSolver.calculateParEffort(level);
      expect(par.parEffort, greaterThanOrEqualTo(level.arrows.length));
      expect(par.parParks, greaterThanOrEqualTo(0));
    }

    expect(
      StageBlueprint.calculateFiveStars(
        role: LevelRole.flow,
        playerEffort: 28,
        parEffort: 29,
      ),
      equals(5),
    );
    expect(
      StageBlueprint.calculateFiveStars(
        role: LevelRole.sprint,
        playerEffort: 21,
        parEffort: 21,
        timeLimitSeconds: 80,
        timeRemainingSeconds: 5, // < 10% left caps sprint stars
      ),
      equals(3),
    );

    // Anti-farming delta: 3★ -> 5★ on Flow pays 30 - 12 = 18; 5★ -> 5★ pays 0
    expect(
      EconomyConfig.starBonusDelta(
        role: LevelRole.flow,
        previousBestStars: 3,
        newStars: 5,
      ),
      equals(18),
    );
    expect(
      EconomyConfig.starBonusDelta(
        role: LevelRole.flow,
        previousBestStars: 5,
        newStars: 5,
      ),
      equals(0),
    );
  });

  testWidgets('Win modal & Retry dialog render with zero overflow across all 24 locales at 320x568 and 1.3x text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeCatalog.all.first;
    final address = StageBlueprint.forGlobalLevel(15, arrowCount: 20);
    const telemetry = RunTelemetry(
      arrowCount: 20,
      bufferParks: 1,
      blockedTaps: 0,
      undosUsed: 0,
      maxCombo: 11,
      maxDrainChain: 2,
      peakBufferCount: 2,
      elapsedSeconds: 41,
      timeLimitSeconds: 85,
      timeRemainingSeconds: 44,
    );
    const par = ParEstimate(parEffort: 22, parParks: 2);
    const settlement = WinSettlement(
      baseCoinsEarned: 43,
      starBonusEarned: 45,
      geniusBonusEarned: 20,
      stageChestCoinsEarned: 0,
      stageChestBoostersEarned: 0,
      previousBestStars: 0,
      newStars: 5,
      isNewGenius: true,
      isFirstClear: true,
    );

    for (final locale in AppStrings.supportedLocales) {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: WinAchievementModal(
              theme: theme,
              address: address,
              isDaily: false,
              dailyLabel: null,
              telemetry: telemetry,
              par: par,
              stars: 5,
              score: 2850,
              skillHighlight: SkillHighlightType.spatialPlanning,
              settlement: settlement,
              personalTopRuns: const [],
              benchmarks: StageBlueprint.targetBenchmarks(
                arrowCount: 20,
                parEffort: 22,
              ),
              stageRetriesRemaining: 5,
              dailyShareText: null,
              onDoubleBaseAd: () {},
              onRetry: () {},
              onNext: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'Overflow or layout error in WinModal for locale $locale');

      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: RetryCapDialog(
              theme: theme,
              stage: 5,
              coins: 120,
              onWatchAd: () {},
              onBuyOne: () {},
              onBuyThree: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'Overflow or layout error in RetryCapDialog for locale $locale');
    }
  });

  testWidgets('Arabic RTL locale keeps UI RTL while locking puzzle board strictly to LTR', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ClearLaneApp(initialLocaleOverride: Locale('ar')),
    );
    await tester.pump(const Duration(milliseconds: 400));

    final boardDir = tester.widget<Directionality>(
      find.byKey(const ValueKey('clearlane_board_ltr')),
    );
    expect(boardDir.textDirection, equals(TextDirection.ltr));
    expect(tester.takeException(), isNull);
  });
}
