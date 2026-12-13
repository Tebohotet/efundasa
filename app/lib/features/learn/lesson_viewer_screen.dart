import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/learning_repository.dart';
import '../../models/models.dart';

/// One lesson at a time, with Previous / Next and "Mark as complete".
class LessonViewerScreen extends StatefulWidget {
  const LessonViewerScreen({
    super.key,
    required this.me,
    required this.courseId,
    required this.lessons,
    required this.index,
    required this.learning,
  });

  final Membership me;
  final String courseId;
  final List<Lesson> lessons;
  final int index;
  final LearningRepository learning;

  @override
  State<LessonViewerScreen> createState() => _LessonViewerScreenState();
}

class _LessonViewerScreenState extends State<LessonViewerScreen> {
  late int _index = widget.index;
  late final Stream<Set<String>> _completed =
      widget.learning.watchCompleted(widget.me.orgId, widget.me.uid, widget.courseId);

  Lesson get _lesson => widget.lessons[_index];

  Future<void> _setCompleted(bool value) async {
    try {
      await widget.learning.setCompleted(
        orgId: widget.me.orgId,
        courseId: widget.courseId,
        lessonId: _lesson.id,
        learnerUid: widget.me.uid,
        completed: value,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lesson = _lesson;
    final last = _index == widget.lessons.length - 1;
    return Scaffold(
      appBar: AppBar(title: Text('${_index + 1}. ${lesson.title}')),
      body: KeyedSubtree(key: ValueKey(lesson.id), child: _content(lesson)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: StreamBuilder<Set<String>>(
            stream: _completed,
            builder: (context, snap) {
              final done = snap.data?.contains(lesson.id) ?? false;
              return Row(children: [
                IconButton(
                  tooltip: 'Previous lesson',
                  onPressed: _index == 0 ? null : () => setState(() => _index--),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: done
                      ? OutlinedButton.icon(
                          onPressed: () => _setCompleted(false),
                          icon: const Icon(Icons.check_circle),
                          label: const Text('Completed'),
                        )
                      : FilledButton.icon(
                          onPressed: () async {
                            await _setCompleted(true);
                            if (!last && mounted) setState(() => _index++);
                          },
                          icon: const Icon(Icons.check),
                          label: Text(last ? 'Mark as complete' : 'Complete and next'),
                        ),
                ),
                IconButton(
                  tooltip: 'Next lesson',
                  onPressed: last ? null : () => setState(() => _index++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  Widget _content(Lesson l) {
    final orgId = widget.me.orgId;
    return switch (l.type) {
      LessonTypes.text => _TextLesson(body: l.body ?? ''),
      LessonTypes.pdf || LessonTypes.video when l.storagePath == null =>
        const _Message(icon: Icons.error_outline, text: 'This lesson has no file yet.'),
      LessonTypes.pdf => _FileLesson(
          load: () => widget.learning.fileSource(orgId, widget.courseId, l.storagePath!),
          builder: (source, isLocal) =>
              isLocal ? PdfViewer.file(source) : PdfViewer.uri(Uri.parse(source)),
        ),
      LessonTypes.video => _FileLesson(
          load: () => widget.learning.fileSource(orgId, widget.courseId, l.storagePath!),
          builder: (source, _) => _VideoLesson(source: source),
        ),
      LessonTypes.link => _LinkLesson(url: l.externalUrl),
      LessonTypes.live => _LiveLesson(url: l.meetingUrl, startsAt: l.startsAt),
      _ => const _Message(icon: Icons.help_outline, text: 'This lesson type is not supported yet.'),
    };
  }
}

Future<void> _openExternal(BuildContext context, String? url) async {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The link could not be opened.')));
    }
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ]),
        ),
      );
}

class _TextLesson extends StatelessWidget {
  const _TextLesson({required this.body});
  final String body;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Markdown(
          data: body,
          selectable: true,
          padding: const EdgeInsets.all(16),
          onTapLink: (text, href, title) => _openExternal(context, href),
        ),
      ),
    );
  }
}

/// Finds where a file is (saved copy or download link), then shows it.
class _FileLesson extends StatefulWidget {
  const _FileLesson({required this.load, required this.builder});
  final Future<({String source, bool isLocal})> Function() load;
  final Widget Function(String source, bool isLocal) builder;

  @override
  State<_FileLesson> createState() => _FileLessonState();
}

class _FileLessonState extends State<_FileLesson> {
  late Future<({String source, bool isLocal})> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({String source, bool isLocal})>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const _Message(
                icon: Icons.cloud_off,
                text: 'This file is not saved on this device and there is no connection.\n'
                    'Connect to the internet, or ask your teacher to allow offline use.',
              ),
              TextButton(onPressed: () => setState(() => _future = widget.load()), child: const Text('Try again')),
            ]),
          );
        }
        final r = snap.data;
        if (r == null) return const Center(child: CircularProgressIndicator());
        return widget.builder(r.source, r.isLocal);
      },
    );
  }
}

class _VideoLesson extends StatefulWidget {
  const _VideoLesson({required this.source});

  /// A local file path or an https link.
  final String source;

  @override
  State<_VideoLesson> createState() => _VideoLessonState();
}

class _VideoLessonState extends State<_VideoLesson> {
  late final Player _player = Player();
  late final VideoController _controller = VideoController(_player);

  @override
  void initState() {
    super.initState();
    _player.open(Media(widget.source), play: false);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(aspectRatio: 16 / 9, child: Video(controller: _controller)),
    );
  }
}

class _LinkLesson extends StatelessWidget {
  const _LinkLesson({required this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    final host = url == null ? null : Uri.tryParse(url!)?.host;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.link, size: 56),
          const SizedBox(height: 12),
          Text(host == null || host.isEmpty ? 'No link yet.' : 'This lesson is on $host.', textAlign: TextAlign.center),
          const SizedBox(height: 4),
          const Text('It opens in your browser or app and needs an internet connection.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: url == null ? null : () => _openExternal(context, url),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open'),
          ),
        ]),
      ),
    );
  }
}

class _LiveLesson extends StatelessWidget {
  const _LiveLesson({required this.url, required this.startsAt});
  final String? url;
  final DateTime? startsAt;

  @override
  Widget build(BuildContext context) {
    final s = startsAt;
    final now = DateTime.now();
    final when = s == null
        ? 'Your teacher will share the time.'
        : '${s.day}/${s.month}/${s.year} at ${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')}';
    final note = s == null
        ? null
        : s.isAfter(now)
            ? 'Starts in ${_until(s.difference(now))}'
            : (now.difference(s) < const Duration(hours: 2) ? 'Happening now' : 'This class has ended');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.videocam_outlined, size: 56),
          const SizedBox(height: 12),
          Text('Live class', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(when, textAlign: TextAlign.center),
          if (note != null) ...[const SizedBox(height: 4), Text(note)],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: url == null ? null : () => _openExternal(context, url),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Join'),
          ),
        ]),
      ),
    );
  }

  static String _until(Duration d) {
    if (d.inDays >= 1) return '${d.inDays} day${d.inDays == 1 ? '' : 's'}';
    if (d.inHours >= 1) return '${d.inHours} hour${d.inHours == 1 ? '' : 's'}';
    return '${d.inMinutes} minute${d.inMinutes == 1 ? '' : 's'}';
  }
}
