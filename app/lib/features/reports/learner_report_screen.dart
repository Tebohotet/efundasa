import 'package:flutter/material.dart';

import '../../data/report_repository.dart';
import '../../models/models.dart';
import '../../services/csv_export.dart';
import '../../widgets/async_views.dart';
import 'report_widgets.dart';

/// One learner across all their courses: progress and last activity per course, with CSV export.
class LearnerReportScreen extends StatefulWidget {
  const LearnerReportScreen({super.key, required this.orgId, required this.learner, this.courseIds});

  final String orgId;
  final Membership learner;

  /// Teachers: only the courses they teach. Admins: null (all).
  final Set<String>? courseIds;

  @override
  State<LearnerReportScreen> createState() => _LearnerReportScreenState();
}

class _LearnerReportScreenState extends State<LearnerReportScreen> {
  late Future<OrgReport> _future = ReportRepository().load(widget.orgId, courseIds: widget.courseIds);

  @override
  Widget build(BuildContext context) {
    final l = widget.learner;
    return FutureBuilder<OrgReport>(
      future: _future,
      builder: (context, snap) {
        final rows = snap.data?.rowsForLearner(l.uid) ?? const <LearnerCourseRow>[];
        return Scaffold(
          appBar: AppBar(
            title: Text('Report · ${l.displayName}'),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => _future = ReportRepository().load(widget.orgId, courseIds: widget.courseIds)),
              ),
              if (snap.hasData)
                ExportButton(
                  fileName: 'eFundaSA_${l.displayName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}',
                  header: const ['Course', 'Completed', 'Lessons', 'Percent', 'Last active'],
                  rows: () => [
                    for (final r in rows)
                      [r.course.title, r.completed, r.total ?? '', r.percent ?? '', CsvExport.isoDate(r.lastActive)],
                  ],
                ),
            ],
          ),
          body: switch (snap) {
            AsyncSnapshot(hasError: true) => const EmptyMessage(icon: Icons.error_outline, text: 'Could not load the report.'),
            AsyncSnapshot(hasData: false) => const Center(child: CircularProgressIndicator()),
            _ => rows.isEmpty
                ? const EmptyMessage(icon: Icons.menu_book, text: 'Not enrolled in any of these courses.')
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        [
                          if (l.isDevice) 'Classroom device' else Roles.label(l.role),
                          if (l.grade != null) 'Grade ${l.grade}',
                          if (l.studentNumber != null) 'Student number ${l.studentNumber}',
                        ].join(' · '),
                      ),
                      const SizedBox(height: 12),
                      for (final r in rows)
                        Card(
                          child: ListTile(
                            title: Text(r.course.title),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                PercentBar(percent: r.percent, width: 200),
                                const SizedBox(height: 4),
                                Text('${r.completed} of ${r.total ?? '?'} lessons · last active ${lastActiveText(r.lastActive)}'),
                              ]),
                            ),
                          ),
                        ),
                    ],
                  ),
          },
        );
      },
    );
  }
}
