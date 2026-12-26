import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/models/mechanic_request.dart';
import 'package:highway_help/models/job_request.dart';

class MechanicMarketplaceException implements Exception {
  const MechanicMarketplaceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class MechanicAvailability {
  const MechanicAvailability({
    required this.approvalStatus,
    required this.isOnline,
  });

  final String approvalStatus;
  final bool isOnline;

  bool get isApproved => approvalStatus == 'approved';
}

abstract interface class MechanicMarketplaceRepository {
  String get currentUserId;
  Stream<MechanicAvailability?> watchAvailability();
  Future<void> setOnline(bool isOnline);
  Stream<List<MechanicRequest>> watchAvailableRequests();
  Stream<List<JobRequest>> watchAcceptedRequests();
  Future<void> advanceRequestStatus({
    required String requestId,
    required JobStatus status,
    String? startCode,
  });
  Future<MechanicOffer> sendOffer({
    required String requestId,
    required int visitCharge,
    required int repairCharge,
    required int arrivalMinutes,
  });
}

class FirebaseMechanicMarketplaceRepository
    implements MechanicMarketplaceRepository {
  FirebaseMechanicMarketplaceRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  String get currentUserId => _requireUserId();

  @override
  Stream<MechanicAvailability?> watchAvailability() {
    final userId = _requireUserId();
    return _firestore.collection('mechanics').doc(userId).snapshots().map((
      snapshot,
    ) {
      if (!snapshot.exists) return null;
      final data = snapshot.data()!;
      return MechanicAvailability(
        approvalStatus: data['approvalStatus'] as String? ?? 'pending',
        isOnline: data['online'] as bool? ?? false,
      );
    });
  }

  @override
  Future<void> setOnline(bool isOnline) async {
    final userId = _requireUserId();
    final profile = _firestore.collection('mechanics').doc(userId);
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(profile);
        final data = snapshot.data();
        if (!snapshot.exists || data?['approvalStatus'] != 'approved') {
          throw const MechanicMarketplaceException(
            'Only an approved mechanic can change online status.',
          );
        }
        transaction.update(profile, <String, Object>{
          'online': isOnline,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (error) {
      throw MechanicMarketplaceException(_messageFor(error));
    }
  }

  @override
  Stream<List<MechanicRequest>> watchAvailableRequests() {
    _requireUserId();
    return _firestore
        .collection('mechanic_requests')
        .where('status', isEqualTo: 'requested')
        .where('projectionVersion', isEqualTo: 2)
        .snapshots()
        .map((snapshot) {
          final requests = snapshot.docs
              .map((doc) => MechanicRequest.fromFirestore(doc.id, doc.data()))
              .toList();
          requests.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return requests;
        });
  }

  @override
  Stream<List<JobRequest>> watchAcceptedRequests() {
    final userId = _requireUserId();
    return _firestore
        .collection('requests')
        .where('acceptedMechanicId', isEqualTo: userId)
        .where(
          'status',
          whereIn: [
            JobStatus.accepted.name,
            JobStatus.arrived.name,
            JobStatus.working.name,
            JobStatus.completed.name,
          ],
        )
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => JobRequest.fromFirestore(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> advanceRequestStatus({
    required String requestId,
    required JobStatus status,
    String? startCode,
  }) async {
    final mechanicId = _requireUserId();
    final request = _firestore.collection('requests').doc(requestId);
    final isArrival = status == JobStatus.arrived;
    if (isArrival &&
        (startCode == null || !RegExp(r'^\d{4}$').hasMatch(startCode))) {
      throw const MechanicMarketplaceException(
        "Enter the customer's 4-digit start code.",
      );
    }
    if (!isArrival && startCode != null) {
      throw const MechanicMarketplaceException(
        'A start code is only needed to confirm arrival.',
      );
    }

    var attemptRecorded = false;
    try {
      if (isArrival) {
        await _recordStartCodeAttempt(
          request: request,
          mechanicId: mechanicId,
          code: startCode!,
        );
        attemptRecorded = true;
      }

      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(request);
        final data = snapshot.data();
        final currentStatus = data?['status'];
        final allowedTransition =
            (currentStatus == JobStatus.accepted.name &&
                status == JobStatus.arrived) ||
            (currentStatus == JobStatus.arrived.name &&
                status == JobStatus.working) ||
            (currentStatus == JobStatus.working.name &&
                status == JobStatus.completed);
        if (!snapshot.exists ||
            data?['acceptedMechanicId'] != mechanicId ||
            !allowedTransition) {
          throw const MechanicMarketplaceException(
            'This job can no longer be advanced by this mechanic.',
          );
        }

        transaction.update(request, <String, Object>{
          'status': status.name,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (error) {
      if (isArrival && attemptRecorded && error.code == 'permission-denied') {
        throw const MechanicMarketplaceException(
          'Incorrect start code or arrival is no longer available.',
        );
      }
      if (isArrival && error.code == 'permission-denied') {
        throw const MechanicMarketplaceException(
          'This code attempt may be temporarily locked after repeated '
          'incorrect codes. Wait 15 minutes and retry.',
        );
      }
      throw MechanicMarketplaceException(_messageFor(error));
    }
  }

  Future<void> _recordStartCodeAttempt({
    required DocumentReference<Map<String, dynamic>> request,
    required String mechanicId,
    required String code,
  }) async {
    final attempt = request.collection('start_code_attempts').doc();
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(request);
        final data = snapshot.data();
        if (!snapshot.exists ||
            data?['acceptedMechanicId'] != mechanicId ||
            data?['status'] != JobStatus.accepted.name) {
          throw const MechanicMarketplaceException(
            'This job no longer accepts an arrival code.',
          );
        }

        final attempts = data?['startCodeAttempts'] as int? ?? 0;
        final nextAttempt = attempts + 1;
        final update = <String, Object>{
          'startCodeAttempts': nextAttempt,
          'startCodeLastAttemptId': attempt.id,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (nextAttempt >= 5) {
          update['startCodeLockedAt'] = FieldValue.serverTimestamp();
        }
        transaction.set(attempt, <String, Object>{
          'code': code,
          'attemptedAt': FieldValue.serverTimestamp(),
        });
        transaction.update(request, update);
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const MechanicMarketplaceException(
          'This code attempt may be temporarily locked after repeated '
          'incorrect codes. Wait 15 minutes and retry.',
        );
      }
      throw MechanicMarketplaceException(_messageFor(error));
    }
  }

  @override
  Future<MechanicOffer> sendOffer({
    required String requestId,
    required int visitCharge,
    required int repairCharge,
    required int arrivalMinutes,
  }) async {
    if (visitCharge < 0 || repairCharge < 0 || arrivalMinutes <= 0) {
      throw const MechanicMarketplaceException(
        'Enter non-negative charges and a positive arrival time.',
      );
    }

    final mechanicId = _requireUserId();
    final mechanicProfile = _firestore.collection('mechanics').doc(mechanicId);
    final userProfile = _firestore.collection('users').doc(mechanicId);
    final request = _firestore.collection('requests').doc(requestId);
    final offer = request.collection('offers').doc(mechanicId);
    try {
      return await _firestore.runTransaction<MechanicOffer>((
        transaction,
      ) async {
        final mechanicSnapshot = await transaction.get(mechanicProfile);
        final userSnapshot = await transaction.get(userProfile);
        final offerSnapshot = await transaction.get(offer);
        final mechanicData = mechanicSnapshot.data();
        final userData = userSnapshot.data();
        if (!mechanicSnapshot.exists ||
            mechanicData?['approvalStatus'] != 'approved' ||
            mechanicData?['online'] != true ||
            userData?['role'] != 'mechanic') {
          throw const MechanicMarketplaceException(
            'Only an approved, online mechanic can send an offer.',
          );
        }
        final name = userData?['name'];
        if (name is! String || name.isEmpty) {
          throw const MechanicMarketplaceException(
            'Your mechanic profile needs a name before sending an offer.',
          );
        }
        if (offerSnapshot.exists) {
          final existing = offerSnapshot.data()!;
          if (existing['visitCharge'] == visitCharge &&
              existing['repairCharge'] == repairCharge &&
              existing['arrivalMinutes'] == arrivalMinutes) {
            return MechanicOffer(
              requestId: requestId,
              mechanicId: mechanicId,
              mechanicName: existing['mechanicName'] as String,
              visitCharge: existing['visitCharge'] as int,
              repairCharge: existing['repairCharge'] as int,
              arrivalMinutes: existing['arrivalMinutes'] as int,
            );
          }
          throw const MechanicMarketplaceException(
            'You already sent an offer for this request.',
          );
        }

        transaction.set(offer, <String, Object>{
          'mechanicId': mechanicId,
          'mechanicName': name,
          'visitCharge': visitCharge,
          'repairCharge': repairCharge,
          'arrivalMinutes': arrivalMinutes,
          'createdAt': FieldValue.serverTimestamp(),
        });
        return MechanicOffer(
          requestId: requestId,
          mechanicId: mechanicId,
          mechanicName: name,
          visitCharge: visitCharge,
          repairCharge: repairCharge,
          arrivalMinutes: arrivalMinutes,
        );
      });
    } on FirebaseException catch (error) {
      throw MechanicMarketplaceException(_messageFor(error));
    }
  }

  String _requireUserId() {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      throw const MechanicMarketplaceException(
        'Sign in before using mechanic requests.',
      );
    }
    return userId;
  }

  String _messageFor(FirebaseException error) {
    switch (error.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return 'Could not reach the server. Check your connection and retry.';
      case 'permission-denied':
        return 'You are not allowed to perform this mechanic action.';
      case 'failed-precondition':
        return 'The mechanic marketplace is not ready yet.';
      default:
        return error.message ??
            'The server did not confirm this action. Please retry.';
    }
  }
}
