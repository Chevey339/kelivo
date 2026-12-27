import 'dart:convert';

import '../logging/log_redactor.dart';
import '../mcp/stdio_arguments.dart';

typedef Fields = Map<String, dynamic>;
typedef AppTargetResolver =
    Set<String>? Function(String domain, String name, String? parent);

class ControlError implements Exception {
  const ControlError(this.message, [this.code = 'invalid_arguments']);
  final String message;
  final String code;
  @override
  String toString() => '$code: $message';
}

enum ValueKind {
  text,
  boolean,
  integer,
  decimal,
  choice,
  list,
  json,
  flag,
  url,
  color,
}

class ControlOption {
  const ControlOption(
    this.help, {
    this.kind = ValueKind.text,
    this.key,
    this.values = const [],
    this.min,
    this.max,
    this.secret = false,
    this.repeat = false,
  });
  final String help;
  final ValueKind kind;
  final String? key;
  final List<String> values;
  final num? min, max;
  final bool secret, repeat;

  dynamic parse(String name, Object? raw) {
    final s = raw is String ? raw : jsonEncode(raw);
    final v = switch (kind) {
      ValueKind.boolean || ValueKind.flag => bool.tryParse(s),
      ValueKind.integer => int.tryParse(s),
      ValueKind.decimal => double.tryParse(s),
      ValueKind.choice => values.contains(s) ? s : null,
      ValueKind.list =>
        raw is List
            ? raw
            : s
                  .split(',')
                  .map((v) => v.trim())
                  .where((v) => v.isNotEmpty)
                  .toList(),
      ValueKind.json => raw is String ? _json(s) : raw,
      ValueKind.url => _url(s),
      ValueKind.color =>
        RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)
            ? int.parse('ff${s.substring(1)}', radix: 16)
            : null,
      ValueKind.text => raw is String ? s : null,
    };
    if (v == null ||
        v is num &&
            (!v.isFinite ||
                min != null && v < min! ||
                max != null && v > max!)) {
      throw ControlError('Invalid --$name. $help');
    }
    if (v is List && kind == ValueKind.list && !v.every((e) => e is String)) {
      throw ControlError('--$name expects a list of strings.');
    }
    return v;
  }

  static dynamic _json(String s) {
    try {
      return jsonDecode(s);
    } on FormatException {
      throw const ControlError('Expected valid JSON.');
    }
  }

  static String? _url(String s) {
    final u = Uri.tryParse(s);
    return u != null &&
            ['http', 'https'].contains(u.scheme) &&
            u.host.isNotEmpty &&
            u.userInfo.isEmpty &&
            !u.hasQuery &&
            !u.hasFragment
        ? s
        : null;
  }
}

