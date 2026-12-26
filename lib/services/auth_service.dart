// P-4.1 – FirebaseAuth sarmalayıcı servisi (lazy instance ve yetim hesap temizlik desteği)
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final FirebaseAuth? _authOverride;

  AuthService({FirebaseAuth? auth}) : _authOverride = auth;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

  Future<UserCredential> registerWithEmail({
    required String email,
    required String password,
  }) =>
      _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> deleteCurrentUser({String? expectedUid}) async {
    final user = _auth.currentUser;
    if (user == null) return;
    if (expectedUid != null && user.uid != expectedUid) return;
    await user.delete();
  }

  Future<void> signOut() => _auth.signOut();
}