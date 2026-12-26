import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:highway_help/models/app_user.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/screens/auth/phone_login_screen.dart';
import 'package:highway_help/screens/customer/customer_home_screen.dart';
import 'package:highway_help/screens/customer/offers_screen.dart';
import 'package:highway_help/screens/mechanic/mechanic_home_screen.dart';
import 'package:highway_help/services/mechanic_marketplace_repository.dart';
import 'package:highway_help/services/phone_auth_service.dart';
import 'package:highway_help/services/request_location_service.dart';
import 'package:highway_help/services/request_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/local_firebase.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(LocalFirebase.initialize);

  tearDown(() async {
    await FirebaseFirestore.instance.enableNetwork();
    await FirebaseAuth.instance.signOut();
  });

  testWidgets(
    'customer login, location recovery, offline retry, duplicate guard, and cancellation',
    (tester) async {
      final auth = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'customer',
        phone: '9876500001',
        gateway: auth,
      );
      final customerId = FirebaseAuth.instance.currentUser!.uid;
      final customer = AppUser(
        name: 'Customer Test',
        phone: '+919876500001',
        role: 'customer',
      );
      final locations = ControlledLocationProvider();
      final repository = GatedRequestRepository(FirebaseRequestRepository());

      await tester.pumpWidget(
        MaterialApp(
          home: CustomerHomeScreen(
            user: customer,
            repository: repository,
            locationProvider: locations,
          ),
        ),
      );
      await _pumpUntil(tester, find.text('What problem are you facing?'));
      await tester.tap(find.text('Puncture'));
      await tester.pumpAndSettle();

      locations.failure = const RequestLocationException(
        LocationFailureReason.permissionDenied,
        'Location permission was denied. Allow it to request roadside help.',
      );
      await tester.tap(find.text('Share location for this request'));
      await _pumpUntil(
        tester,
        find.textContaining('Location permission was denied'),
      );

      locations.failure = const RequestLocationException(
        LocationFailureReason.serviceDisabled,
        'Turn on GPS/location to share your breakdown location.',
      );
      await tester.tap(find.text('Retry location'));
      await _pumpUntil(tester, find.text('Open location settings'));

      locations.failure = null;
      await tester.tap(find.text('Retry location'));
      await _pumpUntil(tester, find.text('22.30390, 70.80220'));

      await FirebaseFirestore.instance.disableNetwork();
      await tester.tap(find.text('Send help request'));
      await _pumpUntil(
        tester,
        find.textContaining('Your request was not confirmed. Retry safely.'),
      );
      expect(find.text('Request confirmed by the server'), findsNothing);

      await FirebaseFirestore.instance.enableNetwork();
      await tester.tap(find.text('Retry'));
      await _pumpUntil(tester, find.text('Waiting for server...'));
      final customerRequests = FirebaseFirestore.instance
          .collection('requests')
          .where('customerId', isEqualTo: customerId);
      expect((await customerRequests.get()).docs, hasLength(1));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Waiting for server...'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Waiting for server...'));
      await tester.pump();
      expect((await customerRequests.get()).docs, hasLength(1));
      repository.releaseFirstSuccessfulCreate();
      await _pumpUntil(tester, find.text('Status: Requested'));

      expect((await customerRequests.get()).docs, hasLength(1));
      expect(
        (await customerRequests.get()).docs.single.data()['status'],
        JobStatus.requested.name,
      );
      final savedRequest = (await customerRequests.get()).docs.single;
      final retriedRequest = await FirebaseRequestRepository().createRequest(
        requestId: savedRequest.id,
        problem: 'Puncture',
        vehicleType: VehicleType.car,
        latitude: 22.30390,
        longitude: 70.80220,
        locationLabel: '22.30390, 70.80220',
        note: '',
      );
      expect(retriedRequest.id, savedRequest.id);
      expect((await customerRequests.get()).docs, hasLength(1));

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Battery'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share location for this request'));
      await _pumpUntil(tester, find.text('22.30390, 70.80220'));
      await tester.tap(find.text('Send help request'));
      await _pumpUntil(tester, find.text('Status: Requested'));
      await tester.tap(find.text('Cancel request'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel request').last);
      await _pumpUntil(tester, find.text('Status: Cancelled'));

      final allCustomerRequests = await customerRequests.get();
      expect(allCustomerRequests.docs, hasLength(2));
      expect(
        allCustomerRequests.docs.map((doc) => doc.data()['status']),
        contains(JobStatus.cancelled.name),
      );
    },
  );

  testWidgets(
    'mechanic approval, availability, offer, acceptance, and exact-location access',
    (tester) async {
      final requestAuth = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'customer',
        phone: '9876500002',
        gateway: requestAuth,
      );
      final customerId = FirebaseAuth.instance.currentUser!.uid;
      final requests = FirebaseRequestRepository();
      final request = await requests.createRequest(
        requestId: requests.newRequestId(),
        problem: 'Puncture',
        vehicleType: VehicleType.car,
        latitude: 22.30391,
        longitude: 70.80221,
        locationLabel: '22.30391, 70.80221',
        note: 'Integration test request',
      );
      final startCode = request.startCode;
      expect(startCode, matches(RegExp(r'^\d{4}$')));
      await FirebaseAuth.instance.signOut();

      final mechanicAuth = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'mechanic',
        phone: '9876500003',
        gateway: mechanicAuth,
      );
      final mechanicId = FirebaseAuth.instance.currentUser!.uid;
      final profile = await FirebaseFirestore.instance
          .collection('mechanics')
          .doc(mechanicId)
          .get();
      expect(profile.data()?['approvalStatus'], 'pending');

      final marketplace = FirebaseMechanicMarketplaceRepository();
      await expectLater(
        marketplace.setOnline(true),
        throwsA(isA<MechanicMarketplaceException>()),
      );
      await expectLater(
        FirebaseFirestore.instance.collection('requests').doc(request.id).get(),
        throwsA(isA<FirebaseException>()),
      );

      await tester.runAsync(() => LocalFirebase.approveMechanic(mechanicId));
      final mechanic = AppUser(
        name: 'Mechanic Test',
        phone: '+919876500003',
        role: 'mechanic',
      );
      final locations = ControlledLocationProvider();
      await tester.pumpWidget(
        MaterialApp(
          home: MechanicHomeScreen(user: mechanic, locationProvider: locations),
        ),
      );
      await _pumpUntil(tester, find.text('Offline'));
      await tester.tap(find.text('Offline'));
      await _pumpUntil(tester, find.text('Online'));
      await _pumpUntil(tester, find.text('Puncture • Car'));
      expect(find.textContaining('Approximate area:'), findsOneWidget);

      await tester.tap(find.text('Puncture • Car'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send offer'));
      await tester.pumpAndSettle();
      expect(
        (await FirebaseFirestore.instance
                .collection('requests')
                .doc(request.id)
                .collection('offers')
                .doc(mechanicId)
                .get())
            .exists,
        isTrue,
      );

      await tester.tap(find.text('Online'));
      await _pumpUntil(tester, find.text('Offline'));
      expect(
        (await FirebaseFirestore.instance
                .collection('mechanics')
                .doc(mechanicId)
                .get())
            .data()?['online'],
        isFalse,
      );

      await FirebaseAuth.instance.signOut();
      final customerLogin = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'customer',
        phone: '9876500002',
        gateway: customerLogin,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: OffersScreen(
            requestId: request.id,
            repository: FirebaseRequestRepository(),
          ),
        ),
      );
      await _pumpUntil(tester, find.text('Mechanic Test'));
      await tester.tap(find.text('Accept offer'));
      await _pumpUntil(tester, find.text('Track mechanic'));
      final accepted = await FirebaseFirestore.instance
          .collection('requests')
          .doc(request.id)
          .get();
      expect(accepted.data()?['status'], JobStatus.accepted.name);
      expect(accepted.data()?['acceptedMechanicId'], mechanicId);
      expect(accepted.data()?['customerId'], customerId);

      await FirebaseAuth.instance.signOut();
      final acceptedMechanicLogin = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'mechanic',
        phone: '9876500003',
        gateway: acceptedMechanicLogin,
      );
      expect(
        (await FirebaseFirestore.instance
                .collection('requests')
                .doc(request.id)
                .get())
            .data()?['location'],
        isA<GeoPoint>(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MechanicHomeScreen(
            user: mechanic,
            locationProvider: ControlledLocationProvider(),
          ),
        ),
      );
      await _pumpUntil(tester, find.text('Puncture • Car'));
      await tester.tap(find.text('Puncture • Car'));
      await _pumpUntil(tester, find.text('Enter the customer\'s start code:'));
      await tester.enterText(find.byType(TextField), startCode!);
      await tester.tap(find.text('Arrived'));
      await _pumpUntil(tester, find.text('Status: arrived'));
      await tester.tap(find.text('Start work'));
      await _pumpUntil(tester, find.text('Status: working'));
      await tester.tap(
        find.text('Mark work completed (ask customer for extra)'),
      );
      await _pumpUntil(tester, find.text('Status: completed'));

      await FirebaseAuth.instance.signOut();
      final ratingCustomerLogin = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'customer',
        phone: '9876500002',
        gateway: ratingCustomerLogin,
      );
      await requests.submitRating(
        requestId: request.id,
        stars: 5,
        comment: 'Arrived and completed the repair.',
      );
      final rating = await FirebaseFirestore.instance
          .collection('requests')
          .doc(request.id)
          .collection('ratings')
          .doc(customerId)
          .get();
      expect(rating.data()?['stars'], 5);
      expect(rating.data()?['mechanicId'], mechanicId);

      await FirebaseAuth.instance.signOut();
      final otherMechanicLogin = CapturingPhoneAuthGateway();
      await _login(
        tester,
        role: 'mechanic',
        phone: '9876500004',
        gateway: otherMechanicLogin,
      );
      final otherMechanicId = FirebaseAuth.instance.currentUser!.uid;
      expect(
        (await FirebaseFirestore.instance
                .collection('mechanics')
                .doc(otherMechanicId)
                .get())
            .data()?['approvalStatus'],
        'pending',
      );
      await expectLater(
        FirebaseFirestore.instance.collection('requests').doc(request.id).get(),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}

