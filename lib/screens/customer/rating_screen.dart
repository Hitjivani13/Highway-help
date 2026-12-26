import 'package:material_ui/material_ui.dart';

import 'package:highway_help/services/demo_repository.dart';
import 'package:highway_help/models/job_request.dart';

class RatingScreen extends StatefulWidget {
  const RatingScreen({super.key, required this.mechanicName});

  final String mechanicName;

  @override
  State<RatingScreen> createState() => _RatingScreenState();
}

class _RatingScreenState extends State<RatingScreen> {
  int _stars = 5;
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _submit() {
    if (DemoRepository.jobStatus.value != JobStatus.paid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment must be completed first')),
      );
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Rating submitted')));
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
            decoration: const InputDecoration(
              labelText: 'Comment (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _submit, child: const Text('Submit rating')),
        ],
      ),
    );
  }
}
