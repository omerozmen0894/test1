import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/progress_model.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/maze_model.dart';
import '../../core/models/theme_model.dart';
import '../../core/providers/isar_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/custom_maze_service.dart';
import '../../core/services/progress_service.dart';
import '../../core/services/sound_service.dart';
import '../../core/services/streak_service.dart';
import '../../core/services/wallet_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../game/game_provider.dart';
import '../game/maze_painter.dart';

String _tr(BuildContext context, String tr, String en) =>
    context.l10n.isTr ? tr : en;

void _snack(BuildContext context, String text, {bool good = true}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: good ? GameColors.panelLight : GameColors.red,
      content: Text(text, style: GameText.label(14)),
    ));
}

String _themeName(BuildContext context, MazeTheme theme) {
  if (context.l10n.isTr) return theme.name;
  return switch (theme.id) {
    'classic' => 'Classic',
    'ocean' => 'Ocean',
    'forest' => 'Forest',
    'midnight' => 'Midnight',
    'sunset' => 'Sunset',
    'neon' => 'Neon',
    _ => theme.name,
  };
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final l10n = context.l10n;
    final offlineMode = ref.watch(offlineModeProvider);
    final languageCode = ref.watch(languageCodeProvider) ?? 'system';
    final coins = ref.watch(coinBalanceProvider).valueOrNull ?? 0;

    return GameScaffold(
      title: l10n.t('settings').toUpperCase(),
      actions: [CoinPill(coins: coins)],
      body: settings.when(
        loading: () => const Center(
            child: CircularProgressIndicator(color: GameColors.yellow)),
        error: (error, _) => Center(
            child: Text('$error', style: GameText.body(14))),
        data: (value) {
          final name = user?.displayName?.trim().isNotEmpty == true
              ? user!.displayName!
              : value.displayName;
          final signedIn = user != null && !offlineMode;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                    16, 6, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  // ---------------------------------------------- profile
                  GamePanel(
                    padding: const EdgeInsets.all(14),
                    gradient: LinearGradient(colors: [
                      GameColors.pink.withValues(alpha: 0.85),
                      GameColors.purple.withValues(alpha: 0.85),
                    ]),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: Colors.white,
                          child: Text(
                            name.isEmpty
                                ? '?'
                                : name.characters.first.toUpperCase(),
                            style: GameText.display(28, color: GameColors.pink),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GameText.display(22)),
                              Text(
                                offlineMode || user == null
                                    ? l10n.t('local_player')
                                    : user.isAnonymous
                                        ? l10n.t('guest_account')
                                        : (user.email ?? l10n.t('no_email')),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GameText.label(13,
                                    color: Colors.white.withValues(alpha: 0.85)),
                              ),
                            ],
                          ),
                        ),
                        GameIconButton(
                          icon: Icons.edit_rounded,
                          color: Colors.white,
                          iconColor: GameColors.pink,
                          size: 42,
                          tooltip: _tr(context, 'Adı değiştir', 'Change name'),
                          onPressed: () => _changeDisplayName(context, ref),
                        ),
                      ],
                    ),
                  ),
                  if (offlineMode) ...[
                    const SizedBox(height: 10),
                    _SettingsRow(
                      icon: Icons.cloud_sync_rounded,
                      color: GameColors.cyan,
                      title: l10n.t('sign_in'),
                      subtitle: l10n.t('offline_note'),
                      onTap: () async {
                        await ref
                            .read(offlineModeProvider.notifier)
                            .setOfflineMode(false);
                        ref.invalidate(authStateProvider);
                        if (context.mounted) {
                          Navigator.of(context)
                              .popUntil((route) => route.isFirst);
                        }
                      },
                    ),
                  ],

                  // ------------------------------------------ sound & feel
                  _SectionTitle(_tr(context, 'Oyun', 'Game')),
                  GamePanel(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        _ToggleRow(
                          icon: value.soundEnabled
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                          color: GameColors.orange,
                          title: l10n.t('sound'),
                          value: value.soundEnabled,
                          onChanged: (v) async {
                            await ref
                                .read(settingsProvider.notifier)
                                .setSoundEnabled(v);
                            if (v) {
                              await ref
                                  .read(soundServiceProvider)
                                  .play(SoundCue.coin);
                            }
                          },
                        ),
                        const _RowDivider(),
                        _ToggleRow(
                          icon: Icons.vibration_rounded,
                          color: GameColors.pink,
                          title: l10n.t('haptics'),
                          value: value.hapticsEnabled,
                          onChanged: (v) {
                            GameHaptics.enabled = v;
                            if (v) GameHaptics.medium();
                            ref
                                .read(settingsProvider.notifier)
                                .setHapticsEnabled(v);
                          },
                        ),
                      ],
                    ),
                  ),

                  // ------------------------------------------------ language
                  _SectionTitle(_tr(context, 'Dil', 'Language')),
                  Row(
                    children: [
                      for (final option in [
                        ('system', l10n.t('system_language')),
                        ('tr', 'Türkçe'),
                        ('en', 'English'),
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GameButton(
                              onPressed: () => ref
                                  .read(languageCodeProvider.notifier)
                                  .setLanguage(option.$1),
                              color: languageCode == option.$1
                                  ? GameColors.yellow
                                  : GameColors.panelLight,
                              height: 48,
                              depth: 4,
                              radius: 16,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  option.$2,
                                  style: GameText.label(14,
                                      color: languageCode == option.$1
                                          ? GameColors.ink
                                          : Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),

                  // ------------------------------------------------- themes
                  _SectionTitle(l10n.t('theme')),
                  _CoinShopCard(
                    coins: coins,
                    premiumUnlocked: value.premiumUnlocked,
                  ),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.78,
                    children: [
                      for (final theme in AppThemes.all)
                        _ThemeCard(
                          theme: theme,
                          selected: value.themeId == theme.id,
                          locked: theme.isPremium && !value.premiumUnlocked,
                          onTap: theme.isPremium && !value.premiumUnlocked
                              ? () => _snack(
                                  context,
                                  _tr(
                                      context,
                                      'Bu tema 250 jetonla açılır.',
                                      'Unlock this theme for 250 coins.'),
                                  good: false)
                              : () {
                                  GameHaptics.selection();
                                  ref
                                      .read(settingsProvider.notifier)
                                      .setTheme(theme.id);
                                },
                        ),
                    ],
                  ),

                  // ------------------------------------------------ account
                  _SectionTitle(_tr(context, 'Hesap', 'Account')),
                  GamePanel(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        _SettingsRow(
                          icon: Icons.alternate_email_rounded,
                          color: GameColors.sky,
                          title: _tr(context, 'E-postayı değiştir',
                              'Change email'),
                          subtitle: _tr(
                              context,
                              'Yeni adrese doğrulama bağlantısı gider.',
                              'A verification link is sent to the new address.'),
                          flat: true,
                          onTap: signedIn && !user.isAnonymous
                              ? () =>
                                  _requestEmailChange(context, ref, user.email)
                              : null,
                        ),
                        const _RowDivider(),
                        _SettingsRow(
                          icon: Icons.lock_reset_rounded,
                          color: GameColors.purple,
                          title: _tr(context, 'Şifre sıfırlama e-postası',
                              'Password reset email'),
                          flat: true,
                          onTap: signedIn && user.email?.isNotEmpty == true
                              ? () =>
                                  _sendPasswordReset(context, ref, user.email!)
                              : null,
                        ),
                        const _RowDivider(),
                        _SettingsRow(
                          icon: Icons.logout_rounded,
                          color: GameColors.orange,
                          title: l10n.t('logout'),
                          subtitle: _tr(context, 'Giriş ekranına dön.',
                              'Return to sign in.'),
                          flat: true,
                          onTap: () => _signOut(context, ref),
                        ),
                        const _RowDivider(),
                        _SettingsRow(
                          icon: Icons.delete_forever_rounded,
                          color: GameColors.red,
                          title: _tr(context, 'Hesabı sil', 'Delete account'),
                          subtitle: _tr(
                              context,
                              'Hesap ve bu cihazdaki veriler silinir.',
                              'Deletes the account and data on this device.'),
                          danger: true,
                          flat: true,
                          onTap: signedIn
                              ? () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const AccountDeletionScreen(),
                                    ),
                                  )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(offlineModeProvider.notifier).setOfflineMode(false);
    try {
      await ref.read(authServiceProvider).signOut();
    } catch (_) {
      // No Firebase session to end (offline start-up).
    }
    ref.invalidate(authStateProvider);
    ref.invalidate(settingsProvider);
    ref.invalidate(completedLevelsProvider);
    if (!context.mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _changeDisplayName(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authServiceProvider);
    final settings = ref.read(settingsProvider).valueOrNull;
    final controller = TextEditingController(
      text: _safeCurrentName(auth) ?? settings?.displayName ?? 'Oyuncu',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr(context, 'Oyuncu adı', 'Player name')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: InputDecoration(
              labelText: _tr(context, 'Yeni ad', 'New name')),
          onSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(_tr(context, 'Kaydet', 'Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    try {
      // Offline players have no Firebase account; keep the name locally.
      if (_safeCurrentName(auth) != null || _hasFirebaseUser(auth)) {
        await auth.updateDisplayName(name);
      }
      await ref.read(settingsProvider.notifier).setDisplayName(name.trim());
      ref.invalidate(authStateProvider);
      if (!context.mounted) return;
      _snack(context, _tr(context, 'Oyuncu adı güncellendi.', 'Name updated.'));
    } catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  static bool _hasFirebaseUser(AuthService auth) {
    try {
      return auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  static String? _safeCurrentName(AuthService auth) {
    try {
      final name = auth.currentUser?.displayName;
      return name == null || name.trim().isEmpty ? null : name;
    } catch (_) {
      return null;
    }
  }

  Future<void> _requestEmailChange(
    BuildContext context,
    WidgetRef ref,
    String? currentEmail,
  ) async {
    final controller = TextEditingController(text: currentEmail ?? '');
    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr(context, 'E-postayı değiştir', 'Change email')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
              labelText: _tr(context, 'Yeni e-posta', 'New email')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(_tr(context, 'Bağlantı gönder', 'Send link')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (email == null || email.trim().isEmpty) return;
    try {
      await ref.read(authServiceProvider).requestEmailChange(email);
      if (!context.mounted) return;
      _snack(
          context,
          _tr(context, 'Doğrulama bağlantısı yeni e-postana gönderildi.',
              'A verification link was sent to your new email.'));
    } catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  Future<void> _sendPasswordReset(
    BuildContext context,
    WidgetRef ref,
    String email,
  ) async {
    try {
      await ref.read(authServiceProvider).sendPasswordResetEmail(email);
      if (!context.mounted) return;
      _snack(
          context,
          _tr(context, 'Şifre sıfırlama e-postası gönderildi.',
              'Password reset email sent.'));
    } catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  void _showError(BuildContext context, Object error) {
    final text = error.toString();
    final message = text.contains('requires-recent-login')
        ? _tr(context, 'Bu işlem için yeniden giriş yapman gerekiyor.',
            'Please sign in again to do this.')
        : text.contains('invalid-email')
            ? _tr(context, 'E-posta adresi geçersiz.', 'Invalid email address.')
            : text.contains('missing-email')
                ? _tr(context, 'E-posta zorunlu.', 'Email is required.')
                : text.contains('network')
                    ? _tr(context, 'İnternet bağlantını kontrol et.',
                        'Check your internet connection.')
                    : _tr(context, 'İşlem tamamlanamadı.',
                        'Could not complete the action.');
    _snack(context, message, good: false);
  }
}

// ─── Building blocks ─────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(text.toUpperCase(),
          style: GameText.title(15, color: GameColors.textSoft)),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) => Divider(
        height: 1,
        indent: 64,
        color: Colors.white.withValues(alpha: 0.08),
      );
}

class _IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _IconBadge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: GameColors.edgeOf(color), offset: const Offset(0, 3)),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool danger;
  final bool flat;

  const _SettingsRow({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.onTap,
    this.danger = false,
    this.flat = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final row = InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            _IconBadge(icon: icon, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: GameText.label(15,
                          color: danger ? GameColors.red : Colors.white)),
                  if (subtitle != null)
                    Text(subtitle!, style: GameText.body(12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: GameColors.textMuted),
          ],
        ),
      ),
    );
    final child = Opacity(opacity: enabled ? 1 : 0.45, child: row);
    if (flat) return Material(type: MaterialType.transparency, child: child);
    return GamePanel(
      padding: EdgeInsets.zero,
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          _IconBadge(icon: icon, color: color),
          const SizedBox(width: 14),
          Expanded(child: Text(title, style: GameText.label(16))),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: GameColors.mint,
            inactiveThumbColor: Colors.white70,
            inactiveTrackColor: Colors.black26,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  final MazeTheme theme;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  const _ThemeCard({
    required this.theme,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected
              ? GameColors.yellow.withValues(alpha: 0.18)
              : Colors.black.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? GameColors.yellow : Colors.white24,
            width: selected ? 3 : 1.5,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: CustomPaint(
                      painter: MazePainter(
                        gameState: GameState.initial(_previewMaze).copyWith(
                          path: const [
                            Cell(2, 0),
                            Cell(1, 0),
                            Cell(1, 1),
                            Cell(1, 2),
                          ],
                        ),
                        theme: theme,
                        isDark: true,
                        bonusCells: {const Cell(0, 2)},
                      ),
                    ),
                  ),
                  if (locked)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.lock_rounded,
                          color: Colors.white, size: 30),
                    ),
                  if (selected)
                    const Positioned(
                      right: 0,
                      top: 0,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: GameColors.yellow,
                        child: Icon(Icons.check_rounded,
                            size: 16, color: GameColors.ink),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('${theme.emoji} ${_themeName(context, theme)}',
                  style: GameText.label(13)),
            ),
          ],
        ),
      ),
    );
  }
}

