import 'package:crypto/crypto.dart';
import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../database/generation_run.dart';
import '../../models/assistant.dart';
import '../../models/chat_input_data.dart';
import '../../models/chat_message.dart';
import '../../models/conversation.dart';
import '../../models/workspace_binding.dart';
import '../../models/conversation_mcp_settings.dart';
import '../../models/skills_binding.dart';
import '../../../utils/mcp_structured_image.dart';
import '../../../utils/utf16_safe_cut.dart';
import '../../../features/chat/utils/thinking_tag_parser.dart';
import '../chat/chat_service.dart';
import '../api/tool_call_cancellation.dart';
import 'delegation.dart';
import 'subagent_budget.dart';

// Preserve recordings and pasted attachments when several follow-ups arrive
// before the job can start its next model turn.
ChatInputData joinSubagentInputs(ChatInputData earlier, ChatInputData later) =>
    ChatInputData(
      text: [earlier.text, later.text].where((t) => t.isNotEmpty).join('\n\n'),
      documents: [...earlier.documents, ...later.documents],
      imagePaths: [...earlier.imagePaths, ...later.imagePaths],
      quotes: [...earlier.quotes, ...later.quotes],
      uiContext: later.uiContext ?? earlier.uiContext,
    );

typedef SubagentToolActivity = ({
  String? id,
  String name,
  Map<String, dynamic> arguments,
});

class SubagentJob extends ChangeNotifier {
  SubagentJob(
    this.child,
    this.input,
    int maxRequests, {
    this.manual = false,
    this.reportBack = false,
  }) : budget = SubagentBudget(maxRequests);
  final bool manual, reportBack;
  _Batch? _manualBatch;
  String? get backgroundBatchId => manual
      ? _manualBatch?.id
      : assignment['background'] == true
      ? assignment['batch'] as String?
      : null;
  // The child keeps its original owner for deletion. The latest call owns
  // delivery (including an explicit Continue from the child transcript).
  final Conversation child;
  late final assignment = child.latestAssignment;
  ChatInputData input;
  final SubagentBudget budget;
  final done = Completer<Map<String, dynamic>>();
  SubagentStatus status = SubagentStatus.queued;
  SubagentStatus? _stopReason;
  bool get stopped => _stopReason != null;
  bool get limited => budget.limited;
  final _tools = <Object, SubagentToolActivity>{};
  SubagentToolActivity? _recentTool;
  SubagentToolActivity? get displayedTool =>
      _tools.values.lastOrNull ?? (replyPreview.isEmpty ? _recentTool : null);
  bool thinking = false;
  bool _providerReasoning = false;
  var _inlineThinking = StreamingThinkingTagFilter();
  String _draft = '';
  String replyPreview = '';
  int waitingApprovals = 0;
  bool ownsSlot = false;
  Completer<void>? resume;

  ChatInputData? steering;
  String? preparationError;
  bool failedWithoutText = false;
  String? messageId;
  DateTime? started;
  Future<void>? cancelling;

  void noteThinking() {
    _providerReasoning = true;
    _showThinking();
  }

  void _showThinking() {
    if (thinking || displayedTool != null || replyPreview.isNotEmpty) return;
    thinking = true;
    notifyListeners();
  }

  void noteReply(String delta) {
    // The parent only renders one line. Publish a few useful increments,
    // independent of the child transcript's token-by-token presentation.
    const limit = 120;
    final visible = _providerReasoning ? delta : _inlineThinking.add(delta);
    if (_inlineThinking.thinking) _showThinking();
    if (_tools.isNotEmpty || visible.isEmpty || _draft.length >= limit) {
      return;
    }
    _draft += truncateHeadUtf16Safe(visible, limit - _draft.length);
    final line = _draft.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (line.isEmpty || line == replyPreview) return;
    // Keep a completed tool on screen through the next model round. Swap to
    // the reply only once there is a readable phrase to show in its place.
    if (_recentTool != null && replyPreview.isEmpty && line.length < 20) return;
    if (replyPreview.isNotEmpty &&
        line.length - replyPreview.length < 20 &&
        _draft.length < limit) {
      return;
    }
    replyPreview = line;
    notifyListeners();
  }

