import 'package:flutter/material.dart';

import '../../services/csv_export.dart';

/// "today", "yesterday", "5 days ago", "13/12/2026" or "never".
String lastActiveText(DateTime? d) {
  if (d == null) return 'never';
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 14) return '$days days ago';
  return '${d.day}/${d.month}/${d.year}';
}

/// Small progress bar with the percentage next to it.
class PercentBar extends StatelessWidget {
  const PercentBar({super.key, required this.percent, this.width = 120});
  final int? percent;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = percent;
    if (p == null) return const Text('–');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: width, child: LinearProgressIndicator(value: p / 100)),
      const SizedBox(width: 8),
      SizedBox(width: 40, child: Text('$p%')),
    ]);
  }
}

/// A number with a label, for the dashboard.
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value, style: t.headlineSmall),
                Text(label, style: t.bodySmall),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "Export CSV" button: saves the file and says where it went.
class ExportButton extends StatelessWidget {
  const ExportButton({super.key, required this.fileName, required this.header, required this.rows});
  final String fileName;
  final List<String> header;
  final List<List<Object?>> Function() rows;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Export to Excel (CSV)',
      icon: const Icon(Icons.download_outlined),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        try {
          final where = await CsvExport.save('${fileName}_${CsvExport.isoDate(DateTime.now())}', header, rows());
          if (where != null && where.isNotEmpty) {
            messenger.showSnackBar(SnackBar(content: Text('Saved: $where')));
          }
        } catch (e) {
          messenger.showSnackBar(const SnackBar(content: Text('Could not save the file.')));
        }
      },
    );
  }
}
