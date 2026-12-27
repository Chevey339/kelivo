import 'package:flutter/widgets.dart' show StringCharacters;
import 'dart:convert';
import '../../utils/utf16_safe_cut.dart';
import 'assistant_regex.dart';
import 'health_data_type.dart';
import 'memory_entry.dart';
import 'preset_message.dart';
import 'reasoning_request.dart';

enum MemorySmartAddMode { batched, perItem }

enum DefaultWorkspaceSetup { automatic, suggest, completed }

enum MemoryWriteScope {
  alwaysGlobal,
  alwaysAssistant,
  toolDefaultGlobal,
  toolDefaultAssistant,
}

class Assistant {
  static const int defaultRecentChatsSummaryMessageCount = 5;
  static const int defaultMemoryOrganizeEveryNTurns = 1;
  static const int minMemoryOrganizeEveryNTurns = 1;
  static const int maxMemoryOrganizeEveryNTurns = 20;
  static const double defaultTemperature = 1.0;
  static const double defaultGradientBackgroundPhase = 7.0;
  static const int minContextMessageSize = 1;
  static const int maxContextMessageSize = 4096;
  static const List<int> recentChatsSummaryMessageCountOptions = <int>[
    1,
    3,
    5,
    10,
    20,
    50,
  ];

  final String id;
  final String name;
  final String? avatar; // path/url/base64, null for initial-letter avatar
  final bool
  useAssistantAvatar; // replace model icon in chat with assistant avatar
  final bool useAssistantName; // replace model name in chat with assistant name
  final String? chatModelProvider; // null -> use global default
  final String? chatModelId; // null -> use global default
  final double? temperature; // null to disable; else 0.0 - 2.0
  final double? topP; // null to disable; else 0.0 - 1.0
  final int contextMessageSize; // number of previous messages to include
  final bool limitContextMessages; // whether to enforce contextMessageSize
  final bool streamOutput; // streaming responses
  final ReasoningRequest? reasoning; // null = no assistant default
  final int? maxTokens; // null = unlimited
  final String systemPrompt;

  /// In-process revision carried by settings dialogs that edit a snapshot.
  /// It has no meaning across app launches and is not serialized.
  final int systemPromptRevision;

  /// Short excerpts used by the assistant cards and the settings outline.
  String get systemPromptPreview {
    final preview = truncateHeadUtf16Safe(systemPrompt, 256).trim();
    return systemPrompt.length > 256 ? '$preview…' : preview;
  }

  final bool allowConversationSystemPrompt;
  final bool allowConversationPromptInjection;
  final String messageTemplate; // e.g. "{{ message }}"
  final bool searchEnabled; // per-assistant external web search switch
  final List<String> mcpServerIds; // bound MCP server IDs
  final bool allowConversationMcp;
  final bool delegationEnabled;
  final bool generalSubagentEnabled;
  final List<String> delegateAssistantIds;
  final bool availableAsSubagent;
  final String subagentDescription;
  final List<String> localToolIds; // enabled local tool IDs

  /// 任务清单（todo_write）：默认开启；关闭后不注入提示词、不提供工具、不显示胶囊。
  final bool todoEnabled;

  /// 任务清单的自定义提示词（空串 = 使用内置默认提示词）。
  final String todoPrompt;

  /// Generation defaults keyed by provider and image model, separate from Creation drafts.
  final Map<String, Map<String, String>> imageToolDefaults;

  /// Default workspace for new conversations started with this assistant.
  final String? defaultWorkspaceId;

  /// New assistants remember the first binding; existing assistants only suggest it.
  final DefaultWorkspaceSetup defaultWorkspaceSetup;

  /// Runtime-only identity for default-workspace edits, including selecting the
  /// same value. Unrelated edits preserve it; it is not serialized.
  final Object? defaultWorkspaceChangeToken;

  /// Enabled skill IDs. `null` means every installed skill is available.
  final List<String>? skillIds;

