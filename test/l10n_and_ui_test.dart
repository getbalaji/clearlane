import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clearlane/core/theme_catalog.dart';
import 'package:clearlane/game/clearlane_game.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/game/stage_blueprint.dart';
import 'package:clearlane/game/training_levels.dart';
import 'package:clearlane/l10n/app_strings.dart';
import 'package:clearlane/main.dart';
import 'package:clearlane/services/account_service.dart';
import 'package:clearlane/services/progress_service.dart';
import 'package:clearlane/services/sound_service.dart';
import 'package:clearlane/ui/compliance_and_account_sheets.dart';
import 'package:clearlane/services/share_card_service.dart';
import 'package:clearlane/ui/free_coins_sheet.dart';
import 'package:clearlane/ui/home_screen.dart';
import 'package:clearlane/ui/liquid_lanes_opening.dart';
import 'package:clearlane/ui/live_move_strip.dart';
import 'package:clearlane/ui/lucky_arrow_lanes.dart';
import 'package:clearlane/ui/modals.dart';
import 'package:clearlane/ui/win_modal.dart';

void main() {
  setUpAll(() {
    SoundService.disableForTests = true;
  });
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

    // Switch to Ad-Free Stage Pool to verify Stage-5 3-retry Stage Pool & zero carryover
    progress.setPlayerTier(PlayerTier.adFree);
    progress.retryPoolStage = 1;
    progress.retryPoolRemaining = 5;
    progress.syncRetryPoolForStage(1);
    expect(progress.retryPoolRemaining, equals(5));
    expect(progress.consumeFreeRetryForStage(1), isTrue);
    expect(progress.retryPoolRemaining, equals(4));

    // Unused 4 retries expire on entering Stage 2 (Ad-Free: 5+1=6, never 4+5=9!)
    progress.syncRetryPoolForStage(2);
    expect(progress.retryPoolRemaining, equals(6));

    // Advancing to Stage 5 resets strictly to 3+1=4 (zero carryover)
    progress.syncRetryPoolForStage(5);
    expect(progress.retryPoolRemaining, equals(4));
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
      const ClearLaneApp(initialLocaleOverride: Locale('ar'), startOnBoard: true),
    );
    await tester.pump(const Duration(milliseconds: 400));

    final boardDir = tester.widget<Directionality>(
      find.byKey(const ValueKey('clearlane_board_ltr')),
    );
    expect(boardDir.textDirection, equals(TextDirection.ltr));
    expect(tester.takeException(), isNull);
  });

  test('Stage training puzzles (Stages 1-14) are 100% solvable and every guided step is unblocked', () {
    for (var stage = 1; stage <= 14; stage++) {
      final tr = TrainingLevels.forStage(stage);
      final lvl = tr.level;
      expect(LevelSolver.isSolvable(lvl), isTrue,
          reason: 'Stage $stage training must be solvable');

      final alive = {for (final a in lvl.arrows) a.id: a};
      final tunnels = lvl.tunnels.map((t) => t.clone()).toList();
      final occupied = List.generate(
        lvl.rows,
        (_) => List<bool>.filled(lvl.cols, false),
      );
      for (final s in lvl.stones) {
        occupied[s.row][s.col] = true;
      }
      for (final t in tunnels) {
        occupied[t.row][t.col] = true;
      }
      for (final a in lvl.arrows) {
        for (final cell in a.occupiedCells) {
          occupied[cell.$1][cell.$2] = true;
        }
      }
      final filled = List<int>.filled(lvl.gates.length, 0);
      final buf = <ArrowColor>[];

      for (final step in tr.guidedSteps) {
        final arrow = alive[step.arrowId];
        expect(arrow, isNotNull, reason: 'Stage $stage missing guided arrow ${step.arrowId}');
        final move = arrow!.linkGroupId == null
            ? [arrow]
            : alive.values.where((a) => a.linkGroupId == arrow.linkGroupId).toList();
        for (final m in move) {
          expect(
            LevelSolver.isArrowUnblocked(
              m,
              lvl.rows,
              lvl.cols,
              occupied,
              portals: lvl.portals,
            ),
            isTrue,
            reason: 'Stage $stage guided arrow ${m.id} must be unblocked when prompted',
          );
        }
        final unlockedKey = move.any((m) => m.isKey);
        for (final m in move) {
          for (final cell in m.occupiedCells) {
            occupied[cell.$1][cell.$2] = false;
          }
          alive.remove(m.id);
        }
        for (var ti = 0; ti < tunnels.length; ti++) {
          final tu = tunnels[ti];
          if (tu.queue.isEmpty) continue;
          final sr = tu.spawnRow;
          final sc = tu.spawnCol;
          if (sr >= 0 && sr < lvl.rows && sc >= 0 && sc < lvl.cols && !occupied[sr][sc]) {
            final next = tu.queue.first.copyWith(row: sr, col: sc, direction: tu.exitDirection);
            tunnels[ti] = tu.copyWith(queue: tu.queue.sublist(1));
            alive[next.id] = next;
            occupied[sr][sc] = true;
          }
        }
        if (unlockedKey) {
          for (final id in alive.keys.toList()) {
            if (alive[id]!.isLocked) {
              alive[id] = alive[id]!.copyWith(isLocked: false);
            }
          }
        }
        final prevDone = [
          for (var i = 0; i < lvl.gates.length; i++)
            if (filled[i] >= lvl.gates[i].requiredCount) i,
        ].length;
        for (final m in move) {
          final open = LevelSolver.activeGateIndicesFor(lvl.gates, filled, lvl.dualGateMode);
          final gi = open.cast<int?>().firstWhere(
                (idx) => lvl.gates[idx!].arrowColor == m.arrowColor,
                orElse: () => null,
              );
          if (gi != null) {
            filled[gi]++;
          } else {
            buf.add(m.arrowColor);
          }
        }
        var drained = true;
        while (drained) {
          drained = false;
          final open = LevelSolver.activeGateIndicesFor(lvl.gates, filled, lvl.dualGateMode);
          for (final gi in open) {
            final pos = buf.indexOf(lvl.gates[gi].arrowColor);
            if (pos != -1) {
              buf.removeAt(pos);
              filled[gi]++;
              drained = true;
              break;
            }
          }
        }
        final afterDone = [
          for (var i = 0; i < lvl.gates.length; i++)
            if (filled[i] >= lvl.gates[i].requiredCount) i,
        ].length;
        final rotSteps = (afterDone - prevDone) % 4;
        if (rotSteps > 0) {
          for (final id in alive.keys.toList()) {
            final t = alive[id]!;
            if (t.isTurntable) {
              var d = t.direction;
              for (var k = 0; k < rotSteps; k++) {
                d = d.rotatedClockwise;
              }
              alive[id] = t.copyWith(direction: d);
            }
          }
        }
      }
    }
  });

  testWidgets('MoveLegendDialog renders with zero overflow across all 24 locales at 320x568 and 1.3x text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeCatalog.all.first;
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
          home: Scaffold(body: MoveLegendDialog(theme: theme)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'Overflow in MoveLegendDialog for locale $locale');
    }
  });

  test('ClearLaneGame inputLocked flag prevents ghost arrow removals after jam/win', () {
    final lvl = LevelGenerator.generateStage(1);
    var cleared = 0;
    final game = ClearLaneGame(
      level: lvl,
      theme: ThemeCatalog.all.first,
      onArrowCleared: (_) => cleared++,
      onArrowBlocked: () {},
    );
    game.setInputLocked(true);
    expect(game.inputLocked, isTrue);
    expect(cleared, equals(0));
    game.setInputLocked(false);
    expect(game.inputLocked, isFalse);
  });

  testWidgets('Home Hub renders cleanly across all 24 locales at 320x568 and 1.3x text scale', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
          home: ClearLaneHomeScreen(
            progress: progress,
            pausedRun: null,
            onPlayFrontier: () {},
            onResumePaused: () {},
            onPlaySpecificLevel: (_) {},
            onRetryPaused: () {},
            onPlayDaily: () {},
            onStartPractice: (_) {},
            onLanguageChanged: (_) {},
            onStateChanged: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull,
          reason: 'Overflow in ClearLaneHomeScreen for locale $locale');
    }
  });

  testWidgets('Home -> Play -> Home navigation never produces a blank screen', (tester) async {
    SharedPreferences.setMockInitialValues({
      'completed_training_stages': ['1'],
      'legal_age_gate_done': true,
    });
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ClearLaneApp(skipOpening: true));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('home_play_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home_play_btn')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('clearlane_board_ltr')), findsOneWidget);

    // Tapping Home HUD button opens Pause dialog -> tapping Home returns to Home Hub
    await tester.tap(find.byKey(const ValueKey('hud_home_btn')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('pause_home_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pause_home_btn')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('home_play_btn')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Stage replay loophole is closed: revisiting older Stages never refills retries', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    // Free tier: 5 retries / 24h; advancing frontier to Stage 3 (L21) stays monotonic
    progress.currentGlobalLevel = 21;
    progress.bestStars[3] = 4;
    progress.syncRetryPoolForStage(3);
    expect(progress.retryPoolStage, equals(3));
    expect(progress.retryPoolRemaining, equals(5));

    // Level 3 (previously cleared) & Level 20 (< frontier) are replays; Level 21 is free frontier
    expect(progress.isReplayLevel(3), isTrue);
    expect(progress.isReplayLevel(20), isTrue);
    expect(progress.isReplayLevel(21), isFalse);

    // Exhaust retries on Stage 3
    for (var i = 0; i < 5; i++) {
      expect(progress.consumeFreeRetryForStage(3), isTrue);
    }
    expect(progress.retryPoolRemaining, equals(0));
    expect(progress.consumeFreeRetryForStage(3), isFalse);

    // Loophole check: opening Stage 1 MUST NOT reset retry pool back to 5!
    progress.syncRetryPoolForStage(1);
    expect(progress.retryPoolStage, equals(3));
    expect(progress.retryPoolRemaining, equals(0));
    expect(progress.consumeFreeRetryForStage(1), isFalse);
  });

  test('Free Coins Hub mechanics: 7-day check-in, lucky spin, 5/day ad cap, gift box, quests, weekly share', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();
    final startCoins = progress.coins;

    // Option A ("Sweet Spot") — 7-day check-in Day 1 (+15) + 2x ad (+15)
    expect(progress.canClaimDailyCheckIn, isTrue);
    final d1 = progress.claimDailyCheckIn();
    expect(d1?.coins, equals(15));
    expect(progress.canClaimDailyCheckIn, isFalse);
    expect(progress.doubleTodayCheckInViaAd(), equals(15));
    expect(progress.canDoubleTodayCheckIn, isFalse);

    // Lucky Arrow Lanes (free + Golden 2x ad launch doubles coins only)
    expect(progress.canUseFreeSpin, isTrue);
    final freeWin = progress.applySpinReward(0, isAdSpin: false); // +10
    expect(freeWin.coins, equals(10));
    expect(progress.canUseFreeSpin, isFalse);
    expect(progress.canUseAdSpin, isTrue);
    final adWin = progress.applySpinReward(3, isAdSpin: true); // +15 * 2 = +30
    expect(adWin.coins, equals(30));
    expect(progress.canUseAdSpin, isFalse);

    // 5/day video ad cap (+60 each) + 5th video +50 milestone chest = 350
    var adTotal = 0;
    for (var i = 0; i < 5; i++) {
      adTotal += progress.claimRewardedVideoCoins();
    }
    expect(adTotal, equals(5 * 60 + 50));
    expect(progress.canWatchRewardedCoins, isFalse);
    expect(progress.claimRewardedVideoCoins(), equals(0));

    // Gift box (+10) + cooldown kicks in immediately
    expect(progress.canClaimGiftBox, isTrue);
    expect(progress.claimGiftBox(), equals(10));
    expect(progress.canClaimGiftBox, isFalse);

    // Weekly share bonus (+25 once per 7 days)
    expect(progress.recordSocialShareAndMaybeGrantWeeklyBonus(), equals(25));
    expect(progress.recordSocialShareAndMaybeGrantWeeklyBonus(), equals(0));

    expect(progress.coins, equals(startCoins + 15 + 15 + 10 + 30 + 350 + 10 + 25));
  });

  test('Visual Share Poster generator produces valid 1080x1350 PNG bytes', () async {
    final bytes = await ShareCardService.renderSharePosterPng(
      theme: ThemeCatalog.all.first,
      headline: 'STAGE 2 • 5/10',
      statLine: 'YOU 20 / GOAL 21 • 00:34',
      subtitle: 'Score 2950 • Spatial Planning',
      badgeLine: 'BEAT MY SCORE ON GOOGLE PLAY',
      stars: 5,
      isGenius: true,
    );
    expect(bytes.length, greaterThan(5000));
    // Verify PNG magic signature: 0x89 P N G
    expect(bytes.sublist(0, 4), equals([137, 80, 78, 71]));
  });

  testWidgets('FreeCoinsSheet renders cleanly across all 24 locales at 320x568 and 1.3x text scale', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
            body: FreeCoinsSheet(
              progress: progress,
              onChanged: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull,
          reason: 'Overflow in FreeCoinsSheet for locale $locale');
    }
  });

  test('Fair Free vs Paid tiers: Free 5/24h, VIP Unlimited Star-Chase + 3 Skip-Ad Tickets + 30% Theme Discount', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    // Free starts with 5 retries/24h and 0 skip-ad tickets
    expect(progress.playerTier, equals(PlayerTier.free));
    expect(progress.retryPoolRemaining, equals(5));
    expect(progress.skipAdTicketsLeft, equals(0));
    expect(progress.dailyFreeSpinLimit, equals(1));

    // Upgrade to VIP Pass
    progress.currentGlobalLevel = 15;
    progress.bestStars[3] = 4;
    progress.setPlayerTier(PlayerTier.vip);
    expect(progress.isVip, isTrue);
    expect(progress.hasUnlimitedReplayFor(3), isTrue);
    expect(progress.hasUnlimitedReplayFor(15), isFalse); // Frontier is not a replay
    expect(progress.skipAdTicketsLeft, equals(3));
    expect(progress.consumeSkipAdTicket(), isTrue);
    expect(progress.skipAdTicketsLeft, equals(2));
    expect(progress.dailyFreeSpinLimit, equals(2));

    // VIP unlocks Obsidian Gold & gives 30% discount on coin themes (600 -> 420)
    final obsidian = ThemeCatalog.byId('obsidian_gold');
    final pastel = ThemeCatalog.byId('pastel_horizon');
    expect(progress.isThemeUnlocked(obsidian), isTrue);
    expect(progress.effectiveThemeCost(pastel), equals(420));
  });

  test('Global & India DPDP Minor Privacy Mode blocks personalized ads & external login, and wipeAllData resets cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    final account = AccountService();
    await progress.load();
    await account.load();

    // Minor (<18) selected on neutral age gate
    progress.setAgeGateResult(isMinor: true);
    expect(progress.ageGateCompleted, isTrue);
    expect(progress.isMinorUser, isTrue);

    // Attempting to enable personalized ads or link Google account is strictly blocked
    progress.setPersonalizedAdsConsent(true);
    expect(progress.personalizedAdsConsent, isFalse);
    final linked = await account.signInWithProvider(
      target: AuthProviderType.google,
      isMinorUser: progress.isMinorUser,
    );
    expect(linked, isFalse);
    expect(account.isSignedIn, isFalse);

    // Adult (18+) can link Google account & delete all data cleanly
    progress.setAgeGateResult(isMinor: false);
    final adultLinked = await account.signInWithProvider(
      target: AuthProviderType.google,
      isMinorUser: progress.isMinorUser,
      userEmail: 'tester@gmail.com',
    );
    expect(adultLinked, isTrue);
    expect(account.isSignedIn, isTrue);

    progress.addCoins(500);
    await account.signOutToGuest();
    await progress.wipeAllData();
    expect(progress.coins, equals(EconomyConfig.initialCoins));
    expect(progress.ageGateCompleted, isFalse);
    expect(account.isSignedIn, isFalse);
  });

  testWidgets('NeutralAgeGateDialog & AccountAndComplianceSheet render cleanly across all 24 locales at 320x568 and 1.3x', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    final account = AccountService();
    await progress.load();
    await account.load();

    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeCatalog.all.first;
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
            body: NeutralAgeGateDialog(
              theme: theme,
              onSelectedIsMinor: (_) {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull,
          reason: 'Overflow in NeutralAgeGateDialog for $locale');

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
            body: AccountAndComplianceSheet(
              progress: progress,
              account: account,
              onChanged: () {},
              onAccountDeleted: () async {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull,
          reason: 'Overflow in AccountAndComplianceSheet for $locale');
    }
  });

  test('Liquid Lanes daily cadence: 3.8s on first launch each day, 1.4s thereafter, resets next day', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    final day1Morning = DateTime(2026, 12, 23, 8, 30);
    final day1Noon = DateTime(2026, 12, 23, 13, 15);
    final day1Night = DateTime(2026, 12, 23, 23, 55);
    final day2Morning = DateTime(2026, 12, 24, 0, 5);
    final day2Afternoon = DateTime(2026, 12, 24, 15, 0);

    // Day 1: 1st cold launch -> Full 3.8s; 2nd & 3rd -> Short 1.4s
    expect(progress.consumeFullOpeningForToday(day1Morning), isTrue);
    expect(progress.consumeFullOpeningForToday(day1Noon), isFalse);
    expect(progress.consumeFullOpeningForToday(day1Night), isFalse);

    // Day 2 (after local midnight): resets cleanly to Full 3.8s, then Short 1.4s again!
    expect(progress.consumeFullOpeningForToday(day2Morning), isTrue);
    expect(progress.consumeFullOpeningForToday(day2Afternoon), isFalse);
  });

  testWidgets('LiquidLanesOpening plays Full 3.8s, Short 1.4s, and supports tap-to-skip with zero errors', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeCatalog.all.first;

    // 1. Short 1.4s sequence completes automatically
    var completedShort = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidLanesOpening(
            key: const ValueKey('test_short_opening'),
            theme: theme,
            isFullDaily: false,
            onComplete: () => completedShort = true,
          ),
        ),
      ),
    );
    // First pump initializes the AnimationController ticker at t = 0
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(completedShort, isFalse);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(completedShort, isTrue);
    expect(tester.takeException(), isNull);

    // 2. Full 3.8s sequence skips cleanly on tap after 350ms
    var completedFull = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidLanesOpening(
            key: const ValueKey('test_full_opening'),
            theme: theme,
            isFullDaily: true,
            onComplete: () => completedFull = true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(completedFull, isFalse);
    await tester.tap(find.byKey(const ValueKey('liquid_lanes_opening')));
    await tester.pump();
    expect(completedFull, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LuckyArrowLanes renders 4 equal zero-bias gates, launches picked lane, and discloses 12.5% odds', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SpinReward? won;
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
          body: LuckyArrowLanes(
            theme: ThemeCatalog.all.first,
            canFreeLaunch: true,
            canAdLaunch: true,
            isVip: false,
            onClaimSlice: (idx, {required bool isAdSpin}) =>
                progress.applySpinReward(idx, isAdSpin: isAdSpin),
            onRewardWon: (r, _) => won = r,
          ),
        ),
      ),
    );
    await tester.pump();
    // Confirm all 4 equal gates exist with zero errors
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('lucky_gate_$i')), findsOneWidget);
    }
    // Tap Lane 2 directly — arrow materializes there & completes cleanly
    await tester.tap(find.byKey(const ValueKey('lucky_gate_2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 300));
    expect(won, isNotNull);
    expect(progress.canUseFreeSpin, isFalse);

    // Open Odds & Fairness sheet and confirm 12.5% disclosure appears
    await tester.tap(find.byKey(const ValueKey('lucky_odds_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('12.5%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ClearLaneCoinIcon and RollingCoinPill respect disableAnimations cleanly', (tester) async {
    final theme = ThemeCatalog.all.first;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Row(
              children: [
                const ClearLaneCoinIcon(size: 28, spin: true),
                RollingCoinPill(coins: 1250, theme: theme, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1250'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('LiveMoveTrackerLogic Model B formulas and Stage 3+ Blind Start rules match locked spec', () {
    // 1. Model B formulas: N=20, active=14 -> cleared=6, parks=1, bumps=1, undos=1
    // liveYou = 6+1+1+1 = 9; projectedEffort = 20+1+1+1 = 23; GOAL=24 -> delta = -1 (Genius pace!)
    final geniusPace = LiveMoveTrackerLogic.computeMetrics(
      totalArrows: 20,
      activeArrows: 14,
      bufferParks: 1,
      blockedTaps: 1,
      undosUsed: 1,
      goal: 24,
    );
    expect(geniusPace.liveYou, equals(9));
    expect(geniusPace.projectedEffort, equals(23));
    expect(geniusPace.liveDelta, equals(-1));

    // Exact goal pace (delta == 0) & over-goal pace (delta > 0)
    final goalPace = LiveMoveTrackerLogic.computeMetrics(
      totalArrows: 20,
      activeArrows: 20,
      bufferParks: 0,
      blockedTaps: 0,
      undosUsed: 0,
      goal: 20,
    );
    expect(goalPace.liveYou, equals(0));
    expect(goalPace.liveDelta, equals(0));

    final overPace = LiveMoveTrackerLogic.computeMetrics(
      totalArrows: 20,
      activeArrows: 10,
      bufferParks: 3,
      blockedTaps: 2,
      undosUsed: 0,
      goal: 22,
    );
    expect(overPace.liveYou, equals(15));
    expect(overPace.liveDelta, equals(3));

    // 2. Stage 3+ Blind Start rules:
    // Stages 1-2 always open (even L5/L9)
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: false,
        isTraining: false,
        address: StageBlueprint.forGlobalLevel(15), // Stage 2 L5
        bestStars: const {},
      ),
      isFalse,
    );
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: false,
        isTraining: false,
        address: StageBlueprint.forGlobalLevel(19), // Stage 2 L9
        bestStars: const {},
      ),
      isFalse,
    );

    // Stage 3+ L1-4, L6-8, L10 Boss always open
    for (final lv in [21, 22, 23, 24, 26, 27, 28, 30]) {
      expect(
        LiveMoveTrackerLogic.shouldUseBlindStart(
          isDaily: false,
          isTraining: false,
          address: StageBlueprint.forGlobalLevel(lv),
          bestStars: const {},
        ),
        isFalse,
        reason: 'Level $lv should be always open',
      );
    }

    // Stage 3+ uncleared L5 (L25) and L9 (L29) -> Blind Start active!
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: false,
        isTraining: false,
        address: StageBlueprint.forGlobalLevel(25),
        bestStars: const {},
      ),
      isTrue,
    );
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: false,
        isTraining: false,
        address: StageBlueprint.forGlobalLevel(29),
        bestStars: const {},
      ),
      isTrue,
    );

    // Cleared replay of Stage 3+ L5/L9 -> Open from frame 1!
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: false,
        isTraining: false,
        address: StageBlueprint.forGlobalLevel(25),
        bestStars: const {25: 4},
      ),
      isFalse,
    );

    // Daily & Training -> always open
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: true,
        isTraining: false,
        address: StageBlueprint.forGlobalLevel(25),
        bestStars: const {},
      ),
      isFalse,
    );
    expect(
      LiveMoveTrackerLogic.shouldUseBlindStart(
        isDaily: false,
        isTraining: true,
        address: StageBlueprint.forGlobalLevel(25),
        bestStars: const {},
      ),
      isFalse,
    );
  });

  testWidgets('LiveMoveTrackerStrip (open & Blind Start) & BlindStartInfoDialog render with zero overflow across all 24 locales at 320x568 and 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeCatalog.all.first;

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
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Column(
              children: [
                LiveMoveTrackerStrip(
                  theme: theme,
                  goal: 24,
                  liveYou: 12,
                  liveDelta: -2,
                  isSealed: false,
                  isVip: false,
                  onOpenTap: () {},
                  onSealedTap: () {},
                ),
                LiveMoveTrackerStrip(
                  theme: theme,
                  goal: 24,
                  liveYou: 0,
                  liveDelta: 0,
                  isSealed: true,
                  isVip: false,
                  onOpenTap: () {},
                  onSealedTap: () {},
                ),
                LiveMoveTrackerStrip(
                  theme: theme,
                  goal: 24,
                  liveYou: 0,
                  liveDelta: 3,
                  isSealed: true,
                  isVip: true,
                  onOpenTap: () {},
                  onSealedTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'Overflow in LiveMoveTrackerStrip for locale $locale');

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
          home: Scaffold(body: BlindStartInfoDialog(theme: theme)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'Overflow in BlindStartInfoDialog for locale $locale');
    }
  });

  testWidgets('Stage 3 L5 Blind Start: sealed for uncleared Free, VIP Pre-Scan peeks cleanly, cleared replay opens immediately', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. Uncleared Stage 3 L5 (globalLevel = 25), Free tier -> sealed cover; tapping opens BlindStartInfoDialog
    SharedPreferences.setMockInitialValues({
      'stage_number': 25,
      'completed_training_stages': ['1', '2', '3'],
      'legal_age_gate_done': true,
      'player_tier': 'free',
    });
    await tester.pumpWidget(
      const ClearLaneApp(
        startOnBoard: true,
        skipOpening: true,
        initialGlobalLevel: 25,
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('blind_start_cover')), findsOneWidget);
    expect(find.byKey(const ValueKey('live_moves_strip')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('blind_start_cover')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(BlindStartInfoDialog), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. Uncleared Stage 3 L5 (globalLevel = 25), VIP tier -> tapping cover reveals live strip (VIP Pre-Scan!)
    SharedPreferences.setMockInitialValues({
      'stage_number': 25,
      'completed_training_stages': ['1', '2', '3'],
      'legal_age_gate_done': true,
      'player_tier': 'vip',
    });
    await tester.pumpWidget(
      const ClearLaneApp(
        key: ValueKey('vip_blind_start_app'),
        startOnBoard: true,
        skipOpening: true,
        initialGlobalLevel: 25,
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('blind_start_cover')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('blind_start_cover')));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byKey(const ValueKey('live_moves_strip')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 3. Cleared replay of Stage 3 L5 (`best_stars_map` has 25 -> 4★) -> Open immediately from frame 1!
    SharedPreferences.setMockInitialValues({
      'stage_number': 26,
      'best_stars_map': '{"25":4}',
      'completed_training_stages': ['1', '2', '3'],
      'legal_age_gate_done': true,
      'player_tier': 'free',
    });
    await tester.pumpWidget(
      const ClearLaneApp(
        key: ValueKey('cleared_replay_app'),
        startOnBoard: true,
        skipOpening: true,
        initialGlobalLevel: 25,
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('live_moves_strip')), findsOneWidget);
    expect(find.byKey(const ValueKey('blind_start_cover')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Build 8: Unified LiveMoveTrackerStrip sits below the board cleanly', (tester) async {
    SharedPreferences.setMockInitialValues({
      'stage_number': 12,
      'completed_training_stages': ['1', '2'],
      'legal_age_gate_done': true,
    });
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ClearLaneApp(
        startOnBoard: true,
        skipOpening: true,
        initialGlobalLevel: 12,
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    final boardRect = tester.getRect(find.byKey(const ValueKey('clearlane_board_ltr')));
    final stripRect = tester.getRect(find.byKey(const ValueKey('live_moves_strip')));
    expect(stripRect.top, greaterThanOrEqualTo(boardRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Build 8: Foreground golden watermarks appear on GENIUS & 5-Star Win Modals, Stage Selector tiles, and Scoreboard rows at 320x568 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = ThemeCatalog.all.first;
    final address = StageBlueprint.forGlobalLevel(29, arrowCount: 28);
    const par = ParEstimate(parEffort: 32, parParks: 4);
    const settlement = WinSettlement(
      baseCoinsEarned: 58,
      starBonusEarned: 45,
      geniusBonusEarned: 20,
      stageChestCoinsEarned: 0,
      stageChestBoostersEarned: 0,
      previousBestStars: 0,
      newStars: 5,
      isNewGenius: true,
      isFirstClear: true,
    );

    Widget wrapWin({
      required int stars,
      required int bufferParks,
      required bool disableAnimations,
    }) {
      return MaterialApp(
        locale: const Locale('en'),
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
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: WinAchievementModal(
            theme: theme,
            address: address,
            isDaily: false,
            dailyLabel: null,
            telemetry: RunTelemetry(
              arrowCount: 28,
              bufferParks: bufferParks,
              blockedTaps: 0,
              undosUsed: 0,
              maxCombo: 9,
              maxDrainChain: 2,
              peakBufferCount: 2,
              elapsedSeconds: 38,
            ),
            par: par,
            stars: stars,
            score: 3180,
            skillHighlight: SkillHighlightType.spatialPlanning,
            settlement: settlement,
            personalTopRuns: const [],
            benchmarks: StageBlueprint.targetBenchmarks(
              arrowCount: 28,
              parEffort: 32,
            ),
            stageRetriesRemaining: 5,
            dailyShareText: null,
            onDoubleBaseAd: () {},
            onRetry: () {},
            onNext: () {},
          ),
        ),
      );
    }

    // 1. GENIUS clear (28+1 = 29 < 32) -> Royal Crown foreground watermark
    await tester.pumpWidget(wrapWin(stars: 5, bufferParks: 1, disableAnimations: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('win_watermark_genius')), findsOneWidget);
    expect(find.byKey(const ValueKey('win_watermark_5star')), findsNothing);
    expect(tester.takeException(), isNull);

    // 2. Non-Genius 5★ clear (28+4 = 32 == 32) -> Radiant 5-Point Star Crest (with reduced motion)
    await tester.pumpWidget(wrapWin(stars: 5, bufferParks: 4, disableAnimations: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('win_watermark_5star')), findsOneWidget);
    expect(find.byKey(const ValueKey('win_watermark_genius')), findsNothing);
    expect(tester.takeException(), isNull);

    // 3. 4★ clear -> Clean card with neither golden prestige watermark
    await tester.pumpWidget(wrapWin(stars: 4, bufferParks: 6, disableAnimations: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('win_watermark_genius')), findsNothing);
    expect(find.byKey(const ValueKey('win_watermark_5star')), findsNothing);
    expect(tester.takeException(), isNull);

    // 4. Older Stages (StageSelectorSheet) & ScoreboardSheet rows
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();
    progress.currentGlobalLevel = 12;
    progress.bestStars = {1: 5, 2: 5, 3: 3};
    progress.geniusLevels = {1};
    progress.personalScores = {
      'lvl_1': const [
        LocalRunRecord(
          score: 3420,
          playerEffort: 12,
          parEffort: 14,
          elapsedSeconds: 24,
          stars: 5,
          isGenius: true,
          timestampMs: 1000,
        ),
      ],
      'lvl_2': const [
        LocalRunRecord(
          score: 2980,
          playerEffort: 14,
          parEffort: 14,
          elapsedSeconds: 31,
          stars: 5,
          isGenius: false,
          timestampMs: 2000,
        ),
      ],
      'lvl_3': const [
        LocalRunRecord(
          score: 2150,
          playerEffort: 18,
          parEffort: 14,
          elapsedSeconds: 45,
          stars: 3,
          isGenius: false,
          timestampMs: 3000,
        ),
      ],
    };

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
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: StageSelectorSheet(
            progress: progress,
            onSelectLevel: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Scroll deterministically until Stage 1 tiles enter the ListView viewport
    if (find.byKey(const ValueKey('stage_tile_wm_1')).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('stage_tile_wm_1')),
        140.0,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('stage_selector_list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stage_tile_wm_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('stage_tile_wm_2')), findsOneWidget);
    expect(find.byKey(const ValueKey('stage_tile_wm_3')), findsNothing);
    expect(tester.takeException(), isNull);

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
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: ScoreboardSheet(progress: progress),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('score_row_wm_lvl_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('score_row_wm_lvl_2')), findsOneWidget);
    expect(find.byKey(const ValueKey('score_row_wm_lvl_3')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('Zero stale Milestone 4 roadmap notes across all 24 locales', () {
    for (final code in AppStrings.supportedCodes) {
      final map = AppStrings.allTranslations[code]!;
      expect(
        map['roadmapNote']!.contains('Milestone 4'),
        isFalse,
        reason: 'Stale Milestone 4 note in locale $code',
      );
    }
  });

  testWidgets('Full Localization Completeness: Settings, Theme Shop, Profile & Vaults render zero English leaks in Tamil & Chinese and zero overflow across all 24 locales at 320x568 1.3x', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. Verify Tamil & Simplified Chinese have ZERO leaked hardcoded English phrases!
    for (final code in ['ta', 'zh_Hans']) {
      final loc = AppStrings.localeFromCode(code)!;

      // SettingsRoadmapSheet
      await tester.pumpWidget(
        MaterialApp(
          locale: loc,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: SettingsRoadmapSheet(
              progress: progress,
              activeStage: 4,
              onLanguageChanged: (_) {},
              onStartPractice: () {},
              onStateChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final leak in [
        'Pure Arrows',
        'Stone Blockers',
        'Mystery ? Arrows',
        'Ice / Frozen Arrows',
        'Key & Lock',
        '2-Tile Long',
        'Countdown Bomb',
        'Dual Exit Gates',
        'Infinite Curated',
      ]) {
        expect(
          find.textContaining(leak),
          findsNothing,
          reason: 'Found untranslated "$leak" in SettingsRoadmapSheet ($code)',
        );
      }
      expect(tester.takeException(), isNull);

      // ThemeShopSheet
      await tester.pumpWidget(
        MaterialApp(
          locale: loc,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: ThemeShopSheet(
              progress: progress,
              onChanged: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      for (final leak in [
        'Jewel Sapphire',
        'Daylight Linen',
        'Starter Pack',
        'Remove Forced Ads',
        'Zero interstitials',
        'Theme Designer Pack',
        'Coin Chest',
      ]) {
        expect(
          find.textContaining(leak),
          findsNothing,
          reason: 'Found untranslated "$leak" in ThemeShopSheet ($code)',
        );
      }
      expect(tester.takeException(), isNull);

      // ProfileVaultsSheet
      await tester.pumpWidget(
        MaterialApp(
          locale: loc,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: ProfileVaultsSheet(
              progress: progress,
              activeStage: 4,
              onLanguageChanged: (_) {},
              onChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final leak in [
        'Daily Free Hint',
        'Speed Sprint Cushion',
        'Free Hint per Stage',
        'Free Retry (Stage',
        'Aurora Prism Discount',
      ]) {
        expect(
          find.textContaining(leak),
          findsNothing,
          reason: 'Found untranslated "$leak" in ProfileVaultsSheet ($code)',
        );
      }
      expect(tester.takeException(), isNull);
    }

    // 2. Full 24-locale overflow sweep at 320x568 and 1.3x for Settings, Theme Shop & Profile Vaults
    for (final locale in AppStrings.supportedLocales) {
      for (final entry in [
        (
          'SettingsRoadmapSheet',
          SettingsRoadmapSheet(
            progress: progress,
            activeStage: 4,
            onLanguageChanged: (_) {},
            onStartPractice: () {},
            onStateChanged: () {},
          ),
        ),
        (
          'ThemeShopSheet',
          ThemeShopSheet(
            progress: progress,
            onChanged: () {},
          ),
        ),
        (
          'ProfileVaultsSheet',
          ProfileVaultsSheet(
            progress: progress,
            activeStage: 4,
            onLanguageChanged: (_) {},
            onChanged: () {},
          ),
        ),
      ]) {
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
            home: Scaffold(body: entry.$2),
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow in ${entry.$1} for locale $locale',
        );
      }
    }
  });

  testWidgets('Light themes (daylight_linen & pastel_horizon) and 1920x1080 FHD landscape render cleanly with zero overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

    for (final themeId in ['daylight_linen', 'pastel_horizon']) {
      progress.selectedThemeId = themeId;
      for (final size in [const Size(320, 568), const Size(1920, 1080)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final t = ThemeCatalog.byId(themeId);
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
              onPlaySpecificLevel: (_) {},
              onRetryPaused: () {},
              onPlayDaily: () {},
              onStartPractice: (_) {},
              onLanguageChanged: (_) {},
              onStateChanged: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Home overflow on $themeId at ${size.width}x${size.height}',
        );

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
              body: Center(
                child: WinAchievementModal(
                  theme: t,
                  address: StageBlueprint.forGlobalLevel(10),
                  isDaily: false,
                  dailyLabel: null,
                  telemetry: const RunTelemetry(
                    arrowCount: 16,
                    bufferParks: 1,
                    blockedTaps: 0,
                    undosUsed: 0,
                    maxCombo: 5,
                    maxDrainChain: 2,
                    peakBufferCount: 1,
                    elapsedSeconds: 30,
                  ),
                  par: const ParEstimate(parEffort: 18, parParks: 2),
                  stars: 5,
                  score: 2100,
                  skillHighlight: SkillHighlightType.spatialPlanning,
                  settlement: const WinSettlement(
                    baseCoinsEarned: 45,
                    starBonusEarned: 25,
                    geniusBonusEarned: 20,
                    stageChestCoinsEarned: 150,
                    stageChestBoostersEarned: 0,
                    previousBestStars: 0,
                    newStars: 5,
                    isNewGenius: true,
                    isFirstClear: true,
                  ),
                  personalTopRuns: const [],
                  benchmarks: StageBlueprint.targetBenchmarks(
                    arrowCount: 16,
                    parEffort: 18,
                    role: LevelRole.boss,
                  ),
                  stageRetriesRemaining: 5,
                  dailyShareText: null,
                  onDoubleBaseAd: () {},
                  onRetry: () {},
                  onNext: () {},
                  onHome: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          tester.takeException(),
          isNull,
          reason: 'WinModal overflow on $themeId at ${size.width}x${size.height}',
        );
      }
    }
  });

  testWidgets('Settings toggles persist Music, Reduced Motion, and Color-Blind Symbols, and WinModal honors disableAnimations', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();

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
          body: SettingsRoadmapSheet(
            progress: progress,
            activeStage: 2,
            onLanguageChanged: (_) {},
            onStartPractice: () {},
            onStateChanged: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(progress.musicEnabled, isTrue);
    expect(progress.reducedAnimations, isFalse);
    expect(progress.colorBlindSymbols, isTrue);

    final musicSwitch = find.byKey(const ValueKey('settings_music_switch'));
    await tester.ensureVisible(musicSwitch);
    await tester.tap(musicSwitch);
    await tester.pump();
    expect(progress.musicEnabled, isFalse);

    final motionSwitch = find.byKey(const ValueKey('settings_reduced_motion_switch'));
    await tester.ensureVisible(motionSwitch);
    await tester.tap(motionSwitch);
    await tester.pump();
    expect(progress.reducedAnimations, isTrue);

    final cbSwitch = find.byKey(const ValueKey('settings_color_blind_switch'));
    await tester.ensureVisible(cbSwitch);
    await tester.tap(cbSwitch);
    await tester.pump();
    expect(progress.colorBlindSymbols, isFalse);

    // WinAchievementModal settles immediately (scale == 1.0) under disableAnimations: true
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
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: WinAchievementModal(
            theme: ThemeCatalog.byId('arcade_cobalt'),
            address: StageBlueprint.forGlobalLevel(1),
            isDaily: false,
            dailyLabel: null,
            telemetry: const RunTelemetry(
              arrowCount: 10,
              bufferParks: 0,
              blockedTaps: 0,
              undosUsed: 0,
              maxCombo: 2,
              maxDrainChain: 0,
              peakBufferCount: 0,
              elapsedSeconds: 18,
            ),
            par: const ParEstimate(parEffort: 10, parParks: 0),
            stars: 5,
            score: 1200,
            skillHighlight: SkillHighlightType.calmControl,
            settlement: const WinSettlement(
              baseCoinsEarned: 20,
              starBonusEarned: 15,
              geniusBonusEarned: 0,
              stageChestCoinsEarned: 0,
              stageChestBoostersEarned: 0,
              previousBestStars: 0,
              newStars: 5,
              isNewGenius: false,
              isFirstClear: true,
            ),
            personalTopRuns: const [],
            benchmarks: StageBlueprint.targetBenchmarks(
              arrowCount: 10,
              parEffort: 10,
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
    await tester.pump();
    final scaleWidget = tester.widget<ScaleTransition>(
      find.descendant(
        of: find.byType(WinAchievementModal),
        matching: find.byType(ScaleTransition),
      ).first,
    );
    expect(scaleWidget.scale.value, equals(1.0));
  });

  testWidgets('ClearLaneApp pauses background music on Home Hub when app leaves foreground and resumes on return', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const ClearLaneApp(
        skipOpening: true,
        initialLocaleOverride: Locale('en'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));

    expect(SoundService.instance.isMusicPausedForLifecycle, isFalse);
    expect(SoundService.instance.shouldPlayMusic, isTrue);

    for (final bgState in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(bgState);
      await tester.pump();
      expect(
        SoundService.instance.isMusicPausedForLifecycle,
        isTrue,
        reason: 'Music must pause when app enters $bgState',
      );
      expect(SoundService.instance.shouldPlayMusic, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(
        SoundService.instance.isMusicPausedForLifecycle,
        isFalse,
        reason: 'Music must resume when app returns to foreground',
      );
    }
  });

  test('SoundService.panForColumn maps board columns symmetrically within stereo bounds', () {
    expect(SoundService.panForColumn(0, 1), equals(0.0));
    expect(SoundService.panForColumn(0, 0), equals(0.0));
    final left = SoundService.panForColumn(0, 6);
    final midLeft = SoundService.panForColumn(2, 6);
    final midRight = SoundService.panForColumn(3, 6);
    final right = SoundService.panForColumn(5, 6);
    expect(left, lessThan(0));
    expect(right, greaterThan(0));
    expect(left, closeTo(-right, 0.0001));
    expect(midLeft, closeTo(-midRight, 0.0001));
    expect(left.abs(), lessThanOrEqualTo(0.68));
    expect(right.abs(), lessThanOrEqualTo(0.68));
  });

  test('ArrowColor palette has 6 unique jewel-cut colors with strong ocean-vs-violet separation', () {
    final colors = ArrowColor.values.map((c) => c.color.toARGB32()).toSet();
    expect(colors.length, equals(ArrowColor.values.length));
    final ocean = ArrowColor.ocean.color;
    final violet = ArrowColor.violet.color;
    final redDelta = (ocean.r - violet.r).abs();
    final blueDelta = (ocean.b - violet.b).abs();
    expect(redDelta + blueDelta, greaterThan(0.55));
  });

  testWidgets('SettingsRoadmapSheet shows all 15 stage rows live with zero Coming Soon badges', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();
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
          body: SettingsRoadmapSheet(
            progress: progress,
            activeStage: 14,
            onLanguageChanged: (_) {},
            onStartPractice: () {},
            onStateChanged: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coming Soon'), findsNothing);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(15));
  });

  test('SoundService music backend serializes cold-launch calls, enforces pauseForLifecycle, and guards dispose', () async {
    final backend = _FakeMusicBackend();
    SoundService.instance.resetForTesting(musicBackend: backend);
    addTearDown(() => SoundService.instance.resetForTesting());

    // Simulate the exact old cold-launch race: syncPreferences() + ensureMusicPlaying() + pause!
    SoundService.instance.syncPreferences(
      sfx: true,
      haptics: true,
      music: true,
      newSfxVolume: 1.0,
      newMusicVolume: 0.42,
    );
    SoundService.instance.ensureMusicPlaying();
    SoundService.instance.pauseForLifecycle();
    // ensureMusicPlaying MUST NEVER override pauseForLifecycle!
    SoundService.instance.ensureMusicPlaying();
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(backend.isPlaying, isFalse, reason: 'Music must stay paused after pauseForLifecycle even if ensureMusicPlaying runs');
    expect(backend.pauseCalls, greaterThanOrEqualTo(1));
    expect(backend.maxConcurrentSyncs, lessThanOrEqualTo(1), reason: 'Stale paused syncs must never run concurrently');

    // Resume explicitly from foreground -> playback allowed again, serialized to 1.
    SoundService.instance.resumeFromLifecycle(fromNative: true);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(backend.isPlaying, isTrue);
    expect(backend.maxConcurrentSyncs, equals(1), reason: 'Music sync calls must be strictly serialized');

    // Rapid background + dispose must stop music permanently and ignore late resumes.
    SoundService.instance.pauseForLifecycle();
    await SoundService.instance.dispose();
    SoundService.instance.resumeFromLifecycle(fromNative: true);
    SoundService.instance.syncPreferences(sfx: true, haptics: true, music: true, newMusicVolume: 0.8);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(backend.disposed, isTrue);
    expect(backend.isPlaying, isFalse);
  });

  testWidgets('WinAchievementModal fits all actions without scrolling at 360x740 and keeps CTAs pinned at 320x568 1.3x', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Widget buildWinModal({required double textScale}) {
      return MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: WinAchievementModal(
            theme: ThemeCatalog.byId('arcade_cobalt'),
            address: StageBlueprint.forGlobalLevel(17),
            isDaily: false,
            dailyLabel: null,
            telemetry: const RunTelemetry(
              arrowCount: 28,
              bufferParks: 1,
              blockedTaps: 0,
              undosUsed: 0,
              maxCombo: 6,
              maxDrainChain: 2,
              peakBufferCount: 1,
              elapsedSeconds: 42,
            ),
            par: const ParEstimate(parEffort: 36, parParks: 4),
            stars: 5,
            score: 3702,
            skillHighlight: SkillHighlightType.spatialPlanning,
            settlement: const WinSettlement(
              baseCoinsEarned: 22,
              starBonusEarned: 30,
              geniusBonusEarned: 20,
              stageChestCoinsEarned: 120,
              stageChestBoostersEarned: 0,
              previousBestStars: 0,
              newStars: 5,
              isNewGenius: true,
              isFirstClear: true,
            ),
            personalTopRuns: const [],
            benchmarks: StageBlueprint.targetBenchmarks(
              arrowCount: 28,
              parEffort: 36,
              role: LevelRole.boss,
            ),
            stageRetriesRemaining: 5,
            dailyShareText: null,
            onDoubleBaseAd: () {},
            onRetry: () {},
            onNext: () {},
            onHome: () {},
          ),
        ),
      );
    }

    // 1. Standard compact phone usable height (360x740): ZERO scroll needed!
    await tester.binding.setSurfaceSize(const Size(360, 740));
    await tester.pumpWidget(buildWinModal(textScale: 1.0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final scrollState = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(WinAchievementModal),
        matching: find.byType(Scrollable),
      ),
    );
    expect(
      scrollState.position.maxScrollExtent,
      equals(0.0),
      reason: 'Worst-case WinAchievementModal must fit cleanly at 360x740 without scrolling',
    );
    for (final finder in [
      find.byKey(const ValueKey('win_home_btn')),
      find.byKey(const ValueKey('win_share_poster_btn')),
      find.byIcon(Icons.refresh_rounded),
      find.byIcon(Icons.arrow_forward_rounded),
    ]) {
      expect(finder.hitTestable(), findsWidgets);
      expect(tester.getBottomRight(finder.first).dy, lessThanOrEqualTo(740));
    }

    // 2. Tiny phone at 1.3x scale (320x568): all footer CTAs remain pinned & hittable!
    await tester.binding.setSurfaceSize(const Size(320, 568));
    await tester.pumpWidget(buildWinModal(textScale: 1.3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final finder in [
      find.byKey(const ValueKey('win_home_btn')),
      find.byKey(const ValueKey('win_share_poster_btn')),
      find.byIcon(Icons.refresh_rounded),
      find.byIcon(Icons.arrow_forward_rounded),
    ]) {
      expect(finder.hitTestable(), findsWidgets);
      expect(tester.getBottomRight(finder.first).dy, lessThanOrEqualTo(568));
    }
  });

  testWidgets('All scrollable bottom sheets keep close button pinned while scrolling at 320x568', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 568));
    SharedPreferences.setMockInitialValues({});
    final progress = ProgressService();
    await progress.load();
    final account = AccountService();

    final sheets = <(String, Widget)>[
      (
        'ProfileVaultsSheet',
        ProfileVaultsSheet(
          progress: progress,
          activeStage: 2,
          onLanguageChanged: (_) {},
          onChanged: () {},
        ),
      ),
      (
        'ScoreboardSheet',
        ScoreboardSheet(progress: progress),
      ),
      (
        'SettingsRoadmapSheet',
        SettingsRoadmapSheet(
          progress: progress,
          activeStage: 2,
          onLanguageChanged: (_) {},
          onStartPractice: () {},
          onStateChanged: () {},
        ),
      ),
      (
        'AccountAndComplianceSheet',
        AccountAndComplianceSheet(
          progress: progress,
          account: account,
          onChanged: () {},
          onAccountDeleted: () async {},
        ),
      ),
    ];

    for (final (name, sheet) in sheets) {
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
            body: FractionallySizedBox(
              heightFactor: 0.85,
              child: sheet,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Overflow in $name');

      final closeBtn = find.byIcon(Icons.close_rounded);
      expect(closeBtn, findsOneWidget, reason: 'Close button missing in $name');
      final beforeDy = tester.getTopLeft(closeBtn).dy;

      final scrollable = find.byType(SingleChildScrollView).first;
      await tester.drag(scrollable, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Scroll overflow in $name');

      final afterDy = tester.getTopLeft(closeBtn).dy;
      expect(
        afterDy,
        equals(beforeDy),
        reason: 'Close button in $name must stay pinned when body scrolls',
      );
    }
  });

  testWidgets('Home Hub renders enlarged animated tiles, 46dp Replay Last, and halts all tickers when reducedAnimations is true', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(412, 915));

    SharedPreferences.setMockInitialValues({
      'current_global_level': 8,
      'coins': 250,
    });
    final progress = ProgressService();
    await progress.load();
    progress.currentGlobalLevel = 8;

    Widget buildHome() {
      return MaterialApp(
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
          onStartPractice: (_) {},
          onReplayOpening: () {},
          onLanguageChanged: (_) {},
          onStateChanged: () {},
        ),
      );
    }

    // 1. Live motion active when reducedAnimations is false
    progress.reducedAnimations = false;
    await tester.pumpWidget(buildHome());
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);

    for (final keyName in [
      'home_daily_tile',
      'home_hub_stages',
      'home_hub_scoreboard',
      'home_hub_vaults',
      'home_hub_themes',
    ]) {
      expect(find.byKey(ValueKey(keyName)), findsOneWidget);
    }

    // Replay Last / Retry secondary button enforces 46dp min height matching Practice
    final replayBtn = find.ancestor(
      of: find.byIcon(Icons.refresh_rounded),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    expect(replayBtn, findsOneWidget);
    expect(tester.getSize(replayBtn).height, greaterThanOrEqualTo(46.0));

    // Verify large 412w tile shows >= 30px icon badge & active idle motion on Stages tile
    final stagesMapIcon = find.descendant(
      of: find.byKey(const ValueKey('home_hub_stages')),
      matching: find.byIcon(Icons.map_rounded),
    ).last;
    final mapIconWidget = tester.widget<Icon>(stagesMapIcon);
    expect(mapIconWidget.size, equals(30.0));
    final y0 = tester.getTopLeft(stagesMapIcon).dy;
    await tester.pump(const Duration(milliseconds: 900));
    final y1 = tester.getTopLeft(stagesMapIcon).dy;
    expect(
      (y1 - y0).abs(),
      greaterThan(0.5),
      reason: 'Stages tile icon should animate gently when reducedAnimations is false',
    );

    // 2. ZERO repeating tickers when in-app reducedAnimations is true
    progress.reducedAnimations = true;
    await tester.pumpWidget(buildHome());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: 'All Home Hub animations must halt when progress.reducedAnimations is true',
    );
  });
}

class _FakeMusicBackend implements MusicBackend {
  bool isPlaying = false;
  bool disposed = false;
  int pauseCalls = 0;
  int activeSyncs = 0;
  int maxConcurrentSyncs = 0;

  @override
  Future<void> sync({required bool shouldPlay, required double volume}) async {
    activeSyncs++;
    if (activeSyncs > maxConcurrentSyncs) maxConcurrentSyncs = activeSyncs;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (!disposed) {
      isPlaying = shouldPlay && volume > 0.01;
    }
    activeSyncs--;
  }

  @override
  Future<void> pauseForLifecycle() async {
    pauseCalls++;
    isPlaying = false;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    isPlaying = false;
  }
}
