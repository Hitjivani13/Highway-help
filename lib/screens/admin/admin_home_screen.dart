import 'package:material_ui/material_ui.dart';

import 'package:highway_help/models/admin_record.dart';
import 'package:highway_help/models/job_request.dart';
import 'package:highway_help/services/demo_repository.dart';

class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Mechanics'),
              Tab(text: 'Jobs'),
              Tab(text: 'Complaints'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ValueListenableBuilder<List<MechanicApplication>>(
              valueListenable: DemoRepository.mechanicApplications,
              builder: (context, applications, _) {
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: applications.length,
                  itemBuilder: (context, index) {
                    final application = applications[index];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              application.name,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(application.phone),
                            Text(application.services),
                            const SizedBox(height: 12),
                            Text(
                              application.approved
                                  ? 'Approved'
                                  : 'Pending approval',
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      DemoRepository.setMechanicApproved(
                                        application.phone,
                                        false,
                                      );
                                    },
                                    child: const Text('Reject'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () {
                                      DemoRepository.setMechanicApproved(
                                        application.phone,
                                        true,
                                      );
                                    },
                                    child: const Text('Approve'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            ValueListenableBuilder<JobStatus>(
              valueListenable: DemoRepository.jobStatus,
              builder: (context, status, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.assignment_outlined),
                      ),
                      title: const Text('HH-1001 • Puncture'),
                      subtitle: Text('Status: ${status.name}'),
                    ),
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<List<ComplaintRecord>>(
              valueListenable: DemoRepository.complaints,
              builder: (context, complaints, _) {
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: complaints.length,
                  itemBuilder: (context, index) {
                    final complaint = complaints[index];
                    return Card(
                      child: ListTile(
                        title: Text(complaint.id),
                        subtitle: Text(
                          '${complaint.description}\n'
                          '${complaint.resolved ? 'Resolved' : 'Open'}',
                        ),
                        isThreeLine: true,
                        trailing: complaint.resolved
                            ? const Icon(Icons.check_circle)
                            : FilledButton(
                                onPressed: () {
                                  DemoRepository.setComplaintResolved(
                                    complaint.id,
                                  );
                                },
                                child: const Text('Resolve'),
                              ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
