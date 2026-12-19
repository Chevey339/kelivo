import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/assistant_regex.dart';
import 'package:Kelivo/core/models/instruction_injection.dart';
import 'package:Kelivo/core/models/quick_phrase.dart';
import 'package:Kelivo/core/models/scheduled_task.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/app_control/command.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Every serialized field must have a command option, a handler-owned alias,
  // or an explicit reason it stays under the control of the app or its UI.
  Set<String> options(Map<String, ControlOption> fields) => {
    for (final e in fields.entries) e.value.key ?? e.key,
  };
  void accounted(Fields json, Set<String> fields) =>
      expect(json.keys.toSet().difference(fields), isEmpty);
  test('provider configuration fields have an exposure decision', () {
    final cfg = ProviderConfig(
      id: 'id',
      enabled: true,
      name: 'name',
      apiKey: '',
      baseUrl: 'https://example.test',
      conversationIdHeader: 'X-Session-Id',
      defaultContextWindow: 4096,
      learnedContextWindows: {'route': 8192},
      priceRate: 2,
      topUpRate: 1,
      topUpCurrency: 'USD',
      balanceRefreshOnReply: true,
      balanceRefreshInterval: 10,
    );
    accounted(cfg.toJson(), {
      ...options(providerFields),
      // Identity and the model/key subcommands.
      'id', 'models', 'disabledModels', 'apiKeys', 'keyManagement',
      // Endpoint-specific advanced settings, custom routes and network secrets.
      'autoVersionDisabled',
      'chatPath',
      'useResponseApi',
      'vertexAI',
      'location',
      'projectId',
      'serviceAccountJson',
      'conversationIdHeader',
      'customHeaders',
      'customBody',
      'proxyEnabled',
      'proxyType',
      'proxyHost',
      'proxyPort',
      'proxyUsername',
      'proxyPassword',
      'modelOverrides',
      // Account authorization and data learned from the server.
      'oauthProvider',
      'oauthCredentials',
      'oauthModelsSyncedAt',
      'oauthModelsClientVersion',
      'learnedContextWindows',
      // Billing, tuning and presentation remain in provider settings.
      'avatarType',
      'avatarValue',
      'avatarMonochrome',
      'balanceEnabled',
      'balanceApiPath',
      'balanceResultPath',
      'balanceMethod',
      'balanceHeaders',
      'balanceBody',
      'balanceRefreshInterval',
      'balanceRefreshOnReply',
      'priceRate',
      'topUpRate',
      'topUpCurrency',
      'defaultContextWindow',
      'requestBudget',
      'claudePromptCachingEnabled',
      'claudePromptCachingTtl',
      'promptCacheKeyEnabled',
      'aihubmixAppCodeEnabled',
    });
  });
  test(
    'assistant grants, private network data and memory policy remain UI-only',
    () {
      accounted(const Assistant(id: 'a', name: 'A').toJson(), {
        ...options(assistantFields),
        'id',
        'chatModelProvider',
        'chatModelId',
        'regexRules',
        // Permission grants, bindings and request overrides.
        'allowConversationSystemPrompt',
        'allowConversationPromptInjection',
        'searchEnabled',
        'mcpServerIds',
        'allowConversationMcp',
        // Delegation and the roster opt-in are configured by the user together.
        'delegationEnabled',
        'generalSubagentEnabled',
        'delegateAssistantIds',
        'availableAsSubagent',
        'subagentDescription',
        'localToolIds',
        'imageToolDefaults',
        'skillIds',
        'healthDataTypeIds',
        'defaultWorkspaceId',
        'defaultWorkspaceSetup',
        'customHeaders',
        'customBody',
        // Dedicated memory tools and settings.
        'enableMemory',
        'useUserProfile',
        'memoryFullInjectionTypes',
        'autoOrganizeMemory',
        'memoryOrganizeEveryNTurns',
        'memorySmartAddMode',
        'memoryWriteScope',
        'allowPastConversationRecall',
        'generateConversationSummary',
        'recentChatsSummaryMessageCount',
        // Presentation and advanced prompt composition.
        'avatar',
        'useAssistantAvatar',
        'useAssistantName',
        'background',
        'useGradientBackground',
        'gradientBackgroundAnimated',
        'gradientBackgroundPhase',
        'gradientBackgroundOffsetX',
        'gradientBackgroundOffsetY',
        'reasoning',
        'messageTemplate',
        'presetMessages',
        'appendCurrentTimeToUserMessage',
        'useIso8601TimeFormat',
      });
      accounted(
        const AssistantRegex(
          id: 'r',
          name: 'r',
          pattern: 'x',
          replacement: 'y',
        ).toJson(),
        {...options(regexFields), 'id'},
      );
    },
  );
  test(
    'scoped resources expose content while preserving owner and execution state',
    () {
      for (final transport in McpTransportType.values) {
        accounted(
          McpServerConfig(
            id: 'm',
            enabled: true,
            name: 'm',
            transport: transport,
            workingDirectory: 'cwd',
            workspaceId: 'w',
            oauthRedirectUri: 'test:',
          ).toJson(),
          {
            ...options(mcpFields), 'id',
            // Discovery, authorization and workspace/tool grants are managed by the host.
            'tools',
            'oauth',
            'oauthClient',
            'oauthRedirectUri',
            'workspaceId',
            'workspaceBinding',
            'workingDirectory',
            'toolPreferencesOnly',
          },
        );
      }
      accounted(const QuickPhrase(id: 'p', title: 'p', content: 'c').toJson(), {
        'id',
        'title',
        'content',
        'isGlobal',
        'assistantId',
      });
      accounted(
        const InstructionInjection(id: 'i', title: 'i', prompt: 'c').toJson(),
        {'id', 'title', 'prompt', 'group'},
      );
      accounted(
        const ScheduledTask(
          id: 't',
          name: 't',
          prompt: 'p',
          assistantId: 'a',
          hour: 8,
          minute: 30,
        ).toStoredJson(),
        {
          // Name, prompt, local schedule and enabled state are editable. Owner is a scope.
          'id',
          'name',
          'prompt',
          'assistantId',
          'hour',
          'minute',
          'weekdays',
          'onceDate',
          'enabled',
          // Conversation targeting, preparation and notifications stay in the task editor.
          'mode',
          'conversationId',
          'messageId',
          'modelProvider',
          'modelId',
          'startDate',
          'endDate',
          'allowPreparation',
          'preparationPrompt',
          'contextPolicy',
          'unavailablePolicy',
          'notify',
          'showPreview',
          'preparationWindowMinutes',
          'maxPrepareAttempts',
          'preparationCooldownMinutes',
          // Only the scheduler writes execution state.
          'revision', 'scheduleRevision', 'nextRunAt', 'exhausted', 'runs',
        },
      );
    },
  );
}
