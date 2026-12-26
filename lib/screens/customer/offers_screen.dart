import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/mechanic_offer.dart';
import 'package:highway_help/services/demo_repository.dart';
import 'package:highway_help/screens/customer/tracking_screen.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/services/request_repository.dart';

class OffersScreen extends StatefulWidget {
  const OffersScreen({
    super.key,
    required this.requestId,
    required this.repository,
  });

  final String requestId;
  final RequestRepository repository;

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  late Stream<List<MechanicOffer>> _offersStream;
  String? _acceptingMechanicId;
  String? _acceptError;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _offersStream = widget.repository.watchOffers(widget.requestId);
  }

  Future<void> _acceptOffer(MechanicOffer offer) async {
    setState(() {
      _acceptingMechanicId = offer.mechanicId;
      _acceptError = null;
    });
    try {
      await widget.repository.acceptOffer(
        requestId: widget.requestId,
        mechanicId: offer.mechanicId,
      );
      if (!mounted) return;
      DemoRepository.acceptOffer(offer);
      DemoRepository.jobStatus.value = JobStatus.accepted;
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => TrackingScreen(offer: offer)),
      );
    } on RequestRepositoryException catch (error) {
      if (mounted) setState(() => _acceptError = error.message);
    } finally {
      if (mounted) setState(() => _acceptingMechanicId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mechanic offers')),
      body: StreamBuilder<List<MechanicOffer>>(
        stream: _offersStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load offers. Check your connection.'),
                    TextButton(
                      onPressed: () => setState(_reload),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final offers = snapshot.data!;
          if (offers.isEmpty) {
            return const Center(child: Text('No offers yet'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: offers.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final offer = offers[index];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer.mechanicName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Arrival: ${offer.arrivalMinutes} minutes'),
                      Text('Visit: ₹${offer.visitCharge}'),
                      Text('Repair: ₹${offer.repairCharge}'),
                      const Divider(),
                      Text(
                        'Estimated total: ₹${offer.estimatedTotal}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (_acceptError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _acceptError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _acceptingMechanicId == null
                            ? () => _acceptOffer(offer)
                            : null,
                        child: Text(
                          _acceptingMechanicId == offer.mechanicId
                              ? 'Confirming...'
                              : 'Accept offer',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
