import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/screens/customer/chat_screen.dart';
import 'package:highway_help/services/demo_repository.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/screens/customer/rating_screen.dart';
import 'package:highway_help/screens/customer/payment_screen.dart';
import 'package:highway_help/services/request_repository.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({
    super.key,
    required this.offer,
    required this.requestId,
    required this.repository,
    this.startCode,
  });

  final MechanicOffer offer;
  final String requestId;
  final String? startCode;
  final RequestRepository repository;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  late Stream<JobRequest?> _requestStream;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _requestStream = widget.repository.watchRequest(widget.requestId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Track mechanic')),
      body: StreamBuilder<JobRequest?>(
        stream: _requestStream,
        builder: (context, snapshot) {
          final request = snapshot.data;
          final startCode = request?.startCode ?? widget.startCode;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Icon(Icons.directions_car, size: 52),
                      const SizedBox(height: 12),
                      Text(
                        widget.offer.mechanicName,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Estimated arrival: '
                        '${widget.offer.arrivalMinutes} minutes',
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '+91 98765 43210',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              if (startCode != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: Text('Mechanic start code: $startCode'),
                    subtitle: const Text(
                      'Share this code with the mechanic when they arrive.',
                    ),
                  ),
                ),
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.navigation)),
                  title: Text(
                    snapshot.hasError
                        ? 'Could not refresh job status'
                        : request == null
                        ? 'Loading job status...'
                        : _statusTitle(request.status),
                  ),
                  subtitle: const Text('Demo tracking location'),
                  trailing: snapshot.hasError
                      ? TextButton(
                          onPressed: () => setState(_reload),
                          child: const Text('Retry'),
                        )
                      : null,
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: DemoRepository.extraChargeApproved,
                builder: (context, approved, _) {
                  return ValueListenableBuilder<int>(
                    valueListenable: DemoRepository.extraCharge,
                    builder: (context, extraCharge, _) {
                      if (extraCharge <= 0 ||
                          approved ||
                          request?.status != JobStatus.completed) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Extra charge approval',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Text('Mechanic requests ₹$extraCharge'),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: DemoRepository.approveExtraCharge,
                                  child: const Text('Approve extra charge'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ChatScreen(mechanicName: widget.offer.mechanicName),
                    ),
                  );
                },
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Chat with mechanic'),
              ),
              if (request?.status == JobStatus.completed ||
                  request?.status == JobStatus.paid) ...[
                const SizedBox(height: 16),
                if (request?.status == JobStatus.completed)
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PaymentScreen(offer: widget.offer),
                        ),
                      );
                    },
                    child: const Text('Choose payment'),
                  ),
                if (request?.status == JobStatus.completed)
                  const SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RatingScreen(
                          requestId: widget.requestId,
                          mechanicName: widget.offer.mechanicName,
                          repository: widget.repository,
                        ),
                      ),
                    );
                  },
                  child: const Text('Rate mechanic'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _statusTitle(JobStatus status) {
    switch (status) {
      case JobStatus.accepted:
        return 'Mechanic is on the way';
      case JobStatus.arrived:
        return 'Mechanic has arrived';
      case JobStatus.working:
        return 'Repair work is in progress';
      case JobStatus.completed:
        return 'Work completed';
      case JobStatus.paid:
        return 'Payment complete';
      default:
        return 'Request status: ${status.name}';
    }
  }
}