const nameOption = ControlOption('Display name.');
const enabledOption = ControlOption(
  'true or false. Default true.',
  kind: ValueKind.boolean,
);
const secretOption = ControlOption(
  'Write-only credential. An empty quoted string clears it. Replacing an existing credential requires approval.',
  secret: true,
);
const urlOption = ControlOption(
  'HTTP(S) endpoint without embedded credentials, query or fragment.',
  kind: ValueKind.url,
);
const inputOption = ControlOption(
  'JSON array of up to 100 entries. Use - to read input.',
  kind: ValueKind.json,
);
const fileOption = ControlOption('A text file inside the bound workspace.');
const bookOption = ControlOption('Parent world book name or id.');
const assistantOption = ControlOption(
  'Assistant name or id. Defaults to the calling assistant.',
);
const chatModelOption = ControlOption(
  'Enabled chat model as provider-id::model-id. Empty inherits the default.',
);
const lastOption = ControlOption(
  'Number of recent results, 1–50. Default 10.',
  kind: ValueKind.integer,
  min: 1,
  max: 50,
);
const beforeOption = ControlOption(
  'Byte cursor returned by the previous page.',
  kind: ValueKind.integer,
  min: 0,
);
const logFileOption = ControlOption(
  'Log filename from the previous page. Defaults to the latest file.',
);
const pageOptions = {
  'last': lastOption,
  'before': beforeOption,
  'file': logFileOption,
};
const providerFields = {
  'multi-key': ControlOption(
    'Use the configured key rotation pool.',
    kind: ValueKind.boolean,
    key: 'multiKeyEnabled',
  ),
  'name': nameOption,
  'enabled': enabledOption,
  'type': ControlOption(
    'API type. Default openai. llamacpp discovers models automatically.',
    kind: ValueKind.choice,
    values: ['openai', 'google', 'claude', 'llamacpp'],
    key: 'providerType',
  ),
  'base-url': ControlOption(
    'API endpoint. Changing an existing address requires approval.',
    kind: ValueKind.url,
    key: 'baseUrl',
  ),
  'api-key': ControlOption('Write-only API key.', key: 'apiKey', secret: true),
};
const bookFields = {
  'name': nameOption,
  'description': ControlOption('Book description.'),
  'enabled': enabledOption,
};
const entryFields = {
  'name': nameOption,
  'enabled': enabledOption,
  'content': ControlOption('Injected text. Use - for the input body.'),
  'priority': ControlOption(
    'Default 0. Higher numbers are injected first. Ties keep list order.',
    kind: ValueKind.integer,
  ),
  'position': ControlOption(
    'Injection position. Default AFTER_SYSTEM_PROMPT.',
    kind: ValueKind.choice,
    values: [
      'BEFORE_SYSTEM_PROMPT',
      'AFTER_SYSTEM_PROMPT',
      'TOP_OF_CHAT',
      'BOTTOM_OF_CHAT',
      'AT_DEPTH',
    ],
  ),
  'inject-depth': ControlOption(
    'Messages from the end for AT_DEPTH. Default 4.',
    kind: ValueKind.integer,
    min: 0,
    max: 200,
    key: 'injectDepth',
  ),
  'role': ControlOption(
    'Message role at depth. Default USER.',
    kind: ValueKind.choice,
    values: ['USER', 'ASSISTANT'],
  ),
  'keywords': ControlOption(
    'Comma-separated triggers. JSON accepts a string array.',
    kind: ValueKind.list,
  ),
  'use-regex': ControlOption(
    'Interpret trigger keywords as regular expressions. Default false.',
    kind: ValueKind.boolean,
    key: 'useRegex',
  ),
  'case-sensitive': ControlOption(
    'Match keyword case. Default false.',
    kind: ValueKind.boolean,
    key: 'caseSensitive',
  ),
  'scan-depth': ControlOption(
    'Number of recent messages to scan. Default 4.',
    kind: ValueKind.integer,
    min: 1,
    max: 200,
    key: 'scanDepth',
  ),
  'constant': ControlOption(
    'Always inject this entry. Default false.',
    kind: ValueKind.boolean,
    key: 'constantActive',
  ),
  'sticky': ControlOption(
    'Keep active for 0–10000 turns after a match. Default 0.',
    kind: ValueKind.integer,
    min: 0,
    max: 10000,
  ),
  'cooldown': ControlOption(
    'Wait 0–10000 turns before reactivation. Default 0.',
    kind: ValueKind.integer,
    min: 0,
    max: 10000,
  ),
  'delay': ControlOption(
    'Delay activation by 0–10000 turns. Default 0.',
    kind: ValueKind.integer,
    min: 0,
    max: 10000,
  ),
};
const mcpFields = {
  'name': nameOption,
  'enabled': enabledOption,
  'transport': ControlOption(
    'http, sse or stdio. Default http. Local process configuration requires approval.',
    kind: ValueKind.choice,
    values: ['http', 'sse', 'stdio'],
  ),
  'url': urlOption,
  'command': ControlOption('Executable for stdio.'),
  'arg': ControlOption(
    'One literal stdio argument. Repeat to pass several.',
    key: 'args',
    repeat: true,
  ),
  'headers': ControlOption(
    'Write-only JSON object of HTTP headers.',
    kind: ValueKind.json,
    secret: true,
  ),
  'env': ControlOption(
    'Write-only JSON object of environment variables.',
    kind: ValueKind.json,
    secret: true,
  ),
};
const assistantFields = {
  'name': nameOption,
  'prompt': ControlOption(
    'System prompt. Use - for multiline text.',
    key: 'systemPrompt',
  ),
  'temperature': ControlOption(
    'Sampling temperature, 0–2.',
    kind: ValueKind.decimal,
    min: 0,
    max: 2,
  ),
  'top-p': ControlOption(
    'Nucleus sampling, 0–1.',
    kind: ValueKind.decimal,
    min: 0,
    max: 1,
    key: 'topP',
  ),
  'max-tokens': ControlOption(
    'Positive output token limit.',
    kind: ValueKind.integer,
    min: 1,
    key: 'maxTokens',
  ),
  'context-messages': ControlOption(
    'Number of recent messages, 1–4096.',
    kind: ValueKind.integer,
    min: 1,
    max: 4096,
    key: 'contextMessageSize',
  ),
  'limit-context': ControlOption(
    'Apply the recent message limit.',
    kind: ValueKind.boolean,
    key: 'limitContextMessages',
  ),
  'stream': ControlOption(
    'Stream the response.',
    kind: ValueKind.boolean,
    key: 'streamOutput',
  ),
  'model': chatModelOption,
};
const regexFields = {
  'name': nameOption,
  'pattern': ControlOption('Dart regular expression.'),
  'replacement': ControlOption('Replacement text. Use - for input.'),
  'scopes': ControlOption(
    'Comma-separated user,assistant. Default assistant.',
    kind: ValueKind.list,
  ),
  'visual-only': ControlOption(
    'Apply only to display.',
    kind: ValueKind.boolean,
    key: 'visualOnly',
  ),
  'replace-only': ControlOption(
    'Apply only when preparing model context.',
    kind: ValueKind.boolean,
    key: 'replaceOnly',
  ),
  'enabled': enabledOption,
};
const taskFields = {
  'name': nameOption,
  'run-mode': ControlOption(
    'Open a new chat (default), send a follow-up or regenerate an answer to a user message.',
    kind: ValueKind.choice,
    values: ['new', 'followup', 'rerun'],
    key: 'mode',
  ),
  'target-chat': ControlOption(
    'Saved conversation ID for followup or rerun, owned by the task assistant. Defaults to this chat on creation. Edits keep the target. Use "" to bind this chat.',
    key: 'conversationId',
  ),
  'target-message': ControlOption(
    'Required for rerun only. Use the selected user messageId at or after the fixed context start. If chat_search is available, search this chat with conversation_id from task list.',
    key: 'messageId',
  ),
  'prompt': ControlOption('Message to send. Required for new and followup.'),
  'model': chatModelOption,
  'allow-preparation': ControlOption(
    'Allow early text-only generation on iOS. May incur model costs. Unavailable for rerun.',
    kind: ValueKind.boolean,
    key: 'allowPreparation',
  ),
  'unavailable-policy': ControlOption(
    'On iOS, skip (default) or send a reminder when no result is available. Reminders require --notify true and system notification permission.',
    kind: ValueKind.choice,
    values: ['skip', 'remind'],
    key: 'unavailablePolicy',
  ),
  'notify': ControlOption(
    'Send result notifications and reminders. Default true.',
    kind: ValueKind.boolean,
  ),
  'show-preview': ControlOption(
    'Include result text in notifications, subject to privacy settings. Default true.',
    kind: ValueKind.boolean,
    key: 'showPreview',
  ),
  'time': ControlOption('Local time in HH:mm (24-hour).'),
  'weekdays': ControlOption(
    'Comma-separated ISO weekdays 1–7. Default daily.',
    kind: ValueKind.list,
  ),
  'date': ControlOption('Single local date YYYY-MM-DD. Empty for recurring.'),
  'enabled': enabledOption,
};
const styleFields = {
  'customize': ControlOption(
    'Use independent thinking/tool card overrides.',
    kind: ValueKind.boolean,
  ),
  'style': ControlOption(
    'Bubble surface.',
    kind: ValueKind.choice,
    values: ['defaultStyle', 'frosted', 'solid'],
  ),
  'background-light': ControlOption(
    'Light background #RRGGBB.',
    kind: ValueKind.color,
    key: 'backgroundArgbLight',
  ),
  'background-dark': ControlOption(
    'Dark background #RRGGBB.',
    kind: ValueKind.color,
    key: 'backgroundArgbDark',
  ),
  'border-light': ControlOption(
    'Light border #RRGGBB.',
    kind: ValueKind.color,
    key: 'borderArgbLight',
  ),
  'border-dark': ControlOption(
    'Dark border #RRGGBB.',
    kind: ValueKind.color,
    key: 'borderArgbDark',
  ),
  'text-light': ControlOption(
    'Light text #RRGGBB.',
    kind: ValueKind.color,
    key: 'textArgbLight',
  ),
  'text-dark': ControlOption(
    'Dark text #RRGGBB.',
    kind: ValueKind.color,
    key: 'textArgbDark',
  ),
  'border-width': ControlOption(
    'Border width in logical pixels.',
    kind: ValueKind.decimal,
    min: 0,
    max: 8,
    key: 'borderWidth',
  ),
  'border-opacity': ControlOption(
    'Border opacity, 0–1.',
    kind: ValueKind.decimal,
    min: 0,
    max: 1,
    key: 'borderOpacity',
  ),
  'radius': ControlOption(
    'Corner radius in logical pixels.',
    kind: ValueKind.decimal,
    min: 0,
    max: 48,
    key: 'cornerRadius',
  ),
  'blur': ControlOption(
    'Frosted blur sigma.',
    kind: ValueKind.decimal,
    min: 0,
    max: 40,
    key: 'blurSigma',
  ),
  'frosted-opacity': ControlOption(
    'Frosted fill opacity, 0–1.',
    kind: ValueKind.decimal,
    min: 0,
    max: 1,
    key: 'frostedOpacity',
  ),
  'solid-opacity': ControlOption(
    'Solid fill opacity, 0–1.',
    kind: ValueKind.decimal,
    min: 0,
    max: 1,
    key: 'solidOpacity',
  ),
};
const serviceFields = {
  'name': nameOption,
  'type': ControlOption('Service type as listed in object help.'),
  'api-key': secretOption,
  'base-url': urlOption,
};
const settingFields = {
  'concurrency': ControlOption(
    'Allow 1–8 simultaneous subtasks across all assistants.',
    kind: ValueKind.integer,
    min: 1,
    max: 8,
  ),
  'max-requests': ControlOption(
    'Limit model requests per subtask run to a positive integer. The parent may resume a limited task once with a fresh budget.',
    kind: ValueKind.integer,
    min: 1,
  ),
  'title-model': ControlOption(
    'Title model as provider-id::model-id. Empty clears it.',
  ),
  'translation-model': ControlOption(
    'Translation model as provider-id::model-id. Empty clears it.',
  ),
  'ocr-model': ControlOption(
    'Ocr model as provider-id::model-id. Empty clears it.',
  ),
  'summary-model': ControlOption(
    'Summary model as provider-id::model-id. Empty clears it.',
  ),
  'suggestion-model': ControlOption(
    'Suggestion model as provider-id::model-id. Empty clears it.',
  ),
  'memory-model': ControlOption(
    'Memory model as provider-id::model-id. Empty clears it.',
  ),
  'compression-model': ControlOption(
    'Compression model as provider-id::model-id. Empty clears it.',
  ),
  'quota-remaining': ControlOption(
    'Show remaining instead of used subscription quota across the app. Balances always show available funds.',
    kind: ValueKind.boolean,
  ),
  'user-avatar': ControlOption(
    'Show the user avatar in chat.',
    kind: ValueKind.boolean,
  ),
  'assistant-avatar': ControlOption(
    'Show the assistant avatar in chat.',
    kind: ValueKind.boolean,
  ),
  'user-time': ControlOption(
    'Show the user time in chat.',
    kind: ValueKind.boolean,
  ),
  'assistant-time': ControlOption(
    'Show the assistant time in chat.',
    kind: ValueKind.boolean,
  ),

  'math': ControlOption('Render math in messages.', kind: ValueKind.boolean),
  'dollar': ControlOption(
    'Recognize single-dollar inline math.',
    kind: ValueKind.boolean,
  ),
  'user-markdown': ControlOption(
    'Render user Markdown.',
    kind: ValueKind.boolean,
  ),
  'assistant-markdown': ControlOption(
    'Render assistant Markdown.',
    kind: ValueKind.boolean,
  ),
  'reasoning-markdown': ControlOption(
    'Render reasoning Markdown.',
    kind: ValueKind.boolean,
  ),
  'requests': ControlOption('Record request logs.', kind: ValueKind.boolean),
  'context': ControlOption('Record context logs.', kind: ValueKind.boolean),
  'app': ControlOption('Record Flutter logs.', kind: ValueKind.boolean),
  'model': ControlOption('Default chat model as provider-id::model-id.'),
  'assistant-bubble': ControlOption(
    'Show assistant body bubbles.',
    kind: ValueKind.boolean,
  ),
  'fit-content': ControlOption(
    'Fit assistant bubbles to their content.',
    kind: ValueKind.boolean,
  ),
  'split-paragraphs': ControlOption(
    'Split assistant bubbles by paragraph.',
    kind: ValueKind.boolean,
  ),
};

