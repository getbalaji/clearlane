import 'package:flutter/material.dart';
import '../core/theme_catalog.dart';
import '../l10n/app_strings.dart';
import '../services/account_service.dart';
import '../services/progress_service.dart';
import '../services/sound_service.dart';

/// Neutral, non-coercive first-launch age screen for global compliance
/// (US COPPA, EU/UK GDPR-K, India DPDP Act 2023 & Rules 2025).
class NeutralAgeGateDialog extends StatelessWidget {
  final ClearLaneTheme theme;
  final ValueChanged<bool> onSelectedIsMinor;

  const NeutralAgeGateDialog({
    super.key,
    required this.theme,
    required this.onSelectedIsMinor,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: theme.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          l10n.t('ageGateTitle'),
          maxLines: 1,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: theme.textPrimary,
          ),
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('ageGateDesc'),
            style: TextStyle(fontSize: 14, color: theme.textMuted),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            key: const ValueKey('age_under_18_btn'),
            onPressed: () {
              SoundService.instance.playUiClick();
              onSelectedIsMinor(true);
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.textPrimary,
              side: BorderSide(color: theme.accent.withAlpha(140)),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: theme.accent),
                  const SizedBox(width: 8),
                  Text(
                    l10n.t('ageUnder18'),
                    maxLines: 1,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            key: const ValueKey('age_18_plus_btn'),
            onPressed: () {
              SoundService.instance.playUiClick();
              onSelectedIsMinor(false);
            },
            style: FilledButton.styleFrom(
              backgroundColor: theme.accent,
              foregroundColor:
                  theme.isDark ? const Color(0xFF071616) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_rounded, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    l10n.t('ageAdult18'),
                    maxLines: 1,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Multi-Option Account (Google / Play Games / Email / Guest) +
/// Regional Privacy Controls + Open-Source Licenses + Mandatory Account Deletion.
class AccountAndComplianceSheet extends StatefulWidget {
  final ProgressService progress;
  final AccountService account;
  final VoidCallback onChanged;
  final Future<void> Function() onAccountDeleted;

  const AccountAndComplianceSheet({
    super.key,
    required this.progress,
    required this.account,
    required this.onChanged,
    required this.onAccountDeleted,
  });

  @override
  State<AccountAndComplianceSheet> createState() =>
      _AccountAndComplianceSheetState();
}

class _AccountAndComplianceSheetState extends State<AccountAndComplianceSheet> {
  Future<void> _promptEmailSignIn(AppStrings l10n, ClearLaneTheme t) async {
    final ctrl = TextEditingController();
    String? errorText;
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          scrollable: true,
          backgroundColor: t.cardBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            l10n.t('signInEmail'),
            style: TextStyle(fontWeight: FontWeight.w900, color: t.textPrimary),
          ),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(color: t.textPrimary),
            onChanged: (_) {
              if (errorText != null) {
                setDialogState(() => errorText = null);
              }
            },
            decoration: InputDecoration(
              hintText: 'name@example.com',
              errorText: errorText,
              hintStyle: TextStyle(color: t.textMuted),
              filled: true,
              fillColor: t.boardBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.t('close')),
            ),
            FilledButton(
              onPressed: () {
                final val = ctrl.text.trim();
                if (!AccountService.isValidEmail(val)) {
                  setDialogState(() => errorText = 'name@example.com');
                  return;
                }
                Navigator.of(ctx).pop(val);
              },
              child: Text(l10n.t('signInEmail')),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (email == null || email.isEmpty) return;
    final ok = await widget.account.signInWithProvider(
      target: AuthProviderType.email,
      isMinorUser: widget.progress.isMinorUser,
      userEmail: email,
    );
    if (!ok) return;
    SoundService.instance.playUiClick();
    if (mounted) setState(() {});
    widget.onChanged();
  }

  Future<void> _confirmDeleteAccount(AppStrings l10n, ClearLaneTheme t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: t.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l10n.t('deleteAccount'),
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            color: Color(0xFFFF595E),
          ),
        ),
        content: Text(
          l10n.t('deleteConfirm'),
          style: TextStyle(color: t.textMuted, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.t('close')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF595E),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.t('deleteAccount')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.onAccountDeleted();
      if (mounted) Navigator.of(context).pop();
    }
  }

  Widget _iconLabel(IconData icon, String text, {double iconSize = 18, TextStyle? style}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize),
          const SizedBox(width: 8),
          Text(text, maxLines: 1, style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final p = widget.progress;
    final acc = widget.account;
    final t = ThemeCatalog.byId(p.selectedThemeId);

    return Container(
      decoration: BoxDecoration(
        color: t.cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.t('accountPrivacy'),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.surfaceBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [

              if (p.isMinorUser) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2EC4B6).withAlpha(32),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF2EC4B6).withAlpha(130),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shield_rounded,
                        color: Color(0xFF2EC4B6),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.t('minorPrivacyBadge'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: t.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Account Status Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.boardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.accent.withAlpha(75)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          acc.isSignedIn
                              ? (acc.isLocalPreview
                                  ? Icons.badge_rounded
                                  : Icons.cloud_done_rounded)
                              : Icons.person_outline_rounded,
                          color: t.accent,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                acc.isSignedIn
                                    ? (acc.provider == AuthProviderType.playGames &&
                                            acc.displayName == 'Play Games Player'
                                        ? l10n.t('playGamesPlayer')
                                        : acc.displayName)
                                    : l10n.t('signInGuest'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: t.textPrimary,
                                ),
                              ),
                              Text(
                                acc.email ??
                                    (acc.isLocalPreview
                                        ? l10n.t('localProfilePreviewNote')
                                        : l10n.t('signInTitle')),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: t.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (acc.isSignedIn)
                          TextButton(
                            onPressed: () async {
                              await acc.signOutToGuest();
                              if (mounted) setState(() {});
                              widget.onChanged();
                            },
                            child: Text(l10n.t('signOut')),
                          ),
                      ],
                    ),
                    if (acc.isLocalPreview && !p.isMinorUser) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: t.slotBg.withAlpha(200),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: t.accent.withAlpha(80),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: t.accent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l10n.t('localProfilePreviewNote'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: t.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (!acc.isSignedIn && !p.isMinorUser) ...[
                      const SizedBox(height: 8),
                      FilledButton(
                        key: const ValueKey('signin_google_btn'),
                        onPressed: () async {
                          await acc.signInWithProvider(
                            target: AuthProviderType.google,
                            isMinorUser: p.isMinorUser,
                          );
                          SoundService.instance.playUiClick();
                          if (mounted) setState(() {});
                          widget.onChanged();
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1A1C1E),
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        child: _iconLabel(
                          Icons.account_circle_outlined,
                          l10n.t('signInGoogle'),
                          iconSize: 20,
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: () async {
                          await acc.signInWithProvider(
                            target: AuthProviderType.playGames,
                            isMinorUser: p.isMinorUser,
                          );
                          SoundService.instance.playUiClick();
                          if (mounted) setState(() {});
                          widget.onChanged();
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        child: _iconLabel(
                          Icons.sports_esports_rounded,
                          l10n.t('signInPlayGames'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: () => _promptEmailSignIn(l10n, t),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        child: _iconLabel(
                          Icons.email_outlined,
                          l10n.t('signInEmail'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Regional Privacy & Ads Consent Toggle (Strictly Locked OFF for Minors!)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: t.boardBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.t('personalizedAds'),
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: t.textPrimary,
                            ),
                          ),
                          if (p.isMinorUser)
                            Text(
                              l10n.t('minorPrivacyBadge'),
                              style: TextStyle(fontSize: 12, color: t.textMuted),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: p.personalizedAdsConsent,
                      activeThumbColor: t.accent,
                      onChanged: p.isMinorUser
                          ? null
                          : (val) {
                              setState(() => p.setPersonalizedAdsConsent(val));
                              widget.onChanged();
                            },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Offline-ready Privacy Policy & Data Deletion Guide (matches docs/*.html)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('privacy_policy_btn'),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          scrollable: true,
                          backgroundColor: t.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          title: Text(
                            l10n.t('privacyPolicy'),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: t.textPrimary,
                            ),
                          ),
                          content: Text(
                            l10n.t('privacyPolicySummary'),
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: t.textMuted,
                            ),
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: Text(l10n.t('close')),
                            ),
                          ],
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                      ),
                      child: _iconLabel(
                        Icons.privacy_tip_outlined,
                        l10n.t('privacyPolicy'),
                        iconSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('data_deletion_info_btn'),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          scrollable: true,
                          backgroundColor: t.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          title: Text(
                            l10n.t('dataDeletionInfo'),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: t.textPrimary,
                            ),
                          ),
                          content: Text(
                            l10n.t('dataDeletionSummary'),
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: t.textMuted,
                            ),
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: Text(l10n.t('close')),
                            ),
                          ],
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                      ),
                      child: _iconLabel(
                        Icons.info_outline_rounded,
                        l10n.t('dataDeletionInfo'),
                        iconSize: 16,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Open-Source Licenses (Flutter, Flame, Lato SIL-OFL, audioplayers, share_plus)
              OutlinedButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'ClearLane: Arrow Jam Puzzle',
                  applicationVersion: '1.5.2',
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                child: _iconLabel(
                  Icons.description_outlined,
                  l10n.t('openSourceLicenses'),
                ),
              ),

              const SizedBox(height: 8),

              // Mandatory Google Play Account & Data Deletion Button
              OutlinedButton(
                key: const ValueKey('delete_account_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF595E),
                  side: const BorderSide(color: Color(0xFFFF595E)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onPressed: () => _confirmDeleteAccount(l10n, t),
                child: _iconLabel(
                  Icons.delete_forever_rounded,
                  l10n.t('deleteAccount'),
                ),
              ),
            ],
          ),
        ),
      ),
          ],
        ),
      ),
    );
  }
}
