part of 'local_tools_service.dart';

/// Only the app supplies the snapshot. Never forward model-supplied approval
/// state or keep a native event alive while the user considers the request.
abstract final class CalendarEventChange {
  static const _fields = {
    'title': 'Non-empty event title.',
    'description': 'Notes. Use an empty string to clear.',
    'location': 'Location. Use an empty string to clear.',
    'start': 'New start, ISO-8601 date/date-time or epoch milliseconds.',
    'end': 'New end, same formats as start. All-day end dates are exclusive.',
  };

  static bool handles(String name) =>
      name == LocalToolNames.calendarUpdate ||
      name == LocalToolNames.calendarDelete;

  static Map<String, dynamic> definition(String name) {
    final update = name == LocalToolNames.calendarUpdate;
    return {
      'type': 'function',
      'function': {
        'name': name,
        // Responses must not turn omitted patch fields into required inputs.
        if (update) 'strict': false,
        'description': update
            ? 'Edit a single non-recurring calendar event. Include only fields to change. '
                  'Omitted fields, including end time and reminders, are preserved. '
                  'Supply both start and end when moving an event. ${LocalToolsService._deviceTimezoneHint()}'
            : 'Delete a single non-recurring calendar event. Always requires explicit user confirmation.',
        'parameters': {
          'type': 'object',
          'required': ['event_id'],
          'properties': {
            'event_id': {
              'type': 'string',
              'description':
                  'Exact id from calendar_query or event_id from calendar_create. Never guess.',
            },
            if (update) ...{
              for (final field in _fields.entries)
                field.key: {'type': 'string', 'description': field.value},
              'all_day': {
                'type': 'boolean',
                'description': 'Whether this is an all-day event.',
              },
              'reminders': {
                'type': 'array',
                'items': {'type': 'integer', 'minimum': 0, 'maximum': 40320},
                'maxItems': 5,
                'description':
                    'Replace notification reminders with minutes before start. Use [] to clear.',
              },
            },
          },
        },
      },
    };
  }

  static Future<String> run(
    ToolCallPermission permission,
    Map<String, dynamic> args,
  ) async {
    permission.check();
    final name = permission.toolName;
    final deleting = name == LocalToolNames.calendarDelete;
    final rawId = args['event_id'];
    final id = rawId is String || rawId is int ? rawId.toString().trim() : '';
    try {
      if (id.isEmpty || !handles(name)) {
        throw const FormatException(
          'Provide the exact event_id from calendar_query or calendar_create.',
        );
      }
      final patch = Map<String, dynamic>.of(args)..remove('event_id');
      if (deleting ? patch.isNotEmpty : patch.isEmpty) {
        throw FormatException(
          deleting
              ? 'Only event_id is allowed.'
              : 'Specify at least one field to change.',
        );
      }
      for (final MapEntry(:key, :value) in patch.entries) {
        if (_fields.containsKey(key) && value is String) {
          if (key == 'title' && value.trim().isEmpty) {
            throw const FormatException('The title must not be blank.');
          }
        } else if (key == 'reminders' &&
            value is List &&
            value.length <= 5 &&
            value.every((v) => v is int && v >= 0 && v <= 40320)) {
          patch[key] = value.toSet().toList();
        } else if (key != 'all_day' || value is! bool) {
          throw FormatException('Invalid or unknown calendar field: $key.');
        }
      }
      final snapshot = await LocalToolsService._invokeDeviceTool(
        'getCalendarEvent',
        {'event_id': id},
      );
      final event = jsonDecode(snapshot) as Map<String, dynamic>;
      if (event.containsKey('error')) return snapshot;
      if (event['id'].toString() != id || event['recurring'] != false) {
        return jsonEncode({
          'error': 'INVALID_EVENT',
          'message':
              'Query the calendar again and select a non-recurring event.',
        });
      }
      if (patch.containsKey('reminders') &&
          event['has_other_reminders'] == true) {
        throw const FormatException(
          'This event has special reminders. Edit them in the calendar app.',
        );
      }
      if (patch.keys.any(const {'start', 'end', 'all_day'}.contains)) {
        _normalizeRange(event, patch);
      }
      if (permission.approvals?.isPending(
            permission.toolCallId,
            conversationId: permission.conversationId,
          ) ==
          true) {
        throw const ToolPermissionException(
          'call_id_conflict',
          'Another call is awaiting approval.',
        );
      }
      await permission.authorize(
        needed: true,
        allowFullAccess: !deleting,
        arguments: {'event': event, 'changes': patch},
      );
      permission.checkAuthorized();
      return await LocalToolsService._invokeDeviceTool(
        deleting ? 'deleteCalendarEvent' : 'updateCalendarEvent',
        {'event_id': id, 'expected': snapshot, if (!deleting) 'changes': patch},
      );
    } on FormatException catch (e) {
      return jsonEncode({'error': 'INVALID_ARGUMENT', 'message': e.message});
    }
  }

  // Send absolute instants for timed events and civil dates for all-day ones.
  // The native implementations only need to translate them to storage format.
  static void _normalizeRange(
    Map<String, dynamic> event,
    Map<String, dynamic> patch,
  ) {
    final wasAllDay = event['all_day'] as bool;
    final allDay = (patch['all_day'] as bool?) ?? wasAllDay;
    final start = _parseTime(patch['start'] ?? event['start']);
    var end = _parseTime(patch['end'] ?? event['end']);
    if (allDay) {
      final first = DateTime(start.year, start.month, start.day);
      final last = DateTime(end.year, end.month, end.day);
      end = !wasAllDay && !patch.containsKey('end') && end != last
          ? DateTime(end.year, end.month, end.day + 1)
          : last;
      if (!first.isBefore(end)) {
        throw const FormatException(
          'The all-day end date must be after the start date.',
        );
      }
    } else if (!start.isBefore(end)) {
      throw const FormatException('The end must be later than the start.');
    }
    for (final (key, time) in [('start', start), ('end', end)]) {
      if (patch.containsKey(key) || wasAllDay != allDay) {
        patch[key] = allDay
            ? time.toIso8601String().substring(0, 10)
            : time.toUtc().toIso8601String();
      }
    }
  }

  static DateTime _parseTime(String raw) {
    final text = raw.trim();
    final millis = int.tryParse(text, radix: 10);
    if (millis != null &&
        millis >= -62135596800000 &&
        millis <= 253402300799999) {
      return DateTime.fromMillisecondsSinceEpoch(millis);
    }
    // DateTime.parse accepts overflowing calendar components such as Feb 30.
    final parts = RegExp(
      r'^(\d{4})-(\d\d)-(\d\d)(?:[ T]([01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?(?:[zZ]|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?)?$',
    ).firstMatch(text);
    final date = DateTime.tryParse(text);
    if (parts != null && date != null) {
      final civil = DateTime.utc(
        int.parse(parts[1]!),
        int.parse(parts[2]!),
        int.parse(parts[3]!),
      );
      if (civil.toIso8601String().startsWith(text.substring(0, 10))) {
        return date.toLocal();
      }
    }
    throw const FormatException(
      'Use a valid ISO-8601 date or date-time, or epoch milliseconds.',
    );
  }
}