class CommandSpec {
  const CommandSpec(
    this.object,
    this.action, {
    this.target = false,
    this.options = const {},
    this.help = '',
    this.readOnly = false,
  });
  final String object, action, help;
  final bool target, readOnly;
  final Map<String, ControlOption> options;
  String get path => '$object $action';
  String get usage =>
      'kelivo $path${target ? ' <name-or-id>' : ''}${options.isEmpty ? '' : ' [options]'}';
}

Iterable<CommandSpec> _resource(
  String object,
  Map<String, ControlOption> fields, {
  String actions = 'list show add set remove enable disable',
  Map<String, ControlOption> scope = const {},
  String help = '',
}) sync* {
  for (final a in actions.split(' ')) {
    yield CommandSpec(
      object,
      a,
      target: !['add', 'list'].contains(a),
      readOnly: ['list', 'show'].contains(a),
      help: help,
      options: {
        ...scope,
        if (a == 'add' || a == 'set') ...fields,
        if (object == 'worldbook entry' && ['add', 'set'].contains(a))
          'json': inputOption,
      },
    );
  }
}

const keyGroupOption = ControlOption(
  'Existing group ID or unique name (case-insensitive). Use default for the implicit group. '
  'Get IDs from kelivo provider key-group list --provider <name-or-id>.',
  key: 'groupId',
);

