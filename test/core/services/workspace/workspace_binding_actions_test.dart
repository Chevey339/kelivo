import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/workspace.dart';
import 'package:Kelivo/core/models/workspace_binding.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/workspace_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/workspace/workspace_binding_actions.dart';
import 'package:Kelivo/core/services/workspace/file_link_resolver.dart';
import 'package:Kelivo/core/services/workspace/tool_run_registry.dart';
import 'package:Kelivo/core/services/workspace/workspace_runtime.dart';
import 'package:Kelivo/core/services/workspace/workspace_tools_service.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

import '../../../support/business_test_harness.dart';
import '../../../support/fake_workspace_runtime.dart';

class _SandboxRuntime extends FakeWorkspaceRuntime {
  @override
  Future<RuntimeStatus> status() async =>
      const RuntimeStatus(ready: true, engine: 'fake', sandboxed: true);
}

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';

  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late BusinessTestHarness harness;
  late AppDatabase database;
  late ChatService chat;
  late AssistantProvider assistants;
  late WorkspaceProvider workspaces;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'kelivo_workspace_binding_actions_',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    SandboxPathResolver.debugSetDirs(
      docsDir: tempDir.path,
      supportDir: tempDir.path,
    );
    harness = await BusinessTestHarness.create();
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1;').getSingle();
    await harness.preferences.setString(
      'assistants_v1',
      jsonEncode([
        {'id': 'asst-1', 'name': 'Alpha'},
        {'id': 'asst-2', 'name': 'Beta', 'defaultWorkspaceId': 'ws-keep'},
      ]),
    );
    assistants = AssistantProvider(preferences: harness.preferences);
    await assistants.loaded;
    chat = ChatService();
    await chat.init();
    workspaces = WorkspaceProvider(
      store: ExtensionEntityStore(database),
      assistants: assistants,
    );
    await workspaces.loaded;
  });

  tearDown(() async {
    await chat.close();
    await database.close();
    await harness.close();
    await Hive.close();
    SandboxPathResolver.debugSetDirs(docsDir: null, supportDir: null);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Workspace sampleWorkspace(String id, {String cwd = 'src'}) {
    final now = DateTime.utc(2026, 1, 1);
    return Workspace(
      id: id,
      name: 'Desk',
      kind: WorkspaceKind.managed,
      defaultCwd: cwd,
      createdAt: now,
      updatedAt: now,
    );
  }

  for (final sandboxed in [true, false]) {
    test(
      'parent tools and file previews read the exact artifact written by a subtask (sandboxed=$sandboxed)',
      () async {
        final workspace = await workspaces.create(name: 'Shared workspace');
        final binding = WorkspaceBinding(workspaceId: workspace.id);
        chat.newConversationExtras = (_) => binding.applyTo({});
        final parent = await chat.createConversation(
          title: 'Parent',
          assistantId: 'asst-1',
        );
        final message = await chat.addMessage(
          conversationId: parent.id,
          role: 'assistant',
          content: 'Delegating',
        );
        final child = Conversation(
          title: 'Worker',
          assistantId: 'asst-2',
          extras: {
            ...parent.extras,
            'subagent': {
              'parent': parent.id,
              'message': message.id,
              'shareParentFiles': true,
            },
          },
        );
        await chat.createSubtasks(parent.id, message.id, [child]);
        final unrelated = await chat.createConversation(title: 'Unrelated');
        final runtime = WorkspaceRuntimeProvider()
          ..register(sandboxed ? _SandboxRuntime() : FakeWorkspaceRuntime());
        final service = WorkspaceToolsService(
          registry: ToolRunRegistry(),
          runtimeProvider: runtime,
        );
        Future<WorkspaceToolContext> contextFor(Conversation c) async =>
            (await WorkspaceToolsService.resolve(
              conversationId: c.id,
              workspaceProvider: workspaces,
              runtimeProvider: runtime,
              chatService: chat,
            ))!;
        final writer = await contextFor(child);
        final reader = await contextFor(parent);
        expect(writer.conversationId, child.id);
        expect(writer.assistantId, child.assistantId);
        expect(writer.sessionDir.path, reader.sessionDir.path);
        final path = writer.paths.toModelPath(
          '${writer.outputsDir.path}/report.txt',
        );
        if (sandboxed) expect(path, '/chat/outputs/report.txt');
        const report = 'Verified from the parent';
        final write = ClientToolResult.fromHandler(
          await service.handle(writer, 'write_file', {
            'path': path,
            'content': report,
          }, toolCallId: 'write'),
        );
        expect(jsonDecode(write.content)['ok'], isTrue);
        final read = ClientToolResult.fromHandler(
          await service.handle(reader, 'read_file', {
            'path': path,
          }, toolCallId: 'read'),
        );
        expect(read.content, contains(report));
        final resolver = FileLinkResolver(
          workspaces: workspaces,
          conversationById: chat.getConversation,
        );
        final link = WorkspaceToolMetadata.fromJson(
          write.metadata!,
        ).files.single.link!;
        for (final owner in [parent, child]) {
          final file = await resolver.resolveToHostFile(
            KelivoLink.tryParse(link)!,
            conversationId: owner.id,
            binding: binding,
          );
          expect(await file!.readAsString(), report);
        }
        final fromOther = await resolver.resolveToHostFile(
          KelivoLink.tryParse(link)!,
          conversationId: unrelated.id,
          binding: binding,
        );
        expect(fromOther, isNull);
        final qualified = KelivoLink.tryParse(
          'kelivo://chat/${child.id}/outputs/report.txt',
        )!;
        final explicit = await resolver.resolveToHostFile(
          qualified,
          conversationId: unrelated.id,
          binding: binding,
        );
        expect(await explicit!.readAsString(), report);
      },
    );
  }

  test('bind writes only the conversation binding', () async {
    final conversation = await chat.createConversation(
      title: 'Chat',
      assistantId: 'asst-2',
    );

    await bindConversationWorkspace(
      chat,
      assistants: assistants,
      conversationId: conversation.id,
      workspace: sampleWorkspace('ws-new'),
    );

    final binding = WorkspaceBinding.fromExtras(
      chat.getConversation(conversation.id)!.extras,
    );
    expect(binding.workspaceId, 'ws-new');
    expect(binding.cwd, 'src');
    expect(assistants.getById('asst-2')!.defaultWorkspaceId, 'ws-keep');
  });

  test(
    'session grant preserves latest binding and releases pending shells',
    () async {
      final conversation = await chat.createConversation(title: 'Chat');
      await chat.updateConversationExtras(
        conversation.id,
        const WorkspaceBinding(
          workspaceId: 'ws1',
          cwd: 'src',
          toolsUsed: true,
        ).applyTo,
      );
      final approvals = ToolApprovalService();
      addTearDown(approvals.dispose);
      final pending = approvals.requestApproval(
        toolCallId: 'shell-1',
        toolName: 'shell',
        arguments: const {'command': 'ls'},
        conversationId: conversation.id,
        workspaceId: 'ws1',
      );
      await ConversationToolPermissions.forChat(chat).setMode(
        conversation.id,
        ToolPermissionMode.fullAccess,
        approvals: approvals,
      );
      expect((await pending).approved, isTrue);
      final binding = WorkspaceBinding.fromExtras(
        chat.getConversation(conversation.id)!.extras,
      );
      expect(
        ToolPermissionMode.fromExtras(
          chat.getConversation(conversation.id)!.extras,
        ),
        ToolPermissionMode.fullAccess,
      );
      expect(binding.cwd, 'src');
      expect(binding.toolsUsed, isTrue);

      await ConversationToolPermissions.forChat(chat).setMode(
        conversation.id,
        ToolPermissionMode.requestApproval,
        approvals: approvals,
      );
      expect(
        ToolPermissionMode.fromExtras(
          chat.getConversation(conversation.id)!.extras,
        ),
        ToolPermissionMode.requestApproval,
      );
    },
  );

  test(
    'obsolete workspace grant cannot rebind or approve a different workspace',
    () async {
      final conversation = await chat.createConversation(title: 'Chat');
      await chat.updateConversationExtras(
        conversation.id,
        const WorkspaceBinding(workspaceId: 'ws2').applyTo,
      );
      final approvals = ToolApprovalService();
      addTearDown(approvals.dispose);
      final pending = approvals.requestApproval(
        toolCallId: 'old-shell',
        toolName: 'shell',
        arguments: const {'command': 'ls'},
        conversationId: conversation.id,
        workspaceId: 'ws1',
      );
      await ConversationToolPermissions.forChat(chat).setMode(
        conversation.id,
        ToolPermissionMode.fullAccess,
        approvals: approvals,
      );
      final binding = WorkspaceBinding.fromExtras(
        chat.getConversation(conversation.id)!.extras,
      );
      expect(binding.workspaceId, 'ws2');
      expect(
        ToolPermissionMode.fromExtras(
          chat.getConversation(conversation.id)!.extras,
        ),
        ToolPermissionMode.fullAccess,
      );
      expect(approvals.hasPending, isFalse);
      expect((await pending).approved, isFalse);
    },
  );

  test(
    'first binding remembers only the conversation assistant default',
    () async {
      final assistantId = await assistants.addAssistant(name: 'New');
      await assistants.setCurrentAssistant('asst-2');
      final conversation = await chat.createConversation(
        assistantId: assistantId,
      );
      final notice = await bindConversationWorkspace(
        chat,
        assistants: assistants,
        conversationId: conversation.id,
        workspace: sampleWorkspace('first'),
      );
      expect(notice?.automaticallyRemembered, isTrue);
      expect(assistants.getById(assistantId)!.defaultWorkspaceId, 'first');
      expect(assistants.getById('asst-2')!.defaultWorkspaceId, 'ws-keep');

      for (final id in [
        conversation.id,
        (await chat.createDraftConversation(assistantId: assistantId)).id,
      ]) {
        expect(
          await bindConversationWorkspace(
            chat,
            assistants: assistants,
            conversationId: id,
            workspace: sampleWorkspace('second'),
          ),
          isNull,
        );
        expect(
          WorkspaceBinding.fromExtras(
            chat.getConversation(id)!.extras,
          ).workspaceId,
          'second',
        );
        expect(assistants.getById(assistantId)!.defaultWorkspaceId, 'first');
      }
    },
  );

  test(
    'old assistant gets one suggestion without changing its default',
    () async {
      final conversation = await chat.createConversation(assistantId: 'asst-1');
      final notice = await bindConversationWorkspace(
        chat,
        assistants: assistants,
        conversationId: conversation.id,
        workspace: sampleWorkspace('first'),
      );
      expect(notice?.automaticallyRemembered, isFalse);
      expect(assistants.getById('asst-1')!.defaultWorkspaceId, isNull);

      final reloaded = AssistantProvider(preferences: harness.preferences);
      await reloaded.loaded;
      addTearDown(reloaded.dispose);
      expect(
        await bindConversationWorkspace(
          chat,
          assistants: reloaded,
          conversationId: conversation.id,
          workspace: sampleWorkspace('second'),
        ),
        isNull,
      );
      expect(reloaded.getById('asst-1')!.defaultWorkspaceId, isNull);
    },
  );

  test('explicit None is retained even before the first binding', () async {
    final assistantId = await assistants.addAssistant(name: 'No default');
    await assistants.updateAssistant(
      assistants.getById(assistantId)!.copyWith(clearDefaultWorkspaceId: true),
    );
    final conversation = await chat.createConversation(
      assistantId: assistantId,
    );
    expect(
      await bindConversationWorkspace(
        chat,
        assistants: assistants,
        conversationId: conversation.id,
        workspace: sampleWorkspace('workspace'),
      ),
      isNull,
    );
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, isNull);
  });

  test('unbinding a conversation does not rearm default setup', () async {
    final assistantId = await assistants.addAssistant(name: 'New');
    final conversation = await chat.createDraftConversation(
      assistantId: assistantId,
    );
    await bindConversationWorkspace(
      chat,
      assistants: assistants,
      conversationId: conversation.id,
      workspace: sampleWorkspace('first'),
    );
    await chat.updateConversationExtras(
      conversation.id,
      const WorkspaceBinding().applyTo,
    );
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, 'first');
    expect(
      await bindConversationWorkspace(
        chat,
        assistants: assistants,
        conversationId: conversation.id,
        workspace: sampleWorkspace('second'),
      ),
      isNull,
    );
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, 'first');
  });

  test(
    'temporary and assistantless chats do not initialize a default',
    () async {
      final assistantId = await assistants.addAssistant(name: 'New');
      final conversations = [
        await chat.createConversation(),
        await chat.createDraftConversation(
          assistantId: assistantId,
          temporary: true,
        ),
      ];
      for (final conversation in conversations) {
        expect(
          await bindConversationWorkspace(
            chat,
            assistants: assistants,
            conversationId: conversation.id,
            workspace: sampleWorkspace('workspace'),
          ),
          isNull,
        );
      }
      expect(assistants.getById(assistantId)!.defaultWorkspaceId, isNull);
      expect(
        assistants.getById(assistantId)!.defaultWorkspaceSetup,
        DefaultWorkspaceSetup.automatic,
      );
    },
  );

  test('deleting a workspace clears matching assistant defaults', () async {
    final workspace = await workspaces.create(name: 'Doomed');
    await assistants.updateAssistant(
      assistants.getById('asst-1')!.copyWith(defaultWorkspaceId: workspace.id),
    );
    await assistants.updateAssistant(
      assistants.getById('asst-2')!.copyWith(defaultWorkspaceId: workspace.id),
    );

    await workspaces.delete(workspace.id, deleteFiles: false);

    expect(assistants.getById('asst-1')!.defaultWorkspaceId, isNull);
    expect(assistants.getById('asst-2')!.defaultWorkspaceId, isNull);
    final conversation = await chat.createConversation(assistantId: 'asst-1');
    expect(
      await bindConversationWorkspace(
        chat,
        assistants: assistants,
        conversationId: conversation.id,
        workspace: sampleWorkspace('replacement'),
      ),
      isNull,
    );
    expect(assistants.getById('asst-1')!.defaultWorkspaceId, isNull);
  });

  test('new assistants default to no workspace', () async {
    const constructed = Assistant(id: 'new', name: 'New');
    expect(constructed.defaultWorkspaceId, isNull);

    final id = await assistants.addAssistant(name: 'Fresh');
    expect(assistants.getById(id)!.defaultWorkspaceId, isNull);
  });

  test('new conversation extras inherit the assistant default workspace', () {
    final workspace = sampleWorkspace('ws-default', cwd: 'notes');
    final extras = workspaceExtrasForNewConversation(
      assistant: assistants
          .getById('asst-1')!
          .copyWith(defaultWorkspaceId: workspace.id),
      workspaceById: (id) => id == workspace.id ? workspace : null,
    );
    final binding = WorkspaceBinding.fromExtras(extras);
    expect(binding.workspaceId, 'ws-default');
    expect(binding.cwd, 'notes');

    expect(
      workspaceExtrasForNewConversation(
        assistant: assistants.getById('asst-1'),
        workspaceById: (_) => workspace,
      ),
      isEmpty,
    );
    expect(
      workspaceExtrasForNewConversation(
        assistant: assistants
            .getById('asst-1')!
            .copyWith(defaultWorkspaceId: 'missing'),
        workspaceById: (_) => null,
      ),
      isEmpty,
    );
  });

  test('ChatService applies inherited extras on createConversation', () async {
    final workspace = sampleWorkspace('ws-inherit', cwd: 'app');
    chat.newConversationExtras = (assistantId) {
      if (assistantId == null) return const <String, dynamic>{};
      return workspaceExtrasForNewConversation(
        assistant: assistants.getById(assistantId),
        workspaceById: (id) => id == workspace.id ? workspace : null,
      );
    };
    await assistants.updateAssistant(
      assistants.getById('asst-1')!.copyWith(defaultWorkspaceId: workspace.id),
    );

    final conversation = await chat.createConversation(
      title: 'Inherited',
      assistantId: 'asst-1',
    );
    final binding = WorkspaceBinding.fromExtras(conversation.extras);
    expect(binding.workspaceId, 'ws-inherit');
    expect(binding.cwd, 'app');

    final unbound = await chat.createConversation(
      title: 'Plain',
      assistantId: 'asst-2',
    );
    expect(WorkspaceBinding.fromExtras(unbound.extras).isBound, isFalse);
  });
}
