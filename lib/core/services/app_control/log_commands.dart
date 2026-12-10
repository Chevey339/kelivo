part of 'app_control_service.dart';

const _logFiles = {
  'requests': 'logs.txt',
  'context': 'context_logs.txt',
  'app': 'flutter_logs.txt',
};

extension _LogCommands on AppControlService {
  Future<ClientToolResult> _log(
    AppCommand c,
    ToolCallPermission permission,
  ) async {
    final action = c.spec.action;
    final kind = (action == 'clear'
        ? c.target
        : action == 'request'
        ? 'requests'
        : action)!;
    final base = _logFiles[kind];
    if (base == null) {
      throw const ControlError('Choose requests, context or app.');
    }
    final logs = Directory(
      p.join((await AppDirectories.getContentDirectory()).path, 'logs'),
    );
    permission.check();
    final archivePattern = RegExp(
      '^${p.basenameWithoutExtension(base)}_'
      r'\d{4}-\d{2}-\d{2}(?:_\d+)?\.txt$',
    );
    final files = await logs.exists()
        ? await logs
              .list(followLinks: false)
              .where(
                (f) =>
                    f is File &&
                    (p.basename(f.path) == base ||
                        archivePattern.hasMatch(p.basename(f.path))),
              )
              .cast<File>()
              .toList()
        : <File>[];
    if (action == 'clear') {
      if (files.isEmpty) return _result(c, 'No log files to clear.');
      await permission.authorize(
        needed: true,
        arguments: {
          'object': 'log',
          'action': 'clear',
          'target': kind,
          'effects': ['delete'],
          'detail': '${files.length} files',
          'command': 'kelivo log clear $kind',
        },
      );
      for (final f in files) {
        permission.checkAuthorized();
        if (await FileSystemEntity.type(f.path, followLinks: false) !=
            FileSystemEntityType.file) {
          continue;
        }
        permission.checkAuthorized();
        // Truncate the active file in place so its append-mode logger retains its handle.
        if (p.basename(f.path) == base) {
          await f.writeAsBytes(const []);
        } else {
          await f.delete();
        }
      }
      return _result(c, 'Cleared $kind logs.');
    }
    final enabled = switch (kind) {
      'requests' => settings.requestLogEnabled,
      'app' => settings.flutterLogEnabled,
      _ => settings.contextLogEnabled,
    };
    final names = files.map((f) => p.basename(f.path)).sorted((a, b) {
      if (a == base || b == base) return a == base ? -1 : 1;
      return compareNatural(b, a);
    });
    final selected = c.options['file'] as String? ?? names.firstOrNull;
    if (selected != null && !names.contains(selected)) {
      throw const ControlError(
        'Log file not found. Start with the latest page.',
      );
    }
    final older = names.elementAtOrNull(names.indexOf(selected ?? '') + 1);
    final output = selected == null
        ? 'No recorded entries.'
        : await _readLogOffThread(
            p.join(logs.path, selected),
            c,
            conversationId,
            _logSecrets(),
            older,
          );
    permission.check();
    final status = enabled
        ? 'on'
        : 'off. Enable with kelivo settings set logging --$kind true, then repeat the operation';
    return _result(
      c,
      '$kind logging: $status\n${selected == null ? '' : 'File: $selected\n'}$output',
    );
  }

