import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/workspace/workspace_tool_preview.dart';

void main() {
  test('a shell call is readable while it is still being written', () {
    const description = '安装 pandas 和 matplotlib';
    const command = 'pip install -q pandas';
    final full = jsonEncode({'description': description, 'command': command});
    final titles = <String?>[];
    final commands = <String?>[];
    for (var i = 0; i <= full.length; i++) {
      final preview = workspaceToolPreviewArguments(
        'shell',
        full.substring(0, i),
      );
      final title = preview?['description'] as String?;
      final typed = preview?['command'] as String?;
      if (titles.isEmpty || titles.last != title) titles.add(title);
      if (commands.isEmpty || commands.last != typed) commands.add(typed);
      // The command only starts once the description is complete.
      if (typed != null) expect(title, description);
    }
    expect(titles.first, isNull);
    expect(titles.last, description);
    expect(commands.first, isNull);
    expect(commands.last, command);
    // Both only ever grow.
    for (final seen in [titles, commands]) {
      for (var i = 2; i < seen.length; i++) {
        expect(seen[i], startsWith(seen[i - 1]!));
      }
    }
  });

  test('escapes are decoded and never shown half-written', () {
    final full = jsonEncode({
      'description': 'Say "hi"\n\u{1F600} done \\ ok',
      'command': 'echo hi',
    }).replaceFirst('\u{1F600}', r'\ud83d\ude00');
    for (var i = 0; i <= full.length; i++) {
      final title =
          workspaceToolPreviewArguments(
                'shell',
                full.substring(0, i),
              )?['description']
              as String?;
      if (title == null) continue;
      expect('Say "hi"\n\u{1F600} done \\ ok', startsWith(title));
    }
  });

  test('a path is shown only once it is complete', () {
    expect(
      workspaceToolPreviewArguments('read_file', '{"path":"/workspace/sal'),
      isNull,
    );
    expect(
      workspaceToolPreviewArguments(
        'write_file',
        '{ "path" : "/workspace/analyze.py", "content": "import pandas',
      ),
      {'path': '/workspace/analyze.py'},
    );
    expect(
      workspaceToolPreviewArguments(
        'grep',
        '{"ignore_case":true,"limit":20,"pattern":"退货","path":"/work',
      ),
      {'pattern': '退货'},
    );
  });

  test('other tools, nested values and malformed input yield nothing', () {
    expect(
      workspaceToolPreviewArguments('search_web', '{"query":"x"}'),
      isNull,
    );
    expect(workspaceToolPreviewArguments('shell', ''), isNull);
    expect(workspaceToolPreviewArguments('shell', '["description"'), isNull);
    expect(
      workspaceToolPreviewArguments(
        'shell',
        '{"env":{"description":"no"},"description":"yes"}',
      ),
      isNull,
    );
    expect(
      workspaceToolPreviewArguments(
        'shell',
        '{"command":"ls","description":"列出文件"}',
      ),
      {'command': 'ls', 'description': '列出文件'},
    );
  });
}
