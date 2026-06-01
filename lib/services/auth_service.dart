import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;
  bool get isLoggedIn => _auth.currentUser != null;

  Future<UserCredential> signUp({
    required String name,
    required String email,
    required String password,
    required String country,
    required String stateName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await credential.user?.updateDisplayName(name.trim());
    await _upsertUserDocument(
      credential.user!,
      name: name.trim(),
      country: country.trim(),
      stateName: stateName.trim(),
      isNewUser: true,
    );
    return credential;
  }

  Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    if (credential.user != null) {
      await _upsertUserDocument(credential.user!, isNewUser: false);
    }
    return credential;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> updateProfileDetails({
    required String name,
    required String country,
    required String stateName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await user.updateDisplayName(name.trim());
    await _firestore.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'email': user.email,
      'displayName': name.trim(),
      'fullName': name.trim(),
      'country': country.trim(),
      'state': stateName.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> logout() => _auth.signOut();

  Future<void> saveCalculation(Map<String, dynamic> calculation) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('calculations')
        .add({
      ...calculation,
      'createdAtServer': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteAccountAndData() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final calculations = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('calculations')
        .limit(200)
        .get();

    final batch = _firestore.batch();
    for (final doc in calculations.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_firestore.collection('users').doc(user.uid));
    await batch.commit();
    await user.delete();
  }

  Future<void> _upsertUserDocument(
    User user, {
    String? name,
    String? country,
    String? stateName,
    required bool isNewUser,
  }) async {
    final ref = _firestore.collection('users').doc(user.uid);
    final snapshot = await ref.get();
    final data = <String, dynamic>{
      'uid': user.uid,
      'email': user.email,
      'displayName': name ?? user.displayName,
      'fullName': name ?? user.displayName,
      'emailVerified': user.emailVerified,
      'lastLoginAt': FieldValue.serverTimestamp(),
      'authProvider': 'email_password',
      'sourceApp': 'SIP Global Calculator',
    };

    if (country != null && country.isNotEmpty) data['country'] = country;
    if (stateName != null && stateName.isNotEmpty) data['state'] = stateName;

    if (!snapshot.exists || isNewUser) {
      data.addAll({
        'createdAt': FieldValue.serverTimestamp(),
        'acceptedTerms': true,
      });
    }

    await ref.set(data, SetOptions(merge: true));
  }
}
