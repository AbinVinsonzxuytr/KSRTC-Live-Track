import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  String _buildEmail({
    required String loginId,
    required String role,
  }) {
    final safeId = loginId.trim().toLowerCase().replaceAll(' ', '');
    return '$safeId@$role.ksrtc.app';
  }

  Future<Map<String, dynamic>> signUpConductor({
    required String name,
    required String phone,
    required String conductorId,
    required String password,
  }) async {
    final email = _buildEmail(loginId: conductorId, role: 'conductor');

    final existing = await _firestore
        .collection('users')
        .where('loginId', isEqualTo: conductorId.trim())
        .where('role', isEqualTo: 'conductor')
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      throw Exception('Conductor ID already exists');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    final uid = credential.user!.uid;

    await _firestore.collection('users').doc(uid).set({
      'uid': uid,
      'role': 'conductor',
      'name': name.trim(),
      'phone': phone.trim(),
      'loginId': conductorId.trim(),
      'email': email,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return {
      'uid': uid,
      'role': 'conductor',
      'name': name.trim(),
      'phone': phone.trim(),
      'loginId': conductorId.trim(),
      'email': email,
    };
  }

  Future<Map<String, dynamic>> signUpPassenger({
    required String name,
    required String phone,
    required String passengerId,
    required String password,
  }) async {
    final email = _buildEmail(loginId: passengerId, role: 'passenger');

    final existing = await _firestore
        .collection('users')
        .where('loginId', isEqualTo: passengerId.trim())
        .where('role', isEqualTo: 'passenger')
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      throw Exception('Passenger ID already exists');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    final uid = credential.user!.uid;

    await _firestore.collection('users').doc(uid).set({
      'uid': uid,
      'role': 'passenger',
      'name': name.trim(),
      'phone': phone.trim(),
      'loginId': passengerId.trim(),
      'email': email,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return {
      'uid': uid,
      'role': 'passenger',
      'name': name.trim(),
      'phone': phone.trim(),
      'loginId': passengerId.trim(),
      'email': email,
    };
  }

  Future<Map<String, dynamic>> loginConductor({
    required String conductorId,
    required String password,
  }) async {
    final email = _buildEmail(loginId: conductorId, role: 'conductor');

    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final uid = credential.user!.uid;

    final doc = await _firestore.collection('users').doc(uid).get();

    if (!doc.exists) {
      throw Exception('Conductor profile not found');
    }

    final data = doc.data()!;
    if (data['role'] != 'conductor') {
      throw Exception('This is not a conductor account');
    }

    return data;
  }

  Future<Map<String, dynamic>> loginPassenger({
    required String passengerId,
    required String password,
  }) async {
    final email = _buildEmail(loginId: passengerId, role: 'passenger');

    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final uid = credential.user!.uid;

    final doc = await _firestore.collection('users').doc(uid).get();

    if (!doc.exists) {
      throw Exception('Passenger profile not found');
    }

    final data = doc.data()!;
    if (data['role'] != 'passenger') {
      throw Exception('This is not a passenger account');
    }

    return data;
  }

  Future<Map<String, dynamic>?> getCurrentUserData() async {
    final user = currentUser;
    if (user == null) return null;

    final doc = await _firestore.collection('users').doc(user.uid).get();
    if (!doc.exists) return null;
    return doc.data();
  }

  Future<void> logout() async {
    await _auth.signOut();
  }
}
