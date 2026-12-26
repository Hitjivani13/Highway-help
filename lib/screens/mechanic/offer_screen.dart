import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/mechanic_request.dart';
import 'package:highway_help/services/mechanic_marketplace_repository.dart';

class OfferScreen extends StatefulWidget {
  const OfferScreen({
    super.key,
    required this.request,
    required this.repository,
  });

  final MechanicRequest request;
  final MechanicMarketplaceRepository repository;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  final _visitController = TextEditingController(text: '300');
  final _repairController = TextEditingController(text: '450');
  final _arrivalController = TextEditingController(text: '20');
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _visitController.dispose();
    _repairController.dispose();
    _arrivalController.dispose();
    super.dispose();
  }

  Future<void> _sendOffer() async {
    final visit = int.tryParse(_visitController.text.trim());
    final repair = int.tryParse(_repairController.text.trim());
    final arrival = int.tryParse(_arrivalController.text.trim());
    if (visit == null ||
        repair == null ||
        arrival == null ||
        visit < 0 ||
        repair < 0 ||
        arrival <= 0) {
      setState(
        () =>
            _error = 'Enter non-negative charges and a positive arrival time.',
      );
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.repository.sendOffer(
        requestId: widget.request.id,
        visitCharge: visit,
        repairCharge: repair,
        arrivalMinutes: arrival,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offer confirmed by the server')),
      );
    } on MechanicMarketplaceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.request.problem} offer')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('Customer location'),
              subtitle: Text(widget.request.locationLabel),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _visitController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Visit charge (₹)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _repairController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Repair charge (₹)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _arrivalController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Arrival time (minutes)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _sending ? null : _sendOffer,
            child: Text(_sending ? 'Waiting for server...' : 'Send offer'),
          ),
        ],
      ),
    );
  }
}
