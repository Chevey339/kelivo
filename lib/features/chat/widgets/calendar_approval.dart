part of 'chat_message_widget.dart';

/// Always show the device's event and the proposed edits, even when normal
/// result summaries are hidden. Shared by the chat and its subtask rows.
Widget _calendarApproval(
  BuildContext context,
  ToolApprovalRequest request, {
  bool showAction = false,
}) {
  final l = AppLocalizations.of(context)!;
  final event = request.arguments['event'] as Map;
  final changes = request.arguments['changes'] as Map;
  final fg = chatSurfaceForegroundPalette(context);

  // Local clock times can repeat when daylight saving time ends.
  final times = <String, DateTime>{
    for (final source in [event, changes])
      for (final key in ['start', 'end'])
        if (source[key] case final String text when text.contains('T'))
          if (DateTime.tryParse(text) case final time?) text: time.toLocal(),
  };
  final showOffset =
      times.values.map((time) => time.timeZoneOffset).toSet().length > 1;

  String value(String key, Object? raw) {
    if (raw is List) return raw.isEmpty ? '—' : raw.join(', ');
    if (raw is bool) {
      return raw ? l.calendarApprovalAllDay : l.calendarApprovalTimed;
    }
    final text = raw?.toString() ?? '';
    if (text.isEmpty) return '—';
    if (key == 'start' || key == 'end') {
      final time = times[text];
      if (time != null) {
        final local = DateFormat(
          time.second == 0 ? 'yyyy-MM-dd HH:mm' : 'yyyy-MM-dd HH:mm:ss',
        ).format(time);
        return showOffset
            ? '$local UTC${LocalToolsService.utcOffset(time)}'
            : local;
      }
    }
    return UnicodeSanitizer.sanitize(text);
  }

  final fields = {
    'title': l.calendarApprovalTitle,
    'location': l.calendarApprovalLocation,
    'description': l.calendarApprovalDescription,
    'all_day': '',
    'start': l.calendarApprovalStart,
    'end': l.calendarApprovalEnd,
    'reminders': l.calendarApprovalReminders,
  };
  final allDay = event['all_day'] == true;
  final lines = [
    [
      if (showAction) localToolTitle(l, request.toolName),
      value('title', event['title']),
      if (event['calendar'] != '') value('calendar', event['calendar']),
    ].join(' · '),
    [
      if (allDay) l.calendarApprovalAllDay,
      '${value('start', event['start'])} – ${value('end', event['end'])}',
    ].join(' · '),
    for (final MapEntry(:key, value: label) in fields.entries)
      if (changes.containsKey(key))
        [
          if (label.isNotEmpty) label,
          '${value(key, event[key])} → ${value(key, changes[key])}',
        ].join('  '),
    if (allDay || changes['all_day'] == true) l.calendarApprovalEndExclusive,
  ];
  return Text(
    lines.join('\n'),
    style: TextStyle(fontSize: 12, height: 1.5, color: fg.body),
  );
}
