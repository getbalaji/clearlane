/// Enforces ClearLane's player-friendly monetization rules:
/// - Levels 1 to 5: ZERO forced interstitial ads (hook ramp).
/// - Level 6+: Soft-capped interstitials (max 1 every 165 seconds, strictly between levels).
/// - Never fires interstitials when VIP Pass or Remove Forced Ads is active.
/// - Optional rewarded videos remain available even for ad-free purchasers.
class AdPolicy {
  final int interstitialStartLevel;
  final Duration interstitialCooldown;

  DateTime? _lastInterstitialShownAt;

  AdPolicy({
    this.interstitialStartLevel = 6,
    this.interstitialCooldown = const Duration(seconds: 165),
  });

  bool canShowInterstitialBetweenLevels({
    required int completedLevel,
    required bool isAdFreeOrVip,
    required DateTime now,
  }) {
    if (isAdFreeOrVip) return false;
    if (completedLevel < interstitialStartLevel) return false;
    if (_lastInterstitialShownAt != null &&
        now.difference(_lastInterstitialShownAt!) < interstitialCooldown) {
      return false;
    }
    return true;
  }

  void markInterstitialShown(DateTime now) {
    _lastInterstitialShownAt = now;
  }
}
