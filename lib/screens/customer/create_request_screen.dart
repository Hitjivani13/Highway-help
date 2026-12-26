import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/services/request_location_service.dart';
import 'package:highway_help/services/request_repository.dart';

class CreateRequestResult {
  const CreateRequestResult({required this.request, required this.photoBytes});

  final JobRequest request;
  final Uint8List? photoBytes;
}

class CreateRequestScreen extends StatefulWidget {
  const CreateRequestScreen({
    super.key,
    required this.problem,
    this.customerName,
    this.repository,
    this.locationProvider,
    this.photoPicker,
  });

  final String problem;
  final String? customerName;
  final RequestRepository? repository;
  final RequestLocationProvider? locationProvider;
  final Future<Uint8List?> Function(ImageSource source)? photoPicker;

  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  late final RequestRepository _repository;
  late final RequestLocationProvider _locationProvider;
  late final String _requestId;
  final _noteController = TextEditingController();
  final _imagePicker = ImagePicker();
  Uint8List? _photoBytes;
  RequestLocation? _location;
  RequestLocationException? _locationError;
  String? _photoError;
  String? _submissionError;
  VehicleType _vehicleType = VehicleType.car;
  bool _loadingLocation = false;
  bool _submitting = false;
  bool _submissionStarted = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? FirebaseRequestRepository();
    _locationProvider =
        widget.locationProvider ?? GeolocatorRequestLocationProvider();
    _requestId = _repository.newRequestId();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final Uint8List? bytes;
      if (widget.photoPicker != null) {
        bytes = await widget.photoPicker!(source);
      } else {
        final photo = await _imagePicker.pickImage(source: source);
        if (photo == null) return;
        bytes = await photo.readAsBytes();
      }
      if (bytes == null) return;
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoError = null;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(
        () => _photoError =
            'Photo could not be selected. You can still send the request.',
      );
    }
  }

  Future<void> _shareLocation() async {
    setState(() {
      _loadingLocation = true;
      _locationError = null;
      _location = null;
    });

    try {
      final position = await _locationProvider.getCurrentLocation();
      if (!mounted) return;
      setState(() => _location = position);
    } on RequestLocationException catch (error) {
      if (!mounted) return;
      setState(() => _locationError = error);
    } finally {
      if (mounted) setState(() => _loadingLocation = false);
    }
  }

  Future<void> _openLocationSettings() async {
    final error = _locationError;
    if (error == null) return;
    try {
      final opened = error.reason == LocationFailureReason.serviceDisabled
          ? await _locationProvider.openLocationSettings()
          : await _locationProvider.openAppSettings();
      if (!opened && mounted) {
        setState(
          () => _locationError = const RequestLocationException(
            LocationFailureReason.unavailable,
            'Could not open settings. Enable location from your phone settings.',
          ),
        );
      }
    } on PlatformException {
      if (!mounted) return;
      setState(
        () => _locationError = const RequestLocationException(
          LocationFailureReason.unavailable,
          'Could not open settings. Enable location from your phone settings.',
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final location = _location;
    if (location == null) {
      setState(
        () => _submissionError =
            'Share your location before sending this help request.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _submissionStarted = true;
      _submissionError = null;
    });
    try {
      final request = await _repository.createRequest(
        requestId: _requestId,
        problem: widget.problem,
        vehicleType: _vehicleType,
        latitude: location.latitude,
        longitude: location.longitude,
        locationLabel: location.label,
        note: _noteController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context)
          .pop(CreateRequestResult(request: request, photoBytes: _photoBytes));
    } on RequestRepositoryException catch (error) {
      if (!mounted) return;
      setState(() {
        _submissionError =
            '${error.message} Your request was not confirmed. Retry safely.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.problem} request')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Help details',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<VehicleType>(
            initialValue: _vehicleType,
            decoration: const InputDecoration(
              labelText: 'Vehicle type',
              border: OutlineInputBorder(),
            ),
            items: VehicleType.values
                .map(
                  (vehicle) => DropdownMenuItem(
                    value: vehicle,
                    child: Text(vehicle.label),
                  ),
                )
                .toList(),
            onChanged: _submissionStarted
                ? null
                : (vehicle) {
                    if (vehicle != null) {
                      setState(() => _vehicleType = vehicle);
                    }
                  },
          ),
          const SizedBox(height: 16),
          const Text(
            'We use your location only for this help request so nearby help can '
            'find you. We do not track you in the background.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loadingLocation || _submissionStarted
                ? null
                : _shareLocation,
            icon: _loadingLocation
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location),
            label: Text(
              _loadingLocation
                  ? 'Getting location...'
                  : _location == null
                  ? 'Share location for this request'
                  : 'Refresh location',
            ),
          ),
          if (_location != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: const Text('Request location'),
                subtitle: Text(_location!.label),
              ),
            ),
          if (_locationError != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_locationError!.message),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (_locationError!.reason ==
                                LocationFailureReason.serviceDisabled ||
                            _locationError!.reason ==
                                LocationFailureReason.permissionDeniedForever)
                          TextButton(
                            onPressed: _openLocationSettings,
                            child: Text(
                              _locationError!.reason ==
                                      LocationFailureReason.serviceDisabled
                                  ? 'Open location settings'
                                  : 'Open app settings',
                            ),
                          ),
                        TextButton(
                          onPressed: _shareLocation,
                          child: const Text('Retry location'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            maxLines: 4,
            maxLength: 500,
            readOnly: _submissionStarted,
            decoration: const InputDecoration(
              labelText: 'Describe the problem',
              hintText: 'Example: rear tyre is completely flat',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Photo',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Optional. It is compressed before private upload.',
                  ),
                  const SizedBox(height: 8),
                  if (_photoBytes != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _photoBytes!,
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    Container(
                      height: 120,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F7FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo_outlined),
                          SizedBox(height: 8),
                          Text('No photo selected'),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submissionStarted
                              ? null
                              : () => _pickPhoto(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Camera'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submissionStarted
                              ? null
                              : () => _pickPhoto(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Gallery'),
                        ),
                      ),
                    ],
                  ),
                  if (_photoError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _photoError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_submissionError != null) ...[
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(child: Text(_submissionError!)),
                    TextButton(
                      onPressed: _submitting ? null : _submit,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _submitting || _location == null ? null : _submit,
            child: Text(
              _submitting ? 'Waiting for server...' : 'Send help request',
            ),
          ),
          if (_submitting)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Do not close the app. We will confirm only after the server saves it.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
