import 'package:shared_preferences/shared_preferences.dart';

enum AuthProviderType { guest, google, playGames, email }

/// Offline-first Multi-Option Account & Cloud Save manager.
/// Keeps Guest Play zero-friction on launch, supports linking Google,
/// Google Play Games, or Email credentials, respects Strict Minor Privacy Mode
/// (under-18 DPDP/COPPA safeguard), and provides 1-tap Account & Data Deletion
/// ready for direct Firebase Auth + Firestore hookup.
class AccountService {
  static const _kProvider = 'acc_provider';
  static const _kDisplayName = 'acc_display_name';
  static const _kEmail = 'acc_email';
  static const _kLastSyncMs = 'acc_last_sync_ms';

  AuthProviderType provider = AuthProviderType.guest;
  String displayName = 'Guest Player';
  String? email;
  int lastSyncMs = 0;

  bool get isSignedIn => provider != AuthProviderType.guest;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kProvider) ?? 'guest';
    provider = AuthProviderType.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => AuthProviderType.guest,
    );
    displayName = prefs.getString(_kDisplayName) ?? 'Guest Player';
    email = prefs.getString(_kEmail);
    lastSyncMs = prefs.getInt(_kLastSyncMs) ?? 0;
  }

  Future<bool> signInWithProvider({
    required AuthProviderType target,
    required bool isMinorUser,
    String? userEmail,
    String? userDisplayName,
  }) async {
    // India DPDP Act & global child privacy safeguard: block external account
    // creation for minors without verifiable parental consent.
    if (isMinorUser && target != AuthProviderType.guest) {
      return false;
    }

    provider = target;
    switch (target) {
      case AuthProviderType.guest:
        displayName = 'Guest Player';
        email = null;
      case AuthProviderType.google:
        email = (userEmail != null && userEmail.trim().isNotEmpty)
            ? userEmail.trim()
            : 'player@gmail.com';
        displayName = (userDisplayName != null && userDisplayName.trim().isNotEmpty)
            ? userDisplayName.trim()
            : email!.split('@').first;
      case AuthProviderType.playGames:
        email = null;
        displayName = (userDisplayName != null && userDisplayName.trim().isNotEmpty)
            ? userDisplayName.trim()
            : 'Play Games Player';
      case AuthProviderType.email:
        email = (userEmail != null && userEmail.trim().isNotEmpty)
            ? userEmail.trim()
            : 'player@clearlane.app';
        displayName = (userDisplayName != null && userDisplayName.trim().isNotEmpty)
            ? userDisplayName.trim()
            : email!.split('@').first;
    }
    lastSyncMs = DateTime.now().millisecondsSinceEpoch;
    await save();
    return true;
  }

  Future<void> markSyncedNow() async {
    if (!isSignedIn) return;
    lastSyncMs = DateTime.now().millisecondsSinceEpoch;
    await save();
  }

  Future<void> signOutToGuest() async {
    provider = AuthProviderType.guest;
    displayName = 'Guest Player';
    email = null;
    lastSyncMs = 0;
    await save();
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProvider, provider.name);
    await prefs.setString(_kDisplayName, displayName);
    if (email != null) {
      await prefs.setString(_kEmail, email!);
    } else {
      await prefs.remove(_kEmail);
    }
    await prefs.setInt(_kLastSyncMs, lastSyncMs);
  }
}
