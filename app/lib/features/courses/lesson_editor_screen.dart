import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/content_repository.dart';
import '../../models/models.dart';

/// Add or edit one lesson: text, PDF, video, link or live class.
class LessonEditorScreen extends StatefulWidget {
  const LessonEditorScreen({
    super.key,
    required this.orgId,
    required this.courseId,
    required this.content,
    this.lesson,
    required this.nextOrder,
  });

  final String orgId;
  final String courseId;
  final ContentRepository content;
  final Lesson? lesson;

  /// Order for a new lesson (end of the list).
  final num nextOrder;

  @override
  State<LessonEditorScreen> createState() => _LessonEditorScreenState();
}

class _LessonEditorScreenState extends State<LessonEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final bool _isNew = widget.lesson == null;
  late final String _lessonId = widget.lesson?.id ?? widget.content.newLessonId(widget.orgId, widget.courseId);

  late final _title = TextEditingController(text: widget.lesson?.title ?? '');
  late final _body = TextEditingController(text: widget.lesson?.body ?? '');
  late final _url = TextEditingController(text: widget.lesson?.externalUrl ?? widget.lesson?.meetingUrl ?? '');
  late String _type = widget.lesson?.type ?? LessonTypes.text;
  late bool _published = widget.lesson?.isPublished ?? false;
  late bool _downloadable = widget.lesson?.downloadable ?? true;
  late DateTime? _startsAt = widget.lesson?.startsAt;

  /// The file saved on the lesson, and a newly uploaded one not saved yet.
  late final String? _savedPath = widget.lesson?.storagePath;
  String? _uploadedPath;
  String? _uploadedName;
  double? _progress;
  UploadTask? _task;
  bool _saving = false;

  String? get _currentPath => _uploadedPath ?? _savedPath;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _url.dispose();
    _task?.cancel();
    super.dispose();
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ---------- file upload ----------

  Future<void> _pickAndUpload() async {
    final PlatformFile? file = await widget.content.pickFile(_type);
    if (file == null) return;
    final problem = await ContentRepository.checkFile(file);
    if (problem != null) {
      _snack(problem);
      return;
    }
    // A file uploaded earlier in this session and not saved is replaced.
    final previous = _uploadedPath;
    final UploadTask task;
    try {
      task = await widget.content.uploadLessonFile(widget.orgId, widget.courseId, _lessonId, file);
    } on Exception {
      _snack('The file could not be read. Try another file.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _task = task;
      _progress = 0;
    });
    final sub = task.snapshotEvents.listen((s) {
      if (mounted && s.totalBytes > 0) setState(() => _progress = s.bytesTransferred / s.totalBytes);
    }, onError: (Object _) {});
    try {
      final done = await task;
      if (previous != null) await widget.content.deleteFile(previous);
      if (!mounted) {
        await widget.content.deleteFile(done.ref.fullPath); // screen closed during upload
        return;
      }
      setState(() {
        _uploadedPath = done.ref.fullPath;
        _uploadedName = file.name;
      });
    } on FirebaseException catch (e) {
      _snack(e.code == 'canceled' ? 'Upload cancelled' : 'Upload failed (${e.code}). Check your connection and try again.');
    } finally {
      await sub.cancel();
      if (mounted) {
        setState(() {
          _task = null;
          _progress = null;
        });
      }
    }
  }

  Future<void> _openCurrentFile() async {
    final path = _currentPath;
    if (path == null) return;
    try {
      await launchUrl(Uri.parse(await widget.content.fileUrl(path)), mode: LaunchMode.externalApplication);
    } on FirebaseException catch (e) {
      _snack('Could not open the file (${e.code}).');
    }
  }

  // ---------- live class time ----------

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final initial = _startsAt ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return;
    setState(() => _startsAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  // ---------- save ----------

  static String? _checkUrl(String? v) {
    final uri = Uri.tryParse((v ?? '').trim());
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http') || uri.host.isEmpty) {
      return 'Enter a full link starting with https://';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (LessonTypes.usesFile(_type) && _currentPath == null) {
      _snack('Upload a file first.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.content.saveLesson(
        widget.orgId,
        widget.courseId,
        lessonId: _lessonId,
        isNew: _isNew,
        title: _title.text,
        order: widget.lesson?.order ?? widget.nextOrder,
        type: _type,
        status: _published ? 'published' : 'draft',
        downloadable: _downloadable,
        body: _body.text,
        storagePath: LessonTypes.usesFile(_type) ? _currentPath : null,
        externalUrl: _type == LessonTypes.link ? _url.text : null,
        meetingUrl: _type == LessonTypes.live ? _url.text : null,
        startsAt: _type == LessonTypes.live ? _startsAt : null,
      );
      // The old file is no longer used: replaced by a new upload, or the type changed.
      final old = _savedPath;
      if (old != null && (old != _currentPath || !LessonTypes.usesFile(_type))) {
        await widget.content.deleteFile(old);
      }
      if (mounted) Navigator.pop(context);
    } on FirebaseException catch (e) {
      _snack('Could not save (${e.code}).');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Leaving without saving: remove a file uploaded in this session so it does not linger.
  Future<void> _discard() async {
    final p = _uploadedPath;
    if (p != null) await widget.content.deleteFile(p);
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final uploading = _task != null;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_saving) unawaited(_discard());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'New lesson' : 'Edit lesson'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _saving || uploading ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save'),
              ),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                items: [for (final t in LessonTypes.all) DropdownMenuItem(value: t, child: Text(LessonTypes.label(t)))],
                onChanged: uploading ? null : (v) => setState(() => _type = v ?? LessonTypes.text),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter a title'
                    : (v.trim().length > 200 ? 'Max 200 characters' : null),
              ),
              const SizedBox(height: 16),
              ..._typeFields(uploading),
              const SizedBox(height: 16),
              SwitchListTile(
                value: _published,
                onChanged: (v) => setState(() => _published = v),
                title: const Text('Published'),
                subtitle: const Text('Learners see it once the course is published too'),
              ),
              SwitchListTile(
                value: _downloadable,
                onChanged: (v) => setState(() => _downloadable = v),
                title: const Text('Allow offline use'),
                subtitle: const Text('Learners can keep it on their device (Step 5)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _typeFields(bool uploading) {
    switch (_type) {
      case LessonTypes.text:
        return [
          TextFormField(
            controller: _body,
            minLines: 10,
            maxLines: 30,
            maxLength: 100000,
            decoration: const InputDecoration(
              labelText: 'Lesson text',
              helperText: 'Markdown works: # Heading, **bold**, - list',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Write the lesson text' : null,
          ),
        ];
      case LessonTypes.pdf:
      case LessonTypes.video:
        final isPdf = _type == LessonTypes.pdf;
        final name = _uploadedName ?? (_savedPath?.split('/').last);
        return [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(isPdf ? 'PDF (max 50 MB)' : 'Video: MP4, WEBM or MOV (max 500 MB)'),
                const SizedBox(height: 8),
                if (uploading) ...[
                  LinearProgressIndicator(value: _progress),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text('Uploading ${((_progress ?? 0) * 100).toStringAsFixed(0)}%'),
                    const Spacer(),
                    TextButton(onPressed: () => _task?.cancel(), child: const Text('Cancel')),
                  ]),
                ] else ...[
                  if (name != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(isPdf ? Icons.picture_as_pdf_outlined : Icons.movie_outlined),
                      title: Text(name, overflow: TextOverflow.ellipsis),
                      subtitle: Text(_uploadedPath != null ? 'New file, not saved yet' : 'Saved'),
                      trailing: TextButton(onPressed: _openCurrentFile, child: const Text('Open')),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: _pickAndUpload,
                    icon: const Icon(Icons.upload_file),
                    label: Text(name == null ? 'Choose file' : 'Replace file'),
                  ),
                ],
              ]),
            ),
          ),
        ];
      case LessonTypes.link:
        return [
          TextFormField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Link',
              hintText: 'https://www.youtube.com/watch?v=…',
              border: OutlineInputBorder(),
            ),
            validator: _checkUrl,
          ),
        ];
      case LessonTypes.live:
        final starts = _startsAt;
        return [
          TextFormField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Meeting link (Google Meet, Zoom or Teams)',
              border: OutlineInputBorder(),
            ),
            validator: _checkUrl,
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(starts == null
                ? 'No date and time set'
                : '${starts.day}/${starts.month}/${starts.year} at '
                    '${starts.hour.toString().padLeft(2, '0')}:${starts.minute.toString().padLeft(2, '0')}'),
            trailing: TextButton(onPressed: _pickStart, child: Text(starts == null ? 'Set' : 'Change')),
          ),
        ];
      default:
        return const [];
    }
  }
}
