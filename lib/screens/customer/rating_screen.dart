import 'package:material_ui/material_ui.dart';

import 'package:highway_help/services/request_repository.dart';

class RatingScreen extends StatefulWidget {
  const RatingScreen({
    super.key,
    required this.requestId,
    required this.mechanicName,
    required this.repository,
  });

  final String requestId;
  final String mechanicName;
  final RequestRepository repository;

  @override
  State<RatingScreen> createState() => _RatingScreenState();
}

class _RatingScreenState extends State<RatingScreen> {
  int _stars = 5;
  final _commentController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.submitRating(
        requestId: widget.requestId,
        stars: _stars,
        comment: _commentController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Rating confirmed')));
    } on RequestRepositoryException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rate mechanic')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            widget.mechanicName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              final star = index + 1;
              return IconButton(
                icon: Icon(
                  star <= _stars ? Icons.star : Icons.star_border,
                  color: Colors.amber,
                  size: 38,
                ),
                onPressed: () => setState(() => _stars = star),
              );
            }),
          ),
          Text('$_stars out of 5', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          TextField(
            controller: _commentController,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Comment (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? 'Submitting...' : 'Submit rating'),
          ),
        ],
      ),
    );
  }
}
