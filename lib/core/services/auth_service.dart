import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../localization/app_localizations.dart';
import '../providers/firebase_status_provider.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());

final authStateProvider = StreamProvider<User?>((ref) {
  // Without Firebase (failed start-up, desktop) there is simply no user.
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(null);
  return ref.watch(authServiceProvider).authStateChanges;
});

final currentUidProvider = Provider<String>((ref) {
  final offlineMode = ref.watch(offlineModeProvider);
  if (offlineMode || !ref.watch(firebaseReadyProvider)) return 'local';
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user != null) return user.uid;
  try {
    return FirebaseAuth.instance.currentUser?.uid ?? 'local';
  } catch (_) {
    return 'local';
  }
});

class AuthService {
  // Looked up on use, so creating the service never throws when Firebase
  // could not be initialised.
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signInAnonymously(
      {required String displayName}) async {
    final credential = await _auth.signInAnonymously();
    await credential.user?.updateDisplayName(_cleanName(displayName));
    return credential;
  }

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || password.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-login-fields',
        message: 'E-posta ve şifre zorunlu.',
      );
    }
    return _auth.signInWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );
  }

  Future<UserCredential> createWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final cleanEmail = email.trim();
    final cleanPassword = password.trim();
    if (cleanEmail.isEmpty || cleanPassword.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-register-fields',
        message: 'E-posta ve şifre zorunlu.',
      );
    }
    if (cleanPassword.length < 6) {
      throw FirebaseAuthException(
        code: 'weak-password',
        message: 'Şifre en az 6 karakter olmalı.',
      );
    }
    final credential = await _auth.createUserWithEmailAndPassword(
      email: cleanEmail,
      password: cleanPassword,
    );
    await credential.user?.updateDisplayName(_cleanName(displayName));
    return credential;
  }

  Future<void> updateDisplayName(String displayName) async {
    await _auth.currentUser?.updateDisplayName(_cleanName(displayName));
    await _auth.currentUser?.reload();
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-email',
        message: 'E-posta zorunlu.',
      );
    }
    await _auth.sendPasswordResetEmail(email: cleanEmail);
  }

  Future<void> requestEmailChange(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-email',
        message: 'E-posta zorunlu.',
      );
    }
    await _auth.currentUser?.verifyBeforeUpdateEmail(cleanEmail);
  }

  Future<void> deleteCurrentAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final email = user.email;
    final cleanPassword = password?.trim();
    if (!user.isAnonymous &&
        email != null &&
        cleanPassword != null &&
        cleanPassword.isNotEmpty) {
      final credential = EmailAuthProvider.credential(
        email: email,
        password: cleanPassword,
      );
      await user.reauthenticateWithCredential(credential);
    }

    await user.delete();
  }

  Future<void> signOut() => _auth.signOut();

  String _cleanName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 'Oyuncu';
    return trimmed.length > 24 ? trimmed.substring(0, 24) : trimmed;
  }
}
