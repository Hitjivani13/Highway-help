import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:highway_help/models/app_user.dart';
import 'package:highway_help/screens/mechanic/offer_screen.dart';
import 'package:highway_help/services/demo_repository.dart';
import 'package:highway_help/services/mechanic_marketplace_repository.dart';
import 'package:highway_help/services/request_location_service.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/models/mechanic_request.dart';

class MechanicHomeScreen extends StatefulWidget {
  const MechanicHomeScreen({
    super.key,
    this.user,
    this.repository,
    this.locationProvider,
  });

  final AppUser? user;
  final MechanicMarketplaceRepository? repository;
  final RequestLocationProvider? locationProvider;

  @override
  State<MechanicHomeScreen> createState() => _MechanicHomeScreenState();
}

class _MechanicHomeScreenState extends State<MechanicHomeScreen> {
  late final MechanicMarketplaceRepository _repository;
  late final RequestLocationProvider _locationProvider;
  late Stream<MechanicAvailability?> _availabilityStream;
  late Stream<List<JobRequest>> _acceptedRequestsStream;
  RequestLocation? _mechanicLocation;
  bool _changingAvailability = false;
  bool _restoringLocation = false;
  String? _actionError;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? FirebaseMechanicMarketplaceRepository();
    _locationProvider =
        widget.locationProvider ?? GeolocatorRequestLocationProvider();
    _reloadAvailability();
    _reloadAcceptedRequests();
  }

  void _reloadAvailability() {
    _availabilityStream = _repository.watchAvailability().asBroadcastStream();
  }

  void _reloadAcceptedRequests() {
    _acceptedRequestsStream = _repository.watchAcceptedRequests();
  }

  Future<void> _toggleOnline(bool online) async {
    setState(() {
      _changingAvailability = true;
      _actionError = null;
    });
    try {
      if (online) {
        _mechanicLocation = await _locationProvider.getCurrentLocation();
      }
      await _repository.setOnline(online);
      if (!online) _mechanicLocation = null;
    } on RequestLocationException catch (error) {
      if (mounted) setState(() => _actionError = error.message);
    } on MechanicMarketplaceException catch (error) {
      if (mounted) setState(() => _actionError = error.message);
    } finally {
      if (mounted) setState(() => _changingAvailability = false);
    }
  }

  Future<void> _restoreOnlineLocation() async {
    if (_restoringLocation || _mechanicLocation != null) return;
    _restoringLocation = true;
    try {
      _mechanicLocation = await _locationProvider.getCurrentLocation();
      if (mounted) setState(() => _actionError = null);
    } on RequestLocationException catch (error) {
      if (mounted) setState(() => _actionError = error.message);
    } finally {
      _restoringLocation = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mechanic'),
        actions: [
          StreamBuilder<MechanicAvailability?>(
            stream: _availabilityStream,
            builder: (context, snapshot) {
              final availability = snapshot.data;
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilterChip(
                  label: Text(
                    availability?.isOnline == true ? 'Online' : 'Offline',
                  ),
                  selected: availability?.isOnline == true,
                  onSelected:
                      snapshot.hasError ||
                          availability?.isApproved != true ||
                          _changingAvailability
                      ? null
                      : (value) => _toggleOnline(value),
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<MechanicAvailability?>(
        stream: _availabilityStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _MarketplaceMessage(
              message: 'Could not load mechanic status. Check your connection.',
              action: TextButton(
                onPressed: () => setState(_reloadAvailability),
                child: const Text('Retry'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final availability = snapshot.data;
          if (availability == null) {
            return const _MarketplaceMessage(
              message: 'Mechanic profile was not found. Sign in again.',
            );
          }
          if (!availability.isApproved) {
            return const _MarketplaceMessage(
              message:
                  'Your mechanic profile is pending approval. Online access '
                  'starts after admin approval.',
            );
          }
          if (availability.isOnline && _mechanicLocation == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) unawaited(_restoreOnlineLocation());
            });
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(widget.user?.name ?? 'Mechanic'),
                  subtitle: Text(
                    availability.isOnline
                        ? 'Online • location is used only in memory to sort nearby requests'
                        : 'Approved mechanic • currently offline. Location is requested only when you go online and is not stored.',
                  ),
                ),
              ),
              if (_actionError != null)
                _MarketplaceMessage(
                  message: _actionError!,
                  action: TextButton(
                    onPressed: () => _toggleOnline(true),
                    child: const Text('Retry'),
                  ),
                ),
              const SizedBox(height: 12),
              _AcceptedRequestList(
                stream: _acceptedRequestsStream,
                onRetry: () => setState(_reloadAcceptedRequests),
              ),
              const SizedBox(height: 12),
              Text(
                'Nearby requests',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (!availability.isOnline)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Go online to receive nearby requests'),
                  ),
                )
              else if (_mechanicLocation == null)
                const Center(child: CircularProgressIndicator())
              else
                _AvailableRequestList(
                  stream: _repository.watchAvailableRequests(),
                  mechanicLocation: _mechanicLocation!,
                  repository: _repository,
                ),
              ValueListenableBuilder<MechanicOffer?>(
                valueListenable: DemoRepository.acceptedOffer,
                builder: (context, acceptedOffer, _) {
                  if (acceptedOffer == null) return const SizedBox.shrink();
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.assignment_turned_in_outlined),
                      ),
                      title: const Text('Accepted job'),
                      subtitle: Text(
                        'Puncture • ${DemoRepository.jobStatus.value.name}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MechanicJobScreen(
                              mechanicName: acceptedOffer.mechanicName,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AcceptedRequestList extends StatelessWidget {
  const _AcceptedRequestList({required this.stream, required this.onRetry});

  final Stream<List<JobRequest>> stream;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<JobRequest>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: ListTile(
              title: const Text('Could not load accepted jobs.'),
              trailing: TextButton(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.data!.isEmpty) return const SizedBox.shrink();
        return Column(
          children: snapshot.data!.map((request) {
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.assignment_turned_in_outlined),
                ),
                title: Text(
                  '${request.problem} • ${request.vehicleType.label}',
                ),
                subtitle: Text(
                  'Accepted job • ${request.status.name}\n'
                  '${request.locationLabel}\n'
                  'Exact location: ${request.latitude.toStringAsFixed(5)}, '
                  '${request.longitude.toStringAsFixed(5)}',
                ),
                isThreeLine: true,
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _AvailableRequestList extends StatelessWidget {
  const _AvailableRequestList({
    required this.stream,
    required this.mechanicLocation,
    required this.repository,
  });

  final Stream<List<MechanicRequest>> stream;
  final RequestLocation mechanicLocation;
  final MechanicMarketplaceRepository repository;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<MechanicRequest>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _MarketplaceMessage(
            message: 'Could not load nearby requests. Check your connection.',
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final requests = [...snapshot.data!]
          ..sort(
            (a, b) =>
                Geolocator.distanceBetween(
                  mechanicLocation.latitude,
                  mechanicLocation.longitude,
                  a.latitude,
                  a.longitude,
                ).compareTo(
                  Geolocator.distanceBetween(
                    mechanicLocation.latitude,
                    mechanicLocation.longitude,
                    b.latitude,
                    b.longitude,
                  ),
                ),
          );
        if (requests.isEmpty) {
          return const Card(
            child: ListTile(title: Text('No active customer requests nearby')),
          );
        }
        return Column(
          children: requests.map((request) {
            final distanceKm =
                Geolocator.distanceBetween(
                  mechanicLocation.latitude,
                  mechanicLocation.longitude,
                  request.latitude,
                  request.longitude,
                ) /
                1000;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: const CircleAvatar(
                  child: Icon(Icons.notifications_active_outlined),
                ),
                title: Text(
                  '${request.problem} • ${request.vehicleType.label}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${request.locationLabel}\n${distanceKm.toStringAsFixed(1)} km away',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          OfferScreen(request: request, repository: repository),
                    ),
                  );
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _MarketplaceMessage extends StatelessWidget {
  const _MarketplaceMessage({required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}

class MechanicJobScreen extends StatefulWidget {
  const MechanicJobScreen({super.key, required this.mechanicName});

  final String mechanicName;

  @override
  State<MechanicJobScreen> createState() => _MechanicJobScreenState();
}

class _MechanicJobScreenState extends State<MechanicJobScreen> {
  final _codeController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _advance(JobStatus status) {
    DemoRepository.jobStatus.value = status;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Job progress')),
      body: ValueListenableBuilder<JobStatus>(
        valueListenable: DemoRepository.jobStatus,
        builder: (context, status, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Puncture',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Status: ${status.name}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (status == JobStatus.accepted) ...[
              const Text(
                'Enter the customer\'s start code:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'Start code',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  if (_codeController.text == DemoRepository.startCode) {
                    setState(() => _error = null);
                    _advance(JobStatus.arrived);
                  } else {
                    setState(() => _error = 'Incorrect start code');
                  }
                },
                child: const Text('Arrived'),
              ),
            ] else if (status == JobStatus.arrived)
              FilledButton(
                onPressed: () => _advance(JobStatus.working),
                child: const Text('Start work'),
              )
            else if (status == JobStatus.working)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Extra charge (₹)',
                      hintText: '0',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      DemoRepository.requestExtraCharge(
                        int.tryParse(value) ?? 0,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<bool>(
                    valueListenable: DemoRepository.extraChargeApproved,
                    builder: (context, approved, _) => FilledButton(
                      onPressed: () => _advance(JobStatus.completed),
                      child: Text(
                        approved
                            ? 'Mark work completed'
                            : 'Mark work completed (ask customer for extra)',
                      ),
                    ),
                  ),
                ],
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    status == JobStatus.completed
                        ? 'Work completed. Waiting for customer rating.'
                        : 'Job is paid and closed.',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