  /// HealthKit metric IDs this collaborator may read. Kept when the health
  /// master toggle is off so turning it back on restores the selection.
  final List<String> healthDataTypeIds;
  final String? background; // chat background (color/image ref)
  final bool useGradientBackground;
  final bool gradientBackgroundAnimated;
  final double gradientBackgroundPhase;
  final double gradientBackgroundOffsetX;
  final double gradientBackgroundOffsetY;
  // Custom request overrides (per assistant)
  final List<Map<String, String>>
  customHeaders; // [{name:'X-Header', value:'v'}]
  final List<Map<String, String>> customBody; // [{key:'foo', value:'{"a":1}'}]
  // Memory features (§4.1)
  final bool enableMemory;
  final bool useUserProfile;
  bool get canUseUserProfile => enableMemory && useUserProfile;
  final Set<MemoryType> memoryFullInjectionTypes;
  final bool autoOrganizeMemory;
  final int memoryOrganizeEveryNTurns;
  final MemorySmartAddMode memorySmartAddMode;
  final MemoryWriteScope memoryWriteScope;
  final bool allowPastConversationRecall;
  final bool generateConversationSummary;
  final int
  recentChatsSummaryMessageCount; // refresh summary after N new messages
  final bool appendCurrentTimeToUserMessage;
  final bool useIso8601TimeFormat;
  // Preset conversation messages (ordered)
  final List<PresetMessage> presetMessages;
  // Regex replacement rules
  final List<AssistantRegex> regexRules;

  const Assistant({
    required this.id,
    required this.name,
    this.avatar,
    this.useAssistantAvatar = false,
    this.useAssistantName = false,
    this.chatModelProvider,
    this.chatModelId,
    this.temperature,
    this.topP,
    this.contextMessageSize = 64,
    this.limitContextMessages = false,
    this.streamOutput = true,
    this.reasoning,
    this.maxTokens,
    this.systemPrompt = '',
    this.systemPromptRevision = 0,
    this.allowConversationSystemPrompt = false,
    this.allowConversationPromptInjection = false,
    this.messageTemplate = '{{ message }}',
    this.searchEnabled = false,
    this.mcpServerIds = const <String>[],
    this.allowConversationMcp = false,
    this.delegationEnabled = false,
    this.generalSubagentEnabled = true,
    this.delegateAssistantIds = const <String>[],
    this.availableAsSubagent = false,
    this.subagentDescription = '',
    this.localToolIds = const <String>[],
    this.todoEnabled = true,
    this.todoPrompt = '',
    this.imageToolDefaults = const {},
    this.defaultWorkspaceId,
    this.defaultWorkspaceSetup = DefaultWorkspaceSetup.automatic,
    this.defaultWorkspaceChangeToken,
    this.skillIds,
    this.healthDataTypeIds = HealthDataTypeIds.defaultSelected,
    this.background,
    this.useGradientBackground = false,
    this.gradientBackgroundAnimated = true,
    this.gradientBackgroundPhase = defaultGradientBackgroundPhase,
    this.gradientBackgroundOffsetX = 0,
    this.gradientBackgroundOffsetY = 0,
    this.customHeaders = const <Map<String, String>>[],
    this.customBody = const <Map<String, String>>[],
    this.enableMemory = false,
    this.useUserProfile = true,
    this.memoryFullInjectionTypes = const {},
    this.autoOrganizeMemory = false,
    this.memoryOrganizeEveryNTurns = defaultMemoryOrganizeEveryNTurns,
    this.memorySmartAddMode = MemorySmartAddMode.batched,
    this.memoryWriteScope = MemoryWriteScope.alwaysGlobal,
    this.allowPastConversationRecall = false,
    this.generateConversationSummary = false,
    this.recentChatsSummaryMessageCount = defaultRecentChatsSummaryMessageCount,
    this.appendCurrentTimeToUserMessage = false,
    this.useIso8601TimeFormat = false,
    this.presetMessages = const <PresetMessage>[],
    this.regexRules = const <AssistantRegex>[],
  });