const manualTopics = [
  'provider-routing',
  'subagent',
  'rendering',
  'rendering math',
  'rendering html',
  'rendering code',
  'regex',
  'message-style',
];
final commandSpecs = [
  ..._resource('provider', providerFields),
  ..._resource(
    'provider models',
    {
      'model': const ControlOption(
        'Model id to add, remove, enable or disable.',
      ),
    },
    actions: 'list',
    scope: {'provider': const ControlOption('Parent provider name or id.')},
  ),
  for (final a in [
    'fetch',
    'show',
    'add',
    'set',
    'remove',
    'enable',
    'disable',
  ])
    CommandSpec(
      'provider models',
      a,
      target: true,
      readOnly: a == 'fetch' || a == 'show',
      options: {
        if (a != 'fetch')
          'model': const ControlOption('Logical model id in this provider.'),
        if (a == 'add')
          'upstream': const ControlOption(
            'Upstream model ID when adding a separate logical entry.',
          ),
        if (a == 'set' || a == 'add') ...{
          'protocol': const ControlOption(
            'Chat API. Auto follows the provider.',
            kind: ValueKind.choice,
            values: ['auto', 'openai', 'responses', 'anthropic', 'gemini'],
          ),
          'key-group': keyGroupOption,
        },
      },
      help:
          'Target is the provider name or id. Fetch discovers models by key group without enabling them. See kelivo help provider-routing.',
    ),
  ..._resource(
    'provider key-group',
    {
      'name': nameOption,
      'enabled': enabledOption,
      'price-rate': const ControlOption(
        'Price multiplier 0–1000 or inherit for the provider rate.',
        key: 'priceRate',
      ),
    },
    scope: {'provider': const ControlOption('Parent provider name or id.')},
    help:
        'Keys rotate only within their group. A disabled group hides its models and blocks requests.',
  ),
  ..._resource(
    'provider key',
    {
      'key-group': keyGroupOption,
      'name': nameOption,
      'api-key': secretOption,
      'enabled': enabledOption,
      'priority': const ControlOption(
        'Priority 1–10. Smaller numbers take precedence under priority rotation. Default 5.',
        kind: ValueKind.integer,
        min: 1,
        max: 10,
      ),
    },
    scope: {'provider': const ControlOption('Parent provider name or id.')},
    help:
        'Manage write-only keys in the provider rotation pool. Use provider set --multi-key true to select the pool.',
  ),
  ..._resource('worldbook', bookFields),
  ..._resource(
    'worldbook binding',
    {},
    scope: {'assistant': assistantOption},
    actions: 'list show enable disable',
    help:
        'Enable a book for injection into this assistant’s conversations. The book must also be globally enabled.',
  ),
  ..._resource(
    'worldbook entry',
    {
      ...entryFields,
      'order': const ControlOption(
        'Zero-based list position. Breaks equal-priority ties.',
        kind: ValueKind.integer,
        min: 0,
      ),
    },
    scope: {'book': bookOption},
  ),
  CommandSpec(
    'worldbook',
    'import',
    options: {
      'file': fileOption,
      'json': const ControlOption(
        'One world book JSON object.',
        kind: ValueKind.json,
      ),
    },
    help: 'Add a book with up to 100 entries. Supply --file or --json -.',
  ),
  CommandSpec(
    'worldbook',
    'export',
    target: true,
    options: {'file': fileOption},
    help: 'Export one book into a bound workspace file.',
  ),
  ..._resource('mcp', mcpFields),
  ..._resource(
    'assistant',
    assistantFields,
    actions: 'list show set',
    help:
        'Show includes delegation status and the available subagents. An empty roster prevents delegation. Only users can change the roster in Assistant settings. Tool grants, bindings, and assistant deletion are unavailable.',
  ),
  ..._resource(
    'assistant regex',
    regexFields,
    scope: {'assistant': assistantOption},
  ),
  ..._resource(
    'phrase',
    {
      'name': nameOption,
      'content': const ControlOption('Text inserted by the phrase.'),
    },
    actions: 'list show add set remove',
    scope: {'assistant': assistantOption},
    help:
        'Global by default. Supply --assistant to work with assistant-specific phrases.',
  ),
  ..._resource('injection', {
    'name': nameOption,
    'content': const ControlOption('Injected instruction.'),
    'group': const ControlOption('Instruction group name.'),
  }),
  ..._resource('tag', {
    'name': nameOption,
  }, actions: 'list show add set remove'),
  CommandSpec(
    'tag',
    'assign',
    target: true,
    options: {'assistant': assistantOption},
    help: 'Assign an assistant to the target tag.',
  ),
  ..._resource(
    'task',
    taskFields,
    scope: {'assistant': assistantOption},
    help:
        'Adding, changing, enabling or deleting a scheduled task requires approval. '
        'To continue this chat daily, use kelivo task add --name Check-in --time 09:00 --run-mode followup --prompt "Review progress".',
  ),
  ..._resource(
    'search',
    serviceFields,
    actions: 'list show add set remove select',
    help:
        'Types: bing_local, duckduckgo, tavily, exa, exa_mcp, zhipu, searxng, 4get, linkup, brave, metaso, jina, ollama, deepseek, perplexity, bocha, doubao, kagi, serper, querit, grok, stepfun, firecrawl, tinyfish, anysearch, parallel, kimi, you, keenable. Search service names follow their type.',
  ),
  ..._resource(
    'voice',
    {
      ...serviceFields,
      'voice': const ControlOption(
        'Voice ID. Volcengine 2.0 automatically uses seed-icl-2.0 for IDs starting with S_.',
      ),
      'model': const ControlOption('Speech model id.'),
      'enabled': enabledOption,
    },
    actions: 'list show add set remove select enable disable',
    help:
        'Speech output types: openai_compatible, openai_realtime, deepseek, volcengine, gemini, azure, minimax, qwen, qwen_audio, groq, xai, elevenlabs, mimo, step, fish_audio. '
        'Volcengine requires a Doubao Speech API key (X-Api-Key). Choose --model doubao-seed-tts-3.0 (default) or doubao-seed-tts-2.0. '
        'Changing versions resets the default base URL and voice. Custom base URLs are retained. Use --voice for a matching voice ID.',
  ),
  ..._resource(
    'voice input',
    {...serviceFields, 'model': const ControlOption('Recognition model.')},
    actions: 'list show add set remove select',
    help:
        'Speech input types: system, sherpa_onnx, openai_realtime, deepseek, groq, mistral, elevenlabs, dashscope, qwen_audio, volcengine, mimo, step.',
  ),
  ..._resource(
    'skill',
    {},
    actions: 'list show enable disable',
    help:
        'Toggle an installed skill in the library. Assistant tool permissions cannot be edited.',
  ),
  ..._resource(
    'settings',
    settingFields,
    actions: 'list show set',
    help:
        'Change one setting per call in rendering, logging, default-model, display or subagent. Model slots require chat models. Raising shared subagent limits requires approval. See kelivo help subagent.',
  ),
  ..._resource(
    'message-style',
    styleFields,
    actions: 'list show set',
    help: 'Targets: user, assistant, thinkingToolCard.',
  ),
  CommandSpec(
    'log',
    'requests',
    readOnly: true,
    options: {
      ...pageOptions,
      'host': const ControlOption('Exact host filter.'),
      'failed': const ControlOption(
        'Only failed requests.',
        kind: ValueKind.flag,
      ),
      'group': const ControlOption(
        'Group by host or status.',
        kind: ValueKind.choice,
        values: ['host', 'status'],
      ),
    },
  ),
  CommandSpec(
    'log',
    'request',
    target: true,
    readOnly: true,
    options: {
      'file': logFileOption,
      'part': const ControlOption(
        'Requested part. Default summary.',
        kind: ValueKind.choice,
        values: ['summary', 'request', 'response', 'headers'],
      ),
    },
    help: 'Use the byte-offset identifier from log requests.',
  ),
  CommandSpec(
    'log',
    'context',
    readOnly: true,
    options: {
      ...pageOptions,
      'conversation': const ControlOption(
        'Conversation id. Defaults to this conversation.',
      ),
      'part': const ControlOption('Exact source name from the summary.'),
      'at': const ControlOption(
        'Timestamp from the summary; required for body text.',
      ),
    },
  ),
  CommandSpec('log', 'app', readOnly: true, options: pageOptions),
  CommandSpec(
    'log',
    'clear',
    target: true,
    help:
        'Delete logs of one type: requests, context or app. Requires approval.',
  ),
  CommandSpec(
    'page',
    'open',
    target: true,
    help: 'Open backup, providers, default-model or mcp on this device.',
  ),
];
final writeOnlyOptions = {
  for (final spec in commandSpecs)
    for (final option in spec.options.entries)
      if (option.value.secret) option.key,
  'arg',
  'json',
};
final _byPath = {for (final s in commandSpecs) s.path: s};
final controlObjects = commandSpecs
    .map((s) => s.object.split(' ').first)
    .toSet()
    .join(', ');

