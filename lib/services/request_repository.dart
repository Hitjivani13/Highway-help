import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/models/mechanic_request.dart';

class RequestRepositoryException implements Exception {
  const RequestRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class RequestRepository {
  String newRequestId();
  String get currentUserId;
  Stream<List<JobRequest>> watchMyRequests();
  Stream<JobRequest?> watchRequest(String requestId);
  Stream<List<MechanicOffer>> watchOffers(String requestId);
  Future<JobRequest> createRequest({
    required String requestId,
    required String problem,
    required VehicleType vehicleType,
    required double latitude,
    required double longitude,
    required String locationLabel,
    required String note,
  });
  Future<void> attachPhoto(String requestId, String storagePath);
  Future<void> cancelRequest(String requestId);
  Future<JobRequest> acceptOffer({
    required String requestId,
    required String mechanicId,
  });
  Future<void> submitRating({
    required String requestId,
    required int stars,
    required String comment,
  });
}

class FirebaseRequestRepository implements RequestRepository {
  FirebaseRequestRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('requests');

  @override
  String newRequestId() => _requests.doc().id;

  @override
  String get currentUserId => _requireUserId();

  @override
  Stream<List<JobRequest>> watchMyRequests() {
    final userId = _requireUserId();
    return _requests
        .where('customerId', isEqualTo: userId)
        .snapshots(includeMetadataChanges: true)
        .map((snapshot) {
          final requests = snapshot.docs
              .map((doc) => JobRequest.fromFirestore(doc.id, doc.data()))
              .toList();
          requests.sort(
            (a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                  a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                ),
          );
          return requests;
        });
  }

  @override
  Stream<JobRequest?> watchRequest(String requestId) {
    final userId = _requireUserId();
    final request = _requests.doc(requestId);
    return request.snapshots().asyncMap((snapshot) async {
      if (!snapshot.exists) return null;
      final data = snapshot.data()!;
      if (data['customerId'] != userId &&
          (data['acceptedMechanicId'] != userId ||
              !{
                JobStatus.accepted.name,
                JobStatus.arrived.name,
                JobStatus.working.name,
                JobStatus.completed.name,
              }.contains(data['status']))) {
        throw const RequestRepositoryException(
          'You do not have access to this request.',
        );
      }
      String? startCode;
      if (data['customerId'] == userId) {
        final privateCode = await request
            .collection('private')
            .doc('start_code')
            .get();
        startCode = privateCode.data()?['code'] as String?;
      }
      return JobRequest.fromFirestore(
        snapshot.id,
        data,
      ).withStartCode(startCode);
    });
  }

