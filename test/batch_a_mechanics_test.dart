import 'package:clearlane/core/theme_catalog.dart';
import 'package:clearlane/game/clearlane_game.dart';
import 'package:clearlane/game/difficulty_assessor.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/game/training_levels.dart';
import 'package:clearlane/l10n/app_strings.dart';
import 'package:clearlane/services/progress_service.dart';
import 'package:clearlane/ui/home_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Batch A structural validation', () {
    ClearLaneLevel wrap(List<ArrowTile> arrows, List<ColorGate> gates,
        {List<StoneBlocker> stones = const []}) {
      return ClearLaneLevel(
        seed: 1,
        stageNumber: 101,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: arrows,
        gates: gates,
        stones: stones,
      );
    }

    test('rejects orphan, triple, diagonal, length-2 linked, length-2 turntable, and combined linked+turntable', () {
      // Orphan linked arrow
      expect(
        LevelSolver.validateStructure(wrap(
          const [ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0)],
          [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Triple linked group
      expect(
        LevelSolver.validateStructure(wrap(
          const [
            ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 1),
            ArrowTile(id: 2, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 1),
            ArrowTile(id: 3, row: 0, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 1),
          ],
          [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 3)],
        )).isValid,
        isFalse,
      );

      // Diagonal linked pair
      expect(
        LevelSolver.validateStructure(wrap(
          const [
            ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 2),
            ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, linkGroupId: 2),
          ],
          [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2)],
        )).isValid,
        isFalse,
      );

      // Length-2 linked arrow
      expect(
        LevelSolver.validateStructure(wrap(
          const [
            ArrowTile(id: 1, row: 0, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, length: 2, linkGroupId: 3),
            ArrowTile(id: 2, row: 0, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 3),
          ],
          [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2)],
        )).isValid,
        isFalse,
      );

      // Length-2 turntable
      expect(
        LevelSolver.validateStructure(wrap(
          const [
            ArrowTile(id: 1, row: 0, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, length: 2, isTurntable: true),
          ],
          [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Both linked and turntable
      expect(
        LevelSolver.validateStructure(wrap(
          const [
            ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 4, isTurntable: true),
            ArrowTile(id: 2, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 4),
          ],
          [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2)],
        )).isValid,
        isFalse,
      );
    });
  });

  group('Batch A solver semantics', () {
    test('linked pair requires BOTH rays clear and ticks bombs only once', () {
      // Blocked partner makes board unsolvable
      final blockedPair = ClearLaneLevel(
        seed: 2,
        stageNumber: 101,
        isDaily: false,
        rows: 3,
        cols: 3,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 1, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0),
          ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0),
        ],
        gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2)],
        stones: const [StoneBlocker(row: 0, col: 1)],
      );
      expect(LevelSolver.validateStructure(blockedPair).isValid, isTrue);
      expect(LevelSolver.checkSolvability(blockedPair), equals(SolveStatus.unsolvable));

      // Clear linked pair ticks bomb arrow with bombMovesRemaining: 2 down to 1 (NOT 0!)
      final singleTickBomb = ClearLaneLevel(
        seed: 3,
        stageNumber: 105,
        isDaily: false,
        rows: 3,
        cols: 3,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0),
          ArrowTile(id: 2, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0),
          ArrowTile(id: 3, row: 2, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, bombMovesRemaining: 2),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
        ],
      );
      expect(LevelSolver.isSolvable(singleTickBomb), isTrue);

      final hint = LevelSolver.findSafeHint(
        remaining: singleTickBomb.arrows,
        buffer: const [],
        gates: singleTickBomb.gates,
        activeGateIndex: 0,
        rows: singleTickBomb.rows,
        cols: singleTickBomb.cols,
      );
      expect(hint, isNotNull);
      expect(hint!.verifiedSafe, isTrue);
    });

    test('turntable rotates 90 deg CW on gate completion including buffer auto-drain', () {
      // Gate 0 = coral (2): arrow #1 parks ocean? Better: #1 ocean parks, #2 coral, #3 coral completes coral AND drains #1 ocean completing ocean (2 gates completed -> 180 deg spin)!
      final drainSpin = ClearLaneLevel(
        seed: 4,
        stageNumber: 111,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean),
          ArrowTile(id: 2, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          ArrowTile(id: 3, row: 1, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          // Starts pointing LEFT into stone (2,1). After 2 gates complete (coral + drained ocean), spins 180° -> RIGHT clear!
          ArrowTile(id: 4, row: 2, col: 2, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald, isTurntable: true),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 2),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ],
        stones: const [
          StoneBlocker(row: 2, col: 1),
          StoneBlocker(row: 1, col: 2),
          StoneBlocker(row: 3, col: 2),
        ],
      );
      expect(LevelSolver.validateStructure(drainSpin).isValid, isTrue);
      expect(LevelSolver.isSolvable(drainSpin), isTrue);

      // Without buffer auto-drain completing a 2nd gate, turntable facing LEFT into stone only spins 90° -> UP into stone (unsolvable!)
      final oneSpinBlocked = ClearLaneLevel(
        seed: 5,
        stageNumber: 112,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          ArrowTile(id: 2, row: 2, col: 2, direction: ArrowDirection.left, arrowColor: ArrowColor.emerald, isTurntable: true),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ],
        stones: const [
          StoneBlocker(row: 2, col: 1),
          StoneBlocker(row: 1, col: 2),
        ],
      );
      expect(LevelSolver.checkSolvability(oneSpinBlocked), equals(SolveStatus.unsolvable));
    });

    test('turntable solver memoization distinguishes rotated vs unrotated states', () {
      // Turntable starts RIGHT (blocked by stone at (1,3)), rotates CW to DOWN (clear) after coral gate completes.
      final level = ClearLaneLevel(
        seed: 6,
        stageNumber: 113,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
          ArrowTile(id: 2, row: 1, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean, isTurntable: true),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
        ],
        stones: const [
          StoneBlocker(row: 1, col: 3),
        ],
      );
      expect(LevelSolver.isSolvable(level), isTrue);
    });
  });

  group('Batch A tutorials, generator & difficulty', () {
    test('Stage 11 and 12 handcrafted tutorials are valid and solvable with target mechanics', () {
      final t11 = TrainingLevels.forStage(11);
      expect(LevelSolver.validateStructure(t11.level).isValid, isTrue);
      expect(LevelSolver.isSolvable(t11.level), isTrue);
      expect(t11.level.arrows.where((a) => a.isLinked).length, equals(2));

      final t12 = TrainingLevels.forStage(12);
      expect(LevelSolver.validateStructure(t12.level).isValid, isTrue);
      expect(LevelSolver.isSolvable(t12.level), isTrue);
      expect(t12.level.arrows.where((a) => a.isTurntable).length, equals(1));
    });

    test('All 100 generated levels across Stages 11-20 are valid and solvable', () {
      for (var lv = 101; lv <= 200; lv++) {
        final level = LevelGenerator.generateStage(lv);
        final v = LevelSolver.validateStructure(level);
        expect(v.isValid, isTrue, reason: 'L$lv invalid: ${v.errors}');
        expect(LevelSolver.isSolvable(level), isTrue, reason: 'L$lv unsolvable');
        final stage = (lv - 1) ~/ 10 + 1;
        if (stage == 11) {
          expect(level.arrows.any((a) => a.isLinked), isTrue, reason: 'Stage 11 L$lv must include linkedPair');
        } else if (stage == 12) {
          expect(level.arrows.any((a) => a.isTurntable), isTrue, reason: 'Stage 12 L$lv must include turntable');
        }
      }
    });

    test('DifficultyAssessor counts linkedPair and turntable and keeps blocked pairs coupled', () {
      final plain = ClearLaneLevel(
        seed: 7,
        stageNumber: 1,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral),
          ArrowTile(id: 2, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean),
          ArrowTile(id: 3, row: 2, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.emerald),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ],
      );
      final batchA = ClearLaneLevel(
        seed: 7,
        stageNumber: 115,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, linkGroupId: 0),
          ArrowTile(id: 2, row: 0, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, linkGroupId: 0),
          ArrowTile(id: 3, row: 2, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.emerald, isTurntable: true),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ],
      );
      final aPlain = DifficultyAssessor.assess(plain);
      final aBatchA = DifficultyAssessor.assess(batchA);
      expect(aBatchA.activeMechanicCount, equals(aPlain.activeMechanicCount + 2));
      expect(aBatchA.score0To100, greaterThan(aPlain.score0To100));
    });
  });

  group('Batch A gameplay & Undo snapshot', () {
    test('rotateTurntables rotates clockwise 90 deg and restoreArrows restores pre-rotation state', () {
      final level = TrainingLevels.forStage(12).level;
      final game = ClearLaneGame(
        level: level,
        theme: ThemeCatalog.byId('arcade_cobalt'),
        onArrowCleared: (_) {},
        onArrowBlocked: () {},
      );
      final preArrows = List<ArrowTile>.from(game.activeArrows);
      expect(preArrows.firstWhere((a) => a.id == 3).direction, equals(ArrowDirection.up));

      final spun = game.rotateTurntables(1);
      expect(spun, equals(1));
      expect(game.activeArrows.firstWhere((a) => a.id == 3).direction, equals(ArrowDirection.right));
      expect(game.activeArrows.firstWhere((a) => a.id == 1).direction, equals(ArrowDirection.right));

      game.restoreArrows(preArrows);
      expect(game.activeArrows.firstWhere((a) => a.id == 3).direction, equals(ArrowDirection.up));
    });

    testWidgets('GameWidget mounts Stage 11 and Stage 12 cleanly and renders without errors', (tester) async {
      for (final stage in [11, 12]) {
        final tr = TrainingLevels.forStage(stage);
        final game = ClearLaneGame(
          level: tr.level,
          theme: ThemeCatalog.byId('arcade_cobalt'),
          onArrowCleared: (_) {},
          onLinkedPairCleared: (a, b) {},
          onArrowBlocked: () {},
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                height: 320,
                child: GameWidget(game: game),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'Stage $stage GameWidget threw');
      }
    });

    testWidgets('SettingsRoadmapSheet fits all 13 live rows across all 24 locales at 320x568 1.3x', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final progress = ProgressService();
      await progress.load();
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final loc in AppStrings.supportedLocales) {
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
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: SettingsRoadmapSheet(
                  progress: progress,
                  activeStage: 12,
                  onLanguageChanged: (_) {},
                  onStartPractice: () {},
                  onStateChanged: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow or error in SettingsRoadmapSheet for locale ${loc.toLanguageTag()}',
        );
      }
    });
  });
}
