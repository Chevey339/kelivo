import 'dart:async';
import 'dart:convert';

import 'package:Kelivo/core/models/conversation_mcp_settings.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_client/mcp_client.dart' as mcp;
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/tool_schema_override.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/mcp/mcp_tool_service.dart';
import 'package:Kelivo/core/services/search/search_tool_service.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:Kelivo/features/home/services/local_tools_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/home/services/tool_handler_service.dart';

import '../../../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'calendar changes use the live assistant and stop when a tool is disabled',
    (tester) async {
      final prefs = createBusinessTestPreferences();
      final assistants = AssistantProvider(preferences: prefs);
      final settings = SettingsProvider(prefs);
      final mcp = McpProvider(preferences: prefs);
      final tools = McpToolService();
      final chat = _PermissionChat(Conversation(id: 'test', title: 'Unbound'));
      final approvals = ToolApprovalService();
      for (final service in [
        assistants,
        settings,
        mcp,
        tools,
        chat,
        approvals,
      ]) {
        addTearDown(service.dispose);
      }
      await Future.wait([assistants.loaded, settings.loaded, mcp.loaded]);
      final id = await assistants.addAssistant(name: 'Calendar');
      await assistants.setCurrentAssistant(id);
      await assistants.updateAssistant(
        assistants.getById(id)!.copyWith(localToolIds: ['calendar_delete']),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: assistants),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: mcp),
            ChangeNotifierProvider.value(value: tools),
            ChangeNotifierProvider<ChatService>.value(value: chat),
          ],
          child: const SizedBox.shrink(),
        ),
      );
      final handler =
          ToolHandlerService(
            contextProvider: tester.element(find.byType(SizedBox)),
          ).buildToolCallHandler(
            settings,
            assistants.getById(id),
            conversationId: 'test',
            approvalService: approvals,
          )!;
      const channel = MethodChannel('app.device_tools');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return '{"id":"42","title":"Yoga","recurring":false,"all_day":true,"start":"2026-12-24","end":"2026-12-25"}';
      });
      final pending = handler('calendar_delete', {
        'event_id': '42',
      }, toolCallId: 'remove');
      await tester.pump();
      expect(approvals.pendingRequests.single.allowFullAccess, isFalse);
      await assistants.updateAssistant(
        assistants.getById(id)!.copyWith(localToolIds: []),
      );
      expect(
        ClientToolResult.fromHandler(await pending).content,
        contains('tool_disabled'),
      );
      expect(approvals.hasPending, isFalse);
      final disabled = await handler('calendar_delete', {
        'event_id': '42',
      }, toolCallId: 'retry');
      expect(
        ClientToolResult.fromHandler(disabled).content,
        contains('tool_disabled'),
      );
      expect(calls, ['getCalendarEvent']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'app control enforces assistant ownership on retries and while waiting for approval',
    (tester) async {
      late SettingsProvider settings;
      late AssistantProvider assistants;
      late McpProvider mcp;
      late String id;
      final mcpTools = McpToolService();
      final approvals = ToolApprovalService();
      await tester.runAsync(() async {
        final h = await createBusinessTestHarness();
        settings = SettingsProvider(h.preferences);
        assistants = AssistantProvider(preferences: h.preferences);
        mcp = McpProvider(preferences: h.preferences);
        await Future.wait([settings.loaded, assistants.loaded, mcp.loaded]);
        id = await assistants.addAssistant(name: 'Owner');
        await assistants.setCurrentAssistant(id);
        await assistants.updateAssistant(
          assistants.getById(id)!.copyWith(localToolIds: ['kelivo']),
        );
      });
      final chat = _PermissionChat(Conversation(id: 'test', title: 'Unbound'));
      addTearDown(chat.dispose);
      addTearDown(mcp.dispose);
      addTearDown(mcpTools.dispose);
      addTearDown(settings.dispose);
      addTearDown(assistants.dispose);
      addTearDown(approvals.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<AssistantProvider>.value(value: assistants),
            ChangeNotifierProvider<McpProvider>.value(value: mcp),
            ChangeNotifierProvider<McpToolService>.value(value: mcpTools),
          ],
          child: const SizedBox.shrink(),
        ),
      );
      final handle =
          ToolHandlerService(
            contextProvider: tester.element(find.byType(SizedBox)),
          ).buildToolCallHandler(
            settings,
            assistants.getById(id),
            conversationId: 'test',
            approvalService: approvals,
          )!;
      await tester.runAsync(() async {
        const add = {
          'command':
              'kelivo provider add --name Alpha --base-url https://example.test',
        };
        final first = ClientToolResult.fromHandler(
          await handle('kelivo', add, toolCallId: 'first'),
        );
        expect(first.content, contains('Added'), reason: first.content);
        expect(
          ClientToolResult.fromHandler(
            await handle('kelivo', add, toolCallId: 'first'),
          ).content,
          first.content,
        );
        final conflict = ClientToolResult.fromHandler(
          await handle('kelivo', {
            'command': 'kelivo provider remove Alpha',
          }, toolCallId: 'first'),
        );
        expect(conflict.content, contains('call_id_conflict'));
        final pending = handle('kelivo', {
          'command': 'kelivo provider remove Alpha',
        }, toolCallId: 'remove');
        await Future<void>.delayed(Duration.zero);
        expect(approvals.hasPending, true);
        await assistants.updateAssistant(
          assistants.getById(id)!.copyWith(localToolIds: []),
        );
        final denied = ClientToolResult.fromHandler(await pending);
        expect(denied.content, contains('tool_disabled'));
        expect(approvals.hasPending, false);
        expect(
          settings.providerConfigs.values.any((v) => v.name == 'Alpha'),
          true,
        );
      });
    },
  );
  testWidgets(
    'image recall checks the current switch during an existing request',
    (tester) async {
      final chat = _RecallChat();
      final assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      final mcpProvider = McpProvider(
        preferences: createBusinessTestPreferences(),
      );
      final toolSvc = McpToolService();
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(chat.dispose);
      addTearDown(assistants.dispose);
      addTearDown(mcpProvider.dispose);
      addTearDown(toolSvc.dispose);
      addTearDown(settings.dispose);
      await settings.loaded;
      await assistants.loaded;
      await chat.setImageContextSettings(
        'chat',
        const ImageContextSettings(allowRecall: true),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<AssistantProvider>.value(value: assistants),
            ChangeNotifierProvider<McpProvider>.value(value: mcpProvider),
            ChangeNotifierProvider<McpToolService>.value(value: toolSvc),
          ],
          child: const SizedBox.shrink(),
        ),
      );
      final handler = ToolHandlerService(
        contextProvider: tester.element(find.byType(SizedBox)),
      ).buildToolCallHandler(settings, null, conversationId: 'chat')!;
      final context = RequestImageContext(
        settings: const ImageContextSettings(allowRecall: true),
        images: [
          ChatContextImage(
            identity: const ContextImageIdentity('u', 'part:0'),
            uri: 'data:image/png;base64,YWJj',
            source: ContextImageSource.user,
            label: 'image',
          ),
        ],
      );
      await tester.runAsync(
        () => context.run(() async* {
          final before = ClientToolResult.fromHandler(
            await handler('view_image', {}),
          );
          expect(before.content, contains('"images"'));
          await chat.setImageContextSettings(
            'chat',
            const ImageContextSettings(allowRecall: false),
          );
          for (final args in [
            <String, dynamic>{},
            {'image_id': context.images.single.handle},
          ]) {
            final result = ClientToolResult.fromHandler(
              await handler('view_image', args),
            );
            expect(result.content, contains('disabled'));
            expect(result.content, isNot(contains('view_image')));
            expect(result.metadata, isNull);
          }
          yield 0;
        }).drain<void>(),
      );
    },
  );

  group('ToolHandlerService tool schema sanitization', () {
    for (final kind in const [ProviderKind.openai, ProviderKind.claude]) {
      test('preserves and sanitizes additionalProperties for $kind', () {
        final input = <String, dynamic>{
          'type': 'object',
          'additionalProperties': true,
          'properties': {
            'config': {
              'type': 'object',
              'additionalProperties': {
                r'$schema': 'https://json-schema.org/draft/2020-12/schema',
                'type': 'string',
                'const': 'enabled',
              },
            },
            'entries': {
              'type': 'array',
              'items': {'type': 'object', 'additionalProperties': false},
            },
          },
        };

        final output = ToolHandlerService.sanitizeToolParametersForProvider(
          input,
          kind,
        );

        expect(output['additionalProperties'], isTrue);
        final properties = output['properties'] as Map<String, dynamic>;
        expect(
          (properties['config'] as Map)['additionalProperties'],
          <String, dynamic>{
            r'$schema': 'https://json-schema.org/draft/2020-12/schema',
            'type': 'string',
            'const': 'enabled',
          },
        );
        expect(
          ((properties['entries'] as Map)['items']
              as Map)['additionalProperties'],
          isFalse,
        );
      });
    }

    test('inlines local \$ref targets so nested objects survive', () {
      final output = ToolHandlerService.sanitizeToolParametersForProvider({
        'type': 'object',
        r'$defs': {
          'Payload': {
            'type': 'object',
            'properties': {
              'post': {'type': 'integer'},
              'text': {'type': 'string'},
            },
            'required': ['post', 'text'],
          },
        },
        'properties': {
          'action': {'type': 'string'},
          'payload': {r'$ref': r'#/$defs/Payload'},
        },
        'required': ['action', 'payload'],
      }, ProviderKind.openai);

      final payload = output['properties']['payload'] as Map<String, dynamic>;
      expect(payload['type'], 'object');
      expect((payload['properties'] as Map).keys.toSet(), {'post', 'text'});
      expect(payload['required'], ['post', 'text']);
      expect(output, isNot(contains(r'$defs')));
    });

    test('keeps a sibling description after inlining a \$ref', () {
      final output = ToolHandlerService.sanitizeToolParametersForProvider({
        'type': 'object',
        r'$defs': {
          'Payload': {
            'type': 'object',
            'properties': {
              'post': {'type': 'integer'},
            },
          },
        },
        'properties': {
          'payload': {r'$ref': r'#/$defs/Payload', 'description': 'the body'},
        },
      }, ProviderKind.openai);

      expect(output['properties']['payload'], {
        'type': 'object',
        'description': 'the body',
        'properties': {
          'post': {'type': 'integer'},
        },
      });
    });

    test('preserves unresolved refs without inventing a type', () {
      final output = ToolHandlerService.sanitizeToolParametersForProvider({
        'type': 'object',
        'properties': {
          'remote': {
            r'$ref': 'https://example.com/s.json',
            'description': 'kept',
          },
          'dangling': {r'$ref': r'#/$defs/Missing'},
          'anchor': {r'$ref': '#Payload'},
        },
      }, ProviderKind.openai);

      final props = output['properties'] as Map<String, dynamic>;
      expect(props['remote'], {
        r'$ref': 'https://example.com/s.json',
        'description': 'kept',
      });
      expect(props['dangling'], {r'$ref': r'#/$defs/Missing'});
      expect(props['anchor'], {r'$ref': '#Payload'});
    });

    test('preserves recursive refs and their definitions', () {
      final output = ToolHandlerService.sanitizeToolParametersForProvider({
        'type': 'object',
        r'$defs': {
          'Node': {
            'type': 'object',
            'properties': {
              'child': {r'$ref': r'#/$defs/Node'},
            },
          },
        },
        'properties': {
          'root': {r'$ref': r'#/$defs/Node'},
        },
      }, ProviderKind.openai);

      expect(output['properties']['root'], {r'$ref': r'#/$defs/Node'});
      expect(output[r'$defs']['Node']['properties']['child'], {
        r'$ref': r'#/$defs/Node',
      });
    });

    test('keeps a parameter that is named like a schema keyword', () {
      final output = ToolHandlerService.sanitizeToolParametersForProvider({
        'type': 'object',
        r'$defs': {
          'Tag': {'type': 'string'},
        },
        'properties': {
          'definitions': {'type': 'string', 'description': 'a real parameter'},
          r'$defs': {'type': 'integer'},
          'tag': {r'$ref': r'#/$defs/Tag'},
        },
        'required': ['definitions'],
      }, ProviderKind.openai);

      final props = output['properties'] as Map<String, dynamic>;
      expect(props.keys.toSet(), {'definitions', r'$defs', 'tag'});
      expect(props['definitions'], {
        'type': 'string',
        'description': 'a real parameter',
      });
      expect(props['tag'], {'type': 'string'});
      expect(output, isNot(contains(r'$defs')));
    });

    test(
      'Google does not advertise a boolean property from a ref to true or false',
      () {
        for (final kind in const [ProviderKind.google]) {
          final output = ToolHandlerService.sanitizeToolParametersForProvider({
            'type': 'object',
            r'$defs': {'Denied': false, 'Anything': true},
            'properties': {
              'blocked': {r'$ref': r'#/$defs/Denied'},
              'ok': {r'$ref': r'#/$defs/Anything', 'description': 'all values'},
            },
          }, kind);

          final props = output['properties'] as Map<String, dynamic>;
          expect(props['blocked'], isA<Map>());
          expect(props['blocked'], isNot(isTrue));
          expect(props['blocked'], isNot(isFalse));
          expect(props['ok'], isA<Map>());
          expect(props['ok'], isNot(isTrue));
          expect(props['ok'], isNot(isFalse));
          expect(props['ok']['description'], 'all values');
        }
      },
    );

    test('Google skips refs in discarded tuple items', () {
      Map<String, dynamic> fanout(String next) => {
        'type': 'object',
        'properties': {
          for (var i = 0; i < 10; i++) 'f$i': {r'$ref': '#/\$defs/$next'},
        },
      };

      final schema = <String, dynamic>{
        r'$defs': {
          'A': fanout('B'),
          'B': fanout('C'),
          'C': fanout('D'),
          'D': fanout('E'),
          'E': {'type': 'string'},
          'Payload': {
            'type': 'object',
            'properties': {
              'post': {'type': 'integer'},
              'text': {'type': 'string'},
            },
          },
        },
        'type': 'object',
        'properties': {
          'early': {
            'type': 'array',
            'items': [
              {'type': 'string'},
              {r'$ref': r'#/$defs/A'},
            ],
          },
          'payload': {r'$ref': r'#/$defs/Payload'},
        },
      };

      for (final kind in const [ProviderKind.google]) {
        final output = ToolHandlerService.sanitizeToolParametersForProvider(
          schema,
          kind,
        );
        final payload = output['properties']['payload'] as Map<String, dynamic>;
        expect(payload['type'], 'object', reason: '$kind');
        expect((payload['properties'] as Map).keys.toSet(), {
          'post',
          'text',
        }, reason: '$kind');
        expect((output['properties']['early'] as Map)['items'], {
          'type': 'string',
        });
      }
    });

    test(
      'Google additionalProperties fan-out still advertises payload fields',
      () {
        Map<String, dynamic> fanout(String next) => {
          'type': 'object',
          'properties': {
            for (var i = 0; i < 10; i++) 'f$i': {r'$ref': '#/\$defs/$next'},
          },
        };

        final schema = <String, dynamic>{
          r'$defs': {
            'A': fanout('B'),
            'B': fanout('C'),
            'C': fanout('D'),
            'D': fanout('E'),
            'E': {'type': 'string'},
            'Payload': {
              'type': 'object',
              'properties': {
                'post': {'type': 'integer'},
                'text': {'type': 'string'},
              },
            },
          },
          'type': 'object',
          'additionalProperties': {r'$ref': r'#/$defs/A'},
          'properties': {
            'payload': {r'$ref': r'#/$defs/Payload'},
          },
        };

        final google = ToolHandlerService.sanitizeToolParametersForProvider(
          schema,
          ProviderKind.google,
        );
        expect(google, isNot(contains('additionalProperties')));
        final googlePayload =
            google['properties']['payload'] as Map<String, dynamic>;
        expect(googlePayload['type'], 'object');
        expect((googlePayload['properties'] as Map).keys.toSet(), {
          'post',
          'text',
        });

        for (final kind in const [ProviderKind.openai, ProviderKind.claude]) {
          final output = ToolHandlerService.sanitizeToolParametersForProvider(
            schema,
            kind,
          );
          expect(
            output,
            schema,
            reason: '$kind retains refs at the budget limit',
          );
        }
      },
    );

    test('continues to drop additionalProperties for Google', () {
      final output = ToolHandlerService.sanitizeToolParametersForProvider({
        'type': 'object',
        'additionalProperties': true,
        'properties': {
          'config': {'type': 'object', 'additionalProperties': true},
        },
      }, ProviderKind.google);

      expect(output, isNot(contains('additionalProperties')));
      expect(
        output['properties']['config'],
        isNot(contains('additionalProperties')),
      );
    });
  });

  testWidgets(
    'unknown tool hints respect declarations and same-name MCP routes',
    (tester) async {
      final assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      final settings = SettingsProvider(createBusinessTestPreferences());
      final mcpProvider = _RecordingMcpProvider([]);
      final toolSvc = McpToolService();
      addTearDown(assistants.dispose);
      addTearDown(settings.dispose);
      addTearDown(mcpProvider.dispose);
      addTearDown(toolSvc.dispose);
      await settings.loaded;
      await assistants.loaded;
      final id = await assistants.addAssistant(name: 'Test');
      final assistant = assistants
          .getById(id)!
          .copyWith(
            localToolIds: [LocalToolNames.askUser],
            mcpServerIds: ['srv-id'],
          );
      await assistants.updateAssistant(assistant);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AssistantProvider>.value(value: assistants),
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<McpProvider>.value(value: mcpProvider),
            ChangeNotifierProvider<McpToolService>.value(value: toolSvc),
          ],
          child: const SizedBox.shrink(),
        ),
      );
      final service = ToolHandlerService(
        contextProvider: tester.element(find.byType(SizedBox)),
      );
      const bare = 'ask_user_input';
      final handler = service.buildToolCallHandler(settings, assistant)!;
      final generation = ToolCallCancellation(
        isCancelled: () => false,
        cancelled: Completer<void>().future,
      );
      await tester.runAsync(
        () => generation.runStream(() async* {
          Future<Map<String, dynamic>> errorFor(String name) async {
            final result = ClientToolResult.fromHandler(
              await handler(name, {}),
            );
            final error = jsonDecode(result.content) as Map<String, dynamic>;
            expect(error['type'], 'tool_error');
            expect(error['tool'], name);
            expect(error['error'], 'unknown_tool');
            expect(result.metadata, isNull);
            return error;
          }

          final ask = LocalToolsService.definitionFor(LocalToolNames.askUser);
          const full = LocalToolNames.askUser;
          const responses = {'type': 'function', 'name': full};
          const claude = {
            'name': full,
            'input_schema': {'type': 'object'},
          };
          const gemini = {
            'functionDeclarations': [
              {'name': full},
            ],
          };
          for (final (tool, claudeOAuth, expectedName) in [
            (ask, false, full),
            (responses, false, full),
            (claude, false, full),
            (claude, true, '_$full'),
            (gemini, false, full),
          ]) {
            await RequestImageContext.encodeBody({
              'tools': [tool],
            }, claudeOAuth: claudeOAuth);
            expect(
              (await errorFor(bare))['instruction'],
              contains('`$expectedName`'),
            );
          }
          for (final (tool, choice) in [
            (ask, 'none'),
            (
              ask,
              {
                'type': 'function',
                'function': {'name': 'lookup'},
              },
            ),
            (
              responses,
              {
                'type': 'allowed_tools',
                'mode': 'auto',
                'tools': [
                  {'type': 'function', 'name': 'lookup'},
                ],
              },
            ),
            (claude, {'type': 'tool', 'name': 'lookup'}),
          ]) {
            await RequestImageContext.encodeBody({
              'tools': [tool],
              'tool_choice': choice,
            });
            expect(await errorFor(bare), isNot(contains('instruction')));
          }
          for (final (allowed, shouldHint) in [
            (['lookup'], false),
            ([full], true),
          ]) {
            await RequestImageContext.encodeBody({
              'tools': [gemini],
              'toolConfig': {
                'functionCallingConfig': {
                  'mode': 'ANY',
                  'allowedFunctionNames': allowed,
                },
              },
            });
            expect(
              (await errorFor(bare)).containsKey('instruction'),
              shouldHint,
            );
          }
          for (final name in [
            'missing_tool',
            'builtin_search',
            'read_chat_image',
          ]) {
            expect(await errorFor(name), isNot(contains('instruction')));
          }
          final disabled = ClientToolResult.fromHandler(
            await handler(LocalToolNames.calculate, {}),
          );
          expect(jsonDecode(disabled.content)['error'], 'tool_disabled');
          expect(disabled.content, isNot(contains('MCP')));
          await RequestImageContext.encodeBody({
            'tools': [
              {'googleSearch': <String, dynamic>{}},
            ],
          });
          expect(await errorFor(bare), isNot(contains('instruction')));
          expect(mcpProvider.calls, isEmpty);

          mcpProvider._servers.add(
            McpServerConfig(
              id: 'srv-id',
              enabled: true,
              name: 'Test MCP',
              transport: McpTransportType.http,
              tools: [McpToolConfig(enabled: true, name: bare)],
            ),
          );
          final routes = await service.captureMcpToolRoutes(assistant);
          final definitions = service.buildToolDefinitions(
            settings,
            assistant,
            'openai',
            'gpt',
            false,
            isToolModel: (_, _) => true,
            mcpRouteSnapshot: routes,
          );
          expect(
            definitions.map((tool) => tool['function']['name']),
            containsAll([bare, LocalToolNames.askUser]),
          );
          await RequestImageContext.encodeBody({'tools': definitions});
          final mcpHandler = service.buildToolCallHandler(
            settings,
            assistant,
            mcpRouteSnapshot: routes,
          )!;
          final result = ClientToolResult.fromHandler(
            await mcpHandler(bare, {}),
          );
          expect(result.content, 'srv-id:$bare');
          expect(mcpProvider.calls, [(serverId: 'srv-id', toolName: bare)]);

          mcpProvider._servers.clear();
          final revoked = ClientToolResult.fromHandler(
            await mcpHandler(bare, {}),
          );
          expect(revoked.metadata?['toolPermissionError'], 'tool_disabled');
          expect(jsonDecode(revoked.content), isNot(contains('instruction')));
          expect(mcpProvider.calls, hasLength(1));
        }).drain<void>(),
      );
    },
  );

  group('ToolHandlerService MCP approval identity', () {
    for (final (full, customMcp) in [
      (false, false),
      (true, false),
      (false, true),
      (true, true),
    ]) {
      testWidgets(
        'MCP approval and revocation use conversation scope (full: $full, custom: $customMcp)',
        (tester) async {
          final mcpProvider = _RecordingMcpProvider([
            McpServerConfig(
              id: 'srv-id',
              enabled: true,
              name: 'Test MCP',
              transport: McpTransportType.http,
              tools: [
                McpToolConfig(enabled: true, name: 'echo', needsApproval: true),
              ],
            ),
          ]);
          final assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          final toolSvc = McpToolService();
          final settings = SettingsProvider(createBusinessTestPreferences());
          final approval = ToolApprovalService();
          addTearDown(mcpProvider.dispose);
          addTearDown(assistants.dispose);
          addTearDown(toolSvc.dispose);
          addTearDown(settings.dispose);
          addTearDown(approval.dispose);

          await assistants.loaded;
          await settings.loaded;
          final assistantId = await assistants.addAssistant(name: 'Test');
          await assistants.updateAssistant(
            assistants
                .getById(assistantId)!
                .copyWith(
                  mcpServerIds: customMcp ? const [] : const ['srv-id'],
                  allowConversationMcp: customMcp,
                ),
          );

          final chat = _PermissionChat(
            Conversation(
              id: 'conv-1',
              title: 'Chat',
              assistantId: assistantId,
              mcpServerIds: customMcp ? const ['srv-id'] : const [],
              extras:
                  (full
                          ? ToolPermissionMode.fullAccess
                          : ToolPermissionMode.requestApproval)
                      .applyTo({
                        if (customMcp)
                          ConversationMcpSettings.overrideKey: true,
                      }),
            ),
          );
          addTearDown(chat.dispose);
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<ChatService>.value(value: chat),
                ChangeNotifierProvider<AssistantProvider>.value(
                  value: assistants,
                ),
                ChangeNotifierProvider<McpProvider>.value(value: mcpProvider),
                ChangeNotifierProvider<McpToolService>.value(value: toolSvc),
              ],
              child: const SizedBox.shrink(),
            ),
          );

          final service = ToolHandlerService(
            contextProvider: tester.element(find.byType(SizedBox)),
          );
          final snapshot = await service.captureMcpToolRoutes(
            assistants.getById(assistantId),
            conversationId: 'conv-1',
          );
          expect(snapshot.containsExposedName('echo'), isTrue);
          final handler = service.buildToolCallHandler(
            settings,
            assistants.getById(assistantId),
            approvalService: approval,
            conversationId: 'conv-1',
            mcpRouteSnapshot: snapshot,
          );
          expect(handler, isNotNull);

          final future = handler!('echo', <String, dynamic>{
            'city': 'Seattle',
          }, toolCallId: 'provider-call-99');
          await tester.pump();

          final pending = approval.pendingFor(
            toolCallId: 'provider-call-99',
            conversationId: 'conv-1',
          );
          if (!full) {
            expect(pending, isNotNull);
            expect(pending!.toolName, 'echo');
            expect(pending.conversationId, 'conv-1');
            expect(mcpProvider.calls, isEmpty);

            approval.approve('provider-call-99', conversationId: 'conv-1');
          } else {
            expect(pending, isNull);
          }
          final result = ClientToolResult.fromHandler(await future);
          expect(result.content, 'srv-id:echo');
          expect(
            result.metadata?['toolPermission'],
            full ? 'fullAccess' : isNull,
          );
          expect(mcpProvider.calls, [(serverId: 'srv-id', toolName: 'echo')]);
          Future<Object?> blocked;
          if (full) {
            if (customMcp) {
              chat.conversation = chat.conversation.copyWith(mcpServerIds: []);
            } else {
              mcpProvider._servers.clear();
            }
            blocked = handler('echo', {}, toolCallId: 'disabled');
          } else {
            blocked = handler('echo', {}, toolCallId: 'disabled');
            await tester.pump();
            expect(approval.hasPending, isTrue);
            if (customMcp) {
              chat.conversation = chat.conversation.copyWith(mcpServerIds: []);
            } else {
              mcpProvider._servers.clear();
            }
            approval.approve('disabled', conversationId: 'conv-1');
          }
          final denied = ClientToolResult.fromHandler(await blocked);
          expect(denied.metadata?['toolPermissionError'], 'tool_disabled');
          expect(denied.metadata?['toolPermission'], isNull);
          expect(mcpProvider.calls, hasLength(1));
          expect(approval.hasPending, isFalse);
        },
      );
    }
  });

  group('ToolHandlerService schema overrides', () {
    testWidgets(
      'applies search_web description override and leaves MCP tools unchanged',
      (tester) async {
        final assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        final mcpProvider = McpProvider(
          preferences: createBusinessTestPreferences(),
        );
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(assistants.dispose);
        addTearDown(mcpProvider.dispose);
        addTearDown(settings.dispose);

        await settings.loaded;
        await settings.setToolSchemaOverride(
          SearchToolService.toolName,
          const ToolSchemaOverride(
            description: 'Be conservative about search.',
          ),
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AssistantProvider>.value(
                value: assistants,
              ),
              ChangeNotifierProvider<McpProvider>.value(value: mcpProvider),
              ChangeNotifierProvider<McpToolService>.value(
                value: _StubMcpToolService([
                  McpToolConfig(
                    enabled: true,
                    name: 'echo',
                    description: 'MCP echo',
                  ),
                ]),
              ),
            ],
            child: const SizedBox.shrink(),
          ),
        );

        final service = ToolHandlerService(
          contextProvider: tester.element(find.byType(SizedBox)),
        );
        const assistant = Assistant(
          id: 'a1',
          name: 'Assistant',
          searchEnabled: true,
        );
        final defs = service.buildToolDefinitions(
          settings,
          assistant,
          'openai',
          'gpt',
          false,
          isToolModel: (_, __) => true,
        );

        String nameOf(Map<String, dynamic> d) =>
            (d['function'] as Map)['name'] as String;
        String? descOf(Map<String, dynamic> d) =>
            (d['function'] as Map)['description'] as String?;

        final search = defs.firstWhere(
          (d) => nameOf(d) == SearchToolService.toolName,
        );
        expect(descOf(search), 'Be conservative about search.');

        final echo = defs.firstWhere((d) => nameOf(d) == 'echo');
        expect(descOf(echo), 'MCP echo');
      },
    );
  });
}

