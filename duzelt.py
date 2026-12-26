def main():
    # AuthService - lazy FirebaseAuth.instance
    with open("lib/services/auth_service.dart", "w", encoding="utf-8") as f:
        f.write(r'''// P-4.1 – FirebaseAuth sarmalayıcı servisi (lazy instance)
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
  }) => _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> registerWithEmail({
    required String email,
    required String password,
  }) => _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  Future<void> signOut() => _auth.signOut();
}
''')
    print("[OK] lib/services/auth_service.dart")

    # Tüm repository'lerde FirebaseFirestore.instance'i lazy yap
    repos = [
        ("lib/repositories/auth_repository.dart", "final FirebaseFirestore _firestore;", "final FirebaseFirestore? _firestoreOverride;", "FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;", "_firestore = firestore ?? FirebaseFirestore.instance;", "_firestoreOverride = firestore;"),
        ("lib/repositories/admin_repository.dart", "final FirebaseFirestore _firestore;", "final FirebaseFirestore? _firestoreOverride;", "FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;", ": _firestore = firestore ?? FirebaseFirestore.instance;", ": _firestoreOverride = firestore;"),
        ("lib/repositories/finance_repository.dart", "final FirebaseFirestore _firestore;", "final FirebaseFirestore? _firestoreOverride;", "FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;", ": _firestore = firestore ?? FirebaseFirestore.instance;", ": _firestoreOverride = firestore;"),
        ("lib/repositories/maintenance_repository.dart", "final FirebaseFirestore _firestore;", "final FirebaseFirestore? _firestoreOverride;", "FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;", ": _firestore = firestore ?? FirebaseFirestore.instance;", ": _firestoreOverride = firestore;"),
        ("lib/repositories/community_repository.dart", "final FirebaseFirestore _firestore;", "final FirebaseFirestore? _firestoreOverride;", "FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;", ": _firestore = firestore ?? FirebaseFirestore.instance;", ": _firestoreOverride = firestore;"),
        ("lib/repositories/notification_repository.dart", "final FirebaseFirestore _firestore;", "final FirebaseFirestore? _firestoreOverride;", "FirebaseFirestore get _firestore => _firestoreOverride ?? FirebaseFirestore.instance;", ": _firestore = firestore ?? FirebaseFirestore.instance;", ": _firestoreOverride = firestore;"),
    ]

    for path, old_field, new_field, getter, old_init, new_init in repos:
        with open(path, "r", encoding="utf-8") as f:
            content = f.read()
        content = content.replace(old_field, f"{new_field}\n  {getter}")
        content = content.replace(old_init, new_init)
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        print(f"[OK] {path}")

    print("\nTum servis ve repository siniflari lazy yapildi! Simdi 'flutter test' calistirabilirsin.")

if __name__ == "__main__":
    main()