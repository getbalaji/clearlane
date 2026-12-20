# ClearLane: Arrow Jam Puzzle - Project Memory (`memory.md`)

> Drop this file into the root of your GitHub repository (`clearlane/memory.md`) or attach it to any AI coding assistant / chat session so every session stays aligned with both the product spec and your **Primebook 2 Max** hardware workflow.
>
> **Model Note:** When working in Gemini App, manually select **Gemini Neon** with the **High** thinking level in the model picker if available on your plan. (Skills and memory files cannot switch the active model automatically.)

## 1. Project Identity
- **Frozen Official Title:** `ClearLane: Arrow Jam Puzzle` (27/30 chars; fits Google Play & Apple App Store limits)
- **Short Home-Screen Name:** `ClearLane`
- **Suggested Package ID:** `com.<yourstudio>.clearlane`
- **Genre:** Global Hybrid-Casual 2D Puzzle (Arrow Escape + Color Exit Gate / Jam)
- **Target Audience:** Global, all-ages, casual/commuter players (NOT India-specific)
- **Primary Goals:**
  - 1,000,000 installs within 2 years on a true **$0 upfront spend** (all Android accounts already owned)
  - Steady monthly recurring income once retention is proven
  - Infinite replayable levels with near-zero manual maintenance

## 2. Existing Developer Accounts (Already Active)
- **Google Play Console** (already owned — $0 Android store fee)
- **Google Play Billing** (ready for IAPs & VIP subscriptions)
- **Google AdMob** (ready for rewarded videos & interstitials)
- **Google Cloud Console** (links directly to Firebase Console Spark free tier + Firebase Studio)
- **Cloudflare** (use **Cloudflare Pages** free tier for Privacy Policy, `app-ads.txt`, and ClearLane landing page)
- **GitHub** (repo + GitHub Actions CI/CD + GitHub Codespaces)
- **Only Future Paid Account:** Apple Developer Program ($99/year) once Android revenue funds iOS expansion (+ free Codemagic tier via GitHub for cloud macOS `.ipa` builds).

