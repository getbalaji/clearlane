import 'package:clearlane/core/theme_catalog.dart';
import 'package:clearlane/game/clearlane_game.dart';
import 'package:clearlane/game/difficulty_assessor.dart';
import 'package:clearlane/game/level_generator.dart';
import 'package:clearlane/game/models.dart';
import 'package:clearlane/game/solver.dart';
import 'package:clearlane/game/stage_blueprint.dart';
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
  group('Batch B structural validation', () {
    ClearLaneLevel wrap({
      List<ArrowTile> arrows = const [],
      List<ColorGate> gates = const [],
      List<StoneBlocker> stones = const [],
      List<DispenserTunnel> tunnels = const [],
    }) {
      return ClearLaneLevel(
        seed: 1,
        stageNumber: 121,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: arrows,
        gates: gates,
        stones: stones,
        tunnels: tunnels,
      );
    }

    test('rejects invalid tunnel placement, mouths, queued arrows, glacier hits, and gate count mismatch', () {
      // Tunnel body out of bounds
      expect(
        LevelSolver.validateStructure(wrap(
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 4,
              col: 0,
              exitDirection: ArrowDirection.up,
              queue: [ArrowTile(id: 1, row: 3, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Tunnel overlaps stone
      expect(
        LevelSolver.validateStructure(wrap(
          stones: const [StoneBlocker(row: 1, col: 0)],
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Duplicate tunnel ID
      expect(
        LevelSolver.validateStructure(wrap(
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral)],
            ),
            DispenserTunnel(
              id: 0,
              row: 2,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 2, row: 2, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean)],
            ),
          ],
          gates: [
            ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
            ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ],
        )).isValid,
        isFalse,
      );

      // Mouth out of bounds
      expect(
        LevelSolver.validateStructure(wrap(
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.left,
              queue: [ArrowTile(id: 1, row: 1, col: -1, direction: ArrowDirection.left, arrowColor: ArrowColor.coral)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Mouth blocked by stone
      expect(
        LevelSolver.validateStructure(wrap(
          stones: const [StoneBlocker(row: 1, col: 1)],
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Duplicate queued ID vs board arrow
      expect(
        LevelSolver.validateStructure(wrap(
          arrows: const [
            ArrowTile(id: 1, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          ],
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean)],
            ),
          ],
          gates: [
            ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
            ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ],
        )).isValid,
        isFalse,
      );

      // Disallowed special flags on queued arrows (length-2, linked, turntable, key, locked, bomb)
      final invalidQueueTiles = const [
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, length: 2),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, linkGroupId: 0),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, isTurntable: true),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, isKey: true),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, isLocked: true),
        ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, bombMovesRemaining: 3),
      ];
      for (final bad in invalidQueueTiles) {
        expect(
          LevelSolver.validateStructure(wrap(
            tunnels: [
              DispenserTunnel(
                id: 0,
                row: 1,
                col: 0,
                exitDirection: ArrowDirection.right,
                queue: [bad],
              ),
            ],
            gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
          )).isValid,
          isFalse,
          reason: 'Expected queued arrow $bad to be rejected',
        );
      }

      // Misaligned queue arrow position or direction
      expect(
        LevelSolver.validateStructure(wrap(
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 1, row: 1, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.coral)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );
      expect(
        LevelSolver.validateStructure(wrap(
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.up, arrowColor: ArrowColor.coral)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // iceHitsRemaining > 2 rejected on board
      expect(
        LevelSolver.validateStructure(wrap(
          arrows: const [
            ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, iceHitsRemaining: 3),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );

      // Gate count mismatch with totalArrowCount (board + tunnel queue)
      expect(
        LevelSolver.validateStructure(wrap(
          arrows: const [
            ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          ],
          tunnels: const [
            DispenserTunnel(
              id: 0,
              row: 1,
              col: 0,
              exitDirection: ArrowDirection.right,
              queue: [ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean)],
            ),
          ],
          gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
        )).isValid,
        isFalse,
      );
    });
  });

  group('Batch B solver semantics', () {
    test('tunnel dispenses FIFO on mouth clear and unsolvable queued blocker fails solver', () {
      // Solvable: mouth #1 clears -> #2 (ocean) dispenses -> #3 (coral) dispenses.
      final solvable = ClearLaneLevel(
        seed: 10,
        stageNumber: 121,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 2,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
        ],
        tunnels: const [
          DispenserTunnel(
            id: 0,
            row: 1,
            col: 0,
            exitDirection: ArrowDirection.right,
            queue: [
              ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
              ArrowTile(id: 3, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
            ],
          ),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
        ],
      );
      expect(LevelSolver.validateStructure(solvable).isValid, isTrue);
      expect(LevelSolver.isSolvable(solvable), isTrue);

      // Unsolvable: queued arrow exits right straight into a stone at (1,3).
      final blockedQueue = ClearLaneLevel(
        seed: 11,
        stageNumber: 121,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [],
        stones: const [StoneBlocker(row: 1, col: 3)],
        tunnels: const [
          DispenserTunnel(
            id: 0,
            row: 1,
            col: 0,
            exitDirection: ArrowDirection.right,
            queue: [
              ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
            ],
          ),
        ],
        gates: [ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1)],
      );
      expect(LevelSolver.isSolvable(blockedQueue), isFalse);
    });

    test('findSafeHint respects tunnels and Glacier Ice 3-tap board remains solvable', () {
      final level = TrainingLevels.forStage(13).level;
      final hint = LevelSolver.findSafeHint(
        remaining: level.arrows,
        buffer: const [],
        gates: level.gates,
        activeGateIndex: 0,
        rows: level.rows,
        cols: level.cols,
        bufferCapacity: level.bufferCapacity,
        stones: level.stones,
        portals: level.portals,
        dualGateMode: level.dualGateMode,
        tunnels: level.tunnels,
      );
      expect(hint, isNotNull);

      final glacier = ClearLaneLevel(
        seed: 12,
        stageNumber: 131,
        isDaily: false,
        rows: 3,
        cols: 3,
        bufferCapacity: 4,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 0, col: 0, direction: ArrowDirection.up, arrowColor: ArrowColor.coral, iceHitsRemaining: 2),
          ArrowTile(id: 2, row: 0, col: 2, direction: ArrowDirection.up, arrowColor: ArrowColor.ocean, iceHitsRemaining: 2),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
        ],
      );
      expect(LevelSolver.validateStructure(glacier).isValid, isTrue);
      expect(LevelSolver.isSolvable(glacier), isTrue);
    });

    test('DifficultyAssessor counts tunnel and glacierIce and raises score', () {
      final plain = ClearLaneLevel(
        seed: 13,
        stageNumber: 121,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral),
          ArrowTile(id: 2, row: 2, col: 2, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
          ArrowTile(id: 3, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.emerald),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ],
      );
      final batchB = ClearLaneLevel(
        seed: 13,
        stageNumber: 135,
        isDaily: false,
        rows: 4,
        cols: 4,
        bufferCapacity: 5,
        difficulty: LevelDifficulty.flow,
        arrows: const [
          ArrowTile(id: 1, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.coral, iceHitsRemaining: 2),
          ArrowTile(id: 3, row: 0, col: 3, direction: ArrowDirection.right, arrowColor: ArrowColor.emerald),
        ],
        tunnels: const [
          DispenserTunnel(
            id: 0,
            row: 1,
            col: 0,
            exitDirection: ArrowDirection.right,
            queue: [
              ArrowTile(id: 2, row: 1, col: 1, direction: ArrowDirection.right, arrowColor: ArrowColor.ocean),
            ],
          ),
        ],
        gates: [
          ColorGate(arrowColor: ArrowColor.coral, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.ocean, requiredCount: 1),
          ColorGate(arrowColor: ArrowColor.emerald, requiredCount: 1),
        ],
      );
      final aPlain = DifficultyAssessor.assess(plain);
      final aBatchB = DifficultyAssessor.assess(batchB);
      expect(aBatchB.activeMechanicCount, equals(aPlain.activeMechanicCount + 2));
      expect(aBatchB.score0To100, greaterThan(aPlain.score0To100));
    });
  });

  group('Batch B gameplay, generated stages & UI', () {
    test('dispenseReadyTunnels slides queued arrows FIFO and restoreArrows rolls back cleanly', () {
      final level = TrainingLevels.forStage(13).level;
      final game = ClearLaneGame(
        level: level,
        theme: ThemeCatalog.byId('arcade_cobalt'),
        onArrowCleared: (_) {},
        onArrowBlocked: () {},
      );
      final preArrows = game.activeArrows.map((a) => a.copyWith()).toList();
      final preTunnels = game.activeTunnels.map((t) => t.clone()).toList();

      expect(game.activeTunnels.single.remaining, equals(2));
      // Mouth (1,1) occupied by #1 -> nothing dispenses yet
      expect(game.dispenseReadyTunnels(), isEmpty);

      // Remove mouth arrow #1 -> #2 slides out
      game.activeArrows.removeWhere((a) => a.id == 1);
      final spawned1 = game.dispenseReadyTunnels();
      expect(spawned1.map((a) => a.id), equals([2]));
      expect(game.activeTunnels.single.remaining, equals(1));
      expect(game.activeArrows.any((a) => a.id == 2 && a.row == 1 && a.col == 1), isTrue);

      // Undo restores both pre-move arrows and full tunnel queue
      game.restoreArrows(preArrows, tunnels: preTunnels);
      expect(game.activeTunnels.single.remaining, equals(2));
      expect(game.activeArrows.any((a) => a.id == 1), isTrue);
      expect(game.activeArrows.any((a) => a.id == 2), isFalse);
    });

    test('Stages 13-20 (80 generated levels) are structurally valid, solvable, and match blueprint parity', () {
      for (var lv = 121; lv <= 200; lv++) {
        final level = LevelGenerator.generateStage(lv);
        final struct = LevelSolver.validateStructure(level);
        expect(struct.isValid, isTrue, reason: 'L$lv invalid: ${struct.errors}');
        expect(LevelSolver.isSolvable(level), isTrue, reason: 'L$lv unsolvable');
        final bp = StageBlueprint.forGlobalLevel(lv, arrowCount: level.totalArrowCount);
        expect(bp.activeMechanics.contains(ClearLaneMechanic.tunnel), equals(level.tunnels.isNotEmpty),
            reason: 'L$lv tunnel parity mismatch');
        expect(
          bp.activeMechanics.contains(ClearLaneMechanic.glacierIce),
          equals(level.arrows.any((a) => a.iceHitsRemaining >= 2)),
          reason: 'L$lv glacierIce parity mismatch',
        );
      }
    });

    testWidgets('GameWidget mounts Stage 13 and Stage 14 cleanly and renders without errors', (tester) async {
      for (final stage in [13, 14]) {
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

    testWidgets('SettingsRoadmapSheet fits all 15 live rows across all 24 locales at 320x568 1.3x', (tester) async {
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
                  activeStage: 14,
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