class _RecordingMcpProvider extends McpProvider {
  _RecordingMcpProvider(this._servers)
    : super(preferences: createBusinessTestPreferences());

  final List<McpServerConfig> _servers;
  final List<({String serverId, String toolName})> calls = [];

  @override
  List<McpServerConfig> get servers => List.unmodifiable(_servers);

  @override
  Future<void> connect(String id) async {}

  @override
  Future<mcp.CallToolResult?> callTool(
    String serverId,
    String toolName,
    Map<String, dynamic> args,
  ) async {
    calls.add((serverId: serverId, toolName: toolName));
    return mcp.CallToolResult([mcp.TextContent(text: '$serverId:$toolName')]);
  }
}

class _StubMcpToolService extends McpToolService {
  _StubMcpToolService(this._tools);

  final List<McpToolConfig> _tools;

  @override
  List<McpToolConfig> listAvailableToolsForAssistant(
    McpProvider mcpProvider,
    AssistantProvider assistants,
    String? assistantId, {
    Conversation? conversation,
    McpToolRouteSnapshot? routeSnapshot,
    Set<String> reservedNames = const {},
  }) {
    return _tools;
  }
}

class _PermissionChat extends ChatService {
  _PermissionChat(this.conversation);
  Conversation conversation;
  @override
  Conversation? getConversation(String id) =>
      id == conversation.id ? conversation : null;
}

class _RecallChat extends ChatService {
  @override
  bool isTemporaryConversation(String? id) => true;
}