## 3. Developer Hardware & Primebook 2 Max Cloud-First Workflow (CRITICAL)
- **Hardware:** **Primebook 2 Max** (PrimeOS 3.7.5 Android-based OS, MediaTek Helio G99 Octa Core ARM64, 8 GB RAM, 256 GB storage, 15.6" FHD IPS) + Android smartphone. **No Windows PC or Mac.**
- **Rule:** Never require local desktop installs of Android Studio, Xcode, or Flutter SDK on PrimeOS.
- **100% Browser + Cloud CI Pipeline ($0 spend):**
  - **Code & Edit (in Chrome on PrimeOS):** Use **Firebase Studio** or **GitHub Codespaces** (free 60 hrs/month) — full VS Code + Flutter terminal in the browser. For quick single-file edits, use GitHub Web (`github.dev`).
  - **Automated Testing & Builds:** **GitHub Actions** (free 2,000 Linux min/month) runs `flutter test`, builds debug `.apk` artifacts, and builds signed release `.aab` bundles for Google Play.
  - **Direct Native Testing (PrimeOS Advantage):** Download the `.apk` directly from GitHub Actions and install/test it natively on the Primebook 2 Max AND your Android phone — no heavy emulator needed.
  - **Keystore Signing:** Generate the upload `.jks` keystore once inside Firebase Studio / Codespaces terminal, back it up safely to Google Drive, and store Base64 + passwords in **GitHub Repository Secrets** for automated release signing.
  - **Future iOS Expansion (No Mac needed):** Use **Codemagic** free tier (500 macOS build min/month) or GitHub Actions macOS runners to compile and upload `.ipa` to App Store Connect once Android revenue funds the $99/yr Apple Developer account.

## 4. Tech Stack & Architecture
- **Engine / Framework:** Flutter + Flame (true native Android `.aab`/`.apk` & future iOS `.ipa`, offline local files/folders on device)
- **Target App Size:** 20-35 MB
- **Performance Target:** 60-120 FPS on budget Android devices (verified directly on MediaTek Helio G99!)
- **Local Persistence:** `hive` or `shared_preferences` (saves current stage, high score, boosters, coins, daily streak, unlocked themes, sound/haptics toggles, ad-free/VIP flags, daily challenge status)
- **Free Infrastructure ($0 start):**
  - Firebase Spark Free Tier (Analytics + Crashlytics + Remote Config for tuning difficulty/ad caps without app updates)
  - GitHub Actions Free Tier (automated Android/iOS CI builds)
  - Cloudflare Pages Free Tier (Privacy Policy, `app-ads.txt`, and ClearLane web landing page)

## 5. Core Gameplay & Infinite Level Engine
- **Core Loop:**
  - Compact grid populated with colored arrows pointing in fixed directions (Up, Down, Left, Right).
  - Tap an arrow: if its path to the board edge is clear, it slides smoothly out and snaps into its matching color exit gate / buffer dock.
  - Clear all arrows to win; fill the limited buffer slots with no valid matches to trigger soft fail (offers rewarded revive or instant retry).
- **Colorblind & Zero-Text Accessibility:**
  - Every arrow color pairs with a distinct subtle geometric icon (circle, triangle, square, star, diamond, hex).
  - Tutorial uses animated pointer cues only - zero walls of text.
- **Infinite Zero-Maintenance Generation:**
  - Deterministic **reverse-construction generator** using seeded PRNG: starts from an empty/solved exit sequence and places arrows backward so every level is mathematically guaranteed solvable.
  - Automated unit test requirement: verify 1,000+ generated seeds solve cleanly in GitHub Actions CI before release.
- **Sawtooth Difficulty Pacing:**
  - 3-4 smooth flow levels -> 1 marked **Hard** level (tight buffer/pathing, drives focus & hint ads) -> 1 easy **Relief** level.
- **Dual Game Modes:**
  - **Stage Mode:** Infinite progressive levels introducing minor twists every ~20-25 stages (locked gate, 2-layer arrow, stone blocker, color-swap portal).
  - **Global Daily Challenge:** Same date-seeded puzzle for every player worldwide, zero servers required, Wordle-style emoji grid share card.

## 6. Sensory Experience ("The Full Works")
- **Audio Engine (SFX + Ambient Music):**
  - Tap click (crisp tactile tick)
  - Slide whoosh (speed-scaled)
  - Blocked bump (soft muted thud)
  - Gate match chime (ascending pentatonic pitch on rapid consecutive clears)
  - Combo milestone burst & celebratory win fanfare
  - Soft fail tone (non-punishing, invites immediate retry)
  - Optional calm lo-fi ambient loop (muted easily)
- **Haptics Engine:**
  - `lightImpact` on tap/slide
  - `mediumImpact` on matching gate clear
  - Double-pulse pattern on level completion
  - Soft error buzz on blocked tap or full buffer warning
- **Visual Juice:**
  - Spring/overshoot easing on arrow slide & dock snap
  - Micro-screen shake on blocked collision
  - Particle bursts matching cleared arrow color
  - Floating combo multipliers (`x2`, `x3`, `NICE!`, `FLOW!`)
  - Last-slot warning pulse (red/amber edge glow)
  - Curated minimalist themes: Daylight Clean, Midnight Dark, Pastel Soft, High Contrast

## 7. Monetization & Retention Architecture
- **Levels 1-5 (Hook Ramp):**
  - **ZERO forced interstitial ads.**
  - Optional rewarded hint only if player stalls.
- **Level 6+ (Hybrid Revenue Stack):**
  - **Rewarded Videos (Primary LTV Driver):** Hint, Undo last move, +1 Extra Buffer Slot, Clear 1 Blocker, Revive on fail, 2x Daily Streak Coins.
  - **Soft-Capped Interstitials:** Maximum 1 every 2.5-3 minutes, strictly *between* levels, never mid-puzzle, never immediately after a hard-level fail before offering a revive.
  - **Low-Price One-Time IAPs:**
    - `$1.99` Starter Pack (coins + booster bundle)
    - `$2.99` Remove Forced Ads *(keeps optional rewarded videos enabled)*
  - **Recurring Monthly Income:**
    - `$0.99-$1.99/month` **ClearLane VIP Pass** (no forced ads, 1 free daily hint + undo, exclusive themes, 2x daily streak coins)
- **Regional Pricing:** Use Play Store / App Store automatic purchasing-power parity tiers globally.

## 8. Analytics, Remote Tuning & Compliance
- **Core Firebase Analytics Events:**
  - `level_start`, `level_complete`, `level_fail`, `hint_used`, `booster_used`, `rewarded_ad_watched`, `interstitial_shown`, `iap_purchased`, `vip_subscribed`, `daily_completed`, `daily_shared`
- **Remote Config Parameters (adjust live without app updates):**
  - `interstitial_start_level` (default: `6`)
  - `interstitial_cooldown_sec` (default: `165`)
  - `buffer_slot_count` (default: `5`)
  - `hard_level_interval` (default: `5`)
- **Legal & Store Compliance:**
  - Google UMP SDK (GDPR/EEA/UK + CCPA consent popup)
  - Apple App Tracking Transparency (ATT) prompt for iOS
  - Hosted Privacy Policy URL + `app-ads.txt` on **Cloudflare Pages**
  - Google Play Data Safety declarations
  - Closed testing check: verify if 12-tester / 14-day closed test applies on your Play Console account

## 9. Zero-Spend Growth Engine (Path to 1M Users / 2 Years)
- **Avg target:** ~1,370 installs/day blended across 730 days (compounding in months 7-24 after retention tuning).
- **Primary KPI Gates before spending on ads:**
  - Day-1 Retention >= 40%
  - Day-7 Retention >= 12-15%
  - Crash-free users >= 99.5%
- **Organic Channels:**
  - 3-5x/week vertical gameplay clips (10-15s ASMR chain clears & near-miss fails) recorded on Android phone/Primebook and posted to YouTube Shorts, Instagram Reels, TikTok
  - Built-in Daily Challenge emoji share cards
  - Store ASO localized in 10 languages: EN, ES, PT, DE, FR, JA, KO, ID, AR, HI

## 10. Repository Folder Structure (GitHub Actions Ready)
```text
clearlane/
├── memory.md
├── pubspec.yaml
├── .github/
│   └── workflows/
│       └── build.yml               # Auto-runs flutter test + builds APK & signed AAB
├── assets/
│   ├── audio/                      # tap, whoosh, chime_1..8, fail, win, ambient
│   ├── icons/                      # adaptive app icon + shape overlays
│   └── l10n/                       # ARB localization files (10 languages)
├── lib/
│   ├── main.dart
│   ├── core/
│   │   ├── constants.dart
│   │   ├── theme.dart
│   │   └── remote_config.dart
│   ├── game/
│   │   ├── clearlane_game.dart     # FlameGame loop
│   │   ├── level_generator.dart    # Reverse-construction PRNG
│   │   ├── solver.dart             # Solvability verifier
│   │   ├── components/             # Arrow, Gate, BufferSlot, Particles
│   │   └── systems/                # Audio, Haptics, Combo, Input
│   ├── services/
│   │   ├── storage_service.dart    # Hive/Prefs offline save
│   │   ├── ads_service.dart        # AdMob + UMP consent + cooldowns
│   │   ├── iap_service.dart        # Billing + VIP subscription
│   │   └── analytics_service.dart  # Firebase Analytics/Crashlytics
│   └── ui/
│       ├── home_screen.dart
│       ├── game_hud.dart
│       ├── win_fail_modals.dart
│       ├── daily_share_card.dart
│       ├── shop_modal.dart
│       └── settings_modal.dart
└── test/
    ├── level_generator_test.dart   # 1,000+ seed solvability check
    └── ad_cooldown_test.dart       # Level 1-5 ad-free enforcement
```

## 11. Next Build Milestones (Primebook 2 Max Friendly)
1. **Milestone 0 (5-Min Cloud Setup):** Create free GitHub repo `clearlane` + open in **Firebase Studio** (or **GitHub Codespaces**) + add `.github/workflows/build.yml` so every push automatically builds a downloadable `.apk`.
2. **Milestone 1 (Core Playable):** Scaffold Flutter + Flame project in cloud IDE, add grid rendering, arrow tap/slide, gate match, buffer logic, and 1,000-seed generator unit tests -> download `.apk` and play directly on Primebook 2 Max & phone.
3. **Milestone 2 (Full Feel):** Audio engine (ascending combos), haptics, particles, screen shake, colorblind shapes, dark/light themes.
4. **Milestone 3 (Retention & Modes):** Sawtooth progression, Daily Seed + share card, streak counter, offline persistence.
5. **Milestone 4 (Monetization & Compliance):** AdMob test IDs, UMP consent, Level 1-5 ad-free ramp, cooldowns, IAP/VIP wiring, Firebase events.
6. **Milestone 5 (Store Launch):** App icon, localized screenshots & ASO in 10 languages, Cloudflare Pages Privacy Policy + `app-ads.txt`, closed test (if required) -> Production rollout.