Future<void> _login(
  WidgetTester tester, {
  required String role,
  required String phone,
  required CapturingPhoneAuthGateway gateway,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PhoneLoginScreen(role: role, authGateway: gateway),
    ),
  );
  await tester.enterText(
    find.byWidgetPredicate(_fieldWithLabel('Mobile number')),
    phone,
  );
  await tester.tap(find.text('Send OTP'));
  await _pumpUntil(tester, find.text('Enter the OTP'));

  final otpField = find.byWidgetPredicate(_fieldWithLabel('6-digit OTP'));
  if (otpField.evaluate().isNotEmpty) {
    final verificationId = gateway.verificationId;
    final smsCode = await tester.runAsync(
      () => LocalFirebase.verificationCodeFor('+91$phone'),
    );
    if (smsCode == null) {
      throw TestFailure('The local Auth emulator did not return an OTP.');
    }
    await tester.enterText(otpField, smsCode);
    expect(verificationId, isNotNull);
  }

  await tester.enterText(
    find.byWidgetPredicate(_fieldWithLabel('Full name')),
    role == 'customer' ? 'Customer Test' : 'Mechanic Test',
  );
  await tester.tap(find.text('Verify and continue'));
  await _pumpUntil(
    tester,
    find.text(role == 'customer' ? 'What problem are you facing?' : 'Mechanic'),
  );
}

