import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/providers/firebase_status_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/progress_service.dart';
import '../../core/services/streak_service.dart';
import '../../core/services/wallet_service.dart';
import '../../core/ui/game_theme.dart';
import '../../core/ui/game_widgets.dart';
import '../game/game_provider.dart';
import '../home/home_screen.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final firebaseReady = ref.watch(firebaseReadyProvider);
    final offlineMode = ref.watch(offlineModeProvider);
    if (!firebaseReady || offlineMode) {
      return const _UserProgressScope(uid: 'local', child: HomeScreen());
    }

    final authState = ref.watch(authStateProvider);
    return authState.when(
      loading: () => const GameLoadingScreen(),
      error: (error, _) =>
          const _UserProgressScope(uid: 'local', child: HomeScreen()),
      data: (user) => user == null
          ? const AuthScreen()
          : _UserProgressScope(uid: user.uid, child: const HomeScreen()),
    );
  }
}

class _UserProgressScope extends ConsumerStatefulWidget {
  final String uid;
  final Widget child;

  const _UserProgressScope({required this.uid, required this.child});

  @override
  ConsumerState<_UserProgressScope> createState() => _UserProgressScopeState();
}

class _UserProgressScopeState extends ConsumerState<_UserProgressScope> {
  var _ready = false;

  @override
  void initState() {
    super.initState();
    // Providers must not be touched while the widget is still being
    // inserted; doing so used to leave debug builds stuck on a spinner.
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncUserProgress());
  }

  @override
  void didUpdateWidget(covariant _UserProgressScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _ready = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncUserProgress());
    }
  }

  void _syncUserProgress() {
    if (!mounted) return;
    ref.invalidate(completedLevelsProvider);
    ref.invalidate(levelStarsProvider);
    ref.invalidate(dailyStatusProvider);
    ref.invalidate(coinBalanceProvider);
    ref.invalidate(streakDataProvider);
    ref.invalidate(settingsProvider);
    setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const GameLoadingScreen();
    return widget.child;
  }
}

class AuthScreen extends ConsumerStatefulWidget {
  final String? initialError;
  const AuthScreen({super.key, this.initialError});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static const _lastEmailKey = 'wrapMaze.lastEmail';
  static const _lastNameKey = 'wrapMaze.lastName';

