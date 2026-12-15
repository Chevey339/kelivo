import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/mcp/mcp_tool_service.dart';
import 'package:Kelivo/core/services/plugins/plugin_host_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/home/services/tool_handler_service.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';

import '../../../support/business_test_harness.dart';

String _manifest() => jsonEncode({
  'schemaVersion': 1,
  'id': 'com.example.hello',
  'version': '1.0.0',
  'name': 'Hello',
  'description': 'Dispatch fixture',
  'entry': 'lib/main.js',
  'tools': [
    {
      'name': 'greet',
      'description': 'Greet someone.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'who': {'type': 'string'},
        },
        'required': ['who'],
        'additionalProperties': false,
      },
    },
  ],
});

Uint8List _zip() {
  final archive = Archive()
    ..addFile(ArchiveFile.string('manifest.json', _manifest()))
    ..addFile(
      ArchiveFile.string(
        'lib/main.js',
        "globalThis.exports = { tools: { greet(args) { return 'hi ' + args.who; } } };",
      ),
    );
  return ZipEncoder().encodeBytes(archive);
}

class _FullAccessChat extends ChatService {
  _FullAccessChat(this.conversation);
  Conversation conversation;
  @override
  Conversation? getConversation(String id) =>
      id == conversation.id ? conversation : null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'plugin tool dispatches through existing approval path and result',
    (tester) async {
      late SettingsProvider settings;
      late AssistantProvider assistants;
      late McpProvider mcp;
      late PluginHostService pluginHost;
      late String assistantId;
      final mcpTools = McpToolService();
      final approvals = ToolApprovalService();
      late Directory tmp;

      await tester.runAsync(() async {
        final h = await createBusinessTestHarness();
        settings = SettingsProvider(h.preferences);
        assistants = AssistantProvider(preferences: h.preferences);
        mcp = McpProvider(preferences: h.preferences);
        await Future.wait([settings.loaded, assistants.loaded, mcp.loaded]);
        assistantId = await assistants.addAssistant(name: 'Owner');
        await assistants.setCurrentAssistant(assistantId);
        final db = AppDatabase(NativeDatabase.memory());
        final store = ExtensionEntityStore(db);
        addTearDown(db.close);
        tmp = await Directory.systemTemp.createTemp('kelivo_plugin_dispatch_');
        pluginHost = PluginHostService(
          store: store,
          rootDirectory: Directory(p.join(tmp.path, 'plugins')),
        );
        await pluginHost.loaded;
        await pluginHost.install(await pluginHost.previewImport(_zip()));
        await pluginHost.setEnabled('com.example.hello', true);
      });
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      final chat = _FullAccessChat(
        Conversation(
          id: 'test',
          title: 'Plugin dispatch',
          extras: {
            ToolPermissionMode.extrasKey: ToolPermissionMode.fullAccess.name,
          },
        ),
      );
      addTearDown(chat.dispose);
      addTearDown(mcp.dispose);
      addTearDown(mcpTools.dispose);
      addTearDown(settings.dispose);
      addTearDown(assistants.dispose);
      addTearDown(approvals.dispose);
      addTearDown(pluginHost.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<AssistantProvider>.value(value: assistants),
            ChangeNotifierProvider<McpProvider>.value(value: mcp),
            ChangeNotifierProvider<McpToolService>.value(value: mcpTools),
            ChangeNotifierProvider<PluginHostService?>.value(value: pluginHost),
          ],
          child: const SizedBox.shrink(),
        ),
      );

      final service = ToolHandlerService(
        contextProvider: tester.element(find.byType(SizedBox)),
      );
      final snapshot = pluginHost.snapshot();
      final assistant = assistants.getById(assistantId);
      final handler = service.buildToolCallHandler(
        settings,
        assistant,
        approvalService: approvals,
        conversationId: 'test',
        pluginSnapshot: snapshot,
      );
      expect(handler, isNotNull);

      await tester.runAsync(() async {
        final result = ClientToolResult.fromHandler(
          await handler!('plugin_com_example_hello__greet', {
            'who': 'Ada',
          }, toolCallId: 'plugin-call-1'),
        );
        expect(result.content, 'hi Ada');
        expect(approvals.hasPending, isFalse);

        // Same qualified name without a snapshot route is unknown.
        final unknown = ClientToolResult.fromHandler(
          await handler('plugin_com_example_other__greet', {
            'who': 'Ada',
          }, toolCallId: 'plugin-call-2'),
        );
        expect(unknown.content, contains('unknown_tool'));
      });
    },
  );
}