  @override
  Stream<List<MechanicOffer>> watchOffers(String requestId) {
    return _requests
        .doc(requestId)
        .collection('offers')
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) =>
                    MechanicOffer.fromFirestore(requestId, doc.id, doc.data()),
              )
              .toList(),
        );
  }

  @override
  Future<JobRequest> createRequest({
    required String requestId,
    required String problem,
    required VehicleType vehicleType,
    required double latitude,
    required double longitude,
    required String locationLabel,
    required String note,
  }) async {
    final userId = _requireUserId();
    if (!const {
      'Puncture',
      'Battery',
      'Fuel',
      'Engine',
      'Towing',
    }.contains(problem)) {
      throw const RequestRepositoryException('Choose a supported problem.');
    }

    final reference = _requests.doc(requestId);
    final feedReference = _firestore
        .collection('mechanic_requests')
        .doc(requestId);
    final startCodeReference = reference
        .collection('private')
        .doc('start_code');
    final generatedStartCode = _generateStartCode();
    try {
      return await _firestore.runTransaction<JobRequest>((transaction) async {
        final snapshot = await transaction.get(reference);
        final startCodeSnapshot = await transaction.get(startCodeReference);
        if (snapshot.exists) {
          final data = snapshot.data()!;
          final sameRequest =
              data['customerId'] == userId &&
              data['problem'] == problem &&
              data['vehicleType'] == vehicleType.name &&
              data['locationLabel'] == locationLabel &&
              (data['location'] as GeoPoint).latitude == latitude &&
              (data['location'] as GeoPoint).longitude == longitude &&
              data['note'] == note;
          if (!sameRequest) {
            throw const RequestRepositoryException(
              'This request could not be safely retried. Start a new request.',
            );
          }
          if (data['status'] == JobStatus.requested.name) {
            transaction.set(feedReference, _mechanicRequestData(data));
          }
          final startCode = startCodeSnapshot.data()?['code'] as String?;
          if (startCode == null && data['status'] == JobStatus.requested.name) {
            transaction.set(startCodeReference, {'code': generatedStartCode});
          }
          return JobRequest.fromFirestore(
            snapshot.id,
            data,
          ).withStartCode(startCode ?? generatedStartCode);
        }

        final data = <String, Object>{
          'customerId': userId,
          'problem': problem,
          'vehicleType': vehicleType.name,
          'location': GeoPoint(latitude, longitude),
          'locationLabel': locationLabel,
          'note': note,
          'status': JobStatus.requested.name,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        };
        transaction.set(reference, data);
        transaction.set(startCodeReference, {'code': generatedStartCode});
        final coarseLocation = MechanicRequest.coarseLocation(
          latitude,
          longitude,
        );
        transaction.set(feedReference, <String, Object>{
          'problem': problem,
          'vehicleType': vehicleType.name,
          'location': coarseLocation,
          'createdAt': FieldValue.serverTimestamp(),
          'status': JobStatus.requested.name,
          'projectionVersion': 2,
        });
        return JobRequest(
          id: requestId,
          problem: problem,
          vehicleType: vehicleType,
          locationLabel: locationLabel,
          latitude: latitude,
          longitude: longitude,
          note: note,
          status: JobStatus.requested,
          createdAt: DateTime.now(),
          startCode: generatedStartCode,
        );
      });
    } on FirebaseException catch (error) {
      throw RequestRepositoryException(_messageFor(error));
    }
  }

  @override
  Future<void> attachPhoto(String requestId, String storagePath) async {
    final userId = _requireUserId();
    if (storagePath != 'request-photos/$requestId/photo.jpg') {
      throw const RequestRepositoryException('Invalid private photo path.');
    }

    final reference = _requests.doc(requestId);
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(reference);
        final data = snapshot.data();
        if (!snapshot.exists ||
            data?['customerId'] != userId ||
            data?['status'] != JobStatus.requested.name) {
          throw const RequestRepositoryException(
            'This request is not available for a photo update.',
          );
        }
        transaction.update(reference, <String, Object>{
          'photoPath': storagePath,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (error) {
      throw RequestRepositoryException(_messageFor(error));
    }
  }

  @override
  Future<void> cancelRequest(String requestId) async {
    final userId = _requireUserId();
    final reference = _requests.doc(requestId);
    final feedReference = _firestore
        .collection('mechanic_requests')
        .doc(requestId);
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(reference);
        final feedSnapshot = await transaction.get(feedReference);
        final data = snapshot.data();
        if (!snapshot.exists || data?['customerId'] != userId) {
          throw const RequestRepositoryException(
            'This request is not available to cancel.',
          );
        }
        if (data?['status'] != JobStatus.requested.name) {
          throw const RequestRepositoryException(
            'Only a request that is still requested can be cancelled.',
          );
        }
        transaction.update(reference, <String, Object>{
          'status': JobStatus.cancelled.name,
          'cancelledAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (feedSnapshot.exists) {
          transaction.update(feedReference, <String, Object>{
            'status': JobStatus.cancelled.name,
          });
        }
      });
    } on FirebaseException catch (error) {
      throw RequestRepositoryException(_messageFor(error));
    }
  }

  @override
  Future<JobRequest> acceptOffer({
    required String requestId,
    required String mechanicId,
  }) async {
    final userId = _requireUserId();
    final request = _requests.doc(requestId);
    final feed = _firestore.collection('mechanic_requests').doc(requestId);
    final offer = request.collection('offers').doc(mechanicId);
    final startCodeReference = request.collection('private').doc('start_code');
    final generatedStartCode = _generateStartCode();
    try {
      return await _firestore.runTransaction<JobRequest>((transaction) async {
        final requestSnapshot = await transaction.get(request);
        final offerSnapshot = await transaction.get(offer);
        final feedSnapshot = await transaction.get(feed);
        final startCodeSnapshot = await transaction.get(startCodeReference);
        final data = requestSnapshot.data();
        if (!requestSnapshot.exists || data?['customerId'] != userId) {
          throw const RequestRepositoryException(
            'This request is not available to accept.',
          );
        }
        if (!offerSnapshot.exists ||
            offerSnapshot.data()?['mechanicId'] != mechanicId) {
          throw const RequestRepositoryException(
            'This mechanic offer is no longer available.',
          );
        }
        if (data?['status'] == JobStatus.accepted.name &&
            data?['acceptedMechanicId'] == mechanicId) {
          final savedCode = startCodeSnapshot.data()?['code'] as String?;
          if (savedCode == null) {
            transaction.set(startCodeReference, {'code': generatedStartCode});
          }
          return JobRequest.fromFirestore(
            requestSnapshot.id,
            data!,
          ).withStartCode(savedCode ?? generatedStartCode);
        }
        if (data?['status'] != JobStatus.requested.name ||
            !feedSnapshot.exists) {
          throw const RequestRepositoryException(
            'This request is no longer accepting offers.',
          );
        }

        transaction.update(request, <String, Object>{
          'status': JobStatus.accepted.name,
          'acceptedMechanicId': mechanicId,
          'acceptedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        transaction.update(feed, <String, Object>{
          'status': JobStatus.accepted.name,
        });
        final savedCode = startCodeSnapshot.data()?['code'] as String?;
        if (savedCode == null) {
          transaction.set(startCodeReference, {'code': generatedStartCode});
        }
        return JobRequest(
          id: requestId,
          problem: data!['problem'] as String,
          vehicleType: VehicleType.values.firstWhere(
            (type) => type.name == data['vehicleType'],
          ),
          locationLabel: data['locationLabel'] as String,
          latitude: (data['location'] as GeoPoint).latitude,
          longitude: (data['location'] as GeoPoint).longitude,
          status: JobStatus.accepted,
          note: data['note'] as String?,
          photoPath: data['photoPath'] as String?,
          createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
          acceptedMechanicId: mechanicId,
          startCode: savedCode ?? generatedStartCode,
        );
      });
    } on FirebaseException catch (error) {
      throw RequestRepositoryException(_messageFor(error));
    }
  }

  @override
  Future<void> submitRating({
    required String requestId,
    required int stars,
    required String comment,
  }) async {
    if (stars < 1 || stars > 5 || comment.length > 500) {
      throw const RequestRepositoryException(
        'Choose 1 to 5 stars and keep the comment under 500 characters.',
      );
    }

    final userId = _requireUserId();
    final request = _requests.doc(requestId);
    final rating = request.collection('ratings').doc(userId);
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final requestSnapshot = await transaction.get(request);
        final ratingSnapshot = await transaction.get(rating);
        final data = requestSnapshot.data();
        if (!requestSnapshot.exists ||
            data?['customerId'] != userId ||
            !{
              JobStatus.completed.name,
              JobStatus.paid.name,
            }.contains(data?['status']) ||
            data?['acceptedMechanicId'] is! String) {
          throw const RequestRepositoryException(
            'Only the customer can rate a completed roadside job.',
          );
        }
        if (ratingSnapshot.exists) {
          final existing = ratingSnapshot.data()!;
          if (existing['stars'] == stars &&
              existing['comment'] == comment.trim()) {
            return;
          }
          throw const RequestRepositoryException(
            'A rating has already been submitted for this job.',
          );
        }
        transaction.set(rating, <String, Object>{
          'customerId': userId,
          'mechanicId': data!['acceptedMechanicId'] as String,
          'stars': stars,
          'comment': comment.trim(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException catch (error) {
      throw RequestRepositoryException(_messageFor(error));
    }
  }

  String _generateStartCode() =>
      Random.secure().nextInt(10000).toString().padLeft(4, '0');

  Map<String, Object> _mechanicRequestData(Map<String, dynamic> request) =>
      <String, Object>{
        'problem': request['problem'] as String,
        'vehicleType': request['vehicleType'] as String,
        'location': MechanicRequest.coarseLocation(
          (request['location'] as GeoPoint).latitude,
          (request['location'] as GeoPoint).longitude,
        ),
        'createdAt': request['createdAt'] is Timestamp
            ? request['createdAt'] as Timestamp
            : FieldValue.serverTimestamp(),
        'status': request['status'] as String,
        'projectionVersion': 2,
      };

  String _requireUserId() {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      throw const RequestRepositoryException(
        'Sign in before using roadside requests.',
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
        return 'You are not allowed to perform this request action.';
      case 'failed-precondition':
        return 'Firestore is not ready yet. Please try again later.';
      default:
        return error.message ??
            'The server did not confirm the request. Please retry.';
    }
  }
}
