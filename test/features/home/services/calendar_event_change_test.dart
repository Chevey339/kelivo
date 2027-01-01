import 'dart:convert';

import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_api.dart'
    show toResponsesToolsFormat;
import 'package:Kelivo/features/home/services/local_tools_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _update = LocalToolNames.calendarUpdate;
const _delete = LocalToolNames.calendarDelete;
const _channel = MethodChannel('app.device_tools');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late ToolApprovalService approvals;
  late ToolPermissionMode mode;
  late Map<String, dynamic> event;
  late List<(String, Map<String, dynamic>)> calls;

  ToolCallPermission permission(String name) => ToolCallPermission(
    toolName: name,
    toolCallId: 'call',
    conversationId: 'chat',
    readState: () => ToolPermissionState(mode: mode),
    approvals: approvals,
  );

  setUp(() {
    calls = [];
    approvals = ToolApprovalService();
    mode = ToolPermissionMode.requestApproval;
    event = {
      'id': 7,
      'title': 'Lunch',
      'start': '2026-12-24T12:00:00',
      'end': '2026-12-24T13:00:00',
      'all_day': false,
      'recurring': false,
      'reminders': [10],
      'location': 'Cafe',
      'description': 'Private',
    };
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add((call.method, jsonDecode(call.arguments as String)));
      if (call.method == 'getCalendarEvent') return jsonEncode(event);
      return '{"success":true}';
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    approvals.cancelAll();
    approvals.dispose();
  });

  testWidgets('mobile calendars are opt-in and have separate schemas', (
    tester,
  ) async {
    const assistant = Assistant(
      id: 'a',
      name: 'A',
      localToolIds: [LocalToolNames.calendarCreate],
    );
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final ids = LocalToolsService.buildToolDefinitions(
      assistant: assistant.copyWith(localToolIds: LocalToolNames.calendarTools),
      supportsTools: true,
    ).map((t) => t['function']['name']);
    expect(ids, mobile ? LocalToolNames.calendarTools : isEmpty);
    expect(
      LocalToolsService.buildToolDefinitions(
        assistant: assistant,
        supportsTools: true,
      ),
      hasLength(mobile ? 1 : 0),
    );
    final definitions = LocalToolsService.definitions;
    expect(
      toResponsesToolsFormat([definitions[_update]!]).single['strict'],
      isFalse,
    );
    expect(definitions[_delete]!['function']['parameters']['properties'].keys, [
      'event_id',
    ]);
    expect(definitions[_update]!['function']['parameters']['required'], [
      'event_id',
    ]);
    expect(
      definitions[LocalToolNames
          .calendarCreate]!['function']['parameters']['properties'],
      isNot(contains('event_id')),
    );
  }, variant: TargetPlatformVariant.all());

  test(
    'preview is device data and only explicitly edited fields are written',
    () async {
      final args = {
        'event_id': 7,
        'location': '',
        'reminders': [5, 5, 0],
      };
      final result = CalendarEventChange.run(permission(_update), args);
      await Future<void>.delayed(Duration.zero);
      expect(calls.single.$1, 'getCalendarEvent');
      expect(calls.single.$2, {'event_id': '7'});
      final request = approvals.pendingRequests.single;
      expect(request.arguments['event'], event);
      expect(request.arguments['changes'], {
        'location': '',
        'reminders': [5, 0],
      });
      args['location'] = 'changed after preview';
      approvals.approve('call', conversationId: 'chat');
      expect(jsonDecode(await result), {'success': true});
      expect(calls.last.$1, 'updateCalendarEvent');
      expect(calls.last.$2, {
        'event_id': '7',
        'expected': jsonEncode(event),
        'changes': {
          'location': '',
          'reminders': [5, 0],
        },
      });
    },
  );

  test(
    'full access edits automatically, but each deletion waits for a person',
    () async {
      mode = ToolPermissionMode.fullAccess;
      event['id'] = 'ios-uuid';
      await CalendarEventChange.run(permission(_update), {
        'event_id': 'ios-uuid',
        'title': 'Lunch 2',
      });
      expect(calls.last.$2['changes'], {'title': 'Lunch 2'});
      expect(approvals.hasPending, isFalse);
      final delete = CalendarEventChange.run(permission(_delete), {
        'event_id': 'ios-uuid',
      });
      await Future<void>.delayed(Duration.zero);
      expect(approvals.pendingRequests.single.allowFullAccess, isFalse);
      expect(calls.last.$1, 'getCalendarEvent');
      approvals.approve('call', conversationId: 'chat');
      expect(jsonDecode(await delete), {'success': true});
      expect(calls.last.$1, 'deleteCalendarEvent');
      expect(calls.last.$2['expected'], jsonEncode(event));
    },
  );

  test(
    'switching to full access cannot release a pending deletion or share its approval',
    () async {
      final first = CalendarEventChange.run(permission(_delete), {
        'event_id': '7',
      });
      await Future<void>.delayed(Duration.zero);
      mode = ToolPermissionMode.fullAccess;
      approvals.approveConversationTools(conversationId: 'chat');
      expect(approvals.hasPending, isTrue);
      event['id'] = 8;
      await expectLater(
        CalendarEventChange.run(permission(_delete), {'event_id': 8}),
        throwsA(
          isA<ToolPermissionException>().having(
            (e) => e.code,
            'code',
            'call_id_conflict',
          ),
        ),
      );
      approvals.deny('call', conversationId: 'chat');
      await expectLater(first, throwsA(isA<ToolPermissionException>()));
      expect(calls.map((e) => e.$1), everyElement('getCalendarEvent'));
    },
  );

  test(
    'invalid patches never reach native code, including injected approval data',
    () async {
      for (final fields in <Map<String, dynamic>>[
        {},
        {'title': ' '},
        {'location': null},
        {'all_day': 'false'},
        {
          'reminders': [null],
        },
        {
          'reminders': [-1],
        },
        {'reminders': 'bad'},
        {
          'reminders': [1, 2, 3, 4, 5, 6],
        },
        {'expected': '{}'},
      ]) {
        final result = await CalendarEventChange.run(permission(_update), {
          'event_id': 7,
          ...fields,
        });
        expect(jsonDecode(result)['error'], 'INVALID_ARGUMENT');
      }
      expect(
        jsonDecode(
          await CalendarEventChange.run(permission(_delete), {
            'event_id': '7',
            'title': 'spoof',
          }),
        )['error'],
        'INVALID_ARGUMENT',
      );
      expect(calls, isEmpty);
    },
  );

  test(
    'missing, recurring, unsupported alarm and invalid range never prompt or write',
    () async {
      for (final fields in [
        {'start': '2026-12-24T14:00'},
        {'end': '2027-02-30'},
        {'all_day': true, 'end': '2026-12-24'},
      ]) {
        final result = await CalendarEventChange.run(permission(_update), {
          'event_id': '7',
          ...fields,
        });
        expect(jsonDecode(result)['error'], 'INVALID_ARGUMENT');
      }
      event['has_other_reminders'] = true;
      expect(
        jsonDecode(
          await CalendarEventChange.run(permission(_update), {
            'event_id': 7,
            'reminders': [],
          }),
        )['error'],
        'INVALID_ARGUMENT',
      );
      event['recurring'] = true;
      expect(
        jsonDecode(
          await CalendarEventChange.run(permission(_delete), {'event_id': 7}),
        )['error'],
        'INVALID_EVENT',
      );
      event = {
        'error': 'EVENT_NOT_FOUND',
        'message': 'Run calendar_query again.',
      };
      expect(
        jsonDecode(
          await CalendarEventChange.run(permission(_delete), {'event_id': 7}),
        ),
        event,
      );
      expect(approvals.hasPending, isFalse);
      expect(calls.map((e) => e.$1), everyElement('getCalendarEvent'));
    },
  );

  test(
    'round trips all-day boundaries and normalizes offset times without changing the other endpoint',
    () async {
      mode = ToolPermissionMode.fullAccess;
      await CalendarEventChange.run(permission(_update), {
        'event_id': 7,
        'all_day': true,
      });
      expect(calls.last.$2['changes'], {
        'all_day': true,
        'start': '2026-12-24',
        'end': '2026-12-25',
      });
      await CalendarEventChange.run(permission(_update), {
        'event_id': 7,
        'start': '2026-12-22T18:20:00+08:00',
      });
      expect(calls.last.$2['changes'], {'start': '2026-12-22T10:20:00.000Z'});
    },
  );
}