  List<String> _logSecrets() {
    final known = <String?>{};
    final sensitiveName = RegExp(
      r'api.?keys?$|secret|password|credential|authorization|^env$|headers$|token$|private_key$',
      caseSensitive: false,
    );
    void collect(Object? value, [bool sensitive = false]) {
      if (value is String && sensitive) known.add(value);
      if (value is Map) {
        for (final e in value.entries) {
          collect(
            e.value,
            sensitive || sensitiveName.hasMatch(e.key.toString()),
          );
        }
      } else if (value is Iterable) {
        for (final item in value) {
          collect(item, sensitive);
        }
      }
    }

    // Read just credential fields. Model catalogs and discovered MCP schemas can be large.
    for (final v in settings.providerConfigs.values) {
      known.addAll([
        v.apiKey,
        v.proxyPassword,
        v.oauthCredentials?.accessToken,
        v.oauthCredentials?.refreshToken,
        for (final k in v.apiKeys ?? const <ApiKeyConfig>[]) k.key,
        for (final h in [...v.customHeaders, ...v.balanceHeaders]) h['value'],
      ]);
      final account = v.serviceAccountJson;
      if (account != null && account.isNotEmpty) {
        known.add(account);
        try {
          collect(jsonDecode(account));
        } on FormatException {
          /* Plain values are already covered. */
        }
      }
    }
    for (final v in settings.searchServices) {
      collect(v.toJson());
    }
    for (final v in settings.ttsServices) {
      collect(v.toJson());
    }
    for (final v in settings.asrServices) {
      collect(v.toJson());
    }
    for (final v in mcp.servers) {
      known.addAll([
        ...v.env.values,
        ...v.headers.values,
        v.oauth?.accessToken,
        v.oauth?.refreshToken,
        v.oauth?.clientSecret,
        v.oauthClient?.clientSecret,
      ]);
    }
    return known
        .whereType<String>()
        .where((s) => s.length >= 3)
        .sorted((a, b) => b.length.compareTo(a.length));
  }
}

Future<String> _readLogOffThread(
  String path,
  AppCommand c,
  String conversation,
  List<String> secrets,
  String? older,
) => Isolate.run(() => _readControlLog(path, c, conversation, secrets, older));

