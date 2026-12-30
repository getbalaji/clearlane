import 'package:clearlane/core/theme_catalog.dart';
import 'package:clearlane/game/stage_blueprint.dart';
import 'package:clearlane/l10n/app_strings.dart';
import 'package:clearlane/services/progress_service.dart';
import 'package:clearlane/ui/modals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('Economy v2 balance & migration', () {
    test('Stage 3 L4 (L1-23) pure 5-star Genius campaign caps cleanly at 1,457 coins (>51% tighter than 3,021)', () {
      var total = EconomyConfig.initialCoins;
      for (var lv = 1; lv <= 23; lv++) {
        final addr = StageBlueprint.forGlobalLevel(lv);
        total += addr.baseCoinReward;
        total += EconomyConfig.totalStarBonus(addr.role, 5);
        total += EconomyConfig.geniusBonusCoins;
        if (addr.triggersStageChest) {
          total += addr.stageChestCoins;
        }
      }
      for (var stage = 1; stage <= 2; stage++) {
        for (final tier in StageVaultTier.values) {
          total += tier.bonusCoins;
        }
      }
      expect(total, equals(1457));
      expect(total, lessThan(1500));
    });

    test('Stage Chest coins climb monotonically with %5/%10 bonuses stacked on top (no dip)', () {
      var prevRegular = 0;
      for (var stage = 1; stage <= 17; stage++) {
        final addr = StageBlueprint.forGlobalLevel(stage * 10);
        expect(addr.triggersStageChest, isTrue);
        if (stage % 5 != 0) {
          expect(addr.stageChestCoins, greaterThan(prevRegular),
              reason: 'Regular Stage $stage chest dropped below $prevRegular');
          prevRegular = addr.stageChestCoins;
        }
      }
      expect(StageBlueprint.forGlobalLevel(50).stageChestCoins, greaterThan(StageBlueprint.forGlobalLevel(40).stageChestCoins));
      expect(StageBlueprint.forGlobalLevel(100).stageChestCoins, greaterThan(StageBlueprint.forGlobalLevel(50).stageChestCoins));
      expect(StageBlueprint.forGlobalLevel(150).stageChestCoins, greaterThan(StageBlueprint.forGlobalLevel(140).stageChestCoins));
      expect(StageBlueprint.forGlobalLevel(300).stageChestCoins, greaterThan(StageBlueprint.forGlobalLevel(290).stageChestCoins));
    });

    test('v1 save with 3,019 coins migrates to v2 with zero coin wipe', () async {
      SharedPreferences.setMockInitialValues({
        'save_schema_version': 1,
        'coins_balance': 3019,
        'stage_number': 24,
      });
      final p = ProgressService();
      await p.load();
      expect(p.coins, equals(3019));
      expect(p.currentGlobalLevel, equals(24));
      expect(p.schemaVersion, equals(ProgressService.currentSchemaVersion));
    });

    test('Endless daily coin cap stops payout after 5 waves while tracking best stats', () async {
      SharedPreferences.setMockInitialValues({});
      final p = ProgressService();
      await p.load();
      final start = p.coins;

      var paid = 0;
      for (var w = 1; w <= 5; w++) {
        final c = p.recordEndlessWaveClear(wave: w, runScore: w * 100, streak: w);
        expect(c, greaterThan(0));
        paid += c;
      }
      final cappedWave = p.recordEndlessWaveClear(wave: 6, runScore: 9999, streak: 6);
      expect(cappedWave, equals(0));
      expect(p.coins, equals(start + paid));
      expect(p.endlessBestWave, equals(6));
      expect(p.endlessBestScore, equals(9999));
      expect(p.endlessBestStreak, equals(6));
    });

    test('50-star daily & 300-star stage free hint auto-grants cap at maxAutoGrantedHints (2)', () async {
      SharedPreferences.setMockInitialValues({
        'free_hints_count': 2,
        'daily_hint_claim_date': '',
        'best_stars_map': '{"1":5,"2":5,"3":5,"4":5,"5":5,"6":5,"7":5,"8":5,"9":5,"10":5}',
        'stage_number': 65,
      });
      final p = ProgressService();
      await p.load();
      expect(p.freeHints, equals(2));

      // Even with >=300 stars on stage advance, auto-grant never stacks beyond 2
      for (var lv = 1; lv <= 60; lv++) {
        p.bestStars[lv] = 5;
      }
      p.syncRetryPoolForStage(10);
      expect(p.freeHints, equals(2));
    });

    test('Aurora Prism prestige discount triggers at 1000★ matching perk1000 copy', () {
      final aurora = ThemeCatalog.byId('aurora_prism');
      expect(aurora.prestigeStarDiscountAt, equals(1000));
      expect(aurora.effectiveCost(500), equals(3500));
      expect(aurora.effectiveCost(1000), equals(1000));
    });
  });

  group('23-theme catalog & upgraded ThemeShopSheet', () {
    const newThemeIds = [
      'espresso_bronze',
      'sakura_mist',
      'nordic_fjord',
      'matcha_ceramics',
      'copper_foundry',
      'terrazzo_sun',
      'jade_pavilion',
      'crimson_lacquer',
      'marble_museum',
      'nebula_cosmos',
    ];

    test('Catalog exposes 23 unique themes (16 dark, 7 light) and all 10 new themes pass WCAG AA', () {
      expect(ThemeCatalog.all.length, equals(23));
      final ids = ThemeCatalog.all.map((t) => t.id).toSet();
      expect(ids.length, equals(23));
      expect(ThemeCatalog.all.where((t) => t.isDark).length, equals(16));
      expect(ThemeCatalog.all.where((t) => !t.isDark).length, equals(7));

      for (final id in newThemeIds) {
        final t = ThemeCatalog.byId(id);
        expect(t.id, equals(id));
        expect(t.unlockType, equals(ThemeUnlockType.coins));
        expect(_contrast(t.textPrimary, t.cardBg), greaterThanOrEqualTo(4.5),
            reason: '$id textPrimary/cardBg');
        expect(_contrast(t.textMuted, t.cardBg), greaterThanOrEqualTo(4.5),
            reason: '$id textMuted/cardBg');
        expect(_contrast(t.textPrimary, t.bgTop), greaterThanOrEqualTo(4.5),
            reason: '$id textPrimary/bgTop');
        expect(_contrast(t.onAccent, t.accent), greaterThanOrEqualTo(4.5),
            reason: '$id onAccent/accent');
        expect(_contrast(t.onSecondaryAccent, t.secondaryAccent), greaterThanOrEqualTo(4.5),
            reason: '$id onSecondaryAccent/secondaryAccent');
      }
    });

    testWidgets('ThemeShopSheet shows owned count, filters, and confirms before spending coins', (tester) async {
      SharedPreferences.setMockInitialValues({'coins_balance': 2000});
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
            body: ThemeShopSheet(
              progress: progress,
              onChanged: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('4/23'), findsOneWidget);

      // Filter by Light -> shows only light themes
      await tester.tap(find.text('Light'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Sakura Mist'), findsOneWidget);
      expect(find.text('Nebula Cosmos'), findsNothing);

      // Tapping locked coin theme opens confirmation dialog (coins NOT deducted yet)
      await tester.tap(find.text('Sakura Mist'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(progress.coins, equals(2000));
      expect(find.text('Unlock'), findsOneWidget);

      // Confirm purchase -> deducts 1,100 coins and equips Sakura Mist
      await tester.tap(find.text('Unlock'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(progress.coins, equals(900));
      expect(progress.selectedThemeId, equals('sakura_mist'));
    });

    testWidgets('ThemeShopSheet renders all 23 themes with mini previews at 320x568 1.3x without overflow', (tester) async {
      SharedPreferences.setMockInitialValues({'coins_balance': 3019});
      final progress = ProgressService();
      await progress.load();
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final loc in const [Locale('en'), Locale('de'), Locale('ta'), Locale('ar')]) {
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
                body: ThemeShopSheet(
                  progress: progress,
                  onChanged: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull, reason: 'Overflow for ${loc.toLanguageTag()}');
      }
    });
  });
}