  Assistant copyWith({
    String? id,
    String? name,
    String? avatar,
    bool? useAssistantAvatar,
    bool? useAssistantName,
    String? chatModelProvider,
    String? chatModelId,
    double? temperature,
    double? topP,
    int? contextMessageSize,
    bool? limitContextMessages,
    bool? streamOutput,
    ReasoningRequest? reasoning,
    int? maxTokens,
    String? systemPrompt,
    int? systemPromptRevision,
    bool? allowConversationSystemPrompt,
    bool? allowConversationPromptInjection,
    String? messageTemplate,
    bool? searchEnabled,
    List<String>? mcpServerIds,
    bool? allowConversationMcp,
    bool? delegationEnabled,
    bool? generalSubagentEnabled,
    List<String>? delegateAssistantIds,
    bool? availableAsSubagent,
    String? subagentDescription,
    List<String>? localToolIds,
    bool? todoEnabled,
    String? todoPrompt,
    Map<String, Map<String, String>>? imageToolDefaults,
    String? defaultWorkspaceId,
    DefaultWorkspaceSetup? defaultWorkspaceSetup,
    List<String>? skillIds,
    List<String>? healthDataTypeIds,
    String? background,
    bool? useGradientBackground,
    bool? gradientBackgroundAnimated,
    double? gradientBackgroundPhase,
    double? gradientBackgroundOffsetX,
    double? gradientBackgroundOffsetY,
    List<Map<String, String>>? customHeaders,
    List<Map<String, String>>? customBody,
    bool? enableMemory,
    bool? useUserProfile,
    Set<MemoryType>? memoryFullInjectionTypes,
    bool? autoOrganizeMemory,
    int? memoryOrganizeEveryNTurns,
    MemorySmartAddMode? memorySmartAddMode,
    MemoryWriteScope? memoryWriteScope,
    bool? allowPastConversationRecall,
    bool? generateConversationSummary,
    int? recentChatsSummaryMessageCount,
    bool? appendCurrentTimeToUserMessage,
    bool? useIso8601TimeFormat,
    List<PresetMessage>? presetMessages,
    List<AssistantRegex>? regexRules,
    bool clearChatModel = false,
    bool clearDefaultWorkspaceId = false,
    bool clearSkillIds = false,
    bool clearAvatar = false,
    bool clearTemperature = false,
    bool clearTopP = false,
    bool clearReasoning = false,
    bool clearMaxTokens = false,
    bool clearBackground = false,
  }) {
    return Assistant(
      id: id ?? this.id,
      name: name ?? this.name,
      avatar: clearAvatar ? null : (avatar ?? this.avatar),
      useAssistantAvatar: useAssistantAvatar ?? this.useAssistantAvatar,
      useAssistantName: useAssistantName ?? this.useAssistantName,
      chatModelProvider: clearChatModel
          ? null
          : (chatModelProvider ?? this.chatModelProvider),
      chatModelId: clearChatModel ? null : (chatModelId ?? this.chatModelId),
      temperature: clearTemperature ? null : (temperature ?? this.temperature),
      topP: clearTopP ? null : (topP ?? this.topP),
      contextMessageSize: contextMessageSize ?? this.contextMessageSize,
      limitContextMessages: limitContextMessages ?? this.limitContextMessages,
      streamOutput: streamOutput ?? this.streamOutput,
      reasoning: clearReasoning ? null : (reasoning ?? this.reasoning),
      maxTokens: clearMaxTokens ? null : (maxTokens ?? this.maxTokens),
      systemPrompt: systemPrompt ?? this.systemPrompt,
      systemPromptRevision: systemPromptRevision ?? this.systemPromptRevision,
      allowConversationSystemPrompt:
          allowConversationSystemPrompt ?? this.allowConversationSystemPrompt,
      allowConversationPromptInjection:
          allowConversationPromptInjection ??
          this.allowConversationPromptInjection,
      messageTemplate: messageTemplate ?? this.messageTemplate,
      searchEnabled: searchEnabled ?? this.searchEnabled,
      mcpServerIds: mcpServerIds ?? this.mcpServerIds,
      allowConversationMcp: allowConversationMcp ?? this.allowConversationMcp,
      delegationEnabled: delegationEnabled ?? this.delegationEnabled,
      generalSubagentEnabled:
          generalSubagentEnabled ?? this.generalSubagentEnabled,
      delegateAssistantIds: delegateAssistantIds ?? this.delegateAssistantIds,
      availableAsSubagent: availableAsSubagent ?? this.availableAsSubagent,
      subagentDescription: subagentDescription ?? this.subagentDescription,
      localToolIds: localToolIds ?? this.localToolIds,
      todoEnabled: todoEnabled ?? this.todoEnabled,
      todoPrompt: todoPrompt ?? this.todoPrompt,
      imageToolDefaults: imageToolDefaults ?? this.imageToolDefaults,
      defaultWorkspaceId: clearDefaultWorkspaceId
          ? null
          : (defaultWorkspaceId ?? this.defaultWorkspaceId),
      defaultWorkspaceSetup:
          defaultWorkspaceSetup ??
          (clearDefaultWorkspaceId || defaultWorkspaceId != null
              ? DefaultWorkspaceSetup.completed
              : this.defaultWorkspaceSetup),
      defaultWorkspaceChangeToken:
          clearDefaultWorkspaceId ||
              defaultWorkspaceId != null ||
              defaultWorkspaceSetup != null
          ? Object()
          : defaultWorkspaceChangeToken,
      skillIds: clearSkillIds ? null : (skillIds ?? this.skillIds),
      healthDataTypeIds: healthDataTypeIds ?? this.healthDataTypeIds,
      background: clearBackground ? null : (background ?? this.background),
      useGradientBackground:
          useGradientBackground ?? this.useGradientBackground,
      gradientBackgroundAnimated:
          gradientBackgroundAnimated ?? this.gradientBackgroundAnimated,
      gradientBackgroundPhase:
          gradientBackgroundPhase ?? this.gradientBackgroundPhase,
      gradientBackgroundOffsetX:
          gradientBackgroundOffsetX ?? this.gradientBackgroundOffsetX,
      gradientBackgroundOffsetY:
          gradientBackgroundOffsetY ?? this.gradientBackgroundOffsetY,
      customHeaders: customHeaders ?? this.customHeaders,
      customBody: customBody ?? this.customBody,
      enableMemory: enableMemory ?? this.enableMemory,
      useUserProfile: useUserProfile ?? this.useUserProfile,
      memoryFullInjectionTypes: Set<MemoryType>.unmodifiable(
        memoryFullInjectionTypes ?? this.memoryFullInjectionTypes,
      ),
      autoOrganizeMemory: autoOrganizeMemory ?? this.autoOrganizeMemory,
      memoryOrganizeEveryNTurns:
          memoryOrganizeEveryNTurns ?? this.memoryOrganizeEveryNTurns,
      memorySmartAddMode: memorySmartAddMode ?? this.memorySmartAddMode,
      memoryWriteScope: memoryWriteScope ?? this.memoryWriteScope,
      allowPastConversationRecall:
          allowPastConversationRecall ?? this.allowPastConversationRecall,
      generateConversationSummary:
          generateConversationSummary ?? this.generateConversationSummary,
      recentChatsSummaryMessageCount:
          recentChatsSummaryMessageCount ?? this.recentChatsSummaryMessageCount,
      appendCurrentTimeToUserMessage:
          appendCurrentTimeToUserMessage ?? this.appendCurrentTimeToUserMessage,
      useIso8601TimeFormat: useIso8601TimeFormat ?? this.useIso8601TimeFormat,
      presetMessages: presetMessages ?? this.presetMessages,
      regexRules: regexRules ?? this.regexRules,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'avatar': avatar,
    'useAssistantAvatar': useAssistantAvatar,
    'useAssistantName': useAssistantName,
    'chatModelProvider': chatModelProvider,
    'chatModelId': chatModelId,
    'temperature': temperature,
    'topP': topP,
    'contextMessageSize': contextMessageSize,
    'limitContextMessages': limitContextMessages,
    'streamOutput': streamOutput,
    'reasoning': reasoning?.toJson(),
    'maxTokens': maxTokens,
    'systemPrompt': systemPrompt,
    'allowConversationSystemPrompt': allowConversationSystemPrompt,
    'allowConversationPromptInjection': allowConversationPromptInjection,
    'messageTemplate': messageTemplate,
    'searchEnabled': searchEnabled,
    'mcpServerIds': mcpServerIds,
    'allowConversationMcp': allowConversationMcp,
    'delegationEnabled': delegationEnabled,
    'generalSubagentEnabled': generalSubagentEnabled,
    'delegateAssistantIds': delegateAssistantIds,
    'availableAsSubagent': availableAsSubagent,
    'subagentDescription': subagentDescription,
    'localToolIds': localToolIds,
    'todoEnabled': todoEnabled,
    'todoPrompt': todoPrompt,
    'imageToolDefaults': imageToolDefaults,
    'defaultWorkspaceId': defaultWorkspaceId,
    'defaultWorkspaceSetup': defaultWorkspaceSetup.name,
    'skillIds': skillIds,
    'healthDataTypeIds': healthDataTypeIds,
    'background': background,
    'useGradientBackground': useGradientBackground,
    'gradientBackgroundAnimated': gradientBackgroundAnimated,
    'gradientBackgroundPhase': gradientBackgroundPhase,
    'gradientBackgroundOffsetX': gradientBackgroundOffsetX,
    'gradientBackgroundOffsetY': gradientBackgroundOffsetY,
    'customHeaders': customHeaders,
    'customBody': customBody,
    'enableMemory': enableMemory,
    'useUserProfile': useUserProfile,
    'memoryFullInjectionTypes': MemoryType.values
        .where(memoryFullInjectionTypes.contains)
        .map(MemoryEntry.typeToString)
        .toList(),
    'autoOrganizeMemory': autoOrganizeMemory,
    'memoryOrganizeEveryNTurns': memoryOrganizeEveryNTurns,
    'memorySmartAddMode': memorySmartAddModeToString(memorySmartAddMode),
    'memoryWriteScope': memoryWriteScopeToString(memoryWriteScope),
    'allowPastConversationRecall': allowPastConversationRecall,
    'generateConversationSummary': generateConversationSummary,
    'recentChatsSummaryMessageCount': recentChatsSummaryMessageCount,
    'appendCurrentTimeToUserMessage': appendCurrentTimeToUserMessage,
    'useIso8601TimeFormat': useIso8601TimeFormat,
    'presetMessages': PresetMessage.encodeList(presetMessages),
    'regexRules': regexRules.map((e) => e.toJson()).toList(),
  };

  static ReasoningRequest? _readReasoning(Object? value) {
    if (value is Map) return ReasoningRequest.fromJson(value);
    return null;
  }

  static double _readGradientBackgroundPhase(Object? value) =>
      value is num && value.isFinite && value >= 0
      ? value.toDouble()
      : defaultGradientBackgroundPhase;

  static Assistant fromJson(Map<String, dynamic> json) => Assistant(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    avatar: json['avatar'] as String?,
    useAssistantAvatar: json['useAssistantAvatar'] as bool? ?? false,
    useAssistantName: json['useAssistantName'] as bool? ?? false,
    chatModelProvider: json['chatModelProvider'] as String?,
    chatModelId: json['chatModelId'] as String?,
    temperature: (json['temperature'] as num?)?.toDouble(),
    topP: (json['topP'] as num?)?.toDouble(),
    contextMessageSize: (json['contextMessageSize'] as num?)?.toInt() ?? 64,
    limitContextMessages: json['limitContextMessages'] as bool? ?? false,
    streamOutput: json['streamOutput'] as bool? ?? true,
    reasoning: _readReasoning(json['reasoning']),
    maxTokens: (json['maxTokens'] as num?)?.toInt(),
    systemPrompt: (json['systemPrompt'] as String?) ?? '',
    allowConversationSystemPrompt:
        (json['allowConversationSystemPrompt'] as bool?) ?? false,
    allowConversationPromptInjection:
        (json['allowConversationPromptInjection'] as bool?) ?? false,
    messageTemplate: (json['messageTemplate'] as String?) ?? '{{ message }}',
    searchEnabled: json['searchEnabled'] as bool? ?? false,
    mcpServerIds:
        (json['mcpServerIds'] as List?)?.cast<String>() ?? const <String>[],
    allowConversationMcp: json['allowConversationMcp'] as bool? ?? false,
    delegationEnabled: json['delegationEnabled'] == true,
    generalSubagentEnabled: json['generalSubagentEnabled'] as bool? ?? true,
    delegateAssistantIds:
        (json['delegateAssistantIds'] as List?)?.whereType<String>().toList() ??
        const [],
    availableAsSubagent: json['availableAsSubagent'] == true,
    subagentDescription: (json['subagentDescription'] as String? ?? '')
        .characters
        .take(300)
        .toString(),
    localToolIds:
        (json['localToolIds'] as List?)?.cast<String>() ?? const <String>[],
    todoEnabled: json['todoEnabled'] as bool? ?? true,
    todoPrompt: json['todoPrompt'] as String? ?? '',
    imageToolDefaults: {
      if (json['imageToolDefaults'] case final Map models)
        for (final entry in models.entries)
          if (entry.key is String && entry.value is Map)
            entry.key as String: {
              for (final option in (entry.value as Map).entries)
                if (option.key is String && option.value is String)
                  option.key as String: option.value as String,
            },
    },
    defaultWorkspaceId: json['defaultWorkspaceId'] as String?,
    defaultWorkspaceSetup:
        DefaultWorkspaceSetup.values
            .where((value) => value.name == json['defaultWorkspaceSetup'])
            .firstOrNull ??
        ((json['defaultWorkspaceId'] as String?)?.isNotEmpty == true
            ? DefaultWorkspaceSetup.completed
            : DefaultWorkspaceSetup.suggest),
    skillIds: json['skillIds'] == null
        ? null
        : (json['skillIds'] as List).map((e) => e.toString()).toList(),
    healthDataTypeIds: HealthDataTypeIds.parseStoredIds(
      json['healthDataTypeIds'],
    ),
    background: json['background'] as String?,
    useGradientBackground: json['useGradientBackground'] as bool? ?? false,
    gradientBackgroundAnimated:
        json['gradientBackgroundAnimated'] as bool? ?? true,
    gradientBackgroundPhase: _readGradientBackgroundPhase(
      json['gradientBackgroundPhase'],
    ),
    gradientBackgroundOffsetX:
        ((json['gradientBackgroundOffsetX'] as num?)?.toDouble() ?? 0).clamp(
          -1.0,
          1.0,
        ),
    gradientBackgroundOffsetY:
        ((json['gradientBackgroundOffsetY'] as num?)?.toDouble() ?? 0).clamp(
          -1.0,
          1.0,
        ),
    customHeaders: (() {
      final raw = json['customHeaders'];
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map(
              (e) => {
                'name': (e['name'] ?? e['key'] ?? '').toString(),
                'value': (e['value'] ?? '').toString(),
              },
            )
            .toList();
      }
      return const <Map<String, String>>[];
    })(),
    customBody: (() {
      final raw = json['customBody'];
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map(
              (e) => {
                'key': (e['key'] ?? e['name'] ?? '').toString(),
                'value': (e['value'] ?? '').toString(),
              },
            )
            .toList();
      }
      return const <Map<String, String>>[];
    })(),
    enableMemory: json['enableMemory'] as bool? ?? false,
    useUserProfile: json['useUserProfile'] as bool? ?? true,
    memoryFullInjectionTypes: Set<MemoryType>.unmodifiable(
      MemoryType.values.where(
        (type) =>
            (json['memoryFullInjectionTypes'] as List?)?.contains(
              MemoryEntry.typeToString(type),
            ) ??
            false,
      ),
    ),
    autoOrganizeMemory: json['autoOrganizeMemory'] as bool? ?? false,
    memoryOrganizeEveryNTurns: (() {
      final raw = (json['memoryOrganizeEveryNTurns'] as num?)?.toInt();
      if (raw == null ||
          raw < minMemoryOrganizeEveryNTurns ||
          raw > maxMemoryOrganizeEveryNTurns) {
        return defaultMemoryOrganizeEveryNTurns;
      }
      return raw;
    })(),
    memorySmartAddMode: memorySmartAddModeFromString(
      json['memorySmartAddMode'] as String?,
    ),
    memoryWriteScope: memoryWriteScopeFromString(
      json['memoryWriteScope'] as String?,
    ),
    // Legacy `enableRecentChatsReference` maps onto allowPastConversationRecall.
    allowPastConversationRecall:
        json['allowPastConversationRecall'] as bool? ??
        json['enableRecentChatsReference'] as bool? ??
        false,
    generateConversationSummary:
        json['generateConversationSummary'] as bool? ?? false,
    recentChatsSummaryMessageCount: (() {
      final raw = (json['recentChatsSummaryMessageCount'] as num?)?.toInt();
      if (raw == null || raw < 1) {
        return defaultRecentChatsSummaryMessageCount;
      }
      return raw;
    })(),
    appendCurrentTimeToUserMessage:
        json['appendCurrentTimeToUserMessage'] as bool? ?? false,
    useIso8601TimeFormat: json['useIso8601TimeFormat'] as bool? ?? false,
    presetMessages: (() {
      try {
        return PresetMessage.decodeList(json['presetMessages']);
      } catch (_) {
        return const <PresetMessage>[];
      }
    })(),
    regexRules: (() {
      final raw = json['regexRules'];
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map((e) => AssistantRegex.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
      return const <AssistantRegex>[];
    })(),
  );