  SubagentToolActivity noteTool(
    String name,
    Map<String, dynamic> arguments, {
    String? id,
  }) {
    budget.hasToolActivity = true;
    // Retain only the display fields, never a file body, command output or image.
    final last = _recentTool;
    final activity = (
      id: id,
      name: name,
      arguments: <String, dynamic>{
        if (id != null && last?.id == id && last?.name == name)
          ...last!.arguments,
        for (final key in const [
          'description',
          'path',
          'pattern',
          'query',
          'url',
          'action',
        ])
          if (arguments[key] case final String value)
            key: truncateHeadTailUtf16Safe(value, 256, marker: '…'),
      },
    );
    if (last?.id != id ||
        last?.name != name ||
        !mapEquals(last?.arguments, activity.arguments) ||
        _draft.isNotEmpty) {
      _recentTool = activity;
      _draft = replyPreview = '';
      notifyListeners();
    }
    return activity;
  }

  void _resetPreview() {
    _recentTool = null;
    thinking = false;
    _providerReasoning = false;
    _inlineThinking = StreamingThinkingTagFilter();
    _draft = replyPreview = '';
    notifyListeners();
  }

  void beforeRequest() {
    if (stopped) throw StateError('Subtask stopped');
    budget.beforeRequest();
  }
}

class _Batch {
  _Batch(
    this.parent,
    this.message,
    this.group,
    this.call,
    this.background,
    this.signature,
  );
  final String signature;
  final String parent, message, group, call;
  ({String message, String group})? originalOwner;
  String? manualChildId;
  final id = const Uuid().v4();
  final bool background;
  VoidCallback? releaseBackground;
  void release() {
    releaseBackground?.call();
    releaseBackground = null;
  }

  SubagentStatus? stopReason;
  bool get stopped => stopReason != null;
  final ready = Completer<ClientToolResult>();
  final ended = Completer<void>();
}

/// One execution slot owns one independent conversation. Parent generations
/// and delivery of completed reports never acquire a child slot.
class SubagentRuntime extends ChangeNotifier {
  SubagentRuntime({
    required this.chat,
    required this.concurrency,
    required this.maxRequests,
    this.capacityChanges,
    required this.assistants,
    required this.modelFor,
    this.modelChoices,
    required this.send,
    required this.cancel,
    required this.deliver,
    this.canReportBack,
    this.onBackgroundCompleted,
    this.onBackgroundStarted,
  });
  final ChatService chat;
  final Listenable? Function()? capacityChanges;
  Listenable? _capacitySource;
  bool _watchingCapacity = false;
  final int Function() concurrency, maxRequests;
  final Iterable<Assistant> Function() assistants;
  final SubagentModel? Function(Assistant) modelFor;
  final Map<String, SubagentModel> Function()? modelChoices;
  final Future<ChatMessage> Function(SubagentJob job, ChatInputData input) send;
  final Future<void> Function(String child) cancel;
  final Future<bool> Function(SubagentJob job)? canReportBack;
  final Future<void> Function(Conversation parent)? onBackgroundCompleted;
  // A manual follow-up is its own user action. Other batches inherit
  // eligibility from the exact parent reply that delegated them.
  final VoidCallback? Function(
    String? parentMessage,
    String batchId,
    Future<void> Function() cancel,
  )?
  onBackgroundStarted;

  void _trackBackground(_Batch batch) {
    batch.releaseBackground = onBackgroundStarted?.call(
      batch.manualChildId == null ? batch.message : null,
      batch.id,
      () => stopParent(batch.parent, batchId: batch.id, interrupted: true),
    );
  }

  final Future<bool> Function(
    String parent,
    String message,
    String call,
    String report,
  )
  deliver;

  final _queue = Queue<SubagentJob>();
  final _active = <String, SubagentJob>{};
  final _claiming = <String>{};
  final _batches = <(String, String), _Batch>{};
  final _reports = <String, List<(_Batch, String)>>{};
  final _delivering = <String>{};
  final _retryDelivery = <String>{};
  final _resuming = Queue<SubagentJob>();
  int _running = 0;

  bool get hasWork =>
      _active.isNotEmpty || _batches.isNotEmpty || _reports.isNotEmpty;

  /// A parent can be idle while its children are queued or waiting to report.
  bool hasWorkFor(Set<String> parents) =>
      _batches.values.any((batch) => parents.contains(batch.parent)) ||
      _active.values.any(
        (job) => parents.contains(job.child.subagent?['parent']),
      ) ||
      _reports.keys.any(parents.contains);

  int queuedAhead(String childId) =>
      _queue.takeWhile((j) => j.child.id != childId).length;
  SubagentJob? job(String id) => _active[id];
  bool isDelegationActive(String parent, String messageId, String callId) =>
      _batches.containsKey((messageId, callId)) ||
      pendingReport(parent, messageId, callId) != null;
  Iterable<SubagentJob> backgroundJobs(String parent) => _active.values.where(
    (j) =>
        j.child.subagent?['parent'] == parent &&
        j.assignment['background'] == true,
  );

