import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:efunda_chat/efunda_chat.dart' hide AuditEntry;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../config/env.dart';

/// The app's navigator and messenger, so a chat notification can open the chat from anywhere (main.dart).
final appNavigatorKey = GlobalKey<NavigatorState>();
final appMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Saves this device for chat notifications (after sign-in, not on classroom devices or class codes).
/// Nothing happens on Windows and Linux, or on the web until Env.webPushKey is filled in.
Future<void> registerChatPush() async {
  if (Env.useEmulators) return;
  await ChatPush.register(
    webVapidKey: Env.webPushKey,
    save: (token) async {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance.collection('chatPushTokens').doc(token).set({
        'uid': uid,
        'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    },
  );
}

/// Opens one chat full screen.
void openChat(BuildContext context, String conversationId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatThread(conversationId: conversationId)));

/// Platform staff, or an admin of any school this person is in: sees chat reports and moderator actions.
/// The server checks this again per chat (firebase/functions/src/chat/chat.ts).
Future<bool> isChatStaff() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return false;
  final token = await user.getIdTokenResult();
  if (token.claims?['platformAdmin'] == true) return true;
  final mine = await FirebaseFirestore.instance.collectionGroup('members').where('uid', isEqualTo: user.uid).get();
  return mine.docs.any((d) =>
      d.reference.parent.parent?.parent.id == 'orgs' && d.data()['status'] == 'active' && ['owner', 'admin'].contains(d.data()['role']));
}

/// "Get help": goes to the school's admins first, then eFundaSA support.
Future<void> startHelpChat(BuildContext context) async {
  final id = await openSupportRequest(context);
  if (id != null && context.mounted) openChat(context, id);
}

/// The Messages page in the navigation: all chats, Get help, and for the people who have them the helpdesk,
/// chat reports and the legal page.
class MessagesPage extends StatelessWidget {
  const MessagesPage({super.key});

  static void _push(BuildContext context, String title, Widget body) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: body)),
      );

  @override
  Widget build(BuildContext context) {
    final service = EfundaChat.service;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Wrap(
            spacing: 4,
            children: [
              TextButton.icon(onPressed: () => startHelpChat(context), icon: const Icon(Icons.help_outline), label: const Text('Get help')),
              FutureBuilder<SupportMe>(
                future: service.supportMe(),
                builder: (context, snap) => snap.data?.isAgent == true
                    ? TextButton.icon(
                        onPressed: () => _push(context, 'Helpdesk', const ChatHelpdeskView(onOpen: openChat)),
                        icon: const Icon(Icons.support_agent),
                        label: const Text('Helpdesk'),
                      )
                    : const SizedBox.shrink(),
              ),
              FutureBuilder<bool>(
                future: service.amStaff(),
                builder: (context, snap) => snap.data == true
                    ? TextButton.icon(
                        onPressed: () => _push(context, 'Chat reports', const ChatReportsView()),
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('Reports'),
                      )
                    : const SizedBox.shrink(),
              ),
              FutureBuilder<LegalMe>(
                future: service.legalMe(),
                builder: (context, snap) => snap.data?.any == true
                    ? TextButton.icon(
                        onPressed: () => _push(context, 'Legal', const ChatLegalView()),
                        icon: const Icon(Icons.gavel_outlined),
                        label: const Text('Legal'),
                      )
                    : const SizedBox.shrink(),
              ),
              TextButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const SafeArea(child: SingleChildScrollView(child: ChatSettingsSection())),
                ),
                icon: const Icon(Icons.tune),
                label: const Text('Settings'),
              ),
            ],
          ),
        ),
        const Expanded(child: ChatInbox(onOpen: openChat)),
      ],
    );
  }
}

String _courseChatId(String orgId, String courseId) => '$orgId/$courseId';

