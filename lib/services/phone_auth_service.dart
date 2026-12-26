import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class PhoneAuthException implements Exception {
  const PhoneAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class PhoneAuthGateway {
  Future<void> sendCode({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function() onVerificationCompleted,
    required void Function(String message) onError,
  });

  Future<void> verifyCode({
    required String verificationId,
    required String smsCode,
  });

  Future<void> saveUserProfile({
    required String name,
    required String phoneNumber,
    required String role,
    String? vehicle,
  });
}

class FirebasePhoneAuthService implements PhoneAuthGateway {
  FirebasePhoneAuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  ConfirmationResult? _webConfirmation;

  @override
  Future<void> sendCode({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function() onVerificationCompleted,
    required void Function(String message) onError,
  }) async {
    if (kIsWeb) {
      try {
        _webConfirmation = await _auth.signInWithPhoneNumber(phoneNumber);
        onCodeSent('web');
      } on FirebaseAuthException catch (error) {
        onError(_messageFor(error));
      }
      return;
    }

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          try {
            await _auth.signInWithCredential(credential);
            onVerificationCompleted();
          } on FirebaseAuthException catch (error) {
            onError(_messageFor(error));
          }
        },
        verificationFailed: (error) => onError(_messageFor(error)),
        codeSent: (verificationId, _) => onCodeSent(verificationId),
        codeAutoRetrievalTimeout: (_) {},
      );
    } on FirebaseAuthException catch (error) {
      onError(_messageFor(error));
    }
  }

  @override
  Future<void> verifyCode({
    required String verificationId,
    required String smsCode,
  }) async {
    try {
      if (kIsWeb) {
        final confirmation = _webConfirmation;
        if (confirmation == null) {
          throw const PhoneAuthException('Request a new verification code.');
        }
        await confirmation.confirm(smsCode);
        return;
      }

      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      throw PhoneAuthException(_messageFor(error));
    }
  }

  @override
  Future<void> saveUserProfile({
    required String name,
    required String phoneNumber,
    required String role,
    String? vehicle,
  }) async {
    if (role != 'customer' && role != 'mechanic') {
      throw const PhoneAuthException('Unsupported account role.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const PhoneAuthException('Verify your phone number first.');
    }

    final userRef = _firestore.collection('users').doc(user.uid);
    final mechanicRef = _firestore.collection('mechanics').doc(user.uid);
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final userSnapshot = await transaction.get(userRef);
        final mechanicSnapshot = role == 'mechanic'
            ? await transaction.get(mechanicRef)
            : null;
        final existingRole = userSnapshot.data()?['role'];
        if (existingRole != null && existingRole != role) {
          throw const PhoneAuthException(
            'This phone number already has a different account role.',
          );
        }

        final profile = <String, Object?>{
          'name': name,
          'phone': user.phoneNumber ?? phoneNumber,
          'role': role,
          'vehicle': role == 'customer' ? vehicle : null,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (!userSnapshot.exists) {
          profile['createdAt'] = FieldValue.serverTimestamp();
        }
        transaction.set(userRef, profile, SetOptions(merge: true));

        if (role == 'mechanic' && mechanicSnapshot?.exists != true) {
          transaction.set(mechanicRef, <String, Object?>{
            'id': user.uid,
            'approvalStatus': 'pending',
            'services': <String>[],
            'online': false,
            'rating': 0,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } on FirebaseException catch (error) {
      throw PhoneAuthException(
        error.message ?? 'Could not save your profile. Please try again.',
      );
    }
  }

  String _messageFor(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-phone-number':
        return 'Enter a valid phone number.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a while and try again.';
      case 'invalid-verification-code':
        return 'That OTP is incorrect. Check it and try again.';
      case 'session-expired':
        return 'That OTP expired. Request a new one.';
      case 'operation-not-allowed':
        return 'Phone sign-in is not enabled for this Firebase project.';
      default:
        return error.message ?? 'Phone verification failed. Please try again.';
    }
  }
}
