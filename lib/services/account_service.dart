import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AuthProviderType { guest, google, playGames, email }

/// Offline-first Multi-Option Local Profile manager (Phase 1 Preview).
/// Real Google Sign-In / Play Games / Firebase Auth & cloud backup are planned
/// for Phase 4. Keeps Guest Play zero-friction, respects Strict Minor Privacy
/// Mode (under-18 DPDP/COPPA safeguard), validates email format, and provides
/// 1-tap local account & data deletion without fabricating external credentials.
class AccountService {
  static const _kProvider = 'acc_provider';
  static const _kDisplayName = 'acc_display_name';
  static const _kEmail = 'acc_email';
  static const _kLastSyncMs = 'acc_last_sync_ms';

  static final RegExp _emailPattern = RegExp(
    r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$',
  );

  AuthProviderType provider = AuthProviderType.guest;
  String displayName = 'Guest Player';
  String? email;
  int lastSyncMs = 0;

  bool get isSignedIn => provider != AuthProviderType.guest;

  /// True while authentication runs locally without a live cloud identity provider.
  bool get isLocalPreview => true;

  static bool isValidEmail(String raw) => _emailPattern.hasMatch(raw.trim());

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawObj = prefs.get(_kProvider);
      final raw = rawObj is String ? rawObj : 'guest';
      provider = AuthProviderType.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => AuthProviderType.guest,
      );
      final nameObj = prefs.get(_kDisplayName);
      displayName = (nameObj is String && nameObj.trim().isNotEmpty)
          ? nameObj.trim()
          : 'Guest Player';
      final emailObj = prefs.get(_kEmail);
      email = emailObj is String && emailObj.trim().isNotEmpty
          ? emailObj.trim()
          : null;
      final syncObj = prefs.get(_kLastSyncMs);
      lastSyncMs = syncObj is int && syncObj >= 0 ? syncObj : 0;
    } catch (e) {
      debugPrint('ClearLane AccountService.load failed: $e');
      provider = AuthProviderType.guest;
      displayName = 'Guest Player';
      email = null;
      lastSyncMs = 0;
    }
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

    final trimmedEmail = userEmail?.trim();
    final trimmedName = userDisplayName?.trim();

    if (target == AuthProviderType.email) {
      if (trimmedEmail == null || !isValidEmail(trimmedEmail)) {
        return false;
      }
    }

    provider = target;
    switch (target) {
      case AuthProviderType.guest:
        displayName = 'Guest Player';
        email = null;
      case AuthProviderType.google:
        email = (trimmedEmail != null && isValidEmail(trimmedEmail))
            ? trimmedEmail
            : null;
        displayName = (trimmedName != null && trimmedName.isNotEmpty)
            ? trimmedName
            : (email != null ? email!.split('@').first : 'Google Preview');
      case AuthProviderType.playGames:
        email = null;
        displayName = (trimmedName != null && trimmedName.isNotEmpty)
            ? trimmedName
            : 'Play Games Player';
      case AuthProviderType.email:
        email = trimmedEmail;
        displayName = (trimmedName != null && trimmedName.isNotEmpty)
            ? trimmedName
            : trimmedEmail!.split('@').first;
    }
    lastSyncMs = 0; // No cloud sync occurs in local preview mode.
    await save();
    return true;
  }

  Future<void> markSyncedNow() async {
    if (!isSignedIn || isLocalPreview) return;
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
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kProvider, provider.name);
      await prefs.setString(_kDisplayName, displayName);
      if (email != null) {
        await prefs.setString(_kEmail, email!);
      } else {
        await prefs.remove(_kEmail);
      }
      await prefs.setInt(_kLastSyncMs, lastSyncMs);
    } catch (e) {
      debugPrint('ClearLane AccountService.save failed: $e');
    }
  }
}