/// Per-round dependencies. Resolve a name lazily so a newly loaded or renamed
/// object can still be matched to its ID while earlier work awaits approval.
class AppResourceAccess {
  AppResourceAccess(
    this.domain, {
    this.write = false,
    this.target,
    this.newName,
    this.resolve,
    this.literal = false,
    this.creating = false,
    this.parent,
  });
  final String domain;
  final bool write, literal, creating;
  final String? target, newName;
  final AppTargetResolver? resolve;
  final AppResourceAccess? parent;
  Set<String>? _names;

  Set<String>? get names {
    final name = target;
    if (name == null || name == '-' || newName == '-') return null;
    if (_names != null) return _names;
    final resolved = literal
        ? {name.toLowerCase()}
        : resolve?.call(domain, name, parent?.target);
    if (resolved == null && !creating) return null;
    return _names = {
      name.toLowerCase(),
      ...?resolved,
      if (newName != null) newName!.toLowerCase(),
    };
  }

  bool conflicts(AppResourceAccess other) {
    if (domain != other.domain || !write && !other.write) return false;
    if (parent != null &&
        other.parent != null &&
        !parent!._matches(other.parent!)) {
      return false;
    }
    return _matches(other);
  }

  bool _matches(AppResourceAccess other) {
    final mine = names, theirs = other.names;
    return mine == null || theirs == null || mine.any(theirs.contains);
  }
}

