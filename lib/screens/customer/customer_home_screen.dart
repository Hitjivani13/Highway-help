import 'dart:async';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/models/app_user.dart';
import 'package:highway_help/screens/customer/create_request_screen.dart';
import 'package:highway_help/screens/customer/nearby_services_screen.dart';
import 'package:highway_help/screens/customer/request_status_screen.dart';
import 'package:highway_help/services/request_photo_service.dart';
import 'package:highway_help/services/request_location_service.dart';
import 'package:highway_help/services/request_repository.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({
    super.key,
    this.user,
    this.repository,
    this.photoUploader,
    this.locationProvider,
    this.photoPicker,
  });

  final AppUser? user;
  final RequestRepository? repository;
  final RequestPhotoUploader? photoUploader;
  final RequestLocationProvider? locationProvider;
  final Future<Uint8List?> Function(ImageSource source)? photoPicker;

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late final RequestRepository _repository;
  RequestPhotoUploader? _photoUploader;
  late Stream<List<JobRequest>> _requestsStream;

  static const problems = <Map<String, Object>>[
    {'icon': Icons.tire_repair, 'label': 'Puncture'},
    {'icon': Icons.battery_charging_full, 'label': 'Battery'},
    {'icon': Icons.local_gas_station, 'label': 'Fuel'},
    {'icon': Icons.settings, 'label': 'Engine'},
    {'icon': Icons.local_shipping, 'label': 'Towing'},
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? FirebaseRequestRepository();
    _photoUploader = widget.photoUploader;
    _reloadRequests();
  }

  void _reloadRequests() {
    _requestsStream = _repository.watchMyRequests();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Customer')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'What problem are you facing?',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: problems.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.45,
            ),
            itemBuilder: (context, index) {
              final problem = problems[index];
              return Card(
                child: InkWell(
                  onTap: () => _openRequest(problem['label'] as String),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        problem['icon'] as IconData,
                        size: 32,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 8),
                      Text(problem['label'] as String),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            'Your help requests',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          StreamBuilder<List<JobRequest>>(
            stream: _requestsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.wifi_off),
                    title: const Text('Could not load your requests'),
                    subtitle: const Text(
                      'Check your connection. No new request is sent by retrying this list.',
                    ),
                    trailing: TextButton(
                      onPressed: () => setState(_reloadRequests),
                      child: const Text('Retry'),
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final requests = snapshot.data!;
              if (requests.isEmpty) {
                return const Card(
                  child: ListTile(
                    leading: Icon(Icons.assignment_outlined),
                    title: Text('No help requests yet'),
                    subtitle: Text(
                      'Your requests and statuses will appear here.',
                    ),
                  ),
                );
              }
              return Column(
                children: requests.map((request) {
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.car_repair),
                      ),
                      title: Text(request.problem),
                      subtitle: Text(
                        '${request.vehicleType.label} • '
                        '${request.statusLabel}\n${request.locationLabel}',
                      ),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openStatus(request),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NearbyServicesScreen(),
                ),
              );
            },
            icon: const Icon(Icons.map_outlined),
            label: const Text('Nearby petrol pumps and charging stations'),
          ),
        ],
      ),
    );
  }

  Future<void> _openRequest(String problem) async {
    final result = await Navigator.of(context).push<CreateRequestResult>(
      MaterialPageRoute<CreateRequestResult>(
        builder: (_) => CreateRequestScreen(
          problem: problem,
          customerName: widget.user?.name,
          repository: _repository,
          locationProvider: widget.locationProvider,
          photoPicker: widget.photoPicker,
        ),
      ),
    );

    if (result == null || !mounted) return;
    setState(_reloadRequests);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Request confirmed by the server')),
    );
    if (result.photoBytes != null) {
      unawaited(_uploadPhoto(result.request.id, result.photoBytes!));
    }
    await _openStatus(result.request);
  }

  Future<void> _openStatus(JobRequest request) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            RequestStatusScreen(requestId: request.id, repository: _repository),
      ),
    );
    if (mounted) setState(_reloadRequests);
  }

  Future<void> _uploadPhoto(String requestId, Uint8List bytes) async {
    try {
      final uploader = _photoUploader ??= FirebaseRequestPhotoUploader();
      final path = await uploader.upload(
        requestId: requestId,
        customerId: _repository.currentUserId,
        bytes: bytes,
      );
      await _repository.attachPhoto(requestId, path);
    } on RequestPhotoException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Request is sent, but its optional photo was not uploaded: '
              '${error.message}',
            ),
          ),
        );
      }
    } on RequestRepositoryException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Request is sent, but the photo could not be attached: '
              '${error.message}',
            ),
          ),
        );
      }
    }
  }
}