  static String memorySmartAddModeToString(MemorySmartAddMode mode) {
    switch (mode) {
      case MemorySmartAddMode.batched:
        return 'batched';
      case MemorySmartAddMode.perItem:
        return 'perItem';
    }
  }

  static MemorySmartAddMode memorySmartAddModeFromString(String? value) {
    switch (value) {
      case 'perItem':
        return MemorySmartAddMode.perItem;
      case 'batched':
      default:
        return MemorySmartAddMode.batched;
    }
  }

  static String memoryWriteScopeToString(MemoryWriteScope scope) {
    switch (scope) {
      case MemoryWriteScope.alwaysGlobal:
        return 'alwaysGlobal';
      case MemoryWriteScope.alwaysAssistant:
        return 'alwaysAssistant';
      case MemoryWriteScope.toolDefaultGlobal:
        return 'toolDefaultGlobal';
      case MemoryWriteScope.toolDefaultAssistant:
        return 'toolDefaultAssistant';
    }
  }

  static MemoryWriteScope memoryWriteScopeFromString(String? value) {
    switch (value) {
      case 'alwaysAssistant':
        return MemoryWriteScope.alwaysAssistant;
      case 'toolDefaultGlobal':
        return MemoryWriteScope.toolDefaultGlobal;
      case 'toolDefaultAssistant':
        return MemoryWriteScope.toolDefaultAssistant;
      case 'alwaysGlobal':
      default:
        return MemoryWriteScope.alwaysGlobal;
    }
  }

  static String encodeList(List<Assistant> list) =>
      jsonEncode(list.map((e) => e.toJson()).toList());
  static List<Assistant> decodeList(String raw) {
    try {
      final arr = jsonDecode(raw) as List<dynamic>;
      return [
        for (final e in arr) Assistant.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return const <Assistant>[];
    }
  }
}
