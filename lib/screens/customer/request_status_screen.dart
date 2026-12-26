import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/screens/customer/offers_screen.dart';
import 'package:highway_help/services/request_repository.dart';

class RequestStatusScreen extends StatefulWidget {
  const RequestStatusScreen({
    super.key,
    required this.requestId,
    required this.repository,
  });

  final String requestId;
  final RequestRepository repository;

  @override
  State<RequestStatusScreen> createState() => _RequestStatusScreenState();
}

class _RequestStatusScreenState extends State<RequestStatusScreen> {
  late Stream<JobRequest?> _requestStream;
  bool _canceling = false;
  String? _actionError;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _requestStream = widget.repository.watchRequest(widget.requestId);
  }

  Future<void> _cancel(JobRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _canceling = true;
      _actionError = null;
    });
    try {
      await widget.repository.cancelRequest(request.id);
    } on RequestRepositoryException catch (error) {
      if (mounted) setState(() => _actionError = error.message);
    } finally {
      if (mounted) setState(() => _canceling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Request status')),
      body: StreamBuilder<JobRequest?>(
        stream: _requestStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _RetryMessage(
              message: 'Could not refresh this request. Check your connection and retry.',
              onRetry: () => setState(_reload),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final request = snapshot.data;
          if (request == null) {
            return const Center(child: Text('Request not found.'));
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.problem,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text('Vehicle: ${request.vehicleType.label}'),
                      Text('Status: ${request.statusLabel}'),
                      Text('Location: ${request.locationLabel}'),
                      if (request.startCode != null &&
                          request.status != JobStatus.cancelled)
                        Text(
                          'Start code: ${request.startCode}. '
                          'Share it with the mechanic when they arrive.',
                        ),
                      if (request.note?.isNotEmpty == true)
                        Text('Details: ${request.note}'),
                      if (request.photoPath != null)
                        const Text('Photo: uploaded privately'),
                    ],
                  ),
                ),
              ),
              if (_actionError != null)
                _RetryMessage(
                  message: _actionError!,
                  onRetry: () => _cancel(request),
                ),
              if (request.status == JobStatus.requested) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => OffersScreen(
                          requestId: request.id,
                          repository: widget.repository,
                        ),
                      ),
                    );
                  },
                  child: const Text('View mechanic offers'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: _canceling ? null : () => _cancel(request),
                  child: Text(_canceling ? 'Cancelling...' : 'Cancel request'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _RetryMessage extends StatelessWidget {
  const _RetryMessage({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
