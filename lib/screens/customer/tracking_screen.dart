import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/screens/customer/chat_screen.dart';
import 'package:highway_help/services/demo_repository.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/screens/customer/rating_screen.dart';
import 'package:highway_help/screens/customer/payment_screen.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.offer});

  final MechanicOffer offer;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Track mechanic')),
      body: ListView(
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
          const SizedBox(height: 16),
          ValueListenableBuilder<JobStatus>(
            valueListenable: DemoRepository.jobStatus,
            builder: (context, status, _) => Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.navigation)),
                title: Text(_statusTitle(status)),
                subtitle: const Text('Demo tracking location'),
              ),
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
                      DemoRepository.jobStatus.value != JobStatus.completed) {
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
          if (DemoRepository.jobStatus.value == JobStatus.completed ||
              DemoRepository.jobStatus.value == JobStatus.paid) ...[
            const SizedBox(height: 16),
            if (DemoRepository.jobStatus.value == JobStatus.completed)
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
            if (DemoRepository.jobStatus.value == JobStatus.completed)
              const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        RatingScreen(mechanicName: widget.offer.mechanicName),
                  ),
                );
              },
              child: const Text('Rate mechanic'),
            ),
          ],
        ],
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