  SubagentStatus status(Conversation child) {
    final live = job(child.id);
    if (live != null) return live.status;
    final saved = SubagentStatus.values.asNameMap()[child.subagent?['status']];
    return saved == null || saved.active ? SubagentStatus.interrupted : saved;
  }

  Future<ClientToolResult> delegate({
    required Conversation parent,
    required String message,
    String? parentGroup,
    bool unattended = false,
    required String call,
    required Assistant assistant,
    required SubagentModel model,
    Map<String, SubagentModel>? offeredModels,
    required Map<String, dynamic> arguments,
  }) async {
    final key = (message, call);

    if (!Delegation.canDelegate(assistant, parent)) {
      throw StateError('Delegation is disabled.');
    }
    final roster = Delegation.roster(assistant, assistants());
    final existing = _batches[key];
    final stored = existing == null
        ? chat.subtasksFor(parent.id, messageId: message, callId: call)
        : const <Conversation>[];
    // Replays must match the original signature and never start new work.
    // Their selected models need not still be available.
    final replay = existing != null || stored.isNotEmpty;
    // A model may be renamed, disabled or removed while the parent is
    // streaming. Never resolve an advertised name to a different provider.
    // Recheck the choices only if the call actually selects a model.
    late final current =
        modelChoices?.call() ?? const <String, SubagentModel>{};
    final models = offeredModels ?? current;
    final tasks = Delegation.parse(
      arguments,
      roster,
      replay: replay,
      models: models.keys.where((name) => current[name] == models[name]),
    );
    final signature = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              arguments['background'] == true,
              for (final task in tasks)
                [
                  task.agent,
                  task.title,
                  task.prompt,
                  ?task.model,
                  if (task.resume != null) {'resume': task.resume},
                ],
            ]),
          ),
        )
        .toString();
    if (existing != null) {
      if (existing.signature != signature) {
        throw const FormatException(
          'A delegate call ID was reused with different tasks.',
        );
      }
      return existing.ready.future;
    }
    final batch = _Batch(
      parent.id,
      message,
      parentGroup ?? message,
      call,
      // A scheduled run publishes the terminal reply from this generation.
      // Keep its children within that lifetime and its unattended permissions.
      !unattended && arguments['background'] == true,
      signature,
    );
    _batches[key] = batch;
    // Errors can occur before a duplicate caller subscribes.
    batch.ready.future.ignore();
    try {
      if (stored.isNotEmpty) {
        if (stored.first.subagent?['signature'] != signature) {
          throw const FormatException(
            'A delegate call ID was reused with different tasks.',
          );
        }
        final result = _result(await Future.wait(stored.map(_savedReport)));
        batch.ready.complete(result);
        batch.ended.complete();
        _batches.remove(key);
        return result;
      }
      final jobs = <SubagentJob>[];
      final binding = {
        'batch': batch.id,
        'signature': signature,
        'message': message,
        'group': batch.group,
        'call': call,
        'background': batch.background,
        'parentProvider': model.providerKey,
        'parentModel': model.modelId,
      };
      for (final (index, task) in tasks.indexed) {
        final general = task.agent == Delegation.general;
        final target = roster[task.agent]!;
        final defaultRoute = general ? model : modelFor(target);
        if (task.resume case final handle?) {
          final child = chat
              .subtasksFor(parent.id)
              .where((c) => c.subagent?['agentId'] == handle)
              .singleOrNull;
          final data = child?.subagent;
          final selected = data?['selectedModel'];
          final allowed = selected == null ? defaultRoute : current[selected];
          if (child == null ||
              data == null ||
              data['parent'] != parent.id ||
              data['caller'] != assistant.id ||
              data['parentAssistant'] != parent.assistantId ||
              data['agent'] != task.agent ||
              child.assistantId != target.id ||
              !matchesParentContext(child, parent, target) ||
              (data['unattended'] == true) != unattended ||
              data['status'] != SubagentStatus.limited.name ||
              data['canResume'] != true ||
              data['resume'] != null ||
              allowed == null ||
              child.chatModelProvider != allowed.providerKey ||
              child.chatModelId != allowed.modelId ||
              _active.containsKey(child.id) ||
              !_claiming.add(child.id)) {
            throw const FormatException(
              'This subtask cannot be resumed. Use the available partial results.',
            );
          }
          final id = child.id;
          try {
            batch.originalOwner = child.subagentOwner;
            await chat.updateConversationExtras(id, (extras) {
              final saved = extras['subagent'] as Map;
              return {
                ...extras,
                'subagent': {
                  ...saved,
                  'originalReport': _snapshot(saved),
                  'resume': binding,
                  'canResume': false,
                  'status': SubagentStatus.queued.name,
                }..remove('conclusion'),
              };
            });
            final resumed = chat.getConversation(id);
            if (resumed?.subagent?['resume'] == null) {
              throw StateError('Subagent unavailable');
            }
            jobs.add(
              SubagentJob(
                resumed!,
                ChatInputData(text: task.prompt),
                maxRequests(),
              ),
            );
          } finally {
            _claiming.remove(id);
          }
          continue;
        }
        final route = task.model == null ? defaultRoute : models[task.model]!;
        final child = Conversation(
          title: task.title,
          assistantId: target.id,
          mcpServerIds: general ? List.of(parent.mcpServerIds) : [],
          chatModelProvider: route?.providerKey,
          chatModelId: route?.modelId,
          extras: WorkspaceBinding.fromExtras(parent.extras).applyTo({
            if (general && parent.extras.containsKey(SkillsBinding.keyIds))
              SkillsBinding.keyIds: parent.extras[SkillsBinding.keyIds],
            if (general &&
                parent.extras.containsKey(ConversationMcpSettings.overrideKey))
              ConversationMcpSettings.overrideKey:
                  parent.extras[ConversationMcpSettings.overrideKey],
            'subagent': {
              'parent': parent.id,
              'shareParentFiles': true,
              ...binding,
              // Local row IDs may change during a backup merge. This handle
              // stays valid in the model's original tool messages and arguments.
              'agentId': '${batch.id}.$index',
              'order': index,
              'agent': task.agent,
              'name': target.name,
              if (task.model != null) ...{
                'selectedModel': task.model,
                // A later change of defaults must not opt a different
                // provider into receiving this assistant's raw overrides.
                if (defaultRoute?.providerKey != route?.providerKey)
                  'isolateAssistantRequest': true,
              },
              'parentAssistant': parent.assistantId,
              'caller': assistant.id,
              'brief': task.prompt,
              if (unattended) 'unattended': true,
              'status': SubagentStatus.queued.name,
            },
          }),
        );
        jobs.add(
          SubagentJob(child, ChatInputData(text: task.prompt), maxRequests()),
        );
      }
      if (tasks.first.resume == null) {
        await chat.createSubtasks(parent.id, message, [
          for (final j in jobs) j.child,
        ]);
      }
      for (final j in jobs) {
        j._stopReason = batch.stopReason;
        _active[j.child.id] = j;
        if (j.stopped) {
          unawaited(ToolCallCancellation.detached(() => _run(j)));
        } else {
          _queue.add(j);
        }
      }
      if (batch.background && !batch.stopped) _trackBackground(batch);
      _pump();
      notifyListeners();
      if (batch.background) {
        batch.ready.complete(
          ClientToolResult(
            jsonEncode({
              'status': 'started',
              'message': 'Conclusions will arrive automatically.',
            }),
            metadata: {
              'subagents': [for (final j in jobs) j.child.id],
            },
          ),
        );
      }
      unawaited(_finish(batch, Future.wait(jobs.map((j) => j.done.future))));
    } catch (error, stack) {
      batch.release();
      _batches.remove(key);
      batch.ended.complete();
      batch.ready.completeError(error, stack);
    }
    return batch.ready.future;
  }

  static bool matchesParentContext(
    Conversation child,
    Conversation parent,
    Assistant target,
  ) {
    final workspace = WorkspaceBinding.fromExtras(child.extras);
    final current = WorkspaceBinding.fromExtras(parent.extras);
    if (workspace.workspaceId != current.workspaceId ||
        workspace.cwd != current.cwd) {
      return false;
    }
    if (child.subagent?['agent'] != Delegation.general) return true;
    Set<String>? skills(Conversation c) =>
        (SkillsBinding.fromExtras(c.extras).skillIds ?? target.skillIds)
            ?.toSet();
    return setEquals(skills(child), skills(parent)) &&
        setEquals(
          ConversationMcpSettings.effectiveServerIds(target, child).toSet(),
          ConversationMcpSettings.effectiveServerIds(target, parent).toSet(),
        );
  }

  // A follow-up must not replace the answer to an earlier tool call, or
  // publish a private reply into the parent on history reconstruction.
  static Map<String, dynamic> _snapshot(Map data) => {
    for (final key in [
      'batch',
      'status',
      'lastMessage',
      'conclusion',
      'gist',
      'durationMs',
      'tokens',
      'canResume',
    ])
      key: data[key],
  };

  Future<Map<String, dynamic>> _savedReport(Conversation c) async {
    final data = c.delegationReport;
    final saved = SubagentStatus.values.asNameMap()[data['status']];
    final state = saved == null || saved.active
        ? SubagentStatus.interrupted
        : saved;
    var text = data['conclusion'] as String?;
    final id = data['lastMessage'];
    if (text == null && id is String) {
      final message = chat.isTemporaryConversation(c.id)
          ? chat.getMessages(c.id).where((m) => m.id == id).firstOrNull
          : await chat.chatRepositoryOrNull?.getMessage(id);
      text = message == null || message.conversationId != c.id
          ? null
          : Delegation.conclusion(
              message,
              partial: state != SubagentStatus.completed,
            );
    }
    return {
      'id': c.id,
      'agentId': data['agentId'],
      'title': c.title,
      'agent': data['agent'],
      'status': state.name,
      'canResume': data['canResume'] == true,
      'durationMs': data['durationMs'],
      'tokens': data['tokens'],
      'model': c.chatModelId,
      if (data['selectedModel'] != null) 'selectedModel': data['selectedModel'],
      'gist': data['gist'],
      'conclusion': Delegation.report(text ?? ''),
    };
  }

  ClientToolResult _result(List<Map<String, dynamic>> reports) =>
      ClientToolResult(
        jsonEncode([
          for (final r in reports) Delegation.result(r['title'] as String, r),
        ]),
        metadata: {
          'subagents': [
            for (final r in reports)
              <String, dynamic>{...r}..remove('conclusion'),
          ],
        },
      );

  Future<void> _finish(
    _Batch batch,
    Future<List<Map<String, dynamic>>> reports,
  ) async {
    final result = _result(await reports);
    if (!batch.background) {
      batch.ready.complete(result);
    } else if (!batch.stopped) {
      _queueReport(batch, result.content);
    } else {
      batch.release();
    }
    _batches.remove((batch.message, batch.call));
    batch.ended.complete();
  }

  void _queueReport(_Batch batch, String content) {
    final parent = chat.getConversation(batch.parent);
    if (parent == null) {
      batch.release();
      return;
    }
    (_reports[batch.parent] ??= []).add((batch, content));
    unawaited(drainReports(batch.parent));
    final notify = onBackgroundCompleted;
    if (notify != null) {
      unawaited(
        Future<void>.sync(() => notify(parent)).catchError((Object e) {
          debugPrint('Subagent notification failed: ${e.runtimeType}');
        }),
      );
    }
  }

  bool hasPendingReport(String parent, String batchId) =>
      _reports[parent]?.any((r) => !r.$1.stopped && r.$1.id == batchId) == true;

  ({String id, String? manualChildId})? pendingReport(
    String parent,
    String message,
    String call,
  ) {
    final reports = _reports[parent];
    if (reports == null) return null;
    for (final (batch, _) in reports) {
      if (!batch.stopped && batch.message == message && batch.call == call) {
        return (id: batch.id, manualChildId: batch.manualChildId);
      }
    }
    return null;
  }

  Future<void> drainReports(String parent) async {
    final list = _reports[parent];
    if (list == null) return;
    if (!_delivering.add(parent)) {
      _retryDelivery.add(parent);
      return;
    }
    try {
      while (list.isNotEmpty) {
        final (batch, report) = list.first;
        bool consumed;
        try {
          consumed =
              batch.stopped ||
              await ToolCallCancellation.detached(
                () => deliver(parent, batch.message, batch.call, report),
              );
        } catch (e) {
          debugPrint('Subagent report delivery failed: ${e.runtimeType}');
          batch.release();
          break;
        }
        if (!consumed) break;
        list.removeWhere((entry) => identical(entry.$1, batch));
        batch.release();
      }
    } finally {
      if (list.isEmpty) _reports.remove(parent);
      _delivering.remove(parent);
      if (_retryDelivery.remove(parent) && list.isNotEmpty) {
        scheduleMicrotask(() => drainReports(parent));
      }
    }
  }

  void _pump() {
    while ((_resuming.isNotEmpty || _queue.isNotEmpty) &&
        _running < concurrency()) {
      if (_resuming.isNotEmpty) {
        final job = _resuming.removeFirst();
        job.ownsSlot = true;
        _running++;
        job.resume!.complete();
        job.resume = null;
      } else {
        final job = _queue.removeFirst();
        job.ownsSlot = true;
        _running++;
        unawaited(
          ToolCallCancellation.detached(() => _run(job)).whenComplete(() {
            if (job.ownsSlot) {
              job.ownsSlot = false;
              _running--;
            }
            _pump();
          }),
        );
      }
    }
    final waiting = _queue.isNotEmpty || _resuming.isNotEmpty;
    if (waiting != _watchingCapacity) {
      _watchingCapacity = waiting;
      if (waiting) {
        _capacitySource = capacityChanges?.call();
        _capacitySource?.addListener(_pump);
      } else {
        _capacitySource?.removeListener(_pump);
        _capacitySource = null;
      }
    }
  }

  void _parkIfWaiting(SubagentJob job) {
    if (!_runningJob(job) ||
        !job.ownsSlot ||
        job.waitingApprovals == 0 ||
        job.waitingApprovals != job._tools.length) {
      return;
    }
    job.ownsSlot = false;
    _running--;
    _pump();
  }

  bool _runningJob(SubagentJob job) =>
      !job.stopped && identical(_active[job.child.id], job);

  void _withdrawResume(SubagentJob job) {
    if (_resuming.remove(job)) {
      job.resume!.complete();
      job.resume = null;
    }
  }

  Future<void> _acquire(SubagentJob job) {
    if (!_runningJob(job) || job.ownsSlot) return Future.value();
    if (job.resume case final pending?) return pending.future;
    final pending = job.resume = Completer<void>();
    _resuming.add(job);
    final unsubscribe = ToolCallCancellation.current?.onCancel(() {
      if (identical(job.resume, pending)) _withdrawResume(job);
    });
    _pump();
    return pending.future.whenComplete(() => unsubscribe?.call());
  }

  Future<T> runTool<T>(
    SubagentJob job,
    String name,
    Future<T> Function() action, {
    Map<String, dynamic> arguments = const {},
    String? callId,
  }) async {
    if (!_runningJob(job)) throw StateError('Subtask ended');
    final token = Object();
    final activity = job.noteTool(name, arguments, id: callId);
    job._tools[token] = activity;
    notifyListeners();
    try {
      if (!job.ownsSlot) await _acquire(job);
      ToolCallCancellation.current?.throwIfCancelled();
      if (!_runningJob(job)) throw StateError('Subtask stopped');
      final wait = _SubagentApprovalWait(this, job, ToolApprovalWait.current);
      return await runZoned(action, zoneValues: {ToolApprovalWait: wait});
    } finally {
      job._tools.remove(token);
      job._recentTool = activity;
      _parkIfWaiting(job);
      notifyListeners();
    }
  }

  Future<void> _run(SubagentJob job) async {
    final id = job.child.id;
    final assignment = job.assignment;
    var saveOutcome = !job.manual;
    final started = DateTime.now();
    job.started = started;
    var conclusion = '';
    var tokens = job.child.subagent?['tokens'] as int? ?? 0;
    String? lastMessage;
    try {
      if (job.reportBack &&
          !job.stopped &&
          canReportBack != null &&
          !await canReportBack!(job)) {
        job._stopReason ??= SubagentStatus.stopped;
      }
      if (job.manual && !job.stopped) {
        await chat.updateConversationExtras(id, (extras) {
          final data = Map<String, dynamic>.from(extras['subagent'] as Map);
          final key = data['resume'] == null
              ? 'originalReport'
              : 'resumeReport';
          data.putIfAbsent(key, () => _snapshot(data));
          data['status'] = 'running';
          data['canResume'] = false;
          return {...extras, 'subagent': data};
        });
        saveOutcome = true;
      }
      while (!job.stopped && !job.limited) {
        job.status = SubagentStatus.running;
        if (!job.ownsSlot) await _acquire(job);
        if (job.stopped) break;
        job.preparationError = null;
        job.failedWithoutText = false;
        final response = await send(job, job.input);
        lastMessage = response.id;
        tokens += response.totalTokens ?? 0;
        final failed = response.generationState == GenerationRunState.failed;
        final answer =
            failed && job.failedWithoutText && job.budget.hasToolActivity
            ? job.budget.progress('')
            : Delegation.conclusion(
                response,
                partial: job.stopped || failed,
                onMissing: job.limited || failed && job.budget.hasToolActivity
                    ? job.budget.progress
                    : null,
              );
        if (answer.isNotEmpty) conclusion = answer;
        if (failed && job.preparationError != null) {
          conclusion = job.preparationError!;
        }
        if (job.cancelling case final cancellation?) await cancellation;
        if (job.steering case final next? when !job.stopped && !job.limited) {
          job.steering = null;
          job.input = next;
          job._resetPreview();
          continue;
        }
        job.status = switch (response.generationState) {
          GenerationRunState.failed => SubagentStatus.failed,
          GenerationRunState.cancelled => SubagentStatus.stopped,
          GenerationRunState.interrupted => SubagentStatus.interrupted,
          _ => SubagentStatus.completed,
        };
        break;
      }
    } catch (e) {
      job.status = SubagentStatus.failed;
      conclusion = job.limited ? job.budget.progress(conclusion) : e.toString();
    }
    if (job.limited) job.status = SubagentStatus.limited;
    if (job._stopReason case final reason?) job.status = reason;
    final report = Delegation.report(conclusion);
    final canResume =
        job.status == SubagentStatus.limited &&
        !job.manual &&
        assignment['resume'] == null;
    final gist = truncateHeadUtf16Safe(
      job.budget.progressPreview ?? conclusion,
      220,
    ).split('\n').first;
    try {
      if (saveOutcome && chat.getConversation(id)?.subagent != null) {
        await chat.updateConversationExtras(
          id,
          (extras) => {
            ...extras,
            if (extras['subagent'] case final Map data)
              'subagent': {
                ...(Map<String, dynamic>.from(data)..removeWhere(
                  (k, _) =>
                      k == 'conclusion' || k == 'brief' && lastMessage != null,
                )),
                'status': job.status.name,
                'canResume': canResume,
                if (assignment['background'] == true ||
                    lastMessage == null ||
                    job.limited ||
                    job.status == SubagentStatus.failed)
                  'conclusion': report,
                if (lastMessage != null) 'lastMessage': lastMessage,
                'gist': gist,
                'tokens': tokens,
                'assignmentMs':
                    data['assignmentMs'] ??
                    DateTime.now()
                        .difference(job.child.createdAt)
                        .inMilliseconds,
                'durationMs': DateTime.now().difference(started).inMilliseconds,
              },
          },
        );
      }
    } catch (e) {
      job.status = SubagentStatus.failed;
      conclusion = e.toString();
    } finally {
      _active.remove(id);
      _withdrawResume(job);
      final result = <String, dynamic>{
        'id': id,
        'agentId': assignment['agentId'],
        'title': job.child.title,
        'agent': job.child.subagent?['agent'],
        'status': job.status.name,
        'durationMs': DateTime.now().difference(started).inMilliseconds,
        'tokens': tokens,
        'model': job.child.chatModelId,
        if (job.child.subagent?['selectedModel'] case final String selected)
          'selectedModel': selected,
        'canResume': canResume,
        'gist': gist,
        'conclusion': job.status == SubagentStatus.failed
            ? Delegation.report(conclusion)
            : report,
      };
      job.done.complete(result);
      if (job._manualBatch case final batch?) {
        if (job.reportBack && !job.stopped && job.budget.requests > 0) {
          _queueReport(batch, _result([result]).content);
        } else {
          batch.release();
        }
      }
      notifyListeners();
      job.dispose();
    }
  }

  void _interrupt(SubagentJob j) {
    if (j.messageId != null) {
      j.cancelling ??= cancel(
        j.child.id,
      ).whenComplete(() => j.cancelling = null);
    }
  }

  void stop(String id) => _stop(id, SubagentStatus.stopped);

  void _stop(String id, SubagentStatus reason) {
    final j = _active[id];
    if (j == null || j.stopped) return;
    j._stopReason = reason;
    _withdrawResume(j);
    if (_queue.remove(j)) {
      unawaited(ToolCallCancellation.detached(() => _run(j)));
    } else {
      _interrupt(j);
    }
    notifyListeners();
  }

  Future<void> stopParent(
    String parent, {
    Set<String>? messages,
    String? group,
    bool backgroundOnly = false,
    String? batchId,
    bool interrupted = false,
  }) {
    final reason = interrupted
        ? SubagentStatus.interrupted
        : SubagentStatus.stopped;
    final ended = <Future<void>>[];
    bool anchors(Object? message, Object? ownerGroup) =>
        (messages == null || messages.contains(message)) &&
        (group == null || group == ownerGroup);
    bool matches(_Batch b) =>
        b.parent == parent &&
        (batchId == null || b.id == batchId) &&
        (!backgroundOnly || b.background) &&
        (anchors(b.message, b.group) ||
            anchors(b.originalOwner?.message, b.originalOwner?.group));
    // The background bar lists running work only. Finished batches waiting
    // for the parent to become idle still own their reports.
    if (!backgroundOnly) {
      _reports[parent]?.removeWhere((r) {
        if (!matches(r.$1)) return false;
        r.$1.stopReason ??= reason;
        r.$1.release();
        return true;
      });
      if (_reports[parent]?.isEmpty == true && !_delivering.contains(parent)) {
        _reports.remove(parent);
      }
    }
    for (final b in _batches.values.where(matches).toList()) {
      b.stopReason ??= reason;
      ended.add(b.ended.future);
    }
    for (final j in _active.values.toList()) {
      final owner = j.child.subagent!;
      if (owner['parent'] == parent &&
          (batchId == null || j.backgroundBatchId == batchId) &&
          (!backgroundOnly || j.assignment['background'] == true) &&
          (anchors(j.assignment['message'], j.assignment['group']) ||
              anchors(owner['message'], owner['group']))) {
        ended.add(j.done.future.then((_) {}));
        _stop(j.child.id, reason);
      }
    }
    return Future.wait(ended);
  }

  Future<void> removing(
    String id, {
    Set<String>? messages,
    String? group,
  }) async {
    if (messages != null || group != null) {
      return stopParent(id, messages: messages, group: group);
    }
    final pending = job(id);
    stop(id);
    await Future.wait([
      stopParent(id),
      if (pending != null) pending.done.future.then((_) {}),
    ]);
  }

  Future<void> shutdown() => Future.wait([
    for (final parent in {
      ..._reports.keys,
      ..._batches.values.map((b) => b.parent),
      for (final job in _active.values) job.child.subagent!['parent'] as String,
    })
      stopParent(parent, interrupted: true),
  ]);

  bool followUp(
    Conversation child,
    ChatInputData input, {
    bool reportBack = false,
  }) {
    final current = chat.getConversation(child.id);
    if (input.isEmpty ||
        current == null ||
        current.subagent == null ||
        _claiming.contains(child.id) ||
        reportBack && !status(current).canContinue) {
      return false;
    }
    final j = job(child.id);
    if (j != null) {
      if (reportBack) return false;
      if (j.stopped || j.limited || !j.status.active) return false;
      if (j.status == SubagentStatus.queued) {
        j.input = joinSubagentInputs(j.input, input);
      } else {
        final previous = j.steering;
        j.steering = previous == null
            ? input
            : joinSubagentInputs(previous, input);
        _interrupt(j);
      }
      return true;
    }
    final next = SubagentJob(
      current,
      input,
      maxRequests(),
      manual: true,
      reportBack: reportBack,
    );
    if (next.assignment case {
      'parent': final String parent,
      'message': final String message,
      'call': final String call,
    }) {
      final batch = _Batch(
        parent,
        message,
        next.assignment['group'] as String? ?? message,
        call,
        true,
        '',
      );
      batch.originalOwner = current.subagentOwner;
      batch.manualChildId = child.id;
      next._manualBatch = batch;
      if (next.assignment['unattended'] != true) _trackBackground(batch);
    }
    _active[child.id] = next;
    _queue.add(next);
    _pump();
    notifyListeners();
    return true;
  }
}

/// Preserve the tool round's own resource ordering while an approval releases
/// a child slot. A decision reacquires capacity before the tool can run.
class _SubagentApprovalWait implements ToolApprovalWait {
  _SubagentApprovalWait(this.runtime, this.job, this.inner);
  final SubagentRuntime runtime;
  final SubagentJob job;
  final ToolApprovalWait? inner;

  @override
  Future<T> waitForApproval<T>(
    Future<T> decision,
    void Function() cancel,
    bool Function(T) approved,
  ) async {
    job.waitingApprovals++;
    runtime._parkIfWaiting(job);
    try {
      return await (inner?.waitForApproval(decision, cancel, approved) ??
          decision);
    } finally {
      job.waitingApprovals--;
      final cancellation = ToolCallCancellation.current;
      if (job.steering == null && cancellation?.isCancelled() != true) {
        await runtime._acquire(job);
      }
      cancellation?.throwIfCancelled();
      if (!runtime._runningJob(job)) throw StateError('Subtask ended');
    }
  }
}