/// Opens the class chat of a course. A teacher of the course creates it the first time (with the enrolled
/// [learnerUids]) and can add learners who enrolled later. Learners open it once the teacher has started it.
/// The school's admins are added by the server as readers (safeguarding).
Future<void> openClassChat(
  BuildContext context, {
  required String orgId,
  required String courseId,
  required String courseTitle,
  bool asTeacher = false,
  List<String> learnerUids = const [],
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final me = FirebaseAuth.instance.currentUser?.uid;
  if (me == null) return;
  try {
    final found = await FirebaseFirestore.instance
        .collection('chats')
        .where('members', arrayContains: me)
        .where('kind', isEqualTo: 'group')
        .where('context.id', isEqualTo: _courseChatId(orgId, courseId))
        .limit(1)
        .get();
    if (!context.mounted) return;
    if (found.docs.isNotEmpty) {
      final chat = found.docs.first;
      final inChat = ((chat.data()['members'] as List?) ?? const []).toSet();
      final missing = learnerUids.where((u) => !inChat.contains(u)).toList();
      if (asTeacher && missing.isNotEmpty) {
        final add = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Add new learners?'),
            content: Text('${missing.length} enrolled learner(s) are not in the class chat yet. '
                'Learners who are minors join once a parent\'s consent is recorded.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add them')),
            ],
          ),
        );
        if (add == true) await _addEach(messenger, chat.id, missing);
      }
      if (context.mounted) openChat(context, chat.id);
      return;
    }
    if (!asTeacher) {
      messenger.showSnackBar(const SnackBar(content: Text('Your teacher has not started a class chat yet.')));
      return;
    }
    final id = await EfundaChat.service.createGroup(
      title: 'Class: $courseTitle',
      context: ChatContext('course', _courseChatId(orgId, courseId), title: courseTitle),
    );
    await _addEach(messenger, id, learnerUids);
    if (context.mounted) openChat(context, id);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
  }
}

/// Adds learners one by one, so one learner who may not join (say a minor without a parent's consent)
/// does not stop the rest. Tells the teacher how many were left out.
Future<void> _addEach(ScaffoldMessengerState messenger, String conversationId, List<String> uids) async {
  var skipped = 0;
  for (final uid in uids) {
    try {
      await EfundaChat.service.addMembers(conversationId, [uid]);
    } catch (_) {
      skipped++;
    }
  }
  if (skipped > 0) {
    messenger.showSnackBar(SnackBar(
      content: Text('$skipped learner(s) could not be added yet: a parent\'s consent may be missing, '
          'or the school does not allow chat for them.'),
    ));
  }
}

/// A school's chat switches (orgs/{orgId}.settings.chat), for its admins. The server reads the same switches.
class SchoolChatSettingsPage extends StatelessWidget {
  const SchoolChatSettingsPage({super.key, required this.orgId});
  final String orgId;

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection('orgs').doc(orgId);
    Future<void> set(String key, Object value) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await ref.update({'settings.chat.$key': value, 'updatedAt': FieldValue.serverTimestamp()});
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('School chat settings')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (context, snap) {
          final settings = snap.data?.data()?['settings'];
          final chat = settings is Map && settings['chat'] is Map ? Map<String, dynamic>.from(settings['chat'] as Map) : <String, dynamic>{};
          final enabled = chat['enabled'] != false;
          final groups = chat['classGroups'] != false;
          final direct = chat['teacherLearner'] == true;
          final minGrade = (chat['minGrade'] as num?)?.toInt() ?? 10;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Parents and teachers can chat about a learner. Learners can only chat with their teachers, never '
                'privately with each other. Admins of the school can read every chat a learner is in, and learners '
                'who are minors join chats only once a parent\'s consent is recorded.',
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Chat in this school'),
                subtitle: const Text('Off: nobody in the school can send chat messages.'),
                value: enabled,
                onChanged: snap.hasData ? (v) => set('enabled', v) : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Class chats'),
                subtitle: const Text('A teacher starts one per course, with the learners of the course.'),
                value: groups,
                onChanged: snap.hasData && enabled ? (v) => set('classGroups', v) : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('One-to-one chats between teachers and learners'),
                subtitle: Text('Only learners in grade $minGrade or above. Admins can read them.'),
                value: direct,
                onChanged: snap.hasData && enabled ? (v) => set('teacherLearner', v) : null,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('From grade'),
                trailing: DropdownButton<int>(
                  value: minGrade.clamp(4, 12),
                  items: [for (var g = 4; g <= 12; g++) DropdownMenuItem(value: g, child: Text('Grade $g'))],
                  onChanged: snap.hasData && enabled && direct ? (v) => set('minGrade', v ?? 10) : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
