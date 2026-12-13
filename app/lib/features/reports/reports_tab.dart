import 'package:flutter/material.dart';

import '../../data/report_repository.dart';
import '../../services/csv_export.dart';
import '../../widgets/async_views.dart';
import 'course_report_screen.dart';
import 'report_widgets.dart';

/// Admin "Reports" tab: organisation numbers and one line per course. Tap a course for its report.
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key, required this.orgId});
  final String orgId;

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  late Future<OrgReport> _future = ReportRepository().load(widget.orgId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<OrgReport>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) return const EmptyMessage(icon: Icons.error_outline, text: 'Could not load the reports.');
        final report = snap.data;
        if (report == null) return const Center(child: CircularProgressIndicator());
        final summaries = report.courses.map(report.summaryOf).toList();
        return RefreshIndicator(
          onRefresh: () async {
            final f = ReportRepository().load(widget.orgId);
            setState(() => _future = f);
            await f;
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(children: [
                Text('Overview', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(() => _future = ReportRepository().load(widget.orgId)),
                ),
                ExportButton(
                  fileName: 'eFundaSA_all_courses',
                  header: const ['Course', 'Learner', 'Grade', 'Completed', 'Lessons', 'Percent', 'Last active'],
                  rows: () => [
                    for (final r in report.rows)
                      [
                        r.course.title,
                        r.learner.displayName,
                        r.learner.grade ?? '',
                        r.completed,
                        r.total ?? '',
                        r.percent ?? '',
                        CsvExport.isoDate(r.lastActive),
                      ],
                  ],
                ),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                StatCard(label: 'Learners', value: '${report.learners.length}', icon: Icons.school_outlined),
                StatCard(
                  label: 'Active this week',
                  value: '${report.activeLearnersThisWeek}',
                  icon: Icons.bolt_outlined,
                ),
                StatCard(label: 'Courses', value: '${report.courses.length}', icon: Icons.menu_book),
                StatCard(label: 'Classroom devices', value: '${report.devices.length}', icon: Icons.devices_rounded),
              ]),
              const SizedBox(height: 16),
              Text('Courses', style: Theme.of(context).textTheme.titleMedium),
              if (summaries.isEmpty) const EmptyMessage(icon: Icons.menu_book, text: 'No courses yet.'),
              for (final s in summaries)
                Card(
                  child: ListTile(
                    title: Text(s.course.title),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        PercentBar(percent: s.averagePercent, width: 200),
                        const SizedBox(height: 4),
                        Text('${s.enrolled} enrolled · ${s.activeThisWeek} active this week · '
                            '${s.course.lessonCount ?? '–'} lessons · ${s.course.status}'),
                      ]),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CourseReportScreen(orgId: widget.orgId, course: s.course),
                    )),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Numbers are read when the tab opens; pull down or tap refresh to update. '
                'Classroom devices are counted separately from learners.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}