Future<String> _readControlLog(
  String path,
  AppCommand c,
  String conversation,
  List<String> secrets,
  String? older,
) async {
  final file = File(path);
  if (await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.file) {
    return 'File changed. Refresh the latest page.';
  }
  final limit = c.options['last'] as int? ?? 10;
  final before = c.options['before'] as int?;
  const cap = 8192;
  String clean(String text) {
    for (final key in secrets) {
      text = text.replaceAll(key, '[redacted]');
    }
    return LogRedactor.redactBody(LogRedactor.redactText(text));
  }

  String nextPage(int? position) {
    if (position != null && position > 0) {
      return 'Next: --file ${p.basename(path)} --before $position';
    }
    return older == null ? 'End of log.' : 'Next: --file $older';
  }

  if (c.spec.action == 'app') {
    final reader = await ReverseLogReader.open(file, end: before);
    try {
      final lines = <String>[];
      while (lines.length < limit && reader.position > 0) {
        final line = await reader.readLine(maxBytes: 1024 * 1024);
        if (line == null) break;
        final text = utf8.decode(line.bytes, allowMalformed: true);
        if (text.isNotEmpty) {
          lines.add(AppControlService._clip(clean(text), 512));
        }
      }
      return '${AppControlService._clip(lines.join("\n"), cap)}\n${nextPage(reader.position)}';
    } finally {
      await reader.close();
    }
  }
  if (c.spec.action == 'context') {
    final part = c.options['part'], at = c.options['at'];
    final page = await ContextLogTailReader.readPage(
      file: file,
      cursor: ContextLogTailCursor(position: before),
      limit: limit,
      include: (s) =>
          s.conversationId == (c.options['conversation'] ?? conversation) &&
          (at == null || s.timestamp.toIso8601String() == at),
      maxLineBytes: 4 * 1024 * 1024,
    );
    if (part != null && at == null) {
      throw const ControlError(
        'Specify --at <timestamp> and --part <source> from the overview.',
      );
    }
    final out = <String>[];
    for (final s in page.snapshots) {
      final segments = s.messages.expand((m) => m.segments);
      if (part != null) {
        var left = cap;
        for (final segment in segments.where((s) => s.source.name == part)) {
          if (left <= 0) break;
          final snippet = AppControlService._clip(clean(segment.text), left);
          out.add(snippet);
          left -= snippet.length + 1;
        }
      } else {
        final totals = <String, int>{};
        for (final seg in segments) {
          totals.update(
            seg.source.name,
            (n) => n + seg.tokens,
            ifAbsent: () => seg.tokens,
          );
        }
        out.add(
          '${s.timestamp.toIso8601String()} · ${clean(s.model)} · ${s.totalTokens} estimated tokens\n${totals.entries.map((e) => "${e.key} ${e.value}").join(", ")}',
        );
      }
    }
    return '${out.isEmpty ? "No matching entries in this page." : out.join("\n")}\n${nextPage(page.cursor.position)}';
  }
  final detail = c.spec.action == 'request';
  final end = detail ? int.tryParse(c.target ?? '') : before;
  if (detail && (end == null || end <= 0)) {
    throw const ControlError('Use the byte-offset id shown by log requests.');
  }
  // Include a bounded look-ahead so interleaved responses just beyond a list
  // cursor are still associated with the start of the older request.
  const window = 256 * 1024;
  var scanEnd = end;
  var lookAhead = 0;
  if (!detail && before != null) {
    final size = await file.length();
    if (before > size) {
      throw const ControlError('Log changed. Refresh the list.');
    }
    lookAhead = (size - before).clamp(0, window);
    scanEnd = before + lookAhead;
  }
  final page = await RequestLogTailReader.readPage(
    path: path,
    cursor: RequestLogTailCursor(position: scanEnd),
    beforeStart: detail ? null : before,
    maxBytes: detail ? 2 * 1024 * 1024 : window + lookAhead,
    limit: 50,
    maxLineBytes: 2 * 1024 * 1024,
  );
  if (detail) {
    final item = page.items.firstWhereOrNull((r) => r.end == end);
    if (item == null) {
      throw const ControlError(
        'Request not found in the current log. Refresh the list.',
      );
    }
    final part = c.options['part'] ?? 'summary';
    if (part == 'summary') return _logSummary(item, clean);
    if (item.start == null || item.end - item.start! > 2 * 1024 * 1024) {
      throw const ControlError(
        'This request exceeds the bounded detail window. Open it in the log viewer.',
      );
    }
    final e = await RequestLogTailReader.readDetail(
      path: path,
      item: item,
      elide: true,
    );
    Map<String, String> headers(Map<String, dynamic>? values) =>
        LogRedactor.redactHeaders({
          for (final e in (values ?? {}).entries)
            e.key.toString(): e.value.toString(),
        });
    final body = switch (part) {
      'request' => e.requestBody,
      'response' => e.responseBody,
      'headers' => jsonEncode({
        'request': headers(e.requestHeaders),
        'response': headers(e.responseHeaders),
      }),
      _ => null,
    };
    return AppControlService._clip(clean(body ?? '(empty)'), cap);
  }
  final items = page.items
      .where(
        (r) =>
            r.start != null &&
            (before == null || r.start! < before) &&
            (c.options['host'] == null ||
                r.entry.uri?.host == c.options['host']) &&
            (c.options['failed'] != true || r.entry.hasError),
      )
      .sorted((a, b) => b.start!.compareTo(a.start!))
      .take(limit);
  final group = c.options['group'];
  final lines = group == null
      ? items.map((r) => _logSummary(r, clean))
      : groupBy(
          items,
          (r) => group == 'host' ? r.entry.uri?.host : r.entry.statusCode,
        ).entries.map((e) => '${e.key}: ${e.value.length}');
  // When the output limit is smaller than the scanned page, resume before the
  // oldest displayed event, so matching summaries in between are not skipped.
  final next = items.length == limit ? items.last.start : page.cursor.position;
  return '${lines.isEmpty ? "No matching requests in this page." : lines.join("\n")}\n${nextPage(next)}';
}

String _logSummary(RequestLogItem item, String Function(String) clean) {
  final e = item.entry;
  final url = e.uri;
  final safeUrl = url == null
      ? ''
      : url
            .replace(userInfo: '', query: '', fragment: '')
            .toString()
            .split('?')
            .first;
  final reason = e.hasError && e.errors.isNotEmpty
      ? e.errors.first.split('\n').first
      : '';
  return '#${item.end} ${e.startedAt?.toIso8601String() ?? ""} ${e.method ?? ""} ${clean(safeUrl)} ${e.statusCode ?? "pending"} ${e.duration?.inMilliseconds ?? 0}ms ${AppControlService._clip(clean(reason), 130)}';
}
