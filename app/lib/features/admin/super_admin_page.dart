import 'package:efunda_core/efunda_core.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../data/template_repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import 'audit_log_screen.dart';

/// Platform staff only (custom claim platformAdmin): all organisations and the app error logs.
/// Same hub layout as every eFundaSA app (efunda_core AdminHub).
class SuperAdminPage extends StatelessWidget {
  const SuperAdminPage({super.key, required this.repo});

  final Repository repo;

  @override
  Widget build(BuildContext context) {
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return AdminHub(
      header: Text('Platform staff only. Schools never see this.', style: Theme.of(context).textTheme.bodySmall),
      items: [
        AdminHubItem(
          title: 'Organisations',
          subtitle: 'Schools, churches, businesses',
          icon: Icons.apartment_outlined,
          onTap: () => open(_OrgsScreen(repo: repo)),
        ),
        AdminHubItem(
          title: 'Error logs',
          subtitle: 'Crashes caught in the apps',
          icon: Icons.bug_report_outlined,
          onTap: () => open(const _LogsScreen()),
        ),
      ],
    );
  }
}

class _OrgsScreen extends StatelessWidget {
  const _OrgsScreen({required this.repo});

  final Repository repo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Organisations')),
      body: StreamView<List<Org>>(
        stream: TemplateRepository().watchAllOrgs(),
        builder: (context, orgs) => orgs.isEmpty
            ? const EmptyMessage(icon: Icons.apartment_outlined, text: 'No organisations yet. See docs/deploy.md (create-org).')
            : ListView(children: [
                for (final o in orgs)
                  ListTile(
                    leading: const Icon(Icons.apartment_outlined),
                    title: Text(o.name),
                    subtitle: Text([o.type, if (o.slug.isNotEmpty) 'code: ${o.slug}', o.id].join(' · ')),
                    trailing: const Icon(Icons.history),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => AuditLogScreen(orgId: o.id, orgName: o.name, repo: repo),
                    )),
                  ),
              ]),
      ),
    );
  }
}

class _LogsScreen extends StatefulWidget {
  const _LogsScreen();

  @override
  State<_LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<_LogsScreen> {
  final _repo = TemplateRepository();
  List<LogEntry> _last = const [];

  Future<List<LogEntry>> _load() async => _last = await _repo.loadLogs();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Error logs'),
        actions: [
          IconButton(
            tooltip: 'Write a test entry',
            icon: const Icon(Icons.science_outlined),
            onPressed: () async {
              await AppLog.error('Test entry from the Error logs screen', source: 'SuperAdmin');
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Test entry written. Tap refresh.')));
              }
            },
          ),
        ],
      ),
      body: LogsView(load: _load, clear: () => _repo.deleteLogs(_last)),
    );
  }
}