bool Function(Widget) _fieldWithLabel(String label) =>
    (widget) => widget is TextField && widget.decoration?.labelText == label;

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 300; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  throw TestFailure('Timed out waiting for $finder');
}

class CapturingPhoneAuthGateway implements PhoneAuthGateway {
  final FirebasePhoneAuthService _delegate = FirebasePhoneAuthService();
  String? verificationId;

  @override
  Future<void> sendCode({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function() onVerificationCompleted,
    required void Function(String message) onError,
  }) {
    return _delegate.sendCode(
      phoneNumber: phoneNumber,
      onCodeSent: (id) {
        verificationId = id;
        onCodeSent(id);
      },
      onVerificationCompleted: onVerificationCompleted,
      onError: onError,
    );
  }

  @override
  Future<void> verifyCode({
    required String verificationId,
    required String smsCode,
  }) => _delegate.verifyCode(verificationId: verificationId, smsCode: smsCode);

  @override
  Future<void> saveUserProfile({
    required String name,
    required String phoneNumber,
    required String role,
    String? vehicle,
  }) => _delegate.saveUserProfile(
    name: name,
    phoneNumber: phoneNumber,
    role: role,
    vehicle: vehicle,
  );
}

class ControlledLocationProvider implements RequestLocationProvider {
  RequestLocationException? failure;

  @override
  Future<RequestLocation> getCurrentLocation() async {
    final error = failure;
    if (error != null) throw error;
    return const RequestLocation(latitude: 22.30390, longitude: 70.80220);
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class GatedRequestRepository implements RequestRepository {
  GatedRequestRepository(this._delegate);

  final RequestRepository _delegate;
  final Completer<void> _releaseFirstCreate = Completer<void>();
  bool _gateNextSuccessfulCreate = true;

  void releaseFirstSuccessfulCreate() {
    if (!_releaseFirstCreate.isCompleted) _releaseFirstCreate.complete();
  }

  @override
  String newRequestId() => _delegate.newRequestId();

  @override
  String get currentUserId => _delegate.currentUserId;

  @override
  Stream<List<JobRequest>> watchMyRequests() => _delegate.watchMyRequests();

  @override
  Stream<JobRequest?> watchRequest(String requestId) =>
      _delegate.watchRequest(requestId);

  @override
  Stream<List<MechanicOffer>> watchOffers(String requestId) =>
      _delegate.watchOffers(requestId);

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
    final request = await _delegate.createRequest(
      requestId: requestId,
      problem: problem,
      vehicleType: vehicleType,
      latitude: latitude,
      longitude: longitude,
      locationLabel: locationLabel,
      note: note,
    );
    if (_gateNextSuccessfulCreate) {
      _gateNextSuccessfulCreate = false;
      await _releaseFirstCreate.future;
    }
    return request;
  }

  @override
  Future<void> attachPhoto(String requestId, String storagePath) =>
      _delegate.attachPhoto(requestId, storagePath);

  @override
  Future<void> cancelRequest(String requestId) =>
      _delegate.cancelRequest(requestId);

  @override
  Future<JobRequest> acceptOffer({
    required String requestId,
    required String mechanicId,
  }) => _delegate.acceptOffer(requestId: requestId, mechanicId: mechanicId);

  @override
  Future<void> submitRating({
    required String requestId,
    required int stars,
    required String comment,
  }) => _delegate.submitRating(
    requestId: requestId,
    stars: stars,
    comment: comment,
  );
}