class AppCommand {
  AppCommand(this.spec, this.target, this.options, {this.helpPath});
  final CommandSpec spec;
  final String? target, helpPath;
  final Fields options;
  bool get readOnly => helpPath != null || spec.readOnly;
  static const _help = CommandSpec('help', '', readOnly: true);
  static AppCommand parse(Fields args) {
    final line = args['command'];
    final input = args['input'];
    if (line is! String ||
        line.length > 32768 ||
        line.contains(RegExp(r'[\r\n\x00]')) ||
        input != null && (input is! String || input.length > 512 * 1024)) {
      throw const ControlError(
        'Supply one command line (up to 32 KiB) and optional text input (up to 512 KiB).',
      );
    }
    late List<String> t;
    try {
      t = StdioArguments.parse(line);
    } on FormatException {
      throw const ControlError(
        'Incomplete quoting. Use input for multiline text.',
      );
    }
    if (t.isEmpty || t.removeAt(0) != 'kelivo') {
      throw const ControlError('Start with kelivo. Try kelivo help.');
    }
    if (t.any((s) => ['|', '||', '&&', ';', '>', '<'].contains(s))) {
      throw const ControlError(
        'One app command per call. Shell operators are unavailable.',
      );
    }
    if (t.isEmpty || t.first == 'help' || t.last == '--help') {
      if (t.isNotEmpty && t.first == 'help') t.removeAt(0);
      if (t.isNotEmpty && t.last == '--help') t.removeLast();
      final path = t.join(' ');
      if (path.isNotEmpty &&
          !manualTopics.contains(path) &&
          !commandSpecs.any(
            (s) => s.path == path || s.path.startsWith('$path '),
          )) {
        throw const ControlError('Unknown help topic. Try kelivo help.');
      }
      return AppCommand(_help, null, {}, helpPath: path);
    }
    CommandSpec? spec;
    for (var n = t.length.clamp(0, 3); n > 0; n--) {
      spec = _byPath[t.take(n).join(' ')];
      if (spec != null) {
        t = t.sublist(n);
        break;
      }
    }
    if (spec == null) {
      throw const ControlError('Unknown command. Try kelivo help.');
    }
    final options = <String, dynamic>{};
    String? target;
    try {
      for (var i = 0; i < t.length; i++) {
        final token = t[i];
        if (!token.startsWith('--')) {
          if (!spec.target || target != null || token.trim().isEmpty) {
            throw const ControlError('Unexpected positional argument.');
          }
          target = token;
          continue;
        }
        final key = token.substring(2);
        final opt = spec.options[key];
        if (opt == null) {
          throw ControlError(
            'Unknown option ${RegExp(r"^[a-z][a-z-]{0,35}$").hasMatch(key) ? token : "(invalid name)"}.',
          );
        }
        if (options.containsKey(key) && !opt.repeat) {
          throw ControlError('Duplicate --$key.');
        }
        dynamic v;
        if (opt.kind == ValueKind.flag) {
          v = true;
        } else {
          if (++i >= t.length || t[i].startsWith('--') && !opt.repeat) {
            throw ControlError('Missing value for --$key.');
          }
          final raw = t[i] == '-' ? input : t[i];
          if (raw == null) throw ControlError('--$key - needs input.');
          v = opt.parse(key, raw);
        }
        if (opt.repeat) {
          (options[key] ??= <String>[]).add(v);
        } else {
          options[key] = v;
        }
      }
      if (spec.target &&
          target == null &&
          !(spec.object == 'worldbook entry' &&
              spec.action == 'set' &&
              options.containsKey('json'))) {
        throw const ControlError('Missing target.');
      }
    } on ControlError catch (e) {
      throw ControlError('${e.message}\nUsage: ${spec.usage}');
    }
    return AppCommand(spec, target, options);
  }

