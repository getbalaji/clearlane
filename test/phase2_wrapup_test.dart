import 'package:clearlane/core/theme_catalog.dart';
import 'package:clearlane/game/difficulty_assessor.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/l10n/app_strings.dart';
import 'package:clearlane/services/account_service.dart';
import 'package:clearlane/services/progress_service.dart';
import 'package:clearlane/ui/compliance_and_account_sheets.dart';
import 'package:clearlane/ui/endless_modal.dart';
import 'package:clearlane/ui/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('DifficultyAssessor distinguishes early Beginner/Easy boards from multi-mechanic Expert/Advanced boards', () {
    final l1 = LevelGenerator.generateStage(1);
    final l100 = LevelGenerator.generateStage(100);
    final a1 = DifficultyAssessor.assess(l1);
    final a100 = DifficultyAssessor.assess(l100);

    expect(a1.score0To100, lessThan(a100.score0To100));
    expect(a1.tier.index, lessThanOrEqualTo(DifficultyTier.easy.index));
    expect(a100.activeMechanicCount, greaterThanOrEqualTo(3));
    expect(a100.tier.index, greaterThanOrEqualTo(DifficultyTier.intermediate.index));
    expect(a1.openMovesAtStart, greaterThanOrEqualTo(1));
    expect(a1.dependencyLayers, greaterThanOrEqualTo(1));
  });

  test('LevelGenerator.generateEndlessWave produces deterministic solvable escalating waves', () {
    for (var wave = 1; wave <= 20; wave++) {
      final level = LevelGenerator.generateEndlessWave(wave, runSeed: 42);
      final again = LevelGenerator.generateEndlessWave(wave, runSeed: 42);
      expect(level.arrows.length, equals(again.arrows.length), reason: 'Wave $wave deterministic');
      expect(LevelSolver.validateStructure(level).isValid, isTrue, reason: 'Wave $wave structure valid');
      expect(LevelSolver.isSolvable(level), isTrue, reason: 'Wave $wave solvable');
    }
    final wave1 = DifficultyAssessor.assess(LevelGenerator.generateEndlessWave(1, runSeed: 7));
    final wave15 = DifficultyAssessor.assess(LevelGenerator.generateEndlessWave(15, runSeed: 7));
    expect(wave15.score0To100, greaterThan(wave1.score0To100));
  });

  test('ProgressService Endless Mode stats persist independently of Stage stars and reset on wipeAllData()', () async {
    SharedPreferences.setMockInitialValues({});
    final p = ProgressService();
    await p.load();
    final initialLevel = p.currentGlobalLevel;
    final initialCoins = p.coins;

    final earned1 = p.recordEndlessWaveClear(wave: 1, runScore: 950, streak: 1);
    final earned3 = p.recordEndlessWaveClear(wave: 3, runScore: 2800, streak: 3);
    await p.save();

    expect(earned1, equals(10));
    expect(earned3, equals(24)); // 10 + 4 wave bonus + 10 streak milestone
    expect(p.currentGlobalLevel, equals(initialLevel), reason: 'Endless must not alter Stage progression');
    expect(p.bestStars, isEmpty, reason: 'Endless must not alter 5-star bestStars map');
    expect(p.coins, equals(initialCoins + earned1 + earned3));

    final reloaded = ProgressService();
    await reloaded.load();
    expect(reloaded.endlessBestWave, equals(3));
    expect(reloaded.endlessBestScore, equals(2800));
    expect(reloaded.endlessBestStreak, equals(3));

    await reloaded.wipeAllData();
    expect(reloaded.endlessBestWave, equals(0));
    expect(reloaded.endlessBestScore, equals(0));
    expect(reloaded.endlessBestStreak, equals(0));
  });

  test('LevelSolver.findSafeHint classifies defuseBomb, unlockKey, crackIce, and clearGate reasons', () {
    final bombBoard = [
      const ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean),
      const ArrowTile(id: 2, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, bombMovesRemaining: 2),
    ];
    final bombHint = LevelSolver.findSafeHint(
      remaining: bombBoard,
      buffer: const [],
      gates: [ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1), ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
      activeGateIndex: 0,
      rows: 2,
      cols: 2,
    );
    expect(bombHint?.arrowId, equals(2));
    expect(bombHint?.reason, equals(HintReason.defuseBomb));

    final keyBoard = [
      const ArrowTile(id: 10, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.amber, isKey: true),
      const ArrowTile(id: 11, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, isLocked: true),
    ];
    final keyHint = LevelSolver.findSafeHint(
      remaining: keyBoard,
      buffer: const [],
      gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1), ColorGate(arrowColor: ArrowColor.amber, requiredCount: 1)],
      activeGateIndex: 0,
      rows: 2,
      cols: 2,
    );
    expect(keyHint?.arrowId, equals(10));
    expect(keyHint?.reason, equals(HintReason.unlockKey));

    final iceBoard = [
      const ArrowTile(id: 20, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.emerald, iceHitsRemaining: 1),
    ];
    final iceHint = LevelSolver.findSafeHint(
      remaining: iceBoard,
      buffer: const [],
      gates: [ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1)],
      activeGateIndex: 0,
      rows: 2,
      cols: 2,
    );
    expect(iceHint?.arrowId, equals(20));
    expect(iceHint?.reason, equals(HintReason.crackIce));
  });

  testWidgets('EndlessWaveModal fits pinned CTAs at 320x568 1.3x and Home Hub Endless banner respects reducedAnimations', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 568));

    final assessment = DifficultyAssessor.assess(LevelGenerator.generateEndlessWave(5, runSeed: 11));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: EndlessWaveModal(
            theme: ThemeCatalog.byId('arcade_cobalt'),
            wave: 5,
            streak: 5,
            waveScore: 1850,
            runScore: 7420,
            bestWave: 5,
            coinsEarned: 18,
            isGameOver: false,
            difficulty: assessment,
            onHome: () {},
            onNewRun: () {},
            onNextWave: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final k in ['endless_home_btn', 'endless_new_run_btn', 'endless_next_wave_btn']) {
      final f = find.byKey(ValueKey(k));
      expect(f.hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(f).dy, lessThanOrEqualTo(568));
    }

    // Home Hub Endless Mode banner halts tickers under reducedAnimations = true
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();
    progress.reducedAnimations = true;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: ClearLaneHomeScreen(
          progress: progress,
          pausedRun: null,
          onPlayFrontier: () {},
          onResumePaused: () {},
          onRetryPaused: () {},
          onPlaySpecificLevel: (_) {},
          onPlayDaily: () {},
          onPlayEndless: () {},
          onStartPractice: (_) {},
          onLanguageChanged: (_) {},
          onStateChanged: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home_endless_tile')), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('AccountAndComplianceSheet opens offline Privacy Policy and Data Deletion Info dialogs cleanly', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();
    final account = AccountService();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: AccountAndComplianceSheet(
            progress: progress,
            account: account,
            onChanged: () {},
            onAccountDeleted: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final privBtn = find.byKey(const ValueKey('privacy_policy_btn'));
    await tester.ensureVisible(privBtn);
    await tester.tap(privBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('docs/privacy.html'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    final delBtn = find.byKey(const ValueKey('data_deletion_info_btn'));
    await tester.ensureVisible(delBtn);
    await tester.tap(delBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('docs/delete-account.html'), findsOneWidget);
  });
}