  final _nameCtrl = TextEditingController(text: 'Oyuncu');
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  var _isRegister = false;
  var _loading = false;
  var _hidePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
    _loadRememberedLogin();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadRememberedLogin() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final lastEmail = prefs.getString(_lastEmailKey);
    final lastName = prefs.getString(_lastNameKey);
    if (lastEmail != null && _emailCtrl.text.isEmpty) {
      _emailCtrl.text = lastEmail;
    }
    if (lastName != null && lastName.trim().isNotEmpty) {
      _nameCtrl.text = lastName;
    }
  }

  Future<void> _rememberLogin({String? email, String? name}) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanEmail = email?.trim();
    final cleanName = name?.trim();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      await prefs.setString(_lastEmailKey, cleanEmail);
    }
    if (cleanName != null && cleanName.isNotEmpty) {
      await prefs.setString(_lastNameKey, cleanName);
    }
  }

  Future<void> _sendPasswordReset() async {
    final service = ref.read(authServiceProvider);
    final tr = context.l10n.isTr;
    await _run(() async {
      await service.sendPasswordResetEmail(_emailCtrl.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr
              ? 'Şifre sıfırlama bağlantısı e-postana gönderildi.'
              : 'A password reset link was sent to your email.'),
        ),
      );
    });
  }

  Future<void> _submit() async {
    final service = ref.read(authServiceProvider);
    await _run(() async {
      if (_isRegister) {
        await service.createWithEmail(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
          displayName: _nameCtrl.text,
        );
        await _rememberLogin(email: _emailCtrl.text, name: _nameCtrl.text);
      } else {
        await service.signInWithEmail(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
        await _rememberLogin(email: _emailCtrl.text);
      }
      await ref.read(offlineModeProvider.notifier).setOfflineMode(false);
    });
  }

  Future<void> _guest() async {
    final service = ref.read(authServiceProvider);
    await _run(() async {
      await service.signInAnonymously(displayName: _nameCtrl.text);
      await _rememberLogin(name: _nameCtrl.text);
      await ref.read(offlineModeProvider.notifier).setOfflineMode(false);
    });
  }

  Future<void> _offline() async {
    await _rememberLogin(name: _nameCtrl.text);
    await ref.read(offlineModeProvider.notifier).setOfflineMode(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gameOverlayStyle,
      child: Scaffold(
        backgroundColor: GameColors.bgBottom,
        body: GameBackground(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OutlinedTitle('WRAP', size: 58),
                      Transform.translate(
                        offset: const Offset(0, -18),
                        child: const OutlinedTitle(
                          'MAZE',
                          size: 58,
                          colors: [Color(0xFFFFD6EC), GameColors.pink],
                        ),
                      ),
                      Text(
                        l10n.t('sign_in_pitch'),
                        textAlign: TextAlign.center,
                        style: GameText.label(15, color: GameColors.textSoft),
                      ),
                      const SizedBox(height: 18),
                      GamePanel(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                for (final register in const [false, true])
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                          right: register ? 0 : 8),
                                      child: GameButton(
                                        onPressed: _loading
                                            ? null
                                            : () => setState(() {
                                                  _isRegister = register;
                                                  _error = null;
                                                }),
                                        color: _isRegister == register
                                            ? GameColors.yellow
                                            : GameColors.panelLight,
                                        height: 46,
                                        depth: 4,
                                        radius: 16,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            register
                                                ? l10n.t('register')
                                                : l10n.t('sign_in'),
                                            style: GameText.title(15,
                                                color: _isRegister == register
                                                    ? GameColors.ink
                                                    : Colors.white),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              child: _isRegister
                                  ? Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: TextField(
                                        controller: _nameCtrl,
                                        textInputAction: TextInputAction.next,
                                        maxLength: 24,
                                        decoration: InputDecoration(
                                          labelText: l10n.t('player_name'),
                                          counterText: '',
                                          prefixIcon:
                                              const Icon(Icons.person_rounded),
                                        ),
                                      ),
                                    )
                                  : const SizedBox(width: double.infinity),
                            ),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              decoration: InputDecoration(
                                labelText: l10n.t('email'),
                                prefixIcon: const Icon(Icons.mail_rounded),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passwordCtrl,
                              obscureText: _hidePassword,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _loading ? null : _submit(),
                              decoration: InputDecoration(
                                labelText: l10n.t('password'),
                                prefixIcon: const Icon(Icons.lock_rounded),
                                suffixIcon: IconButton(
                                  icon: Icon(_hidePassword
                                      ? Icons.visibility_rounded
                                      : Icons.visibility_off_rounded),
                                  onPressed: () => setState(
                                      () => _hidePassword = !_hidePassword),
                                ),
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: GameColors.red.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: GameColors.red
                                          .withValues(alpha: 0.6)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.error_rounded,
                                        color: GameColors.red),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(_error!,
                                          style: GameText.label(13.5)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            GameButton(
                              onPressed: _loading ? null : _submit,
                              height: 58,
                              glow: true,
                              child: _loading
                                  ? const SizedBox.square(
                                      dimension: 24,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 3,
                                          color: GameColors.ink),
                                    )
                                  : Text(
                                      (_isRegister
                                              ? l10n.t('register')
                                              : l10n.t('sign_in'))
                                          .toUpperCase(),
                                      style: GameText.display(22,
                                          color: GameColors.ink),
                                    ),
                            ),
                            if (!_isRegister)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed:
                                      _loading ? null : _sendPasswordReset,
                                  child: Text(l10n.t('forgot_password')),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: GameButton(
                              onPressed: _loading ? null : _guest,
                              color: GameColors.sky,
                              height: 54,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.person_outline_rounded,
                                        color: Colors.white),
                                    const SizedBox(width: 6),
                                    Text(l10n.t('guest'),
                                        style: GameText.title(15)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GameButton(
                              onPressed: _loading ? null : _offline,
                              color: GameColors.mint,
                              height: 54,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.wifi_off_rounded,
                                        color: GameColors.ink),
                                    const SizedBox(width: 6),
                                    Text(l10n.t('offline_play'),
                                        style: GameText.title(15,
                                            color: GameColors.ink)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.t('offline_note'),
                        textAlign: TextAlign.center,
                        style: GameText.body(12.5, color: GameColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    final tr = context.l10n.isTr;
    String pick(String t, String e) => tr ? t : e;
    if (text.contains('email-already-in-use')) {
      return pick('Bu e-posta zaten kayıtlı.', 'This email is already registered.');
    }
    if (text.contains('invalid-email')) {
      return pick('E-posta adresi geçersiz.', 'Invalid email address.');
    }
    if (text.contains('weak-password')) {
      return pick('Şifre en az 6 karakter olmalı.',
          'The password must be at least 6 characters.');
    }
    if (text.contains('missing-email')) {
      return pick('E-posta zorunlu.', 'Email is required.');
    }
    if (text.contains('user-not-found')) {
      return pick('Bu e-posta ile hesap yok.', 'No account with this email.');
    }
    if (text.contains('too-many-requests')) {
      return pick('Çok fazla deneme yapıldı. Biraz sonra tekrar dene.',
          'Too many attempts. Try again later.');
    }
    if (text.contains('missing-login-fields') ||
        text.contains('missing-register-fields')) {
      return pick('E-posta ve şifre zorunlu.', 'Email and password are required.');
    }
    if (text.contains('wrong-password') ||
        text.contains('invalid-credential')) {
      return pick('E-posta veya şifre hatalı.', 'Wrong email or password.');
    }
    if (text.contains('network')) {
      return pick('İnternet bağlantını kontrol et.',
          'Check your internet connection.');
    }
    return pick('Bir sorun oluştu. Tekrar dene.',
        'Something went wrong. Please try again.');
  }
}