  static CommandSpec? _commandSpec(List<String> words) {
    if (words.firstOrNull != 'kelivo') return null;
    for (final n in [3, 2]) {
      final spec = _byPath[words.skip(1).take(n).join(' ')];
      if (spec != null) return spec;
    }
    return null;
  }

  /// Scheduling looks only at the bounded command line. Large JSON input is
  /// decoded exactly once by the executing handler.
  static List<AppResourceAccess> access(
    Object? line, {
    AppTargetResolver? resolve,
  }) {
    if (line is! String || line.length > 32768) return [];
    try {
      final words = StdioArguments.parse(line);
      if (words.firstOrNull != 'kelivo' ||
          words.length < 2 ||
          words[1] == 'help' ||
          words.last == '--help') {
        return [AppResourceAccess('help')];
      }
      final spec = _commandSpec(words);
      if (spec == null) return [];
      final options = <String, String>{};
      String? target;
      for (var i = spec.path.split(' ').length + 1; i < words.length; i++) {
        final word = words[i];
        if (!word.startsWith('--')) {
          target ??= word;
          continue;
        }
        final key = word.substring(2), option = spec.options[word.substring(2)];
        if (option == null) return [];
        if (option.kind != ValueKind.flag && ++i < words.length) {
          options[key] = words[i];
        }
      }
      final object = spec.object, action = spec.action;
      final add = action == 'add', write = !spec.readOnly;
      AppResourceAccess access(
        String domain,
        String? value, {
        bool? writing,
        bool literal = false,
        bool creating = false,
        String? renamed,
        AppResourceAccess? parent,
      }) => AppResourceAccess(
        domain,
        target: value,
        write: writing ?? write,
        literal: literal,
        resolve: resolve,
        creating: creating,
        newName: renamed,
        parent: parent,
      );

      final primary = switch (object) {
        'provider key' || 'provider key-group' => access(
          'provider',
          options['provider'],
          writing: false,
        ),
        'provider models' => access(
          'provider',
          options['provider'] ?? target,
          writing: false,
        ),
        'worldbook entry' => access(
          'worldbook',
          options['book'],
          writing: false,
        ),
        'worldbook binding' => access('worldbook', target),
        'assistant regex' => access(
          'assistant',
          options['assistant'] ?? '',
          writing: false,
        ),
        'log' => access(
          'log',
          action == 'request'
              ? 'requests'
              : action == 'clear'
              ? target
              : action,
          literal: true,
        ),
        'settings' when target == 'logging' => access(
          'log',
          write && options.length == 1 ? options.keys.single : null,
          literal: true,
        ),
        'message-style' => access(
          'message-style',
          options.containsKey('style') ? null : target,
          literal: true,
        ),
        _ => access(
          object,
          add ? options['name'] ?? options['type'] : target,
          creating: add,
          renamed: action == 'set' ? options['name'] : null,
          literal: object == 'settings' || object == 'page',
        ),
      };
      final accesses = [primary];
      if (object == 'provider key-group' ||
          object == 'provider key' ||
          object == 'assistant regex' ||
          object == 'worldbook entry') {
        final mayReorder =
            object == 'worldbook entry' &&
            (action == 'remove' ||
                options.containsKey('order') ||
                options.containsKey('json'));
        accesses.add(
          access(
            object,
            mayReorder
                ? null
                : add
                ? options['name']
                : target,
            parent: primary,
            creating: add,
            renamed: action == 'set' ? options['name'] : null,
          ),
        );
      }
      if (object == 'provider models' || object == 'provider key') {
        accesses.add(
          access('provider key-group', null, writing: false, parent: primary),
        );
      }
      if (object == 'provider models') {
        accesses.add(
          access(object, options['model'], literal: true, parent: primary),
        );
        if (action == 'fetch') {
          accesses.add(
            access('provider key', null, writing: false, parent: primary),
          );
        }
      }
      if (object == 'worldbook' && (action == 'show' || action == 'export')) {
        accesses.add(
          access('worldbook entry', null, writing: false, parent: primary),
        );
      }
      if (object == 'assistant' && action == 'show') {
        // Another assistant's rename can change this assistant's roster.
        accesses.add(access('assistant', null, writing: false));
        accesses.add(
          access('assistant regex', null, writing: false, parent: primary),
        );
      }
      if (object == 'worldbook' && options.containsKey('file')) {
        accesses.add(
          access('workspace-files', null, writing: action == 'export'),
        );
      }
      // An earlier command can change a task's saved override before it runs.
      // Without an explicit model, serialize against provider and model writes.
      final readsTaskModel =
          object == 'task' &&
          (options.containsKey('model')
              ? options['model']!.isNotEmpty
              : action == 'enable' ||
                    action == 'set' && options['enabled'] != 'false');
      if (object == 'settings' && target == 'default-model' ||
          object == 'assistant' && options.containsKey('model') ||
          readsTaskModel) {
        final model = options.entries
            .where((e) => e.key.endsWith('model'))
            .firstOrNull
            ?.value;
        final separator = model?.indexOf('::') ?? -1;
        final provider = access(
          'provider',
          separator >= 0 ? model!.substring(0, separator) : null,
          writing: false,
        );
        accesses.add(provider);
        accesses.add(
          access(
            'provider models',
            separator >= 0 ? model!.substring(separator + 2) : null,
            literal: true,
            writing: false,
            parent: provider,
          ),
        );
      }
      if (object == 'settings' && target == null) {
        accesses.add(access('log', null, writing: false));
      }
      if (options.containsKey('assistant') && object != 'assistant regex') {
        accesses.add(access('assistant', options['assistant'], writing: false));
      }
      if ({'search', 'voice', 'voice input', 'tag'}.contains(object) &&
          {'select', 'assign', 'remove', 'disable'}.contains(action)) {
        // Selecting one service can change the impact of removing the previous selection.
        accesses.add(
          access(
            '$object selection',
            object == 'tag' ? options['assistant'] : null,
            literal: true,
          ),
        );
      }
      return accesses;
    } on FormatException {
      return []; // The handler returns the usage error.
    }
  }

