// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';

import 'package:highway_help/main.dart';
import 'package:highway_help/screens/auth/phone_login_screen.dart';
import 'package:highway_help/screens/customer/create_request_screen.dart';
import 'package:highway_help/screens/mechanic/mechanic_home_screen.dart';
import 'package:highway_help/screens/customer/offers_screen.dart';
import 'package:highway_help/services/demo_repository.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/models/mechanic_request.dart';
import 'package:highway_help/screens/customer/payment_screen.dart';
import 'package:highway_help/screens/admin/admin_home_screen.dart';
import 'package:highway_help/services/phone_auth_service.dart';
import 'package:highway_help/screens/customer/nearby_services_screen.dart';
import 'package:highway_help/core/connectivity/connectivity_banner.dart';
import 'package:highway_help/services/request_location_service.dart';
import 'package:highway_help/services/request_photo_service.dart';
import 'package:highway_help/services/request_repository.dart';
import 'package:highway_help/services/mechanic_marketplace_repository.dart';
import 'package:highway_help/screens/customer/request_status_screen.dart';
import 'package:highway_help/screens/customer/customer_home_screen.dart';

void main() {
  test('mechanic feed location is coarse and differs from exact location', () {
    for (final (latitude, longitude) in [(22.3039, 70.8022), (22.30, 70.80)]) {
      final coarse = MechanicRequest.coarseLocation(latitude, longitude);

      expect(
        coarse.latitude * 100,
        closeTo((coarse.latitude * 100).round(), 1e-8),
      );
      expect(
        coarse.longitude * 100,
        closeTo((coarse.longitude * 100).round(), 1e-8),
      );
      expect(
        (coarse.latitude - latitude).abs(),
        inInclusiveRange(0.001, 0.011),
      );
      expect(
        (coarse.longitude - longitude).abs(),
        inInclusiveRange(0.001, 0.011),
      );
    }
  });

  testWidgets('shows customer and mechanic role choices', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const HighwayHelpApp());

    expect(find.text('I need roadside help'), findsOneWidget);
    expect(find.text('I am a mechanic'), findsOneWidget);
  });

  testWidgets('customer phone login uses the auth gateway', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneLoginScreen(
          role: 'customer',
          authGateway: FakePhoneAuthGateway(),
          requestRepository: FakeRequestRepository(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();

    expect(
      find.text('Enter the verification code sent by SMS'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.enterText(find.byType(TextField).at(2), 'Test Customer');
    await tester.tap(find.text('Verify and continue'));
    await tester.pumpAndSettle();

    expect(find.text('What problem are you facing?'), findsOneWidget);
  });

  testWidgets('request is retried with same id until server confirms it', (
    WidgetTester tester,
  ) async {
    final repository = FakeRequestRepository()..failNextCreate = true;
    await tester.pumpWidget(
      MaterialApp(
        home: _RequestFormHost(
          repository: repository,
          locationProvider: FakeRequestLocationProvider(),
        ),
      ),
    );

    await tester.tap(find.text('Open request form'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('We use your location only for this help request'),
      findsOneWidget,
    );

    await tester.tap(find.text('Share location for this request'));
    await tester.pumpAndSettle();
    expect(find.text('23.02250, 72.57140'), findsOneWidget);

    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send help request'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Your request was not confirmed'),
      findsOneWidget,
    );
    expect(find.text('Server confirmed: Requested'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Server confirmed: Requested'), findsOneWidget);
    expect(repository.createRequestIds, hasLength(2));
    expect(repository.createRequestIds.first, repository.createRequestIds.last);
    expect(repository.lastCreatedRequest?.vehicleType, VehicleType.car);
  });

  testWidgets('repeated submit taps create one request at a time', (
    WidgetTester tester,
  ) async {
    final repository = FakeRequestRepository()..createGate = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: _RequestFormHost(
          repository: repository,
          locationProvider: FakeRequestLocationProvider(),
        ),
      ),
    );

    await tester.tap(find.text('Open request form'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share location for this request'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send help request'));
    await tester.pump();

    final pendingButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Waiting for server...'),
    );
    expect(pendingButton.onPressed, isNull);
    expect(repository.createRequestIds, hasLength(1));
    await tester.tap(find.text('Waiting for server...'));
    await tester.pump();
    expect(repository.createRequestIds, hasLength(1));

    repository.createGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Server confirmed: Requested'), findsOneWidget);
    expect(repository.createRequestIds, hasLength(1));
  });

  testWidgets('GPS and denied permission show recoverable guidance', (
    WidgetTester tester,
  ) async {
    final location = FakeRequestLocationProvider()
      ..failure = const RequestLocationException(
        LocationFailureReason.serviceDisabled,
        'Turn on GPS/location to share your breakdown location.',
      );
    await tester.pumpWidget(
      MaterialApp(
        home: CreateRequestScreen(
          problem: 'Battery',
          repository: FakeRequestRepository(),
          locationProvider: location,
        ),
      ),
    );

    await tester.tap(find.text('Share location for this request'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Turn on GPS/location'), findsOneWidget);
    expect(find.text('Open location settings'), findsOneWidget);
    expect(find.text('Retry location'), findsOneWidget);
  });

  testWidgets('denied location permission can be retried', (
    WidgetTester tester,
  ) async {
    final location = FakeRequestLocationProvider()
      ..failure = const RequestLocationException(
        LocationFailureReason.permissionDenied,
        'Location permission was denied. Allow it to request roadside help.',
      );
    await tester.pumpWidget(
      MaterialApp(
        home: CreateRequestScreen(
          problem: 'Battery',
          repository: FakeRequestRepository(),
          locationProvider: location,
        ),
      ),
    );

    await tester.tap(find.text('Share location for this request'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Location permission was denied'),
      findsOneWidget,
    );
    expect(find.text('Retry location'), findsOneWidget);
  });

  testWidgets('customer can cancel their requested job', (
    WidgetTester tester,
  ) async {
    final repository = FakeRequestRepository();
    final request = await repository.createRequest(
      requestId: 'request-cancel',
      problem: 'Puncture',
      vehicleType: VehicleType.bike,
      latitude: 22.3,
      longitude: 70.8,
      locationLabel: '22.30000, 70.80000',
      note: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RequestStatusScreen(
          requestId: request.id,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cancel request'));

    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel request').last);
    await tester.pumpAndSettle();

    expect(repository.cancelledRequestIds, contains(request.id));
    expect(find.text('Status: Cancelled'), findsOneWidget);
    expect(find.text('Cancel request'), findsNothing);
  });

  testWidgets('customer can open offers for their own request', (
    WidgetTester tester,
  ) async {
    final repository = FakeRequestRepository()
      ..addOffer(
        const MechanicOffer(
          requestId: 'request-offers',
          mechanicName: 'Approved Mechanic',
          visitCharge: 250,
          repairCharge: 500,
          arrivalMinutes: 18,
        ),
      );
    final request = await repository.createRequest(
      requestId: 'request-offers',
      problem: 'Battery',
      vehicleType: VehicleType.car,
      latitude: 22.3,
      longitude: 70.8,
      locationLabel: '22.30000, 70.80000',
      note: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RequestStatusScreen(
          requestId: request.id,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('View mechanic offers'));
    await tester.pumpAndSettle();

    expect(find.text('Approved Mechanic'), findsOneWidget);
    expect(find.text('Arrival: 18 minutes'), findsOneWidget);
    expect(find.text('Estimated total: ₹750'), findsOneWidget);
  });

  testWidgets('a failed optional photo upload does not block the request', (
    WidgetTester tester,
  ) async {
    final repository = FakeRequestRepository();
    final photoUploader = FailingRequestPhotoUploader();
    final photoBytes = Uint8List.fromList(
      image.encodePng(image.Image(width: 8, height: 8)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CustomerHomeScreen(
          repository: repository,
          photoUploader: photoUploader,
          locationProvider: FakeRequestLocationProvider(),
          photoPicker: (_) async => photoBytes,
        ),
      ),
    );

    await tester.tap(find.text('Puncture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share location for this request'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send help request'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(repository.createRequestIds, hasLength(1));
    expect(repository.lastCreatedRequest?.status, JobStatus.requested);
    expect(photoUploader.uploadCalls, 1);
    expect(
      find.textContaining(
        'Request is sent, but its optional photo was not uploaded',
      ),
      findsOneWidget,
    );
  });

  test('selected request photos are compressed to JPEG', () {
    final original = Uint8List.fromList(
      image.encodePng(image.Image(width: 1600, height: 900)),
    );
    final compressed = compressRequestPhoto(original);
    final decoded = image.decodeImage(compressed);

    expect(decoded, isNotNull);
    expect(decoded!.width, 1280);
    expect(compressed.length, lessThanOrEqualTo(1024 * 1024));
  });

  testWidgets('mechanic can go online and see nearby requests', (
    WidgetTester tester,
  ) async {
    final marketplace = FakeMechanicMarketplaceRepository(
      availability: const MechanicAvailability(
        approvalStatus: 'approved',
        isOnline: false,
      ),
      requests: [
        MechanicRequest(
          id: 'near',
          problem: 'Puncture',
          vehicleType: VehicleType.car,
          locationLabel: 'NH47',
          latitude: 23.023,
          longitude: 72.5714,
          createdAt: DateTime(2026),
        ),
        MechanicRequest(
          id: 'far',
          problem: 'Battery',
          vehicleType: VehicleType.bike,
          locationLabel: 'NH47 further',
          latitude: 23.05,
          longitude: 72.5714,
          createdAt: DateTime(2026),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MechanicHomeScreen(
          repository: marketplace,
          locationProvider: FakeRequestLocationProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Go online to receive nearby requests'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Offline'));
    await tester.pumpAndSettle();

    expect(find.text('Puncture • Car'), findsOneWidget);
    expect(find.text('Battery • Bike'), findsOneWidget);
    final punctureY = tester.getTopLeft(find.text('Puncture • Car')).dy;
    final batteryY = tester.getTopLeft(find.text('Battery • Bike')).dy;
    expect(punctureY, lessThan(batteryY));
    await tester.tap(find.text('Puncture • Car'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send offer'));
    await tester.pumpAndSettle();
    expect(marketplace.offers['near']?.visitCharge, 300);
    expect(marketplace.offers['near']?.repairCharge, 450);
  });

  testWidgets('accepted mechanic sees the exact assigned job location', (
    WidgetTester tester,
  ) async {
    final marketplace =
        FakeMechanicMarketplaceRepository(
            availability: const MechanicAvailability(
              approvalStatus: 'approved',
              isOnline: false,
            ),
            requests: const [],
          )
          ..acceptedRequests.add(
            JobRequest(
              id: 'accepted-job',
              problem: 'Battery',
              vehicleType: VehicleType.car,
              locationLabel: '123 Main Road',
              latitude: 22.3039,
              longitude: 70.8022,
              status: JobStatus.accepted,
              acceptedMechanicId: 'test-mechanic',
            ),
          );
    await tester.pumpWidget(
      MaterialApp(home: MechanicHomeScreen(repository: marketplace)),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('123 Main Road'), findsOneWidget);
    expect(find.textContaining('22.30390, 70.80220'), findsOneWidget);
  });

  testWidgets('customer can accept an offer and open chat', (
    WidgetTester tester,
  ) async {
    final requestRepository = FakeRequestRepository()
      ..addOffer(
        const MechanicOffer(
          requestId: 'HH-1001',
          mechanicId: 'mechanic-42',
          mechanicName: 'Rahul Patel',
          visitCharge: 300,
          repairCharge: 450,
          arrivalMinutes: 20,
        ),
      );
    await tester.pumpWidget(
      MaterialApp(
        home: OffersScreen(requestId: 'HH-1001', repository: requestRepository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Accept offer'));
    await tester.pumpAndSettle();

    expect(requestRepository.acceptedMechanicId, 'mechanic-42');
    expect(find.text('Track mechanic'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);

    await tester.tap(find.text('Chat with mechanic'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'I am near km 48');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();

    expect(find.text('You: I am near km 48'), findsOneWidget);
  });

  testWidgets('mechanic start code controls work status', (
    WidgetTester tester,
  ) async {
    final marketplace = FakeMechanicMarketplaceRepository(
      availability: const MechanicAvailability(
        approvalStatus: 'approved',
        isOnline: false,
      ),
      requests: const [],
    );
    final request = JobRequest(
      id: 'accepted-job',
      problem: 'Puncture',
      vehicleType: VehicleType.car,
      locationLabel: 'Test location',
      latitude: 22.3039,
      longitude: 70.8022,
      status: JobStatus.accepted,
      acceptedMechanicId: 'test-mechanic',
    );
    marketplace.acceptedRequests.add(request);
    await tester.pumpWidget(
      MaterialApp(home: MechanicHomeScreen(repository: marketplace)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Puncture • Car'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '0000');
    await tester.tap(find.text('Arrived'));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect start code'), findsOneWidget);
    expect(marketplace.startCodeAttempts, 1);

    await tester.enterText(find.byType(TextField), '2468');
    await tester.tap(find.text('Arrived'));
    await tester.pumpAndSettle();

    expect(marketplace.startCodeAttempts, 2);
    expect(marketplace.advancedStatus, JobStatus.arrived);
    expect(find.text('Start work'), findsOneWidget);
    await tester.tap(find.text('Start work'));
    await tester.pumpAndSettle();
    expect(marketplace.advancedStatus, JobStatus.working);
    await tester.tap(find.text('Mark work completed (ask customer for extra)'));
    await tester.pumpAndSettle();
    expect(marketplace.advancedStatus, JobStatus.completed);
  });

  testWidgets('cash payment marks the demo job paid', (
    WidgetTester tester,
  ) async {
    DemoRepository.jobStatus.value = JobStatus.completed;
    await tester.pumpWidget(
      const MaterialApp(
        home: PaymentScreen(
          offer: MechanicOffer(
            requestId: 'HH-1001',
            mechanicName: 'Rahul Patel',
            visitCharge: 300,
            repairCharge: 450,
            arrivalMinutes: 20,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pay cash'));
    await tester.pumpAndSettle();

    expect(DemoRepository.jobStatus.value, JobStatus.paid);
    expect(DemoRepository.paymentMethod.value, 'cash');
  });

  testWidgets('admin can approve a mechanic and resolve a complaint', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AdminHomeScreen()));

    await tester.tap(find.text('Approve').first);
    await tester.pump();
    expect(find.text('Approved').first, findsOneWidget);

    await tester.tap(find.text('Complaints'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolve'));
    await tester.pump();
    expect(find.textContaining('Resolved'), findsOneWidget);
  });

  testWidgets('nearby services can filter charging stations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: NearbyServicesScreen()));

    await tester.tap(find.text('Charging stations'));
    await tester.pump();

    expect(find.text('Bavla EV Charging'), findsOneWidget);
    expect(find.text('Sanand Highway Fuel'), findsNothing);
  });

  testWidgets('connectivity banner wraps app content', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ConnectivityBanner(child: Text('App content'))),
      ),
    );
    await tester.pump();

    expect(find.text('App content'), findsOneWidget);
  });
}

class FakePhoneAuthGateway implements PhoneAuthGateway {
  @override
  Future<void> sendCode({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function() onVerificationCompleted,
    required void Function(String message) onError,
  }) async {
    onCodeSent('test-verification-id');
  }

  @override
  Future<void> verifyCode({
    required String verificationId,
    required String smsCode,
  }) async {
    if (smsCode != '123456') {
      throw const PhoneAuthException('Invalid test code');
    }
  }

  @override
  Future<void> saveUserProfile({
    required String name,
    required String phoneNumber,
    required String role,
    String? vehicle,
  }) async {}
}

class FakeRequestRepository implements RequestRepository {
  final Map<String, JobRequest> _requests = {};
  final _requestChanges = StreamController<JobRequest>.broadcast(sync: true);
  final createRequestIds = <String>[];
  final cancelledRequestIds = <String>[];
  int _nextId = 0;
  bool failNextCreate = false;
  Completer<void>? createGate;
  JobRequest? lastCreatedRequest;
  String? acceptedMechanicId;

  @override
  String newRequestId() => 'request-${_nextId++}';

  @override
  String get currentUserId => 'test-customer';

  @override
  Stream<List<JobRequest>> watchMyRequests() =>
      Stream.value(_requests.values.toList());

  @override
  Stream<JobRequest?> watchRequest(String requestId) async* {
    yield _requests[requestId];
    await for (final request in _requestChanges.stream) {
      if (request.id == requestId) yield request;
    }
  }

  final List<MechanicOffer> _offers = [];

  void addOffer(MechanicOffer offer) => _offers.add(offer);

  @override
  Stream<List<MechanicOffer>> watchOffers(String requestId) => Stream.value(
    _offers.where((offer) => offer.requestId == requestId).toList(),
  );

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
    createRequestIds.add(requestId);
    if (failNextCreate) {
      failNextCreate = false;
      throw const RequestRepositoryException(
        'Could not reach the server. Check your connection and retry.',
      );
    }
    await createGate?.future;
    final request = _requests.putIfAbsent(
      requestId,
      () => JobRequest(
        id: requestId,
        problem: problem,
        vehicleType: vehicleType,
        locationLabel: locationLabel,
        latitude: latitude,
        longitude: longitude,
        note: note,
        status: JobStatus.requested,
        createdAt: DateTime.now(),
      ),
    );
    lastCreatedRequest = request;
    return request;
  }

  @override
  Future<void> attachPhoto(String requestId, String storagePath) async {
    final request = _requests[requestId]!;
    final updated = JobRequest(
      id: request.id,
      problem: request.problem,
      vehicleType: request.vehicleType,
      locationLabel: request.locationLabel,
      latitude: request.latitude,
      longitude: request.longitude,
      note: request.note,
      status: request.status,
      photoPath: storagePath,
      createdAt: request.createdAt,
    );
    _requests[requestId] = updated;
    _requestChanges.add(updated);
  }

  @override
  Future<void> cancelRequest(String requestId) async {
    final request = _requests[requestId]!;
    final cancelled = JobRequest(
      id: request.id,
      problem: request.problem,
      vehicleType: request.vehicleType,
      locationLabel: request.locationLabel,
      latitude: request.latitude,
      longitude: request.longitude,
      note: request.note,
      status: JobStatus.cancelled,
      photoPath: request.photoPath,
      createdAt: request.createdAt,
    );
    _requests[requestId] = cancelled;
    cancelledRequestIds.add(requestId);
    _requestChanges.add(cancelled);
  }

  @override
  Future<JobRequest> acceptOffer({
    required String requestId,
    required String mechanicId,
  }) async {
    acceptedMechanicId = mechanicId;
    final request = _requests[requestId];
    if (request != null) {
      return JobRequest(
        id: request.id,
        problem: request.problem,
        vehicleType: request.vehicleType,
        locationLabel: request.locationLabel,
        latitude: request.latitude,
        longitude: request.longitude,
        status: JobStatus.accepted,
        note: request.note,
        photoPath: request.photoPath,
        createdAt: request.createdAt,
        acceptedMechanicId: mechanicId,
      );
    }

    return JobRequest(
      id: requestId,
      problem: 'Puncture',
      vehicleType: VehicleType.car,
      locationLabel: 'Test location',
      latitude: 0,
      longitude: 0,
      status: JobStatus.accepted,
      acceptedMechanicId: mechanicId,
    );
  }

  @override
  Future<void> submitRating({
    required String requestId,
    required int stars,
    required String comment,
  }) async {}
}

class FakeMechanicMarketplaceRepository
    implements MechanicMarketplaceRepository {
  FakeMechanicMarketplaceRepository({
    required this.availability,
    required this.requests,
  });

  MechanicAvailability? availability;
  final List<MechanicRequest> requests;
  final List<JobRequest> acceptedRequests = [];
  final _availabilityChanges =
      StreamController<MechanicAvailability?>.broadcast(sync: true);
  final offers = <String, MechanicOffer>{};
  JobStatus? advancedStatus;
  int startCodeAttempts = 0;

  @override
  String get currentUserId => 'test-mechanic';

  @override
  Stream<MechanicAvailability?> watchAvailability() async* {
    yield availability;
    yield* _availabilityChanges.stream;
  }

  @override
  Future<void> setOnline(bool isOnline) async {
    availability = MechanicAvailability(
      approvalStatus: availability!.approvalStatus,
      isOnline: isOnline,
    );
    _availabilityChanges.add(availability);
  }

  @override
  Stream<List<MechanicRequest>> watchAvailableRequests() =>
      Stream.value(requests);

  @override
  Stream<List<JobRequest>> watchAcceptedRequests() =>
      Stream.value(acceptedRequests);

  @override
  Future<void> advanceRequestStatus({
    required String requestId,
    required JobStatus status,
    String? startCode,
  }) async {
    if (status == JobStatus.arrived) {
      startCodeAttempts++;
      if (startCode != '2468') {
        throw const MechanicMarketplaceException('Incorrect start code');
      }
    }
    advancedStatus = status;
  }

  @override
  Future<MechanicOffer> sendOffer({
    required String requestId,
    required int visitCharge,
    required int repairCharge,
    required int arrivalMinutes,
  }) async {
    final offer = MechanicOffer(
      requestId: requestId,
      mechanicId: currentUserId,
      mechanicName: 'Test Mechanic',
      visitCharge: visitCharge,
      repairCharge: repairCharge,
      arrivalMinutes: arrivalMinutes,
    );
    offers[requestId] = offer;
    return offer;
  }
}

class FakeRequestLocationProvider implements RequestLocationProvider {
  RequestLocationException? failure;

  @override
  Future<RequestLocation> getCurrentLocation() async {
    if (failure != null) throw failure!;
    return const RequestLocation(latitude: 23.0225, longitude: 72.5714);
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class FailingRequestPhotoUploader implements RequestPhotoUploader {
  int uploadCalls = 0;

  @override
  Future<String> upload({
    required String requestId,
    required String customerId,
    required Uint8List bytes,
  }) async {
    uploadCalls++;
    throw const RequestPhotoException(
      'Cloud Storage is not set up. The photo was not uploaded.',
    );
  }
}

class _RequestFormHost extends StatefulWidget {
  const _RequestFormHost({
    required this.repository,
    required this.locationProvider,
  });

  final RequestRepository repository;
  final RequestLocationProvider locationProvider;

  @override
  State<_RequestFormHost> createState() => _RequestFormHostState();
}

class _RequestFormHostState extends State<_RequestFormHost> {
  JobRequest? _confirmedRequest;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_confirmedRequest != null)
              Text('Server confirmed: ${_confirmedRequest!.statusLabel}'),
            TextButton(
              onPressed: () async {
                final result = await Navigator.of(context)
                    .push<CreateRequestResult>(
                      MaterialPageRoute<CreateRequestResult>(
                        builder: (_) => CreateRequestScreen(
                          problem: 'Puncture',
                          repository: widget.repository,
                          locationProvider: widget.locationProvider,
                        ),
                      ),
                    );
                if (result != null && mounted) {
                  setState(() => _confirmedRequest = result.request);
                }
              },
              child: const Text('Open request form'),
            ),
          ],
        ),
      ),
    );
  }
}
