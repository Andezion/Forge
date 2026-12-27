import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../models/user.dart' as app_user;

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthService extends ChangeNotifier {
  final fb_auth.FirebaseAuth _auth = fb_auth.FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  fb_auth.User? _firebaseUser;

  AuthService() {
    _auth.userChanges().listen((u) {
      _firebaseUser = u;
      notifyListeners();
    });
  }

  fb_auth.User? get firebaseUser => _firebaseUser;

  Stream<fb_auth.User?> get userChanges => _auth.userChanges();

  Future<fb_auth.UserCredential> registerWithEmail({
    required String name,
    required String email,
    required String password,
    bool remember = false,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      _firebaseUser = cred.user;

      if (_firebaseUser != null) {
        await _firebaseUser!.updateDisplayName(name);

        final profile = {
          'id': _firebaseUser!.uid,
          'name': name,
          'nickname': name,
          'email': email.trim().toLowerCase(),
          'height': 0.0,
          'weight': 0.0,
          'exerciseMaxes': [],
          'overallRating': 0.0,
          'createdAt': DateTime.now().toIso8601String(),
          'lastWorkoutDate': null,
        };

        await _db.collection('users').doc(_firebaseUser!.uid).set(profile);

        if (remember) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('last_email', email);
          await prefs.setBool('remember_email', true);
        }
      }

      notifyListeners();
      return cred;
    } on fb_auth.FirebaseAuthException catch (e) {
      String message = L10n.current.errRegistrationFailed;
      if (e.code == 'weak-password') {
        message = L10n.current.errWeakPassword;
      } else if (e.code == 'email-already-in-use') {
        message = L10n.current.errEmailInUse;
      } else if (e.code == 'invalid-email') {
        message = L10n.current.errInvalidEmailAuth;
      }
      throw AuthException(message);
    }
  }

  Future<fb_auth.UserCredential> signInWithEmail({
    required String email,
    required String password,
    bool remember = false,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      _firebaseUser = cred.user;

      if (_firebaseUser != null) {
        final doc = await _db.collection('users').doc(_firebaseUser!.uid).get();
        if (!doc.exists) {
          await _db.collection('users').doc(_firebaseUser!.uid).set({
            'id': _firebaseUser!.uid,
            'name': _firebaseUser!.displayName ?? '',
            'nickname': _firebaseUser!.displayName ?? '',
            'email': email.trim().toLowerCase(),
            'height': 0.0,
            'weight': 0.0,
            'exerciseMaxes': [],
            'overallRating': 0.0,
            'createdAt': DateTime.now().toIso8601String(),
            'lastWorkoutDate': null,
          });
        }
      }

      if (remember) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_email', email);
        await prefs.setBool('remember_email', true);
      }

      notifyListeners();
      return cred;
    } on fb_auth.FirebaseAuthException catch (e) {
      String message = L10n.current.errSignInFailed;
      if (e.code == 'user-not-found') {
        message = L10n.current.errUserNotFound;
      } else if (e.code == 'wrong-password') {
        message = L10n.current.errWrongPassword;
      } else if (e.code == 'invalid-email') {
        message = L10n.current.errInvalidEmailAuth;
      } else if (e.code == 'user-disabled') {
        message = L10n.current.errUserDisabled;
      }
      throw AuthException(message);
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    _firebaseUser = null;
    notifyListeners();
  }

  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<app_user.User?> getUserProfile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return app_user.User.fromJson(doc.data()!);
  }
}