const _previewMaze = MazeConfig(
  size: 3,
  start: Cell(2, 0),
  end: Cell(0, 2),
  walls: [],
  levelNumber: 0,
);

class _CoinShopCard extends ConsumerWidget {
  static const unlockCost = 250;

  final int coins;
  final bool premiumUnlocked;

  const _CoinShopCard({
    required this.coins,
    required this.premiumUnlocked,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canUnlock = coins >= unlockCost && !premiumUnlocked;
    return GamePanel(
      padding: const EdgeInsets.all(14),
      gradient: LinearGradient(colors: [
        GameColors.orange.withValues(alpha: 0.9),
        GameColors.pink.withValues(alpha: 0.85),
      ]),
      child: Row(
        children: [
          Icon(
            premiumUnlocked ? Icons.verified_rounded : Icons.palette_rounded,
            color: Colors.white,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_tr(context, 'Tema marketi', 'Theme shop'),
                    style: GameText.display(20)),
                Text(
                  premiumUnlocked
                      ? _tr(context, 'Premium temalar açık!',
                          'Premium themes unlocked!')
                      : _tr(
                          context,
                          'Orman, Gece Yarısı, Gün Batımı ve Neon temalarını aç.',
                          'Unlock Forest, Midnight, Sunset and Neon.'),
                  style: GameText.label(12.5,
                      color: Colors.white.withValues(alpha: 0.9)),
                ),
              ],
            ),
          ),
          if (!premiumUnlocked) ...[
            const SizedBox(width: 8),
            GameButton(
              onPressed: () async {
                if (!canUnlock) {
                  _snack(
                      context,
                      _tr(context, 'Yeterli jetonun yok. Bölüm geçerek kazan!',
                          'Not enough coins. Win levels to earn more!'),
                      good: false);
                  return;
                }
                final uid = ref.read(currentUidProvider);
                final spent =
                    await ref.read(walletServiceProvider).spend(uid, unlockCost);
                if (!spent) return;
                await ref
                    .read(settingsProvider.notifier)
                    .setPremiumUnlocked(true);
                ref.invalidate(coinBalanceProvider);
                unawaited(ref.read(soundServiceProvider).play(SoundCue.win));
                if (!context.mounted) return;
                _snack(context,
                    _tr(context, 'Premium temalar açıldı!', 'Premium themes unlocked!'));
              },
              color: canUnlock ? GameColors.yellow : GameColors.panelLight,
              height: 52,
              radius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CoinIcon(size: 20),
                  const SizedBox(width: 4),
                  Text('$unlockCost',
                      style: GameText.display(18,
                          color: canUnlock ? GameColors.ink : Colors.white)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Account deletion ────────────────────────────────────────────────────────

class AccountDeletionScreen extends ConsumerStatefulWidget {
  const AccountDeletionScreen({super.key});

  @override
  ConsumerState<AccountDeletionScreen> createState() =>
      _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends ConsumerState<AccountDeletionScreen> {
  final _passwordCtrl = TextEditingController();
  var _confirmed = false;
  var _loading = false;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).valueOrNull;
    final needsPassword = user != null && !user.isAnonymous;
    final canDelete = _confirmed &&
        !_loading &&
        (!needsPassword || _passwordCtrl.text.trim().isNotEmpty);

    return GameScaffold(
      title: _tr(context, 'HESABI SİL', 'DELETE ACCOUNT'),
      accent: GameColors.red,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GamePanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: GameColors.red, size: 48),
                    const SizedBox(height: 10),
                    Text(
                      _tr(context, 'Hesabını kalıcı olarak sil',
                          'Delete your account permanently'),
                      style: GameText.display(24),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _tr(
                          context,
                          'Bu işlem Firebase hesabını, bu cihazdaki bölüm ilerlemeni, yıldızlarını, günlük seri kayıtlarını, ayarlarını ve oluşturduğun labirentleri siler.',
                          'This deletes your Firebase account and, on this device, your level progress, stars, streak, settings and the mazes you made.'),
                      style: GameText.body(14.5),
                    ),
                    const SizedBox(height: 18),
                    if (needsPassword) ...[
                      TextField(
                        controller: _passwordCtrl,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: _tr(context, 'Şifre', 'Password'),
                          prefixIcon: const Icon(Icons.lock_rounded),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 10),
                    ],
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _confirmed,
                      activeColor: GameColors.red,
                      onChanged: _loading
                          ? null
                          : (value) =>
                              setState(() => _confirmed = value ?? false),
                      title: Text(
                        _tr(context, 'Bu işlemin geri alınamayacağını anlıyorum.',
                            'I understand this cannot be undone.'),
                        style: GameText.label(14),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    const SizedBox(height: 12),
                    GameButton(
                      onPressed: canDelete ? () => _deleteAccount(user) : null,
                      color: GameColors.red,
                      height: 56,
                      child: _loading
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 3, color: Colors.white),
                            )
                          : Text(
                              _tr(context, 'Hesabımı sil', 'Delete my account'),
                              style: GameText.display(20)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteAccount(User? user) async {
    if (user == null) return;
    setState(() => _loading = true);
    final uid = user.uid;
    try {
      await ref.read(authServiceProvider).deleteCurrentAccount(
            password: _passwordCtrl.text,
          );
      await _deleteLocalUserData(uid);
      ref.invalidate(authStateProvider);
      ref.invalidate(settingsProvider);
      ref.invalidate(completedLevelsProvider);
      ref.invalidate(levelStarsProvider);
      ref.invalidate(dailyStatusProvider);
      ref.invalidate(streakDataProvider);
      ref.invalidate(savedMazesProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final text = _tr(context, 'Hesap silindi.', 'Account deleted.');
      Navigator.of(context).popUntil((route) => route.isFirst);
      messenger.showSnackBar(SnackBar(content: Text(text)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showDeleteError(context, error);
    }
  }

  Future<void> _deleteLocalUserData(String uid) async {
    await deleteCompletedLevelFallback(uid);
    await deleteAllCompletedLevelFallback();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((key) =>
              key.contains(uid) || key == 'wrapMaze.stars.v1.device')
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {}
    final isar = ref.read(isarProvider);
    if (isar == null) return;
    await isar.writeTxn(() async {
      final levelIds =
          (await isar.levelProgress.filter().uidEqualTo(uid).findAll())
              .map((item) => item.id)
              .toList();
      final dailyIds =
          (await isar.dailyRecords.filter().uidEqualTo(uid).findAll())
              .map((item) => item.id)
              .toList();
      final streakIds =
          (await isar.streakRecords.filter().uidEqualTo(uid).findAll())
              .map((item) => item.id)
              .toList();
      final customIds =
          (await isar.customLevels.filter().uidEqualTo(uid).findAll())
              .map((item) => item.id)
              .toList();
      final settingsIds =
          (await isar.appSettings.filter().uidEqualTo(uid).findAll())
              .map((item) => item.id)
              .toList();

      await isar.levelProgress.deleteAll(levelIds);
      await isar.dailyRecords.deleteAll(dailyIds);
      await isar.streakRecords.deleteAll(streakIds);
      await isar.customLevels.deleteAll(customIds);
      await isar.appSettings.deleteAll(settingsIds);
    });
  }

  void _showDeleteError(BuildContext context, Object error) {
    final text = error.toString();
    final message = text.contains('requires-recent-login')
        ? _tr(context, 'Güvenlik için tekrar giriş yapıp yeniden dene.',
            'For security, sign in again and retry.')
        : text.contains('wrong-password') || text.contains('invalid-credential')
            ? _tr(context, 'Şifre hatalı.', 'Wrong password.')
            : _tr(context, 'Hesap silinemedi.', 'Could not delete the account.');
    _snack(context, message, good: false);
  }
}
