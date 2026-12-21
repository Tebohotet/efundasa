import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../data/template_repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';

/// Who did what in one organisation (invites, accounts, enrolments, codes...). Read-only:
/// entries are written by the server only. For admins of the organisation and platform staff.
class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key, required this.orgId, required this.orgName, required this.repo});

  final String orgId;
  final String orgName;
  final Repository repo;

  static String _when(DateTime? t) {
    if (t == null) return '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  /// 'joinCode.create' -> 'Join code: create'
  static String label(String action) {
    final parts = action.split('.');
    String words(String s) => s.replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]!.toLowerCase()}');
    final what = words(parts.first);
    final head = what.isEmpty ? action : what[0].toUpperCase() + what.substring(1);
    return parts.length < 2 ? head : '$head: ${words(parts.sublist(1).join(' '))}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Activity log · $orgName')),
      body: StreamView<List<Membership>>(
        stream: repo.watchMembers(orgId),
        builder: (context, members) {
          final names = {for (final m in members) m.uid: m.displayName};
          String who(String? uid) => uid == null ? '' : (names[uid] ?? uid);
          return StreamView<List<AuditEntry>>(
            stream: TemplateRepository().watchAuditLog(orgId),
            builder: (context, entries) => entries.isEmpty
                ? const EmptyMessage(icon: Icons.history, text: 'Nothing recorded yet.')
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (context, i) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      return ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(label(e.action)),
                        subtitle: Text([
                          'By ${who(e.actorUid)}',
                          if (e.targetUid != null) 'for ${who(e.targetUid)}',
                          if (e.details.isNotEmpty) e.details.entries.map((d) => '${d.key}: ${d.value}').join(', '),
                        ].join(' · ')),
                        trailing: Text(_when(e.at), style: Theme.of(context).textTheme.bodySmall),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}
