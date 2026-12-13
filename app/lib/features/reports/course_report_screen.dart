import 'package:flutter/material.dart';

import '../../data/report_repository.dart';
import '../../models/models.dart';
import '../../services/csv_export.dart';
import '../../widgets/async_views.dart';
import 'learner_report_screen.dart';
import 'report_widgets.dart';

/// One course: every enrolled learner with progress and last activity. Sort by any column,
/// show only learners who have been inactive for a week, export to CSV.
class CourseReportScreen extends StatefulWidget {
  const CourseReportScreen({super.key, required this.orgId, required this.course, this.limitLearnerReportTo});
  final String orgId;
  final Course course;

  /// For teachers: a learner's report then shows only these courses (the ones they teach).
  final Set<String>? limitLearnerReportTo;

  @override
  State<CourseReportScreen> createState() => _CourseReportScreenState();
}

enum _Sort { name, grade, progress, lastActive }

class _CourseReportScreenState extends State<CourseReportScreen> {
  final _reports = ReportRepository();
  late Future<OrgReport> _future = _load();
  _Sort _sort = _Sort.name;
  bool _ascending = true;
  bool _onlyInactive = false;

  Future<OrgReport> _load() => _reports.load(widget.orgId, courseIds: {widget.course.id});

  List<LearnerCourseRow> _sorted(List<LearnerCourseRow> rows) {
    final list = rows.where((r) => !_onlyInactive || r.inactiveFor(7)).toList();
    int cmp(LearnerCourseRow a, LearnerCourseRow b) => switch (_sort) {
          _Sort.name => a.learner.displayName.toLowerCase().compareTo(b.learner.displayName.toLowerCase()),
          _Sort.grade => (a.learner.grade ?? '').compareTo(b.learner.grade ?? ''),
          _Sort.progress => (a.percent ?? -1).compareTo(b.percent ?? -1),
          _Sort.lastActive =>
            (a.lastActive?.millisecondsSinceEpoch ?? 0).compareTo(b.lastActive?.millisecondsSinceEpoch ?? 0),
        };
    list.sort((a, b) => _ascending ? cmp(a, b) : cmp(b, a));
    return list;
  }

  void _sortBy(_Sort s, bool ascending) => setState(() {
        _sort = s;
        _ascending = ascending;
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<OrgReport>(
      future: _future,
      builder: (context, snap) {
        final report = snap.data;
        final rows = report == null ? const <LearnerCourseRow>[] : _sorted(report.summaryOf(widget.course).rows);
        return Scaffold(
          appBar: AppBar(
            title: Text('Report · ${widget.course.title}'),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => _future = _load()),
              ),
              if (report != null)
                ExportButton(
                  fileName: 'eFundaSA_${widget.course.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}',
                  header: const ['Learner', 'Grade', 'Completed', 'Lessons', 'Percent', 'Last active'],
                  rows: () => [
                    for (final r in rows)
                      [
                        r.learner.displayName,
                        r.learner.grade ?? '',
                        r.completed,
                        r.total ?? '',
                        r.percent ?? '',
                        CsvExport.isoDate(r.lastActive),
                      ],
                  ],
                ),
            ],
          ),
          body: switch (snap) {
            AsyncSnapshot(hasError: true) => const EmptyMessage(icon: Icons.error_outline, text: 'Could not load the report.'),
            AsyncSnapshot(hasData: false) => const Center(child: CircularProgressIndicator()),
            _ => _body(report!.summaryOf(widget.course), rows),
          },
        );
      },
    );
  }

  Widget _body(CourseSummary summary, List<LearnerCourseRow> rows) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          StatCard(label: 'Enrolled', value: '${summary.enrolled}', icon: Icons.groups_outlined),
          StatCard(label: 'Active this week', value: '${summary.activeThisWeek}', icon: Icons.bolt_outlined),
          StatCard(
            label: 'Average progress',
            value: summary.averagePercent == null ? '–' : '${summary.averagePercent}%',
            icon: Icons.trending_up,
          ),
          StatCard(label: 'Published lessons', value: '${widget.course.lessonCount ?? '–'}', icon: Icons.menu_book),
        ]),
        const SizedBox(height: 8),
        FilterChip(
          label: const Text('Only learners inactive for 7+ days'),
          selected: _onlyInactive,
          onSelected: (v) => setState(() => _onlyInactive = v),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const EmptyMessage(icon: Icons.groups_outlined, text: 'No learners to show.')
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              sortColumnIndex: _sort.index,
              sortAscending: _ascending,
              showCheckboxColumn: false,
              columns: [
                DataColumn(label: const Text('Learner'), onSort: (_, a) => _sortBy(_Sort.name, a)),
                DataColumn(label: const Text('Grade'), onSort: (_, a) => _sortBy(_Sort.grade, a)),
                DataColumn(label: const Text('Progress'), onSort: (_, a) => _sortBy(_Sort.progress, a)),
                DataColumn(label: const Text('Last active'), onSort: (_, a) => _sortBy(_Sort.lastActive, a)),
              ],
              rows: [
                for (final r in rows)
                  DataRow(
                    onSelectChanged: (_) => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => LearnerReportScreen(
                        orgId: widget.orgId,
                        learner: r.learner,
                        courseIds: widget.limitLearnerReportTo,
                      ),
                    )),
                    cells: [
                      DataCell(Text(r.learner.isDevice ? '${r.learner.displayName} (device)' : r.learner.displayName)),
                      DataCell(Text(r.learner.grade ?? '')),
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        PercentBar(percent: r.percent),
                        Text('${r.completed}/${r.total ?? '?'}'),
                      ])),
                      DataCell(Text(lastActiveText(r.lastActive),
                          style: r.inactiveFor(7) ? TextStyle(color: Theme.of(context).colorScheme.error) : null)),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