  static String help(String path) {
    final specs = commandSpecs
        .where(
          (s) => path.isEmpty || s.path == path || s.path.startsWith('$path '),
        )
        .toList();
    final opts = <String, ControlOption>{for (final s in specs) ...s.options};
    return [
      if (path.isEmpty)
        'Objects: $controlObjects. Topics: ${manualTopics.join(", ")}.',
      ...specs.map((s) => s.usage),
      ...specs.map((s) => s.help).where((s) => s.isNotEmpty).toSet(),
      if (path.isNotEmpty)
        for (final e in opts.entries)
          '  --${e.key}  ${e.value.help}${e.value.values.isEmpty ? "" : " Values: ${e.value.values.join(", ")}."}',
      if (path.isNotEmpty && specs.any((s) => !s.readOnly))
        'Reversible edits run directly. Deletes, credential replacements, endpoint changes, local MCP processes, schedules, higher subagent limits and multi-object edits require approval.',
      if (path.isEmpty)
        'Reads and reversible edits run directly. Deletes, credential replacements, endpoint changes, local MCP commands, schedules, higher subagent limits and bulk edits require approval. Credential reads, permission grants, backup/restore and assistant deletion are unavailable.',
    ].join('\n');
  }

  static Map<String, dynamic> get definition => {
    'type': 'function',
    'function': {
      'name': 'kelivo',
      'description':
          'Operate Kelivo and look up its capabilities. One in-app command, independent of a workspace. Objects: $controlObjects. Read kelivo <object> --help before operating. Topics: ${manualTopics.join(", ")}. Read kelivo help <topic> before writing rendering or display rules. Write description before command.',
      'parameters': {
        'type': 'object',
        'properties': {
          'description': {
            'type': 'string',
            'description':
                "One short title in the user's language, without credentials.",
          },
          'command': {
            'type': 'string',
            'description': 'One command, e.g. kelivo provider list.',
          },
          'input': {
            'type': 'string',
            'description': 'Optional body for an option whose value is -.',
          },
        },
        'required': ['command'],
      },
    },
  };

  static final _sensitiveOption = RegExp(
    'key|secret|password|token|credential|header',
    caseSensitive: false,
  );

  /// Only this projection may reach tool parts, previews, history and approvals.
  static Fields publicArguments(Object? raw) {
    if (raw is! Map) return {};
    final command = raw['command'];
    if (command is! String) {
      final description = raw['description'];
      return {
        if (description is String)
          'description': LogRedactor.redactText(description),
      };
    }
    try {
      final tokens = StdioArguments.parse(command);
      late final spec = _commandSpec(tokens);
      // Never expand an input shared with another flag, such as --api-key -.
      late final soleInput = tokens.indexOf('-') == tokens.lastIndexOf('-');
      final rendered = <String>[];
      final secrets = <String>[];
      for (var i = 0; i < tokens.length; i++) {
        final t = tokens[i];
        if (t.contains('=') && t.startsWith('--')) return {'command': 'kelivo'};
        rendered.add(t);
        if (!t.startsWith('--') || i + 1 == tokens.length) continue;
        final option = t.substring(2);
        if (!writeOnlyOptions.contains(option) &&
            !_sensitiveOption.hasMatch(t)) {
          continue;
        }

        final argument = tokens[++i];
        final value = argument == '-' ? raw['input'] : argument;
        // These two provider settings are public even though their names
        // contain "key". Only preserve them on commands that declare them.
        if ((option == 'key-group' || option == 'multi-key') &&
            spec?.options[option]?.secret == false) {
          if (argument.startsWith('--')) return {'command': 'kelivo'};
          if (value is String &&
              (argument != '-' || soleInput) &&
              (option == 'key-group' || bool.tryParse(value) != null)) {
            rendered.add(value);
            continue;
          }
        }
        if (value is String && value.isNotEmpty) {
          secrets.add(value);
          if (value.startsWith('{')) {
            try {
              final decoded = jsonDecode(value);
              if (decoded is Map) {
                secrets.addAll(
                  decoded.values.whereType<String>().where((s) => s.isNotEmpty),
                );
              }
            } on FormatException {
              /* Invalid input is still hidden. */
            }
          }
        }
        rendered.add('[redacted]');
      }
      String clean(String s) {
        for (final secret in secrets.where((s) => s.isNotEmpty && s != '-')) {
          s = s.replaceAll(secret, '[redacted]');
        }
        return LogRedactor.redactText(s);
      }

      final desc = raw['description'];
      return {
        'command': clean(StdioArguments.format(rendered)),
        if (desc is String) 'description': clean(desc),
      };
    } on FormatException {
      return {'command': 'kelivo'};
    }
  }
}
