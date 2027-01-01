// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get avatarInputInvalid =>
      'Enter a valid icon name or an HTTP(S) image URL.';

  @override
  String get modelAvatarTitle => 'Model icon';

  @override
  String get avatarColor => 'Color';

  @override
  String get avatarMonochrome => 'Monochrome';

  @override
  String get settingsSearchHint => 'Search settings';

  @override
  String get settingsSearchCancel => 'Cancel';

  @override
  String get settingsSearchClear => 'Clear search';

  @override
  String get settingsSearchSuggestions => 'Quick access';

  @override
  String get settingsSearchNoResults => 'No settings found';

  @override
  String get settingsSearchNoResultsHint =>
      'Try a different name or a shorter keyword.';

  @override
  String settingsSearchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String get helloWorld => 'Hello World!';

  @override
  String get settingsPageBackButton => 'Back';

  @override
  String get settingsPageTitle => 'Settings';

  @override
  String get settingsPageDarkMode => 'Dark';

  @override
  String get settingsPageLightMode => 'Light';

  @override
  String get settingsPageSystemMode => 'System';

  @override
  String get settingsPageWarningMessage =>
      'Some services are not configured; features may be limited.';

  @override
  String get settingsPageGeneralSection => 'General';

  @override
  String get settingsPageColorMode => 'Color Mode';

  @override
  String get settingsPageDisplay => 'Preferences';

  @override
  String get settingsPageDisplaySubtitle =>
      'Appearance, behavior, and interaction preferences';

  @override
  String get settingsPageAssistant => 'Assistant';

  @override
  String get settingsPageAssistantSubtitle => 'Default assistant and style';

  @override
  String get settingsPageModelsServicesSection => 'Models & Services';

  @override
  String get settingsPageDefaultModel => 'Default Model';

  @override
  String get settingsPageProviders => 'Providers';

  @override
  String get settingsPageHotkeys => 'Hotkeys';

  @override
  String get settingsPageSearch => 'Search';

  @override
  String get settingsPageTts => 'TTS';

  @override
  String get settingsPageMcp => 'MCP';

  @override
  String get settingsPageQuickPhrase => 'Quick Phrase';

  @override
  String get settingsPageInstructionInjection => 'Instruction Injection';

  @override
  String get settingsPageDataSection => 'Data';

  @override
  String get settingsPageBackup => 'Backup';

  @override
  String get settingsPageChatStorage => 'Chat Storage';

  @override
  String get settingsPageCalculating => 'Calculating…';

  @override
  String get storageSpacePageTitle => 'Storage Space';

  @override
  String get storageSpaceRefreshTooltip => 'Refresh';

  @override
  String get storageSpaceLoadFailed =>
      'Could not load files or check which images are in use. Please refresh and try again.';

  @override
  String get storageSpaceCopyErrorDetails => 'Copy error details';

  @override
  String get storageAttachmentChecking => 'Checking attachment usage…';

  @override
  String get storageAttachmentCheckFailed =>
      'Could not check attachment usage. Refresh to try again.';

  @override
  String get storageSpaceCopyErrorFailed =>
      'Could not copy the error details. Please try again.';

  @override
  String get storageSpaceTotalLabel => 'Used';

  @override
  String storageSpaceClearableLabel(String size) {
    return 'Clearable: $size';
  }

  @override
  String storageSpaceClearableHint(String size) {
    return 'Safe to clear: $size';
  }

  @override
  String get storageSpaceCategoryImages => 'Images';

  @override
  String get storageSpaceCategoryFiles => 'Files';

  @override
  String get storageSpaceCategoryFonts => 'Fonts';

  @override
  String get storageSpaceCategoryLocalModels => 'Local Models';

  @override
  String get storageSpaceOtherHint =>
      'Fonts, downloaded local models, and other app files.';

  @override
  String get storageSpaceSubOtherApp => 'App files';

  @override
  String get storageSpaceCategoryChatData => 'Chat Records';

  @override
  String get storageSpaceCategoryLegacyChatData => 'Chat Records (Old)';

  @override
  String get storageSpaceCategoryRestoreTraces => 'Restore Traces';

  @override
  String get storageSpaceCategoryDisplacedDatabases => 'Set-Aside Databases';

  @override
  String get storageSpaceSubDisplacedDatabases =>
      'Kept before an automatic rebuild';

  @override
  String get storageSpaceClearDisplacedDatabasesConfirmMessage =>
      'Delete these set-aside databases? Kelivo kept them when it rebuilt its database, and they may be the only surviving copy of those chats and settings. This cannot be undone.';

  @override
  String get storageSpaceRestoreTracesHint =>
      'Previous data snapshots kept after completed restores. Clearing them does not affect the current app data.';

  @override
  String get storageSpaceClearRestoreTracesButton => 'Clear Restore Traces';

  @override
  String get storageSpaceClearDisplacedDatabasesButton =>
      'Delete Set-Aside Databases';

  @override
  String get storageSpaceClearRestoreTracesConfirmMessage =>
      'Clear completed restore snapshots? Your current database, settings, and files will not be affected.';

  @override
  String get storageSpaceSubCompletedRestoreRuns =>
      'Completed restore snapshots';

  @override
  String get storageSpaceCategoryCache => 'Cache';

  @override
  String get storageSpaceCategoryLogs => 'Logs';

  @override
  String get storageSpaceCategoryOther => 'Other';

  @override
  String get storageSpaceSafeToClearHint =>
      'Safe to clear. This will not affect your chat history.';

  @override
  String get storageSpaceLegacyChatDataHint =>
      'These are retained Hive files from before the SQLite migration. Clearing them does not delete your current chat records.';

  @override
  String get storageSpaceNotSafeToClearHint =>
      'May affect your chat history. Delete with care.';

  @override
  String get storageSpaceBreakdownTitle => 'Breakdown';

  @override
  String get storageSpaceSubChatMessages => 'Messages';

  @override
  String get storageSpaceSubChatConversations => 'Conversations';

  @override
  String get storageSpaceSubChatToolEvents => 'Tool events';

  @override
  String get storageSpaceSubChatDatabase => 'Chat database';

  @override
  String get storageSpaceSubChatWriteAheadLog => 'Write-ahead log';

  @override
  String get storageSpaceSubChatSharedMemory => 'Shared memory index';

  @override
  String get storageSpaceSubCacheAvatars => 'Avatar cache';

  @override
  String get storageSpaceSubCacheOther => 'Other cache';

  @override
  String get storageSpaceSubCacheSystem => 'System cache';

  @override
  String get storageSpaceSubLogsContext => 'Context logs';

  @override
  String get storageSpaceSubLogsFlutter => 'Flutter logs';

  @override
  String get storageSpaceSubLogsRequests => 'Network logs';

  @override
  String get storageSpaceSubLogsOther => 'Other logs';

  @override
  String get storageSpaceClearConfirmTitle => 'Confirm clear';

  @override
  String storageSpaceClearConfirmMessage(String targetName) {
    return 'Clear $targetName?';
  }

  @override
  String get storageSpaceClearButton => 'Clear';

  @override
  String storageSpaceClearDone(String targetName) {
    return '$targetName cleared';
  }

  @override
  String storageSpaceClearFailed(String error) {
    return 'Clear failed: $error';
  }

  @override
  String get storageSpaceClearAvatarCacheButton => 'Clear Avatar Cache';

  @override
  String get storageSpaceClearCacheButton => 'Clear Cache';

  @override
  String get storageSpaceClearLogsButton => 'Clear Logs';

  @override
  String get storageSpaceClearLegacyChatDataButton => 'Clear Old Chat Records';

  @override
  String get storageSpaceExportLegacyChatFileButton => 'Export';

  @override
  String storageSpaceExportDone(Object fileName) {
    return '$fileName exported';
  }

  @override
  String storageSpaceExportFailed(Object error) {
    return 'Export failed: $error';
  }

  @override
  String get storageSpaceClearLegacyChatDataConfirmMessage =>
      'Clear the retained old chat files? Your current SQLite chat records will remain available.';

  @override
  String get storageSpaceViewLogsButton => 'View Logs';

  @override
  String get storageSpaceDeleteConfirmTitle => 'Confirm deletion';

  @override
  String storageSpaceDeleteUploadsConfirmMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected attachments',
      one: '$count selected attachment',
    );
    return 'Delete $_temp0 and their chat copies? All affected chats will keep their text and mark these attachments as deleted. Attachments needed by other features will be kept.';
  }

  @override
  String storageSpaceDeletedUploadsDone(int count) {
    return 'Deleted $count items';
  }

  @override
  String get storageSpaceNoUploads => 'No items';

  @override
  String get storageSpaceSelectAll => 'Select all';

  @override
  String get storageSpaceClearSelection => 'Clear selection';

  @override
  String storageSpaceSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String storageSpaceUploadsCount(int count) {
    return '$count items';
  }

  @override
  String get storageSpaceSortLabel => 'Sort';

  @override
  String get storageSpaceSortNewest => 'Newest';

  @override
  String get storageSpaceSortOldest => 'Oldest';

  @override
  String get storageSpaceSortLargest => 'Largest';

  @override
  String get storageSpaceSortSmallest => 'Smallest';

  @override
  String get settingsPageAboutSection => 'About';

  @override
  String get settingsPageAbout => 'About';

  @override
  String get settingsPageStatistics => 'Statistics';

  @override
  String get settingsPageDocs => 'Docs';

  @override
  String get settingsPageLogs => 'Logs';

  @override
  String get settingsPageSponsor => 'Sponsor';

  @override
  String get settingsPageShare => 'Share';

  @override
  String get statsPageTitle => 'Statistics';

  @override
  String get statsPageRangeAllTime => 'All Time';

  @override
  String get statsPageRangeLast30Days => '30 Days';

  @override
  String get statsPageRangeCustom => 'Custom';

  @override
  String get statsPageHeatmapTitle => 'Chat Heatmap';

  @override
  String get statsPageHeatmapLess => 'Less';

  @override
  String get statsPageHeatmapMore => 'More';

  @override
  String get statsPageModelColumn => 'Model';

  @override
  String get statsPageAssistantColumn => 'Assistant';

  @override
  String get statsPageEmptyTitle => 'No usage recorded';

  @override
  String get statsPageUnknownProvider => 'Unknown Provider';

  @override
  String get statsPageUnknownAssistant => 'Default Assistant';

  @override
  String get statsPageUnknownModel => 'Unknown Model';

  @override
  String get statsPageUnknownTopic => 'Untitled Topic';

  @override
  String get statsPageCustomRangeTitle => 'Custom Range';

  @override
  String get statsPageCustomRangeStart => 'Start';

  @override
  String get statsPageCustomRangeEnd => 'End';

  @override
  String get statsPageCustomRangeCancel => 'Cancel';

  @override
  String get statsPageCustomRangeApply => 'Apply';

  @override
  String get sponsorPageMethodsSectionTitle => 'Sponsorship Methods';

  @override
  String get sponsorPageSponsorsSectionTitle => 'Sponsors';

  @override
  String get sponsorPageEmpty => 'No sponsors yet';

  @override
  String get sponsorPageAfdianTitle => 'Afdian';

  @override
  String get sponsorPageAfdianSubtitle => 'afdian.com/a/kelivo';

  @override
  String get sponsorPageWeChatTitle => 'WeChat Sponsor';

  @override
  String get sponsorPageWeChatSubtitle => 'WeChat sponsor code';

  @override
  String get sponsorPageScanQrHint => 'Scan the QR code to sponsor';

  @override
  String get languageDisplaySimplifiedChinese => 'Simplified Chinese';

  @override
  String get languageDisplayEnglish => 'English';

  @override
  String get languageDisplayTraditionalChinese => 'Traditional Chinese';

  @override
  String get languageDisplayJapanese => 'Japanese';

  @override
  String get languageDisplayKorean => 'Korean';

  @override
  String get languageDisplayFrench => 'French';

  @override
  String get languageDisplayGerman => 'German';

  @override
  String get languageDisplayItalian => 'Italian';

  @override
  String get languageDisplaySpanish => 'Spanish';

  @override
  String get languageSelectSheetTitle => 'Select Translation Language';

  @override
  String get languageSelectSheetClearButton => 'Clear Translation';

  @override
  String get homePageClearContext => 'Clear Context';

  @override
  String contextMessageCount(int count) {
    return '$count messages';
  }

  @override
  String contextMessageCountLimited(int actual, int configured) {
    return '$actual/$configured messages';
  }

  @override
  String get homePageDefaultAssistant => 'Default Assistant';

  @override
  String get mermaidExportPng => 'Export PNG';

  @override
  String get mermaidExportFailed => 'Export failed';

  @override
  String get mermaidImageTab => 'Image';

  @override
  String get mermaidCodeTab => 'Code';

  @override
  String get mermaidFullScreen => 'Full screen';

  @override
  String get mermaidGeneratingImage => 'Generating image';

  @override
  String get mermaidGenerationFailedHint =>
      'Generation failed. Try asking another way.';

  @override
  String get mermaidPreviewOpen => 'Open Preview';

  @override
  String get mermaidPreviewOpenFailed => 'Cannot open preview';

  @override
  String get assistantProviderDefaultAssistantName => 'Default Assistant';

  @override
  String get assistantProviderSampleAssistantName => 'Sample Assistant';

  @override
  String get assistantProviderNewAssistantName => 'New Assistant';

  @override
  String assistantProviderSampleAssistantSystemPrompt(String model_name) {
    return 'You are $model_name, a helpful AI assistant. Answer accurately and concisely; say when you are unsure. Prefer clear structure (short paragraphs or lists) when it helps. Reply in the user\'s language by default.';
  }

  @override
  String get displaySettingsPageLanguageTitle => 'App Language';

  @override
  String get displaySettingsPageLanguageSubtitle => 'Choose interface language';

  @override
  String get assistantTagsManageTitle => 'Manage Tags';

  @override
  String get assistantTagsCreateButton => 'Create';

  @override
  String get assistantTagsCreateDialogTitle => 'Create Tag';

  @override
  String get assistantTagsCreateDialogOk => 'Create';

  @override
  String get assistantTagsCreateDialogCancel => 'Cancel';

  @override
  String get assistantTagsNameHint => 'Tag name';

  @override
  String get assistantTagsRenameButton => 'Rename';

  @override
  String get assistantTagsRenameDialogTitle => 'Rename Tag';

  @override
  String get assistantTagsRenameDialogOk => 'Rename';

  @override
  String get assistantTagsDeleteButton => 'Delete';

  @override
  String get assistantTagsDeleteConfirmTitle => 'Delete Tag';

  @override
  String get assistantTagsDeleteConfirmContent =>
      'Are you sure you want to delete this tag?';

  @override
  String get assistantTagsDeleteConfirmOk => 'Delete';

  @override
  String get assistantTagsDeleteConfirmCancel => 'Cancel';

  @override
  String get assistantTagsContextMenuEditAssistant => 'Edit Assistant';

  @override
  String get assistantTagsContextMenuManageTags => 'Manage Tags';

  @override
  String get mcpTransportOptionStdio => 'STDIO';

  @override
  String get mcpTransportTagStdio => 'STDIO';

  @override
  String get mcpTransportTagInmemory => 'Built-in';

  @override
  String get mcpTransportTagSse => 'SSE';

  @override
  String get mcpTransportTagHttp => 'HTTP';

  @override
  String get mcpServerEditSheetStdioCommandLabel => 'Command';

  @override
  String get mcpServerEditSheetStdioArgumentsLabel => 'Arguments';

  @override
  String get mcpServerEditSheetStdioWorkingDirectoryLabel =>
      'Working Directory (optional)';

  @override
  String get mcpWorkspaceBindingLabel => 'Bind workspace (optional)';

  @override
  String get mcpFollowConversationWorkspace => 'Follow conversation workspace';

  @override
  String mcpFollowConversationWorkspaceHint(int limit) {
    return 'Mount this chat’s workspace at /workspace. An unbound chat starts without a workspace mount. Up to $limit processes are shared across servers in this mode. Idle processes close automatically.';
  }

  @override
  String get mcpStatusOnDemand => 'Starts on demand';

  @override
  String get mcpWorkspaceBindingHint =>
      'The server can access this workspace at /workspace. Leave Working Directory empty to start there. The binding stays fixed when you switch chats.';

  @override
  String get mcpWorkspaceBindingMobileOnly =>
      'Workspace binding is available in the mobile Linux environment. Unbind it to run this server on desktop.';

  @override
  String get mcpServerEditSheetStdioEnvironmentTitle => 'Environment';

  @override
  String get mcpServerEditSheetStdioEnvNameLabel => 'Name';

  @override
  String get mcpServerEditSheetStdioEnvValueLabel => 'Value';

  @override
  String get mcpServerEditSheetStdioAddEnv => 'Add Env';

  @override
  String get mcpServerEditSheetStdioCommandRequired =>
      'Command is required for STDIO';

  @override
  String get assistantTagsContextMenuDeleteAssistant => 'Delete Assistant';

  @override
  String get assistantTagsClearTag => 'Clear Tag';

  @override
  String get displaySettingsPageLanguageChineseLabel => 'Simplified Chinese';

  @override
  String get displaySettingsPageLanguageEnglishLabel => 'English';

  @override
  String get homePagePleaseSelectModel => 'Please select a model first';

  @override
  String get homePagePleaseSetupTranslateModel =>
      'Please set a translation model first';

  @override
  String get homePageTranslating => 'Translating...';

  @override
  String homePageTranslateFailed(String error) {
    return 'Translation failed: $error';
  }

  @override
  String get chatServiceDefaultConversationTitle => 'New Chat';

  @override
  String get userProviderDefaultUserName => 'User';

  @override
  String get homePageDeleteMessage => 'Delete This Version';

  @override
  String get homePageDeleteMessageConfirm =>
      'Are you sure you want to delete this version? This cannot be undone.';

  @override
  String get homePageDeleteOtherVersions => 'Delete Other Versions';

  @override
  String homePageDeleteOtherVersionsConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count other versions will be deleted.',
      one: '$count other version will be deleted.',
    );
    return 'Keep this version of the message? $_temp0 This cannot be undone.';
  }

  @override
  String get homePageDeleteAllVersions => 'Delete All Versions';

  @override
  String get homePageDeleteAllVersionsConfirm =>
      'Are you sure you want to delete all versions of this message? This cannot be undone.';

  @override
  String get homePageCancel => 'Cancel';

  @override
  String get homePageDelete => 'Delete';

  @override
  String get homePageSelectMessagesToShare => 'Please select messages to share';

  @override
  String get homePageDone => 'Done';

  @override
  String get homePageDropToUpload => 'Drop files to upload';

  @override
  String get assistantEditPageTitle => 'Assistant';

  @override
  String get assistantEditPageNotFound => 'Assistant not found';

  @override
  String get assistantEditPageBasicTab => 'Basic';

  @override
  String get assistantEditPagePromptsTab => 'Prompts';

  @override
  String get assistantEditPageMcpTab => 'MCP';

  @override
  String get assistantEditPageQuickPhraseTab => 'Quick Phrase';

  @override
  String get assistantEditPageCustomTab => 'Custom';

  @override
  String get assistantEditPageRegexTab => 'Regex Replace';

  @override
  String get assistantEditPageLocalToolsTab => 'Local Tools';

  @override
  String get assistantEditTabLayoutTooltip => 'Customize tabs';

  @override
  String get assistantEditTabLayoutTitle => 'Customize tabs';

  @override
  String get assistantEditTabLayoutSubtitle =>
      'Drag tabs to reorder. Turn off tabs you do not need.';

  @override
  String get assistantEditOutlineModeTitle => 'Section list style';

  @override
  String get assistantEditOutlineModeSubtitle =>
      'Show an assistant overview first, then open each setting section from a list.';

  @override
  String get assistantEditTabLayoutResetTooltip => 'Reset tab layout';

  @override
  String get assistantEditTabLayoutAtLeastOneVisible =>
      'Keep at least one tab visible';

  @override
  String assistantEditTabLayoutDragHandle(String tab) {
    return 'Drag to reorder $tab';
  }

  @override
  String get assistantEditRegexDescription =>
      'Create regex rules to rewrite or visually adjust user/assistant messages.';

  @override
  String get assistantEditAddRegexButton => 'Add Regex Rule';

  @override
  String get assistantRegexAddTitle => 'Add Regex Rule';

  @override
  String get assistantRegexEditTitle => 'Edit Regex Rule';

  @override
  String get assistantRegexNameLabel => 'Rule Name';

  @override
  String get assistantRegexPatternLabel => 'Regular Expression';

  @override
  String get assistantRegexReplacementLabel => 'Replacement String';

  @override
  String get assistantRegexScopeLabel => 'Affecting Scope';

  @override
  String get assistantRegexScopeUser => 'User';

  @override
  String get assistantRegexScopeAssistant => 'Assistant';

  @override
  String get assistantRegexScopeVisualOnly => 'Visual Only';

  @override
  String get assistantRegexScopeReplaceOnly => 'Replace Only';

  @override
  String get assistantRegexAddAction => 'Add';

  @override
  String get assistantRegexSaveAction => 'Save';

  @override
  String get assistantRegexDeleteButton => 'Delete';

  @override
  String get assistantRegexValidationError =>
      'Please fill in the name, regex, and select at least one scope.';

  @override
  String get assistantRegexInvalidPattern => 'Invalid regular expression';

  @override
  String get assistantRegexCancelButton => 'Cancel';

  @override
  String get assistantRegexUntitled => 'Untitled Rule';

  @override
  String get assistantEditCustomHeadersTitle => 'Custom Headers';

  @override
  String get assistantEditCustomHeadersAdd => 'Add Header';

  @override
  String get assistantEditCustomHeadersEmpty => 'No headers added';

  @override
  String get assistantEditCustomBodyTitle => 'Custom Body';

  @override
  String get assistantEditCustomBodyAdd => 'Add Body';

  @override
  String get assistantEditCustomBodyEmpty => 'No body items added';

  @override
  String get assistantEditHeaderNameLabel => 'Header Name';

  @override
  String get assistantEditHeaderValueLabel => 'Header Value';

  @override
  String get assistantEditBodyKeyLabel => 'Body Key';

  @override
  String get assistantEditBodyValueLabel => 'Body Value (JSON)';

  @override
  String get assistantEditDeleteTooltip => 'Delete';

  @override
  String get assistantEditAssistantNameLabel => 'Assistant Name';

  @override
  String get assistantEditUseAssistantAvatarTitle => 'Use Assistant Avatar';

  @override
  String get assistantEditUseAssistantAvatarSubtitle =>
      'Use assistant avatar instead of model avatar';

  @override
  String get assistantEditUseAssistantNameTitle => 'Use Assistant Name';

  @override
  String get assistantEditChatModelTitle => 'Chat Model';

  @override
  String get assistantEditChatModelSubtitle =>
      'Default chat model for this assistant (fallback to global)';

  @override
  String get assistantEditTemperatureDescription =>
      'Controls randomness, range 0–2';

  @override
  String get assistantEditTopPDescription =>
      'Do not change unless you know what you are doing';

  @override
  String get assistantEditParameterDisabled =>
      'Disabled (uses provider default)';

  @override
  String get assistantEditParameterDisabled2 => 'Disabled (no restrictions)';

  @override
  String get assistantEditContextMessagesTitle => 'Context Messages';

  @override
  String get assistantEditContextMessagesDescription =>
      'How many recent messages to keep in context';

  @override
  String get assistantEditStreamOutputTitle => 'Stream Output';

  @override
  String get assistantEditStreamOutputDescription =>
      'Enable streaming responses';

  @override
  String get assistantEditThinkingBudgetTitle => 'Thinking';

  @override
  String get assistantEditReasoningFollowDefault => 'Follow model default';

  @override
  String get assistantEditReasoningClampedSubtitle =>
      'The actual level is clamped to what each model supports';

  @override
  String get assistantEditConfigureButton => 'Configure';

  @override
  String get assistantEditMaxTokensTitle => 'Max Tokens';

  @override
  String get assistantEditMaxTokensDescription => 'Leave empty for unlimited';

  @override
  String get assistantEditMaxTokensHint => 'Unlimited';

  @override
  String get assistantEditChatBackgroundTitle => 'Chat Background';

  @override
  String get assistantEditChatBackgroundDescription =>
      'Set a background image for this assistant';

  @override
  String get assistantEditChooseImageButton => 'Choose Image';

  @override
  String get assistantEditClearButton => 'Clear';

  @override
  String get desktopNavChatTooltip => 'Chat';

  @override
  String get desktopNavTranslateTooltip => 'Translate';

  @override
  String get desktopNavStorageTooltip => 'Storage';

  @override
  String get desktopNavGlobalSearchTooltip => 'Global Search';

  @override
  String get desktopNavThemeToggleTooltip => 'Theme';

  @override
  String get desktopNavSettingsTooltip => 'Settings';

  @override
  String get desktopAvatarMenuUseEmoji => 'Use emoji';

  @override
  String get cameraPermissionDeniedMessage =>
      'Camera unavailable: permission not granted.';

  @override
  String get openSystemSettings => 'Open Settings';

  @override
  String get desktopAvatarMenuChangeFromImage => 'Change from image…';

  @override
  String get desktopAvatarMenuReset => 'Reset avatar';

  @override
  String get assistantEditAvatarChooseImage => 'Choose Image';

  @override
  String get assistantEditAvatarChooseEmoji => 'Choose Emoji';

  @override
  String get assistantEditAvatarEnterLink => 'Enter Link';

  @override
  String get assistantEditAvatarImportQQ => 'Import from QQ';

  @override
  String get assistantEditAvatarReset => 'Reset';

  @override
  String get displaySettingsPageChatMessageBackgroundTitle =>
      'Chat Message Background';

  @override
  String get displaySettingsPageChatMessageBackgroundDefault => 'Default';

  @override
  String get displaySettingsPageChatMessageBackgroundFrosted => 'Frosted Glass';

  @override
  String get displaySettingsPageChatMessageBackgroundSolid => 'Solid Color';

  @override
  String get displaySettingsPageAndroidBackgroundChatTitle =>
      'Background Generation (Android)';

  @override
  String get displaySettingsPageIosBackgroundChatTitle =>
      'Background Generation (iOS)';

  @override
  String get iosBackgroundStatusOn => 'On';

  @override
  String get iosBackgroundStatusOff => 'Off';

  @override
  String get iosLiveActivityTitle => 'Live Activity';

  @override
  String get iosLiveActivitySubtitle =>
      'Show background replies on the Lock Screen and Dynamic Island when supported.';

  @override
  String get notificationChatCompletedTitle => 'Generation complete';

  @override
  String get notificationChatCompletedBody =>
      'Assistant reply has been generated';

  @override
  String get assistantEditEmojiDialogTitle => 'Choose Emoji';

  @override
  String get assistantEditEmojiDialogHint => 'Type or paste any emoji';

  @override
  String get assistantEditEmojiDialogCancel => 'Cancel';

  @override
  String get assistantEditEmojiDialogSave => 'Save';

  @override
  String get assistantEditImageUrlDialogTitle => 'Enter Image URL';

  @override
  String get assistantEditImageUrlDialogHint =>
      'e.g. https://example.com/avatar.png';

  @override
  String get assistantEditImageUrlDialogCancel => 'Cancel';

  @override
  String get assistantEditImageUrlDialogSave => 'Save';

  @override
  String get assistantEditQQAvatarDialogTitle => 'Import from QQ';

  @override
  String get assistantEditQQAvatarDialogHint => 'Enter QQ number (5-12 digits)';

  @override
  String get assistantEditQQAvatarRandomButton => 'Random One';

  @override
  String get assistantEditQQAvatarFailedMessage =>
      'Failed to fetch random QQ avatar. Please try again.';

  @override
  String get assistantEditQQAvatarDialogCancel => 'Cancel';

  @override
  String get assistantEditQQAvatarDialogSave => 'Save';

  @override
  String get assistantEditGalleryErrorMessage =>
      'Unable to open gallery. Try entering an image URL.';

  @override
  String get assistantEditGeneralErrorMessage =>
      'Something went wrong. Try entering an image URL.';

  @override
  String get providerDetailPageMultiKeyModeTitle => 'Multi-Key Mode';

  @override
  String get providerDetailPageManageKeysButton => 'Manage Keys';

  @override
  String get multiKeyPageTitle => 'Multi-Key Manager';

  @override
  String get multiKeyPageDetect => 'Detect';

  @override
  String get multiKeyPageAdd => 'Add';

  @override
  String get multiKeyPageAddHint =>
      'Enter API keys, separated by comma or space';

  @override
  String multiKeyPageImportedSnackbar(int n) {
    return 'Imported $n keys';
  }

  @override
  String get multiKeyPagePleaseAddModel => 'Please add a model first';

  @override
  String get multiKeyPageTotal => 'Total';

  @override
  String get multiKeyPageNormal => 'Normal';

  @override
  String get multiKeyPageError => 'Error';

  @override
  String get multiKeyPageAccuracy => 'Accuracy';

  @override
  String get multiKeyPageStrategyTitle => 'Load Balancing Strategy';

  @override
  String get multiKeyPageStrategyRoundRobin => 'Round Robin';

  @override
  String get multiKeyPageStrategyPriority => 'Priority';

  @override
  String get multiKeyPageStrategyLeastUsed => 'Least Used';

  @override
  String get multiKeyPageStrategyRandom => 'Random';

  @override
  String get multiKeyPageNoKeys => 'No API keys';

  @override
  String get multiKeyPageStatusActive => 'Active';

  @override
  String get multiKeyPageStatusDisabled => 'Disabled';

  @override
  String get multiKeyPageStatusError => 'Error';

  @override
  String get multiKeyPageStatusRateLimited => 'Rate Limited';

  @override
  String get multiKeyPageEditAlias => 'Edit Alias';

  @override
  String get multiKeyPageEdit => 'Edit';

  @override
  String get multiKeyPageKey => 'API Key';

  @override
  String get multiKeyPagePriority => 'Priority (1–10)';

  @override
  String get multiKeyPageDuplicateKeyWarning => 'This key already exists';

  @override
  String get multiKeyPageAlias => 'Alias';

  @override
  String get multiKeyPageCancel => 'Cancel';

  @override
  String get multiKeyPageSave => 'Save';

  @override
  String get multiKeyPageDelete => 'Delete';

  @override
  String get assistantEditSystemPromptTitle => 'System Prompt';

  @override
  String get assistantEditSystemPromptHint => 'Enter system prompt…';

  @override
  String get assistantEditSystemPromptImportButton => 'Import file';

  @override
  String get assistantEditSystemPromptImportSuccess =>
      'System prompt updated from file';

  @override
  String get assistantEditSystemPromptImportFailed => 'Failed to import file';

  @override
  String get assistantEditSystemPromptImportEmpty => 'File is empty';

  @override
  String get assistantEditAvailableVariables => 'Available variables:';

  @override
  String get assistantEditVariableDate => 'Date';

  @override
  String get assistantEditVariableTime => 'Time';

  @override
  String get assistantEditVariableDatetime => 'Datetime';

  @override
  String get assistantEditVariableModelId => 'Model ID';

  @override
  String get assistantEditVariableModelName => 'Model Name';

  @override
  String get assistantEditVariableLocale => 'Locale';

  @override
  String get assistantEditVariableTimezone => 'Timezone';

  @override
  String get assistantEditVariableSystemVersion => 'System Version';

  @override
  String get assistantEditVariableDeviceInfo => 'Device Info';

  @override
  String get assistantEditVariableBatteryLevel => 'Battery Level';

  @override
  String get assistantEditVariableNickname => 'Nickname';

  @override
  String get assistantEditVariableAssistantName => 'Assistant Name';

  @override
  String get assistantEditMessageTemplateTitle => 'Message Template';

  @override
  String get assistantEditVariableRole => 'Role';

  @override
  String get assistantEditVariableMessage => 'Message';

  @override
  String get assistantEditPreviewTitle => 'Preview';

  @override
  String get assistantEditPromptTimeVarWarning =>
      'Using time variables in the system prompt makes the beginning of every request different, so prompt caching cannot hit and both cost and time-to-first-token go up. If the model needs to know the current time, use the \"Append current time\" switch below.';

  @override
  String get assistantEditPromptIso8601Title => 'Use ISO 8601 format';

  @override
  String get assistantEditPromptIso8601Subtitle =>
      'Include the time zone offset, e.g. 2026-08-08T14:30:05+08:00';

  @override
  String get assistantEditPromptAppendTimeTitle => 'Append current time';

  @override
  String get assistantEditPromptAppendTimeSubtitle =>
      'Append the send time to the end of each user message. Time stays at the end of the request, so prompt caching is unaffected.';

  @override
  String get assistantEditPromptAppendTimeInfoTitle => 'Appended time format';

  @override
  String assistantEditPromptAppendTimeInfoBody(String example) {
    return 'When enabled, a blank line and then the following tag are appended at the end of each user message:\n\n$example\n\nThe timestamp is that message’s own send time, so it stays stable when you retry.';
  }

  @override
  String get assistantEditPromptAppendTimeInfoClose => 'Got it';

  @override
  String get assistantEditPromptTimeVarDialogTitle =>
      'System prompt contains time variables';

  @override
  String assistantEditPromptTimeVarDialogBody(String variables) {
    return 'Your system prompt uses $variables. The system prompt is re-rendered on every request, so time variables make the beginning of every request different and prompt caching cannot hit. Consider removing these variables and using \"Append current time\" instead — it puts the time at the end of the request and does not affect the prefix.';
  }

  @override
  String get assistantEditPromptTimeVarDialogRemove => 'Go remove';

  @override
  String get assistantEditPromptTimeVarDialogKeep => 'Enable anyway';

  @override
  String get codeBlockPreviewButton => 'Preview';

  @override
  String get codeBlockSaveAsButton => 'Save as file';

  @override
  String get codeBlockCollapseButton => 'Collapse';

  @override
  String get codeBlockExpandButton => 'Expand';

  @override
  String get codeBlockDefaultFileNameStem => 'code';

  @override
  String get markdownTableLabel => 'Table';

  @override
  String get markdownTableExportCsvTooltip => 'Export CSV';

  @override
  String get markdownTableSaveImageTooltip => 'Save to Gallery';

  @override
  String get markdownTableDefaultFileNameStem => 'table';

  @override
  String get markdownTableCopiedCsvSnackbar =>
      'CSV copied. Long press Copy to copy as image.';

  @override
  String get markdownTableCopiedMarkdownSnackbar => 'Table copied.';

  @override
  String codeBlockCollapsedLines(int n) {
    return '… $n lines folded';
  }

  @override
  String get htmlPreviewNotSupportedOnLinux =>
      'HTML preview is not supported on Linux';

  @override
  String get assistantEditSampleUser => 'User';

  @override
  String get assistantEditSampleMessage => 'Hello there';

  @override
  String get assistantEditSampleReply => 'Hello, how can I help you?';

  @override
  String get assistantEditMcpNoServersMessage => 'No running MCP servers';

  @override
  String get assistantEditMcpConnectedTag => 'Connected';

  @override
  String assistantEditMcpToolsCountTag(String enabled, String total) {
    return 'Tools: $enabled/$total';
  }

  @override
  String get assistantEditModelUseGlobalDefault => 'Use global default';

  @override
  String get assistantSettingsPageTitle => 'Assistant Settings';

  @override
  String get assistantSettingsCopyButton => 'Copy';

  @override
  String get assistantSettingsCopySuccess => 'Assistant copied';

  @override
  String get assistantSettingsCopySuffix => 'Copy';

  @override
  String get assistantCopyTitle => 'Copy assistant';

  @override
  String get assistantCopyDefaultHint =>
      'Choose what to copy, or copy everything.';

  @override
  String get assistantCopyConfiguration => 'Assistant configuration';

  @override
  String get assistantCopyConfigurationHint =>
      'Always included: name, avatar, prompts, model, parameters, and preset messages.';

  @override
  String get assistantCopyMemories => 'Assistant memories';

  @override
  String get assistantCopyMemoriesHint =>
      'Includes current and legacy memories, preserving archived status. Global memories remain shared.';

  @override
  String get assistantCopyChooseMemories => 'Choose memories';

  @override
  String get assistantCopyChooseEntries => 'Choose entries';

  @override
  String get assistantCopyPhrasesHint =>
      'Copy this assistant’s phrases. Global phrases remain shared.';

  @override
  String get assistantCopyBindingsHint =>
      'These options reuse existing resources; workspace files are not copied. Unselected world books and injections use global defaults.';

  @override
  String get assistantCopyWorldBooks => 'World book bindings';

  @override
  String get assistantCopySkills => 'Skill selection';

  @override
  String get assistantCopyTools => 'Tool and search settings';

  @override
  String get assistantCopyWorkspace => 'Default workspace binding';

  @override
  String get assistantCopyAll => 'Copy everything';

  @override
  String get assistantCopyInProgress => 'Copying…';

  @override
  String get assistantCopyFailed =>
      'Could not copy the assistant. Your original data is unchanged. Please try again.';

  @override
  String get assistantCopyMemoryLoadFailed =>
      'Could not load memories. Please try again.';

  @override
  String get assistantCopyRetry => 'Retry';

  @override
  String get assistantCopyNoMemories =>
      'This assistant has no personal memories to copy.';

  @override
  String get assistantCopySelectAll => 'Select all memories';

  @override
  String get assistantSettingsDeleteButton => 'Delete';

  @override
  String get assistantSettingsEditButton => 'Edit';

  @override
  String get assistantSettingsAddSheetTitle => 'Assistant Name';

  @override
  String get assistantSettingsAddSheetHint => 'Enter a name';

  @override
  String get assistantSettingsAddSheetCancel => 'Cancel';

  @override
  String get assistantSettingsAddSheetSave => 'Save';

  @override
  String get desktopAssistantsListTitle => 'Assistants';

  @override
  String get desktopSidebarTabAssistants => 'Assistants';

  @override
  String get desktopSidebarTabTopics => 'Topics';

  @override
  String get desktopTrayMenuShowWindow => 'Show Window';

  @override
  String get desktopTrayMenuExit => 'Exit';

  @override
  String get hotkeyToggleAppVisibility => 'Show/Hide App';

  @override
  String get hotkeyCloseWindow => 'Close Window';

  @override
  String get hotkeyOpenSettings => 'Open Settings';

  @override
  String get hotkeyNewTopic => 'New Topic';

  @override
  String get hotkeySwitchModel => 'Switch Model';

  @override
  String get hotkeyToggleAssistantPanel => 'Toggle Assistants';

  @override
  String get hotkeyToggleTopicPanel => 'Toggle Topics';

  @override
  String get hotkeysPressShortcut => 'Press a shortcut';

  @override
  String get hotkeysResetDefault => 'Reset to default';

  @override
  String get hotkeysClearShortcut => 'Clear shortcut';

  @override
  String get hotkeysResetAll => 'Reset all to defaults';

  @override
  String hotkeysShortcutInUse(String action) {
    return 'This shortcut is already assigned to $action.';
  }

  @override
  String get hotkeysTextEditing => 'Text editing and focus navigation';

  @override
  String get assistantEditTemperatureTitle => 'Temperature';

  @override
  String get assistantEditTopPTitle => 'Top-p';

  @override
  String get assistantSettingsDeleteDialogTitle => 'Delete Assistant';

  @override
  String get assistantSettingsDeleteDialogContent =>
      'Are you sure you want to delete this assistant? This action cannot be undone.';

  @override
  String get assistantSettingsDeleteDialogCancel => 'Cancel';

  @override
  String get assistantSettingsDeleteDialogConfirm => 'Delete';

  @override
  String get assistantSettingsAtLeastOneAssistantRequired =>
      'At least one assistant is required';

  @override
  String get assistantConversationMcpTitle => 'Allow per-conversation MCP';

  @override
  String get assistantConversationMcpHint =>
      'Let conversations choose their own MCP servers. Conversations use the assistant’s selection until customized.';

  @override
  String get mcpSelectionInherited => 'Following assistant';

  @override
  String get mcpSelectionCustom => 'Custom for this chat';

  @override
  String get mcpInheritAssistant => 'Use assistant settings';

  @override
  String get mcpAssistantSheetTitle => 'MCP Servers';

  @override
  String get mcpAssistantSheetSubtitle => 'Servers enabled for this assistant';

  @override
  String get mcpAssistantSheetSelectAll => 'Select All';

  @override
  String get mcpAssistantSheetClearAll => 'Clear';

  @override
  String get backupPageTitle => 'Backup & Restore';

  @override
  String get backupPageWebDavTab => 'WebDAV';

  @override
  String get backupPageImportExportTab => 'Import/Export';

  @override
  String get backupPageWebDavServerUrl => 'WebDAV Server URL';

  @override
  String get backupPageUsername => 'Username';

  @override
  String get backupPagePassword => 'Password';

  @override
  String get backupPagePath => 'Path';

  @override
  String get backupPageChatsLabel => 'Chats';

  @override
  String get backupPageFilesDescription =>
      'Chat attachments, avatars, backgrounds and custom fonts. To restore avatars or backgrounds, also select the corresponding assistants, providers or settings.';

  @override
  String get backupPageChooseBackupFolder => 'Choose a backup folder';

  @override
  String get backupPageChooseExternalFolder =>
      'Choose iCloud Drive or a folder outside On My iPhone > Kelivo. Files in the Kelivo folder are deleted with the app. The backup was not saved.';

  @override
  String get backupPageChooseNewFile =>
      'Choose a new filename or another folder to save your backup.';

  @override
  String backupArchiveFileSizeLimit(String name, String limit) {
    return 'The backup file “$name” exceeds the per-file limit of $limit.';
  }

  @override
  String backupArchiveTotalSizeLimit(String limit) {
    return 'The uncompressed backup exceeds the $limit limit.';
  }

  @override
  String get backupPageFilesLabel => 'Files and Images';

  @override
  String get backupPageSettingsSaveFailed =>
      'Could not save the backup settings. Please try again.';

  @override
  String get backupPageScopeTitle => 'Backup and import content';

  @override
  String backupPageScopeSelectedCount(int selected, int total) {
    return '$selected/$total';
  }

  @override
  String get backupPageBackupManagementDescription =>
      'Choose what to back up and import. Applies to local, WebDAV and S3 backups. Unselected content stays unchanged on import. Skills and workspaces include their own files.';

  @override
  String get backupPageAssistantsLabel => 'Assistants';

  @override
  String get backupPageProvidersLabel => 'Providers';

  @override
  String get backupPageMcpLabel => 'MCP servers';

  @override
  String get backupPageEnvironmentVariablesLabel => 'Environment variables';

  @override
  String get backupPageSkillsLabel => 'Skills';

  @override
  String get backupPageWorldBooksLabel => 'World books';

  @override
  String get backupPageMemoriesLabel => 'Memories';

  @override
  String get backupPageQuickPhrasesLabel => 'Quick phrases';

  @override
  String get backupPageInstructionsLabel => 'Prompt injections';

  @override
  String get backupPageWorkspacesLabel => 'Workspaces';

  @override
  String get backupPageSearchServicesLabel => 'Search services';

  @override
  String get backupPageSpeechServicesLabel => 'Speech services';

  @override
  String get backupPageSettingsLabel => 'Other settings';

  @override
  String get backupPageTestDone => 'Test done';

  @override
  String get backupPageTestConnection => 'Test';

  @override
  String get backupPageRestartRequired => 'Restart Required';

  @override
  String get backupPageRestartContent =>
      'Import successful. Restart Kelivo to apply it safely.';

  @override
  String backupPageRestartContentWithSkipped(int count) {
    return 'Import completed, but $count conversations with invalid message ordering were skipped. Restart Kelivo to apply the imported data safely.';
  }

  @override
  String get restartAppFailedMessage =>
      'Kelivo could not restart automatically. Fully close it, then open it again.';

  @override
  String get backupRestoreRolledBackTitle => 'Restore was rolled back';

  @override
  String get backupRestoreRolledBackContent =>
      'The restore could not be completed. Kelivo verified and kept your previous data.';

  @override
  String get backupRestoreDirectoryBlockedTitle =>
      'Restore is waiting for a folder';

  @override
  String get backupRestoreDirectoryBlockedContent =>
      'Windows could not move the folder below. Close terminals, editors, or other programs using it, then continue restoring. If it is still blocked, check that your account can move the folder. Your restore progress has been kept.';

  @override
  String get backupRestoreContinueButton => 'Continue restore';

  @override
  String get backupRestoreFailureTitle => 'Restore requires attention';

  @override
  String get backupRestoreFailureContent =>
      'Kelivo could not verify a complete old or new data set, so chat data was not opened. Close Kelivo and try again. If this repeats, keep the diagnostic code for support.';

  @override
  String get backupRestoreBusinessLeaseUnavailableTitle =>
      'Kelivo is already running';

  @override
  String get backupRestoreBusinessLeaseUnavailableContent =>
      'Kelivo\'s data is still in use by another app process. Close any other Kelivo window, then restart. Your chat data has not been opened by this process.';

  @override
  String get databaseUpgradeTitle => 'Updating your chat database';

  @override
  String get databaseUpgradeStageBackup => 'Backing up your chat history';

  @override
  String get databaseUpgradeStageUpdate =>
      'Updating database tables and indexes';

  @override
  String get databaseUpgradeStageCheck => 'Checking the chat database';

  @override
  String get databaseUpgradeStageRestore => 'Restoring the pre-upgrade backup';

  @override
  String get databaseUpgradeStageOpen => 'Opening Kelivo';

  @override
  String get databaseUpgradeKeepOpen =>
      'Large chat histories can take a while. Please keep Kelivo open.';

  @override
  String get restoreProgressTitle => 'Restoring your backup';

  @override
  String get restoreProgressWarning =>
      'Keep Kelivo open until this finishes. If you close it now, the next launch starts this over.';

  @override
  String get restoreProgressStageCheckingBackup => 'Checking the backup';

  @override
  String get restoreProgressStagePreservingCurrentData =>
      'Preserving your current data';

  @override
  String get restoreProgressStageInstallingBackup => 'Installing the backup';

  @override
  String get restoreProgressStageVerifying => 'Checking restored data';

  @override
  String get restoreProgressStageRollingBack => 'Restoring your previous data';

  @override
  String get restoreProgressStageFinishing => 'Finishing up';

  @override
  String get backupRestoreFailureRestartButton => 'Restart Kelivo';

  @override
  String get backupRestoreFailureCopyButton => 'Copy diagnostic code';

  @override
  String get backupRestoreFailureCopied => 'Diagnostic code copied';

  @override
  String backupRestoreFailureDiagnostic(String code) {
    return 'Diagnostic code: $code';
  }

  @override
  String get startupRecoveryMoreOptions => 'More recovery options';

  @override
  String get startupRecoveryRepairButton => 'Repair and restart';

  @override
  String get safeLaunchTitle => 'Safe Launch';

  @override
  String get safeLaunchHint =>
      'Start a new chat or manage your data without opening previous conversations.';

  @override
  String get safeLaunchNewChat => 'Start a new chat';

  @override
  String get safeLaunchChooseAssistant => 'Start with another assistant';

  @override
  String get safeLaunchDeleteChat => 'Delete a conversation';

  @override
  String get safeLaunchExport => 'Export a full backup';

  @override
  String get safeLaunchNoAssistants =>
      'No assistants yet. You can start a new chat from Safe Launch.';

  @override
  String get safeLaunchMore => 'Load more';

  @override
  String get startupRecoveryExportButton => 'Export a copy of my data';

  @override
  String get startupRecoveryResetButton => 'Start with an empty chat list';

  @override
  String get startupRecoveryBusy => 'Working…';

  @override
  String get startupRecoveryExportSucceeded => 'A copy of your data was saved.';

  @override
  String get startupRecoveryExportFailed =>
      'Could not export a copy of your data.';

  @override
  String get startupRecoveryRepairFailed =>
      'Repair could not complete. Your data is preserved; choose a validated copy or export your data for further diagnosis.';

  @override
  String get startupRecoveryResetFailed =>
      'Reset failed. Fully close Kelivo, then open it again.';

  @override
  String get startupRecoveryResetDialogTitle =>
      'Start with an empty chat list?';

  @override
  String get startupRecoveryResetDialogContent =>
      'This will not recover your previous chats. Kelivo will keep the current database and existing copies, and start a new empty chat list. To get your chats back, cancel and choose a local copy.';

  @override
  String get startupRecoveryResetDialogConfirm => 'Keep copies and start fresh';

  @override
  String get startupRecoveryResetDialogCancel => 'Cancel';

  @override
  String get startupRecoveryWhatFailed => 'What failed';

  @override
  String get startupRecoveryStageLabel => 'Stage';

  @override
  String get startupRecoveryStageRestore => 'Restore gate';

  @override
  String get startupRecoveryStageDatabase => 'Database startup';

  @override
  String get startupRecoveryDiagnosticLabel => 'Diagnostic code';

  @override
  String get startupRecoverySchemaLabel => 'Database version';

  @override
  String startupRecoverySchemaValue(String installed, int expected) {
    return '$installed on disk · $expected expected by this build';
  }

  @override
  String get startupRecoveryAppVersionLabel => 'App';

  @override
  String get startupRecoveryUnknownValue => 'unknown';

  @override
  String get startupRecoveryCollecting => 'Collecting diagnostics…';

  @override
  String get startupRecoveryShowDetails => 'Show technical details';

  @override
  String get startupRecoveryHideDetails => 'Hide technical details';

  @override
  String get startupRecoveryCopyReport => 'Copy full report';

  @override
  String get startupRecoveryReportCopied => 'Full report copied';

  @override
  String get startupRecoveryShareReport => 'Export report';

  @override
  String startupRecoveryReportStored(String path) {
    return 'A copy of this report was saved to $path';
  }

  @override
  String startupRecoveryReportSaved(String path) {
    return 'Report saved to $path';
  }

  @override
  String get startupRecoveryReportShared => 'Report exported.';

  @override
  String get startupRecoveryReportSaveFailed => 'Could not export the report.';

  @override
  String get startupRecoverySectionDataTitle => 'Your data';

  @override
  String get startupRecoverySectionDataBody =>
      'You can also export the remaining data and keep it somewhere safe before continuing.';

  @override
  String startupRecoveryExportSavedTo(String path) {
    return 'A copy of your data was saved to $path';
  }

  @override
  String get startupRecoverySectionRepairTitle => 'Diagnose and repair';

  @override
  String get startupRecoverySectionRepairBody =>
      'The integrity check only reads the database. Repair clears leftover metadata from an interrupted update and retries startup; it never deletes chats.';

  @override
  String get startupRecoveryIntegrityButton => 'Check database integrity';

  @override
  String get startupRecoveryIntegrityHealthy =>
      'SQLite found no damage in the database file.';

  @override
  String startupRecoveryIntegrityDamaged(String detail) {
    return 'SQLite reported problems — $detail';
  }

  @override
  String get startupRecoveryIntegrityMissing =>
      'No database file was found in the data folder.';

  @override
  String get startupRecoveryIntegrityFailed =>
      'The integrity check could not run.';

  @override
  String get startupRecoveryDangerZone => 'Other options';

  @override
  String get startupRecoveryDangerBody =>
      'A fresh start removes the current data from view. Kelivo will preserve the old database and existing copies for recovery. Export a data copy first if possible.';

  @override
  String get startupRecoveryResetAcknowledge =>
      'I choose to continue with an empty chat list without recovering my chats now.';

  @override
  String get startupDatabaseUpdateRequiredTitle => 'Update Kelivo to continue';

  @override
  String get startupDatabaseUpdateRequiredContent =>
      'The chat database on this device was created by a newer version of Kelivo and cannot be opened by this version. Your data has not been changed. Install the latest version of Kelivo, then open it again.';

  @override
  String get startupDatabaseUpdateRequiredDowngradeTitle =>
      'If you need an older version';

  @override
  String get startupDatabaseUpdateRequiredDowngradeIntro =>
      'This version cannot open the database on this device. If you must keep using an older version, follow the steps below. Do not delete or overwrite the data here until you have a backup.';

  @override
  String get startupDatabaseUpdateRequiredDowngradeStep1 =>
      'Install and open the latest Kelivo, then export a backup from Settings → Backup.';

  @override
  String startupDatabaseUpdateRequiredDowngradeStep2(String url) {
    return 'Open $url and convert that backup to the older version you want to use.';
  }

  @override
  String get startupDatabaseUpdateRequiredDowngradeStep3 =>
      'After you have confirmed the data on this device is backed up, install the older version and import the converted backup.';

  @override
  String get startupDatabaseUpdateRequiredOpenTool => 'Open conversion tool';

  @override
  String backupPageRestoreFailedMessage(String error) {
    return 'Restore failed: $error';
  }

  @override
  String backupPageExportFailedMessage(String error) {
    return 'Export failed: $error';
  }

  @override
  String get backupPageOK => 'OK';

  @override
  String get backupPageCancel => 'Cancel';

  @override
  String get backupPageSelectImportMode => 'Select Import Mode';

  @override
  String get backupPageSelectImportModeDescription =>
      'Choose a restore mode. The switches in Backup Management apply to this import.';

  @override
  String get backupPageOverwriteMode => 'Complete Overwrite';

  @override
  String get backupPageOverwriteModeDescription =>
      'Replace the selected components; keep unselected components and unrelated local settings. Replacing chats also clears local unsent drafts.';

  @override
  String get backupPageMergeMode => 'Merge';

  @override
  String get backupPageMergeModeDescription =>
      'Keep local data and add backup data. Identical conversations are skipped and conflicting conversations receive new IDs.';

  @override
  String get backupPageRestore => 'Restore';

  @override
  String get backupPageForwardCompatTitle => 'Backup is from a newer version';

  @override
  String backupPageForwardCompatBody(int backupVersion, int currentVersion) {
    return 'This backup was created by a newer version of Kelivo (data format $backupVersion; this version supports $currentVersion), and it does not say whether older versions can read it.\n\nYou can continue: anything this version does not recognise will be skipped, and the backup file itself is not modified. But if the newer version changed how existing data is stored, some content may be imported incorrectly.\n\nUpdating Kelivo first is the safer choice.';
  }

  @override
  String get backupPageForwardCompatContinue => 'Import anyway';

  @override
  String get backupPageForwardCompatCancel => 'Cancel';

  @override
  String get backupPageSchemaTooNewMessage =>
      'This backup was created by a newer version of Kelivo and cannot be read by this version. Please update Kelivo and try again.';

  @override
  String get backupPageBackupUploaded => 'Backup uploaded';

  @override
  String get backupPageBackup => 'Backup';

  @override
  String get backupPageExporting => 'Exporting...';

  @override
  String get backupProgressCancel => 'Cancel';

  @override
  String get backupProgressCancelled => 'Cancelled';

  @override
  String get backupProgressFailed => 'Operation failed';

  @override
  String backupProgressFailedAt(String phase) {
    return 'Failed during: $phase';
  }

  @override
  String get backupProgressCopyError => 'Copy error';

  @override
  String get backupProgressErrorCopied => 'Error copied';

  @override
  String get backupProgressSkippedTitle =>
      'Backup completed with skipped items';

  @override
  String backupProgressSkippedMessage(int count) {
    return 'Unreadable files or directories skipped: $count. They are not included in this backup.';
  }

  @override
  String get backupProgressPreparing => 'Preparing';

  @override
  String get backupProgressScanning => 'Scanning backup files';

  @override
  String backupProgressDiscoveredFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files found',
      one: '1 file found',
    );
    return '$_temp0';
  }

  @override
  String get backupProgressCheckingDatabase => 'Checking the database';

  @override
  String get backupProgressChoosingDestination => 'Choosing where to save';

  @override
  String get backupProgressSavingFile => 'Saving backup file';

  @override
  String backupProgressElapsed(String time) {
    return 'Elapsed $time';
  }

  @override
  String get backupProgressSnapshotting => 'Creating database snapshot';

  @override
  String get backupProgressPacking => 'Packing';

  @override
  String get backupProgressVerifying => 'Checking backup archive';

  @override
  String get backupProgressUploading => 'Uploading';

  @override
  String get backupProgressDownloading => 'Downloading';

  @override
  String get backupProgressExtracting => 'Extracting';

  @override
  String get backupProgressValidating => 'Checking restore files';

  @override
  String get backupProgressReadingSettings => 'Reading settings';

  @override
  String get backupProgressStaging => 'Preparing restore files';

  @override
  String get backupProgressCommitting => 'Committing';

  @override
  String get backupProgressImportingSessions => 'Importing sessions';

  @override
  String get backupProgressImportingMessages => 'Importing messages';

  @override
  String get backupProgressMaterializingFiles => 'Writing files';

  @override
  String get backupProgressListingRemote => 'Listing remote backups';

  @override
  String get backupProgressFinalizing => 'Finishing';

  @override
  String backupProgressBytes(String done, String total) {
    return '$done / $total';
  }

  @override
  String backupProgressItems(String done, String total) {
    return '$done / $total';
  }

  @override
  String get backupPageExportToFile => 'Back Up Now';

  @override
  String get backupPageExportToFileSubtitle =>
      'Save the selected content as a backup file';

  @override
  String get backupPageImportBackupFile => 'Import Backup File';

  @override
  String get backupPageImportBackupFileSubtitle => 'Import a local backup file';

  @override
  String get backupPageImportFromOtherApps => 'Import from Other Apps';

  @override
  String get backupPageImportFromOtherAppsSubtitle =>
      'Newer Chatbox and Cherry Studio 2.x backups, plus ChatGPT, Claude, DeepSeek, Gemini, Grok, Open WebUI, NextChat, and LobeChat. Converts locally in your browser into a Kelivo backup; the file is not uploaded.';

  @override
  String get backupPageOpenImportToolbox => 'Open Toolbox';

  @override
  String backupPageImportToolboxOpenFailed(String url) {
    return 'Couldn’t open the browser. Open this URL yourself: $url';
  }

  @override
  String get backupPageToolboxImportMergeOnlyHint =>
      'This file was converted by the official toolbox. It will be merged into your existing data and will not replace chats or assistants already on this device.';

  @override
  String get backupPageNotSupportedYet => 'Not supported yet';

  @override
  String get backupPageRemoteBackups => 'Remote Backups';

  @override
  String get backupPageNoBackups => 'No backups';

  @override
  String get backupPageRestoreTooltip => 'Restore';

  @override
  String get backupPageDeleteTooltip => 'Delete';

  @override
  String get backupPageDeleteConfirmTitle => 'Confirm Deletion';

  @override
  String backupPageDeleteConfirmContent(Object name) {
    return 'Are you sure you want to delete remote backup \"$name\"? This action cannot be undone.';
  }

  @override
  String get backupPageBackupManagement => 'Backup Management';

  @override
  String get backupPageWebDavBackup => 'WebDAV Backup';

  @override
  String get backupPageWebDavServerSettings => 'WebDAV Server Settings';

  @override
  String get backupPageS3Backup => 'S3 Backup';

  @override
  String get backupPageS3ServerSettings => 'S3 Settings';

  @override
  String get backupPageS3Endpoint => 'Endpoint';

  @override
  String get backupPageS3Region => 'Region';

  @override
  String get backupPageS3Bucket => 'Bucket';

  @override
  String get backupPageS3AccessKeyId => 'Access Key ID';

  @override
  String get backupPageS3SecretAccessKey => 'Secret Access Key';

  @override
  String get backupPageS3SessionToken => 'Session Token (Optional)';

  @override
  String get backupPageS3Prefix => 'Prefix';

  @override
  String get backupPageS3PathStyle => 'Path-style addressing';

  @override
  String get backupPageUserAgent => 'User-Agent';

  @override
  String get backupPageUserAgentHint => 'Optional';

  @override
  String get backupPageSave => 'Save';

  @override
  String get backupPageBackupNow => 'Backup Now';

  @override
  String get backupPageLocalBackup => 'Local Backup';

  @override
  String get backupPageIosSystemBackupNote =>
      'Kelivo\'s local data is excluded from iCloud device backups. Before changing devices or deleting the app, back up to iCloud Drive or another folder outside Kelivo. Files in On My iPhone > Kelivo are deleted with the app.';

  @override
  String get backupPageImportFromCherryStudio => 'Import from Cherry Studio';

  @override
  String backupPageCherryStudioUnsupportedBackupVersion(String version) {
    return 'This is a Cherry Studio 2.x backup (format version $version) and can’t be imported in the app directly. Convert it with the official toolbox into a Kelivo backup, then use Import Backup File and choose Merge. Conversion happens in your browser; the file is not uploaded.';
  }

  @override
  String backupPageChatboxUnsupportedBackupVersion(String version) {
    return 'This is a newer Chatbox backup (format version $version) and can’t be imported in the app directly. Convert it with the official toolbox into a Kelivo backup, then use Import Backup File and choose Merge. Conversion happens in your browser; the file is not uploaded.';
  }

  @override
  String get backupPageImportFromChatbox => 'Import from Chatbox';

  @override
  String get backupReminderSectionTitle => 'Backup Reminder';

  @override
  String get backupReminderEnableTitle => 'Remind me to back up';

  @override
  String get backupReminderFrequencyTitle => 'Frequency';

  @override
  String get backupReminderTimeTitle => 'Reminder Time';

  @override
  String get backupReminderTimeInputHint => 'HH:mm';

  @override
  String get backupReminderTimeInvalid => 'Enter a time from 00:00 to 23:59.';

  @override
  String get backupReminderLastBackupTitle => 'Last Backup';

  @override
  String get backupReminderNextReminderTitle => 'Next Reminder';

  @override
  String get backupReminderNever => 'Never';

  @override
  String get backupReminderDisabled => 'Off';

  @override
  String get backupReminderDueNow => 'Due now';

  @override
  String get backupReminderEveryDay => 'Every day';

  @override
  String get backupReminderEveryThreeDays => 'Every 3 days';

  @override
  String get backupReminderEveryWeek => 'Every week';

  @override
  String get backupReminderEveryFourteenDays => 'Every 14 days';

  @override
  String get backupReminderEveryMonth => 'Every month';

  @override
  String backupReminderCustomDays(int days) {
    return 'Every $days days';
  }

  @override
  String get backupReminderCustomOption => 'Custom...';

  @override
  String get backupReminderCustomDialogTitle => 'Custom Frequency';

  @override
  String get backupReminderCustomDialogDescription =>
      'Enter how many days to wait between backup reminders.';

  @override
  String get backupReminderCustomDaysLabel => 'Days';

  @override
  String get backupReminderCustomDaysInvalid => 'Enter a number from 1 to 365.';

  @override
  String get backupReminderSidebarTitle => 'Backup reminder';

  @override
  String get backupReminderSidebarSubtitle =>
      'Your backup interval has arrived.';

  @override
  String get backupReminderSidebarAction => 'Go to backup';

  @override
  String get backupReminderSnoozeTooltip => 'Remind me later';

  @override
  String get chatHistoryPageTitle => 'Chat History';

  @override
  String get chatHistoryPageSearchTooltip => 'Search';

  @override
  String get chatHistoryPageDeleteAllTooltip => 'Delete Unpinned';

  @override
  String get chatHistoryPageDeleteAllDialogTitle =>
      'Delete Unpinned Conversations';

  @override
  String get chatHistoryPageDeleteAllDialogContent =>
      'Delete every non-pinned conversation for this assistant? Pinned chats stay in place.';

  @override
  String get chatHistoryPageCancel => 'Cancel';

  @override
  String get chatHistoryPageDelete => 'Delete';

  @override
  String get chatHistoryPageDeletedAllSnackbar =>
      'Unpinned conversations deleted';

  @override
  String get chatHistoryPageSearchHint => 'Search conversations';

  @override
  String get chatHistoryPageNoConversations => 'No conversations';

  @override
  String get chatHistoryPagePinnedSection => 'Pinned';

  @override
  String get chatHistoryPagePin => 'Pin';

  @override
  String get chatHistoryPagePinned => 'Pinned';

  @override
  String get messageEditPageTitle => 'Edit Message';

  @override
  String get messageEditPageSave => 'Save';

  @override
  String get messageEditPageSaveAndSend => 'Save & Send';

  @override
  String get messageEditPageHint => 'Enter message…';

  @override
  String get userMessageEditSaveOnly => 'Save Only';

  @override
  String get userMessageEditUnsupportedSnackbar =>
      'This content does not support editing';

  @override
  String get userMessageEditOverwriteTitle => 'Notice';

  @override
  String get userMessageEditOverwriteContent =>
      'Editing will overwrite the existing input. Overwrite it?';

  @override
  String get selectCopyPageTitle => 'Select & Copy';

  @override
  String get selectCopyPageCopyAll => 'Copy All';

  @override
  String get selectCopyPageCopiedAll => 'Copied all';

  @override
  String get bottomToolsSheetCamera => 'Camera';

  @override
  String get bottomToolsSheetPhotos => 'Photos';

  @override
  String get bottomToolsSheetUpload => 'Upload';

  @override
  String get bottomToolsSheetClearContext => 'Clear Context';

  @override
  String get compressContext => 'Compress Context';

  @override
  String get compressContextDesc =>
      'Turn earlier chat into a summary. Originals stay in the chat and you can undo anytime.';

  @override
  String get clearContextDesc =>
      'Start fresh from here: earlier messages stay in the chat but won’t be sent to the model.';

  @override
  String get contextManagement => 'Context Management';

  @override
  String get compressContextFailed => 'Compression didn’t finish';

  @override
  String get compressContextNoMessages =>
      'There’s nothing in this chat to compress.';

  @override
  String get compressContextNoConversation =>
      'There’s no conversation to compress.';

  @override
  String get compressContextNoModel =>
      'No model is set for compression. Choose a fast one in Settings.';

  @override
  String get compressContextEmptySummary =>
      'The model didn’t produce a summary. Try a different model, or change the options and try again.';

  @override
  String get compressContextOptionsTitle => 'Compress Context';

  @override
  String get compressContextOptionsDesc =>
      'Turn earlier messages into a summary, which is what the model will see next time. The original chat is kept; you can edit or undo the summary.';

  @override
  String get compressContextKeepStart => 'Earlier history';

  @override
  String get compressContextKeepRecent => 'Recent history';

  @override
  String get compressContextUnlimited => 'All active history';

  @override
  String get compressContextMaxCharsLabel => 'Characters';

  @override
  String get compressContextInvalidLimit => 'Enter a positive character count';

  @override
  String get compressContextStartButton => 'Compress';

  @override
  String get compressContextModelLabel => 'Model';

  @override
  String get compressContextModelUnset => 'Select a model';

  @override
  String get compressContextKeepRecentMessages => 'Keep recent turns';

  @override
  String get compressContextKeepCountLabel => 'Recent user messages to keep';

  @override
  String get compressContextKeepAllMessages =>
      'That many recent messages already covers the whole chat, so there’s nothing left to compress.';

  @override
  String compressContextEstimatePreview(
    int summarized,
    int kept,
    int minTokens,
    int maxTokens,
    int totalTokens,
  ) {
    return 'Will summarize $summarized characters and keep $kept as-is. About $minTokens–$maxTokens tokens after compression (original about $totalTokens).';
  }

  @override
  String get bottomToolsSheetLearningMode => 'Learning Mode';

  @override
  String get bottomToolsSheetLearningModeDescription =>
      'Help you learn step by step';

  @override
  String get bottomToolsSheetConfigurePrompt => 'Configure prompt';

  @override
  String get bottomToolsSheetPrompt => 'Prompt';

  @override
  String get bottomToolsSheetPromptHint => 'Enter prompt text to inject';

  @override
  String get bottomToolsSheetResetDefault => 'Reset to default';

  @override
  String get bottomToolsSheetSave => 'Save';

  @override
  String get bottomToolsSheetOcr => 'Image OCR';

  @override
  String get messageMoreSheetTitle => 'More Actions';

  @override
  String get messageMoreSheetSelectCopy => 'Select & Copy';

  @override
  String get messageMoreSheetRenderWebView => 'Render Web View';

  @override
  String get messageMoreSheetRegenerateSpeech => 'Regenerate Speech';

  @override
  String get ttsNoReadableText =>
      'There’s no text to read aloud in this reply.';

  @override
  String get messageMoreSheetNotImplemented => 'Not yet implemented';

  @override
  String get messageMoreSheetEdit => 'Edit';

  @override
  String get messageMoreSheetShare => 'Share';

  @override
  String get messageMoreSheetSelectMessages => 'Select Messages';

  @override
  String get messageMoreSheetCreateBranch => 'Create Branch';

  @override
  String get messageMoreSheetDelete => 'Delete This Version';

  @override
  String get messageMoreSheetDeleteAllVersions => 'Delete All Versions';

  @override
  String get reasoningBudgetSheetTitle => 'Reasoning Chain Strength';

  @override
  String get reasoningLevelSheetTitle => 'Reasoning';

  @override
  String get reasoningLevelAuto => 'Auto';

  @override
  String get reasoningLevelAutoSubtitle => 'Uses the model or provider default';

  @override
  String get reasoningLevelOff => 'Off';

  @override
  String get reasoningLevelOn => 'On';

  @override
  String get reasoningLevelOnSubtitle => 'Enable reasoning';

  @override
  String get reasoningLevelOffSubtitle =>
      'Turn off reasoning and answer directly';

  @override
  String get reasoningLevelMinimal => 'Minimal';

  @override
  String get reasoningLevelMinimalSubtitle =>
      'Use the lightest reasoning to answer questions';

  @override
  String get reasoningLevelLow => 'Low';

  @override
  String get reasoningLevelLowSubtitle =>
      'Use light reasoning to answer questions';

  @override
  String get reasoningLevelMedium => 'Medium';

  @override
  String get reasoningLevelMediumSubtitle =>
      'Use moderate reasoning to answer questions';

  @override
  String get reasoningLevelHigh => 'High';

  @override
  String get reasoningLevelHighSubtitle =>
      'Use heavy reasoning for complex questions';

  @override
  String get reasoningLevelXhigh => 'Extra High';

  @override
  String get reasoningLevelXhighSubtitle =>
      'Use very high reasoning depth for harder problems';

  @override
  String get reasoningLevelMax => 'Max';

  @override
  String get reasoningLevelMaxSubtitle =>
      'Use maximum reasoning depth for the toughest problems';

  @override
  String get reasoningLevelFollowModelDefaultSubtitle =>
      'Use the model\'s default when the assistant doesn\'t set one';

  @override
  String get reasoningLevelNoReasoning =>
      'This model does not support reasoning';

  @override
  String get reasoningLevelCustomBudget => 'Custom Reasoning Budget';

  @override
  String get reasoningLevelCustomBudgetHint => 'Token budget, e.g. 2048';

  @override
  String get reasoningLevelCompactMin => 'min';

  @override
  String get reasoningLevelCompactLow => 'low';

  @override
  String get reasoningLevelCompactMid => 'mid';

  @override
  String get reasoningLevelCompactHigh => 'high';

  @override
  String get reasoningLevelCompactXhigh => 'xhigh';

  @override
  String get reasoningLevelCompactMax => 'max';

  @override
  String reasoningLevelBudgetTokens(String budget) {
    return '$budget tokens';
  }

  @override
  String chatMessageWidgetFileNotFound(String fileName) {
    return 'File not found: $fileName';
  }

  @override
  String chatMessageWidgetCannotOpenFile(String message) {
    return 'Cannot open file: $message';
  }

  @override
  String chatMessageWidgetOpenFileError(String error) {
    return 'Failed to open file: $error';
  }

  @override
  String get chatMessageWidgetCopiedToClipboard => 'Copied to clipboard';

  @override
  String get chatMessageWidgetResendTooltip => 'Resend';

  @override
  String get chatMessageWidgetMoreTooltip => 'More';

  @override
  String get chatMessageWidgetThinking => 'Thinking...';

  @override
  String get chatMessageWidgetTranslation => 'Translation';

  @override
  String get chatMessageWidgetTranslating => 'Translating...';

  @override
  String get chatMessageWidgetCitationNotFound => 'Citation source not found';

  @override
  String chatMessageWidgetCannotOpenUrl(String url) {
    return 'Cannot open link: $url';
  }

  @override
  String get chatMessageWidgetOpenLinkError => 'Failed to open link';

  @override
  String get chatMessageWidgetAttachmentUnavailable => 'Attachment unavailable';

  @override
  String chatMessageWidgetCitationsTitle(int count) {
    return 'Citations ($count)';
  }

  @override
  String get chatMessageWidgetSearchResultsTitle => 'Search results';

  @override
  String get chatMessageWidgetCitationSourcesTitle => 'Citation sources';

  @override
  String get chatMessageWidgetRegenerateTooltip => 'Regenerate';

  @override
  String get chatMessageWidgetRegenerateConfirmTitle => 'Confirm Regenerate';

  @override
  String get chatMessageWidgetRegenerateConfirmContent =>
      'Regenerating only updates this message and keeps the messages below it. Continue?';

  @override
  String get chatMessageWidgetRegenerateConfirmDeleteTrailingContent =>
      'Regenerating will delete all messages below this message and cannot be undone. Continue?';

  @override
  String get chatMessageWidgetRegenerateConfirmCancel => 'Cancel';

  @override
  String get chatMessageWidgetRegenerateConfirmOk => 'Regenerate';

  @override
  String get chatMessageWidgetStopTooltip => 'Stop';

  @override
  String get chatMessageWidgetSpeakTooltip => 'Speak';

  @override
  String get chatMessageWidgetTranslateTooltip => 'Translate';

  @override
  String get chatMessageWidgetBuiltinSearchHideNote =>
      'Hide builtin search tool cards';

  @override
  String get chatMessageWidgetDeepThinking => 'Deep Thinking';

  @override
  String chatMessageWidgetWebSearch(String query) {
    return 'Web Search: $query';
  }

  @override
  String chatMessageWidgetWebFetch(String target) {
    return 'Read page: $target';
  }

  @override
  String get chatMessageWidgetBuiltinSearch => 'Built-in Search';

  @override
  String get chatMessageWidgetReadClipboard => 'Read Clipboard';

  @override
  String get chatMessageWidgetWriteClipboard => 'Write Clipboard';

  @override
  String get chatMessageWidgetSpeakingTitle => 'Speaking:';

  @override
  String chatMessageWidgetSpeakText(String text) {
    return 'Speaking: $text';
  }

  @override
  String get chatMessageWidgetMemoryRead => 'Read Memory';

  @override
  String get chatMessageWidgetMemoryUpdate => 'Update Memory';

  @override
  String get chatMessageWidgetMemorySearchProfile => 'Search Memory';

  @override
  String get chatMessageWidgetMemoryEdit => 'Edit Memory';

  @override
  String get chatMessageWidgetMemoryDelete => 'Delete Memory';

  @override
  String get chatMessageWidgetUpdateUserProfile => 'Update User Profile';

  @override
  String get chatMessageWidgetChatSearch => 'Search Past Chats';

  @override
  String get chatMessageWidgetCreateMemory => 'Create Memory';

  @override
  String chatMessageWidgetToolCall(String name) {
    return 'Tool Call: $name';
  }

  @override
  String chatMessageWidgetToolResult(String name) {
    return 'Tool Result: $name';
  }

  @override
  String get chatMessageWidgetNoResultYet => '(No result yet)';

  @override
  String get chatMessageWidgetArguments => 'Arguments';

  @override
  String get chatMessageWidgetResult => 'Result';

  @override
  String get chatMessageWidgetImages => 'Images';

  @override
  String chatMessageWidgetCitationsCount(int count) {
    return '$count citations';
  }

  @override
  String chatSelectionSelectedCountTitle(int count) {
    return 'Selected $count message(s)';
  }

  @override
  String get chatSelectionExportTxt => 'TXT';

  @override
  String get chatSelectionExportMd => 'MD';

  @override
  String get chatSelectionExportImage => 'Image';

  @override
  String get chatSelectionThinkingTools => 'Thinking tools';

  @override
  String get chatSelectionThinkingContent => 'Thinking content';

  @override
  String get chatSelectionDeleteSelected => 'Delete Selected';

  @override
  String get chatSelectionSelectMessagesToDelete =>
      'Please select messages to delete';

  @override
  String chatSelectionDeleteSelectedConfirm(int count) {
    return 'Delete $count selected version(s)? This cannot be undone.';
  }

  @override
  String chatSelectionDeleteSelectedAllVersionsConfirm(int count) {
    return 'Delete all versions of $count selected message(s)? This cannot be undone.';
  }

  @override
  String get messageExportSheetAssistant => 'Assistant';

  @override
  String get messageExportSheetDefaultTitle => 'New Chat';

  @override
  String get messageExportSheetExporting => 'Exporting…';

  @override
  String messageExportSheetExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String messageExportSheetExportedAs(String filename) {
    return 'Exported as $filename';
  }

  @override
  String get displaySettingsPageEnableDollarLatexTitle =>
      'Inline \$...\$ Rendering';

  @override
  String get displaySettingsPageEnableDollarLatexSubtitle =>
      'Render inline math inside \$...\$';

  @override
  String get displaySettingsPageEnableMathTitle => 'Math Formula Rendering';

  @override
  String get displaySettingsPageEnableMathSubtitle =>
      'Render LaTeX math (inline and block)';

  @override
  String get displaySettingsPageMathFontTitle => 'Math font';

  @override
  String displaySettingsPageMathFontName(String font) {
    String _temp0 = intl.Intl.selectLogic(font, {
      'stixTwo': 'STIX Two Math',
      'other': 'Default',
    });
    return '$_temp0';
  }

  @override
  String get displaySettingsPageUseLegacyInlineCodeStyleTitle =>
      'Legacy inline code style';

  @override
  String get displaySettingsPageUseLegacyInlineCodeStyleSubtitle =>
      'Use a lighter background, a thin border, and more line spacing for inline code.';

  @override
  String get displaySettingsPageUseLegacyCodeBlockStyleTitle =>
      'Legacy code block style';

  @override
  String get displaySettingsPageUseLegacyCodeBlockStyleSubtitle =>
      'Restore the previous colors, rounded corners, and spacing for code blocks.';

  @override
  String get displaySettingsPageUseLegacyDetailsBlockStyleTitle =>
      'Legacy collapsible block style';

  @override
  String get displaySettingsPageUseLegacyDetailsBlockStyleSubtitle =>
      'Use tighter spacing, a thinner border, and a softer background for Markdown collapsible blocks.';

  @override
  String get displaySettingsPageEnableUserMarkdownTitle =>
      'Render user messages with Markdown';

  @override
  String get displaySettingsPageEnableReasoningMarkdownTitle =>
      'Render reasoning (thinking) with Markdown';

  @override
  String get displaySettingsPageEnableAssistantMarkdownTitle =>
      'Render assistant messages with Markdown';

  @override
  String get displaySettingsPageMobileCodeBlockWrapTitle =>
      'Mobile Code Block Word Wrap';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockTitle =>
      'Auto-collapse Code Blocks';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockLinesTitle =>
      'Auto-collapse threshold';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockLinesUnit => 'lines';

  @override
  String get displaySettingsPageCollapseLongUserMessagesTitle =>
      'Collapse Long Messages';

  @override
  String get displaySettingsPageCollapseLongUserMessagesSubtitle =>
      'Fold user messages past the threshold behind an expand button';

  @override
  String get displaySettingsPageCollapseLongUserMessagesCharsTitle =>
      'Collapse threshold';

  @override
  String get displaySettingsPageCollapseLongUserMessagesCharsUnit => 'chars';

  @override
  String get chatMessageExpandLongText => 'Expand';

  @override
  String get chatMessageCollapseLongText => 'Collapse';

  @override
  String get messageExportSheetFormatTitle => 'Export Format';

  @override
  String get messageExportSheetMarkdown => 'Markdown';

  @override
  String get messageExportSheetSingleMarkdownSubtitle =>
      'Export this message as a Markdown file';

  @override
  String get messageExportSheetBatchMarkdownSubtitle =>
      'Export selected messages as a Markdown file';

  @override
  String get messageExportSheetPlainText => 'Plain Text';

  @override
  String get messageExportSheetSingleTxtSubtitle =>
      'Export this message as a TXT file';

  @override
  String get messageExportSheetBatchTxtSubtitle =>
      'Export selected messages as a TXT file';

  @override
  String get messageExportSheetExportImage => 'Export as Image';

  @override
  String get messageExportSheetSingleExportImageSubtitle =>
      'Render this message to a PNG image';

  @override
  String get messageExportSheetBatchExportImageSubtitle =>
      'Render selected messages to a PNG image';

  @override
  String get messageExportSheetShowThinkingAndToolCards =>
      'Show Deep Thinking and tool cards';

  @override
  String get messageExportSheetExpandAllSteps => 'Expand all steps';

  @override
  String get messageExportSheetShowThinkingContent => 'Show thinking content';

  @override
  String get messageExportThinkingContentLabel => 'Thinking content';

  @override
  String get messageExportSheetDateTimeWithSecondsPattern =>
      'yyyy-MM-dd HH:mm:ss';

  @override
  String get exportDisclaimerAiGenerated =>
      'Content generated by AI. Please verify carefully.';

  @override
  String get imagePreviewSheetSaveImage => 'Save Image';

  @override
  String get imagePreviewSheetSaveSuccess => 'Saved to gallery';

  @override
  String imagePreviewSheetSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get sideDrawerMenuRename => 'Rename';

  @override
  String get sideDrawerMenuPin => 'Pin';

  @override
  String get sideDrawerMenuUnpin => 'Unpin';

  @override
  String get sideDrawerMenuRegenerateTitle => 'Regenerate Title';

  @override
  String get sideDrawerMenuCopy => 'Copy';

  @override
  String get sideDrawerCopySucceeded => 'Conversation copy created';

  @override
  String get sideDrawerCopyFailed =>
      'Couldn’t create a copy of this conversation';

  @override
  String get sideDrawerMenuMoveTo => 'Move to';

  @override
  String get sideDrawerMenuDelete => 'Delete';

  @override
  String get sideDrawerMenuSelect => 'Select';

  @override
  String sideDrawerSelectionTitle(int count) {
    return 'Selected $count items';
  }

  @override
  String get sideDrawerSelectionSelectAll => 'Select all';

  @override
  String get sideDrawerSelectionDeselectAll => 'Deselect all';

  @override
  String get sideDrawerSelectionPin => 'Pin';

  @override
  String get sideDrawerSelectionUnpin => 'Unpin';

  @override
  String get sideDrawerSelectionMove => 'Move';

  @override
  String get sideDrawerSelectionDelete => 'Delete';

  @override
  String get sideDrawerSelectionDeleteConfirmTitle => 'Delete conversations';

  @override
  String sideDrawerSelectionDeleteConfirmContent(int count) {
    return 'Delete $count conversations?';
  }

  @override
  String sideDrawerDeleteSelectedSnackbar(int count) {
    return 'Deleted $count conversations';
  }

  @override
  String sideDrawerMoveSelectedSnackbar(int count) {
    return 'Moved $count conversations';
  }

  @override
  String sideDrawerDeleteSnackbar(String title) {
    return 'Deleted \"$title\"';
  }

  @override
  String get sideDrawerRenameHint => 'Enter new name';

  @override
  String get sideDrawerCancel => 'Cancel';

  @override
  String get sideDrawerOK => 'OK';

  @override
  String get sideDrawerSave => 'Save';

  @override
  String get sideDrawerGreetingMorning => 'Good morning 👋';

  @override
  String get sideDrawerGreetingNoon => 'Good afternoon 👋';

  @override
  String get sideDrawerGreetingAfternoon => 'Good afternoon 👋';

  @override
  String get sideDrawerGreetingEvening => 'Good evening 👋';

  @override
  String get sideDrawerDateToday => 'Today';

  @override
  String get sideDrawerDateYesterday => 'Yesterday';

  @override
  String get sideDrawerDateShortPattern => 'MMM d';

  @override
  String get sideDrawerDateFullPattern => 'MMM d, yyyy';

  @override
  String get sideDrawerSearchAssistantsHint => 'Search assistants';

  @override
  String get sideDrawerPinnedLabel => 'Pinned';

  @override
  String get sideDrawerHistory => 'History';

  @override
  String get sideDrawerSettings => 'Settings';

  @override
  String get sideDrawerChooseAssistantTitle => 'Choose Assistant';

  @override
  String get sideDrawerChooseImage => 'Choose Image';

  @override
  String get sideDrawerChooseEmoji => 'Choose Emoji';

  @override
  String get sideDrawerEnterLink => 'Enter Link';

  @override
  String get sideDrawerImportFromQQ => 'Import from QQ';

  @override
  String get sideDrawerReset => 'Reset';

  @override
  String get providerAvatarChooseBuiltInIcon => 'Choose Built-in Icon';

  @override
  String get providerAvatarIconDialogTitle => 'Choose Built-in Icon';

  @override
  String get providerAvatarIconSearchHint => 'Search icons';

  @override
  String get providerAvatarIconNoResults => 'No icons found';

  @override
  String get providerAvatarInputLobehubIcon => 'Enter LobeHub Icon';

  @override
  String get providerAvatarChooseLobehubIcon => 'Enter LobeHub Icon';

  @override
  String get providerAvatarLobehubDialogTitle => 'Enter LobeHub Icon';

  @override
  String get providerAvatarLobehubDialogHint =>
      'Enter a LobeHub icon name, e.g. openai';

  @override
  String get sideDrawerEmojiDialogTitle => 'Choose Emoji';

  @override
  String get sideDrawerEmojiDialogHint => 'Type or paste any emoji';

  @override
  String get sideDrawerImageUrlDialogTitle => 'Enter Image URL';

  @override
  String get sideDrawerImageUrlDialogHint =>
      'e.g. https://example.com/avatar.png';

  @override
  String get sideDrawerQQAvatarDialogTitle => 'Import from QQ';

  @override
  String get sideDrawerQQAvatarInputHint => 'Enter QQ number (5-12 digits)';

  @override
  String get sideDrawerQQAvatarFetchFailed =>
      'Failed to fetch random QQ avatar. Please try again.';

  @override
  String get sideDrawerRandomQQ => 'Random QQ';

  @override
  String get sideDrawerGalleryOpenError =>
      'Unable to open gallery. Try entering an image URL.';

  @override
  String get sideDrawerGeneralImageError =>
      'Something went wrong. Try entering an image URL.';

  @override
  String get sideDrawerSetNicknameTitle => 'Set Nickname';

  @override
  String get sideDrawerProfileTitle => 'Profile';

  @override
  String get sideDrawerChangeAvatarHint => 'Tap to change avatar';

  @override
  String get sideDrawerNicknameLabel => 'Nickname';

  @override
  String get sideDrawerNicknameHint => 'Enter new nickname';

  @override
  String get sideDrawerRename => 'Rename';

  @override
  String get chatInputBarHint => 'Type a message for AI';

  @override
  String get chatInputBarSelectModelTooltip => 'Select Model';

  @override
  String get chatInputBarOnlineSearchTooltip => 'Online Search';

  @override
  String get chatInputBarReasoningStrengthTooltip => 'Reasoning Strength';

  @override
  String get chatInputBarMcpServersTooltip => 'MCP Servers';

  @override
  String get chatInputBarToolsTooltip => 'Tools';

  @override
  String get chatInputBarMoreTooltip => 'Add';

  @override
  String get chatInputBarVoiceInputTooltip => 'Voice input';

  @override
  String get chatInputBarVoiceCancelTooltip => 'Discard recording';

  @override
  String get chatInputBarVoiceStopTooltip => 'Stop and transcribe to input';

  @override
  String get chatInputBarVoiceSendTooltip => 'Transcribe and send';

  @override
  String get chatInputBarVoiceTranscribing => 'Recognizing…';

  @override
  String get chatInputBarVoiceAttachAudioTooltip => 'Stop and attach as audio';

  @override
  String get chatInputBarVoiceSendAudioTooltip => 'Send recording';

  @override
  String get chatInputBarVoiceSavingAudio => 'Saving audio…';

  @override
  String get audioClipPlayTooltip => 'Play audio';

  @override
  String get audioClipPauseTooltip => 'Pause';

  @override
  String get audioClipPlaybackFailed => 'Couldn\'t play this audio';

  @override
  String get chatInputBarImageProcessing => 'Processing image';

  @override
  String get chatInputBarQueuedPending => 'Queued to send';

  @override
  String get chatInputBarQueuedCancel => 'Cancel Queue';

  @override
  String get chatInputBarInsertNewline => 'Newline';

  @override
  String get chatInputBarExpand => 'Expand';

  @override
  String get chatInputBarCollapse => 'Collapse';

  @override
  String get contextUsageTitle => 'Context window';

  @override
  String get contextUsageStateExact => 'Exact (from the last reply)';

  @override
  String get contextUsageStateExactCalibrated =>
      'Total is exact; the breakdown is estimated in proportion';

  @override
  String get contextUsageStateEstimated => 'Estimated';

  @override
  String get contextUsageStateStale => 'Stale, updating…';

  @override
  String get contextUsageStateComputing => 'Computing…';

  @override
  String get contextUsageStateFailed =>
      'Couldn’t calculate usage. Please try again.';

  @override
  String get contextUsageStateFailedWithPrevious =>
      'Couldn’t refresh. Showing the previous result, which may be out of date.';

  @override
  String get contextUsageUnavailable => 'Usage isn’t available right now.';

  @override
  String contextUsagePartialSummary(String tokens) {
    return 'Estimated $tokens, plus unknown server-side usage';
  }

  @override
  String get contextUsageBucketNativeCompaction => 'Server-side compression';

  @override
  String get contextUsageUnknownTokens => 'Unknown';

  @override
  String contextUsageLastRequestInput(String tokens) {
    return 'Last amount actually sent to the model: $tokens';
  }

  @override
  String get contextUsageStateNone => 'No data yet';

  @override
  String get contextUsageBucketSystem => 'System prompt';

  @override
  String get contextUsageBucketInjections => 'Instruction injections';

  @override
  String get contextUsageBucketHistory => 'Messages';

  @override
  String get contextUsageBucketTools => 'Built-in tools';

  @override
  String get contextUsageBucketMemory => 'Memory';

  @override
  String get contextUsageBucketWorldBook => 'World books';

  @override
  String get contextUsageBucketSkills => 'Skills';

  @override
  String get contextUsageBucketWorkspace => 'Workspace';

  @override
  String get contextUsageBucketSearch => 'Search prompt';

  @override
  String get contextUsageBucketMcpTools => 'MCP tools';

  @override
  String get contextUsageBucketAttachments => 'Attachments';

  @override
  String get contextUsageBucketDraft => 'Draft';

  @override
  String get contextUsageBucketUsed => 'Used';

  @override
  String get contextUsageFreeSpace => 'Free space';

  @override
  String contextUsageUsedWindow(String used, String window, int percent) {
    return '$used / $window ($percent%)';
  }

  @override
  String get contextUsageNoWindow => 'No context limit is set yet.';

  @override
  String get contextUsageSetWindow => 'Set context window';

  @override
  String get contextUsageRefresh => 'Refresh';

  @override
  String get mcpPageBackTooltip => 'Back';

  @override
  String get mcpPageAddMcpTooltip => 'Add MCP';

  @override
  String get mcpPageNoServers => 'No MCP servers';

  @override
  String get mcpPageErrorDialogTitle => 'Connection Error';

  @override
  String get mcpPageErrorNoDetails => 'No details';

  @override
  String get mcpPageClose => 'Close';

  @override
  String get mcpPageReconnect => 'Reconnect';

  @override
  String get mcpPageStatusConnected => 'Connected';

  @override
  String get mcpPageStatusConnecting => 'Connecting…';

  @override
  String get mcpPageStatusDisconnected => 'Disconnected';

  @override
  String get mcpPageStatusAuthorizationRequired => 'Authorization required';

  @override
  String get mcpPageStatusAuthorizing => 'Authorizing…';

  @override
  String get mcpPageStatusDisabled => 'Disabled';

  @override
  String get mcpPageOAuthRequired => 'OAuth sign-in is required';

  @override
  String get mcpPageOAuthSignIn => 'Sign in with OAuth';

  @override
  String mcpPageToolsCount(int enabled, int total) {
    return 'Tools: $enabled/$total';
  }

  @override
  String get mcpPageConnectionFailed => 'Connection failed';

  @override
  String get mcpPageDetails => 'Details';

  @override
  String get mcpPageDelete => 'Delete';

  @override
  String get mcpPageConfirmDeleteTitle => 'Confirm Delete';

  @override
  String get mcpPageConfirmDeleteContent =>
      'This can be undone via Undo. Delete?';

  @override
  String get mcpPageServerDeleted => 'Server deleted';

  @override
  String get mcpPageUndo => 'Undo';

  @override
  String get mcpPageCancel => 'Cancel';

  @override
  String get mcpConversationSheetTitle => 'MCP Servers';

  @override
  String get mcpConversationSheetSubtitle =>
      'Select servers enabled for this conversation';

  @override
  String get mcpConversationSheetSelectAll => 'Select All';

  @override
  String get mcpConversationSheetClearAll => 'Clear';

  @override
  String get mcpConversationSheetNoRunning => 'No running MCP servers';

  @override
  String get mcpConversationSheetConnected => 'Connected';

  @override
  String mcpConversationSheetToolsCount(int enabled, int total) {
    return 'Tools: $enabled/$total';
  }

  @override
  String get mcpServerEditSheetEnabledLabel => 'Enabled';

  @override
  String get mcpServerEditSheetNameLabel => 'Name';

  @override
  String get mcpServerEditSheetTransportLabel => 'Transport';

  @override
  String get mcpServerEditSheetUrlLabel => 'Server URL';

  @override
  String get mcpServerEditSheetCustomHeadersTitle => 'Custom Headers';

  @override
  String get mcpServerEditSheetHeaderNameLabel => 'Header Name';

  @override
  String get mcpServerEditSheetHeaderNameHint => 'e.g. Authorization';

  @override
  String get mcpServerEditSheetHeaderValueLabel => 'Header Value';

  @override
  String get mcpServerEditSheetHeaderValueHint => 'e.g. Bearer xxxxxx';

  @override
  String get mcpServerEditSheetRemoveHeaderTooltip => 'Remove';

  @override
  String get mcpServerEditSheetAddHeader => 'Add Header';

  @override
  String get mcpServerEditSheetTitleEdit => 'Edit MCP';

  @override
  String get mcpServerEditSheetTitleAdd => 'Add MCP';

  @override
  String get mcpServerEditSheetSyncToolsTooltip => 'Sync Tools';

  @override
  String get mcpServerEditSheetTabBasic => 'Basic';

  @override
  String get mcpServerEditSheetTabTools => 'Tools';

  @override
  String get mcpServerEditSheetNoToolsHint => 'No tools, tap refresh to sync';

  @override
  String get mcpServerEditSheetCancel => 'Cancel';

  @override
  String get mcpServerEditSheetSave => 'Save';

  @override
  String get mcpServerEditSheetUrlRequired => 'Please enter server URL';

  @override
  String get defaultModelPageBackTooltip => 'Back';

  @override
  String get defaultModelPageTitle => 'Default Model';

  @override
  String get defaultModelPageChatModelTitle => 'Chat Model';

  @override
  String get defaultModelPageChatModelSubtitle => 'Global default chat model';

  @override
  String get defaultModelPageTitleModelTitle => 'Title Summary Model';

  @override
  String get defaultModelPageTitleModelSubtitle =>
      'Summarizes conversation titles using the current chat model by default, or a selected model. Creation also uses it to name topics automatically.';

  @override
  String get titleModelAutoTiming => 'When to generate titles';

  @override
  String get titleModelAfterFirstMessage => 'After first message';

  @override
  String get titleModelAfterFirstReply => 'After first reply';

  @override
  String get titleModelThinkingTitle => 'Enable Thinking';

  @override
  String get defaultModelPageSummaryModelTitle => 'Summary Model';

  @override
  String get defaultModelPageSummaryModelSubtitle =>
      'Used for generating conversation summaries; prefer fast and cheap models';

  @override
  String get defaultModelPageSuggestionModelTitle => 'Chat Suggestions Model';

  @override
  String get defaultModelPageSuggestionModelSubtitle =>
      'Generates follow-up suggestion bubbles using the current chat model or a selected model. Disabled by default.';

  @override
  String get assistantEditRecentChatsSummaryFrequencyTitle =>
      'Summary Refresh Frequency';

  @override
  String get assistantEditRecentChatsSummaryFrequencyDescription =>
      'Refresh recent-chat summaries after the selected number of new messages.';

  @override
  String assistantEditRecentChatsSummaryFrequencyOption(int count) {
    return 'Every $count';
  }

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomButton => 'Custom';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomTitle =>
      'Custom Summary Frequency';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomDescription =>
      'Enter how many new messages should accumulate before refreshing the recent-chat summary.';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomLabel =>
      'New message count';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomHint =>
      'Enter a number greater than 0';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomInvalid =>
      'Please enter a whole number greater than 0';

  @override
  String get defaultModelPageTranslateModelTitle => 'Translation Model';

  @override
  String get defaultModelPageTranslateModelSubtitle =>
      'Used for translating message content; prefer fast & accurate models';

  @override
  String get defaultModelPageOcrModelTitle => 'OCR Model';

  @override
  String backgroundTaskFailed(String task, String error) {
    return '$task failed: $error';
  }

  @override
  String get defaultModelPageOcrModelSubtitle =>
      'Used for extracting text and descriptions from images';

  @override
  String get defaultModelPageOcrModelRequiresImageInput =>
      'Select a model tagged with image input for OCR';

  @override
  String get defaultModelPagePromptLabel => 'Prompt';

  @override
  String get defaultModelPageTitlePromptHint =>
      'Enter prompt template for title summarization';

  @override
  String get defaultModelPageSummaryPromptHint =>
      'Enter prompt template for summary generation';

  @override
  String get defaultModelPageSuggestionPromptHint =>
      'Enter prompt template for chat suggestions';

  @override
  String get defaultModelPageTranslatePromptHint =>
      'Enter prompt template for translation';

  @override
  String get defaultModelPageOcrPromptHint =>
      'Enter prompt template for OCR image understanding';

  @override
  String get defaultModelPageResetDefault => 'Reset to default';

  @override
  String get defaultModelPageDisable => 'Disable';

  @override
  String get defaultModelPageSave => 'Save';

  @override
  String defaultModelPageTitleVars(String contentVar, String localeVar) {
    return 'Vars: content: $contentVar, locale: $localeVar';
  }

  @override
  String defaultModelPageSummaryVars(
    String previousSummaryVar,
    String userMessagesVar,
  ) {
    return 'Variables: previous summary: $previousSummaryVar, new messages: $userMessagesVar';
  }

  @override
  String defaultModelPageSuggestionVars(String contentVar, String localeVar) {
    return 'Variables: conversation: $contentVar, language: $localeVar';
  }

  @override
  String get defaultModelPageCompressModelTitle => 'Compress Model';

  @override
  String get defaultModelPageCompressModelSubtitle =>
      'The model used to summarize long chats. A fast model is usually enough.';

  @override
  String get defaultModelPageCompressPromptHint =>
      'Enter the prompt used when compressing.';

  @override
  String defaultModelPageCompressVars(String contentVar, String localeVar) {
    return 'Variables: conversation $contentVar, language $localeVar';
  }

  @override
  String defaultModelPageTranslateVars(String sourceVar, String targetVar) {
    return 'Variables: source text: $sourceVar, target language: $targetVar';
  }

  @override
  String get defaultModelPageUseCurrentModel => 'Use current chat model';

  @override
  String get defaultModelPageNotEnabled => 'Not enabled';

  @override
  String get translatePagePasteButton => 'Paste';

  @override
  String get translatePageCopyResult => 'Copy result';

  @override
  String get translatePageClearAll => 'Clear All';

  @override
  String get translatePageInputHint => 'Enter text to translate…';

  @override
  String get translatePageOutputHint => 'Translated result appears here…';

  @override
  String get modelDetailSheetAddModel => 'Add Model';

  @override
  String get modelDetailSheetEditModel => 'Edit Model';

  @override
  String get modelDetailSheetBasicTab => 'Basic';

  @override
  String get modelDetailSheetAdvancedTab => 'Advanced';

  @override
  String get modelDetailSheetBuiltinToolsTab => 'Built-in Tools';

  @override
  String get modelDetailSheetModelIdLabel => 'Model ID';

  @override
  String get modelDetailSheetModelIdHint =>
      'Required, suggest lowercase/digits/hyphens';

  @override
  String get modelDetailSheetModelNameLabel => 'Model Name';

  @override
  String get modelDetailSheetModelTypeLabel => 'Model Type';

  @override
  String get modelDetailSheetChatType => 'Chat';

  @override
  String get modelDetailSheetEmbeddingType => 'Embedding';

  @override
  String get modelDetailSheetInputModesLabel => 'Input Modes';

  @override
  String get modelDetailSheetOutputModesLabel => 'Output Modes';

  @override
  String get modelDetailSheetAbilitiesLabel => 'Abilities';

  @override
  String get modelDetailSheetTextMode => 'Text';

  @override
  String get modelDetailSheetImageMode => 'Image';

  @override
  String get modelDetailSheetToolsAbility => 'Tools';

  @override
  String get modelDetailSheetReasoningAbility => 'Reasoning';

  @override
  String get modelDetailSheetCustomHeadersTitle => 'Custom Headers';

  @override
  String get modelDetailSheetAddHeader => 'Add Header';

  @override
  String get modelDetailSheetCustomBodyTitle => 'Custom Body';

  @override
  String get modelFetchTitle => 'Fetch models';

  @override
  String get modelFetchSearchHint => 'Search model names or API IDs';

  @override
  String get modelFetchAdded => 'Added';

  @override
  String get modelTypeDecision => 'Decision';

  @override
  String get modelFetchNotAdded => 'Not added';

  @override
  String get modelFetchRefresh => 'Fetch again';

  @override
  String get modelFetchFailed => 'Couldn’t fetch models';

  @override
  String get modelFetchFailureHint =>
      'Check the API key, the provider URL, and your connection.';

  @override
  String modelFetchSummary(int added, int total) {
    return 'Added $added / $total';
  }

  @override
  String modelFetchDesktopSummary(int added, int total) {
    return 'Added $added / $total models · Changes saved immediately';
  }

  @override
  String modelFetchFilteredSummary(int added, int total) {
    return '$total matches · $added added';
  }

  @override
  String get modelFetchRemoveAll => 'Remove all';

  @override
  String get modelFetchInvertTooltip => 'Invert';

  @override
  String get modelDetailSheetSaveFailedMessage =>
      'Save failed. Please try again.';

  @override
  String get modelDetailSheetAddBody => 'Add Body';

  @override
  String get modelDetailSheetBuiltinToolsDescription =>
      'Built-in tools depend on the provider and API mode.';

  @override
  String get modelDetailSheetUrlContextTool => 'URL Context';

  @override
  String get modelDetailSheetUrlContextToolDescription =>
      'Enable URL content ingestion';

  @override
  String get modelDetailSheetCodeExecutionTool => 'Code Execution';

  @override
  String get modelDetailSheetCodeExecutionToolDescription =>
      'Enable code execution tool';

  @override
  String get modelDetailSheetYoutubeTool => 'YouTube';

  @override
  String get modelDetailSheetYoutubeToolDescription =>
      'Enable YouTube URL ingestion (auto-detect links in prompts)';

  @override
  String get modelDetailSheetOpenaiBuiltinToolsResponsesOnlyHint =>
      'Requires OpenAI Responses API.';

  @override
  String get modelDetailSheetWebFetchTool => 'Web Fetch';

  @override
  String get modelDetailSheetOpenrouterWebFetchToolDescription =>
      'Enable OpenRouter web fetch server tool';

  @override
  String get modelDetailSheetClaudeWebFetchToolDescription =>
      'Let Claude fetch pages and PDFs from URLs in the conversation';

  @override
  String get modelDetailSheetClaudeCodeExecutionToolDescription =>
      'Let Claude run Python and Bash in Anthropic\'s sandbox';

  @override
  String get modelDetailSheetOpenrouterShellTool => 'Shell';

  @override
  String get modelDetailSheetOpenrouterShellToolDescription =>
      'Run Shell commands in a hosted, isolated sandbox';

  @override
  String get modelDetailSheetOpenaiCodeInterpreterTool => 'Code Interpreter';

  @override
  String get modelDetailSheetOpenaiCodeInterpreterToolDescription =>
      'Enable code interpreter tool (container auto, memory limit 4g)';

  @override
  String get modelDetailSheetOpenaiImageGenerationTool => 'Image Generation';

  @override
  String get modelDetailSheetOpenaiImageGenerationToolDescription =>
      'Enable image generation tool';

  @override
  String get modelDetailSheetCancelButton => 'Cancel';

  @override
  String get modelDetailSheetAddButton => 'Add';

  @override
  String get modelDetailSheetConfirmButton => 'Confirm';

  @override
  String get modelDetailSheetInvalidIdError =>
      'Please enter a valid model ID (>=2 chars)';

  @override
  String get modelDetailSheetHeaderKeyHint => 'Header Key';

  @override
  String get modelDetailSheetHeaderValueHint => 'Header Value';

  @override
  String get modelDetailSheetBodyKeyHint => 'Body Key';

  @override
  String get modelDetailSheetBodyJsonHint => 'Body JSON';

  @override
  String get modelSpecFormSourceCustom => 'Custom';

  @override
  String get modelSpecFormSourceCatalog => 'Catalog';

  @override
  String get modelSpecFormSourceInferred => 'Inferred';

  @override
  String get modelSpecFormSourceDefault => 'Default';

  @override
  String get modelSpecFormReset => 'Reset to default';

  @override
  String get modelSpecFormModalitiesSection => 'Modalities & abilities';

  @override
  String get modelSpecFormImageType => 'Image';

  @override
  String get modelSpecFormAudioMode => 'Audio';

  @override
  String modelSpecFormRelayAudioTitle(String host) {
    return 'Send audio to $host?';
  }

  @override
  String get modelSpecFormRelayAudioMessage =>
      'When you use this model, audio attachments from the current message and chat history will be sent to this third-party provider. This experimental feature may not work and may cost extra. Enable it only if you trust the provider.';

  @override
  String get modelSpecFormVideoMode => 'Video';

  @override
  String get modelSpecFormPdfMode => 'PDF';

  @override
  String get modelSpecFormStructuredOutputAbility => 'Structured Output';

  @override
  String get modelSpecFormReasoningSection => 'Reasoning';

  @override
  String get modelSpecFormDialect => 'Dialect';

  @override
  String get modelSpecFormDialectNone => 'None';

  @override
  String get modelSpecFormDialectNoneSubtitle => 'No reasoning fields';

  @override
  String get modelSpecFormDialectOpenaiReasoningEffort =>
      'OpenAI reasoning effort';

  @override
  String get modelSpecFormDialectOpenaiReasoningEffortSubtitle =>
      'reasoning_effort';

  @override
  String get modelSpecFormDialectOpenaiResponsesReasoning =>
      'OpenAI Responses reasoning';

  @override
  String get modelSpecFormDialectOpenaiResponsesReasoningSubtitle =>
      'reasoning.effort';

  @override
  String get modelSpecFormDialectOpenrouterReasoning => 'OpenRouter reasoning';

  @override
  String get modelSpecFormDialectOpenrouterReasoningSubtitle => 'reasoning';

  @override
  String get modelSpecFormDialectAnthropicBudget => 'Anthropic budget';

  @override
  String get modelSpecFormDialectAnthropicBudgetSubtitle =>
      'thinking.budget_tokens';

  @override
  String get modelSpecFormDialectAnthropicAdaptiveEffort =>
      'Anthropic adaptive effort';

  @override
  String get modelSpecFormDialectAnthropicAdaptiveEffortSubtitle =>
      'thinking + output_config.effort';

  @override
  String get modelSpecFormDialectAnthropicBetweenTools =>
      'Anthropic adaptive / between_tools';

  @override
  String get modelSpecFormDialectAnthropicBetweenToolsSubtitle =>
      'Adaptive thinking; Off uses between_tools';

  @override
  String get modelSpecFormDialectAnthropicEffort => 'Anthropic effort';

  @override
  String get modelSpecFormDialectAnthropicEffortSubtitle =>
      'thinking + output_config.effort';

  @override
  String get modelSpecFormDialectGeminiThinkingBudget =>
      'Gemini thinking budget';

  @override
  String get modelSpecFormDialectGeminiThinkingBudgetSubtitle =>
      'thinkingConfig.thinkingBudget';

  @override
  String get modelSpecFormDialectGeminiThinkingLevel => 'Gemini thinking level';

  @override
  String get modelSpecFormDialectGeminiThinkingLevelSubtitle =>
      'thinkingConfig.thinkingLevel';

  @override
  String get modelSpecFormDialectQwenEnableThinking => 'Qwen enable thinking';

  @override
  String get modelSpecFormDialectQwenEnableThinkingSubtitle =>
      'enable_thinking';

  @override
  String get modelSpecFormDialectThinkingType => 'Thinking type';

  @override
  String get modelSpecFormDialectThinkingTypeSubtitle => 'thinking.type';

  @override
  String get modelSpecFormDialectSiliconflowEnableThinking =>
      'SiliconFlow enable thinking';

  @override
  String get modelSpecFormDialectSiliconflowEnableThinkingSubtitle =>
      'enable_thinking';

  @override
  String get modelSpecFormDialectInternThinkingMode => 'Intern thinking mode';

  @override
  String get modelSpecFormDialectInternThinkingModeSubtitle => 'thinking_mode';

  @override
  String get modelSpecFormDialectChatTemplateKwargs => 'Chat template kwargs';

  @override
  String get modelSpecFormDialectChatTemplateKwargsSubtitle =>
      'chat_template_kwargs.enable_thinking';

  @override
  String get modelSpecFormDialectKimiThinking => 'Kimi thinking';

  @override
  String get modelSpecFormDialectKimiThinkingSubtitle => 'thinking';

  @override
  String get modelSpecFormDialectCustom => 'Custom JSON';

  @override
  String get modelSpecFormDialectCustomSubtitle => 'Per-level JSON patch';

  @override
  String get modelSpecFormLevels => 'Supported levels';

  @override
  String get modelSpecFormCanDisable => 'Allow disabling';

  @override
  String get modelSpecFormDefaultLevel => 'Default level';

  @override
  String get modelSpecFormBudgets => 'Token budgets';

  @override
  String modelSpecFormBudgetPlaceholder(String tokens) {
    return '$tokens';
  }

  @override
  String modelSpecFormCustomPatch(String level) {
    return 'JSON patch ($level)';
  }

  @override
  String get modelSpecFormCustomPatchHint => 'e.g. reasoning_effort: high';

  @override
  String get modelSpecFormInvalidJson =>
      'Custom reasoning patch must be a valid JSON object';

  @override
  String get modelSpecFormInvalidNumber => 'Please enter a valid number';

  @override
  String get modelSpecFormStrategySection => 'Strategy';

  @override
  String get modelSpecFormSampling => 'Sampling';

  @override
  String get modelSpecFormRequestQuirks => 'Request compatibility';

  @override
  String get modelSpecFormDynamicWebSearch => 'Dynamic filtering search tools';

  @override
  String get modelSpecFormDynamicWebSearchSubtitle =>
      'When dynamic filtering is on, send the 2026-03-18 web search and fetch tools';

  @override
  String get modelSpecFormRemoteImageUrls => 'Remote image links';

  @override
  String get modelSpecFormRemoteImageUrlsSubtitle =>
      'Send http(s) image links as-is; when off, remote links are dropped and only local images are sent';

  @override
  String get modelSpecFormResponseSpeedTiers => 'Response speed tiers';

  @override
  String get modelSpecFormResponseSpeedTiersSubtitle =>
      'Customize which acceleration tiers this model offers in chats. Clear both to offer only Standard.';

  @override
  String get modelSpecFormPromptCacheControl => 'Prompt cache marker';

  @override
  String get modelSpecFormPromptCacheControlSubtitle =>
      'When prompt caching is on, add cache_control to OpenRouter requests';

  @override
  String get modelSpecFormSamplingAlways => 'Always';

  @override
  String get modelSpecFormSamplingAlwaysSubtitle =>
      'Keep temperature and other sampling fields';

  @override
  String get modelSpecFormSamplingOnlyWhenReasoningOff =>
      'Only when reasoning is off';

  @override
  String get modelSpecFormSamplingOnlyWhenReasoningOffSubtitle =>
      'Strip sampling fields while the model is thinking';

  @override
  String get modelSpecFormSamplingNever => 'Never';

  @override
  String get modelSpecFormSamplingNeverSubtitle =>
      'Always strip sampling fields';

  @override
  String get modelSpecFormReplay => 'Reasoning replay';

  @override
  String get modelSpecFormReplayNone => 'None';

  @override
  String get modelSpecFormReplayNoneSubtitle =>
      'Do not send prior reasoning back to the model';

  @override
  String get modelSpecFormReplayToolTurns => 'Tool turns';

  @override
  String get modelSpecFormReplayToolTurnsSubtitle =>
      'Replay reasoning on tool-call turns';

  @override
  String get modelSpecFormReplayAll => 'All';

  @override
  String get modelSpecFormReplayAllSubtitle =>
      'Replay reasoning on every follow-up turn';

  @override
  String get modelSpecFormReplayField => 'Replay field';

  @override
  String get modelSpecFormReplayFieldReasoningContent => 'reasoning_content';

  @override
  String get modelSpecFormReplayFieldReasoning => 'reasoning';

  @override
  String get modelSpecFormReplayFieldReasoningDetails => 'reasoning_details';

  @override
  String get modelSpecFormLimitsSection => 'Limits';

  @override
  String get modelSpecFormLimitsPricingSection => 'Limits & pricing';

  @override
  String get modelSpecFormContextWindow => 'Context window';

  @override
  String get modelSpecFormMaxOutput => 'Max output';

  @override
  String get modelSpecFormPricingSection => 'Pricing';

  @override
  String get modelSpecFormPerRequestHint =>
      'Each model request costs the same. A reply that uses tools may require several requests.';

  @override
  String get modelSpecFormPricingInput => 'Input';

  @override
  String get modelSpecFormPricingOutput => 'Output';

  @override
  String get modelSpecFormPricingCacheRead => 'Cache read';

  @override
  String get modelSpecFormPricingCacheWrite => 'Cache write';

  @override
  String get modelSpecFormAddPriceTier => 'Add pricing tier';

  @override
  String get modelSpecFormRemovePriceTier => 'Remove pricing tier';

  @override
  String get modelSpecFormTierThreshold => 'Input over (tokens)';

  @override
  String get modelSpecFormTierHint =>
      'Each request uses the prices for the highest threshold it exceeds. Input includes cache reads and writes. Leave cache prices blank to estimate them from this tier’s input price.';

  @override
  String get modelSpecFormInvalidPriceTier =>
      'Use a different positive whole number for each threshold. Enter non-negative input and output prices for every tier, including the base price.';

  @override
  String get timePricingTitle => 'Time-based pricing';

  @override
  String get timePricingEnabled => 'Enable time-based pricing';

  @override
  String timePricingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count periods',
      one: '1 period',
    );
    return '$_temp0';
  }

  @override
  String get timePricingZone => 'Billing time zone';

  @override
  String get timePricingLocal => 'Device time zone';

  @override
  String get timePricingBeijing => 'Beijing';

  @override
  String get timePricingSearch => 'Search cities or time zones';

  @override
  String get timePricingPeriods => 'Pricing periods';

  @override
  String get timePricingAdd => 'Add period';

  @override
  String get timePricingEdit => 'Edit period';

  @override
  String get timePricingRemove => 'Delete period';

  @override
  String get timePricingRemoved => 'Period deleted';

  @override
  String get timePricingInactive =>
      'All requests use the regular price. Turning this off keeps your periods.';

  @override
  String get timePricingHint =>
      'The time each request is sent determines its rate. Outside these periods and on excluded dates, regular prices apply.';

  @override
  String get timePricingEmpty =>
      'Add at least one period or turn off time-based pricing.';

  @override
  String get timePricingExcluded => 'Excluded dates';

  @override
  String get timePricingExcludeHint =>
      'Select dates to charge the regular price all day, such as public holidays.';

  @override
  String timePricingDates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get timePricingStart => 'Start time';

  @override
  String get timePricingEnd => 'End time';

  @override
  String get timePricingNoZones => 'No matching time zones';

  @override
  String get timePricingNextDay => 'Next day';

  @override
  String get timePricingNightHint =>
      'Choose the days on which the period starts. It ends the following day.';

  @override
  String get timePricingWeekdays => 'Mon–Fri';

  @override
  String get timePricingWeekend => 'Sat–Sun';

  @override
  String get timePricingFactor => 'Price multiplier';

  @override
  String get timePricingFactorHint =>
      'Use 2 for twice the regular price or 0.5 for half price.';

  @override
  String get timePricingInvalidFactor => 'Enter a non-negative multiplier.';

  @override
  String get timePricingSelectDay => 'Select at least one day.';

  @override
  String get timePricingEqualTimes => 'Start and end times must differ.';

  @override
  String timePricingOverlap(String period) {
    return 'Overlaps $period. Change the time or days.';
  }

  @override
  String get timePricingPreview => 'Cost preview';

  @override
  String get timePricingTime => 'Request time';

  @override
  String get timePricingRegular => 'Regular price';

  @override
  String get timePricingMissing => 'Set a model price to preview the cost.';

  @override
  String timePricingSample(String input, String output) {
    return '$input in · $output out';
  }

  @override
  String get timePricingInvalidTokens =>
      'Use whole, non-negative token counts. Cache hits cannot exceed input.';

  @override
  String get timePricingSampleHint =>
      'This preview uses the model’s listed prices. It sends no requests and does not affect usage statistics.';

  @override
  String get tokenUsagePriceTier => 'Pricing tier';

  @override
  String get tokenUsageBaseTier => 'Base';

  @override
  String get modelSpecFormCurrency => 'Currency';

  @override
  String get modelSpecFormAdvancedSection => 'Request';

  @override
  String get modelSelectSheetDesktopSearchHint =>
      'Search model name, ID or provider…';

  @override
  String get modelSelectSheetCollapseAll => 'Collapse all groups';

  @override
  String get modelSelectSheetExpandAll => 'Expand all groups';

  @override
  String get modelSelectSheetSort => 'Sort';

  @override
  String get modelSelectSheetDragToReorder => 'Drag to reorder';

  @override
  String get modelSelectSheetNoMatches => 'No matching models';

  @override
  String get modelSelectSheetNoMatchesHint =>
      'Try clearing your search or changing the capability filter.';

  @override
  String get modelSelectSheetResetFilters => 'Clear filters';

  @override
  String get modelSelectSheetKeyMove => 'Move';

  @override
  String get modelSelectSheetKeyFold => 'Fold group';

  @override
  String get modelSelectSheetRightClick => 'Right-click';

  @override
  String get modelSelectSheetEditParameters => 'Edit parameters';

  @override
  String modelSelectSheetAssistantModel(String model) {
    return 'Assistant: $model';
  }

  @override
  String get modelSelectSheetSearchHint => 'Search models or providers';

  @override
  String get modelSelectSheetFavoritesSection => 'Favorites';

  @override
  String get modelSelectSheetFollowAssistant =>
      'Follow assistant default model';

  @override
  String get modelSelectSheetFavoriteTooltip => 'Favorite';

  @override
  String get modelSelectSheetChatType => 'Chat';

  @override
  String get modelSelectSheetEmbeddingType => 'Embedding';

  @override
  String get providerDetailPageShareTooltip => 'Share';

  @override
  String get providerDetailPageDeleteProviderTooltip => 'Delete Provider';

  @override
  String get providerDetailPageDeleteProviderTitle => 'Delete Provider';

  @override
  String get providerDetailPageDeleteProviderContent =>
      'Are you sure you want to delete this provider? This cannot be undone.';

  @override
  String get providerDetailPageCancelButton => 'Cancel';

  @override
  String get providerDetailPageDeleteButton => 'Delete';

  @override
  String get providerDetailPageProviderDeletedSnackbar => 'Provider deleted';

  @override
  String get providerDetailPageConfigTab => 'Config';

  @override
  String get providerDetailPageModelsTab => 'Models';

  @override
  String get providerDetailWebsite => 'Website';

  @override
  String get providerDetailBuy => 'Buy';

  @override
  String get providerDetailEditName => 'Edit name';

  @override
  String get providerDetailChangeAvatar => 'Change icon';

  @override
  String get providerDetailEnabled => 'Enabled';

  @override
  String get providerDetailDisabled => 'Disabled';

  @override
  String get providerQuotaTitle => 'Quota and balance';

  @override
  String get providerQuotaSubscription => 'Subscription quota';

  @override
  String get providerQuotaEnable => 'Check quota and balance';

  @override
  String get providerQuotaEnableHint =>
      'Show in the model picker and warn in chat when low.';

  @override
  String get providerQuotaMethod => 'Query method';

  @override
  String providerQuotaAutomatic(String provider) {
    return 'Automatic · $provider';
  }

  @override
  String get providerQuotaCustom => 'Custom request';

  @override
  String providerQuotaHost(String host) {
    return 'Recognized by API Base URL. The query sends the API key only to $host.';
  }

  @override
  String get providerQuotaInvalidAddress =>
      'Check the API Base URL and use a valid HTTPS address for balance queries.';

  @override
  String get providerBalanceGatewayPending => 'Confirm external address';

  @override
  String get providerBalanceGatewayTitle => 'Allow external balance queries?';

  @override
  String providerBalanceGatewayMessage(String origin) {
    return 'By default, balance checks and automatic refreshes send this provider’s API key to the address below. Only allow this if you trust it.\n\n$origin';
  }

  @override
  String get providerBalanceGatewayAllow => 'Allow and check';

  @override
  String get providerQuotaDetect => 'Detect once';

  @override
  String get providerQuotaUnknown =>
      'Check whether this relay supports balance queries.';

  @override
  String get providerQuotaRelay =>
      'The relay reports this balance. Check its dashboard for details.';

  @override
  String get providerQuotaNoApi => 'No supported query endpoint found.';

  @override
  String get providerQuotaVisit => 'Open dashboard';

  @override
  String get providerQuotaInvalidKey => 'Invalid API key. Check your key.';

  @override
  String get providerQuotaNoSubscription =>
      'This key has no OpenCode Go subscription.';

  @override
  String get providerQuotaOffline =>
      'Could not connect. Will update when back online.';

  @override
  String get providerQuotaInvalidResponse =>
      'Could not read usage. The API response may have changed.';

  @override
  String providerQuotaAt(String time) {
    return 'Data from $time';
  }

  @override
  String get providerQuotaJustNow => 'Just updated';

  @override
  String get providerQuotaUsed => 'Used';

  @override
  String get providerQuotaRemaining => 'Remaining';

  @override
  String get providerQuotaWeek => 'Weekly';

  @override
  String get providerQuotaMonth => 'Monthly';

  @override
  String providerQuotaHours(String count) {
    return '${count}h';
  }

  @override
  String get providerQuotaNotStarted => 'Timer not started';

  @override
  String providerQuotaResets(String time) {
    return 'Resets $time';
  }

  @override
  String providerQuotaInMinutes(String minutes) {
    return 'Resets in $minutes min';
  }

  @override
  String providerQuotaInHours(String hours, String minutes) {
    return 'Resets in ${hours}h ${minutes}m';
  }

  @override
  String get providerQuotaDue => 'Reset pending';

  @override
  String get providerQuotaExhausted => 'Used up';

  @override
  String providerQuotaTopUp(String amount) {
    return 'Paid $amount';
  }

  @override
  String providerQuotaGift(String amount) {
    return 'Bonus $amount';
  }

  @override
  String get providerQuotaSwitch => 'Switch model';

  @override
  String get providerQuotaContinue => 'Switch model and retry';

  @override
  String providerQuotaEmpty(String provider) {
    return '$provider is out of quota';
  }

  @override
  String providerQuotaInsufficient(String provider) {
    return 'Insufficient balance on $provider';
  }

  @override
  String get providerQuotaTryLater =>
      'Try again later or choose another model.';

  @override
  String get providerQuotaRaw => 'Original error';

  @override
  String get providerDetailBalanceOff => 'Off';

  @override
  String get providerDetailBalanceFailed => 'Query failed';

  @override
  String get providerDetailConnection => 'Connection';

  @override
  String get providerDetailInterface => 'API';

  @override
  String get providerDetailResponsesTitle => 'Response API';

  @override
  String get providerDetailResponsesHint => 'Send requests to /responses';

  @override
  String get providerDetailCacheKeyHint =>
      'Include prompt_cache_key if supported';

  @override
  String get providerDetailVertexHint =>
      'Use a region, project ID and service account JSON';

  @override
  String get providerDetailClaudeCacheHint =>
      'Include cache_control for Claude requests';

  @override
  String get providerDetailMultiKeyHint =>
      'Rotate keys using the load balancing strategy';

  @override
  String get providerDetailMoreHint =>
      'Context window, request budget, proxy, custom requests and pricing';

  @override
  String get providerDetailTestHeading => 'Connection test';

  @override
  String get providerDetailUntested => 'Not tested yet';

  @override
  String get providerDetailTestHint =>
      'Send a minimal request to check the key and URL';

  @override
  String get providerDetailAwaiting => 'Waiting for the provider';

  @override
  String get providerDetailTestFailed => 'Test failed';

  @override
  String get providerDetailModified => 'Configuration changed';

  @override
  String get providerDetailRetestHint => 'Changes haven’t been tested yet';

  @override
  String get providerDetailTestModel => 'Test model';

  @override
  String get providerDetailRequestDetails => 'Request details';

  @override
  String get providerDetailResponse => 'Response';

  @override
  String get providerDetailSearch => 'Search models';

  @override
  String providerDetailMatches(int count) {
    return '$count matches';
  }

  @override
  String providerDetailNoMatch(String query) {
    return 'No model IDs contain “$query”';
  }

  @override
  String providerDetailEmptyHint(String provider) {
    return 'Fetch available models from $provider or enter a model ID manually.';
  }

  @override
  String get providerDetailManualAdd => 'Add manually';

  @override
  String get providerDetailStream => 'Stream';

  @override
  String providerDetailRemoved(String model) {
    return 'Removed $model';
  }

  @override
  String get providerDetailRestored => 'Restored';

  @override
  String get providerDetailPageMore => 'More';

  @override
  String get providerDetailPageCustomRequestTitle => 'Custom Request';

  @override
  String get providerDetailPageCustomRequestDescription =>
      'Applies to every model from this provider. Model settings override these values; these values override assistant settings.';

  @override
  String get providerDetailPageNetworkTab => 'Network';

  @override
  String get providerDetailPageEnabledTitle => 'Enabled';

  @override
  String get providerDetailPageManageSectionTitle => 'Manage';

  @override
  String get providerDetailPageNameLabel => 'Name';

  @override
  String get providerDetailPageApiKeyHint => 'Leave empty to use default';

  @override
  String get providerSponsorSeanAiDescription =>
      'Start chatting right away with 20 free trials, no signup or API key required. Monthly plans on the official website offer unlimited chats without tracking credits. Sign up and check in daily to earn free credits. Popular models including Rumeng (入梦), DeepSeek, Gemini, and Claude are available for companionship, creative writing, and everyday chat.';

  @override
  String get providerSponsorLaysoAiDescription =>
      'Use one API key for Claude, GPT, Gemini, DeepSeek, Grok, Codex, and more. LAYSO AI is fully compatible with the OpenAI API and uses smart routing to connect to Kelivo and other AI clients. Pay as you go without a subscription. Select models cost less than 10% of the official price. Sign up to get 1🍪. When a friend signs up through your invite, you each get 1🍪, and you earn a commission every time they top up.';

  @override
  String get providerSponsorX6AiDescription =>
      'One API key for Claude, GPT, Gemini, DeepSeek, Grok and more, fully OpenAI-compatible. Plans start at just \$5 a month, about 1 RMB a day. Clients for Windows, Mac, Android, iPhone, and HarmonyOS — zero setup, works out of the box, beginner-friendly. Sign up and get 20% off your first top-up.';

  @override
  String get providerSponsorMumuApiDescription =>
      'Mumu API offers direct, stable access to genuine GPT, Claude, Gemini, and other leading models, with transparent 1:1 credit conversion and no conversation storage.\nEnter kelivo to claim exclusive limited-time credits!';

  @override
  String get providerSponsorXinyunDescription =>
      '芯云 self-hosts models for AI emotional companionship. Its most empathetic model, deepseek v3.2-wj, outperforms Gemini at emotional companionship.';

  @override
  String get providerDetailPageHideTooltip => 'Hide';

  @override
  String get providerDetailPageShowTooltip => 'Show';

  @override
  String get providerDetailPageCopyApiKey => 'Copy API key';

  @override
  String get providerDetailPageCopyApiKeyFailed =>
      'Could not copy the API key. Please try again.';

  @override
  String get providerDetailPageApiPathLabel => 'API Path';

  @override
  String get providerDetailPageResponseApiTitle => 'Response API (/responses)';

  @override
  String get providerDetailPagePromptCacheKeyTitle =>
      'Send Conversation Cache Key';

  @override
  String get providerDetailPagePromptCacheKeyHelp =>
      'Adds a stable prompt_cache_key for each conversation to OpenAI-compatible requests. Enable only if your provider supports it. Custom Body values take precedence; cache hits are not guaranteed.';

  @override
  String get providerDetailPageAihubmixAppCodeLabel => 'APP-Code (10% off)';

  @override
  String get providerDetailPageAihubmixAppCodeHelp =>
      'Adds header APP-Code requests to get a 10% discount. Only affects AIhubmix.';

  @override
  String get providerDetailPageClaudePromptCachingTitle =>
      'Claude Prompt Caching';

  @override
  String get providerDetailPageClaudePromptCachingHelp =>
      'Adds cache_control to Claude requests through Anthropic or OpenRouter.';

  @override
  String get providerDetailPageClaudePromptCachingTtlTitle => 'Cache TTL';

  @override
  String get providerDetailPageClaudePromptCachingTtlHelp =>
      '5 minutes is the default. 1 hour costs more to write but can reduce rebuilds in long conversations.';

  @override
  String get providerDetailPageClaudePromptCachingTtl5m => '5 min';

  @override
  String get providerDetailPageClaudePromptCachingTtl1h => '1 hour';

  @override
  String get providerBalanceAutoRefresh => 'Automatic balance refresh';

  @override
  String get providerBalanceScopeProvider => 'This provider';

  @override
  String get providerBalanceScopeGlobal => 'Global defaults';

  @override
  String get providerBalanceInterval => 'Timed refresh';

  @override
  String get providerBalanceFalPermissionHint =>
      'Balance queries need a fal key with the billing:usage:read permission. To use a separate billing key, add an Authorization header here with the value Key followed by a space and the key.';

  @override
  String get providerBalanceRefreshAfterGeneration =>
      'Refresh after generation';

  @override
  String get providerBalanceRefreshOnReply => 'Refresh after replies';

  @override
  String providerBalanceFollowDefault(String value) {
    return 'Default · $value';
  }

  @override
  String get providerBalanceRefreshOff => 'Off';

  @override
  String get providerBalanceRefreshOn => 'On';

  @override
  String providerBalanceRefreshMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get providerBalanceRefreshHour => '1 hour';

  @override
  String get providerBalanceCustomInterval => 'Custom interval…';

  @override
  String get providerBalanceIntervalMinutes => 'Interval in minutes';

  @override
  String get providerBalanceRefreshNow => 'Refresh balance now';

  @override
  String providerBalanceLastUpdated(String date, String time) {
    return 'Last updated $date at $time';
  }

  @override
  String get providerDetailPageBalanceTitle => 'Account Balance';

  @override
  String get providerDetailPageBalanceInfo => 'Get account balance';

  @override
  String get providerDetailPageBalanceApiPathLabel => 'Balance API Path or URL';

  @override
  String get providerDetailPageBalanceMethodLabel => 'HTTP Method';

  @override
  String providerDetailPageBalanceRequestHint(String apiKeyPlaceholder) {
    return 'These settings apply only to balance queries. Use $apiKeyPlaceholder in headers or the body to insert the current API key. Authentication defaults to Bearer; a blank header value removes that header.';
  }

  @override
  String get providerDetailPageBalanceBodyLabel => 'Request Body (Optional)';

  @override
  String get providerDetailPageBalanceBodyHint =>
      'Sent with POST only. Leave empty to send no body. Content-Type defaults to application/json; add a header to use another format.';

  @override
  String get providerDetailPageBalanceResultPathLabel => 'Balance value';

  @override
  String providerDetailPageBalanceResultPathHint(String example) {
    return 'To convert points, use $example.';
  }

  @override
  String get providerDetailPageBalanceQueryButton => 'Check Balance';

  @override
  String get providerDetailPageBalanceQuerying => 'Checking...';

  @override
  String get providerDetailPageBalanceResetDefaultsButton =>
      'Restore default balance settings';

  @override
  String get providerDetailPageBalanceResetConfirmMessage =>
      'This will replace this provider’s custom balance request settings, restore the default state of its balance switch, and make automatic refresh follow the global settings.';

  @override
  String get providerDetailPageBalanceResetConfirmButton => 'Restore defaults';

  @override
  String providerDetailPageBalanceResult(String value) {
    return 'Balance: $value';
  }

  @override
  String providerDetailPageBalanceError(String message) {
    return 'Balance query failed: $message';
  }

  @override
  String get providerDetailPageVertexAiTitle => 'Vertex AI';

  @override
  String get providerDetailPageLocationLabel => 'Location';

  @override
  String get providerDetailPageProjectIdLabel => 'Project ID';

  @override
  String get providerDetailPageServiceAccountJsonLabel =>
      'Service Account JSON (paste or import)';

  @override
  String get providerDetailPageImportJsonButton => 'Import JSON';

  @override
  String get providerDetailPageImportJsonReadFailedMessage =>
      'Failed to read file';

  @override
  String get providerDetailPageTestButton => 'Test';

  @override
  String get providerDetailPageSaveButton => 'Save';

  @override
  String get providerDetailPageProviderRemovedMessage => 'Provider removed';

  @override
  String get providerDetailPageNoModelsTitle => 'No Models';

  @override
  String get providerDetailPageNoModelsSubtitle =>
      'Tap the buttons below to add models';

  @override
  String get providerDetailPageDeleteModelButton => 'Delete';

  @override
  String get providerDetailPageConfirmDeleteTitle => 'Confirm Delete';

  @override
  String get providerDetailPageConfirmDeleteContent =>
      'This can be undone via Undo. Delete?';

  @override
  String get providerDetailPageModelDeletedSnackbar => 'Model deleted';

  @override
  String get providerDetailPageUndoButton => 'Undo';

  @override
  String get providerDetailPageAddNewModelButton => 'Add Model';

  @override
  String get providerDetailPageFetchModelsButton => 'Fetch';

  @override
  String get providerDetailPageEnableProxyTitle => 'Enable Proxy';

  @override
  String get providerDetailPageHostLabel => 'Host';

  @override
  String get providerDetailPagePortLabel => 'Port';

  @override
  String get providerDetailPageUsernameOptionalLabel => 'Username (optional)';

  @override
  String get providerDetailPagePasswordOptionalLabel => 'Password (optional)';

  @override
  String get providerDetailPageSavedSnackbar => 'Saved';

  @override
  String get providerDetailPageEmbeddingsGroupTitle => 'Embeddings';

  @override
  String get providerDetailPageOtherModelsGroupTitle => 'Other';

  @override
  String get providerDetailPageRemoveGroupTooltip => 'Remove group';

  @override
  String get providerDetailPageAddGroupTooltip => 'Add group';

  @override
  String get providerDetailPageFilterHint => 'Type model name to filter';

  @override
  String get providerDetailPageDeleteText => 'Delete';

  @override
  String get providerDetailPageEditTooltip => 'Edit';

  @override
  String get providerDetailPageTestConnectionTitle => 'Test Connection';

  @override
  String get providerDetailPageSelectModelButton => 'Select Model';

  @override
  String get providerDetailPageChangeButton => 'Change';

  @override
  String get providerDetailPageUseStreamingLabel => 'Use Streaming';

  @override
  String get providerDetailPageTestingMessage => 'Testing…';

  @override
  String get providerDetailPageTestSuccessMessage => 'Success';

  @override
  String get providersPageTitle => 'Providers';

  @override
  String get providersPageImportTooltip => 'Import';

  @override
  String get providersPageAddTooltip => 'Add';

  @override
  String get providersPageSearchHint => 'Search providers or groups';

  @override
  String get providersPageProviderAddedSnackbar => 'Provider added';

  @override
  String get modelCatalogTitle => 'Model catalog';

  @override
  String modelCatalogSourceBundled(String date) {
    return 'Bundled snapshot · $date';
  }

  @override
  String modelCatalogSourceRemote(String date) {
    return 'models.dev · updated $date';
  }

  @override
  String get modelCatalogAutoUpdate => 'Auto-update every 24 hours';

  @override
  String get modelCatalogRefresh => 'Update now';

  @override
  String get modelCatalogUpdated => 'Model catalog updated';

  @override
  String modelCatalogRefreshFailed(String error) {
    return 'Update failed: $error';
  }

  @override
  String modelCatalogProviderCount(int count) {
    return '$count providers';
  }

  @override
  String modelCatalogModelCount(int count) {
    return '$count models';
  }

  @override
  String get providerGroupsGroupLabel => 'Group';

  @override
  String get providerGroupsOther => 'Other';

  @override
  String get providerGroupsOtherUngroupedOption => 'Other (Ungrouped)';

  @override
  String get providerGroupsPickerTitle => 'Select group';

  @override
  String get providerGroupsManageTitle => 'Manage groups';

  @override
  String get providerGroupsManageAction => 'Manage groups';

  @override
  String get providerGroupsCreateNewGroupAction => 'New group…';

  @override
  String get providerGroupsCreateDialogTitle => 'New group';

  @override
  String get providerGroupsNameHint => 'Group name';

  @override
  String get providerGroupsCreateDialogCancel => 'Cancel';

  @override
  String get providerGroupsCreateDialogOk => 'Create';

  @override
  String get providerGroupsCreateFailedToast => 'Failed to create group';

  @override
  String get providerGroupsDeleteConfirmTitle => 'Delete group?';

  @override
  String get providerGroupsDeleteConfirmContent =>
      'Providers in this group will be moved to “Other”.';

  @override
  String get providerGroupsDeleteConfirmCancel => 'Cancel';

  @override
  String get providerGroupsDeleteConfirmOk => 'Delete';

  @override
  String get providerGroupsDeletedToast => 'Group deleted';

  @override
  String get providerGroupsEmptyState => 'No groups yet.';

  @override
  String get providerGroupsExpandToMoveToast =>
      'Please expand the group first.';

  @override
  String get providersPageSiliconFlowName => 'SiliconFlow';

  @override
  String get providersPageAliyunName => 'Aliyun';

  @override
  String get providersPageZhipuName => 'Zhipu AI';

  @override
  String get providersPageByteDanceName => 'ByteDance';

  @override
  String get providersPageEnabledStatus => 'ON';

  @override
  String get providersPageDisabledStatus => 'OFF';

  @override
  String get providersPageModelsCountSuffix => ' models';

  @override
  String get providersPageModelsCountSingleSuffix => ' models';

  @override
  String get addProviderSheetTitle => 'Add Provider';

  @override
  String get addProviderSheetEnabledLabel => 'Enabled';

  @override
  String get addProviderSheetNameLabel => 'Name';

  @override
  String get addProviderSheetApiPathLabel => 'API Path';

  @override
  String get addProviderSheetVertexAiLocationLabel => 'Location';

  @override
  String get addProviderSheetVertexAiProjectIdLabel => 'Project ID';

  @override
  String get addProviderSheetVertexAiServiceAccountJsonLabel =>
      'Service Account JSON (paste or import)';

  @override
  String get addProviderSheetImportJsonButton => 'Import JSON';

  @override
  String get addProviderSheetCancelButton => 'Cancel';

  @override
  String get addProviderSheetAddButton => 'Add';

  @override
  String get importProviderSheetTitle => 'Import Provider';

  @override
  String get importProviderSheetScanQrTooltip => 'Scan QR';

  @override
  String get importProviderSheetFromGalleryTooltip => 'From Gallery';

  @override
  String importProviderSheetImportSuccessMessage(int count) {
    return 'Imported $count provider(s)';
  }

  @override
  String importProviderSheetImportFailedMessage(String error) {
    return 'Import failed: $error';
  }

  @override
  String get importProviderSheetDescription =>
      'Paste share strings (multi-line supported) or ChatBox JSON';

  @override
  String get importProviderSheetInputHint => 'ai-provider:v1:... or JSON';

  @override
  String get importProviderSheetCancelButton => 'Cancel';

  @override
  String get importProviderSheetImportButton => 'Import';

  @override
  String get shareProviderSheetTitle => 'Share Provider';

  @override
  String get shareProviderSheetDescription => 'Copy or share via QR code.';

  @override
  String get shareProviderSheetCopiedMessage => 'Copied';

  @override
  String get shareProviderSheetCopyButton => 'Copy';

  @override
  String get shareProviderSheetShareButton => 'Share';

  @override
  String get desktopProviderContextMenuShare => 'Share';

  @override
  String get desktopProviderShareCopyText => 'Copy code';

  @override
  String get desktopProviderShareCopyQr => 'Copy QR';

  @override
  String get providerDetailPageApiBaseUrlLabel => 'API Base URL';

  @override
  String get providerDetailPageModelsTitle => 'Models';

  @override
  String get providerDetailPageReorderModels => 'Reorder models';

  @override
  String get providerModelsGetButton => 'Get';

  @override
  String get providerDetailPageCapsVision => 'Vision';

  @override
  String get providerDetailPageCapsImage => 'Image';

  @override
  String get providerDetailPageCapsTool => 'Tool';

  @override
  String get providerDetailPageCapsReasoning => 'Reasoning';

  @override
  String get qrScanPageTitle => 'Scan QR';

  @override
  String get qrScanPageInstruction => 'Align the QR code within the frame';

  @override
  String get searchServicesPageBackTooltip => 'Back';

  @override
  String get searchServicesPageTitle => 'Search Services';

  @override
  String get searchServicesPageDone => 'Done';

  @override
  String get searchServicesPageEdit => 'Edit';

  @override
  String get searchServicesPageAddProvider => 'Add Provider';

  @override
  String get searchServicesPageSearchProviders => 'Search Providers';

  @override
  String get searchServicesPageGeneralOptions => 'General Options';

  @override
  String get searchServicesPageAutoTestTitle =>
      'Auto-test connections on launch';

  @override
  String get searchServicesPageWebFetchSection => 'Web page reading';

  @override
  String get searchServicesPageWebFetchModeTitle => 'Read pages with';

  @override
  String get searchServicesPageWebFetchFollow => 'Follow search service';

  @override
  String searchServicesPageWebFetchFollowValue(String name) {
    return 'Follow search · $name';
  }

  @override
  String searchServicesPageWebFetchFollowSubtitle(String name) {
    return 'Currently $name';
  }

  @override
  String get searchServicesPageWebFetchLocal => 'Local';

  @override
  String get searchServicesPageWebFetchLocalSubtitle =>
      'Free. This device requests the page directly.';

  @override
  String get searchServicesPageWebFetchProviderSubtitle =>
      'Uses this service\'s API key and quota';

  @override
  String get searchServicesPageWebFetchOff => 'Off';

  @override
  String get searchServicesPageWebFetchOffSubtitle =>
      'Search only, without reading pages';

  @override
  String get searchServicesPageWebFetchFooter =>
      'With web search on, the model can also read full pages. When the search service can\'t read pages, local reading is used, which can\'t handle pages that need JavaScript or block bots.\n\nIf you use the page reader configured here, disable the built-in @kelivo/fetch in Settings → MCP to avoid overlapping tools. The page reader configured here will still work.';

  @override
  String get searchServicesPageWebFetchSupported => 'Can read web pages';

  @override
  String get searchServicesPageMaxResults => 'Max Results';

  @override
  String get searchServicesPageTimeoutSeconds => 'Timeout (seconds)';

  @override
  String get searchServicesPageAtLeastOneServiceRequired =>
      'At least one search service is required';

  @override
  String get searchServicesPageTestingStatus => 'Testing…';

  @override
  String get searchServicesPageConnectedStatus => 'Connected';

  @override
  String get searchServicesPageFailedStatus => 'Failed';

  @override
  String get searchServicesPageNotTestedStatus => 'Not tested';

  @override
  String get searchServicesPageEditServiceTooltip => 'Edit Service';

  @override
  String get searchServicesPageTestConnectionTooltip => 'Test Connection';

  @override
  String get searchServicesPageDeleteServiceTooltip => 'Delete Service';

  @override
  String get searchServicesPageConfiguredStatus => 'Configured';

  @override
  String get miniMapTitle => 'Minimap';

  @override
  String get miniMapTooltip => 'Minimap';

  @override
  String get miniMapScrollToBottomTooltip => 'Scroll to bottom';

  @override
  String get miniMapSearchHint => 'Search minimap';

  @override
  String miniMapSearchMatchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches',
      one: '1 match',
    );
    return '$_temp0';
  }

  @override
  String get miniMapSearchNoResults => 'No matching messages';

  @override
  String get miniMapSearchFailed => 'Couldn’t search messages';

  @override
  String get conversationFindHint => 'Find';

  @override
  String get conversationFindPrevious => 'Previous match';

  @override
  String get conversationFindNext => 'Next match';

  @override
  String get conversationFindOptions => 'Find options';

  @override
  String conversationFindMatchPosition(int current, int total) {
    return '$current/$total';
  }

  @override
  String get conversationFindCaseSensitive => 'Match case';

  @override
  String get conversationFindWholeWord => 'Whole word';

  @override
  String get conversationFindWholeWordTooltip =>
      'Matches whole words for scripts with word boundaries (e.g. English). Queries that contain Chinese, Japanese, or Korean characters still use substring matching.';

  @override
  String get conversationFindIncludeThinking => 'Include thinking';

  @override
  String get conversationFindOpenTooltip => 'Find in conversation';

  @override
  String get searchServicesPageApiKeyRequiredStatus => 'API Key Required';

  @override
  String get searchServicesPageUrlRequiredStatus => 'URL Required';

  @override
  String get searchServicesAddDialogTitle => 'Add Search Service';

  @override
  String get searchServicesAddDialogServiceType => 'Service Type';

  @override
  String get searchServicesAddDialogBingLocal => 'Local';

  @override
  String get searchServicesAddDialogCancel => 'Cancel';

  @override
  String get searchServicesAddDialogAdd => 'Add';

  @override
  String get searchServicesAddDialogApiKeyRequired => 'API Key is required';

  @override
  String get searchServicesFieldCustomUrlOptional => 'Custom URL (optional)';

  @override
  String get searchServicesDialogApiKey => 'API Key';

  @override
  String get searchServicesDialogApiKeyOptional => 'API Key (optional)';

  @override
  String get searchServicesDialogModel => 'Model';

  @override
  String get searchServicesDialogSystemPrompt => 'System Prompt';

  @override
  String get searchServicesAddDialogInstanceUrl => 'Instance URL';

  @override
  String get searchServicesAddDialogUrlRequired => 'URL is required';

  @override
  String get searchServicesAddDialogEnginesOptional => 'Engines (optional)';

  @override
  String get searchServicesAddDialogLanguageOptional => 'Language (optional)';

  @override
  String get searchServicesAddDialogUsernameOptional => 'Username (optional)';

  @override
  String get searchServicesAddDialogPasswordOptional => 'Password (optional)';

  @override
  String get searchServicesAddDialogRegionOptional =>
      'Region (optional, default: us-en)';

  @override
  String get searchServicesEditDialogEdit => 'Edit';

  @override
  String get searchServicesEditDialogCancel => 'Cancel';

  @override
  String get searchServicesEditDialogSave => 'Save';

  @override
  String get searchServicesEditDialogBingLocalNoConfig =>
      'No configuration required for Bing Local search.';

  @override
  String get searchServicesEditDialogApiKeyRequired => 'API Key is required';

  @override
  String get searchServicesEditDialogInstanceUrl => 'Instance URL';

  @override
  String get searchServicesEditDialogUrlRequired => 'URL is required';

  @override
  String get searchServicesEditDialogEnginesOptional => 'Engines (optional)';

  @override
  String get searchServicesEditDialogLanguageOptional => 'Language (optional)';

  @override
  String get searchServicesEditDialogUsernameOptional => 'Username (optional)';

  @override
  String get searchServicesEditDialogPasswordOptional => 'Password (optional)';

  @override
  String get searchServicesEditDialogRegionOptional =>
      'Region (optional, default: us-en)';

  @override
  String get searchServicesFourGetUrlInvalid =>
      'Enter an HTTP or HTTPS base URL.';

  @override
  String get searchServicesFourGetScraperOptional =>
      'Upstream engine (optional)';

  @override
  String get searchServicesFourGetPassOptional => 'Pass cookie (optional)';

  @override
  String get searchServicesFourGetPassHelp =>
      'If the instance requires a CAPTCHA, complete it and paste the value of the pass cookie.';

  @override
  String get searchServiceEditorProviderTypeTitle => 'Search provider';

  @override
  String get searchServiceEditorConfigurationTitle => 'Configuration';

  @override
  String get searchServiceEditorChangeIcon => 'Change icon';

  @override
  String get searchServiceEditorIconFailed =>
      'Could not use this icon. Choose another image or icon.';

  @override
  String get searchServiceEditorNoConfiguration =>
      'This provider does not require additional configuration.';

  @override
  String get searchServiceEditorMultiKeyTitle => 'Multi-key rotation';

  @override
  String get searchServiceEditorMultiKeyNone => 'Not configured';

  @override
  String get searchApiKeysPageDescription =>
      'Keys rotate in the order listed; the first is the primary key. Usage is not queried to avoid provider rate limiting.';

  @override
  String get searchApiKeysPagePrimaryBadge => 'Primary';

  @override
  String get searchApiKeysPageBatchHint =>
      'Paste one or more keys — one per line or comma-separated';

  @override
  String searchApiKeysPageBatchResult(String added, String skipped) {
    return 'Added $added, skipped $skipped duplicate(s)';
  }

  @override
  String get searchApiKeysPageAdd => 'Add';

  @override
  String get searchApiKeysPageEmpty => 'No keys configured yet.';

  @override
  String searchServiceEditorMultiKeyCount(String count) {
    return '$count keys';
  }

  @override
  String get searchServiceEditorUsageTitle => 'Account usage';

  @override
  String get searchServiceEditorUsageNotQueried =>
      'Usage has not been queried yet.';

  @override
  String get searchServiceEditorUsageQuery => 'Check usage';

  @override
  String get searchServiceEditorUsageQuerying => 'Checking…';

  @override
  String searchServiceEditorUsageRemaining(String remaining) {
    return '$remaining credits remaining';
  }

  @override
  String searchServiceEditorUsageBalance(String balance) {
    return 'Balance: $balance';
  }

  @override
  String searchServiceEditorUsageUsed(String used, String limit) {
    return '$used of $limit credits used';
  }

  @override
  String searchServiceEditorUsageFailed(String message) {
    return 'Could not query usage: $message';
  }

  @override
  String get searchServiceEditorTestTitle => 'Test search';

  @override
  String get searchServiceEditorTestQueryHint => 'Enter a query';

  @override
  String get searchServiceEditorTestRun => 'Run test search';

  @override
  String get searchServiceEditorTestRunning => 'Searching…';

  @override
  String get searchServiceEditorTestNoResults =>
      'The provider returned no results.';

  @override
  String searchServiceEditorTestFailed(String message) {
    return 'Search failed: $message';
  }

  @override
  String get searchServiceEditorTestModeSearch => 'Search';

  @override
  String get searchServiceEditorTestModeFetch => 'Read page';

  @override
  String get searchServiceEditorTestUrlHint => 'Enter a URL';

  @override
  String get searchServiceEditorTestFetchRun => 'Run test fetch';

  @override
  String get searchServiceEditorTestFetchRunning => 'Reading…';

  @override
  String searchServiceEditorTestFetchFailed(String message) {
    return 'Fetch failed: $message';
  }

  @override
  String searchServiceEditorTestFetchStats(String characters, String seconds) {
    return '$characters characters · ${seconds}s';
  }

  @override
  String get searchServiceEditorResultOpenTooltip => 'Open result';

  @override
  String get searchServiceEditorDeleteTooltip => 'Delete search service';

  @override
  String get searchServiceEditorDeleteTitle => 'Delete search service?';

  @override
  String searchServiceEditorDeleteMessage(String provider) {
    return 'Delete $provider? This cannot be undone.';
  }

  @override
  String get searchServiceEditorDeleteConfirm => 'Delete';

  @override
  String get searchServiceEditorDiscardTitle => 'Discard changes?';

  @override
  String get searchServiceEditorDiscardMessage =>
      'Your unsaved search service settings will be lost.';

  @override
  String get searchServiceEditorKeepEditing => 'Keep editing';

  @override
  String get searchServiceEditorDiscard => 'Discard';

  @override
  String get searchSettingsSheetTitle => 'Search Settings';

  @override
  String get searchSettingsSheetBuiltinSearchTitle => 'Built-in Search';

  @override
  String get searchSettingsSheetBuiltinSearchDescription =>
      'Enable model\'s built-in search';

  @override
  String get searchSettingsSheetClaudeDynamicSearchTitle => 'Dynamic filtering';

  @override
  String get searchSettingsSheetClaudeDynamicSearchDescription =>
      'Filter results to save tokens';

  @override
  String get searchSettingsSheetWebSearchTitle => 'Web Search';

  @override
  String get searchSettingsSheetWebSearchDescription =>
      'Enable web search in chat';

  @override
  String get searchSettingsSheetOpenSearchServicesTooltip =>
      'Open search services';

  @override
  String get searchSettingsSheetNoServicesMessage =>
      'No services. Add from Search Services.';

  @override
  String get aboutPageEasterEggMessage =>
      'Thanks for exploring! \n (No egg yet)';

  @override
  String get aboutPageEasterEggButton => 'Nice!';

  @override
  String get aboutPageKelivoSearchUnlocked =>
      'An unnamed door opened a crack. You might find it in Settings.';

  @override
  String get aboutPageKelivoSearchAlreadyUnlocked =>
      'You\'ve already been through this door.';

  @override
  String get aboutPageAppName => 'Kelivo';

  @override
  String get aboutPageAppDescription => 'Open-source AI Assistant';

  @override
  String get aboutPageNoQQGroup => 'No QQ group yet';

  @override
  String get aboutPageVersion => 'Version';

  @override
  String aboutPageVersionDetail(String version, String buildNumber) {
    return '$version / $buildNumber';
  }

  @override
  String get aboutPageSystem => 'System';

  @override
  String get aboutPageLoadingPlaceholder => '...';

  @override
  String get aboutPageUnknownPlaceholder => '-';

  @override
  String get aboutPagePlatformMacos => 'macOS';

  @override
  String get aboutPagePlatformWindows => 'Windows';

  @override
  String get aboutPagePlatformLinux => 'Linux';

  @override
  String get aboutPagePlatformAndroid => 'Android';

  @override
  String get aboutPagePlatformIos => 'iOS';

  @override
  String aboutPagePlatformOther(String os) {
    return 'Other ($os)';
  }

  @override
  String get aboutPageWebsite => 'Website';

  @override
  String get aboutPageGithub => 'GitHub';

  @override
  String get aboutPageLicense => 'License';

  @override
  String get aboutPageJoinQQGroup => 'Join our QQ Group';

  @override
  String get aboutPageQQGroupOne => 'Kelivo Group 1';

  @override
  String get aboutPageQQGroupTwo => 'Kelivo Group 2';

  @override
  String get aboutPageQQGroupThree => 'Kelivo Group 3';

  @override
  String get aboutPageJoinDiscord => 'Join us on Discord';

  @override
  String get displaySettingsPageShowUserAvatarTitle => 'Show User Avatar';

  @override
  String get displaySettingsPageShowUserAvatarSubtitle =>
      'Display user avatar in chat messages';

  @override
  String get displaySettingsPageShowUserNameTimestampTitle =>
      'Show User Name & Timestamp';

  @override
  String get displaySettingsPageShowUserNameTimestampSubtitle =>
      'Show user name and the timestamp below it in chat messages';

  @override
  String get displaySettingsPageShowUserNameTitle => 'Show User Name';

  @override
  String get displaySettingsPageShowUserTimestampTitle => 'Show User Timestamp';

  @override
  String get displaySettingsPageShowUserMessageActionsTitle =>
      'Show User Message Actions';

  @override
  String get displaySettingsPageShowUserMessageActionsSubtitle =>
      'Display copy, resend, and more buttons below your messages';

  @override
  String get displaySettingsPageShowModelNameTimestampTitle =>
      'Show Model Name & Timestamp';

  @override
  String get displaySettingsPageShowModelNameTimestampSubtitle =>
      'Show model name and the timestamp below it in chat messages';

  @override
  String get displaySettingsPageShowModelNameTitle => 'Show Model Name';

  @override
  String get displaySettingsPageShowModelTimestampTitle =>
      'Show Model Timestamp';

  @override
  String get displaySettingsPageShowProviderInChatMessageTitle =>
      'Show Provider After Model Name';

  @override
  String get displaySettingsPageShowProviderInChatMessageSubtitle =>
      'Display provider name after the model ID in chat messages (e.g. model | provider)';

  @override
  String get displaySettingsPageChatModelIconTitle => 'Chat Model Icon';

  @override
  String get displaySettingsPageChatModelIconSubtitle =>
      'Show model icon in chat messages';

  @override
  String get displaySettingsPageShowTokenStatsTitle =>
      'Show Token & Context Stats';

  @override
  String get displaySettingsPageShowTotalTokensTitle =>
      'Show whole-turn totals for multiple requests';

  @override
  String get displaySettingsPageShowTotalTokensSubtitle =>
      'Add up all requests when tools are used. Turn off to show only the last request.';

  @override
  String get displaySettingsPageShowTokenStatsSubtitle =>
      'Show token usage and message count';

  @override
  String get displaySettingsPageShowThinkingCardsTitle => 'Show Thinking Cards';

  @override
  String get displaySettingsPageShowThinkingCardsSubtitle =>
      'When off, thinking-process cards are hidden in chat.';

  @override
  String get displaySettingsShowThinkingTranslation =>
      'Show thinking translation button';

  @override
  String get displaySettingsThinkingTranslationHint =>
      'Show a translate button after each thinking step. Only tapping it sends that step to the translation model.';

  @override
  String get reasoningTranslationStart => 'Translate this thinking step';

  @override
  String get reasoningTranslationCollapse => 'Hide translation';

  @override
  String get reasoningTranslationExpand => 'Show translation';

  @override
  String get reasoningTranslationRetry => 'Translate again';

  @override
  String get displaySettingsPageShowToolCardsTitle => 'Show Tool Cards';

  @override
  String get displaySettingsPageShowToolCardsSubtitle =>
      'When off, tool-use cards are hidden in chat.';

  @override
  String get displaySettingsShowReasoningLevelBadge =>
      'Show reasoning level on the button';

  @override
  String get displaySettingsShowReasoningLevelBadgeSubtitle =>
      'Show the current level next to the reasoning icon in the input bar';

  @override
  String get displaySettingsPageAutoCollapseThinkingTitle =>
      'Auto-collapse Thinking';

  @override
  String get displaySettingsPageAutoCollapseThinkingSubtitle =>
      'Collapse reasoning after finish';

  @override
  String get displaySettingsPageCollapseThinkingStepsTitle =>
      'Collapse Thinking Steps';

  @override
  String get displaySettingsPageCollapseThinkingStepsSubtitle =>
      'Show only the latest steps until expanded';

  @override
  String get displaySettingsPageShowToolResultSummaryTitle =>
      'Show Tool Result Summary';

  @override
  String get displaySettingsPageInsertSuggestionOnlyTitle =>
      'Insert suggestions without sending';

  @override
  String get displaySettingsPageShowToolResultSummarySubtitle =>
      'Display the summary text below tool steps';

  @override
  String get displaySettingsPageHideToolResultImagesTitle =>
      'Hide images in tool results';

  @override
  String get displaySettingsPageRegenerateDeleteTrailingMessagesTitle =>
      'Delete messages below when regenerating';

  @override
  String get displaySettingsPageShowRegenerateConfirmDialogTitle =>
      'Confirm before regenerating';

  @override
  String get displaySettingsPageForkKeepMessageVersionsTitle =>
      'Keep Message Versions When Forking';

  @override
  String get displaySettingsPageEditAssistantKeepThinkingToolCardsTitle =>
      'Keep thinking and tool cards when editing assistant';

  @override
  String get displaySettingsPageEditAssistantKeepThinkingToolCardsSubtitle =>
      'When off, the edited version keeps only the assistant text. Switching back still shows previous thinking and tool cards.';

  @override
  String chainOfThoughtExpandSteps(Object count) {
    return 'Show $count more steps';
  }

  @override
  String get chainOfThoughtCollapse => 'Collapse';

  @override
  String get displaySettingsPageShowChatListDateTitle => 'Show Chat List Dates';

  @override
  String get displaySettingsPageShowChatListDateSubtitle =>
      'Display date group labels in the conversation list';

  @override
  String get displaySettingsPageEnableImageCropperTitle =>
      'Enable Image Cropping';

  @override
  String get displaySettingsPageEnableImageCropperSubtitle =>
      'Crop images after selecting from gallery or camera';

  @override
  String get displaySettingsPageKeepSidebarOpenOnAssistantTapTitle =>
      'Keep the sidebar open after choosing an assistant';

  @override
  String get displaySettingsPageKeepSidebarOpenOnTopicTapTitle =>
      'Keep sidebar open when selecting topic';

  @override
  String get displaySettingsPageKeepAssistantListExpandedOnSidebarCloseTitle =>
      'Don\'t collapse assistant list when closing sidebar';

  @override
  String get displaySettingsPageShowUpdatesSubtitle =>
      'Show app update notifications';

  @override
  String get displaySettingsPageKeepScreenOnDuringGenerationTitle =>
      'Keep Screen On While Generating';

  @override
  String get displaySettingsPageKeepScreenOnDuringGenerationSubtitle =>
      'Prevents the lock screen from interrupting generation. Increases battery use.';

  @override
  String get displaySettingsPageMessageNavButtonsTitle =>
      'Message Navigation Buttons';

  @override
  String get displaySettingsPageMessageNavButtonsSubtitle =>
      'Choose when quick jump buttons appear';

  @override
  String get displaySettingsPageMessageNavButtonsModeAlways => 'Always show';

  @override
  String get displaySettingsPageMessageNavButtonsModeScroll =>
      'Show while scrolling';

  @override
  String get displaySettingsPageMessageNavButtonsModeHover =>
      'Show on mouse hover';

  @override
  String get displaySettingsPageMessageNavButtonsModeScrollAndHover =>
      'Show while scrolling or hovering';

  @override
  String get displaySettingsPageMessageNavButtonsModeNever => 'Never show';

  @override
  String get displaySettingsPageUseNewAssistantAvatarUxTitle =>
      'Show assistant avatar in chat title bar';

  @override
  String get displaySettingsPageHapticsOnSidebarTitle => 'Haptics on Sidebar';

  @override
  String get displaySettingsPageHapticsOnSidebarSubtitle =>
      'Enable haptic feedback when opening/closing sidebar';

  @override
  String get displaySettingsPageHapticsGlobalTitle => 'Global Haptics';

  @override
  String get displaySettingsPageHapticsIosSwitchTitle => 'Haptics on Switch';

  @override
  String get displaySettingsPageHapticsOnListItemTapTitle =>
      'Haptics on List Items';

  @override
  String get displaySettingsPageHapticsOnCardTapTitle => 'Haptics on Cards';

  @override
  String get displaySettingsPageHapticsOnGenerateTitle => 'Haptics on Generate';

  @override
  String get displaySettingsPageHapticsOnGenerateSubtitle =>
      'Enable haptic feedback during generation';

  @override
  String get displaySettingsPageNewChatAfterDeleteTitle =>
      'New chat after deleting topic';

  @override
  String get displaySettingsPageNewChatOnAssistantSwitchTitle =>
      'New chat when switching assistants';

  @override
  String get displaySettingsPageNewChatOnLaunchTitle => 'New Chat on Launch';

  @override
  String get displaySettingsPageEnterToSendTitle => 'Enter Key to Send';

  @override
  String get displaySettingsPageLongPasteAsFileTitle =>
      'Paste long text as file';

  @override
  String get displaySettingsPageLongPasteAsFileThresholdTitle =>
      'Conversion threshold';

  @override
  String get displaySettingsPageLongPasteAsFileThresholdUnit => 'characters';

  @override
  String get textAttachmentReadLimitTitle => 'Text attachment read limit (MiB)';

  @override
  String get textAttachmentReadLimitHint =>
      'Enter a positive whole number. For larger files, only the beginning is sent.';

  @override
  String get displaySettingsPageSendShortcutTitle => 'Send Shortcut';

  @override
  String get displaySettingsPageSendShortcutEnter => 'Enter';

  @override
  String get displaySettingsPageSendShortcutCtrlEnter => 'Ctrl/Cmd + Enter';

  @override
  String get displaySettingsPageAutoSwitchTopicsTitle =>
      'Auto switch to Topics';

  @override
  String get desktopDisplaySettingsFullWidthChatTitle => 'Full-width chat';

  @override
  String get desktopDisplaySettingsFullWidthChatSubtitle =>
      'Expand messages and the input box to fill the chat area.';

  @override
  String get desktopDisplaySettingsTopicPositionTitle => 'Topic position';

  @override
  String get desktopDisplaySettingsTopicPositionLeft => 'Left';

  @override
  String get desktopDisplaySettingsTopicPositionRight => 'Right';

  @override
  String get displaySettingsPageNewChatOnLaunchSubtitle =>
      'Automatically create a new chat on launch';

  @override
  String get displaySettingsPageChatFontSizeTitle => 'Chat Font Size';

  @override
  String get displaySettingsPageCodeFontSizeTitle => 'Code Font Size';

  @override
  String get displaySettingsPageCodeFontSizeFollow => 'Follow chat size';

  @override
  String get displaySettingsPageAutoScrollEnableTitle => 'Auto-follow bottom';

  @override
  String get displaySettingsPageAutoScrollDisabledLabel => 'Off';

  @override
  String get displaySettingsPageChatFontSampleText =>
      'This is a sample chat text';

  @override
  String get displaySettingsPageChatBackgroundMaskTitle =>
      'Chat Background Overlay Opacity';

  @override
  String get displaySettingsPageChatInputBackgroundOpacityTitle =>
      'Input Box Background Opacity';

  @override
  String get displaySettingsPageThemeSettingsTitle => 'Theme Settings';

  @override
  String get displaySettingsPageThemeColorTitle => 'Theme Color';

  @override
  String get desktopSettingsFontsTitle => 'Fonts';

  @override
  String get linuxHideTitleBarTitle => 'Hide system title bar';

  @override
  String get macosDockIconFollowsAppearance =>
      'Match Dock icon to system appearance';

  @override
  String get macosDockIconFollowsAppearanceDescription =>
      'While Kelivo is running, its Dock icon switches between light and dark with macOS.';

  @override
  String get desktopShowWindowPinButton => 'Show window pin button';

  @override
  String get desktopShowWindowPinButtonDescription =>
      'Pinning lasts until you unpin or quit Kelivo, even if you hide the button.';

  @override
  String get desktopPinWindow => 'Keep window on top';

  @override
  String get desktopUnpinWindow => 'Unpin window';

  @override
  String get desktopWindowPinError =>
      'Could not change the window’s always-on-top state.';

  @override
  String get linuxHideTitleBarDescription =>
      'Also hides window buttons. Use your window manager to move, resize, and close the window.';

  @override
  String get linuxHideTitleBarError =>
      'Unable to change the title bar. Please try again.';

  @override
  String get displaySettingsPageTrayTitle => 'System Tray';

  @override
  String get displaySettingsPageTrayShowTrayTitle => 'Show tray icon';

  @override
  String get displaySettingsPageTrayMinimizeOnCloseTitle =>
      'Minimize to tray on close';

  @override
  String get desktopFontAppLabel => 'App Font';

  @override
  String get desktopFontCodeLabel => 'Code Font';

  @override
  String get desktopFontFamilySystemDefault => 'System Default';

  @override
  String get desktopFontFamilyMonospaceDefault => 'Monospace';

  @override
  String get desktopFontFilterHint => 'Filter fonts...';

  @override
  String get displaySettingsPageAppFontTitle => 'App Font';

  @override
  String get displaySettingsPageCodeFontTitle => 'Code Font';

  @override
  String get displaySettingsPageTerminalFontTitle => 'Terminal Font';

  @override
  String get fontPickerChooseLocalFile => 'Choose Local File';

  @override
  String get fontPickerImportFailed =>
      'Couldn’t apply this font. Choose a valid TTF or OTF file.';

  @override
  String get desktopFontLoading => 'Loading fonts…';

  @override
  String get displaySettingsPageFontLocalFileLabel => 'Local file';

  @override
  String get displaySettingsPageFontResetLabel => 'Reset font settings';

  @override
  String get displaySettingsPageOtherSettingsTitle => 'Other Settings';

  @override
  String get themeSettingsPageDynamicColorSection => 'Dynamic Color';

  @override
  String get themeSettingsPageUseDynamicColorTitle => 'System Dynamic Colors';

  @override
  String get themeSettingsPageUseDynamicColorSubtitle =>
      'Match system palette (Android 12+)';

  @override
  String get themeSettingsPageUsePureBackgroundTitle => 'Pure Background';

  @override
  String get themeSettingsPageUsePureBackgroundSubtitle =>
      'Bubbles and accents follow theme.';

  @override
  String get themeAdvancedSettingsPageTitle => 'Theme Advanced';

  @override
  String get themeAdvancedSettingsPageUseLayeredSurfacesTitle =>
      'Layered surfaces (experimental)';

  @override
  String get themeAdvancedSettingsPageUseLayeredSurfacesSubtitle =>
      'Darker page, brighter cards; both keep theme hue. Turn off to restore the previous look.';

  @override
  String get themeAdvancedSettingsPageUseLayeredSheetTilesTitle =>
      'Layered sheet tiles';

  @override
  String get themeAdvancedSettingsPageUseLayeredSheetTilesSubtitle =>
      'By default, tiles match the sheet background.';

  @override
  String get themeSettingsPageColorPalettesSection => 'Color Palettes';

  @override
  String get themeSettingsPageCustomPaletteName => 'Custom';

  @override
  String get themeSettingsPageCustomColorReset => 'Reset';

  @override
  String get themeSettingsPageCustomThemesSection => 'Custom Themes';

  @override
  String get customThemeNewTheme => 'New Theme';

  @override
  String get customThemeEditTheme => 'Edit Theme';

  @override
  String get customThemeImportTheme => 'Import Theme';

  @override
  String get customThemeNameLabel => 'Theme name';

  @override
  String get customThemePrimaryColor => 'Primary';

  @override
  String get customThemeSecondaryColor => 'Secondary';

  @override
  String get customThemeTertiaryColor => 'Tertiary';

  @override
  String get customThemeColorAuto => 'Auto';

  @override
  String get customThemeSave => 'Save';

  @override
  String get customThemeCancel => 'Cancel';

  @override
  String get customThemeDelete => 'Delete';

  @override
  String get customThemeDeleteConfirm => 'Delete this theme?';

  @override
  String get customThemeCopied => 'Theme JSON copied to clipboard';

  @override
  String get customThemeCopyAction => 'Copy';

  @override
  String get customThemeImportHint => 'Paste the theme JSON here';

  @override
  String get customThemeImportInvalid => 'Invalid theme JSON';

  @override
  String get customThemeHexLabel => 'Hex';

  @override
  String get ttsServicesPageBackButton => 'Back';

  @override
  String get ttsServicesPageTitle => 'Voice Services';

  @override
  String get ttsServicesSectionTitle => 'Text-to-Speech';

  @override
  String get ttsServicesPageSettingsTooltip => 'TTS settings';

  @override
  String get ttsServicesPageAddTooltip => 'Add';

  @override
  String get asrServicesSectionTitle => 'Speech Recognition';

  @override
  String get asrServicesSectionDescription =>
      'Turn speech into text with an on-device, system, or cloud service.';

  @override
  String get asrServicesAddTooltip => 'Add speech recognition service';

  @override
  String get asrServicesEmptyTitle => 'No speech recognition service';

  @override
  String get asrServicesEmptySubtitle =>
      'Add one to show the microphone in the chat input.';

  @override
  String get asrServicesOnDeviceGroup => 'On-device';

  @override
  String get asrServicesCloudGroup => 'Cloud';

  @override
  String get asrServicesSystemTitle => 'System';

  @override
  String get asrServicesSystemSubtitle =>
      'Uses the device\'s built-in recognizer';

  @override
  String get asrServicesLocalTitle => 'Offline Model';

  @override
  String get asrServicesLocalSubtitle =>
      'Runs offline on this device after download';

  @override
  String get asrServicesOpenAiTitle => 'OpenAI Realtime';

  @override
  String get asrServicesOpenAiSubtitle => 'Low-latency streaming transcription';

  @override
  String get asrServicesDeepSeekSubtitle =>
      'Transcribes recordings and detects the language automatically';

  @override
  String get asrServicesGroqSubtitle => 'Whisper segmented transcription';

  @override
  String get asrServicesMistralSubtitle => 'Voxtral segmented transcription';

  @override
  String get asrServicesElevenLabsSubtitle => 'Scribe segmented transcription';

  @override
  String get asrServicesDashScopeTitle => 'DashScope';

  @override
  String get asrServicesDashScopeSubtitle => 'Qwen real-time transcription';

  @override
  String get asrServicesVolcengineTitle => 'Volcengine';

  @override
  String get asrServicesVolcengineSubtitle => 'Doubao streaming transcription';

  @override
  String get asrServicesMimoTitle => 'MiMo';

  @override
  String get asrServicesMimoSubtitle => 'Segmented cloud transcription';

  @override
  String get asrServicesStepTitle => 'Step';

  @override
  String get asrServicesStepSubtitle => 'Step Audio segmented transcription';

  @override
  String get asrServicesAddTitle => 'Add Speech Recognition';

  @override
  String get asrServicesEditTitle => 'Edit Speech Recognition';

  @override
  String get asrServicesSelectedLabel => 'Selected';

  @override
  String get asrServicesUnavailableLabel => 'Unavailable';

  @override
  String get asrServicesEditAction => 'Edit';

  @override
  String get asrServicesDeleteAction => 'Delete';

  @override
  String get asrServicesCancelAction => 'Cancel';

  @override
  String get asrServicesAddAction => 'Add';

  @override
  String get asrServicesSaveAction => 'Save';

  @override
  String get asrServicesNameLabel => 'Name';

  @override
  String get asrServicesApiKeyLabel => 'API Key';

  @override
  String get asrServicesEndpointLabel => 'Endpoint';

  @override
  String get asrServicesRecognitionModeLabel => 'Recognition mode';

  @override
  String get asrServicesRealtimeMode => 'Real-time';

  @override
  String get asrServicesRecordedMode => 'Recorded audio';

  @override
  String get asrServicesQwenAudioSubtitle =>
      'Real-time or recorded audio transcription';

  @override
  String get asrServicesQwenTokenPlanHint =>
      'For Token Plan, choose Recorded audio, enter token-plan as the Workspace ID, and select the region for your key.';

  @override
  String get asrServicesWorkspaceIdHint => 'e.g. token-plan';

  @override
  String get asrServicesEndpointOverrideLabel => 'Custom endpoint (optional)';

  @override
  String get asrServicesWorkspaceIdInvalid =>
      'Enter a workspace ID, not a URL.';

  @override
  String get asrServicesWebSocketEndpointInvalid =>
      'Enter a complete ws:// or wss:// endpoint without credentials or a fragment.';

  @override
  String get asrServicesHttpEndpointInvalid =>
      'Enter a complete http:// or https:// endpoint without credentials or a fragment.';

  @override
  String get asrServicesModelLabel => 'Model';

  @override
  String get asrServicesResourceIdLabel => 'Resource ID';

  @override
  String get asrServicesLanguageLabel => 'Language';

  @override
  String get asrServicesAutomaticLabel => 'Automatic';

  @override
  String get asrServicesApiKeyRequired =>
      'Enter an API key to use this service.';

  @override
  String get asrServicesChooseModelTitle => 'Model';

  @override
  String get asrServicesModelDownloadAction => 'Download';

  @override
  String get asrServicesModelUseAction => 'Use model';

  @override
  String get asrServicesModelDeleteAction => 'Remove download';

  @override
  String get asrServicesModelDownloadedLabel => 'Downloaded';

  @override
  String get asrServicesModelDownloadingLabel => 'Downloading…';

  @override
  String get asrServicesModelNotDownloadedLabel => 'Not downloaded';

  @override
  String asrServicesDownloadFailed(String error) {
    return 'Model download failed: $error';
  }

  @override
  String get asrServicesSystemChecking => 'Checking…';

  @override
  String get asrServicesSystemAvailable => 'Available';

  @override
  String get asrServicesSystemCheckFailed =>
      'System speech recognition is unavailable on this device.';

  @override
  String get asrServicesMicrophonePermissionDenied =>
      'Microphone permission was not granted.';

  @override
  String get asrServicesNoSpeechDetected => 'No speech was detected.';

  @override
  String asrServicesRecognitionFailed(String error) {
    return 'Speech recognition failed: $error';
  }

  @override
  String get ttsServicesPageAddNotImplemented =>
      'Add TTS service not implemented';

  @override
  String get ttsServicesPageSystemTtsTitle => 'System TTS';

  @override
  String get ttsServicesPageSystemTtsAvailableSubtitle =>
      'Use system built-in TTS';

  @override
  String ttsServicesPageSystemTtsUnavailableSubtitle(String error) {
    return 'Unavailable: $error';
  }

  @override
  String get ttsServicesPageSystemTtsUnavailableNotInitialized =>
      'not initialized';

  @override
  String get ttsServicesPageTestSpeechText => 'Hello, this is a test speech.';

  @override
  String get ttsServicesPageConfigureTooltip => 'Configure';

  @override
  String get ttsServicesPageTestVoiceTooltip => 'Test voice';

  @override
  String get ttsServicesPageStopTooltip => 'Stop';

  @override
  String get ttsServicesPageDeleteTooltip => 'Delete';

  @override
  String get ttsServicesPageSystemTtsSettingsTitle => 'System TTS Settings';

  @override
  String get ttsServicesPageEngineLabel => 'Engine';

  @override
  String get ttsServicesPageAutoLabel => 'Auto';

  @override
  String get ttsServicesPageLanguageLabel => 'Language';

  @override
  String get ttsServicesPageSpeechRateLabel => 'Speech rate';

  @override
  String get ttsServicesPagePitchLabel => 'Pitch';

  @override
  String get ttsServicesPageSettingsSavedMessage => 'Settings saved.';

  @override
  String get ttsServicesPageDoneButton => 'Done';

  @override
  String get ttsServicesPageNetworkSectionTitle => 'Network TTS';

  @override
  String get ttsServicesPageNoNetworkServices => 'No TTS services.';

  @override
  String get ttsServicesDialogAddTitle => 'Add TTS Service';

  @override
  String get ttsServicesDialogEditTitle => 'Edit TTS Service';

  @override
  String get ttsServicesDialogProviderType => 'Provider';

  @override
  String get ttsServicesDialogCancelButton => 'Cancel';

  @override
  String get ttsServicesDialogAddButton => 'Add';

  @override
  String get ttsServicesDialogSaveButton => 'Save';

  @override
  String get ttsServicesFieldNameLabel => 'Name';

  @override
  String get ttsServicesFieldApiKeyLabel => 'API Key';

  @override
  String get ttsServicesFieldBaseUrlLabel => 'API Base URL';

  @override
  String get ttsServicesFieldModelLabel => 'Model';

  @override
  String get ttsServicesFieldVoiceLabel => 'Voice';

  @override
  String ttsServicesDeepSeekVoice(String voiceId) {
    String _temp0 = intl.Intl.selectLogic(voiceId, {
      'stella': 'Stella (female)',
      'tide': 'Tide (male)',
      'other': '$voiceId',
    });
    return '$_temp0';
  }

  @override
  String get ttsServicesVolcengineApiKeyLabel => 'Doubao Speech API Key';

  @override
  String get ttsServicesVolcengineApiKeyHint => 'X-Api-Key only';

  @override
  String ttsServicesVolcengineVoice(String voice) {
    String _temp0 = intl.Intl.selectLogic(voice, {
      'tuanzi': 'Tuanzi',
      'xiaotian': 'Xiaotian',
      'yunzhou': 'Yunzhou',
      'marcus': 'Marcus',
      'vivi': 'Vivi',
      'xiaohe': 'Xiaohe',
      'other': 'Custom',
    });
    return '$_temp0';
  }

  @override
  String get ttsServicesBaseUrlInvalid =>
      'Enter an HTTP or HTTPS base URL without credentials or a fragment.';

  @override
  String get ttsServicesVoiceIdInvalid =>
      'Enter a valid voice ID for the selected model.';

  @override
  String get ttsServicesFieldVoiceIdLabel => 'Voice ID';

  @override
  String get ttsServicesFieldEmotionLabel => 'Emotion';

  @override
  String get ttsServicesFieldSpeedLabel => 'Speed';

  @override
  String get ttsServicesFieldLanguageTypeLabel => 'Language type';

  @override
  String get ttsServicesFieldLanguageLabel => 'Language';

  @override
  String get ttsServicesFieldWorkspaceIdLabel => 'Workspace ID';

  @override
  String get ttsServicesFieldRegionLabel => 'Region';

  @override
  String get ttsServicesFieldFormatLabel => 'Audio format';

  @override
  String get ttsServicesFieldOutputFormatLabel => 'Output format';

  @override
  String get ttsServicesFieldSampleRateLabel => 'Sample rate';

  @override
  String get ttsServicesFieldVolumeLabel => 'Volume';

  @override
  String get ttsServicesFieldPitchLabel => 'Pitch';

  @override
  String get ttsServicesFieldLanguageBoostLabel => 'Language boost';

  @override
  String get ttsServicesFieldBitrateLabel => 'Bitrate';

  @override
  String get ttsServicesFieldChannelLabel => 'Channels';

  @override
  String get ttsServicesFieldSubtitlesLabel => 'Generate subtitles';

  @override
  String get ttsServicesFieldPronunciationDictionaryLabel =>
      'Pronunciation dictionary (one entry per line)';

  @override
  String get ttsServicesFieldInstructionLabel => 'Style / voice description';

  @override
  String get ttsServicesFieldStreamingLabel => 'Streaming';

  @override
  String get ttsServicesFieldOptimizeTextPreviewLabel =>
      'Optimize text preview';

  @override
  String get ttsServicesFieldReferenceAudioLabel =>
      'Reference audio (WAV/MP3 data URI)';

  @override
  String get ttsServicesFieldChooseReferenceAudioButton =>
      'Choose reference audio';

  @override
  String get ttsServicesFieldTemperatureLabel => 'Temperature';

  @override
  String get ttsServicesFieldTopPLabel => 'Top P';

  @override
  String get ttsServicesFieldLatencyLabel => 'Latency';

  @override
  String get ttsServicesEmotionAutoLabel => 'Auto match';

  @override
  String get ttsServicesValidationApiKeyRequired => 'API Key is required';

  @override
  String get ttsServicesValidationReferenceIdRequired =>
      'Voice/reference ID is required';

  @override
  String get ttsServicesValidationInstructionRequired =>
      'A voice description is required';

  @override
  String ttsServicesValidationSampleRate(String format, String rates) {
    return '$format requires $rates Hz.';
  }

  @override
  String get ttsServicesViewDetailsButton => 'View details';

  @override
  String get ttsServicesDialogErrorTitle => 'Error Details';

  @override
  String get ttsServicesCloseButton => 'Close';

  @override
  String get ttsSettingsPageTitle => 'TTS Settings';

  @override
  String get ttsSettingsPlaybackSection => 'Playback';

  @override
  String get ttsSettingsAutoPlayTitle => 'Auto-play Assistant Replies';

  @override
  String get ttsSettingsAutoPlayDescription =>
      'Start TTS automatically after an assistant reply finishes.';

  @override
  String get ttsSettingsCacheReplayTitle => 'Reuse Audio for Replay';

  @override
  String get ttsSettingsCacheReplayDescription =>
      'Replay generated network audio without requesting the TTS service again.';

  @override
  String get ttsSettingsRegenerateSpeechTitle => 'Show “Regenerate Speech”';

  @override
  String get ttsSettingsRegenerateSpeechDescription =>
      'Add this action to the menu on assistant replies. Regenerating speech requests new audio from the TTS service and may incur charges.';

  @override
  String get ttsSettingsTextSelectionSection => 'Text Selection';

  @override
  String get ttsSettingsTextSelectionFallbackDescription =>
      'If no matching text is found, the full reply is played.';

  @override
  String get ttsSettingsTextSelectionFullTextTitle => 'Full text';

  @override
  String get ttsSettingsTextSelectionFullTextDescription =>
      'Play the complete assistant reply.';

  @override
  String get ttsSettingsTextSelectionQuotedOnlyTitle => 'Quoted text only';

  @override
  String get ttsSettingsTextSelectionQuotedOnlyDescription =>
      'Play text inside “”, ‘’, \"\", \'\', 「」, or 『』.';

  @override
  String get ttsSettingsTextSelectionOutsideParenthesesTitle =>
      'Outside parentheses';

  @override
  String get ttsSettingsTextSelectionOutsideParenthesesDescription =>
      'Skip text inside () and （）.';

  @override
  String get ttsSettingsTextSelectionItalicOnlyTitle => 'Italic text only';

  @override
  String get ttsSettingsTextSelectionItalicOnlyDescription =>
      'Play Markdown or HTML italic text.';

  @override
  String get ttsSettingsTextSelectionNonItalicTitle => 'Non-italic text only';

  @override
  String get ttsSettingsTextSelectionNonItalicDescription =>
      'Skip Markdown or HTML italic text.';

  @override
  String get ttsFloatingPlayerLabel => 'TTS player';

  @override
  String get ttsFloatingPauseTooltip => 'Pause';

  @override
  String get ttsFloatingResumeTooltip => 'Resume';

  @override
  String get ttsFloatingReplayTooltip => 'Replay';

  @override
  String get ttsFloatingInterrupted =>
      'Read-aloud stopped. Tap Retry to continue from this section.';

  @override
  String get ttsFloatingRewind15Tooltip => 'Back 15 seconds';

  @override
  String get ttsFloatingForward15Tooltip => 'Forward 15 seconds';

  @override
  String get ttsFloatingSpeedTooltip => 'Playback speed';

  @override
  String get ttsFloatingCloseTooltip => 'Close player';

  @override
  String get ttsFloatingExpandTooltip => 'Expand playback controls';

  @override
  String get ttsFloatingCollapseTooltip => 'Collapse playback controls';

  @override
  String get ttsFloatingSaveTooltip => 'Save audio';

  @override
  String get ttsSaveDialogTitle => 'Save TTS audio';

  @override
  String get ttsSaveSuccess => 'Audio saved successfully.';

  @override
  String get ttsSaveNothing => 'No audio is available to save.';

  @override
  String ttsSaveFailed(String message) {
    return 'Failed to save audio: $message';
  }

  @override
  String imageViewerPageShareFailedOpenFile(String message) {
    return 'Unable to share, tried to open file: $message';
  }

  @override
  String imageViewerPageShareFailed(String error) {
    return 'Share failed: $error';
  }

  @override
  String get imageViewerPageShareButton => 'Share Image';

  @override
  String get imageViewerPageCloseButton => 'Close preview';

  @override
  String get imageViewerPageSaveButton => 'Save Image';

  @override
  String get imageViewerPageCopyButton => 'Copy Image';

  @override
  String get imageViewerPagePreviousButton => 'Previous Image';

  @override
  String get imageViewerPageNextButton => 'Next Image';

  @override
  String imageViewerPageCounter(int index, int total) {
    return '$index/$total';
  }

  @override
  String imageViewerPageImageLabel(int index, int total) {
    return 'Image $index of $total';
  }

  @override
  String get imageViewerPageImageLoadFailed => 'Unable to load image';

  @override
  String get imageViewerPageSaveSuccess => 'Saved to gallery';

  @override
  String imageViewerPageSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get settingsShare => 'Kelivo - Open Source AI Assistant';

  @override
  String get searchProviderBingLocalDescription =>
      'Uses web scraping to fetch Bing results. No API key required; may be unstable.';

  @override
  String get searchProviderDuckDuckGoDescription =>
      'Privacy-focused DuckDuckGo search via DDGS. No API key required; supports region selection.';

  @override
  String get searchProviderBraveDescription =>
      'Independent search engine by Brave. Privacy-focused with no tracking or profiling.';

  @override
  String get searchProviderExaDescription =>
      'Neural search with semantic understanding. Great for research and finding specific content.';

  @override
  String get searchProviderExaMcpDescription =>
      'Exa search via MCP. An API key is optional for limited free usage.';

  @override
  String get searchProviderLinkUpDescription =>
      'Search API with sourced answers. Provides both results and AI-generated summaries.';

  @override
  String get searchProviderMetasoDescription =>
      'Chinese search by Metaso. Optimized for Chinese content with AI capabilities.';

  @override
  String get searchProviderSearXNGDescription =>
      'Privacy-respecting metasearch engine. Self-hosted instance required; no tracking.';

  @override
  String get searchProviderFourGetDescription =>
      'Web search through a public or self-hosted 4get instance with the API enabled.';

  @override
  String get searchProviderTavilyDescription =>
      'AI search API optimized for LLMs. Provides high-quality, relevant results.';

  @override
  String get searchProviderZhipuDescription =>
      'Chinese AI search by Zhipu AI. Optimized for Chinese content and queries.';

  @override
  String get searchProviderOllamaDescription =>
      'Ollama web search API. Augments models with up-to-date information.';

  @override
  String get searchProviderDeepSeekDescription =>
      'DeepSeek official web search and page fetch APIs. Uses a DeepSeek API key.';

  @override
  String get searchProviderJinaDescription =>
      'AI search foundation with embeddings, rerankers, web reader, deepsearch, and small language models. Multilingual and multimodal.';

  @override
  String get searchServiceNameBingLocal => 'Bing (Local)';

  @override
  String get searchServiceNameDuckDuckGo => 'DuckDuckGo';

  @override
  String get searchServiceNameTavily => 'Tavily';

  @override
  String get searchServiceNameExa => 'Exa';

  @override
  String get searchServiceNameExaMcp => 'Exa MCP';

  @override
  String get searchServiceNameZhipu => 'Zhipu AI';

  @override
  String get searchServiceNameSearXNG => 'SearXNG';

  @override
  String get searchServiceNameFourGet => '4get';

  @override
  String get searchServiceNameLinkUp => 'LinkUp';

  @override
  String get searchServiceNameBrave => 'Brave Search';

  @override
  String get searchServiceNameMetaso => 'Metaso';

  @override
  String get searchServiceNameOllama => 'Ollama';

  @override
  String get searchServiceNameDeepSeek => 'DeepSeek';

  @override
  String get searchServiceNameJina => 'Jina';

  @override
  String get searchServiceNamePerplexity => 'Perplexity';

  @override
  String get searchProviderPerplexityDescription =>
      'Perplexity Search API. Ranked web results with region and domain filters.';

  @override
  String get searchServiceNameBocha => 'Bocha';

  @override
  String get searchProviderBochaDescription =>
      'Bocha web search API. Accurate web results with optional summaries.';

  @override
  String get searchServiceNameDoubao => 'Doubao';

  @override
  String get searchProviderDoubaoDescription =>
      'Doubao web search API by Volcano Engine.';

  @override
  String get searchServiceNameSerper => 'Serper';

  @override
  String get searchProviderSerperDescription =>
      'Serper Google Search API. Fast web results with optional country, language, time, and page filters.';

  @override
  String get searchServiceNameQuerit => 'Querit';

  @override
  String get searchProviderQueritDescription =>
      'Querit Search API for LLM applications. Returns real-time web results with site, time, country, and language filters.';

  @override
  String get searchServiceNameGrok => 'Grok';

  @override
  String get searchProviderGrokDescription =>
      'Grok search via xAI Responses API. Uses web and X search tools and returns cited sources.';

  @override
  String get searchServiceNameStepFun => 'StepFun';

  @override
  String get searchProviderStepFunDescription =>
      'StepFun web search via POST /v1/search.';

  @override
  String get searchServiceNameFirecrawl => 'Firecrawl';

  @override
  String get searchProviderFirecrawlDescription =>
      'Firecrawl Search API v2. API key is optional. Scrape is not supported here.';

  @override
  String get searchServiceNameTinyFish => 'TinyFish';

  @override
  String get searchProviderTinyFishDescription =>
      'TinyFish Search API with region/language filters. Requires an API key. Fetch/Scrape is not supported here.';

  @override
  String get searchServiceNameAnySearch => 'AnySearch';

  @override
  String get searchProviderAnySearchDescription =>
      'Unified search for AI agents with automatic routing across web and specialist data sources. API key is optional.';

  @override
  String get searchServiceNameKagi => 'Kagi';

  @override
  String get searchProviderKagiDescription =>
      'Kagi Search API. Returns premium web search results from Kagi.';

  @override
  String get searchServiceNameKimi => 'Kimi';

  @override
  String get searchProviderKimiDescription =>
      'Kimi Search API. Pro returns relevant web content excerpts; Basic returns titles, links, and snippets.';

  @override
  String get searchServiceNameParallel => 'Parallel';

  @override
  String get searchProviderParallelDescription =>
      'Parallel Search API. Returns LLM-optimized web excerpts with turbo, fast, basic, and advanced modes.';

  @override
  String get searchServicesDialogSearchMode => 'Search mode';

  @override
  String get searchServiceNameYou => 'You.com';

  @override
  String get searchProviderYouDescription =>
      'You.com Search API. Returns web and news results with highlights or snippets.';

  @override
  String get searchServiceNameKeenable => 'Keenable';

  @override
  String get searchProviderKeenableDescription =>
      'Keenable Search. An API key is optional; without one, requests use the public endpoint.';

  @override
  String get searchServicesDialogContentMode => 'Content mode';

  @override
  String get searchServicesDialogHighlights => 'Highlights';

  @override
  String get searchServicesDialogSnippets => 'Snippets';

  @override
  String get searchServicesDialogWebSearch => 'Web Search';

  @override
  String get searchServicesDialogLlmContext => 'LLM Context';

  @override
  String get searchServicesDialogMaximumTokens => 'Maximum tokens';

  @override
  String get searchServicesDialogMaximumTokensInvalid =>
      'Maximum tokens must be between 1024 and 32768.';

  @override
  String get searchServiceNameKelivo => 'Kelivo';

  @override
  String get searchServicesDialogCountryOptional => 'Country/region (optional)';

  @override
  String get searchServicesDialogLanguageOptional => 'Language (optional)';

  @override
  String get searchServicesDialogTimeFilterOptional => 'Time filter (optional)';

  @override
  String get searchServicesDialogPageOptional => 'Page (optional)';

  @override
  String get searchServicesDialogPageInvalid =>
      'Page must be a positive integer.';

  @override
  String get searchServicesDialogSitesIncludeOptional =>
      'Include sites (optional)';

  @override
  String get searchServicesDialogSitesExcludeOptional =>
      'Exclude sites (optional)';

  @override
  String get searchServicesDialogTimeRangeOptional => 'Time range (optional)';

  @override
  String get searchServicesDialogCountriesOptional => 'Countries (optional)';

  @override
  String get searchServicesDialogLanguagesOptional => 'Languages (optional)';

  @override
  String get searchServicesDialogSitesHint => 'example.com, docs.example.com';

  @override
  String get searchServicesDialogTimeRangeHint => 'd7';

  @override
  String get searchServicesDialogCountriesHint => 'united states, japan';

  @override
  String get searchServicesDialogLanguagesHint => 'english, japanese';

  @override
  String get generationInterrupted => 'Generation interrupted';

  @override
  String get titleForLocale => 'New Chat';

  @override
  String get temporaryChatTitle => 'Temporary Chat';

  @override
  String get temporaryChatEmptyMessage =>
      'Temporary chats do not appear in history and will be deleted completely after you leave.';

  @override
  String get temporaryChatToggleTooltip => 'Toggle temporary chat';

  @override
  String get quickPhraseBackTooltip => 'Back';

  @override
  String get quickPhraseGlobalTitle => 'Quick Phrase';

  @override
  String get quickPhraseAssistantTitle => 'Assistant Quick Phrase';

  @override
  String get quickPhraseAddTooltip => 'Add Quick Phrase';

  @override
  String get quickPhraseEmptyMessage => 'No quick phrases yet';

  @override
  String get quickPhraseAddTitle => 'Add Quick Phrase';

  @override
  String get quickPhraseEditTitle => 'Edit Quick Phrase';

  @override
  String get quickPhraseTitleLabel => 'Title';

  @override
  String get quickPhraseContentLabel => 'Content';

  @override
  String get quickPhraseCancelButton => 'Cancel';

  @override
  String get quickPhraseSaveButton => 'Save';

  @override
  String get instructionInjectionTitle => 'Instruction Injection';

  @override
  String get instructionInjectionBackTooltip => 'Back';

  @override
  String get instructionInjectionAddTooltip => 'Add Instruction';

  @override
  String get instructionInjectionImportTooltip => 'Import from files';

  @override
  String get instructionInjectionEmptyMessage =>
      'No instruction injection cards yet';

  @override
  String get instructionInjectionDefaultTitle => 'Learning Mode';

  @override
  String get instructionInjectionAddTitle => 'Add Instruction Injection';

  @override
  String get instructionInjectionEditTitle => 'Edit Instruction Injection';

  @override
  String get instructionInjectionNameLabel => 'Name';

  @override
  String get instructionInjectionPromptLabel => 'Prompt';

  @override
  String get instructionInjectionUngroupedGroup => 'Ungrouped';

  @override
  String get instructionInjectionGroupLabel => 'Group';

  @override
  String get instructionInjectionGroupHint => 'Optional';

  @override
  String instructionInjectionImportSuccess(int count) {
    return 'Imported $count instruction(s)';
  }

  @override
  String get instructionInjectionSheetSubtitle =>
      'Choose a prompt to apply before chatting';

  @override
  String get mcpJsonEditButtonTooltip => 'Edit JSON';

  @override
  String get mcpJsonEditTitle => 'Edit JSON';

  @override
  String get mcpJsonEditParseFailed => 'JSON parse failed';

  @override
  String get mcpJsonEditSavedApplied => 'Saved and applied';

  @override
  String get mcpTimeoutSettingsTooltip => 'Set tool call timeout';

  @override
  String get mcpTimeoutDialogTitle => 'Tool call timeout';

  @override
  String get mcpTimeoutSecondsLabel => 'Tool call timeout (seconds)';

  @override
  String get mcpTimeoutInvalid => 'Enter a positive number of seconds';

  @override
  String get quickPhraseEditButton => 'Edit';

  @override
  String get quickPhraseDeleteButton => 'Delete';

  @override
  String get quickPhraseMenuTitle => 'Quick Phrase';

  @override
  String get chatInputBarQuickPhraseTooltip => 'Quick Phrase';

  @override
  String get assistantEditQuickPhraseDescription =>
      'Manage quick phrases for this assistant. Click the button below to add phrases.';

  @override
  String get assistantEditManageQuickPhraseButton => 'Manage Quick Phrases';

  @override
  String get assistantEditPageMemoryTab => 'Memory';

  @override
  String get assistantEditLocalToolTimeInfoTitle => 'Time Info';

  @override
  String get assistantEditLocalToolTimeInfoSubtitle =>
      'Read the device date, weekday, time, timezone, UTC offset, and timestamp.';

  @override
  String get assistantEditLocalToolClipboardTitle => 'Clipboard';

  @override
  String get assistantEditLocalToolClipboardSubtitle =>
      'Read or write plain text from the device clipboard when explicitly needed.';

  @override
  String get assistantEditLocalToolTextToSpeechTitle => 'Text to Speech';

  @override
  String get assistantEditLocalToolTextToSpeechSubtitle =>
      'Let the assistant read text aloud with the configured TTS playback.';

  @override
  String get assistantEditLocalToolAskUserTitle => 'Ask User';

  @override
  String get assistantEditLocalToolAskUserSubtitle =>
      'Let the assistant ask short questions and continue after you answer.';

  @override
  String get assistantEditLocalToolCalculateTitle => 'Calculator';

  @override
  String get assistantEditLocalToolCalculateSubtitle =>
      'Evaluate mathematical expressions, supports + - * / power sqrt sin cos etc.';

  @override
  String get assistantEditLocalToolScreenTimeTitle => 'Screen Time';

  @override
  String get assistantEditLocalToolScreenTimeSubtitle =>
      'Query app screen usage on this device, requires the Usage access permission.';

  @override
  String get chatMessageWidgetScreenTimeTotal => 'Total screen time';

  @override
  String get chatMessageWidgetScreenTimePermissionRequired =>
      'Usage access permission is not granted. Please enable it in system settings and try again.';

  @override
  String get assistantEditLocalToolCalendarQueryTitle => 'Query Calendar';

  @override
  String get assistantEditLocalToolCalendarQuerySubtitle =>
      'Read calendar events on this device, requires the calendar permission.';

  @override
  String get assistantEditLocalToolCalendarCreateTitle => 'Create Event';

  @override
  String get assistantEditLocalToolCalendarCreateSubtitle =>
      'Create calendar events on this device with your confirmation, requires the calendar permission.';

  @override
  String get assistantEditLocalToolCalendarUpdateTitle => 'Edit Event';

  @override
  String get assistantEditLocalToolCalendarUpdateSubtitle =>
      'Edit one-time events with calendar access. Full Access allows automatic edits.';

  @override
  String get assistantEditLocalToolCalendarDeleteTitle => 'Delete Event';

  @override
  String get assistantEditLocalToolCalendarDeleteSubtitle =>
      'Delete one-time events with calendar access. You must confirm each deletion.';

  @override
  String get calendarApprovalTitle => 'Title';

  @override
  String get calendarApprovalDescription => 'Notes';

  @override
  String get calendarApprovalLocation => 'Location';

  @override
  String get calendarApprovalStart => 'Start';

  @override
  String get calendarApprovalEnd => 'End';

  @override
  String get calendarApprovalAllDay => 'All day';

  @override
  String get calendarApprovalTimed => 'Timed';

  @override
  String get calendarApprovalReminders => 'Reminders (minutes before start)';

  @override
  String get calendarApprovalEndExclusive => 'End date excluded';

  @override
  String get assistantEditLocalToolLocationTitle => 'Current Location';

  @override
  String get assistantEditLocalToolLocationSubtitle =>
      'Read a one-shot location from this device, requires the location permission.';

  @override
  String get assistantEditLocalToolWeatherTitle => 'Weather';

  @override
  String get assistantEditLocalToolWeatherSubtitle =>
      'Get Apple Weather for the current or a specified location. WeatherKit attribution is shown in the result.';

  @override
  String get assistantEditLocalToolHealthTitle => 'Health Summary';

  @override
  String get assistantEditLocalToolHealthSubtitle =>
      'Read a privacy-preserving activity summary from Apple Health, requires Health access.';

  @override
  String assistantEditLocalToolHealthSelectedCount(int selected, int total) {
    return '$selected/$total selected';
  }

  @override
  String get healthDataSettingsTitle => 'Health Data';

  @override
  String get healthDataSettingsDescription =>
      'HealthKit signals available to the current assistant in daily conversation. Switches control what Kelivo may try to read; iOS still manages actual Health access.';

  @override
  String healthDataSettingsBadge(int selected, int total) {
    return '$selected/$total on';
  }

  @override
  String get healthDataSettingsIosReadTitle => 'iOS Health Read';

  @override
  String get healthDataSettingsIosReadSubtitle =>
      'Device available, read range managed by iOS';

  @override
  String get healthDataSettingsOpenSystemSettings => 'Open system settings';

  @override
  String get healthDataSettingsEnableAll => 'Enable all';

  @override
  String get healthDataSettingsDisableAll => 'Disable all';

  @override
  String get healthDataSettingsCategoryActivity => 'Activity';

  @override
  String get healthDataSettingsCategoryRest => 'Rest';

  @override
  String get healthDataSettingsCategoryHeart => 'Heart';

  @override
  String get healthDataSettingsCategoryBody => 'Body';

  @override
  String get healthDataSettingsTypeStepsTitle => 'Steps';

  @override
  String get healthDataSettingsTypeStepsSubtitle => 'Walking steps summary';

  @override
  String get healthDataSettingsTypeDaylightTitle => 'Sunlight';

  @override
  String get healthDataSettingsTypeDaylightSubtitle => 'Outdoor daylight time';

  @override
  String get healthDataSettingsTypeActiveEnergyTitle => 'Energy';

  @override
  String get healthDataSettingsTypeActiveEnergySubtitle =>
      'Active energy burned';

  @override
  String get healthDataSettingsTypeExerciseMinutesTitle => 'Exercise';

  @override
  String get healthDataSettingsTypeExerciseMinutesSubtitle =>
      'Apple exercise minutes';

  @override
  String get healthDataSettingsTypeStandTimeTitle => 'Stand';

  @override
  String get healthDataSettingsTypeStandTimeSubtitle => 'Stand time';

  @override
  String get healthDataSettingsTypeDistanceTitle => 'Distance';

  @override
  String get healthDataSettingsTypeDistanceSubtitle =>
      'Walking and running distance';

  @override
  String get healthDataSettingsTypeWorkoutsTitle => 'Workouts';

  @override
  String get healthDataSettingsTypeWorkoutsSubtitle =>
      'Workout records: type, duration, distance, and energy';

  @override
  String get healthDataSettingsTypeSleepTitle => 'Sleep';

  @override
  String get healthDataSettingsTypeSleepSubtitle =>
      'Past 24 hours: sleep, time in bed, awake periods and sleep stages';

  @override
  String get healthDataSettingsTypeMindfulnessTitle => 'Resting';

  @override
  String get healthDataSettingsTypeMindfulnessSubtitle =>
      'Mindfulness or resting periods';

  @override
  String get healthDataSettingsTypeHeartRateTitle => 'Heart Rate';

  @override
  String get healthDataSettingsTypeHeartRateSubtitle =>
      'Latest heart rate sample';

  @override
  String get healthDataSettingsTypeRestingHeartRateTitle =>
      'Resting Heart Rate';

  @override
  String get healthDataSettingsTypeRestingHeartRateSubtitle =>
      'Resting heart rate sample';

  @override
  String get healthDataSettingsTypeBloodOxygenTitle => 'Blood Oxygen';

  @override
  String get healthDataSettingsTypeBloodOxygenSubtitle =>
      'Blood oxygen saturation';

  @override
  String get healthDataSettingsTypeDietaryEnergyTitle => 'Dietary Energy';

  @override
  String get healthDataSettingsTypeDietaryEnergySubtitle =>
      'Dietary calorie record';

  @override
  String get healthDataSettingsTypeWaterTitle => 'Water';

  @override
  String get healthDataSettingsTypeWaterSubtitle => 'Water intake record';

  @override
  String get healthDataSettingsTypeWeightTitle => 'Weight';

  @override
  String get healthDataSettingsTypeWeightSubtitle => 'Body weight sample';

  @override
  String get healthDataSettingsTypeBmiTitle => 'BMI';

  @override
  String get healthDataSettingsTypeBmiSubtitle => 'Body mass index';

  @override
  String get healthDataSettingsTypeBloodGlucoseTitle => 'Blood Glucose';

  @override
  String get healthDataSettingsTypeBloodGlucoseSubtitle =>
      'Blood glucose sample';

  @override
  String get assistantEditLocalToolRemindersQueryTitle => 'Query Reminders';

  @override
  String get assistantEditLocalToolRemindersQuerySubtitle =>
      'Read reminders on this device, requires full reminders access.';

  @override
  String get assistantEditLocalToolRemindersCreateTitle => 'Create Reminder';

  @override
  String get assistantEditLocalToolRemindersCreateSubtitle =>
      'Create a reminder on this device with your confirmation, requires full reminders access.';

  @override
  String get assistantEditLocalToolRemindersCompleteTitle =>
      'Complete Reminder';

  @override
  String get assistantEditLocalToolRemindersCompleteSubtitle =>
      'Mark a reminder as done with your confirmation, requires full reminders access.';

  @override
  String get assistantEditMemorySwitchDescription =>
      'Allow the assistant to create and use memories across chats.';

  @override
  String get assistantEditRecentChatsSwitchTitle => 'Recent Chats Reference';

  @override
  String get assistantEditRecentChatsSwitchDescription =>
      'Include recent conversation titles to help with context.';

  @override
  String get assistantEditAddMemoryButton => 'Add Memory';

  @override
  String get assistantEditMemoryEmpty => 'No memories yet';

  @override
  String get assistantEditMemoryDialogTitle => 'Memory';

  @override
  String get assistantEditMemoryDialogHint => 'Enter memory content';

  @override
  String get assistantEditAddQuickPhraseButton => 'Add Quick Phrase';

  @override
  String get multiKeyPageDeleteSnackbarDeletedOne => 'Deleted 1 key';

  @override
  String get multiKeyPageUndo => 'Undo';

  @override
  String get multiKeyPageUndoRestored => 'Restored';

  @override
  String get multiKeyPageDeleteErrorsTooltip => 'Delete errors';

  @override
  String get multiKeyPageDeleteErrorsConfirmTitle => 'Delete all error keys?';

  @override
  String get multiKeyPageDeleteErrorsConfirmContent =>
      'This will remove all keys marked as error.';

  @override
  String multiKeyPageDeletedErrorsSnackbar(int n) {
    return 'Deleted $n error keys';
  }

  @override
  String get providerDetailPageProviderTypeTitle => 'Provider Type';

  @override
  String get displaySettingsPageChatItemDisplayTitle => 'Chat item display';

  @override
  String get displaySettingsPageRenderingSettingsTitle => 'Rendering settings';

  @override
  String get displaySettingsPageBehaviorStartupTitle => 'Behavior & startup';

  @override
  String get displaySettingsPageHapticsSettingsTitle => 'Haptics';

  @override
  String get assistantSettingsNoPromptPlaceholder => 'No prompt yet';

  @override
  String get providersPageMultiSelectTooltip => 'Multi-select';

  @override
  String get providersPageDeleteSelectedConfirmContent =>
      'Delete selected providers? This cannot be undone.';

  @override
  String get providersPageDeleteSelectedSnackbar =>
      'Deleted selected providers';

  @override
  String providersPageExportSelectedTitle(int count) {
    return 'Export $count providers';
  }

  @override
  String get providersPageExportCopyButton => 'Copy';

  @override
  String get providersPageExportShareButton => 'Share';

  @override
  String get providersPageExportCopiedSnackbar => 'Copied export code';

  @override
  String get providersPageDeleteAction => 'Delete';

  @override
  String get providersPageExportAction => 'Export';

  @override
  String get assistantEditPresetTitle => 'Preset conversation';

  @override
  String get assistantEditPresetAddUser => 'Add user preset';

  @override
  String get assistantEditPresetAddAssistant => 'Add assistant preset';

  @override
  String get assistantEditPresetInputHintUser => 'Enter user message…';

  @override
  String get assistantEditPresetInputHintAssistant =>
      'Enter assistant message…';

  @override
  String get assistantEditPresetEmpty => 'No preset messages yet';

  @override
  String get assistantEditPresetEditDialogTitle => 'Edit preset message';

  @override
  String get assistantEditPresetRoleUser => 'User';

  @override
  String get assistantEditPresetRoleAssistant => 'Assistant';

  @override
  String get desktopTtsPleaseAddProvider => 'Please add a TTS provider first';

  @override
  String get settingsPageNetworkProxy => 'Network Proxy';

  @override
  String get settingsPageClientCertificates => 'Client Certificates';

  @override
  String get clientCertificatesDescription =>
      'Import a PKCS#12 (.p12, .pfx) or PEM file that contains a certificate and its private key, then select it in a provider\'s network settings or in an MCP server. Certificates installed in the system settings are not available to Kelivo.';

  @override
  String get clientCertificatesEmpty => 'No client certificates imported';

  @override
  String get clientCertificatesImport => 'Import Certificate';

  @override
  String get clientCertificatesRename => 'Rename';

  @override
  String get clientCertificatesDelete => 'Delete';

  @override
  String get clientCertificatesCancel => 'Cancel';

  @override
  String get clientCertificatesSave => 'Save';

  @override
  String get clientCertificatesDeleteTitle => 'Delete Certificate';

  @override
  String clientCertificatesDeleteMessage(String name) {
    return 'Providers and MCP servers that use \"$name\" will connect without a client certificate.';
  }

  @override
  String get clientCertificatesPasswordTitle => 'Certificate Password';

  @override
  String get clientCertificatesPasswordHint => 'Password';

  @override
  String get clientCertificatesPasswordSubmit => 'Unlock';

  @override
  String get clientCertificatesWrongPassword =>
      'Wrong password, or the file does not contain a certificate with its private key';

  @override
  String get clientCertificatesReadFailed =>
      'The certificate file could not be read';

  @override
  String get clientCertificatesNameTitle => 'Certificate Name';

  @override
  String get clientCertificatesNameHint => 'Name';

  @override
  String get clientCertificateFieldLabel => 'Client Certificate';

  @override
  String get clientCertificateNone => 'None';

  @override
  String get clientCertificateMissing => 'Missing certificate';

  @override
  String get networkProxyEnableLabel => 'Enable Proxy';

  @override
  String get networkProxySettingsHeader => 'Proxy Settings';

  @override
  String get networkProxyType => 'Proxy Type';

  @override
  String get networkProxyTypeHttp => 'HTTP';

  @override
  String get networkProxyTypeHttps => 'HTTPS';

  @override
  String get networkProxyTypeSocks5 => 'SOCKS5';

  @override
  String get networkProxyServerHost => 'Server';

  @override
  String get networkProxyPort => 'Port';

  @override
  String get networkProxyUsername => 'Username';

  @override
  String get networkProxyPassword => 'Password';

  @override
  String get networkProxyBypassLabel => 'Proxy bypass';

  @override
  String get networkProxyBypassHint =>
      'Comma-separated hosts/CIDR, e.g. localhost,127.0.0.1,192.168.0.0/16,*.local';

  @override
  String get networkProxyOptionalHint => 'Optional';

  @override
  String get networkProxyTestHeader => 'Connection Test';

  @override
  String get networkProxyTestUrlHint => 'Test URL';

  @override
  String get networkProxyTestButton => 'Test';

  @override
  String get networkProxyTesting => 'Testing…';

  @override
  String get networkProxyTestSuccess => 'Connection successful';

  @override
  String networkProxyTestFailed(String error) {
    return 'Test failed: $error';
  }

  @override
  String get networkProxyNoUrl => 'Please enter a URL';

  @override
  String get networkProxyPriorityNote =>
      'When both global and provider proxies are enabled, provider-level proxy takes priority.';

  @override
  String get settingsPageAutoRetry => 'Auto Retry';

  @override
  String get autoRetryEnableLabel => 'Enable auto-retry';

  @override
  String get autoRetryMaxRetries => 'Max retries';

  @override
  String get autoRetryInitialDelay => 'Initial delay (ms)';

  @override
  String get autoRetryMultiplier => 'Backoff multiplier';

  @override
  String get autoRetryMaxDelay => 'Max delay (ms)';

  @override
  String get autoRetryJitter => 'Jitter';

  @override
  String get autoRetryJitterSubtitle => 'Randomize each wait by ±20%';

  @override
  String get autoRetryOnNetworkError => 'Retry on network errors';

  @override
  String get autoRetryStatusCodes => 'Retry status codes';

  @override
  String get autoRetryKeywords => 'Retry keywords';

  @override
  String get autoRetryStopKeywords => 'Stop keywords';

  @override
  String get autoRetryAddHint => 'Add';

  @override
  String get autoRetryRestoreDefaults => 'Restore defaults';

  @override
  String get autoRetryFooter =>
      'Auto-retry only runs if the current model response has not produced any output yet.';

  @override
  String autoRetryCountdown(int seconds, int attempt, int maxRetries) {
    return '${seconds}s until retry ($attempt/$maxRetries)';
  }

  @override
  String get desktopShowProviderInModelCapsule =>
      'Show provider in model capsule';

  @override
  String get messageWebViewOpenInBrowser => 'Open in Browser';

  @override
  String get messageWebViewConsoleLogs => 'Console Logs';

  @override
  String get messageWebViewNoConsoleMessages => 'No console messages';

  @override
  String get messageWebViewRefreshTooltip => 'Refresh';

  @override
  String get messageWebViewForwardTooltip => 'Forward';

  @override
  String get chatInputBarOcrTooltip => 'Image OCR';

  @override
  String get providerDetailPageMultiSelectButton => 'Multi-select';

  @override
  String get providerDetailPageBatchDetectButton => 'Detect';

  @override
  String get providerDetailPageBatchDetecting => 'Detecting...';

  @override
  String get providerDetailPageBatchDetectStart => 'Start Detection';

  @override
  String get providerDetailPageDetectSuccess => 'Detection successful';

  @override
  String get providerDetailPageDetectFailed => 'Detection failed';

  @override
  String get providerDetailPageDeleteSelectedModelsButton => 'Delete';

  @override
  String get providerDetailPageDeleteSelectedModelsTooltip =>
      'Delete selected models';

  @override
  String providerDetailPageDeleteSelectedModelsConfirm(int count) {
    return 'Delete $count selected model(s)? This cannot be undone.';
  }

  @override
  String get providerDetailPageDeleteFailedDetectedModelsButton =>
      'Delete unavailable';

  @override
  String get providerDetailPageDeleteFailedDetectedModelsTooltip =>
      'Delete models that failed detection';

  @override
  String providerDetailPageDeleteFailedDetectedModelsConfirm(int count) {
    return 'Delete $count model(s) that failed detection? This cannot be undone.';
  }

  @override
  String providerDetailPageSelectedModelsDeletedSnackbar(int count) {
    return 'Deleted $count model(s)';
  }

  @override
  String get providerDetailPageDeleteAllModelsTooltip => 'Delete all models';

  @override
  String get providerDetailPageDeleteAllModelsWarning =>
      'This action cannot be undone.';

  @override
  String get requestLogSettingTitle => 'Request Logging';

  @override
  String get requestLogSettingSubtitle =>
      'When enabled, request/response details are written to logs/logs.txt (rotated daily).';

  @override
  String get flutterLogSettingTitle => 'Flutter Logging';

  @override
  String get flutterLogSettingSubtitle =>
      'When enabled, Flutter errors and print output are written to logs/flutter_logs.txt (rotated daily).';

  @override
  String get contextLogSettingTitle => 'Context Logging';

  @override
  String get contextLogSettingSubtitle =>
      'When enabled, the exact messages sent to the model are written to logs/context_logs.txt (rotated daily).';

  @override
  String get contextLogViewerTitle => 'Context';

  @override
  String contextLogSnapshotMessages(int count) {
    return '$count messages';
  }

  @override
  String contextLogSnapshotTokens(int count) {
    return '$count tokens';
  }

  @override
  String get contextLogSourceSystemPrompt => 'System prompt';

  @override
  String get contextLogSourceMemoryRules => 'Memory rules';

  @override
  String get contextLogSourceSearchPrompt => 'Search prompt';

  @override
  String get contextLogSourceInstructionInjection => 'Instruction';

  @override
  String get contextLogSourceWorldBook => 'World book';

  @override
  String get contextLogSourceMemorySnapshot => 'Memory snapshot';

  @override
  String get contextLogSourceChatHistory => 'Chat history';

  @override
  String get contextLogSourceToolCall => 'Tool call';

  @override
  String get contextLogSourceToolResult => 'Tool result';

  @override
  String get contextLogTokensEstimateHint =>
      'Token counts are estimates only; use the model\'s actual usage as the source of truth.';

  @override
  String contextLogSnapshotsCount(int count) {
    return '$count snapshots';
  }

  @override
  String get contextLogSnapshotFallbackTitle => 'Snapshot';

  @override
  String get contextLogKindFull => 'Full snapshot';

  @override
  String get contextLogKindUpdate => 'Incremental update';

  @override
  String get contextLogSectionComposition => 'Composition';

  @override
  String get contextLogLoadOlder => 'Load earlier logs';

  @override
  String get contextLogLoading => 'Loading...';

  @override
  String get contextLogAllLoaded => 'All logs loaded';

  @override
  String get logViewerTitle => 'Request Logs';

  @override
  String get logViewerEmpty => 'No logs yet';

  @override
  String get logViewerCurrentLog => 'Current Log';

  @override
  String get logViewerExport => 'Export';

  @override
  String get logViewerOpenFolder => 'Open Logs Folder';

  @override
  String logViewerRequestsCount(int count) {
    return '$count loaded requests';
  }

  @override
  String get logViewerFieldId => 'ID';

  @override
  String get logViewerFieldMethod => 'Method';

  @override
  String get logViewerFieldStatus => 'Status';

  @override
  String get logViewerFieldStarted => 'Started';

  @override
  String get logViewerFieldEnded => 'Ended';

  @override
  String get logViewerFieldDuration => 'Duration';

  @override
  String get logViewerSectionSummary => 'Summary';

  @override
  String get logViewerSectionParameters => 'Parameters';

  @override
  String get logViewerSectionRequestHeaders => 'Request Headers';

  @override
  String get logViewerSectionRequestBody => 'Request Body';

  @override
  String get logViewerSectionResponseHeaders => 'Response Headers';

  @override
  String get logViewerSectionResponseBody => 'Response Body';

  @override
  String get logViewerSectionWarnings => 'Warnings';

  @override
  String get logViewerErrorTitle => 'Error';

  @override
  String logViewerMoreCount(int count) {
    return '+$count more';
  }

  @override
  String get logViewerSectionAttachments => 'Attachments';

  @override
  String get logViewerPayloadOmitted => 'omitted';

  @override
  String get logViewerShowMore => 'Show more';

  @override
  String get logSettingsTitle => 'Log Settings';

  @override
  String get logSettingsSaveOutput => 'Save Response Output';

  @override
  String get logSettingsSaveOutputSubtitle =>
      'Log every streaming chunk (can slow generation). HTTP error bodies are always recorded.';

  @override
  String get logSettingsElidePayloads => 'Omit Large Payloads';

  @override
  String get logSettingsElidePayloadsSubtitle =>
      'Replace inline base64 images and files with a placeholder. Keeps logs small and the viewer fast.';

  @override
  String get logSettingsAutoDelete => 'Auto-delete';

  @override
  String get logSettingsAutoDeleteSubtitle =>
      'Delete logs older than specified days';

  @override
  String get logSettingsAutoDeleteDisabled => 'Disabled';

  @override
  String logSettingsAutoDeleteDays(int count) {
    return '$count days';
  }

  @override
  String get logSettingsMaxSize => 'Max Log Size';

  @override
  String get logSettingsMaxSizeSubtitle => 'Oldest logs deleted when exceeded';

  @override
  String get logSettingsMaxSizeUnlimited => 'Unlimited';

  @override
  String get assistantEditManageSummariesTitle => 'Manage Summaries';

  @override
  String get assistantEditSummaryEmpty => 'No summaries yet';

  @override
  String get assistantEditSummaryDialogTitle => 'Edit Summary';

  @override
  String get assistantEditSummaryDialogHint => 'Enter summary content';

  @override
  String get assistantEditDeleteSummaryTitle => 'Clear Summary';

  @override
  String get assistantEditDeleteSummaryContent =>
      'Are you sure you want to clear this summary?';

  @override
  String get homePageProcessingFiles => 'Processing files...';

  @override
  String get settingsPageWorldBook => 'World Book';

  @override
  String get settingsPageMemory => 'Memory';

  @override
  String get memorySettingsPageTitle => 'Memory';

  @override
  String get memorySettingsGlobalSubtitle => 'Memory mode, model, and prompts';

  @override
  String get memorySettingsModeSection => 'Memory mode';

  @override
  String get memorySettingsModelSection => 'Memory model';

  @override
  String get memorySettingsModelTitle => 'Processing model';

  @override
  String get memorySettingsModelUnset => 'Not selected';

  @override
  String get memorySettingsModelTip =>
      'After Auto-organize memory is enabled, this model is called frequently in the background. Prefer a cheap, fast model.';

  @override
  String get memorySettingsAboutTitle => 'About memory';

  @override
  String get memorySettingsAboutSubtitle => 'How memory works and when it runs';

  @override
  String get memoryAboutQuickstartTitle => 'Get started';

  @override
  String get memoryAboutQuickstartBody =>
      '1. In Settings → Memory, choose a processing model.\n2. On the assistant Memory tab, turn on long-term memory and Auto-organize.\n3. Chat for a few turns or tap Organize, then open All memories to see what was saved.';

  @override
  String get memoryAboutTypesTitle => 'Memory types';

  @override
  String get memoryAboutTypesBody =>
      'Identity: stable facts about the user, such as how to address them, role, language, and long-term preferences. Write complete third-person statements.\n\nWorkflow: how they like to get work done — tools, formats, and review habits.\n\nVoice: how they want the assistant to sound — tone, length, and language style.\n\nInstruction: standing rules the assistant should follow, not one-off tasks from this chat.';

  @override
  String get memoryAboutScopeTitle => 'Global vs assistant';

  @override
  String get memoryAboutScopeBody =>
      'Global memories are injected for every assistant. Assistant-scope memories are only visible to that assistant. Use global for facts that should follow the user everywhere; use assistant scope for rules or context that belong to one persona.';

  @override
  String get memoryAboutInjectionTitle => 'How memories are injected';

  @override
  String get memoryAboutInjectionBody =>
      'At the start of a chat, the newest items of each type are placed in the model context. If a type exceeds the injection limit, the block is marked mode=\"summary\" with total and shown counts; the rest can be fetched with memory_search_profile. Raise the limit in Settings → Memory for more completeness at a higher token cost. In each assistant’s memory settings, select types to always inject in full.';

  @override
  String get memoryAboutPipelineTitle => 'Background pipeline';

  @override
  String get memoryAboutPipelineBody =>
      'Auto-organize runs after chats: decide whether anything is worth remembering, extract candidates, dedupe and merge, then distill identity items into the user profile when needed. You can also tap Organize on the assistant Memory tab. That is why the processing model is called often.';

  @override
  String get memoryAboutCacheTitle => 'Keep caching healthy';

  @override
  String get memoryAboutCacheBody =>
      'The injected memory prefix is kept stable so unchanged chats can reuse the prompt cache, lowering cost and latency. Avoid pointless bulk edits or reshuffles. Day-to-day single-entry edits usually have limited impact.';

  @override
  String get memoryAboutFaqTitle => 'FAQ';

  @override
  String get memoryAboutFaqWhyNotRememberedTitle =>
      'Why wasn\'t this remembered?';

  @override
  String get memoryAboutFaqWhyNotRememberedBody =>
      'Organize is skipped when there are not enough new messages to organize, no new messages to organize, or no memory processing model selected. Temporary chats are not saved to memory. You can also turn memory or Auto-organize off per assistant.';

  @override
  String get memorySettingsThinkingTitle => 'Enable thinking';

  @override
  String get memorySettingsThinkingSubtitle =>
      'Allow the memory model to use reasoning when supported';

  @override
  String get memorySettingsInjectionSection => 'Memory injection';

  @override
  String get memorySettingsInjectionMaxItemsTitle => 'Items injected per type';

  @override
  String get memorySettingsInjectionMaxItemsSubtitle =>
      'This limit applies to types not selected for full injection in the assistant’s memory settings. When a type exceeds this limit, only the newest items are injected. The rest can be fetched with memory_search_profile. A larger number is more complete but uses more tokens. If you customized the rules prompt, update it or restore the default.';

  @override
  String get assistantEditMemoryFullInjectionTypesTitle =>
      'Full injection types';

  @override
  String get assistantEditMemoryFullInjectionTypesNone => 'None';

  @override
  String assistantEditMemoryFullInjectionTypesSelected(int count) {
    return '$count selected';
  }

  @override
  String get assistantEditMemoryFullInjectionTypesSubtitle =>
      'Applies only to this assistant. Select types to inject all their active global and assistant memories, ignoring the item limit. Uses more context and tokens.';

  @override
  String memorySettingsInjectionMaxItemsOption(int n) {
    return '$n';
  }

  @override
  String get memorySettingsInjectionMaxItemsCustomButton => 'Custom';

  @override
  String get memorySettingsInjectionMaxItemsCustomTitle =>
      'Custom injection count';

  @override
  String get memorySettingsInjectionMaxItemsCustomDescription =>
      'Enter a number between 1 and 100.';

  @override
  String get memorySettingsInjectionMaxItemsCustomLabel => 'Count';

  @override
  String get memorySettingsInjectionMaxItemsCustomHint => '1–100';

  @override
  String get memorySettingsInjectionMaxItemsCustomInvalid =>
      'Enter a number between 1 and 100';

  @override
  String get memorySettingsPromptLangSection => 'Prompt language';

  @override
  String get memorySettingsPromptLangAuto => 'Auto';

  @override
  String get memorySettingsPromptLangAutoSubtitle =>
      'Follow the UI language (Chinese → zh, otherwise en)';

  @override
  String get memorySettingsPromptLangZh => 'Chinese';

  @override
  String get memorySettingsPromptLangZhSubtitle =>
      'Always use Chinese memory prompts and tool descriptions';

  @override
  String get memorySettingsPromptLangEn => 'English';

  @override
  String get memorySettingsPromptLangEnSubtitle =>
      'Always use English memory prompts and tool descriptions';

  @override
  String get memorySettingsPromptsSection => 'Prompt templates';

  @override
  String get memorySettingsLegacyPromptTitle => 'Legacy memory rules';

  @override
  String get memoryPromptEditRulesTitle => 'Memory rules';

  @override
  String get memoryPromptEditRulesSubtitle =>
      'Injected into the main chat system prompt';

  @override
  String get memoryPromptEditGateTitle => 'Gatekeeper';

  @override
  String get memoryPromptEditGateSubtitle =>
      'Decides whether a turn is worth remembering';

  @override
  String get memoryPromptEditExtractTitle => 'Extract';

  @override
  String get memoryPromptEditExtractSubtitle =>
      'Extracts candidate memory items from a conversation';

  @override
  String get memoryPromptEditSmartAddTitle => 'Smart Add';

  @override
  String get memoryPromptEditSmartAddSubtitle =>
      'NEW / MERGE / CONFLICT / SKIP dedupe judge';

  @override
  String get memoryPromptEditDistillTitle => 'Profile Distiller';

  @override
  String get memoryPromptEditDistillSubtitle =>
      'Distills identity memories into profile fields';

  @override
  String get memoryPromptEditMigrateTitle => 'Legacy migration';

  @override
  String get memoryPromptEditMigrateSubtitle =>
      'Used when migration rewrites memory wording';

  @override
  String get memoryPromptEditReset => 'Reset to default';

  @override
  String get memoryPromptEditSave => 'Save';

  @override
  String get memoryPromptEditSectionPerItem => 'Per-item prompt';

  @override
  String get memoryPromptEditSectionBatch => 'Batched prompt';

  @override
  String get memorySettingsEntriesSection => 'All memories';

  @override
  String get memorySettingsLegacySection => 'Legacy memory';

  @override
  String get memorySettingsEntriesTitle => 'Memory list';

  @override
  String get memorySettingsEntriesSubtitle =>
      'Browse, edit, archive, and delete memories';

  @override
  String get memorySettingsProfileTitle => 'User profile';

  @override
  String get memorySettingsProfileSubtitle =>
      'Structured identity fields for the model';

  @override
  String get memorySettingsLegacyTitle => 'Legacy memories';

  @override
  String get memorySettingsLegacySubtitle =>
      'Old memories from previous versions';

  @override
  String get memoryEntryTypeIdentity => 'Identity';

  @override
  String get memoryEntryTypeWorkflow => 'Workflow';

  @override
  String get memoryEntryTypeVoice => 'Voice';

  @override
  String get memoryEntryTypeInstruction => 'Instruction';

  @override
  String get memoryEntryScopeGlobal => 'Global';

  @override
  String get memoryEntryScopeAssistant => 'This assistant';

  @override
  String memoryEntryScopeAssistantNamed(String name) {
    return '$name';
  }

  @override
  String get memoryEntrySourceManual => 'Manual';

  @override
  String get memoryEntrySourceTool => 'Tool';

  @override
  String get memoryEntrySourceExtracted => 'Extracted';

  @override
  String get memoryEntrySourceDistilled => 'Distilled';

  @override
  String get memoryEntryStatusActive => 'Active';

  @override
  String get memoryEntryStatusArchived => 'Archived';

  @override
  String memoryEntryUpdatedAt(String date) {
    return 'Updated $date';
  }

  @override
  String get memoryEntryActionEdit => 'Edit';

  @override
  String get memoryEntryActionDelete => 'Delete';

  @override
  String get memoryEntryActionArchive => 'Archive';

  @override
  String get memoryEntryActionRestore => 'Restore';

  @override
  String get memoryEntryActionSwitchScope => 'Change scope';

  @override
  String get memoryEntryActionBatchDelete => 'Delete selected';

  @override
  String get memoryEntryActionAdd => 'Add memory';

  @override
  String get memoryEntryDeleteConfirmTitle => 'Delete memory?';

  @override
  String get memoryEntryDeleteConfirmContent =>
      'This permanently deletes the memory. This cannot be undone.';

  @override
  String memoryEntryBatchDeleteConfirmTitle(int count) {
    return 'Delete $count memories?';
  }

  @override
  String get memoryEntryBatchDeleteConfirmContent =>
      'Selected memories will be permanently deleted.';

  @override
  String get memoryEntrySwitchScopeConfirmTitle => 'Change memory scope?';

  @override
  String get memoryEntrySwitchScopeToGlobal =>
      'Make this memory global (shared across assistants)?';

  @override
  String get memoryEntrySwitchScopeToAssistant =>
      'Limit this memory to the current assistant?';

  @override
  String get memoryEntryArchivedSection => 'Archived';

  @override
  String get memoryEntryEmpty => 'No memories yet';

  @override
  String get memoryEntryEmptyDisabled =>
      'Long-term memory is off for this assistant';

  @override
  String get memoryEntryEditTitle => 'Edit memory';

  @override
  String get memoryEntryCreateTitle => 'New memory';

  @override
  String get memoryEntryContentHint => 'Enter memory content';

  @override
  String get memoryEntryTypeLabel => 'Type';

  @override
  String get memoryEntryScopeLabel => 'Scope';

  @override
  String get memoryFilterScopeAll => 'All scopes';

  @override
  String get memoryFilterScopeGlobal => 'Global only';

  @override
  String get memoryFilterScopeAssistant => 'Assistant';

  @override
  String get memoryFilterTypeAll => 'All types';

  @override
  String get memoryFilterStatusAll => 'All statuses';

  @override
  String get memoryFilterStatusActive => 'Active';

  @override
  String get memoryFilterStatusArchived => 'Archived';

  @override
  String get memorySearchHint => 'Search memories';

  @override
  String get memorySearchEmpty => 'No matching memories';

  @override
  String memoryOrphanBanner(int count) {
    return '$count orphaned assistant memories (assistant deleted)';
  }

  @override
  String get memoryOrphanCleanupButton => 'Clean up';

  @override
  String get memoryOrphanConfirmTitle => 'Clean up orphaned memories?';

  @override
  String memoryOrphanConfirmContent(int count) {
    return 'Permanently delete $count memories whose assistant no longer exists.';
  }

  @override
  String get memoryOrganizeButton => 'Organize';

  @override
  String get memoryOrganizeNeedsConversation =>
      'Open a chat with this assistant to organize memories';

  @override
  String get memoryOrganizeNeedsModel =>
      'Select a memory model in Settings → Memory first';

  @override
  String get memoryOrganizeStatusNever => 'Not organized yet';

  @override
  String memoryOrganizeStatusLast(String when) {
    return 'Last organized: $when';
  }

  @override
  String memoryOrganizeStatusExtracted(int count) {
    return 'extracted $count';
  }

  @override
  String get memoryOrganizeStatusSkipped => 'nothing to remember';

  @override
  String memoryOrganizeStatusFailed(String reason) {
    return 'Failed: $reason';
  }

  @override
  String memoryOrganizeStatusSkippedReason(String reason) {
    return 'skipped: $reason';
  }

  @override
  String get memoryOutcomeTemporaryConversation =>
      'Temporary chats are not saved to memory';

  @override
  String get memoryOutcomeMemoryDisabled => 'Memory is off for this assistant';

  @override
  String get memoryOutcomeAutoOrganizeOff => 'Auto-organize is off';

  @override
  String get memoryOutcomeStreaming =>
      'Skipped while a reply is still streaming';

  @override
  String get memoryOutcomeBelowThreshold =>
      'Not enough new messages to organize';

  @override
  String get memoryOutcomeEmptyWindow => 'No new messages to organize';

  @override
  String get memoryOutcomeMemoryModelUnset =>
      'No memory processing model selected';

  @override
  String get memoryOutcomeMemoryModelMissing =>
      'The selected memory model is no longer available';

  @override
  String get memoryOutcomeAssistantMissing => 'Assistant not found';

  @override
  String get memoryOutcomeConversationMissing => 'Conversation not found';

  @override
  String get memoryOutcomeQueueOverflow =>
      'The organize queue was full, so this run was dropped';

  @override
  String get memoryOutcomeGateRequestFailed =>
      'Could not reach the memory model for the remember/skip check';

  @override
  String get memoryOutcomeGateParseFailed =>
      'The remember/skip check returned an unreadable reply';

  @override
  String get memoryOutcomeExtractRequestFailed =>
      'Could not reach the memory model to extract memories';

  @override
  String get memoryOutcomeExtractParseFailed =>
      'The memory extract reply could not be parsed';

  @override
  String get memoryOutcomeDistillFailed => 'Could not distill the user profile';

  @override
  String get memoryOutcomeMemoryExecutionError => 'A memory tool failed to run';

  @override
  String get memoryOutcomeUnsupportedTool => 'Unsupported memory tool';

  @override
  String get memoryOutcomeInvalidMemoryType => 'Invalid memory type';

  @override
  String get memoryOutcomeInvalidMemoryContent => 'Invalid memory content';

  @override
  String get memoryOutcomeInvalidQuery => 'Invalid search query';

  @override
  String get memoryOutcomeInvalidMemoryId => 'Invalid memory id';

  @override
  String get memoryOutcomeMemoryNotFound => 'Memory not found';

  @override
  String get memoryOutcomeInvalidProfileFields => 'Invalid profile fields';

  @override
  String get memoryOutcomeChatSearchUnavailable => 'Chat search is unavailable';

  @override
  String get memoryOrganizeJustNow => 'just now';

  @override
  String memoryOrganizeMinutesAgo(int n) {
    return '$n min ago';
  }

  @override
  String memoryOrganizeHoursAgo(int n) {
    return '$n h ago';
  }

  @override
  String memoryOrganizeDaysAgo(int n) {
    return '$n d ago';
  }

  @override
  String get memoryModelMissingNotice =>
      'Select a memory processing model in Settings → Memory first.';

  @override
  String get memoryModelMissingGoSelect => 'Choose model';

  @override
  String get memoryEntriesPageTitle => 'All memories';

  @override
  String get userProfilePageTitle => 'User profile';

  @override
  String get userProfilePreferredName => 'Preferred name';

  @override
  String get userProfilePreferredNameHint =>
      'How the model should address you — unrelated to the sidebar display name';

  @override
  String get userProfileGender => 'Gender';

  @override
  String get userProfilePronouns => 'Pronouns';

  @override
  String get userProfilePreferredLanguage => 'Preferred language';

  @override
  String get userProfileTimezone => 'Timezone';

  @override
  String get userProfileOccupation => 'Occupation';

  @override
  String get userProfileLocation => 'Location';

  @override
  String get userProfileCustomSection => 'Custom fields';

  @override
  String get userProfileAddCustom => 'Add custom field';

  @override
  String get userProfileCustomKeyHint => 'Key (custom.name)';

  @override
  String get userProfileCustomValueHint => 'Value';

  @override
  String get userProfileInvalidKey =>
      'Key must be custom. followed by 1–32 letters, digits, _ or -';

  @override
  String get userProfileClear => 'Clear';

  @override
  String get userProfileSave => 'Save';

  @override
  String get userProfileEmptyValue => 'Not set';

  @override
  String get legacyMemoryPageTitle => 'Legacy memories';

  @override
  String get legacyMemoryBanner =>
      'You can export memories from an older version or migrate them to the current memory system. If an assistant has been deleted, you can also clean up its memories here.';

  @override
  String get legacyMemoryEmpty => 'No legacy memories';

  @override
  String get legacyMemoryCopy => 'Copy';

  @override
  String get legacyMemoryCopied => 'Copied';

  @override
  String get legacyMemoryExport => 'Export';

  @override
  String get legacyMemoryExportTitle => 'Kelivo legacy memory export';

  @override
  String legacyMemoryAssistantHeader(String name) {
    return 'Assistant: $name';
  }

  @override
  String legacyMemoryDeletedAssistantHeader(String id) {
    return 'Deleted assistant ($id)';
  }

  @override
  String legacyMemoryGroupCleanupConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'This will permanently delete all $count legacy memories in this group.',
      one: 'This will permanently delete $count legacy memory in this group.',
    );
    return '$_temp0';
  }

  @override
  String get legacyMemoryGroupCleanupFailed =>
      'Could not delete this group of legacy memories.';

  @override
  String get legacyMemorySearchHint => 'Search legacy memories';

  @override
  String get legacyMemoryMigrate => 'Migrate';

  @override
  String get legacyMemoryMigrationTitle => 'Migrate legacy memories';

  @override
  String legacyMemoryMigrationSubtitle(int count) {
    return 'Use a model to classify and clean up $count legacy memories. The originals stay unchanged.';
  }

  @override
  String get legacyMemoryMigrationModel => 'Migration model';

  @override
  String get legacyMemoryMigrationChooseModel => 'Choose a model';

  @override
  String get legacyMemoryMigrationTarget => 'Save to';

  @override
  String get legacyMemoryMigrationTargetGlobal => 'Global';

  @override
  String get legacyMemoryMigrationTargetAssistant => 'Current assistant';

  @override
  String get legacyMemoryMigrationTargetOriginalAssistants =>
      'Original assistants';

  @override
  String get legacyMemoryMigrationTargetGlobalDescription =>
      'Available to every assistant';

  @override
  String get legacyMemoryMigrationTargetAssistantDescription =>
      'Only available to this assistant';

  @override
  String get legacyMemoryMigrationTargetOriginalDescription =>
      'Keep each memory with its original assistant';

  @override
  String get legacyMemoryMigrationStart => 'Start migration';

  @override
  String get legacyMemoryMigrationAnalyzing => 'Analyzing with model';

  @override
  String get legacyMemoryMigrationWriting => 'Saving memories';

  @override
  String legacyMemoryMigrationProgress(int current, int total) {
    return '$current of $total';
  }

  @override
  String get legacyMemoryMigrationComplete => 'Migration complete';

  @override
  String legacyMemoryMigrationResult(int created, int skipped) {
    return '$created migrated · $skipped already existed';
  }

  @override
  String get legacyMemoryMigrationFailed =>
      'Migration stopped. You can retry; memories already saved will be skipped.';

  @override
  String get legacyMemoryMigrationRetry => 'Retry';

  @override
  String get legacyMemoryMigrationClose => 'Done';

  @override
  String get legacyMemoryMigrationContentMode => 'Content';

  @override
  String get legacyMemoryMigrationContentPreserve => 'Keep original';

  @override
  String get legacyMemoryMigrationContentOrganize => 'Rewrite with model';

  @override
  String get legacyMemoryMigrationContentPreserveDescription =>
      'The model only assigns a type. The original wording is saved as-is.';

  @override
  String get legacyMemoryMigrationContentOrganizeDescription =>
      'The model classifies and rewrites each memory using the editable migrate prompt.';

  @override
  String get legacyMemoryMigrationBatchSize => 'Batch size';

  @override
  String legacyMemoryMigrationPartial(int created, int skipped, int failed) {
    return '$created migrated · $skipped skipped · $failed failed';
  }

  @override
  String get legacyMemoryMigrationContinue => 'Continue migration';

  @override
  String get legacyMemoryMigrationErrorNetwork =>
      'Network error. Check the connection and try again.';

  @override
  String get legacyMemoryMigrationErrorFormat =>
      'The model returned an invalid response.';

  @override
  String get legacyMemoryMigrationErrorAuth =>
      'Authentication failed. Check the API key.';

  @override
  String legacyMemoryMigrationErrorOther(String message) {
    return 'Migration failed: $message';
  }

  @override
  String get legacyMemoryModeTitle => 'Use legacy memory';

  @override
  String get legacyMemoryModeSubtitle => 'Global setting for all assistants';

  @override
  String legacyMemoryModeCacheWarning(String token) {
    return 'If a template still contains $token, it is stripped on inject and is no longer filled with the current time. If the model needs the current time, turn on \"Append current time\" in assistant settings.';
  }

  @override
  String get memoryUiContentLabel => 'Content';

  @override
  String get memoryUiValueLabel => 'Value';

  @override
  String get memoryUiCustomKeyLabel => 'Key';

  @override
  String get memoryUiStatusLabel => 'Status';

  @override
  String get memoryUiAssistantLabel => 'Assistant';

  @override
  String get memoryUiAssistantAll => 'All assistants';

  @override
  String get memoryUiSearchClear => 'Clear search';

  @override
  String get memoryUiAssistantLegacyTitle => 'Legacy memories (read-only)';

  @override
  String get memoryUiAssistantLegacySubtitle =>
      'Old memories of this assistant from previous versions';

  @override
  String get assistantEditMemorySwitchTitle => 'Use long-term memory';

  @override
  String get assistantEditMemorySwitchSubtitle =>
      'Inject saved memories into chats and let this assistant write new ones';

  @override
  String get assistantEditUseUserProfileTitle => 'Use user profile';

  @override
  String get assistantEditUseUserProfileSubtitle =>
      'Let this assistant read and update your shared user profile in chats and when organizing memories.';

  @override
  String get assistantEditAutoOrganizeTitle => 'Auto-organize memory';

  @override
  String get assistantEditAutoOrganizeSubtitle =>
      'Run the memory pipeline after chats';

  @override
  String get assistantEditAllowPastRecallTitle => 'Allow recalling past chats';

  @override
  String get assistantEditAllowPastRecallSubtitle =>
      'Enable chat search across past conversations';

  @override
  String get assistantEditGenerateSummaryTitle =>
      'Generate conversation summaries';

  @override
  String get assistantEditGenerateSummarySubtitle =>
      'Summaries are only used by chat search';

  @override
  String get assistantEditManageMemoryTitle =>
      'Memories visible to this assistant';

  @override
  String get assistantEditWriteScopeTitle => 'Memory write scope';

  @override
  String get assistantEditWriteScopeSubtitle =>
      'Where new memories are stored by default';

  @override
  String get assistantEditWriteScopeAlwaysGlobal => 'Always global';

  @override
  String get assistantEditWriteScopeAlwaysGlobalSubtitle =>
      'New memories are shared with every assistant';

  @override
  String get assistantEditWriteScopeAlwaysAssistant => 'Always this assistant';

  @override
  String get assistantEditWriteScopeAlwaysAssistantSubtitle =>
      'New memories stay private to this assistant';

  @override
  String get assistantEditWriteScopeToolDefaultGlobal =>
      'Model chooses (default global)';

  @override
  String get assistantEditWriteScopeToolDefaultGlobalSubtitle =>
      'The model may pick global or this assistant; default is global';

  @override
  String get assistantEditWriteScopeToolDefaultAssistant =>
      'Model chooses (default assistant)';

  @override
  String get assistantEditWriteScopeToolDefaultAssistantSubtitle =>
      'The model may pick global or this assistant; default is this assistant';

  @override
  String get assistantEditDedupeModeTitle => 'Dedupe mode';

  @override
  String get assistantEditDedupeModeSubtitle =>
      'How candidates are judged against existing memories';

  @override
  String get assistantEditDedupeModeBatched => 'Batched';

  @override
  String get assistantEditDedupeModeBatchedSubtitle =>
      'Judge all new candidates in one request. Faster and cheaper; less precise when many items arrive at once.';

  @override
  String get assistantEditDedupeModePerItem => 'Per item';

  @override
  String get assistantEditDedupeModePerItemSubtitle =>
      'Judge each candidate in its own request. More accurate; uses more model calls.';

  @override
  String get assistantEditOrganizeFrequencyTitle => 'Organize every N turns';

  @override
  String get assistantEditOrganizeFrequencySubtitle =>
      'Run auto-organize after this many assistant replies';

  @override
  String assistantEditOrganizeFrequencyOption(int n) {
    return 'Every $n';
  }

  @override
  String get assistantEditOrganizeFrequencyCustomButton => 'Custom';

  @override
  String get assistantEditOrganizeFrequencyCustomTitle => 'Custom frequency';

  @override
  String get assistantEditOrganizeFrequencyCustomDescription =>
      'Enter a number between 1 and 20.';

  @override
  String get assistantEditOrganizeFrequencyCustomLabel => 'Turns';

  @override
  String get assistantEditOrganizeFrequencyCustomHint => '1–20';

  @override
  String get assistantEditOrganizeFrequencyCustomInvalid =>
      'Enter a number between 1 and 20';

  @override
  String get worldBookTitle => 'World Book';

  @override
  String get worldBookAdd => 'Add World Book';

  @override
  String get worldBookEmptyMessage => 'No world books yet';

  @override
  String get worldBookUnnamed => 'Unnamed World Book';

  @override
  String get worldBookDisabledTag => 'Disabled';

  @override
  String get worldBookAlwaysOnTag => 'Always On';

  @override
  String get worldBookAddEntry => 'Add Entry';

  @override
  String get worldBookExport => 'Share / Export';

  @override
  String get worldBookConfig => 'Configure';

  @override
  String get worldBookDeleteTitle => 'Delete World Book';

  @override
  String worldBookDeleteMessage(String name) {
    return 'Delete “$name”? This cannot be undone.';
  }

  @override
  String get worldBookCancel => 'Cancel';

  @override
  String get worldBookDelete => 'Delete';

  @override
  String worldBookExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get worldBookNoEntriesHint => 'No entries';

  @override
  String get worldBookUnnamedEntry => 'Unnamed Entry';

  @override
  String worldBookKeywordsLine(String keywords) {
    return 'Keywords: $keywords';
  }

  @override
  String get worldBookEditEntry => 'Edit Entry';

  @override
  String get worldBookDeleteEntry => 'Delete Entry';

  @override
  String get worldBookNameLabel => 'Name';

  @override
  String get worldBookDescriptionLabel => 'Description';

  @override
  String get worldBookEnabledLabel => 'Enabled';

  @override
  String get worldBookSave => 'Save';

  @override
  String get worldBookEntryNameLabel => 'Entry name';

  @override
  String get worldBookEntryEnabledLabel => 'Entry enabled';

  @override
  String get worldBookEntryPriorityLabel => 'Priority';

  @override
  String get worldBookEntryKeywordsLabel => 'Keywords';

  @override
  String get worldBookEntryKeywordsHint =>
      'Separate keywords with commas, then press + or Enter to add them.';

  @override
  String get worldBookEntryRegexHint =>
      'Press + or Enter to add one pattern. Commas stay in the pattern.';

  @override
  String get worldBookEntryKeywordInputHint => 'Type a keyword';

  @override
  String get worldBookEntryKeywordAddTooltip => 'Add keyword';

  @override
  String get worldBookEntryUseRegexLabel => 'Use regex';

  @override
  String get worldBookEntryCaseSensitiveLabel => 'Case sensitive';

  @override
  String get worldBookEntryAlwaysOnLabel => 'Always active';

  @override
  String get worldBookEntryAlwaysOnHint =>
      'Always inject without keyword matching';

  @override
  String get worldBookEntryScanDepthLabel => 'Scan depth';

  @override
  String get worldBookEntryContentLabel => 'Content';

  @override
  String get worldBookEntryInjectionPositionLabel => 'Injection position';

  @override
  String get worldBookEntryInjectionRoleLabel => 'Injection role';

  @override
  String get worldBookEntryInjectDepthLabel => 'Injection depth';

  @override
  String get worldBookInjectionPositionBeforeSystemPrompt =>
      'Before system prompt';

  @override
  String get worldBookInjectionPositionAfterSystemPrompt =>
      'After system prompt';

  @override
  String get worldBookInjectionPositionTopOfChat => 'Top of chat';

  @override
  String get worldBookInjectionPositionBottomOfChat => 'Bottom of chat';

  @override
  String get worldBookInjectionPositionAtDepth => 'At depth';

  @override
  String worldBookImportUnsupportedEntries(int count) {
    return 'Imported. $count entries use unsupported SillyTavern features (such as macros, regex, timing, filters, or insertion rules). Their content was kept and they were disabled. Review them before enabling.';
  }

  @override
  String get worldBookInjectionRoleUser => 'User';

  @override
  String get worldBookInjectionRoleAssistant => 'Assistant';

  @override
  String get mcpToolNeedsApproval => 'Require approval';

  @override
  String get toolApprovalPending => 'Waiting for approval';

  @override
  String get toolApprovalDeny => 'Deny';

  @override
  String get toolApprovalDenyTitle => 'Deny tool call';

  @override
  String get toolApprovalDenyHint => 'Reason (optional)';

  @override
  String toolApprovalDeniedMessage(Object reason, Object toolName) {
    return 'Tool call \"$toolName\" was denied by user. Reason: $reason';
  }

  @override
  String get askUserCardSubmit => 'Submit answer';

  @override
  String get askUserCardCustomHint => 'Type your answer';

  @override
  String get askUserCardSomethingElse => 'Something else';

  @override
  String get askUserCardSkip => 'Skip';

  @override
  String get askUserCardSkipped => 'Skipped';

  @override
  String get askUserCardAnswered => 'Answered';

  @override
  String get askUserCardInactive =>
      'This question is no longer active. Regenerate or continue the conversation.';

  @override
  String get askUserCardCancelled => 'Question cancelled';

  @override
  String askUserCardQuestionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ask $count questions',
      one: 'Ask 1 question',
    );
    return '$_temp0';
  }

  @override
  String tokenDetailSpeed(String value) {
    return '$value tok/s';
  }

  @override
  String tokenDetailDuration(String value) {
    return '${value}s';
  }

  @override
  String tokenDetailTotalTokens(String count) {
    return '$count tokens';
  }

  @override
  String get debugPageTitle => 'Debug';

  @override
  String get debugPageConversationToolsTitle => 'Conversation tools';

  @override
  String get debugPageCreateOversizedConversationButton =>
      'Create oversized conversation (30 MB)';

  @override
  String get debugPageCreateManyMessagesConversationButton =>
      'Create 1024-message conversation';

  @override
  String get debugPageCreateDailyMixedMarkdownConversationButton =>
      'Create 3000 daily mixed Markdown messages';

  @override
  String get debugPageCreateLongReasoningConversationButton =>
      'Create long reasoning conversation (128 messages)';

  @override
  String get debugPageCreatingButton => 'Creating...';

  @override
  String get debugPageCreatingOversizedConversation =>
      'Creating a 30 MB oversized conversation...';

  @override
  String get debugPageCreatingManyMessagesConversation =>
      'Creating a 1024-message conversation...';

  @override
  String get debugPageCreatingDailyMixedMarkdownConversation =>
      'Creating a 3000-message daily mixed Markdown conversation...';

  @override
  String get debugPageCreatingLongReasoningConversation =>
      'Creating a long reasoning debug conversation...';

  @override
  String get debugPageNoCurrentAssistant =>
      'No current assistant. Create or select an assistant first.';

  @override
  String debugPageConversationCreated(int count) {
    return 'Created debug conversation with $count messages.';
  }

  @override
  String debugPageCreateConversationFailed(String error) {
    return 'Failed to create debug conversation: $error';
  }

  @override
  String debugPageOversizedConversationTitle(int sizeMB) {
    return 'Oversized conversation test ($sizeMB MB)';
  }

  @override
  String debugPageManyMessagesConversationTitle(int count) {
    return '$count-message conversation test';
  }

  @override
  String debugPageDailyMixedMarkdownConversationTitle(int count) {
    return '$count-message daily mixed Markdown test';
  }

  @override
  String debugPageLongReasoningConversationTitle(int count) {
    return '$count-message long reasoning test';
  }

  @override
  String get debugPageOversizedConversationSeedText =>
      'This is long debug text for reproducing slow rendering in oversized conversations. It includes repeated Markdown-like text, punctuation, CJK content, and plain words so chat rendering, storage, and scrolling can be profiled.';

  @override
  String debugPageManyMessagesSeedText(String role, int index) {
    return '$role message #$index: quick random debug sample for testing list rendering, scrolling stability, message grouping, and conversation history performance.';
  }

  @override
  String get migrationIntroTitle => 'Upgrade Chat Storage';

  @override
  String get migrationIntroSubtitle =>
      'Kelivo is moving chat history to a faster SQLite database. The upgrade runs before the app opens so your data stays consistent.';

  @override
  String get migrationBackupNote =>
      'Before migration starts, Kelivo exports a ZIP backup with settings, chat history, and local files.';

  @override
  String get migrationPerformanceNote =>
      'After migration, startup, history loading, and search use SQLite indexes for smoother long-chat performance.';

  @override
  String get migrationSourceDatabaseLabel => 'Hive';

  @override
  String get migrationTargetDatabaseLabel => 'SQLite';

  @override
  String get migrationChooseFolderButton => 'Choose Folder and Back Up';

  @override
  String get migrationSaveBackupButton => 'Save Backup ZIP';

  @override
  String get migrationStartWithoutBackupButton => 'Migrate Without Backing Up';

  @override
  String get migrationSkipChatsJsonOption => 'Skip chats.json';

  @override
  String get migrationSkipChatsJsonDescription =>
      'Still backs up the original Hive files, settings, and local files. Recommended for very large histories.';

  @override
  String get migrationSkipBackupOption => 'Skip this backup';

  @override
  String get migrationSkipBackupDescription =>
      'Only select this if you already have a verified backup. Migration will start immediately.';

  @override
  String get migrationBackingUpTitle => 'Backing Up';

  @override
  String get migrationBackingUpSubtitle =>
      'Exporting settings, chat history, uploaded files, images, and fonts. Keep Kelivo open until this finishes.';

  @override
  String get migrationMigratingTitle => 'Migrating to SQLite';

  @override
  String get migrationMigratingSubtitle =>
      'Writing conversations and messages in batches so large histories do not overload memory. Keep Kelivo in the foreground until migration finishes.';

  @override
  String migrationBackingUpDetail(String fileName) {
    return 'Backing up $fileName';
  }

  @override
  String migrationMigratingDetail(int count) {
    return 'Migrated $count messages';
  }

  @override
  String get migrationMigratingPrepareDetail => 'Preparing SQLite database';

  @override
  String get migrationMigratingToolEventsDetail => 'Migrating tool records';

  @override
  String get migrationMigratingValidateDetail => 'Validating migrated data';

  @override
  String get migrationBackupReadyDetail => 'Backup ZIP is ready';

  @override
  String get migrationSavingBackupZipDetail => 'Saving backup ZIP';

  @override
  String get migrationBackupFileSavedTitle => 'Backup ZIP saved';

  @override
  String get migrationChecklistBackupFiles => 'Export Hive backup ZIP';

  @override
  String get migrationChecklistPrepareSqlite => 'Prepare SQLite database';

  @override
  String get migrationChecklistMigrateMessages =>
      'Migrate conversations and messages';

  @override
  String get migrationChecklistMigrateToolEvents => 'Migrate tool records';

  @override
  String get migrationChecklistValidate => 'Validate migrated data';

  @override
  String get migrationStepBackup => 'Backup';

  @override
  String get migrationStepMigrate => 'Migrate';

  @override
  String get migrationStepComplete => 'Done';

  @override
  String get migrationCompleteTitle => 'Upgrade Complete';

  @override
  String get migrationCompleteSubtitle =>
      'Your chat history is now stored in SQLite. Restart Kelivo to enter the upgraded app.';

  @override
  String get migrationConversationCount => 'Conversations';

  @override
  String get migrationMessageCount => 'Messages';

  @override
  String get migrationConvertedCount => 'Converted';

  @override
  String get migrationMalformedCount => 'Malformed';

  @override
  String get migrationMissingFilesCount => 'Missing files';

  @override
  String get migrationRestartButton => 'Restart Kelivo';

  @override
  String get migrationFailedTitle => 'Migration Failed';

  @override
  String get migrationFailedSubtitle =>
      'The original Hive data is still intact. Any backup that finished earlier is unchanged. Review the reason below, then retry.';

  @override
  String get migrationUnknownError => 'Unknown migration error.';

  @override
  String get migrationFailureLogTitle => 'Failure log';

  @override
  String get migrationRetryButton => 'Retry Migration';

  @override
  String get migrationSkipButton => 'Skip Migration and Start Fresh';

  @override
  String get migrationSkipDialogTitle => 'Skip migration?';

  @override
  String get migrationSkipDialogMessage =>
      'Kelivo will start with an empty chat database. Your old chat history stays on disk (renamed with a .retired suffix) but will NOT be migrated and will not appear in the app. Use your backup ZIP if you need to recover it later.';

  @override
  String get migrationSkipDialogCancel => 'Cancel';

  @override
  String get migrationSkipDialogConfirm => 'Skip and Start Fresh';

  @override
  String get migrationChatsExportDegradedNote =>
      'The chats.json export was skipped because of an error. The backup ZIP still contains the raw Hive files with your complete chat history.';

  @override
  String get timelineJumpToLatest => 'Jump to latest';

  @override
  String largeContentShowMore(int count) {
    return 'Show $count more';
  }

  @override
  String get largeContentCollapse => 'Collapse';

  @override
  String get imageSettingsPageTitle => 'Image Processing';

  @override
  String get imageSettingsPageEditSectionTitle => 'Editing';

  @override
  String get imageSettingsPageQualitySectionTitle => 'Upload Image Quality';

  @override
  String get imageSettingsPageQualityOriginal => 'Original';

  @override
  String get imageSettingsPageQualityOriginalSubtitle =>
      'Don\'t compress; upload as-is';

  @override
  String get imageSettingsPageQualityHigh => 'High Quality';

  @override
  String get imageSettingsPageQualityHighSubtitle =>
      'Long edge 2048 px · quality 90';

  @override
  String get imageSettingsPageQualityBalanced => 'Balanced';

  @override
  String get imageSettingsPageQualityBalancedSubtitle =>
      'Long edge 1568 px · quality 85';

  @override
  String get imageSettingsPageQualitySaver => 'Data Saver';

  @override
  String get imageSettingsPageQualitySaverSubtitle =>
      'Long edge 1024 px · quality 70';

  @override
  String get imageSettingsPageQualityCustom => 'Custom';

  @override
  String get imageSettingsPageQualityCustomSubtitle =>
      'Choose the compression quality';

  @override
  String get imageSettingsPageCustomQualityTitle => 'Compression Quality';

  @override
  String get imageSettingsPageCompressTransparentTitle =>
      'Compress Transparent & Animated Images';

  @override
  String get imageSettingsPageCompressTransparentSubtitle =>
      'When enabled, transparent PNG, GIF, and similar formats are compressed; transparent areas become white and animations keep only the first frame.';

  @override
  String get imageSettingsPageFooter =>
      'Compression happens when images are added. Previously saved or sent images are not affected. Compressed images are sent as JPEG files.';

  @override
  String get imageSettingsPageSendSectionTitle => 'Sending';

  @override
  String get imageSettingsPageMarkdownImageLinksTitle =>
      'Send Markdown image links as images';

  @override
  String get imageSettingsPageMarkdownImageLinksSubtitle =>
      'When enabled, an ![alt](url) link in your message text is sent to vision models as an image. When off it stays plain text. Images you attach yourself are always sent as images.';

  @override
  String get memoryTraceSettingsTitle => 'Pipeline Traces';

  @override
  String get memoryTraceSettingsSubtitle =>
      'Inspect every background memory run step by step';

  @override
  String get memoryTracePageTitle => 'Memory Pipeline Traces';

  @override
  String get memoryTraceRecordingSection => 'Recording';

  @override
  String get memoryTraceToggleTitle => 'Record pipeline traces';

  @override
  String get memoryTraceToggleSubtitle =>
      'Keeps prompts, responses and changes of recent background runs in memory only';

  @override
  String get memoryTraceRunsSection => 'Recent runs';

  @override
  String get memoryTraceEmptyTitle => 'No traces yet';

  @override
  String get memoryTraceEmptySubtitle =>
      'Traces appear here after the background memory pipeline runs.';

  @override
  String get memoryTraceDisabledTitle => 'Recording is off';

  @override
  String get memoryTraceDisabledSubtitle =>
      'Turn recording on to capture the next background memory run.';

  @override
  String get memoryTraceClearAction => 'Clear';

  @override
  String get memoryTraceClearSheetTitle => 'Clear traces';

  @override
  String get memoryTraceClearSheetMessage =>
      'This removes every recorded trace. Traces are never written to disk, so nothing else is affected.';

  @override
  String get memoryTraceClearConfirm => 'Clear traces';

  @override
  String get memoryTraceCancel => 'Cancel';

  @override
  String get memoryTraceClearedToast => 'Traces cleared';

  @override
  String get memoryTraceCopyAction => 'Copy';

  @override
  String get memoryTraceCopiedToast => 'Copied to clipboard';

  @override
  String get memoryTraceTriggerAuto => 'Auto';

  @override
  String get memoryTraceTriggerManual => 'Manual';

  @override
  String get memoryTraceTriggerTool => 'Tool call';

  @override
  String get memoryTraceTriggerSummary => 'Summary';

  @override
  String get memoryTraceScopeAssistant => 'Assistant';

  @override
  String get memoryTraceScopeGlobal => 'Global';

  @override
  String get memoryTraceStepGatekeeper => 'Gatekeeper';

  @override
  String get memoryTraceStepExtract => 'Extract';

  @override
  String get memoryTraceStepSmartAdd => 'Smart Add';

  @override
  String get memoryTraceStepDistiller => 'Profile Distiller';

  @override
  String get memoryTraceStepSummary => 'Conversation Summary';

  @override
  String get memoryTraceStepChatSearch => 'Past Conversation Recall';

  @override
  String get memoryTraceStepTool => 'Memory Tool';

  @override
  String get memoryTraceStatusSuccess => 'Success';

  @override
  String get memoryTraceStatusFailed => 'Failed';

  @override
  String get memoryTraceStatusSkipped => 'Skipped';

  @override
  String get memoryTraceStatusRunning => 'Running';

  @override
  String get memoryTraceOutcomeAdvanced => 'Watermark advanced';

  @override
  String get memoryTraceOutcomeHeld => 'Watermark held';

  @override
  String get memoryTraceOutcomeForced => 'Forced advance';

  @override
  String get memoryTraceDetailTitle => 'Trace detail';

  @override
  String get memoryTraceSectionOverview => 'Overview';

  @override
  String get memoryTraceSectionPrompt => 'Prompt';

  @override
  String get memoryTraceSectionResponse => 'Raw response';

  @override
  String get memoryTraceSectionParsed => 'Parsed result';

  @override
  String get memoryTraceSectionMutations => 'Changes applied';

  @override
  String get memoryTraceFieldTime => 'Started';

  @override
  String get memoryTraceFieldDuration => 'Duration';

  @override
  String get memoryTraceFieldTrigger => 'Trigger';

  @override
  String get memoryTraceFieldScope => 'Scope';

  @override
  String get memoryTraceFieldConversation => 'Chat';

  @override
  String get memoryTraceFieldAssistant => 'Assistant';

  @override
  String get memoryTraceFieldWindow => 'Window';

  @override
  String get memoryTraceFieldWatermark => 'Watermark';

  @override
  String get memoryTraceFieldOutcome => 'Outcome';

  @override
  String get memoryTraceFieldError => 'Error';

  @override
  String get memoryTraceMutationCreated => 'Created';

  @override
  String get memoryTraceMutationMerged => 'Merged';

  @override
  String get memoryTraceMutationEdited => 'Edited';

  @override
  String get memoryTraceMutationArchived => 'Archived';

  @override
  String get memoryTraceMutationLinked => 'Linked';

  @override
  String get memoryTraceMutationProfileWritten => 'Profile field written';

  @override
  String get memoryTraceMutationProfileCleared => 'Profile field cleared';

  @override
  String get memoryTraceMutationSummary => 'Chat summary written';

  @override
  String get memoryTraceBefore => 'Before';

  @override
  String get memoryTraceAfter => 'After';

  @override
  String get memoryTraceEmptyValue => '(empty)';

  @override
  String memoryTraceStepsCount(int count) {
    return '$count steps';
  }

  @override
  String memoryTraceMutationsCount(int count) {
    return '$count changes';
  }

  @override
  String memoryTraceRepeatCount(int count) {
    return 'repeated $count×';
  }

  @override
  String memoryTraceWindowValue(int size, int start, int end) {
    return '$size messages · #$start–#$end';
  }

  @override
  String get memoryTraceShowMore => 'Show full text';

  @override
  String get memoryTraceShowLess => 'Collapse';

  @override
  String get messageStyleSettingsPageTitle => 'Message Style';

  @override
  String get messageStyleSettingsPageReset => 'Reset';

  @override
  String get messageStyleSettingsPageResetConfirm =>
      'Reset all message style customizations?';

  @override
  String get messageStyleSettingsPageCancel => 'Cancel';

  @override
  String get messageStyleSettingsPageLight => 'Light';

  @override
  String get messageStyleSettingsPageDark => 'Dark';

  @override
  String get messageStyleSettingsPageDefaultHint =>
      'Default style follows the current theme and has no extra controls.';

  @override
  String get messageStyleSettingsPageStyleDefaultSubtitle =>
      'Follows the theme; not customizable';

  @override
  String get messageStyleSettingsPageShowAssistantBodyBubble =>
      'Show assistant reply bubbles';

  @override
  String get messageStyleSettingsPageShowAssistantBodyBubbleSubtitle =>
      'Turn off to show reply text directly on the chat background';

  @override
  String get messageStyleSettingsPageAssistantFitContent =>
      'Fit assistant bubble to content';

  @override
  String get messageStyleSettingsPageAssistantFitContentSubtitle =>
      'Assistant bubbles hug their text instead of filling the row';

  @override
  String get messageStyleSettingsPageAssistantSplitParagraphs =>
      'Split paragraphs into bubbles';

  @override
  String get messageStyleSettingsPageAssistantSplitParagraphsSubtitle =>
      'Blank lines break an assistant reply into one bubble per paragraph';

  @override
  String get messageStyleSettingsPageCustomizeThinkingToolCards =>
      'Customize thinking and tool cards';

  @override
  String get messageStyleSettingsPageCustomizeThinkingToolCardsSubtitle =>
      'Give thinking and tool calls their own appearance';

  @override
  String get messageStyleSettingsPageStyleFrostedSubtitle =>
      'Translucent frosted glass';

  @override
  String get messageStyleSettingsPageStyleSolidSubtitle => 'Opaque solid fill';

  @override
  String get messageStyleSettingsPageBlur => 'Blur';

  @override
  String get messageStyleSettingsPageBlurHint =>
      'Blur applies to content behind the bubble. It is barely visible without a chat wallpaper.';

  @override
  String get messageStyleSettingsPageBackgroundColor => 'Background';

  @override
  String get messageStyleSettingsPageBackgroundOpacity => 'Background Opacity';

  @override
  String get messageStyleSettingsPageBorderColor => 'Border';

  @override
  String get messageStyleSettingsPageBorderOpacity => 'Border Opacity';

  @override
  String get messageStyleSettingsPageBorderWidth => 'Border Width';

  @override
  String get messageStyleSettingsPageTextColor => 'Text';

  @override
  String get messageStyleSettingsPageCornerRadius => 'Corner Radius';

  @override
  String get messageStyleSettingsPagePreviewUser => 'This is a user message';

  @override
  String get messageStyleSettingsPagePreviewAssistant =>
      'This is an assistant reply.';

  @override
  String get messageStyleSettingsPagePreviewThinking => 'Thinking';

  @override
  String get messageStyleSettingsPageRoleUser => 'User';

  @override
  String get messageStyleSettingsPageRoleAssistant => 'Assistant';

  @override
  String get messageStyleSettingsPageRoleThinkingTool => 'Cards';

  @override
  String get messageStyleSettingsPageRoleAssistantHint =>
      'Translation cards follow the assistant style. Thinking and tool cards follow it by default.';

  @override
  String get localSnapshotSectionTitle => 'Local Copies';

  @override
  String get localSnapshotEnabledTitle => 'Keep local copies';

  @override
  String get localSnapshotEnabledSubtitle =>
      'Kelivo periodically saves a copy of its database on this device, so it is never the only one.';

  @override
  String get localSnapshotIntervalTitle => 'How often';

  @override
  String get localSnapshotIntervalAutomatic => 'Automatic';

  @override
  String get localSnapshotIntervalAutomaticDetail =>
      'Daily, less often as the database grows';

  @override
  String localSnapshotIntervalDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Every $days days',
      one: 'Every day',
    );
    return '$_temp0';
  }

  @override
  String get localSnapshotKeepTitle => 'Copies to keep';

  @override
  String localSnapshotKeepValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count copies',
      one: '1 copy',
    );
    return '$_temp0';
  }

  @override
  String get localSnapshotKeepSubtitle =>
      'Plus one from last week and one from last month, so a problem that went unnoticed is still recoverable.';

  @override
  String get localSnapshotKeepWeekly => 'Keep one from last week';

  @override
  String get localSnapshotKeepMonthly => 'Keep one from last month';

  @override
  String get localSnapshotKeepProtectedNote =>
      'The most recent copy that still contains data is never removed automatically, whatever this is set to.';

  @override
  String get localSnapshotMaximumTitle => 'Space limit';

  @override
  String get localSnapshotMaximumUnlimited => 'No limit';

  @override
  String get localSnapshotAnnounceTitle => 'Notify when a copy is saved';

  @override
  String get localSnapshotAnnounceSubtitle =>
      'Failures are always reported. This only adds a brief message on success.';

  @override
  String get localSnapshotTakeNow => 'Save a copy now';

  @override
  String get localSnapshotManageCopies => 'Manage copies';

  @override
  String localSnapshotUsage(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count copies',
      one: '1 copy',
      zero: 'No copies',
    );
    return '$_temp0 · $size';
  }

  @override
  String get localSnapshotStatusNever => 'No copy saved yet';

  @override
  String localSnapshotStatusSuccess(String when) {
    return 'Last copy $when';
  }

  @override
  String localSnapshotStatusFailure(String when, String reason) {
    return 'Last attempt failed $when: $reason';
  }

  @override
  String get localSnapshotStatusSkippedSpace =>
      'Skipped: not enough free space on this device';

  @override
  String get localSnapshotStatusUnchanged =>
      'Nothing has changed since the last copy';

  @override
  String get localSnapshotCopiesTitle => 'Local Copies';

  @override
  String get localSnapshotCopiesEmpty => 'No local copies yet';

  @override
  String get localSnapshotCopiesEmptyHint =>
      'A copy is saved automatically as your data changes, and one is always saved before a restore.';

  @override
  String get localSnapshotCopiesScopeNote =>
      'Local copies live on this device only. They protect against damage to your data inside the app, not against losing the device or uninstalling Kelivo — use WebDAV or S3 backup for that.';

  @override
  String get localSnapshotOriginAutomatic => 'Automatic';

  @override
  String get localSnapshotOriginManual => 'Saved by you';

  @override
  String get localSnapshotOriginBeforeRestore => 'Before a restore';

  @override
  String get localSnapshotKindRecovered => 'Set aside by recovery';

  @override
  String localSnapshotCopyContents(int conversations, int messages) {
    String _temp0 = intl.Intl.pluralLogic(
      conversations,
      locale: localeName,
      other: '$conversations chats',
      one: '1 chat',
    );
    String _temp1 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages messages',
      one: '1 message',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get localSnapshotViewChats => 'View chats';

  @override
  String get localSnapshotSearchTitles => 'Search chat titles';

  @override
  String get localSnapshotChooseChat => 'Select a chat to read its messages';

  @override
  String get localSnapshotEmptyChat => 'This chat has no messages';

  @override
  String get localSnapshotNoText => 'No text to preview';

  @override
  String get localSnapshotPreviewTooNew => 'Update Kelivo to view this copy.';

  @override
  String get localSnapshotPreviewInvalid => 'This copy could not be verified.';

  @override
  String get localSnapshotCopyPinned => 'Kept';

  @override
  String get localSnapshotActionRestore => 'Restore';

  @override
  String get localSnapshotRestoreAll => 'Restore all';

  @override
  String get localSnapshotActionExport => 'Export';

  @override
  String get localSnapshotActionDelete => 'Delete';

  @override
  String get localSnapshotActionPin => 'Keep this copy';

  @override
  String get localSnapshotActionUnpin => 'Stop keeping';

  @override
  String get localSnapshotRestoreTitle => 'Restore this copy?';

  @override
  String localSnapshotRestoreMessage(String when) {
    return 'Your current chats and settings will be replaced by this copy from $when. A copy of the current chats and settings is saved first. Unsent drafts are excluded from copies and will be cleared.';
  }

  @override
  String get localSnapshotRestorePreparing => 'Preparing copy';

  @override
  String get localSnapshotDeleteTitle => 'Delete this copy?';

  @override
  String get localSnapshotDeleteMessage =>
      'This copy will be removed from the device permanently. Any data it holds that is not in your current database will be gone.';

  @override
  String get localSnapshotDeleteLastWarning =>
      'This is the only copy that still contains data.';

  @override
  String get localSnapshotExportPreparing => 'Preparing export';

  @override
  String get localSnapshotExportDone => 'Copy exported';

  @override
  String localSnapshotExportFailed(String reason) {
    return 'Could not export the copy: $reason';
  }

  @override
  String get localSnapshotTakeDone => 'Copy saved';

  @override
  String localSnapshotTakeFailed(String reason) {
    return 'Could not save a copy: $reason';
  }

  @override
  String get localSnapshotDeleteDone => 'Copy deleted';

  @override
  String get localSnapshotBusyMessage =>
      'Another backup task is already running';

  @override
  String get localSnapshotRunInBackground => 'Continue in background';

  @override
  String get localSnapshotRunningInBackground =>
      'Saving a copy in the background';

  @override
  String startupRecoveryLocalCopiesAvailable(int count, String when) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count local copies',
      one: '1 local copy',
    );
    return 'This device still holds $_temp0, the most recent from $when. Resetting does not delete them — after restarting you can restore one from Settings › Backup › Local Copies.';
  }

  @override
  String startupRecoveryRecoveredCopiesDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count database copies',
      one: '1 database copy',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'those',
      one: 'it',
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'them',
      one: 'it',
    );
    return 'It also holds $_temp0 set aside by an earlier repair, and resetting DOES delete $_temp1 permanently. Export your data first if you want to keep $_temp2.';
  }

  @override
  String get toolSchemaSettingsPageTitle => 'Tool Descriptions';

  @override
  String get toolSchemaSettingsGroupSearch => 'Search';

  @override
  String get toolSchemaSettingsGroupImages => 'Images';

  @override
  String get toolSchemaSettingsGroupMemory => 'Memory';

  @override
  String get toolSchemaSettingsGroupLocal => 'Device tools';

  @override
  String get toolSchemaSettingsModified => 'Modified';

  @override
  String get toolSchemaSettingsResetDefault => 'Restore default';

  @override
  String get toolSchemaSettingsResetAll => 'Restore all defaults';

  @override
  String get toolSchemaSettingsResetAllTitle => 'Restore all defaults?';

  @override
  String get toolSchemaSettingsResetAllMessage =>
      'This restores every built-in tool description to the app default. Your custom wording will be lost.';

  @override
  String get toolSchemaSettingsResetAllConfirm => 'Restore';

  @override
  String toolSchemaSettingsParamDescriptions(int count) {
    return 'Parameter descriptions ($count)';
  }

  @override
  String get toolSchemaSettingsMemoryLangNote =>
      'Memory tool defaults follow the memory prompt language. A custom description is stored once per tool and will not switch when you change that language.';

  @override
  String get toolSchemaSettingsDescriptionLabel => 'Description';

  @override
  String get toolSchemaSettingsToolName => 'Tool name';

  @override
  String get toolSchemaEditorPageTitle => 'Edit description';

  @override
  String get toolSchemaSettingsCancel => 'Cancel';

  @override
  String get workspaceFileNotAvailable => 'File not available';

  @override
  String get workspaceTerminalNotAvailable => 'Terminal not available';

  @override
  String get workspacePreviewCopyPath => 'Copy path';

  @override
  String get workspacePreviewShare => 'Share';

  @override
  String get workspacePreviewOpenExternally => 'Open externally';

  @override
  String get workspacePreviewOpenWith => 'Open with…';

  @override
  String get workspacePreviewFileTooLarge =>
      'This file is too large to preview. Open it externally instead.';

  @override
  String get workspacePreviewEdit => 'Edit';

  @override
  String get workspaceEditorUnsaved => 'Unsaved changes';

  @override
  String workspaceEditorLeavePrompt(String name) {
    return 'Save changes to $name before leaving?';
  }

  @override
  String get workspaceEditorKeepEditing => 'Keep editing';

  @override
  String get workspaceEditorDiscard => 'Discard changes';

  @override
  String get workspaceEditorConflict => 'File changed on disk';

  @override
  String get workspaceEditorConflictMessage =>
      'Your draft is safe. Save a separate copy, or load the current file and discard your changes.';

  @override
  String get workspaceEditorSaveCopy => 'Save a copy';

  @override
  String get workspaceEditorReload => 'Load latest version';

  @override
  String get workspaceEditorLargePreview =>
      'Large files and long text are available in preview only.';

  @override
  String get workspaceEditorEncoding =>
      'This text encoding is available in preview only.';

  @override
  String get workspaceEditorReadOnly => 'Read-only location';

  @override
  String get workspacePreviewSource => 'Source';

  @override
  String get workspacePreviewRendered => 'Rendered';

  @override
  String get workspacePreviewFileName => 'Name';

  @override
  String get workspacePreviewFileSize => 'Size';

  @override
  String get workspacePreviewFileModified => 'Modified';

  @override
  String get workspacePreviewPathCopied => 'Path copied';

  @override
  String workspacePreviewLineCount(int count) {
    return '$count lines';
  }

  @override
  String get workspaceFilesSort => 'Sort';

  @override
  String get workspaceFilesSortName => 'Name';

  @override
  String get workspaceFilesSortModified => 'Modified';

  @override
  String get workspaceFilesSortSize => 'Size';

  @override
  String get workspaceFilesSortAscending => 'Ascending';

  @override
  String get workspaceFilesSortDescending => 'Descending';

  @override
  String get workspaceFilesShowHidden => 'Show hidden files';

  @override
  String get workspaceFilesHideHidden => 'Hide hidden files';

  @override
  String get workspaceFilesRefresh => 'Refresh';

  @override
  String get workspaceFilesNewFolder => 'New folder';

  @override
  String get workspaceFilesNewFile => 'New file';

  @override
  String get workspaceFilesImport => 'Import';

  @override
  String get workspaceFilesExport => 'Export';

  @override
  String get workspaceFilesExportFolder => 'Export folder';

  @override
  String get workspaceFilesEmpty => 'This folder is empty';

  @override
  String get workspaceFilesError => 'Couldn’t load these files';

  @override
  String get workspaceFilesRetry => 'Retry';

  @override
  String get workspaceFilesPreview => 'Preview';

  @override
  String get workspaceFilesRename => 'Rename';

  @override
  String get workspaceFilesMove => 'Move';

  @override
  String get workspaceFilesDelete => 'Delete';

  @override
  String get workspaceFilesShare => 'Share';

  @override
  String get workspaceFilesCopyPath => 'Copy path';

  @override
  String get workspaceFilesExportItem => 'Export';

  @override
  String get workspaceFilesNameLabel => 'Name';

  @override
  String get workspaceFilesNameHint => 'Enter a name';

  @override
  String get workspaceFilesCreate => 'Create';

  @override
  String get workspaceFilesCancel => 'Cancel';

  @override
  String get workspaceFilesConfirm => 'Confirm';

  @override
  String get workspaceFilesSave => 'Save';

  @override
  String get workspaceFilesDeleteTitle => 'Delete this item?';

  @override
  String workspaceFilesDeleteMessage(String name) {
    return 'Delete $name?';
  }

  @override
  String workspaceFilesDeleteFolderMessage(String name) {
    return 'Delete folder $name and everything inside?';
  }

  @override
  String get workspaceFilesMoveTitle => 'Move to folder';

  @override
  String get workspaceFilesMoveHere => 'Move here';

  @override
  String get workspaceFilesPathCopied => 'Path copied';

  @override
  String get workspaceFilesInvalidName => 'That name isn’t valid';

  @override
  String get workspaceFilesInvalidPath => 'That path is outside this folder';

  @override
  String workspaceFilesOperationFailed(String error) {
    return 'Couldn’t complete that action: $error';
  }

  @override
  String get workspaceFilesActions => 'Actions';

  @override
  String get workspaceFilesMore => 'More';

  @override
  String get workspaceFilesJustNow => 'Just now';

  @override
  String workspaceFilesMinutesAgo(int count) {
    return '${count}m ago';
  }

  @override
  String workspaceFilesHoursAgo(int count) {
    return '${count}h ago';
  }

  @override
  String workspaceFilesDaysAgo(int count) {
    return '${count}d ago';
  }

  @override
  String get workspaceFilesPanelTitle => 'Conversation files';

  @override
  String get workspaceFilesTabAttachments => 'Attachments';

  @override
  String get workspaceFilesTabOutputs => 'Outputs';

  @override
  String get workspaceFilesTabWorkspace => 'Workspace';

  @override
  String get workspaceFilesNoWorkspaceBound => 'No workspace bound';

  @override
  String get workspaceFilesKindManaged => 'Managed';

  @override
  String get workspaceFilesKindLinked => 'Linked';

  @override
  String get workspaceFilesMissingWorkspace => 'Workspace not found';

  @override
  String get workspaceFilesClose => 'Close';

  @override
  String get workspacesTitle => 'Workspaces';

  @override
  String get workspacesCreate => 'Create';

  @override
  String get workspacesCreateTitle => 'New workspace';

  @override
  String get workspacesNameLabel => 'Name';

  @override
  String get workspacesNameHint => 'Workspace name';

  @override
  String get workspacesLinkFolder => 'Link folder';

  @override
  String get workspacesEmpty => 'No workspaces yet';

  @override
  String get workspacesEmptyCta => 'Create a workspace';

  @override
  String get workspacesSettings => 'Settings';

  @override
  String get workspacesOpenFiles => 'Open files';

  @override
  String get workspacesLastUsedNever => 'Never used';

  @override
  String workspacesLastUsed(String when) {
    return 'Last used $when';
  }

  @override
  String get workspacesDeleteTitle => 'Delete this workspace?';

  @override
  String workspacesDeleteMessage(String name) {
    return 'Delete workspace $name?';
  }

  @override
  String get workspacesDeleteAlsoFiles => 'Also delete files';

  @override
  String get workspacesUnlinkTitle => 'Unlink this workspace?';

  @override
  String workspacesUnlinkMessage(String name) {
    return 'Unlink $name? Files on disk will be kept.';
  }

  @override
  String get workspacesSettingsTitle => 'Workspace settings';

  @override
  String get workspacesShellNeedsApproval =>
      'Ask before running shell commands';

  @override
  String get workspacesDefaultCwd => 'Default working directory';

  @override
  String get workspacesDefaultCwdHint => 'Relative path, e.g. src';

  @override
  String get workspacesDefaultCwdInvalid => 'Use a relative path without ..';

  @override
  String get workspacesCreateManaged => 'Create workspace';

  @override
  String get workspacesLinkExisting => 'Link an existing folder';

  @override
  String get workspacesUnlink => 'Unlink';

  @override
  String get workspacesItemMore => 'Workspace actions';

  @override
  String get workspaceToolDenied => 'Denied';

  @override
  String get workspaceToolTimeout => 'timeout';

  @override
  String get workspaceToolCancelled => 'stopped';

  @override
  String get workspaceToolInterrupted => 'interrupted';

  @override
  String get workspaceToolEnvironmentNotReady =>
      'Sandbox environment not installed';

  @override
  String get workspaceToolInstall => 'Install';

  @override
  String get workspaceToolFuzzy => 'fuzzy';

  @override
  String get workspaceToolCreated => 'created';

  @override
  String get workspaceToolUpdated => 'updated';

  @override
  String get workspaceToolTruncated => 'truncated';

  @override
  String get workspaceToolImageTag => 'image';

  @override
  String get workspaceToolStdout => 'stdout';

  @override
  String get workspaceToolStderr => 'stderr';

  @override
  String get workspaceToolOpenFullOutput => 'Open full output';

  @override
  String get workspaceToolChangedFiles => 'Changed files';

  @override
  String get workspaceToolCancel => 'Cancel';

  @override
  String get workspaceToolCopyCommand => 'Copy command';

  @override
  String get workspaceToolCopyOutput => 'Copy output';

  @override
  String get workspaceToolCopyDiff => 'Copy diff';

  @override
  String get workspaceToolCopied => 'Copied';

  @override
  String get workspaceToolDiffTruncated => 'Diff truncated';

  @override
  String get workspaceToolOpenPreview => 'Open preview';

  @override
  String get workspaceToolNoOutput => 'No output';

  @override
  String get workspaceToolNotAvailable => 'Not available';

  @override
  String get workspaceToolClose => 'Close';

  @override
  String get workspaceToolTitleShell => 'Run command';

  @override
  String get workspaceToolTitleReadFile => 'Read file';

  @override
  String get workspaceToolTitleViewImage => 'View image';

  @override
  String get workspaceToolTitleWriteFile => 'Write file';

  @override
  String get workspaceToolTitleEditFile => 'Edit file';

  @override
  String get workspaceToolTitleListDir => 'List directory';

  @override
  String get workspaceToolTitleGlob => 'Find files';

  @override
  String get workspaceToolTitleGrep => 'Search in files';

  @override
  String workspaceToolStepRead(String name) {
    return 'Read $name';
  }

  @override
  String workspaceToolStepView(String name) {
    return 'View $name';
  }

  @override
  String workspaceToolStepWrite(String name) {
    return 'Write $name';
  }

  @override
  String workspaceToolStepEdit(String name) {
    return 'Edit $name';
  }

  @override
  String workspaceToolStepList(String path) {
    return 'List $path';
  }

  @override
  String workspaceToolStepGlob(String pattern) {
    return 'Find $pattern';
  }

  @override
  String workspaceToolStepGrep(String pattern) {
    return 'Search “$pattern”';
  }

  @override
  String get workspaceToolGroupTitle => 'View files';

  @override
  String workspaceToolGroupSteps(int count) {
    return '$count steps';
  }

  @override
  String get workspaceToolStop => 'Stop this command';

  @override
  String get workspaceToolWaitingOutput => 'Waiting for output…';

  @override
  String workspaceToolShowHiddenLines(int count) {
    return 'Show $count hidden lines';
  }

  @override
  String get workspaceToolApprovalMore => 'More options';

  @override
  String workspaceToolDurationMin(int minutes) {
    return '$minutes min';
  }

  @override
  String workspaceToolDurationMinSec(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String workspaceToolCount(int count) {
    return '$count';
  }

  @override
  String workspaceToolMoreFiles(int count) {
    return '+$count';
  }

  @override
  String workspaceToolDurationMs(int ms) {
    return '$ms ms';
  }

  @override
  String workspaceToolDurationSec(String sec) {
    return '$sec s';
  }

  @override
  String get workspaceEnvTitle => 'Environment';

  @override
  String workspaceEnvEngineUbuntu(String version) {
    return 'Ubuntu $version (PRoot)';
  }

  @override
  String workspaceEnvEngineAlpine(String version) {
    return 'Alpine $version (iSH)';
  }

  @override
  String get workspaceEnvEngineNative => 'Native shell';

  @override
  String get workspaceEnvPhaseNotInstalled => 'Not installed';

  @override
  String get workspaceEnvPhaseDownloading => 'Downloading';

  @override
  String get workspaceEnvPhaseVerifying => 'Verifying';

  @override
  String get workspaceEnvPhaseExtracting => 'Extracting';

  @override
  String get workspaceEnvPhasePatching => 'Patching';

  @override
  String get workspaceEnvPhaseReady => 'Ready';

  @override
  String get workspaceEnvPhaseError => 'Error';

  @override
  String get workspaceEnvPhaseNeedsRestart => 'Restart required';

  @override
  String workspaceEnvMetaLine(String version, String arch) {
    return '$version · $arch';
  }

  @override
  String workspaceEnvInstalledAt(String date) {
    return 'Installed $date';
  }

  @override
  String workspaceEnvDiskUsage(String size) {
    return 'Disk usage $size';
  }

  @override
  String workspaceEnvRuntimeReason(String reason) {
    return '$reason';
  }

  @override
  String get workspaceEnvInstall => 'Install';

  @override
  String get workspaceEnvInstallSubtitleAndroid =>
      'Choose Ubuntu, Alpine, Debian, or import a local rootfs image.';

  @override
  String get workspaceEnvInstallSubtitleIos => 'Bundled, no download';

  @override
  String get workspaceEnvCancel => 'Cancel';

  @override
  String get workspaceEnvRetry => 'Retry';

  @override
  String get workspaceEnvRepair => 'Repair';

  @override
  String get workspaceEnvReset => 'Reset';

  @override
  String get workspaceEnvResetConfirmTitle => 'Reset environment?';

  @override
  String get workspaceEnvResetConfirmBody =>
      'This deletes installed packages and the sandbox filesystem.';

  @override
  String get workspaceEnvCheckForUpdate => 'Check for update';

  @override
  String get workspaceEnvUpdate => 'Update';

  @override
  String workspaceEnvAvailableVersion(String version) {
    return 'Version $version is available';
  }

  @override
  String get workspaceEnvUpToDate => 'You\'re up to date';

  @override
  String get workspaceEnvRestartBanner => 'Restart Kelivo to finish';

  @override
  String get workspaceEnvDetectingMirrors => 'Detecting fastest mirrors…';

  @override
  String workspaceEnvApplyingMirror(String category) {
    return 'Applying $category mirror…';
  }

  @override
  String get workspaceEnvMirrorsSection => 'Mirrors';

  @override
  String get workspaceEnvUseMirror => 'Use mirror';

  @override
  String get workspaceEnvDetect => 'Detect';

  @override
  String get workspaceEnvOfficial => 'Official';

  @override
  String get workspaceEnvMirrorsDisabled =>
      'Mirror changes run in the sandbox and are unavailable until it is ready.';

  @override
  String workspaceEnvMirrorsDisabledReason(String reason) {
    return 'Mirror changes run in the sandbox and are unavailable: $reason';
  }

  @override
  String get workspaceEnvMirrorDetectTitle => 'Mirror speed';

  @override
  String workspaceEnvMirrorLatency(int ms) {
    return '$ms ms';
  }

  @override
  String workspaceEnvMirrorFailed(String reason) {
    return '$reason';
  }

  @override
  String get workspaceEnvErrorUnsupportedAbi =>
      'This device architecture is not supported.';

  @override
  String get workspaceEnvErrorArchitectureMismatch =>
      'The installed sandbox architecture does not match this app. Reinstall the sandbox to continue. Your existing sandbox files have been preserved.';

  @override
  String get workspaceEnvErrorProotMissing => 'The PRoot binary is missing.';

  @override
  String get workspaceEnvErrorInsufficientDisk =>
      'Not enough free storage to install the sandbox.';

  @override
  String get workspaceEnvErrorInsufficientDiskHint =>
      'Free more storage for the selected image and try again.';

  @override
  String get workspaceEnvErrorNetwork =>
      'Download failed. Check your connection and try again.';

  @override
  String get workspaceEnvErrorChecksumMismatch =>
      'The download was corrupted. Try again.';

  @override
  String get workspaceEnvErrorExtractFailed =>
      'Could not extract the sandbox image.';

  @override
  String get workspaceEnvErrorCleanupFailed =>
      'Could not remove old sandbox files. Please try again.';

  @override
  String get workspaceEnvCleanupIncomplete =>
      'The sandbox is ready, but some old files could not be removed. They still take up storage space.';

  @override
  String get workspaceEnvErrorResetFailed =>
      'Could not finish resetting the sandbox. Please try again.';

  @override
  String get workspaceEnvErrorPatchFailed =>
      'Could not finish setting up the sandbox.';

  @override
  String get workspaceEnvErrorRepairInterrupted =>
      'Sandbox repair was interrupted. The existing sandbox has been kept. Retry to finish the repair.';

  @override
  String get workspaceEnvErrorRepairTimeout =>
      'Sandbox repair timed out. Check your network connection and retry. The existing sandbox has been kept.';

  @override
  String get workspaceEnvRepairRestartBanner =>
      'Could not confirm that sandbox repair stopped within the time limit. Fully close and reopen Kelivo before retrying. The existing sandbox has been kept.';

  @override
  String get workspaceEnvErrorCancelled => 'Installation was cancelled.';

  @override
  String get workspaceEnvErrorGeneric =>
      'Something went wrong installing the sandbox.';

  @override
  String get workspaceEnvChipInstall => 'Install sandbox';

  @override
  String workspaceEnvChipInstalling(int percent) {
    return 'Installing… $percent %';
  }

  @override
  String get workspaceEnvChipInstallingIndeterminate => 'Installing…';

  @override
  String get workspaceEnvChipError => 'Sandbox error';

  @override
  String get workspaceEnvChipRestart => 'Restart required';

  @override
  String get workspaceEnvNativeExplanation =>
      'On desktop, Kelivo uses your system shell instead of a Linux sandbox.';

  @override
  String workspaceEnvNativeShellPath(String path) {
    return 'Shell: $path';
  }

  @override
  String get workspaceEnvNativeShellApproval =>
      'The shell tool needs approval in Ask for approval mode.';

  @override
  String workspaceEnvDownloadProgress(
    String downloaded,
    String total,
    int percent,
  ) {
    return '$downloaded / $total MB ($percent%)';
  }

  @override
  String get workspaceEnvMirrorsFailed => 'Could not detect mirrors';

  @override
  String get workspaceEnvCategoryApt => 'APT';

  @override
  String get workspaceEnvCategoryApk => 'APK';

  @override
  String get workspaceEnvCategoryPip => 'pip';

  @override
  String get workspaceEnvCategoryNpm => 'npm';

  @override
  String get skillsTitle => 'Skills';

  @override
  String get skillsTab => 'Skills';

  @override
  String get skillsSearchHint => 'Search skills';

  @override
  String get skillsEmptyTitle => 'No skills yet';

  @override
  String get skillsEmptyBody =>
      'A skill is a folder with a SKILL.md file. Import markdown, a .md or .zip file, or a GitHub URL.';

  @override
  String get skillsEmptyFormat =>
      '---\nname: my-skill\ndescription: What this skill does\n---\n\n# Instructions';

  @override
  String get skillsImport => 'Import';

  @override
  String get skillsImportPaste => 'Paste markdown';

  @override
  String get skillsImportFile => 'From file';

  @override
  String get skillsImportGitHub => 'From GitHub';

  @override
  String get skillsImportPasteLabel => 'SKILL.md';

  @override
  String get skillsImportPasteHint => 'Paste a SKILL.md with YAML frontmatter';

  @override
  String get skillsImportGitHubLabel => 'GitHub URL';

  @override
  String get skillsImportGitHubHint =>
      'github.com/owner/repo or github.com/owner/repo/tree/ref/path';

  @override
  String get skillsImportConfirm => 'Import';

  @override
  String get skillsCancel => 'Cancel';

  @override
  String get skillsSave => 'Save';

  @override
  String skillsUsedCount(int count) {
    return 'used $count times';
  }

  @override
  String get skillsEnabled => 'Enabled';

  @override
  String get skillsBrowseFiles => 'Browse files';

  @override
  String get skillsEdit => 'Edit';

  @override
  String get skillsExport => 'Export';

  @override
  String get skillsDelete => 'Delete';

  @override
  String get skillsDeleteTitle => 'Delete this skill?';

  @override
  String skillsDeleteMessage(String name) {
    return 'Delete $name? This cannot be undone.';
  }

  @override
  String get skillsUseAll => 'Use all skills';

  @override
  String get skillsUseAllSubtitle =>
      'Every enabled skill is available to this assistant.';

  @override
  String get skillsDisabledHint =>
      'Enable this skill in Skills to use it here.';

  @override
  String get skillsOpenPage => 'Manage skills';

  @override
  String get skillsInheritAssistant => 'Inherit from assistant';

  @override
  String get skillsInheritAssistantSubtitle =>
      'Use the same skills as this conversation’s assistant.';

  @override
  String get skillsActiveLabel => 'Active';

  @override
  String get skillsSessionTitle => 'Skills for this chat';

  @override
  String get skillsEditTitle => 'Edit skill';

  @override
  String get skillsDetailKindLabel => 'Skill';

  @override
  String get skillsNoEnabled => 'No enabled skills';

  @override
  String get terminalTitle => 'Terminal';

  @override
  String get terminalOpenInSystem => 'Open in system terminal';

  @override
  String get terminalHostDirectory => 'Host directory';

  @override
  String get terminalBindWorkspaceFirst => 'Bind a workspace first';

  @override
  String get terminalNotAvailable => 'Not available';

  @override
  String get terminalRuntimeUnavailable => 'Terminal environment is not ready';

  @override
  String get terminalRename => 'Rename';

  @override
  String get terminalClose => 'Close';

  @override
  String get terminalClear => 'Clear';

  @override
  String get terminalCloseSession => 'Close session';

  @override
  String get terminalCopy => 'Copy';

  @override
  String get terminalPaste => 'Paste';

  @override
  String get terminalNewSession => 'New session';

  @override
  String get terminalMore => 'More';

  @override
  String get terminalNameLabel => 'Name';

  @override
  String get terminalCancel => 'Cancel';

  @override
  String get terminalSave => 'Save';

  @override
  String get workspaceDeskMenuWorkspace => 'Workspace';

  @override
  String get workspaceDeskMenuSkills => 'Skills';

  @override
  String get workspaceDeskBarTitle => 'Workspace';

  @override
  String get workspaceDeskBarNoWorkspace => 'No workspace';

  @override
  String get workspaceDeskBarEmptyHint =>
      'Bind a workspace from the toolbar to browse files here';

  @override
  String get workspaceDeskBarToggle => 'Workspace files';

  @override
  String get workspaceDeskOpenSystemTerminal => 'Open in system terminal';

  @override
  String get workspaceDeskReveal => 'Reveal in file manager';

  @override
  String get workspaceDeskBarClose => 'Close workspace bar';

  @override
  String get workspaceEntryBind => 'Bind workspace';

  @override
  String get workspaceEntryUnbind => 'Unbind';

  @override
  String get workspaceEntryChange => 'Change';

  @override
  String get workspaceEntrySetAssistantDefault => 'Set as assistant default';

  @override
  String get workspaceEntryLocked => 'Locked';

  @override
  String get workspaceEntryChangeConfirmTitle => 'Change workspace?';

  @override
  String get workspaceEntryUnbindConfirmTitle => 'Unbind?';

  @override
  String get workspaceEntryChangeConfirmBody =>
      'This conversation has already used workspace tools. File links in earlier messages may no longer work.';

  @override
  String get workspaceEntryCwd => 'Working directory';

  @override
  String get workspaceEntryCwdHint => 'Relative to the workspace root';

  @override
  String get workspaceEntryCwdInvalid =>
      'That path is invalid or leaves the workspace';

  @override
  String get workspaceEntryCwdMissing => 'That directory does not exist';

  @override
  String get workspaceEntryCwdCreate => 'Create it';

  @override
  String get workspaceEntryFiles => 'Files';

  @override
  String get workspaceEntryTerminal => 'Terminal';

  @override
  String get workspaceEntryOpenSystemTerminal => 'Open in system terminal';

  @override
  String get workspaceEntryReveal => 'Reveal in file manager';

  @override
  String get workspaceEntrySessionSkills => 'Skills';

  @override
  String get workspaceEntryEnvironment => 'Environment';

  @override
  String get workspaceEntryManage => 'Manage workspaces';

  @override
  String get workspaceEntryCreate => 'Create new workspace…';

  @override
  String get workspaceEntryDefaultWorkspace => 'Default workspace';

  @override
  String get workspaceEntryDefaultWorkspaceSubtitle =>
      'New conversations use this workspace. Existing conversations stay unchanged.';

  @override
  String get workspaceEntryDefaultWorkspaceUnset => 'Not set';

  @override
  String get workspaceEntryDefaultWorkspaceAutomaticSubtitle =>
      'The first workspace you bind to a conversation will be remembered for new conversations.';

  @override
  String workspaceBindingRememberedDefault(String assistant) {
    return 'Remembered as the default workspace for “$assistant”. New conversations will use it.';
  }

  @override
  String workspaceBindingSuggestDefault(String assistant) {
    return 'Use this workspace for future conversations with “$assistant” too?';
  }

  @override
  String get workspaceBindingUndoDefault => 'Undo';

  @override
  String get workspaceBindingUseAsDefault => 'Set as default';

  @override
  String get workspaceEntryNone => 'None';

  @override
  String get workspaceEntryStartConversationFirst =>
      'Start a conversation first';

  @override
  String get workspaceEntryTooltip => 'Workspace';

  @override
  String get workspaceEntryPickerTitle => 'Choose a workspace';

  @override
  String get settingsPageWorkspace => 'Workspace & environment';

  @override
  String get settingsPageSkills => 'Skills';

  @override
  String get commonClose => 'Close';

  @override
  String get terminalCopyAllOutput => 'Copy all output';

  @override
  String get terminalFontDecrease => 'Font size −';

  @override
  String get terminalFontIncrease => 'Font size +';

  @override
  String get terminalCloseSessionConfirmMessage =>
      'This session is still running. Closing it will end the process.';

  @override
  String get terminalCopiedAll => 'Copied all output';

  @override
  String get terminalConfirm => 'Confirm';

  @override
  String terminalExitCode(int code) {
    return 'exit $code';
  }

  @override
  String get workspaceMgmtNewWorkspace => 'New workspace';

  @override
  String get workspaceMgmtEmptyHint =>
      'Create a workspace to keep project files together.';

  @override
  String get workspaceMgmtKindManagedTitle => 'Managed workspace';

  @override
  String get workspaceMgmtKindManagedSubtitle =>
      'App-managed folder, sandbox read/write';

  @override
  String get workspaceMgmtKindLinkedTitle => 'Linked folder';

  @override
  String get workspaceMgmtKindLinkedSubtitle => 'Use a folder on this computer';

  @override
  String get workspaceMgmtImportFromFolder => 'Import from folder';

  @override
  String get workspaceMgmtImportFromFolderSubtitle =>
      'Copy a folder into a new managed workspace';

  @override
  String get workspaceMgmtKindSection => 'Type';

  @override
  String get workspaceMgmtCreate => 'Create';

  @override
  String get workspaceMgmtShellApprovalSubtitle => 'Ask before each command';

  @override
  String get workspaceMgmtDefaultCwdRoot => '/';

  @override
  String get workspaceMgmtPickCwdTitle => 'Default working directory';

  @override
  String get workspaceMgmtFolderPickerUnavailable =>
      'Folder picker is not available.';

  @override
  String get workspaceMgmtImportProgressTitle => 'Importing folder';

  @override
  String get workspaceMgmtImportProgressPhase => 'Copying files…';

  @override
  String get workspaceMgmtImportFailed => 'Could not import that folder.';

  @override
  String workspaceMgmtImportDone(String name) {
    return 'Imported $name';
  }

  @override
  String get workspaceMgmtLastUsedJustNow => 'just now';

  @override
  String workspaceMgmtLastUsedMinutesAgo(int n) {
    return '$n min ago';
  }

  @override
  String workspaceMgmtLastUsedHoursAgo(int n) {
    return '$n hr ago';
  }

  @override
  String workspaceMgmtLastUsedDaysAgo(int n) {
    return '$n d ago';
  }

  @override
  String workspaceMgmtRowDetail(String kind, String when) {
    return '$kind · Last used $when';
  }

  @override
  String workspaceMgmtRowDetailNever(String kind) {
    return '$kind · Never used';
  }

  @override
  String get workspacePreviewBack => 'Back';

  @override
  String get workspacePreviewWrap => 'Wrap lines';

  @override
  String get workspacePreviewFontDecrease => 'Smaller text';

  @override
  String get workspacePreviewFontIncrease => 'Larger text';

  @override
  String get workspacePreviewCopy => 'Copy';

  @override
  String get workspacePreviewRetry => 'Retry';

  @override
  String get workspacePreviewLoadError => 'Couldn’t load this file.';

  @override
  String get workspacePreviewRevealInFinder => 'Show in Finder';

  @override
  String get workspacePreviewOpenInSystemApp => 'Open with system app';

  @override
  String get workspacePreviewOpenInBrowser => 'Open in browser';

  @override
  String get workspacePreviewTable => 'Table';

  @override
  String get workspacePreviewPlainLanguage => 'Code';

  @override
  String get workspacePreviewOpen => 'Open';

  @override
  String get workspacePreviewRevealFailed =>
      'Couldn’t show this file in the file manager.';

  @override
  String get workspacePreviewEmptyTable => 'This table is empty.';

  @override
  String get workspaceFilesNew => 'New';

  @override
  String get workspaceFilesFoldersFirst => 'Folders first';

  @override
  String get workspaceFilesSelectDirectory => 'Select this folder';

  @override
  String get workspaceFilesEmptyHint => 'Use New or Import to add files';

  @override
  String get workspaceFilesEmptyAttachments => 'No attachments yet';

  @override
  String get workspaceFilesEmptyOutputs =>
      'The assistant hasn’t produced any files yet';

  @override
  String get workspaceFilesMoveTo => 'Move to…';

  @override
  String workspaceFilesItemCount(int count) {
    return '$count items';
  }

  @override
  String get skillsImportTooltip => 'Import skill';

  @override
  String get skillsImportPasteSubtitle =>
      'Paste SKILL.md with YAML frontmatter';

  @override
  String get skillsImportFileSubtitle => 'Choose a .md or .zip file';

  @override
  String get skillsImportGitHubSubtitle => 'Import SKILL.md from a repository';

  @override
  String get skillsImportResolving => 'Resolving repository…';

  @override
  String get skillsImportDownloading => 'Downloading…';

  @override
  String get skillsImportExtracting => 'Extracting…';

  @override
  String get skillsImportInstalling => 'Installing…';

  @override
  String get skillsImportGitHubRepoLabel => 'Repository URL';

  @override
  String get skillsImportGitHubUrlHint =>
      'https://github.com/owner/repo or owner/repo[/path]';

  @override
  String get skillsImportGitHubHelp =>
      'SKILL.md at the repo root or in a subdirectory is supported.';

  @override
  String get skillsEmptyHint =>
      'A skill is a SKILL.md with frontmatter. After import, the assistant can use it on demand.';

  @override
  String get skillsMoreActions => 'More';

  @override
  String get skillsSearchClear => 'Clear';

  @override
  String get skillsSessionEmpty =>
      'No enabled skills yet. Enable skills in the library first.';

  @override
  String get workspaceToolRunning => 'Running';

  @override
  String workspaceToolExitCode(int code) {
    return 'exit code $code';
  }

  @override
  String get workspaceToolAwaitingApproval => 'Awaiting approval';

  @override
  String get workspaceToolCompleted => 'Done';

  @override
  String workspaceToolLines(int count) {
    return '$count lines';
  }

  @override
  String workspaceToolItems(int count) {
    return '$count items';
  }

  @override
  String workspaceToolFileMatches(int count) {
    return '$count matches';
  }

  @override
  String workspaceToolContentMatches(int count) {
    return '$count matches';
  }

  @override
  String get workspaceToolExpand => 'Expand';

  @override
  String get workspaceToolSectionCommand => 'Command';

  @override
  String get workspaceToolSectionPath => 'Path';

  @override
  String get workspaceToolSectionPattern => 'Pattern';

  @override
  String get workspaceToolSectionOutput => 'Output';

  @override
  String get workspaceToolSectionDiff => 'Diff';

  @override
  String get workspaceToolSectionError => 'Error';

  @override
  String get workspaceToolSavedOutput => 'Full output saved';

  @override
  String get workspaceToolApprove => 'Allow';

  @override
  String get workspaceToolDeny => 'Deny';

  @override
  String get workspaceToolCopy => 'Copy';

  @override
  String get workspaceEnvEngineLocalShell => 'Local shell';

  @override
  String get workspaceEnvInstallEnvironment => 'Install environment';

  @override
  String get workspaceEnvInstallDescription =>
      'Install a Linux environment to run tools in a sandbox.';

  @override
  String get workspaceEnvStatusLabel => 'Status';

  @override
  String get workspaceEnvStatusInstalled => 'Installed';

  @override
  String get workspaceEnvSizeLabel => 'Size';

  @override
  String get workspaceEnvPathLabel => 'Path';

  @override
  String get workspaceEnvInstalledAtLabel => 'Installed';

  @override
  String get workspaceEnvArchLabel => 'Architecture';

  @override
  String workspaceEnvArchVersion(String arch, String version) {
    return '$arch · $version';
  }

  @override
  String get workspaceEnvBrowseSection => 'Browse';

  @override
  String get workspaceEnvBrowseFiles => 'Browse file system';

  @override
  String get workspaceEnvBrowseFilesDetail =>
      'View the full directory tree inside the sandbox';

  @override
  String get workspaceEnvDetectFastMirrors => 'Detect fast mirrors';

  @override
  String get workspaceEnvActionsSection => 'Actions';

  @override
  String get workspaceEnvInfoSection => 'Info';

  @override
  String get workspaceEnvInfoBody =>
      'The environment is a Linux root filesystem used by the sandbox. Workspaces are stored separately and are not deleted when you reset. Files live in the extracted rootfs on this device.';

  @override
  String get workspaceEnvRepairDetail => 'Re-verify and patch files';

  @override
  String get workspaceEnvUpdateCurrent => 'You\'re up to date';

  @override
  String workspaceEnvUpdateAvailableShort(String version) {
    return 'Update available: $version';
  }

  @override
  String get workspaceEnvResetConfirmMessage =>
      'This will delete the entire Linux environment and any packages installed in it. Workspace files are not affected.';

  @override
  String get workspaceEnvRestartDoneBanner =>
      'Reset finished. Restart the app to complete installation.';

  @override
  String get workspaceEnvPathCopied => 'Path copied';

  @override
  String get workspaceEnvUseMirrorSubtitle =>
      'Write the selected mirror into the sandbox';

  @override
  String get workspaceEnvRegionGlobal => 'Global';

  @override
  String get workspaceEnvRegionChina => 'China';

  @override
  String get workspaceEnvRegionEurope => 'Europe';

  @override
  String get workspaceEnvRegionAsia => 'Asia';

  @override
  String get workspaceEnvMirrorTimeout => 'Timeout';

  @override
  String get workspaceEnvSpeedTest => 'Test speed';

  @override
  String get workspaceEnvApplySuccess => 'Mirror applied';

  @override
  String get workspaceEnvApplyFailed => 'Could not apply mirror';

  @override
  String get workspaceEnvRestoreSuccess => 'Official source restored';

  @override
  String get workspaceEnvMirrorsTested => 'Fastest mirrors applied';

  @override
  String get workspaceEnvRelativeJustNow => 'Just now';

  @override
  String workspaceEnvRelativeMinutesAgo(int count) {
    return '${count}m ago';
  }

  @override
  String workspaceEnvRelativeHoursAgo(int count) {
    return '${count}h ago';
  }

  @override
  String workspaceEnvRelativeDaysAgo(int count) {
    return '${count}d ago';
  }

  @override
  String workspaceEnvDownloadLine(
    String downloaded,
    String total,
    String phase,
  ) {
    return '$downloaded / $total · $phase';
  }

  @override
  String get workspaceEnvNativeUnsandboxed =>
      'Commands run on this computer without a sandbox and need approval unless this chat has full access.';

  @override
  String get workspaceEnvRootfsTitle => '/';

  @override
  String get workspaceEnvBrowserUnavailable =>
      'The sandbox file system is not available.';

  @override
  String get workspaceEnvMirrorNameOfficial => 'Official';

  @override
  String get workspaceEnvMirrorNameOfficialCdn => 'Official CDN';

  @override
  String get workspaceEnvMirrorNameOfficialPypi => 'Official PyPI';

  @override
  String get workspaceEnvMirrorNameOfficialNpm => 'Official npm';

  @override
  String get workspaceEnvMirrorNameTuna => 'Tsinghua TUNA';

  @override
  String get workspaceEnvMirrorNameAlibaba => 'Alibaba';

  @override
  String get workspaceEnvMirrorNameUstc => 'USTC';

  @override
  String get workspaceEnvMirrorNameHuawei => 'Huawei';

  @override
  String get workspaceEnvMirrorNameTencent => 'Tencent';

  @override
  String get workspaceEnvMirrorNameNetease => 'NetEase';

  @override
  String get workspaceEnvMirrorNameLeaseweb => 'LEASEWEB UK';

  @override
  String get workspaceEnvMirrorNameRwth => 'RWTH Germany';

  @override
  String get workspaceEnvMirrorNameJaist => 'JAIST Japan';

  @override
  String get workspaceEnvMirrorNameKakao => 'Kakao Korea';

  @override
  String get workspaceEnvMirrorNameNpmmirror => 'npmmirror';

  @override
  String workspaceEnvSelectionNamed(String name, String region) {
    return '$name · $region';
  }

  @override
  String get workspaceFilesEmptyPickerHint =>
      'Use New folder to add a subfolder';

  @override
  String get skillsDetailBodyEmpty => 'No skill body yet';

  @override
  String skillsDetailBodyTooLarge(String size) {
    return 'This file is too large to preview ($size).';
  }

  @override
  String get workspaceEnvSizeTimeout => 'Timed out';

  @override
  String get workspaceEnvInfoCopied => 'Environment info copied';

  @override
  String get workspacePreviewEmptyFile => 'This file is empty';

  @override
  String get workspacePreviewEmptyHint => 'There\'s nothing to preview.';

  @override
  String get workspacePreviewRevealInExplorer => 'Show in File Explorer';

  @override
  String get workspacePreviewRevealInFileManager => 'Show in Files';

  @override
  String workspaceBindingSetAssistantDefault(String assistant) {
    return 'Set as default workspace for “$assistant”';
  }

  @override
  String get storageSpaceCategoryWorkspaceFiles => 'Workspace files';

  @override
  String get storageSpaceCategoryWorkspaceFilesHint =>
      'Files stored in managed workspaces.';

  @override
  String get storageSpaceCategorySandboxEnvironment => 'Sandbox environment';

  @override
  String get storageSpaceCategorySandboxEnvironmentHint =>
      'Sandbox install and root filesystem.';

  @override
  String get storageSpaceCategorySkills => 'Skills';

  @override
  String get storageSpaceCategorySkillsHint => 'Installed skill files.';

  @override
  String get storageSpaceCategorySessionFiles => 'Conversation files';

  @override
  String get storageSpaceCategorySessionFilesHint =>
      'Workspace conversation attachments and outputs. Ordinary chat uploads are listed in Images and Files.';

  @override
  String get storageSpaceManageSkills => 'Manage skills';

  @override
  String get storageSessionFilesCleanOrphans =>
      'Clean empty and orphaned folders';

  @override
  String storageSessionFilesCleanOrphansHint(String size) {
    return 'Remove empty conversation folders and folders with no conversation or remaining references. Orphaned files occupy $size.';
  }

  @override
  String get workspaceDesktopFolderPath => 'Folder path';

  @override
  String get workspaceDesktopFolderMissing =>
      'Choose an existing folder or enter its absolute path.';

  @override
  String get workspaceDesktopManagedHint =>
      'Kelivo creates and manages a folder for this project.';

  @override
  String get workspaceDesktopHostHint =>
      'Files and commands use this computer.';

  @override
  String get workspaceDesktopSearch => 'Search workspaces';

  @override
  String get workspaceDesktopNoResults => 'No matching workspaces';

  @override
  String get workspaceEnvDependencies => 'Environment presets';

  @override
  String get workspaceEnvDependenciesDetail =>
      'Install tools in the shared sandbox. All workspaces can use them.';

  @override
  String get workspaceEnvDependencyPython =>
      'Python, pip and virtual environments';

  @override
  String get workspaceEnvDependencyNode => 'Node.js and npm';

  @override
  String get workspaceEnvDependencyGit =>
      'Clone repositories and manage versions';

  @override
  String get workspaceEnvDependencySsh => 'SSH, SCP, SFTP and key generation';

  @override
  String get workspaceEnvDependencyNetwork => 'Network tools';

  @override
  String get workspaceEnvDependencyArchive => 'Archive tools';

  @override
  String get workspaceEnvDependencyInstalled => 'Installed';

  @override
  String get workspaceEnvDependencyUnknown => 'Not checked';

  @override
  String get workspaceEnvDependencyChecking => 'Checking tools…';

  @override
  String get workspaceEnvDependencyInstalling => 'Installing…';

  @override
  String get workspaceEnvDependencyCheckFailed =>
      'Could not check tools. Tap refresh to try again.';

  @override
  String get workspaceEnvDependencyInstallFailed =>
      'Installation did not finish. Check the log or change the package source, then retry.';

  @override
  String get workspaceEnvDependencyLog => 'Installation log';

  @override
  String get workspaceEnvDependencyRefresh => 'Refresh tool status';

  @override
  String get workspaceEnvDependencyReadyFirst =>
      'Install the sandbox first to add these tools.';

  @override
  String get workspaceEnvDependencySources => 'Package sources';

  @override
  String get workspaceEnvDependencySourcesDetail =>
      'Installation uses the selected apt/apk source. pip and npm sources apply to packages you install later.';

  @override
  String get workspaceEnvDownloadSource => 'Sandbox download source';

  @override
  String get workspaceEnvDownloadAutomatic => 'Auto-select fastest';

  @override
  String get workspaceEnvDownloadAutomaticDetail =>
      'Test the official source and built-in mirrors before downloading.';

  @override
  String get workspaceEnvDownloadCustom => 'Custom URL';

  @override
  String get workspaceEnvDownloadCustomHint =>
      'https://example.com/ubuntu-base/releases/24.04/release/';

  @override
  String get workspaceEnvDownloadCustomDetail =>
      'Enter a release directory or a complete archive URL. The archive must match the selected system, version, and device architecture.';

  @override
  String get workspaceEnvDownloadInvalidUrl =>
      'Enter a valid HTTP or HTTPS URL.';

  @override
  String get workspaceEnvDownloadVerified =>
      'Downloads are verified against the selected image’s official SHA-256. Package sources are configured separately.';

  @override
  String get workspaceEnvDownloadStart => 'Download and install';

  @override
  String get workspaceEnvDownloadSave => 'Save source';

  @override
  String get workspaceToolsTitle => 'Tools';

  @override
  String get workspaceToolsDescription =>
      'Choose which tools conversations can use in this workspace. Changes are saved automatically.';

  @override
  String get workspaceToolHelpShell =>
      'Run commands in the workspace environment.';

  @override
  String get workspaceToolHelpRead =>
      'Read files with line numbers and paging.';

  @override
  String get workspaceToolHelpViewImage =>
      'Let the model inspect workspace images or images at public URLs.';

  @override
  String get workspaceToolHelpWrite =>
      'Create files or overwrite their contents.';

  @override
  String get workspaceToolHelpEdit =>
      'Replace specific text in an existing file.';

  @override
  String get workspaceToolHelpList => 'Browse directories and their entries.';

  @override
  String get workspaceToolHelpGlob => 'Find files by name or path pattern.';

  @override
  String get workspaceToolHelpGrep => 'Search text inside files.';

  @override
  String get workspaceEnvVariablesTitle => 'Environment variables';

  @override
  String get workspaceEnvVariablesEntryDetail =>
      'Variables for commands, with output privacy controls';

  @override
  String get workspaceEnvVariablesEmpty =>
      'No variables yet. Add API keys or other configuration for your tools.';

  @override
  String get workspaceEnvVariablesScope =>
      'Shared by all workspaces. Changes apply to new Agent commands and new in-app terminal sessions; reopen existing sessions to apply them. External system terminals keep their own environment.';

  @override
  String get workspaceEnvPrivacyMode => 'Privacy mode';

  @override
  String get workspaceEnvPrivacyDetail =>
      'Commands can use the real values. Before workspace tool output is sent to the model, matching values of at least 5 characters are replaced with [REDACTED]. Local logs remain unchanged. Shorter values are not masked, to avoid replacing common flags and numbers.';

  @override
  String get workspaceEnvVariableAdd => 'Add variable';

  @override
  String get workspaceEnvVariableEdit => 'Edit variable';

  @override
  String get workspaceEnvVariableName => 'Name';

  @override
  String get workspaceEnvVariableValue => 'Value';

  @override
  String get workspaceEnvVariableNote => 'Note (optional)';

  @override
  String get workspaceEnvVariableNameHint =>
      'Use letters, digits and underscores; do not start with a digit. Names are case-sensitive. Reference variables in commands with \$NAME.';

  @override
  String get workspaceEnvVariableInvalidName => 'Enter a valid variable name.';

  @override
  String get workspaceEnvVariableInvalidValue =>
      'Enter a nonempty value without NUL characters.';

  @override
  String get workspaceEnvVariableDuplicate =>
      'A variable with this name already exists.';

  @override
  String get workspaceEnvVariablesSaveFailed =>
      'Could not save the environment settings. Please try again.';

  @override
  String get incomingShareTitle => 'Shared content';

  @override
  String get incomingShareReplaceDraft =>
      'There is unsent content in the input box. Replace it with the shared content in a new chat?';

  @override
  String get incomingShareFailed =>
      'Some shared content could not be imported. Check file access and available storage. Up to 32 files can be shared at once.';

  @override
  String get incomingShareImporting => 'Importing';

  @override
  String get incomingShareMoveTo => 'Move to…';

  @override
  String get incomingShareNewChat => 'New conversation';

  @override
  String get incomingShareMoveHint =>
      'Move this draft and its attachments to another conversation. Nothing will be sent automatically.';

  @override
  String get incomingShareNoConversations => 'No matching conversations';

  @override
  String get chatInputBarRemoveAttachment => 'Remove attachment';

  @override
  String get incomingShareMoveFailed =>
      'Could not switch conversations. Your draft has been kept.';

  @override
  String attachmentEncodingUnrecognized(String name) {
    return 'Couldn’t recognize the text encoding of “$name”. Save it as UTF-8 and send it again.';
  }

  @override
  String get attachmentEncodingUnrecognizedShort => 'Encoding unrecognized';

  @override
  String attachmentNotText(String name) {
    return '“$name” isn’t a text file, so it can’t be used here.';
  }

  @override
  String get attachmentNotTextShort => 'Not a text file';

  @override
  String attachmentTruncatedNotice(int count) {
    return 'This file is too large, so only the first $count characters were read. Split it and send again if you need the rest.';
  }

  @override
  String get attachmentTruncatedCard => 'Only the beginning will be sent';

  @override
  String attachmentDocumentTooLarge(String name) {
    return '“$name” is too large to read in a regular chat.';
  }

  @override
  String get attachmentDocumentTooLargeShort => 'File too large';

  @override
  String attachmentRequiresWorkspace(String name) {
    return 'To use “$name”, bind a workspace and enable file tools, or move this draft to a conversation with a workspace. This file cannot be read directly in a regular chat.';
  }

  @override
  String get storageSessionFilesUnlinked => 'Unlinked conversation';

  @override
  String get workspaceExternalMount => 'Mount external folder';

  @override
  String get workspaceExternalMountSubtitle =>
      'Selected folders are mounted at /mounts/<name> and shared across workspaces. AI tools, Shell and the file browser can access them. Up to 10 folders.';

  @override
  String get workspaceExternalStorageTitle => 'Allow file access';

  @override
  String get workspaceExternalStorageMessage =>
      'To read and write external folders in the workspace and Shell, allow Kelivo to manage files in Android settings. On Android 11 or later, enable All files access. Then select an on-device folder to mount.';

  @override
  String get workspaceExternalGrantAccess => 'Grant access';

  @override
  String get workspaceExternalLocalOnly =>
      'Android can mount on-device folders only. This document provider does not expose a local folder to Shell.';

  @override
  String get workspaceExternalUnavailable =>
      'The external folder is unavailable. Check its storage connection and permissions, then select the folder again to restore access.';

  @override
  String get workspaceExternalReconnect => 'Select folder again';

  @override
  String get workspaceMountAdd => 'Add folder';

  @override
  String get workspaceMountEdit => 'Edit mount';

  @override
  String get workspaceMountEmpty => 'No mounted folders';

  @override
  String get workspaceMountReadOnly => 'Read-only';

  @override
  String get workspaceMountReadWrite => 'Read-write';

  @override
  String get workspaceMountAllowWrite => 'Allow writes';

  @override
  String get workspaceMountPermissionsHint =>
      'AI file tools and the file browser respect this setting. Shell guards cover common file commands; arbitrary scripts may bypass them. Saving mount changes stops running commands and terminal sessions.';

  @override
  String get workspaceMountBrowse => 'Browse files';

  @override
  String get workspaceMountUnmount => 'Unmount';

  @override
  String get workspaceMountUnmountMessage =>
      'Remove this mount? The original folder and its files will be kept.';

  @override
  String get workspaceMountInactive => 'Unavailable — select the folder again';

  @override
  String get workspaceMountInvalidName =>
      'Use a name of up to 64 characters without slashes, colons or control characters. Do not use . or ..';

  @override
  String get workspaceMountDuplicate =>
      'A mount with this name already exists.';

  @override
  String get workspaceMountLimit =>
      'Up to 10 folders can be mounted. Remove a mount before adding another.';

  @override
  String get workspaceMountOverlap =>
      'This folder overlaps an existing mount. Choose a different folder so permissions remain unambiguous.';

  @override
  String get workspaceMountTargetOccupied =>
      'A mount target under /mounts already contains local files. Choose a different mount name or move those files first. No files were removed.';

  @override
  String get workspaceEnvSystemImage => 'System image';

  @override
  String get workspaceEnvDistribution => 'Distribution';

  @override
  String get workspaceEnvSystemVersion => 'Version';

  @override
  String get workspaceEnvLocalImage => 'Local image';

  @override
  String get workspaceEnvChooseImage => 'Choose rootfs archive';

  @override
  String get workspaceEnvLocalImageHint =>
      'Import a root filesystem archive (.tar.gz, .tar.xz, or .tar), not an ISO or a disk image. It must match this device’s CPU architecture and contain /bin/sh. The system and version are detected after extraction.';

  @override
  String get workspaceEnvImportImage => 'Import image';

  @override
  String get workspaceEnvInvalidImage =>
      'Select a valid rootfs archive for this device. It must contain an executable /bin/sh with the matching CPU architecture.';

  @override
  String get workspaceEnvReplaceSystem => 'Replace system';

  @override
  String get workspaceEnvReplaceSystemHint =>
      'This replaces installed packages and files inside the current environment and stops its commands and terminal sessions. Workspaces, chat files, and external folders are kept. If preparing the new image fails, the current environment is preserved.';

  @override
  String get workspaceEnvProotOptions => 'PRoot options';

  @override
  String get workspaceEnvShellPath => 'Shell path';

  @override
  String get workspaceEnvShellAutomatic => 'Automatic';

  @override
  String get workspaceEnvShellHint =>
      'Leave empty to use /bin/bash when available, otherwise /bin/sh. A custom shell must use an absolute path inside the environment.';

  @override
  String get workspaceEnvProotArguments => 'Extra PRoot arguments';

  @override
  String get workspaceEnvProotArgumentsHint =>
      'One argument per line, without shell quotes. For example, put -k and 5.10.0 on separate lines, or use --kernel-release=5.10.0. Changes apply to new commands and terminal sessions.';

  @override
  String get workspaceEnvProotInvalid =>
      'Enter a valid absolute shell path and one PRoot argument per line.';

  @override
  String get workspaceFileMissing => 'File no longer exists';

  @override
  String get workspaceFilePreviewUnavailable => 'Preview unavailable';

  @override
  String get workspaceToolRelatedFiles => 'Related files';

  @override
  String get workspaceToolFilesTruncated => 'Only some files are listed.';

  @override
  String get displaySettingsPageShowProducedFilesTitle =>
      'Show Files Below Replies';

  @override
  String get displaySettingsPageShowProducedFilesSubtitle =>
      'Show files created or modified by tools below replies.';

  @override
  String get defaultModelPagePerChatModelTitle => 'Per-Chat Model';

  @override
  String get defaultModelPagePerChatModelSubtitle =>
      'On: picking a model in a chat applies to that chat only. Off: it becomes the current assistant\'s model, so every chat using that assistant follows it.';

  @override
  String get googleFontsTitle => 'Google Fonts';

  @override
  String get googleFontsRefresh => 'Refresh font list';

  @override
  String get googleFontsSearchHint => 'Search fonts or languages';

  @override
  String get googleFontsHint =>
      'Download a regular font to preview and apply it. Installed fonts work offline. Catalog: Expo Google Fonts; downloads: Google Fonts.';

  @override
  String get googleFontsNoResults => 'No matching fonts';

  @override
  String get googleFontsFailed =>
      'Could not load, download, or apply the font. Check your connection and try again.';

  @override
  String get googleFontsDownloading => 'Downloading font…';

  @override
  String get googleFontsPreview => 'The quick brown fox 0123456789 · 字体预览';

  @override
  String get googleFontsLicense => 'Font license';

  @override
  String get assistantEditLocationPermissionSettingsMessage =>
      'Location permission is blocked. Allow location access in system settings, then turn this tool on again.';

  @override
  String get healthDataSettingsCategoryReproductive => 'Reproductive health';

  @override
  String get healthDataSettingsTypeMenstrualFlowTitle => 'Menstrual flow';

  @override
  String get healthDataSettingsTypeMenstrualFlowSubtitle =>
      'Recorded menstrual flow and cycle starts in the past 90 days';

  @override
  String get assistantEditGradientBackgroundTitle => 'Gradient background';

  @override
  String get assistantEditGradientStaticTitle => 'Static mode';

  @override
  String get assistantEditGradientStaticDescription =>
      'Saves power during long chats and streaming.';

  @override
  String get assistantEditGradientHorizontal => 'Horizontal position';

  @override
  String get assistantEditGradientVertical => 'Vertical position';

  @override
  String get assistantEditGradientPreview => 'Preview';

  @override
  String get assistantEditGradientNextFrame => 'Another frame';

  @override
  String get backgroundSettingsTitle => 'Background tasks';

  @override
  String get backgroundTaskTitle => 'Kelivo task';

  @override
  String get backgroundCompleted => 'Generation complete';

  @override
  String get backgroundFailed =>
      'Generation failed. Open the chat for details.';

  @override
  String get backgroundCancelled => 'Generation cancelled';

  @override
  String get backgroundInterrupted =>
      'Background generation was interrupted. Open the chat to continue.';

  @override
  String get backgroundRequesting => 'Connecting';

  @override
  String get backgroundGenerating => 'Generating reply';

  @override
  String get backgroundThinking => 'Thinking';

  @override
  String get backgroundToolRunning => 'Running tool';

  @override
  String get backgroundRetrying => 'Waiting to retry';

  @override
  String get backgroundWorking => 'Working';

  @override
  String get backgroundTasks => 'Tasks';

  @override
  String get backgroundStopTasks => 'Stop tasks';

  @override
  String get backgroundOpenChat => 'Open chat';

  @override
  String get backgroundAndroidEnabled => 'Background generation';

  @override
  String get backgroundAndroidEnabledDetail =>
      'Keep current tasks running when locked, in the background, or removed from recent apps. A system notification is required while tasks run.';

  @override
  String get backgroundIosEnabled => 'Enhanced background execution';

  @override
  String get backgroundIosEnabledDetail =>
      'Request time to finish current tasks. Enable location or silent audio separately for additional background support.';

  @override
  String get backgroundContinuedProcessing => 'Continued background processing';

  @override
  String get backgroundContinuedProcessingDetail =>
      'Ask iOS to keep chats and tool calls running when you leave the app. You can stop them from the system progress card. iOS decides how long they can run.';

  @override
  String get backgroundNotifications => 'Task notifications';

  @override
  String get backgroundNotificationsDetail =>
      'Notify when a task completes or fails outside the chat you are viewing. Does not control Android’s required ongoing notification.';

  @override
  String get backgroundPrivacy => 'Task status privacy';

  @override
  String get backgroundPrivacyDetail =>
      'Hide conversation titles and tool details in notifications and live status. Only generic status, task count and elapsed time are shown.';

  @override
  String get backgroundLiveActivities => 'Live Activities';

  @override
  String get backgroundLiveActivitiesDetail =>
      'Show current tasks on the Lock Screen and Dynamic Island. Availability and visibility depend on the system.';

  @override
  String get backgroundOverlay => 'Floating task status';

  @override
  String get backgroundOverlayDetail =>
      'Show a draggable task capsule over other apps. Tap it to open the chat; closing it only hides the capsule.';

  @override
  String get backgroundLiveUpdates => 'Live Updates';

  @override
  String get backgroundLiveUpdatesDetail =>
      'Use Android 16 Live Updates on supported devices. A promoted notification takes priority over the floating capsule.';

  @override
  String get backgroundLocation => 'Location-assisted execution';

  @override
  String get backgroundLocationDetail =>
      'Use coarse location updates during background tasks. Coordinates are not stored or sent to AI services. Requires enhanced background execution and location permission.';

  @override
  String get backgroundSilentAudio => 'Silent audio keep-alive';

  @override
  String get backgroundSilentAudioDetail =>
      'Play silent audio while background tasks run. Yields to recording and speech playback. Requires enhanced background execution; no microphone permission is needed.';

  @override
  String get backgroundSpeech => 'Background read-aloud';

  @override
  String get backgroundSpeechDetail =>
      'Continue system and network read-aloud when locked or in the background. When disabled, moving to the background pauses speech.';

  @override
  String get backgroundFinishVisibility => 'Completed status duration';

  @override
  String get backgroundFinishImmediately => 'Immediately dismiss';

  @override
  String get backgroundFinishOneMinute => '1 minute';

  @override
  String get backgroundFinishFiveMinutes => '5 minutes';

  @override
  String get backgroundFinishUntilForeground => 'Until returning to the app';

  @override
  String get backgroundFinishVisibilityDetail =>
      'Applies to the Android capsule and iOS Lock Screen completion card. Returning to the app clears completed status; the maximum is 15 minutes. Cancellation dismisses immediately.';

  @override
  String get backgroundOverlayIcon => 'Floating icon';

  @override
  String get backgroundIconDefault => 'Kelivo icon';

  @override
  String get backgroundIconImage => 'Choose image';

  @override
  String get backgroundIconEmoji => 'Choose Emoji';

  @override
  String get backgroundPermissionsTitle => 'Permissions and system settings';

  @override
  String get backgroundNotificationsPermission => 'Notification permission';

  @override
  String get backgroundBatteryOptimization => 'Battery optimization';

  @override
  String get backgroundBatteryOptimizationDetail =>
      'Allow unrestricted battery usage for more reliable background work.';

  @override
  String get backgroundAutostart => 'Autostart and background usage';

  @override
  String get backgroundAutostartDetail =>
      'Check your device’s autostart and background restrictions manually. Android does not provide a reliable permission query for these vendor settings.';

  @override
  String get backgroundLocationPermission => 'Location permission';

  @override
  String get backgroundLocationAlways => 'Allow location in the background';

  @override
  String get backgroundLocationAlwaysDetail =>
      'You can grant Always access for background location. Permission is requested only when you choose this action.';

  @override
  String get backgroundSystemSettings => 'App system settings';

  @override
  String get backgroundPermissionGranted => 'Allowed';

  @override
  String get backgroundPermissionDenied => 'Not allowed';

  @override
  String get backgroundPermissionLimited => 'While using the app';

  @override
  String get backgroundPermissionUnknown => 'Check manually';

  @override
  String get backgroundPermissionNotDetermined => 'Not requested';

  @override
  String get backgroundRuntimeTitle => 'Current status';

  @override
  String get backgroundRuntimeActive => 'Running';

  @override
  String get backgroundRuntimeIdle => 'Inactive';

  @override
  String get backgroundLocationActive => 'Background location';

  @override
  String get backgroundAudioActive => 'Silent audio';

  @override
  String get backgroundActivityActive => 'Live Activity';

  @override
  String get backgroundOverlayActive => 'Floating window';

  @override
  String get backgroundLastError => 'Last interruption or error';

  @override
  String get backgroundNoError => 'None recorded';

  @override
  String get backgroundUnsupported =>
      'Unavailable on this device or disabled in system settings';

  @override
  String get backgroundIosLimit =>
      'iOS controls background execution. Live Activities alone do not keep the app running. Force-quitting can stop generation and delay removal of live status until the app opens again.';

  @override
  String get backgroundAndroidLimit =>
      'Check notification, battery and vendor background settings if tasks stop. Force stop and system process termination can still interrupt generation.';

  @override
  String get backgroundStale =>
      'Status has not updated. Open the app to check.';

  @override
  String get backgroundIconError =>
      'Unable to import this image. Please choose another image.';

  @override
  String get backgroundNotificationChannels => 'Notification channels';

  @override
  String get backgroundCompletionChannel => 'Completion notification channel';

  @override
  String get backgroundOngoingChannel => 'Running task notification channel';

  @override
  String get backgroundOverlayAppearance => 'Floating window appearance';

  @override
  String get backgroundOverlayAppearanceDetail =>
      'Size, artwork, progress ring and visible content';

  @override
  String get backgroundOverlayPreviewHint =>
      'Drag to move · Tap to open chat · Hold to dismiss';

  @override
  String get backgroundOverlayCard => 'Card';

  @override
  String get backgroundOverlayCircle => 'Circular icon';

  @override
  String get backgroundOverlaySize => 'Size and shape';

  @override
  String get backgroundOverlayWidth => 'Width';

  @override
  String get backgroundOverlayHeight => 'Height';

  @override
  String get backgroundOverlayCornerRadius => 'Corner radius';

  @override
  String get backgroundOverlayIconSize => 'Icon size';

  @override
  String get backgroundOverlayProgressSize => 'Progress ring diameter';

  @override
  String get backgroundOverlayProgressStroke => 'Progress ring thickness';

  @override
  String get backgroundOverlayContent => 'Visible content';

  @override
  String get backgroundOverlayShowProgress => 'Show progress ring';

  @override
  String get backgroundOverlayShowTitle => 'Show title';

  @override
  String get backgroundOverlayShowSubtitle => 'Show subtitle';

  @override
  String get backgroundOverlayShowTime => 'Show elapsed time';

  @override
  String get backgroundOverlayShowClose => 'Show close button';

  @override
  String get backgroundOverlayShowBackground => 'Show background';

  @override
  String get backgroundOverlayShowBorder => 'Show border';

  @override
  String get backgroundOverlayReset => 'Restore default appearance';

  @override
  String get mcpStdioEnvironmentRequired =>
      'Install the workspace environment to use STDIO on mobile.';

  @override
  String get mcpArgumentsHint =>
      'Separate arguments with spaces; quote values containing spaces. Use \'\' for an empty argument.';

  @override
  String get mcpArgumentsInvalid =>
      'Check for an unclosed quote or trailing escape in arguments.';

  @override
  String get mcpImportEnvironment => 'Import from Environment';

  @override
  String get mcpEnvironmentEmpty =>
      'No environment variables. Add them in Environment settings.';

  @override
  String get mcpEnvironmentHint =>
      'Inherits environment variables. Import a variable to customize its value for this server.';

  @override
  String get mcpImportJson => 'Import JSON';

  @override
  String get mcpImportJsonHint =>
      'Paste a Claude Desktop or Cursor MCP configuration. Preview and add servers without replacing existing ones.';

  @override
  String get mcpImportPaste => 'Paste from Clipboard';

  @override
  String get mcpImportPreview => 'Preview';

  @override
  String get mcpImportConfirm => 'Import';

  @override
  String get startupRecoverySnapshotTitle => 'Recover from a local copy';

  @override
  String get startupRecoverySnapshotBody =>
      'Choose a snapshot on this device to recover your chats and settings, even when the database cannot open. Do not uninstall Kelivo: uninstalling also removes these snapshots.';

  @override
  String get startupRecoverySnapshotEmpty =>
      'No database snapshots were found on this device. Export your data before trying other recovery actions.';

  @override
  String get startupRecoverySnapshotButton => 'Choose a copy to recover';

  @override
  String startupRecoverySnapshotConfirm(String when) {
    return 'Restore chats and settings from $when? Changes made after this snapshot will not be included. Existing attachment files and the snapshot will be kept. Kelivo will restart to complete the restore.';
  }

  @override
  String startupRecoverySnapshotFailed(String reason) {
    return 'Could not prepare the snapshot restore: $reason';
  }

  @override
  String get startupRecoverySnapshotReady =>
      'The snapshot is ready. Restart Kelivo to complete the restore.';

  @override
  String get scheduledTasksTitle => 'Scheduled tasks';

  @override
  String get scheduledTasksDescription =>
      'Run tasks automatically at your chosen time: start a new chat, follow up, or run a question again.';

  @override
  String get scheduledTasksEmpty => 'Your day, on a schedule';

  @override
  String get scheduledTasksEmptyDetail =>
      'Add a task for a morning briefing, a daily review, or anything you want to run regularly.';

  @override
  String get scheduledTasksAdd => 'Add task';

  @override
  String get scheduledTasksEdit => 'Edit task';

  @override
  String get scheduledTasksName => 'Name';

  @override
  String get scheduledTasksNameHint => 'Morning briefing';

  @override
  String get scheduledTasksPrompt => 'Prompt';

  @override
  String get scheduledTasksPromptHint =>
      'What would you like your assistant to do?';

  @override
  String get scheduledTasksAssistant => 'Assistant';

  @override
  String get scheduledTasksChooseAssistant => 'Choose an assistant';

  @override
  String get scheduledTasksAssistantMissing => 'Assistant unavailable';

  @override
  String get scheduledTasksTime => 'Time';

  @override
  String get scheduledTasksTimeHint => '24-hour time, e.g. 08:00';

  @override
  String get scheduledTasksRepeat => 'Repeat';

  @override
  String get scheduledTasksEveryDay => 'Every day';

  @override
  String get scheduledTasksWeekdays => 'Weekdays';

  @override
  String get scheduledTasksEnabled => 'Enabled';

  @override
  String get scheduledTasksPermission => 'Alarms & reminders';

  @override
  String get scheduledTasksPermissionDetail =>
      'Allow exact alarms to run tasks at your chosen time. Enabled tasks will wait until permission is granted.';

  @override
  String get scheduledTasksPermissionAction => 'Allow';

  @override
  String get scheduledTasksReliability =>
      'Keep Kelivo unrestricted in battery settings for more reliable execution. Force stopping the app cancels alarms until you reopen it. Missed runs are skipped; tasks follow the device time zone.';

  @override
  String get scheduledTasksExecutionDetail =>
      'Results are saved in chats. A completion notification previews the reply and opens the conversation when tapped. Runs stop after 10 minutes or when user input or tool approval is needed.';

  @override
  String get scheduledTasksRunNow => 'Run now';

  @override
  String get scheduledTasksHistory => 'Run history';

  @override
  String get scheduledTasksNoRuns => 'No runs yet';

  @override
  String get scheduledTasksRunning => 'Running';

  @override
  String get scheduledTasksCompleted => 'Completed';

  @override
  String get scheduledTasksFailed => 'Failed';

  @override
  String get scheduledTasksInterrupted => 'Interrupted';

  @override
  String get scheduledTasksPaused => 'Paused';

  @override
  String get scheduledTasksWaitingPermission => 'Waiting for permission';

  @override
  String scheduledTasksNextRun(String time) {
    return 'Next: $time';
  }

  @override
  String get scheduledTasksDelete => 'Delete task';

  @override
  String get scheduledTasksDeleteDetail =>
      'Delete this schedule and its run history? Conversations already created will be kept.';

  @override
  String get scheduledTasksSave => 'Save';

  @override
  String get scheduledTasksCancel => 'Cancel';

  @override
  String get scheduledTasksInvalid =>
      'Enter a name, prompt and assistant, and select at least one day for a custom schedule.';

  @override
  String get scheduledTasksLoading => 'Loading…';

  @override
  String get scheduledTasksOpenChat => 'View conversation';

  @override
  String get scheduledTasksNeedsInput =>
      'Stopped because user input or tool approval was required. Open the conversation to continue.';

  @override
  String get scheduledTasksTimeout => 'The execution time limit was reached.';

  @override
  String get scheduledTasksProcessTerminated =>
      'Android stopped the previous run.';

  @override
  String get scheduledTasksOnce => 'Once';

  @override
  String get scheduledTasksCustom => 'Custom';

  @override
  String get scheduledTasksExecution => 'Task';

  @override
  String get scheduledTasksMode => 'Action';

  @override
  String get scheduledTasksNewChat => 'New chat';

  @override
  String get scheduledTasksFollowUp => 'Follow up';

  @override
  String get scheduledTasksRegenerate => 'Run again';

  @override
  String get scheduledTasksChat => 'Conversation';

  @override
  String get scheduledTasksChooseChat => 'Choose a conversation';

  @override
  String get scheduledTasksMessage => 'Question to run again';

  @override
  String get scheduledTasksChooseMessage => 'Choose a question';

  @override
  String get scheduledTasksAttachmentMessage => 'Message with attachments';

  @override
  String get scheduledTasksModel => 'Model';

  @override
  String get scheduledTasksChooseModel => 'Choose a model';

  @override
  String get scheduledTasksModelDefault =>
      'Use the conversation or assistant model';

  @override
  String get scheduledTasksSchedule => 'Schedule';

  @override
  String get scheduledTasksActiveWindow => 'Active dates';

  @override
  String get scheduledTasksStartDate => 'Start date';

  @override
  String get scheduledTasksEndDate => 'End date';

  @override
  String get scheduledTasksActiveWindowDetail =>
      'Runs only within these dates, including the end date. Leave a date unset for no limit.';

  @override
  String get scheduledTasksDate => 'Date';

  @override
  String get scheduledTasksDateUnrestricted => 'No limit';

  @override
  String get scheduledTasksClear => 'Clear';

  @override
  String get scheduledTasksSearch => 'Search';

  @override
  String get scheduledTasksNoTargets => 'No matching items for this assistant';

  @override
  String get scheduledTasksFutureDate =>
      'Choose a future execution date and time.';

  @override
  String get scheduledTasksDateRangeInvalid =>
      'The end date must be on or after the start date.';

  @override
  String get scheduledTasksRegenerateDetail =>
      'Generates another answer to the selected question using its original context. Existing answers and later messages are kept.';

  @override
  String get scheduledTasksSaving => 'Saving…';

  @override
  String get scheduledTasksFinished => 'Schedule ended';

  @override
  String get scheduledTasksModelMissing =>
      'The selected model is unavailable. Edit this task to choose another model.';

  @override
  String get scheduledTasksChatMissing =>
      'The conversation is unavailable or belongs to another assistant.';

  @override
  String get scheduledTasksMessageMissing =>
      'The selected question is no longer available.';

  @override
  String get scheduledTasksChatBusy =>
      'This conversation is generating a reply. The scheduled run was skipped.';

  @override
  String get scheduledTasksDesktopEmpty => 'No scheduled tasks';

  @override
  String get scheduledTasksDesktopReliability =>
      'Tasks run only while Kelivo is running, including when minimized or in the system tray. Missed times are skipped after quitting or computer sleep. Kelivo will not start automatically.';

  @override
  String get scheduledTasksDesktopExecutionDetail =>
      'Results are saved in chats. Open them from the task’s run history. Runs stop after 10 minutes or when user input or tool approval is needed.';

  @override
  String get worldBookStickyLabel => 'Sticky (messages)';

  @override
  String get worldBookStickyHint =>
      'Keep this entry active for N messages after triggering. Repeated matches do not extend it. 0 disables this effect.';

  @override
  String get worldBookCooldownLabel => 'Cooldown (messages)';

  @override
  String get worldBookCooldownHint =>
      'Prevent reactivation for N messages after triggering or after sticky ends. 0 disables this effect.';

  @override
  String get worldBookDelayLabel => 'Delay (messages)';

  @override
  String get worldBookDelayHint =>
      'Allow activation only after the conversation has at least N messages. Count individual messages, not exchanges. 0 disables this effect.';

  @override
  String get worldBookDragToReorder => 'Drag to reorder';

  @override
  String worldBookEnabledCount(int enabled, int total) {
    return '$enabled/$total enabled';
  }

  @override
  String get assistantConversationSystemPromptTitle =>
      'Per-conversation system prompt';

  @override
  String get assistantConversationSystemPromptHint =>
      'Allow each conversation to use its own system prompt.';

  @override
  String get assistantConversationInjectionTitle =>
      'Per-conversation instruction injections';

  @override
  String get assistantConversationInjectionHint =>
      'Choose instruction injections and world books for each conversation. None selected by default.';

  @override
  String get conversationSystemPromptTitle => 'Conversation system prompt';

  @override
  String get conversationSystemPromptHint =>
      'Applies only to this conversation. Leave blank to use the assistant’s system prompt.';

  @override
  String get conversationSystemPromptClear => 'Use assistant prompt';

  @override
  String get conversationSystemPromptPlaceholder =>
      'Write a system prompt for this conversation…';

  @override
  String get conversationPromptScope => 'This conversation';

  @override
  String get oauthAccountsTab => 'Accounts';

  @override
  String get oauthLogin => 'Log in';

  @override
  String oauthLoginTo(String provider) {
    return 'Log in to $provider';
  }

  @override
  String get oauthConnected => 'Connected';

  @override
  String get oauthNotConnected => 'Not connected';

  @override
  String oauthWaiting(String provider) {
    return 'Waiting for $provider authorization';
  }

  @override
  String get oauthCancel => 'Cancel authorization';

  @override
  String get oauthOpenBrowser => 'Open authorization page';

  @override
  String get oauthCopyCode => 'Copy code';

  @override
  String get oauthCodeHint => 'Enter this code on the authorization page';

  @override
  String get oauthDeviceHint =>
      'Enable device code login in your ChatGPT security settings or workspace permissions first.';

  @override
  String get oauthDeviceLogin => 'Use device code';

  @override
  String get oauthDetails => 'View account details';

  @override
  String get oauthConnectAnother => 'Connect another account';

  @override
  String get oauthRelogin => 'Log in again';

  @override
  String get oauthNeedsLogin => 'Login required';

  @override
  String oauthExpired(String provider) {
    return '$provider login has expired';
  }

  @override
  String get oauthLoginRestored =>
      'Logged in. Use the message retry button to send again.';

  @override
  String get oauthLogout => 'Log out';

  @override
  String get oauthLogoutDescription =>
      'Remove this account’s saved credentials from this device';

  @override
  String get oauthRefreshing => 'Refreshing authorization…';

  @override
  String get oauthRefreshUsage => 'Refresh usage';

  @override
  String get oauthUsageDetails => 'Usage details';

  @override
  String get oauthUsageUnavailable => 'Usage is currently unavailable';

  @override
  String oauthLastUpdated(String time) {
    return 'Updated $time';
  }

  @override
  String get oauthSyncModels => 'Sync';

  @override
  String get oauthSyncing => 'Syncing models…';

  @override
  String get oauthModelsHint =>
      'Available models are synced from your account. Choose which models appear in the model picker. Your choices are kept when syncing or signing in again.';

  @override
  String get oauthNoModels => 'Sync models to start chatting';

  @override
  String get oauthConnection => 'Connection';

  @override
  String get oauthConnectionInfo => 'Connection details';

  @override
  String get oauthEndpoint => 'Endpoint';

  @override
  String get oauthScope => 'Authorization scope';

  @override
  String get oauthAccountId => 'Account ID';

  @override
  String get oauthTokenExpiry => 'Token expires';

  @override
  String get oauthName => 'Provider name';

  @override
  String get oauthEnabledHint => 'Show these models in the model picker';

  @override
  String get oauthNetwork => 'Network proxy';

  @override
  String get oauthFollowGlobal => 'Follow global settings';

  @override
  String get oauthCustomRequest => 'Custom request';

  @override
  String get oauthWeekly => 'Weekly window';

  @override
  String get oauthMonthly => 'Monthly window';

  @override
  String get oauthTotal => 'Total quota';

  @override
  String oauthHours(String count) {
    return '$count hour window';
  }

  @override
  String oauthMinutes(String count) {
    return '$count minute window';
  }

  @override
  String oauthDays(String count) {
    return '$count day window';
  }

  @override
  String get oauthWindow => 'Usage window';

  @override
  String oauthResetsAt(String time) {
    return 'Resets $time';
  }

  @override
  String oauthUsedValue(String value) {
    return 'Used $value';
  }

  @override
  String get oauthNetworkError =>
      'Could not connect. Check your network and try again.';

  @override
  String get oauthDnsError =>
      'DNS lookup failed. Check your network or proxy DNS settings.';

  @override
  String get oauthTlsError =>
      'The TLS connection failed. Check the certificates used by your network or proxy.';

  @override
  String get oauthProxyError =>
      'The proxy connection failed. Check your proxy address and authentication settings.';

  @override
  String get oauthConnectionError =>
      'The connection failed or was interrupted. Check your network or proxy settings.';

  @override
  String get oauthConnectionTimeout =>
      'Connecting to the server timed out. Check your network or proxy settings.';

  @override
  String get oauthSendTimeout =>
      'Sending the request timed out. Check your network and try again.';

  @override
  String get oauthReceiveTimeout =>
      'Waiting for the server response timed out. Please try again.';

  @override
  String get oauthRequestTimeout =>
      'The request timed out. Check your network or proxy settings and try again.';

  @override
  String oauthFailureStage(String stage) {
    return 'Failed at: $stage';
  }

  @override
  String get oauthStageRequestDeviceCode => 'Requesting a device code';

  @override
  String get oauthStageWaitDeviceAuthorization =>
      'Waiting for device authorization';

  @override
  String get oauthStagePrepareBrowser => 'Preparing browser sign-in';

  @override
  String get oauthStageBrowserAuthorization =>
      'Browser authorization and callback';

  @override
  String get oauthStageExchangeToken => 'Exchanging the authorization code';

  @override
  String get oauthStageRefreshToken => 'Refreshing the login token';

  @override
  String get oauthInvalidResponse =>
      'Authorization did not complete. Please try again.';

  @override
  String get oauthTimeout => 'Authorization timed out. Please try again.';

  @override
  String get oauthDenied => 'Authorization was not granted. Please try again.';

  @override
  String get oauthSaving => 'Connecting account…';

  @override
  String get oauthQuotaExceeded => 'This account has no available quota.';

  @override
  String get oauthRateLimited => 'Too many requests. Please try again later.';

  @override
  String get oauthPermissionDenied =>
      'This account cannot access this resource.';

  @override
  String get oauthRequestFailed =>
      'The provider could not complete the request.';

  @override
  String get oauthQuotaAvailable => 'Quota is available';

  @override
  String oauthSavedResets(String count) {
    return 'Available usage resets: $count';
  }

  @override
  String get oauthPrimaryWindow => 'Primary window';

  @override
  String get oauthSecondaryWindow => 'Secondary window';

  @override
  String get oauthAuthorizationCode => 'Authorization code or callback URL';

  @override
  String get oauthAuthorizationCodeHint =>
      'If the browser does not return automatically, paste the final callback URL or authorization code here.';

  @override
  String get oauthInvalidAuthorizationCode =>
      'Enter the code or callback URL from this login attempt.';

  @override
  String get oauthSubmitAuthorizationCode => 'Complete login';

  @override
  String get oauthExtraUsage => 'Extra usage';

  @override
  String get oauthMonthlyTotal => 'Monthly total';

  @override
  String get oauthMonthlyCode => 'Monthly code';

  @override
  String get oauthSpendCap => 'Credit spend cap';

  @override
  String get oauthOnDemand => 'On-demand quota';

  @override
  String get oauthQuotaAdvisory =>
      'For reference only: active weekly credits make this monthly limit uncertain.';

  @override
  String oauthCreditsValue(String value) {
    return '$value credits';
  }

  @override
  String oauthRemainingValue(String value) {
    return 'Remaining $value';
  }

  @override
  String get oauthPromptCachingHelp =>
      'Reuse context across messages and choose how long the cache is retained.';

  @override
  String get scheduledTasksPreparation => 'Execution and notifications';

  @override
  String get scheduledTasksAllowPreparation => 'Allow advance preparation';

  @override
  String get scheduledTasksPreparationDetail =>
      'Advance preparation is for text tasks that do not need current information. It cannot use tools or attachments, or perform external actions.';

  @override
  String get scheduledTasksIOSDetail =>
      'iOS background limits prevent Kelivo from waking at a set time to run a model. Instead, content is prepared while the app can run, and the system shows a notification at the scheduled time. Only the next occurrence is prepared. Preparation may not finish after leaving the app; reopen Kelivo to prepare subsequent occurrences.';

  @override
  String get scheduledTasksContextPolicy => 'Conversation context';

  @override
  String get scheduledTasksContextLatest => 'Follow the latest conversation';

  @override
  String get scheduledTasksContextSnapshot => 'Use the prepared snapshot';

  @override
  String get scheduledTasksUnavailable => 'When unable to execute';

  @override
  String get scheduledTasksRemind => 'Send a reminder only';

  @override
  String get scheduledTasksSkip => 'Skip this occurrence';

  @override
  String get scheduledTasksNotify => 'Result notifications';

  @override
  String get scheduledTasksShowPreview => 'Show result text in notifications';

  @override
  String get scheduledTasksPreparationWindow => 'Prepare up to';

  @override
  String get scheduledTasksPreparationAttempts => 'Automatic attempt limit';

  @override
  String get scheduledTasksPreparationCooldown => 'Minimum interval (minutes)';

  @override
  String get scheduledTasksPreparationBudget =>
      'At most one preparation at a time across all tasks. Automatic preparation pauses after six total attempts per hour, including cancelled requests. Prepare now is not limited by attempt counts.';

  @override
  String get scheduledTasksPreparing => 'Preparing result';

  @override
  String get scheduledTasksPrepared => 'Result prepared';

  @override
  String get scheduledTasksPendingPreparation => 'Result not prepared yet';

  @override
  String get scheduledTasksNotificationRegistered => 'Notification scheduled';

  @override
  String get scheduledTasksNotificationUnavailable =>
      'Notification not scheduled';

  @override
  String get scheduledTasksReminded => 'Due · reminder only';

  @override
  String get scheduledTasksSkipped => 'Skipped';

  @override
  String get scheduledTasksCancelled => 'Cancelled';

  @override
  String get scheduledTasksReminderBody =>
      'Your scheduled task is due. Open Kelivo to continue.';

  @override
  String get scheduledTasksResultBody => 'Your scheduled task result is ready.';

  @override
  String get scheduledTasksNotificationPermission => 'Allow task notifications';

  @override
  String get scheduledTasksPreparationCost =>
      'Preparation calls the model and may cost extra. With “Follow latest conversation”, new messages before the due time can invalidate a prepared result. Unused or cancelled output may still be billed, and preparing again makes another model request.';

  @override
  String get scheduledTasksAllowPreparationTip =>
      'Generate the next result before its scheduled time, while Kelivo can run. The result stays out of the chat until it is due. Preparation uses text only, without tools, attachments or custom request bodies. It may incur model charges.';

  @override
  String get scheduledTasksContextPolicyTip =>
      'Follow latest conversation: before the task is due, new messages, edits or switching message versions invalidate the prepared result; preparing again uses another attempt and may cost extra. Once due, the saved notification result is added to the chat unchanged.\n\nUse preparation snapshot: keep the prepared result even if the conversation changes. It will not reflect later messages.';

  @override
  String get scheduledTasksPreparationWindowTip =>
      'How far ahead of the scheduled time preparation may begin, up to 24 hours. For example, opening Kelivo at noon can prepare the next morning’s reminder. A larger window gives more chances to prepare, but the result may be less current. It does not change the scheduled time or guarantee background execution. Prepare now bypasses this automatic waiting period and all attempt limits.';

  @override
  String get scheduledTasksPreparationAttemptsTip =>
      'Automatic preparation pauses when this occurrence reaches the total attempt limit. First attempts, failures, cancellations and manual preparation all count in the record. Prepare now can still run after this limit is reached. More attempts may incur more model charges; this is not a spending limit.';

  @override
  String get scheduledTasksPreparationCooldownTip =>
      'Minimum time between the start of preparation attempts for the same occurrence. Waiting longer reduces repeated requests. A retry still needs the app to be able to run; it is not a background timer. Prepare now bypasses this automatic waiting period and all attempt limits.';

  @override
  String get scheduledTasksUnavailableTip =>
      'If no prepared result is available and the task cannot run when due, send a reminder or skip the occurrence. A reminder contains no generated answer and requires notifications to be enabled. If Kelivo is open when the task is due, it can run the task then.';

  @override
  String get scheduledTasksNotifyTip =>
      'Allow result notifications and fallback reminders. Turning this off does not stop the task or model calls, and does not prevent preparation charges. System notification permission is also required.';

  @override
  String get scheduledTasksShowPreviewTip =>
      'Show the prepared result text in the notification, including on the lock screen if allowed by system settings. Turn this off to show a generic notice; the full result remains available in the chat. Global notification privacy settings also apply.';

  @override
  String scheduledTasksHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String scheduledTasksMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get scheduledTasksPreparationOff => 'Preparation off';

  @override
  String get scheduledTasksPreparationQueued => 'Queued';

  @override
  String get scheduledTasksPreparationQueuedDetail =>
      'Another task is being prepared. Eligible tasks continue in due-time order.';

  @override
  String get scheduledTasksPreparationIdle => 'Waiting for chat';

  @override
  String get scheduledTasksPreparationIdleDetail =>
      'Preparation resumes after active replies finish and this task’s context settles.';

  @override
  String get scheduledTasksPreparationWindowWaiting =>
      'Outside preparation window';

  @override
  String get scheduledTasksPreparationCooldownWaiting => 'Waiting to retry';

  @override
  String scheduledTasksPreparationRetryAt(String time) {
    return 'Can retry after $time';
  }

  @override
  String get scheduledTasksPreparationLimitReached =>
      'Automatic attempt limit reached';

  @override
  String scheduledTasksPreparationAttemptsUsed(int count, int limit) {
    return 'This occurrence has used $count attempts; the automatic limit is $limit. Use Prepare now to continue manually.';
  }

  @override
  String get scheduledTasksPreparationHourlyLimit =>
      'Automatic hourly limit reached';

  @override
  String get scheduledTasksPreparationHourlyLimitDetail =>
      'Automatic preparation is paused until hourly capacity is available. You can still use Prepare now.';

  @override
  String get scheduledTasksPreparationUnavailable => 'Preparation unavailable';

  @override
  String get scheduledTasksPreparationReadFailed =>
      'Could not read task context. It will be checked again shortly; see execution history for details.';

  @override
  String get scheduledTasksPreparationResultRetained =>
      'Context could not be checked. The prepared result is retained and will be checked again.';

  @override
  String get scheduledTasksPreparationContextChanged =>
      'The conversation or task context changed, so the earlier result was discarded.';

  @override
  String get scheduledTasksPreparationPublishing => 'Waiting to add to chat';

  @override
  String get scheduledTasksPreparationPublishingDetail =>
      'The saved result will be added to the conversation when the current reply finishes.';

  @override
  String get scheduledTasksPreparationPrompt => 'Preparation prompt';

  @override
  String get scheduledTasksPreparationPromptTip =>
      'Extra system instructions used only when preparing this task in advance, separate from the task instructions. You can change the style or remove these instructions entirely. Tools and live information remain unavailable. Editing this prompt invalidates any result prepared before the due time; preparing it again may incur another model charge.';

  @override
  String get scheduledTasksPreparationPromptEmpty =>
      'Leave empty to add no preparation instructions';

  @override
  String scheduledTasksPreparationPromptVariables(
    String timeVariable,
    String offsetVariable,
  ) {
    return 'Placeholders: $timeVariable is the planned local delivery time; $offsetVariable is its UTC offset. These are replaced when preparing the result.';
  }

  @override
  String get scheduledTasksPrepareNow => 'Prepare now';

  @override
  String get scheduledTasksPrepareNowDetail =>
      'Prepare the next result now and deliver it at the scheduled time. Automatic waiting periods and attempt limits do not apply. This may incur model charges. An existing prepared result is reused.';

  @override
  String get scheduledTasksPrepareNowReady =>
      'The next result is already prepared. No additional model request was made.';

  @override
  String get scheduledTasksPrepareNowStarted =>
      'Preparing the next result for its scheduled time.';

  @override
  String get scheduledTasksPrepareNowBusy =>
      'Another task is being prepared. Please try again when it finishes.';

  @override
  String get scheduledTasksPrepareNowChatBusy =>
      'Please wait for the current reply to finish, then try again.';

  @override
  String get scheduledTasksPrepareNowDisabled =>
      'Enable this task and advance preparation first. Regenerate tasks cannot be prepared in advance.';

  @override
  String get scheduledTasksPrepareNowUnavailable =>
      'Preparation is not available yet. Please try again shortly.';

  @override
  String get scheduledTasksPrepareNowNoUpcoming =>
      'There is no upcoming occurrence to prepare. Check the task time and enabled state.';

  @override
  String get phoneControlTitle => 'Phone Control';

  @override
  String get phoneControlSubtitle =>
      'Read the screen and perform actions through Accessibility';

  @override
  String get phoneControlAccessibilityService => 'Accessibility service';

  @override
  String get phoneControlOpenSettings => 'Open accessibility settings';

  @override
  String get phoneControlRefresh => 'Refresh status';

  @override
  String get phoneControlChecking => 'Checking service status…';

  @override
  String get phoneControlReady => 'Enabled and connected';

  @override
  String get phoneControlDisabled => 'Not enabled';

  @override
  String get phoneControlDisconnected =>
      'Enabled, but not connected. Try turning the service off and on in system settings, then refresh.';

  @override
  String get phoneControlStatusUnavailable =>
      'Unable to read service status. Refresh to try again.';

  @override
  String get phoneControlSettingsUnavailable =>
      'Unable to open settings. Open Android Settings → Accessibility manually.';

  @override
  String get phoneControlUsageTitle => 'How it works';

  @override
  String get phoneControlDisclosure =>
      'For phone control tasks you request in a conversation, the assistant can read the current screen, tap, enter text, scroll, navigate, and open apps. Screen content is sent to the model provider configured for that conversation and is saved in its tool results. Password fields are hidden. This service does not continuously record screen content. You can turn off this tool for the assistant, or disable the service in system settings at any time.';

  @override
  String get phoneControlAssistantTitle => 'Enable the tool for your assistant';

  @override
  String get phoneControlAssistantHint =>
      'Both permissions are required: enable Kelivo phone control in system Accessibility settings, then enable Phone Control under your assistant’s Local Tools (also available in the chat tools menu). Each assistant is configured separately. Keep the phone unlocked while running a task.';

  @override
  String get phoneControlRestrictedTitle => 'Accessibility switch unavailable?';

  @override
  String get phoneControlRestrictedHint =>
      'For some downloaded APKs, Android requires “Allow restricted settings” in the app info menu first. Tap to open Kelivo’s app info, then return to Accessibility settings.';

  @override
  String get phoneControlEnableAssistant =>
      'Allow this assistant to use phone control';

  @override
  String get composerDraftLabel => 'Draft';

  @override
  String get composerDraftRecovered => 'An unsent message was recovered.';

  @override
  String get composerDraftRestore => 'Continue editing';

  @override
  String get composerDraftDiscard => 'Discard';

  @override
  String get composerDraftSaveFailed =>
      'Your latest draft could not be saved. It is still in this window.';

  @override
  String get composerDraftRetry => 'Retry saving';

  @override
  String get composerDraftConflictTitle =>
      'This conversation already has a draft';

  @override
  String get composerDraftConflictBody =>
      'Append keeps both texts and attachments. Replace discards the existing draft. Nothing is sent automatically.';

  @override
  String get composerDraftAppend => 'Append';

  @override
  String get composerDraftReplace => 'Replace draft';

  @override
  String get composerDraftMissingFile =>
      'An attachment is unavailable. Remove it or choose the file again.';

  @override
  String get composerDraftMessageMissing =>
      'The message being edited no longer exists. Copy the text to a new message or discard this edit.';

  @override
  String get composerDraftDeleteNotice =>
      'Unsent drafts in these conversations will also be deleted.';

  @override
  String get mcpOAuthSettings => 'OAuth settings';

  @override
  String get mcpOAuthAutomatic => 'Automatic';

  @override
  String get mcpOAuthMetadataUrl => 'Client metadata document URL';

  @override
  String get mcpOAuthClientAuthentication => 'Client authentication';

  @override
  String get mcpOAuthPublicClient => 'Public client';

  @override
  String get mcpOAuthRedirectUri => 'Local callback URL (optional)';

  @override
  String get mcpOAuthFillRedirectExample => 'Fill example';

  @override
  String get mcpOAuthRedirectHint =>
      'Leave empty to use the platform default. Use an HTTP loopback URL if the service only allows localhost callbacks. Port 0 selects an available port; a pre-registered client may require a fixed port.';

  @override
  String get mcpOAuthClientIdRequired =>
      'Enter a client ID or choose automatic registration.';

  @override
  String get mcpOAuthMetadataUrlInvalid =>
      'Enter an HTTPS metadata document URL with a path.';

  @override
  String get mcpOAuthSecretRequired =>
      'This client authentication method requires a client secret.';

  @override
  String get mcpOAuthRedirectInvalid =>
      'Use an HTTP callback on localhost, 127.0.0.1 or [::1], without credentials, query parameters or a fragment.';

  @override
  String get mcpOAuthDiscovering => 'Discovering authorization server…';

  @override
  String get mcpOAuthRegistering => 'Preparing authorization…';

  @override
  String get mcpOAuthWaitingBrowser => 'Waiting for browser authorization…';

  @override
  String get mcpOAuthExchangingToken => 'Completing sign-in…';

  @override
  String get markdownPlaygroundTitle => 'Markdown Playground';

  @override
  String get markdownPlaygroundSource => 'Markdown source';

  @override
  String get markdownPlaygroundPreview => 'Preview';

  @override
  String get markdownPlaygroundAst => 'AST';

  @override
  String get markdownPlaygroundPlay => 'Stream characters';

  @override
  String get markdownPlaygroundPause => 'Pause';

  @override
  String get markdownPlaygroundResume => 'Resume';

  @override
  String get markdownPlaygroundShowAll => 'Show complete';

  @override
  String get markdownPlaygroundWidth => 'Preview width';

  @override
  String get markdownPlaygroundTheme => 'Preview theme';

  @override
  String get markdownPlaygroundPlain => 'Selected plain text';

  @override
  String get markdownPlaygroundMarkdown => 'Selected Markdown';

  @override
  String get markdownPlaygroundSelectionHint =>
      'Select text in the preview to inspect copied content.';

  @override
  String get markdownPlaygroundEmpty => 'Enter Markdown to preview it.';

  @override
  String markdownPlaygroundProgress(int shown, int total) {
    return 'Input $shown / $total';
  }

  @override
  String get markdownCopyMarkdownAction => 'Copy Markdown';

  @override
  String get markdownCopyCsvAction => 'Copy CSV';

  @override
  String get markdownCopyImageAction => 'Copy image';

  @override
  String get markdownCodeLabel => 'Code';

  @override
  String get markdownFullScreen => 'Full screen';

  @override
  String get markdownReaderRotate => 'Rotate view';

  @override
  String get markdownReaderFitWidth => 'Fit to width';

  @override
  String get markdownReaderZoomIn => 'Zoom in';

  @override
  String get markdownReaderZoomOut => 'Zoom out';

  @override
  String get markdownReaderActualSize => 'Actual size';

  @override
  String get markdownDetailsLabel => 'Details';

  @override
  String markdownMoreRows(int count) {
    return 'Show $count more rows';
  }

  @override
  String get markdownNoteLabel => 'Note';

  @override
  String get markdownTipLabel => 'Tip';

  @override
  String get markdownImportantLabel => 'Important';

  @override
  String get markdownWarningLabel => 'Warning';

  @override
  String get markdownCautionLabel => 'Caution';

  @override
  String get markdownDangerLabel => 'Danger';

  @override
  String get markdownCopyRichTextAction => 'Copy rich text';

  @override
  String get markdownCopySelectionFailed => 'Could not copy the selected text.';

  @override
  String get recoveryMissingDataTitle => 'Previous data detected';

  @override
  String get recoveryMissingDataBody =>
      'Kelivo could not find the current chat database. It has paused loading and has not created an empty database. We’ll look for previous copies below; existing files will be kept.';

  @override
  String get recoveryEmptyDataTitle => 'Current chat history is empty';

  @override
  String get recoveryEmptyDataBody =>
      'The current chat list is empty, and previous copies were found. Choose a copy below to recover your chats. Existing files will be kept.';

  @override
  String get recoveryKeepCurrent => 'Continue with an empty chat list';

  @override
  String get recoveryKeepCurrentConfirm =>
      'This continues without recovering your previous chats. The current chat list will stay empty; old copies will be kept. If you want your chats back, cancel and choose a local copy.';

  @override
  String get recoverySearchingCopies =>
      'Finding and validating local data copies…';

  @override
  String recoveryFoundCopies(int count) {
    return 'Found $count validated copies. Choose one to recover your chats and settings. The original files will be kept.';
  }

  @override
  String recoveryInvalidCopy(String name) {
    return '$name: validation failed. The original file has been kept.';
  }

  @override
  String get recoverySearchFailed =>
      'Some data locations could not be read. Your files have been kept; export a data copy before trying other recovery actions.';

  @override
  String get recoveryDiscoveredCopyBody =>
      'Found outside the managed copy folder. This original is preserved and will be fully validated before recovery.';

  @override
  String get recoveryStorageFailureTitle => 'Data storage needs attention';

  @override
  String get recoveryStorageFailureBody =>
      'The data update could not finish. The original data has been kept. Try reopening Kelivo, or choose a local copy below to recover.';

  @override
  String get recoveryProtectingTitle => 'Protecting the chat database';

  @override
  String get recoveryProtectingData =>
      'Copying and verifying the database. Images, attachments and snapshots stay in Documents and are not copied again. The original database will be kept.';

  @override
  String get recoveryStorageReadyTitle =>
      'Chat database moved to internal storage';

  @override
  String get recoveryStorageReadyBody =>
      'The database containing chats, assistants and settings now uses internal app storage. Snapshots, images and attachments remain accessible in the Files app under Documents. The original database is retained. If older chats are missing, open Settings → Backup → Local Copies.';

  @override
  String get recoveryRetainedData => 'Retained original data';

  @override
  String get recoveryNoValidCopies =>
      'Copies were found, but none passed validation. The originals have been kept. You can export your data for further diagnosis.';

  @override
  String get recoveryStorageInsufficientSpaceBody =>
      'There is not enough storage to safely prepare your data. Free space in system settings, then reopen Kelivo or recheck the copies below. Keep Kelivo installed and leave its data and local copies in place.';

  @override
  String get migrationFreshStartTitle => 'Fresh start is ready';

  @override
  String get migrationFreshStartSubtitle =>
      'A new empty database is ready, and your previous data has been retained. Restart the app to continue.';

  @override
  String get migrationFreshStartFailedTitle =>
      'Fresh start could not be completed';

  @override
  String get migrationFreshStartFailedSubtitle =>
      'Your previous data has been retained. Retry starting fresh, or close and reopen the app.';

  @override
  String get imageExportPreparing => 'Preparing image…';

  @override
  String imageExportDiagrams(int completed, int total) {
    return 'Preparing diagrams $completed/$total…';
  }

  @override
  String imageExportCapturing(int completed, int total) {
    return 'Capturing image $completed/$total…';
  }

  @override
  String get imageExportProcessing => 'Combining image and preparing preview…';

  @override
  String get imageExportSaving => 'Saving image…';

  @override
  String get backupEncryptionTitle => 'Encrypt backups';

  @override
  String get backupEncryptionOffHint =>
      'Unencrypted backups can be read by anyone with the file.';

  @override
  String get backupEncryptionOnHint =>
      'Backups are encrypted. Enter the password again after restarting the app.';

  @override
  String get backupEncryptionPasswordHint =>
      'Keep this password safe. You will need it to restore backups on another device.';

  @override
  String get backupEncryptionPassword => 'Password';

  @override
  String get backupEncryptionConfirmPassword => 'Confirm password';

  @override
  String get backupEncryptionMismatch => 'Passwords do not match.';

  @override
  String get backupEncryptionShowPassword => 'Show password';

  @override
  String get backupEncryptionHidePassword => 'Hide password';

  @override
  String get backupEncryptionUnlockTitle => 'Encrypted backup';

  @override
  String get backupEncryptionUnlockHint =>
      'Enter the password used to create this backup.';

  @override
  String get backupEncryptionUnlock => 'Unlock';

  @override
  String get backupEncryptionFailed =>
      'The password is incorrect, or the backup is damaged. Try again or cancel.';

  @override
  String get backupEncryptionInvalid =>
      'The encrypted backup is incomplete or invalid.';

  @override
  String get backupEncryptionUnsupported =>
      'This encrypted backup requires a newer version of Kelivo.';

  @override
  String get backupProgressEncrypting => 'Encrypting backup';

  @override
  String get backupProgressDecrypting => 'Decrypting backup';

  @override
  String get mcpPageStatusFailed => 'Connection failed';

  @override
  String mcpPageCardToolsShort(int enabled, int total) {
    return 'Tools $enabled/$total';
  }

  @override
  String mcpPageSelectServer(String name) {
    return 'Select $name';
  }

  @override
  String get mcpIconTitle => 'Server icon';

  @override
  String get mcpIconInvalid =>
      'Unable to use this image. Choose a valid image up to 10 MB.';

  @override
  String get mcpSelectServers => 'Select servers';

  @override
  String get mcpMoveToGroup => 'Move to group';

  @override
  String get mcpRenameGroup => 'Rename group';

  @override
  String get mcpDeleteGroupConfirm =>
      'Servers in this group will be moved to Other. The servers will not be deleted.';

  @override
  String get mcpGroupNameInvalid => 'Use a nonempty, unique group name.';

  @override
  String get mcpEnableSelected => 'Enable';

  @override
  String get mcpDisableSelected => 'Disable';

  @override
  String mcpDeleteSelectedConfirm(int count) {
    return 'Delete $count selected servers?';
  }

  @override
  String get browserTitle => 'Browser';

  @override
  String get browserSearchHint => 'Search or enter website';

  @override
  String get browserStartTitle => 'Where to next?';

  @override
  String get browserStartSubtitle =>
      'Browse freely. Let your agent help when you need it.';

  @override
  String get browserNewTab => 'New tab';

  @override
  String get browserTabs => 'Tabs';

  @override
  String get browserCloseTab => 'Close tab';

  @override
  String get browserClose => 'Close browser';

  @override
  String get browserBack => 'Back';

  @override
  String get browserForward => 'Forward';

  @override
  String get browserReload => 'Reload';

  @override
  String get browserStop => 'Stop loading';

  @override
  String get browserMore => 'More';

  @override
  String get browserBookmarks => 'Bookmarks';

  @override
  String get browserHistory => 'History';

  @override
  String get browserSettings => 'Browser settings';

  @override
  String get browserAddBookmark => 'Add bookmark';

  @override
  String get browserRemoveBookmark => 'Remove bookmark';

  @override
  String get browserNoBookmarks => 'Your favorite places, all together.';

  @override
  String get browserNoHistory => 'Your browsing history appears here.';

  @override
  String get browserSearchLibrary => 'Search saved pages';

  @override
  String get browserClearHistory => 'Clear history';

  @override
  String get browserClearHistoryConfirm =>
      'Delete all browsing history? Bookmarks will be kept.';

  @override
  String get browserToday => 'Today';

  @override
  String get browserYesterday => 'Yesterday';

  @override
  String get browserDelete => 'Delete';

  @override
  String get browserCancel => 'Cancel';

  @override
  String get browserDone => 'Done';

  @override
  String get browserFind => 'Find on page';

  @override
  String get browserFindPreviousMatch => 'Previous match';

  @override
  String get browserFindNextMatch => 'Next match';

  @override
  String get browserFindHint => 'Find text';

  @override
  String get browserSearchEngine => 'Search engine';

  @override
  String get browserDesktopMode => 'Desktop website';

  @override
  String get browserDesktopModeDescription =>
      'Reload open pages with a desktop user agent.';

  @override
  String get browserRestoreTabs => 'Restore tabs';

  @override
  String get browserRestoreTabsDescription =>
      'Reopen your tabs when Kelivo starts.';

  @override
  String get browserSaveHistory => 'Save history';

  @override
  String get browserSaveHistoryDescription =>
      'Keep a local record of the pages you visit.';

  @override
  String get browserClearData => 'Clear website data';

  @override
  String get browserClearDataConfirm =>
      'Clear cookies, storage and cache, and close all tabs? You will be signed out of websites.';

  @override
  String get browserDataCleared => 'Website data cleared';

  @override
  String get browserAgentControl => 'Agent control';

  @override
  String get browserAgentWorking => 'AI is working';

  @override
  String get browserTakeOver => 'Take over';

  @override
  String get browserAgentPaused => 'AI actions paused';

  @override
  String get browserAllowAgent => 'Allow to continue';

  @override
  String get browserAgentDescription =>
      'Send a task in chat to let AI use the browser. Allowing it to continue only removes the pause; it does not send a message or start a task.';

  @override
  String get browserOpenExternal => 'Open in default browser';

  @override
  String get browserCopyLink => 'Copy link';

  @override
  String get browserCopyImageAddress => 'Copy image address';

  @override
  String get browserLinkCopied => 'Link copied';

  @override
  String get browserUnsupported =>
      'The embedded browser is not available on this platform.';

  @override
  String get browserStorageUnsupported =>
      'This workspace app requires Android System WebView or Microsoft Edge WebView2 Runtime version 152 or later. Update the browser engine and try again.';

  @override
  String get browserLoadFailed => 'This page could not be loaded';

  @override
  String get browserRetry => 'Try again';

  @override
  String get browserFavorites => 'Favorites';

  @override
  String get browserEditBookmark => 'Edit bookmark';

  @override
  String get browserBookmarkTitle => 'Title';

  @override
  String get browserBookmarkUrl => 'Website';

  @override
  String get browserSave => 'Save';

  @override
  String get browserDownloads => 'Downloads';

  @override
  String get browserNoDownloads => 'Downloaded files appear here.';

  @override
  String get browserDownloadCancel => 'Cancel download';

  @override
  String get browserOpenDownload => 'Open file';

  @override
  String get browserDownloadFailed => 'Download failed';

  @override
  String get browserAgentEnableHint =>
      'Enable the Browser tool in chat tools, then allow control here.';

  @override
  String get browserSessionRequired =>
      'Open the browser from a conversation to allow agent control.';

  @override
  String get browserDownloadCancelled => 'Cancelled';

  @override
  String get browserAgentEnabled => 'Allow assistant browser access';

  @override
  String get browserAgentEnabledDescription =>
      'Enabled assistants can browse and interact with pages in this browser.';

  @override
  String get browserToolTitle => 'Browser control';

  @override
  String get browserToolSubtitle =>
      'Browse and interact with signed-in pages. Enable Agent control in browser settings first.';

  @override
  String get browserOpen => 'Open browser';

  @override
  String get browserInvalidUrl =>
      'Enter a valid HTTP or HTTPS website address.';

  @override
  String get browserClearDataUnavailable =>
      'Clearing all website data is not supported by the Windows browser engine.';

  @override
  String get browserSurfaceStyle => 'Surface style';

  @override
  String get browserSurfaceLiquid => 'Liquid glass';

  @override
  String get browserSurfaceFrosted => 'Frosted';

  @override
  String get browserSurfaceSolid => 'Solid';

  @override
  String get browserPageOptions => 'Page options';

  @override
  String get browserAskAi => 'Let AI work on this page';

  @override
  String get browserAskAiHint => 'Return to chat, add your request, then send.';

  @override
  String get browserAskAiCurrentPage => 'the current browser page';

  @override
  String get browserAskAiUnavailable =>
      'This chat is unavailable. Open the browser from a chat first.';

  @override
  String get browserAskAiEditing =>
      'Finish or cancel editing the current message before adding a page task.';

  @override
  String get browserAskAiAssistantDisabled =>
      'Enable Browser control in this assistant’s tools first.';

  @override
  String get browserAskAiBrowserDisabled =>
      'Allow assistants to use the browser in browser settings first.';

  @override
  String browserAskAiDraft(String page) {
    return 'Please use the browser to work on this page:\n$page\n\nMy request: ';
  }

  @override
  String get browserOpenFullPage => 'Open in full page';

  @override
  String get browserClosePanel => 'Close browser panel';

  @override
  String get browserSearchTabs => 'Search tabs';

  @override
  String browserTabsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tabs',
      one: '1 tab',
    );
    return '$_temp0';
  }

  @override
  String get browserOpenInSidebar => 'Open in sidebar';

  @override
  String get browserUserAgent => 'User agent';

  @override
  String get browserUserAgentMobile => 'Mobile';

  @override
  String get browserUserAgentDesktop => 'Desktop';

  @override
  String get browserUserAgentCustom => 'Custom';

  @override
  String get browserUserAgentHint => 'Enter a custom User-Agent';

  @override
  String get browserUserAgentInvalid =>
      'Use a single line of up to 2048 printable ASCII characters.';

  @override
  String get browserUserAgentDescription =>
      'Changes reload the current webpage.';

  @override
  String browserStepsShowEarlier(int count) {
    return '$count earlier steps';
  }

  @override
  String get browserOpenThisPage => 'Open in browser';

  @override
  String get browserGroupToggleSemantics => 'Show or hide browser steps';

  @override
  String get browserStepGroupTitle => 'Browsing';

  @override
  String browserStepCount(int count) {
    return '$count steps';
  }

  @override
  String browserStepCurrent(int count) {
    return 'step $count';
  }

  @override
  String browserActionFailedCount(int count) {
    return '· $count failed';
  }

  @override
  String browserActionFailed(String action) {
    return '$action failed';
  }

  @override
  String get browserCardOpen => 'Open';

  @override
  String get browserCardEnable => 'Enable';

  @override
  String browserCardRunning(String action) {
    return '$action…';
  }

  @override
  String get browserCardLive => 'Live';

  @override
  String get browserCardOpenFailed => 'Couldn\'t open page';

  @override
  String get browserCardBlankPage => 'Blank page';

  @override
  String browserCardTabCount(int count) {
    return '$count tabs';
  }

  @override
  String get browserActionOpen => 'Open page';

  @override
  String get browserActionNewTab => 'New tab';

  @override
  String get browserActionRender => 'Render page';

  @override
  String get browserActionExtract => 'Extract text';

  @override
  String get browserActionSnapshot => 'Read page structure';

  @override
  String get browserActionClick => 'Click';

  @override
  String get browserActionType => 'Type';

  @override
  String get browserActionPress => 'Press key';

  @override
  String get browserActionScroll => 'Scroll';

  @override
  String get browserActionWait => 'Wait';

  @override
  String get browserActionBack => 'Back';

  @override
  String get browserActionForward => 'Forward';

  @override
  String get browserActionReload => 'Reload';

  @override
  String get browserActionEvaluate => 'Run script';

  @override
  String get browserActionSwitchTab => 'Switch tab';

  @override
  String get browserActionCloseTab => 'Close tab';

  @override
  String get browserActionListTabs => 'List tabs';

  @override
  String get browserActionUnknown => 'Browser action';

  @override
  String browserMetaChars(String count) {
    return '$count chars';
  }

  @override
  String browserMetaElements(int count) {
    return '$count elements';
  }

  @override
  String get browserErrAgentDisabled => 'Browser control is off';

  @override
  String get browserErrStaleRef => 'Element is stale; page needs re-reading';

  @override
  String get browserErrNotVisible => 'Element hidden or covered';

  @override
  String get browserErrNotFound => 'Element not found';

  @override
  String get browserErrTimeout => 'Page load timed out';

  @override
  String get browserErrHumanControl => 'You\'re controlling the browser';

  @override
  String get browserErrTabClosed => 'Tab was closed';

  @override
  String get browserErrGeneric => 'Action failed';

  @override
  String get browserDirectionUp => 'Up';

  @override
  String get browserDirectionDown => 'Down';

  @override
  String get browserDirectionLeft => 'Left';

  @override
  String get browserDirectionRight => 'Right';

  @override
  String browserMetaTabs(int count) {
    return '$count tabs';
  }

  @override
  String get browserTabsCurrentConversation => 'This chat';

  @override
  String get browserTabsAll => 'All tabs';

  @override
  String get browserTabsUnassigned => 'Personal tabs';

  @override
  String get browserTabsUnknownConversation => 'Other chat';

  @override
  String get browserTabsEmptyConversation =>
      'No tabs here yet. Open a page or choose a tab from All tabs.';

  @override
  String get browserTabsNoResults => 'No matching tabs';

  @override
  String get browserMoveToConversation => 'Move to this chat';

  @override
  String get browserReopenInConversation => 'Reopen in this chat';

  @override
  String get browserTabBusy =>
      'An assistant is still using this page. Wait for it to finish or stop the task before moving it.';

  @override
  String get browserLiveViewLimit =>
      'All browser resources are in use. Try again when a task finishes, or close an unused page.';

  @override
  String get browserAskAiInOwnerConversation => 'Ask AI in the owning chat';

  @override
  String get displaySettingsPageShowBrowserPageCardsTitle =>
      'Show webpage cards';

  @override
  String get browserObserverHint =>
      'AI is using this page. Select Take over to interact.';

  @override
  String get genuiSurfaceTitle => 'Interactive UI';

  @override
  String get genuiStatusStreaming => 'Generating';

  @override
  String get genuiStatusInterrupted => 'Interrupted';

  @override
  String get genuiStatusUnsaved => 'Not saved';

  @override
  String get genuiStatusUnsavedRetry => 'Tap to retry saving';

  @override
  String get genuiReadOnlyUntilComplete => 'Available when generation finishes';

  @override
  String get genuiReadOnlySnapshot => 'Read-only snapshot';

  @override
  String genuiPendingNode(String id) {
    return 'Waiting for $id';
  }

  @override
  String get genuiViewSource => 'View source';

  @override
  String get genuiCopySource => 'Copy source';

  @override
  String get genuiExpand => 'Expand';

  @override
  String get genuiExpandedStub => 'Being edited in expanded view';

  @override
  String get genuiMore => 'More';

  @override
  String get genuiReset => 'Reset to defaults';

  @override
  String get genuiRepair => 'Repair UI';

  @override
  String get genuiInvalidTitle => 'This UI can\'t be displayed';

  @override
  String genuiNodesFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nodes can\'t be displayed',
      one: '1 node can\'t be displayed',
    );
    return '$_temp0';
  }

  @override
  String genuiErrorLine(int line) {
    return 'Line $line';
  }

  @override
  String get genuiValueUnavailable => 'No value';

  @override
  String get genuiFormulaInvalid => 'This formula can\'t be displayed';

  @override
  String get genuiNodeUnavailable => 'This component is unavailable';

  @override
  String get genuiErrorHeader => 'Invalid UI header';

  @override
  String get genuiErrorVersion => 'Unsupported UI language version';

  @override
  String get genuiErrorCatalog => 'Unsupported component catalog';

  @override
  String get genuiErrorRoot => 'Missing or invalid root component';

  @override
  String get genuiErrorSyntax => 'Invalid declaration syntax';

  @override
  String get genuiErrorDuplicateSymbol => 'A name is defined more than once';

  @override
  String get genuiErrorDuplicateProperty =>
      'A property is defined more than once';

  @override
  String get genuiErrorReservedName => 'This name is reserved';

  @override
  String genuiErrorUnknownComponent(String detail) {
    return 'Unknown component $detail';
  }

  @override
  String genuiErrorUnknownProperty(String detail) {
    return 'Unknown property $detail';
  }

  @override
  String genuiErrorMissingProperty(String detail) {
    return 'Required property $detail is missing';
  }

  @override
  String get genuiErrorBinding => 'Invalid writable input binding';

  @override
  String get genuiErrorReference => 'Invalid component reference';

  @override
  String get genuiErrorMissingReference =>
      'Referenced content has not been defined';

  @override
  String get genuiErrorDependency => 'Required content cannot be displayed';

  @override
  String get genuiErrorCycle => 'Circular references are not supported';

  @override
  String get genuiErrorDuplicateParent => 'A component cannot have two parents';

  @override
  String get genuiErrorUnreachableNode =>
      'This component is outside the root tree';

  @override
  String get genuiErrorType => 'Value has an incompatible type';

  @override
  String get genuiErrorValue =>
      'Value is outside the supported options or range';

  @override
  String get genuiErrorSourceBudget => 'UI source exceeds the size limit';

  @override
  String get genuiErrorDeclarationBudget =>
      'A declaration exceeds the size limit';

  @override
  String get genuiErrorDeclarationCount => 'Too many declarations';

  @override
  String get genuiErrorComponentCount => 'Too many components';

  @override
  String get genuiErrorInputCount => 'Too many inputs';

  @override
  String get genuiErrorComponentDepth => 'Components are nested too deeply';

  @override
  String get genuiErrorExpressionDepth => 'Calculation is nested too deeply';

  @override
  String get genuiErrorFunction => 'Unknown calculation function';

  @override
  String get genuiErrorAction => 'Unsupported action';

  @override
  String get genuiErrorNestedSample => 'Nested sampling is not supported';

  @override
  String get genuiErrorSample => 'Invalid sampling range or count';

  @override
  String get genuiErrorDataBudget => 'Data exceeds the supported size';

  @override
  String get genuiErrorRowKey => 'Rows need unique nonempty keys';

  @override
  String get genuiErrorDomain => 'The value is outside the function domain';

  @override
  String get genuiErrorDivisionByZero => 'Division by zero is undefined';

  @override
  String get genuiErrorNonFinite => 'Calculation produced a nonfinite number';

  @override
  String get genuiErrorOperationsBudget =>
      'Calculation exceeded the operation limit';

  @override
  String genuiMetricTrend(String value) {
    return 'Change $value';
  }

  @override
  String genuiFormErrorsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fields need attention',
      one: '1 field needs attention',
    );
    return '$_temp0';
  }

  @override
  String get genuiFieldRequired => 'Required';

  @override
  String genuiNumberRange(String min, String max) {
    return 'Range $min–$max';
  }

  @override
  String genuiNumberMinimum(String min) {
    return 'Minimum $min';
  }

  @override
  String genuiNumberMaximum(String max) {
    return 'Maximum $max';
  }

  @override
  String genuiFieldTooShort(int min) {
    return 'At least $min characters';
  }

  @override
  String genuiFieldTooLong(int max) {
    return 'At most $max characters';
  }

  @override
  String get genuiInvalidNumber => 'Enter a complete finite number';

  @override
  String get genuiChooseOption => 'Choose an option';

  @override
  String get genuiFinishComposing => 'Finish composing before continuing';

  @override
  String genuiActionDisabledDep(String id) {
    return 'Disabled: depends on $id, which can\'t be displayed';
  }

  @override
  String get genuiActionUnavailable =>
      'This action isn\'t available in this view';

  @override
  String get genuiActionDisabled => 'Disabled by this UI';

  @override
  String get genuiFormUnavailable =>
      'This form contains content that can\'t be displayed';

  @override
  String genuiDecrease(String label) {
    return 'Decrease $label';
  }

  @override
  String genuiIncrease(String label) {
    return 'Increase $label';
  }

  @override
  String genuiCharacterCount(int used, int max) {
    return '$used / $max characters';
  }

  @override
  String get genuiBlockLimit =>
      'Up to 3 UI blocks per message; the rest are shown as source';

  @override
  String get genuiChartLine => 'Line chart';

  @override
  String get genuiChartArea => 'Area chart';

  @override
  String get genuiChartBar => 'Bar chart';

  @override
  String get genuiChartScatter => 'Scatter plot';

  @override
  String get genuiChartPie => 'Pie chart';

  @override
  String get genuiChartDonut => 'Donut chart';

  @override
  String get genuiChartEmpty => 'No data in this range';

  @override
  String get genuiChartAllHidden =>
      'All series are hidden. Use the legend to show one.';

  @override
  String genuiChartSummary(String kind, int series, int points, int missing) {
    String _temp0 = intl.Intl.pluralLogic(
      series,
      locale: localeName,
      other: '$series series',
      one: '1 series',
    );
    String _temp1 = intl.Intl.pluralLogic(
      points,
      locale: localeName,
      other: '$points data rows',
      one: '1 data row',
    );
    String _temp2 = intl.Intl.pluralLogic(
      missing,
      locale: localeName,
      other: '$missing missing values',
      one: '1 missing value',
    );
    return '$kind, $_temp0, $_temp1, $_temp2 (not connected or replaced with zero).';
  }

  @override
  String genuiChartPieSummary(String kind, int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$kind, $_temp0, total $total.';
  }

  @override
  String get genuiChartDomainGap => 'Undefined';

  @override
  String genuiChartDomainSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sampled points are undefined',
      one: '1 sampled point is undefined',
    );
    return '$_temp0; shaded gaps are not connected.';
  }

  @override
  String genuiChartShowSeries(String name) {
    return 'Show $name';
  }

  @override
  String genuiChartHideSeries(String name) {
    return 'Hide $name';
  }

  @override
  String get genuiChartKeyboardHint =>
      'Left and right select a data row. Up and down select a series. Escape clears selection.';

  @override
  String get genuiChartTotal => 'Total';

  @override
  String get genuiChartFieldsError =>
      'Choose an X field and one to four distinct Y fields.';

  @override
  String get genuiChartRecordsError => 'Chart data must be a list of records.';

  @override
  String get genuiChartXError =>
      'X values must all be numbers or all be text. Scatter plots require numbers.';

  @override
  String get genuiChartYError =>
      'Y fields must exist and contain numbers or missing values.';

  @override
  String get genuiChartPieError =>
      'Pie values must be nonnegative and have a finite total greater than zero.';

  @override
  String genuiChartMissingValues(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count values are missing; they are not replaced with zero.',
      one: '1 value is missing; it is not replaced with zero.',
    );
    return '$_temp0';
  }

  @override
  String get genuiChartNoVisibleValues =>
      'The selected series have no values to plot.';

  @override
  String genuiChartUnit(String unit) {
    return 'Unit: $unit';
  }

  @override
  String get genuiSomeValuesUnavailable => 'Some values are unavailable';

  @override
  String get genuiViewChart => 'Chart';

  @override
  String get genuiViewData => 'Data';

  @override
  String get genuiTableFilterHint => 'Filter visible text';

  @override
  String genuiTableRows(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows',
      one: '1 row',
    );
    return '$_temp0';
  }

  @override
  String genuiTablePageInfo(int from, int to, int total) {
    return 'Rows $from–$to of $total';
  }

  @override
  String genuiTablePerPage(int n) {
    return '$n/page';
  }

  @override
  String get genuiTableEmpty => 'No matching rows';

  @override
  String get genuiSortAsc => 'Sorted ascending';

  @override
  String get genuiSortDesc => 'Sorted descending';

  @override
  String get genuiSortNone => 'Not sorted';

  @override
  String get genuiValueTrue => 'True';

  @override
  String get genuiValueFalse => 'False';

  @override
  String get genuiTablePreviousPage => 'Previous page';

  @override
  String get genuiTableNextPage => 'Next page';

  @override
  String get genuiTableCellsError =>
      'Table data must contain records with finite scalar values or missing values.';

  @override
  String get genuiTableColumnsError =>
      'Choose one to eight distinct fields with labels and optional digits from 0 to 10.';

  @override
  String get genuiTableRowKeyError => 'Every row needs a non-null scalar key.';

  @override
  String get genuiViewStateFailed =>
      'This view change exceeds the saved state limit. Shorten a field or reset the UI and try again.';

  @override
  String get genuiAttachState => 'Attach current state';

  @override
  String get genuiChipExactText => 'Exact text to be sent (frozen)';

  @override
  String get genuiChipStale => 'Source unavailable — remove or attach again';

  @override
  String get genuiChipRemove => 'Remove attached UI';

  @override
  String get genuiReplaceTitle => 'Replace attached UI?';

  @override
  String get genuiReplaceBody => 'A draft can carry one UI state.';

  @override
  String get genuiReplaceCurrent => 'Current';

  @override
  String get genuiReplaceNew => 'Replace with';

  @override
  String get genuiReplaceConfirm => 'Replace';

  @override
  String get genuiMergeTitle => 'Add to your draft?';

  @override
  String get genuiMergeConfirm => 'Add';

  @override
  String get genuiContextEmpty => 'No parameter or result fields are attached.';

  @override
  String get genuiContextOmitted => '[Some fields or data rows are omitted.]';

  @override
  String get genuiChipOmitted =>
      'The previously attached UI state is unavailable and was not included.';

  @override
  String get genuiDraftChanged => 'Your draft changed. Try attaching again.';

  @override
  String get genuiRepairDraft =>
      'Please repair this interface using the diagnostics and source excerpts below.';

  @override
  String get genuiCopySourceMarkdown => 'Copy source / Markdown';

  @override
  String get genuiTextFailed =>
      'The interface state could not be read. Try again.';

  @override
  String get genuiCopyLimit =>
      'Text exceeds the 64 KiB copy limit. Select a smaller section.';

  @override
  String get genuiExportSnapshot => 'Export read-only snapshot';

  @override
  String get genuiExpandedSharedState => 'Shares the same state as the message';

  @override
  String get genuiExportTooLarge =>
      'This image exceeds 16 megapixels. Select fewer messages or export a smaller UI.';

  @override
  String get genuiWebTitle => 'Web preview';

  @override
  String get genuiWebOpen => 'Open';

  @override
  String get genuiWebNotReady => 'Can be opened after generation finishes';

  @override
  String get genuiWebInvalidMeta => 'Invalid header; not loaded';

  @override
  String get genuiWebSandboxNote => 'Sandboxed preview · discarded on close';

  @override
  String get genuiWebUnsupported =>
      'Web previews aren\'t supported on this platform. Export to open in a browser.';

  @override
  String get genuiWebExportHtml => 'Export HTML';

  @override
  String get genuiWebInfo => 'Preview information';

  @override
  String get genuiWebCspNote =>
      'CSP: default-src \'none\' · Restricted network access · Isolated page state';

  @override
  String get genuiWebFailed =>
      'Preview initialization or loading failed. View or copy its source.';

  @override
  String get genuiWebEmpty => 'No HTML document after the header';

  @override
  String get genuiWebBlockLimit =>
      'Up to 3 web previews per message; the rest are shown as source';

  @override
  String get genuiWebCloseFailed =>
      'Couldn\'t confirm the previous preview closed. Restart the app before opening another.';

  @override
  String get displaySettingsShowGenUiHeader => 'Show interactive UI title bar';

  @override
  String get displaySettingsShowGenUiHeaderSubtitle =>
      'Hide for a cleaner message. Source and actions remain in the menu below the UI.';

  @override
  String get genuiClearFilter => 'Clear filter';

  @override
  String get genuiClearSelection => 'Clear selection';

  @override
  String get chatInputBarQueuedPausedReason =>
      'Compression is still running, so this won’t send automatically.';

  @override
  String get contextChanged =>
      'The chat has changed. Open this again and confirm the range before continuing.';

  @override
  String get contextOperationSuperseded => 'Replaced by a later summary';

  @override
  String get compressIncludeAttachments => 'Attachment text & tool results';

  @override
  String contextEditCharacters(int count) {
    return '$count characters';
  }

  @override
  String get compressOverSnack =>
      'The result may exceed the chat model’s window. You can review and apply the summary.';

  @override
  String get contextSummaryHint =>
      'This is the summary the model will see next. Saving changes only the summary, not existing replies. Attachments contribute only text already extracted; images are not re-read.';

  @override
  String get compressAdvanced => 'Advanced';

  @override
  String get compressTaskWaiting => 'Waiting for the current reply';

  @override
  String get contextBudgetExceeded =>
      'With this summary, the next message would exceed the model’s limit. Shorten the summary, compress again, or switch to a model with a larger context.';

  @override
  String get contextManualSupplement =>
      'Include manually edited summaries as supplements';

  @override
  String get contextDetailEdited => 'Manually edited';

  @override
  String get contextSourceLabel => 'Summary input';

  @override
  String get contextImpactSourceTitle =>
      'Change original text that’s already in a summary?';

  @override
  String get chatInputBarQueuedCompressionFailed =>
      'Compression failed, so this message won’t send automatically.';

  @override
  String contextTokenInfo(int before, int after) {
    return 'Summary input ≈ $before tokens → summary ≈ $after tokens';
  }

  @override
  String get worldBookTransferFailed =>
      'Could not save the entries. Please try again.';

  @override
  String contextDetailKeptCount(int count) {
    return 'Latest $count user messages, replies and tools';
  }

  @override
  String get toolPermissionRequestApproval => 'Ask for approval';

  @override
  String get compressNothingNew => 'Nothing new to compress since last time.';

  @override
  String get browserActionScreenshot => 'Capture screenshot';

  @override
  String get displaySettingsPageIosNativeSelectionMenuSubtitle =>
      'Applies to input and messages. Turn off if menus feel slow.';

  @override
  String contextUndoneSnack(String from, String to) {
    return 'Undone · $from → $to';
  }

  @override
  String get toolApprovalByFullAccess => 'Ran automatically';

  @override
  String get displaySettingsPageAutoScrollSubtitle =>
      'While streaming, follow new content when at the bottom. Scrolling up pauses following until you return to the bottom. When off, new content does not scroll automatically.';

  @override
  String get toolApprovalRealTarget => 'Actual target';

  @override
  String get compressTaskRetry => 'Retry';

  @override
  String get wsDeniedPathOutside =>
      'Target is outside the authorized area. Denied.';

  @override
  String contextImpactSaveConfirm(int count) {
    return 'Save, and undo the next $count related operations';
  }

  @override
  String get contextRestore => 'Restore';

  @override
  String compressUsageOriginal(String value) {
    return 'was $value';
  }

  @override
  String toolApprovalPendingKind(String kind) {
    return 'Awaiting approval · $kind';
  }

  @override
  String get contextTaskApplying => 'Using this summary';

  @override
  String get storageSpaceImagesHint =>
      'Deleting images affects chat history and tool results. Avatars and backgrounds in use are protected.';

  @override
  String get displaySettingsPageIosNativeSelectionMenuTitle =>
      'iOS 26+ native selection menu';

  @override
  String get worldBookMoveEntries => 'Move to…';

  @override
  String get compressReread => 'Look back at the compressed originals';

  @override
  String get chatInputBarQueuedPausedHold =>
      'Sending is paused. Cancel the queue to edit or send now.';

  @override
  String get contextSummaryTitle => 'Context summary';

  @override
  String get contextKeepInvalid => 'Enter a positive number of user messages.';

  @override
  String get compressTaskAbandon => 'Dismiss';

  @override
  String get compressCancelledSnack => 'Cancelled. The context is unchanged.';

  @override
  String get contextImpactClearTitle => 'Undo the earlier clear?';

  @override
  String get compressTaskWaitingApproval => 'Waiting for you to approve a tool';

  @override
  String get contextTaskFailed => 'Compression didn’t finish';

  @override
  String get wsDeniedSkillsReadonly => 'Skills folder is read-only.';

  @override
  String get compressTaskMerging => 'Merging summaries';

  @override
  String get toolPermissionFullAccessDesc =>
      'Lets this conversation access device files, run commands, use enabled online tools, and change settings through enabled app control without asking each time.';

  @override
  String get compressStaleSnack =>
      'The chat changed before compression finished, so this result wasn’t used. Compress again if you still want to.';

  @override
  String get worldBookCopyEntries => 'Copy to…';

  @override
  String get contextEditEmpty =>
      'The summary can’t be empty. To leave earlier chat out, use Clear context.';

  @override
  String get toolApprovalDenyWithReason => 'Deny with reason…';

  @override
  String get toolApprovalRequestedPath => 'Requested path';

  @override
  String get toolApprovalScopeOnce => 'Applies to this call only';

  @override
  String get storageSpaceImageTypeLabel => 'Type';

  @override
  String get contextImpactUndoTitle => 'Undo the earlier compression?';

  @override
  String get contextOriginalMessages => 'View original messages';

  @override
  String storageSpaceDeleteImagesConfirmMessage(int count) {
    return 'Delete $count images? Related chat images, tool screenshots, and conversation copies will no longer be available. Avatars and backgrounds in use will be kept.';
  }

  @override
  String get chatInputBarQueuedAfterCompress => 'Sends after compression';

  @override
  String get toolPermissionFullAccessDescMobile =>
      'Lets this conversation use sandbox and authorized-folder tools and change settings through enabled app control without asking each time.';

  @override
  String get compressTaskAdjustRetry => 'Adjust options and retry';

  @override
  String get contextDetailLegacy => 'Carried over from an older clear';

  @override
  String get contextDetailCurrent => 'Current context';

  @override
  String get toolPermissionUndo => 'Undo';

  @override
  String get contextDetailViewOriginals => 'View originals';

  @override
  String get contextTaskCompleted => 'Compression complete';

  @override
  String get chatInputBarQueuedPaused => 'Paused';

  @override
  String get contextCompressMarker => 'Context compressed';

  @override
  String contextDetailParts(int count) {
    return 'Automatically split into $count parts';
  }

  @override
  String get contextEditPending =>
      'Saved. It will be used after the current reply finishes.';

  @override
  String get contextTaskRetry => 'Retry compression';

  @override
  String get contextUndoCompressTooltip => 'Undo this compression';

  @override
  String get contextDividerCompressed => 'Context compressed';

  @override
  String compressSuccessSnack(String from, String to) {
    return 'Context compressed · $from → $to';
  }

  @override
  String get contextEffectiveHistory => 'Current summary and later messages';

  @override
  String get compressRereadAll => 'All originals in segment';

  @override
  String get contextDone => 'Done';

  @override
  String get contextMore => 'More';

  @override
  String compressFailedSnack(String reason) {
    return 'Compression failed: $reason';
  }

  @override
  String get branchInheritNote =>
      'The new branch only carries summaries and originals that were still in effect before this point.';

  @override
  String get contextTaskInterrupted =>
      'Compression was interrupted. What you typed is still there.';

  @override
  String get storageSpaceImageTypeAll => 'All';

  @override
  String contextRangeInfo(int count, int keep) {
    return 'Replaces $count messages; keeps $keep recent user messages and their replies.';
  }

  @override
  String contextInputModeInfo(String mode, String source) {
    return 'Input: $mode · $source';
  }

  @override
  String get contextDetailKept => 'Kept';

  @override
  String worldBookEntriesCopied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Copied $count entries',
      one: 'Copied 1 entry',
    );
    return '$_temp0';
  }

  @override
  String get toolPermissionSaveFailed => 'Couldn’t save. Permission unchanged.';

  @override
  String get compressDiscardedSnack =>
      'Context cleared. The compression in progress was cancelled and not used.';

  @override
  String get browserActionSelect => 'Select option';

  @override
  String get toolPermissionTitle => 'Permissions';

  @override
  String get contextDetailNext => 'Next send';

  @override
  String get contextTaskCancel => 'Cancel compression';

  @override
  String get toolPermissionFullAccess => 'Full access';

  @override
  String get chatInputBarQueuedCompressionCancelled =>
      'Compression was cancelled, so this message won’t send automatically.';

  @override
  String get toolPermissionResetSnack =>
      'Workspace changed · permission reset to Ask for approval';

  @override
  String get contextImpactUndoOne => 'Undo';

  @override
  String get contextDetailContinueNewChat => 'Continue in new chat';

  @override
  String get contextTaskPaused =>
      'Sending is paused. Cancel the queue to keep editing.';

  @override
  String get contextTaskReview => 'Please review the summary before using it.';

  @override
  String compressApproxTokens(String value) {
    return 'Approx. $value tokens';
  }

  @override
  String get storageSpaceImageInUseHint =>
      'Change or remove this avatar, background, or icon in its settings before deleting it.';

  @override
  String get compressRereadLastLayer =>
      'View the originals from before the last compression';

  @override
  String get contextRestoreOperation => 'Restore operation';

  @override
  String get contextOriginalHistory =>
      'Re-read all original messages in this segment';

  @override
  String get contextImpactEditTitle => 'Save this earlier summary?';

  @override
  String get contextOpenNewChat => 'Open new chat';

  @override
  String get wsPathChanged => 'Target changed while awaiting approval.';

  @override
  String get contextEditUnknownPreview =>
      'Usage can’t be estimated right now. It will be checked again before saving.';

  @override
  String get contextTaskWait =>
      'Waiting for the current reply and tools to finish';

  @override
  String compressTaskElapsed(int i, int n, int seconds) {
    return 'Part $i/$n · ${seconds}s elapsed';
  }

  @override
  String get wsContextChanged =>
      'The conversation changed, so this request was cancelled.';

  @override
  String contextChangeImpact(int count) {
    return 'This will also undo the next $count related compressions or clears. The original chat is kept. Continue?';
  }

  @override
  String get contextImpactSave => 'Save';

  @override
  String contextTaskProgress(int done, int total) {
    return 'Compressing $done/$total segments';
  }

  @override
  String get contextSummaryNotSmaller =>
      'The summary isn’t shorter than the original. Review it before deciding to use it.';

  @override
  String get storageSpaceImageTypeTool => 'Tool images';

  @override
  String get contextPreviousHistory =>
      'Re-read the originals from before the last compression';

  @override
  String get contextDetailRead => 'What will actually be read';

  @override
  String get contextViewGenerated => 'View generated summary';

  @override
  String get contextImpactDeleteDescription =>
      'Deleting these originals will also undo related summaries and later compressions that depend on them, so deleted content isn’t sent again. Other messages are unaffected.';

  @override
  String get storageSpaceImageTypeAvatar => 'Avatars & backgrounds';

  @override
  String get contextDetailAfterUndo => 'After undo';

  @override
  String get contextOperationUndo => 'Undo this operation';

  @override
  String contextHistoryWindowNote(int count) {
    return 'Recent history is still limited by the chat’s $count-message sending window.';
  }

  @override
  String get contextOverLimitWarning =>
      'After undoing, the content may exceed the model’s limit. You can still undo — we’ll check again before sending. Compress again if needed.';

  @override
  String get storageSpaceImageTypeChat => 'Chat images';

  @override
  String get worldBookSelectEntries => 'Select entries';

  @override
  String get compressUsageSummary => 'Est. summary';

  @override
  String contextDetailRange(String from, String to, int count) {
    return 'Messages $from–$to · $count user messages';
  }

  @override
  String get contextOperationHidden =>
      'A later clear already took effect, so this no longer applies.';

  @override
  String get contextUndoClearTooltip => 'Undo this clear';

  @override
  String compressKeepDescription(int count) {
    return 'Keep the latest $count user messages, with their replies and tool activity. Earlier history is replaced by a summary. Attachment-only messages count as one each.';
  }

  @override
  String get contextOperationUndone => 'Undone';

  @override
  String contextEditPreview(String value) {
    return 'About $value tokens after saving. Editing doesn’t immediately change what’s currently in use.';
  }

  @override
  String get contextDetailExcluded => 'Excluded history';

  @override
  String get worldBookNoMoveTargets =>
      'Create another world book to move entries into it.';

  @override
  String worldBookSelectedEntries(int count) {
    return '$count selected';
  }

  @override
  String get contextDetailReplaced => 'Replaced by the summary';

  @override
  String get displaySettingsPageAutoScrollEnabledLabel => 'On';

  @override
  String get contextChangeTitle => 'Confirm what this change will affect';

  @override
  String get contextDetailTitle => 'Summary';

  @override
  String get compressModelGlobal =>
      'Uses the model from Settings, and won’t change it mid-session.';

  @override
  String get wsDeniedMountReadonly => 'Read-only mount. Can’t write.';

  @override
  String get compressRereadDesc =>
      'If the chat has been compressed more than once, this looks back at the originals so fewer details are lost. Uses more tokens this time.';

  @override
  String get toolApprovalSwitchToFullAccess => 'Switch to full access';

  @override
  String get compressUsageInput => 'Summary input';

  @override
  String get contextDetailSummaryLabel => 'The summary the model will see next';

  @override
  String get contextImpactDeleteTitle =>
      'Delete originals that were already compressed?';

  @override
  String get compressAdvancedOff => 'Look back at originals: off';

  @override
  String get contextOperationActive => 'Currently in use';

  @override
  String get compressAdvancedOn => 'Look back at originals: on';

  @override
  String get contextTaskMerging => 'Merging summaries';

  @override
  String contextSampledInfo(int count) {
    return 'Only the selected $count characters were read; the summary replaces the entire selected history range.';
  }

  @override
  String get contextDividerRunning => 'Compressing context';

  @override
  String get contextClearDetails =>
      'Earlier chat won’t be sent to the model from here on. The assistant’s system instructions, memory, and tools still apply.';

  @override
  String get compressCopyResult => 'Copy result';

  @override
  String get contextDetailInUse => 'Currently in use';

  @override
  String get contextImpactDescription =>
      'Related summaries will be undone together. The original chat is kept, and the model won’t be called. Other unrelated summaries stay as they are.';

  @override
  String get compressIncludeAttachmentsDesc =>
      'Includes already extracted attachment text and complete tool records, in their original order. Images are not re-read.';

  @override
  String worldBookEntriesMoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moved $count entries',
      one: 'Moved 1 entry',
    );
    return '$_temp0';
  }

  @override
  String get contextImpactSourceDescription =>
      'This will change the original text, and undo summaries that used it, along with later compressions that depend on those summaries. Other messages are unaffected, and the model won’t be called.';

  @override
  String get contextEditTitle => 'Edit summary';

  @override
  String get compressUsageNext => 'After applying, next send';

  @override
  String get contextSummaryEmpty =>
      'The summary can’t be empty. To leave earlier chat out, use Clear context.';

  @override
  String get toolApprovalDenied => 'Denied';

  @override
  String get contextDetailModel => 'Model · time';

  @override
  String compressIncludeManual(int count) {
    return 'Includes $count manual addition(s) of yours';
  }

  @override
  String contextBudgetInfo(int used, String limit) {
    return 'Next send is about $used / $limit tokens, including room for a reply.';
  }

  @override
  String get contextTaskDismiss => 'Dismiss';

  @override
  String contextUndoBudgetInfo(int used) {
    return 'After undo: about $used tokens, including room for a reply';
  }

  @override
  String get storageSpaceImageInUse => 'In use';

  @override
  String get worldBookSelectionDone => 'Done';

  @override
  String get contextDividerFailed => 'Compression didn’t finish';

  @override
  String get toolPermissionUnboundHint =>
      'No workspace bound: this does not turn on file or shell tools.';

  @override
  String get contextChangeWaiting =>
      'This change will take effect after the current reply and tools finish.';

  @override
  String storageSpaceDeletedUploadsPartial(int deleted, int kept) {
    return 'Deleted $deleted items; kept $kept items that are in use or could not be deleted.';
  }

  @override
  String get contextSourceScopeHint =>
      'Only history after the latest clear is included. This may include older messages outside the normal send window.';

  @override
  String get contextTaskPreparing => 'Preparing compression';

  @override
  String contextImpactUsage(String from, String to) {
    return 'Approx. $from → $to tokens';
  }

  @override
  String contextImpactConfirm(int count) {
    return 'Also undo the next $count related operations';
  }

  @override
  String get contextDividerEdited => 'edited';

  @override
  String get compressAdjust => 'Adjust';

  @override
  String get compressRegenerate => 'Recompress';

  @override
  String get toolPermissionEnabledSnack => 'Full access enabled for this chat';

  @override
  String get contextDetailSuperseded => 'Replaced by a later summary';

  @override
  String get contextTaskQueued => 'Queued — waiting for compression';

  @override
  String get contextNewConversation => 'Create a new chat with the summary';

  @override
  String get contextUnknownLimit => 'unknown limit';

  @override
  String get browserErrActionTimeout =>
      'Operation timed out; outcome unknown. AI can inspect the page before continuing.';

  @override
  String get toolPermissionRequestApprovalDesc =>
      'Kelivo will ask before accessing files outside the workspace, running desktop commands, or using other tools that need approval.';

  @override
  String get contextLimitedInputHint =>
      'Only the selected character window is read. The rest of the replaced history is not included in the summary; original messages remain available.';

  @override
  String get contextTaskCancelled => 'Compression cancelled';

  @override
  String get contextDetailClearTitle => 'Context cleared';

  @override
  String get contextImpactKeep => 'Unchanged';

  @override
  String get contextImpactUndoAlso => 'Also undone';

  @override
  String get contextClearMarker => 'Context cleared';

  @override
  String get toolPermissionScopeThisChat => 'This chat only';

  @override
  String get dataDirectoryTitle => 'Data directory';

  @override
  String get dataDirectoryChange => 'Change directory';

  @override
  String get dataDirectoryChoose => 'Choose an empty local folder';

  @override
  String get dataDirectoryHint =>
      'Choose an empty folder on a local drive. Chat history, attachments and app-managed files move after a restart. Small device settings and system caches stay in their system locations.';

  @override
  String get dataDirectoryPendingHint =>
      'The move is scheduled for the next restart. Your current data remains in place until copying and verification finish. Destination:';

  @override
  String get dataDirectoryRestart => 'Restart and move data';

  @override
  String get dataDirectoryCancelMove =>
      'Cancel move and keep original directory';

  @override
  String get dataDirectoryPreviousHint =>
      'The original copy was retained. Once the new directory has started successfully, you can remove the old copy to free disk space. Clean it before changing directories again.';

  @override
  String get dataDirectoryCleanPrevious => 'Clean up original copy';

  @override
  String get dataDirectoryCleanConfirm =>
      'Remove the retained copy from the directory below? Data in the current directory will be kept. Files changed since the move will not be deleted.';

  @override
  String get dataDirectoryMoving =>
      'Moving and verifying data… Please keep Kelivo open.';

  @override
  String get dataDirectoryStartupFailed => 'Unable to open the data directory';

  @override
  String get dataDirectoryRetry => 'Retry';

  @override
  String get dataDirectoryUnavailable =>
      'The data directory is unavailable. Reconnect the drive or restore the folder to its original location, then retry. No empty database will be created.';

  @override
  String get dataDirectoryIdentityMismatch =>
      'This folder does not match the configured data directory. Restore the original folder and retry.';

  @override
  String get dataDirectoryNotEmpty =>
      'Choose an empty folder. Existing files will not be overwritten.';

  @override
  String get dataDirectoryOverlap =>
      'Choose a separate folder outside the current data directory. Its parent folders and the drive root cannot be used.';

  @override
  String get dataDirectoryLocalOnly =>
      'Choose a local drive rather than a network share.';

  @override
  String get dataDirectoryFinishPrevious =>
      'Finish or cancel the pending move, and clean up the retained copy before choosing another directory.';

  @override
  String get dataDirectoryPendingRestore =>
      'A backup restore is pending. Cancel the directory move and restart to finish restoring, then try the move again.';

  @override
  String get dataDirectorySourceChanged =>
      'The original data has changed since the copy was made. It has been kept. Cancel the pending move before starting a new one; retained copies can be inspected manually.';

  @override
  String get dataDirectoryCopyChanged =>
      'The destination contains unexpected or changed files. The original data has been kept. Check the destination before retrying.';

  @override
  String get dataDirectoryGenericError =>
      'The operation could not finish. Check available disk space, folder permissions and whether another Kelivo process is running, then retry. Existing data has been kept.';

  @override
  String get dataDirectoryCancelHint =>
      'Cancelling keeps any files already copied to the destination. You can inspect and remove that partial copy yourself.';

  @override
  String providerDetailPageBaseUrlExample(String url) {
    return 'e.g. $url';
  }

  @override
  String get providerDetailPageApiKeyExample => 'e.g. sk-…';

  @override
  String get providerDetailPageRequestUrlLabel => 'Request URL';

  @override
  String providerDetailPageUrlWillAppendVersion(String v) {
    return 'No version in URL; $v will be added when you leave the field';
  }

  @override
  String providerDetailPageUrlAppendedVersion(String v) {
    return 'Added $v automatically';
  }

  @override
  String get providerDetailPageUrlTrimmedSlash => 'Removed trailing /';

  @override
  String providerDetailPageUrlMovedPath(String path) {
    return 'Full endpoint detected; $path moved to API Path';
  }

  @override
  String get providerDetailPageUrlEmptyError => 'Required to send requests';

  @override
  String get providerDetailPageUrlInvalidError =>
      'Invalid URL; must start with http:// or https://';

  @override
  String get providerDetailPageRestoreDefaultTooltip => 'Restore default';

  @override
  String get providerDetailPageClearTooltip => 'Clear';

  @override
  String providerDetailPageTestSuccessWithLatency(String ms) {
    return 'Success · $ms ms';
  }

  @override
  String providerDetailPageTestFailedWithCode(String code) {
    return 'Failed · $code';
  }

  @override
  String providerDetailPageTestHintMissingVersion(String url) {
    return 'The URL may be missing a version; try $url';
  }

  @override
  String providerAutoVersionAdded(String v) {
    return 'Added $v automatically';
  }

  @override
  String get providerUndo => 'Undo';

  @override
  String get sidePanelToggle => 'Toggle side panel';

  @override
  String get sidePanelFiles => 'Files';

  @override
  String get sidePanelTopics => 'Topics';

  @override
  String get sidePanelExpand => 'Expand panel';

  @override
  String get sidePanelCollapse => 'Exit expanded';

  @override
  String get sidePanelAllTabs => 'All tabs';

  @override
  String sidePanelMoreTabs(int count) {
    return '$count more';
  }

  @override
  String get sidePanelSearchTabs => 'Search tabs';

  @override
  String get sidePanelOpenFile => 'Open file…';

  @override
  String get sidePanelCloseOthers => 'Close other tabs';

  @override
  String get sidePanelCloseRight => 'Close tabs to the right';

  @override
  String get sidePanelReopenTab => 'Reopen closed tab';

  @override
  String get sidePanelPinned => 'Pinned · can’t close';

  @override
  String get sidePanelMoveTopicsLeft => 'Move topics back to the left…';

  @override
  String get sidePanelPinnedHint =>
      'Topics stay pinned while on the right. Change it in Settings › Display › Topic position.';

  @override
  String get sidePanelEvictedTitle => 'Page unloaded';

  @override
  String sidePanelEvictedBody(int count) {
    return 'Unloaded in the background to save memory (up to $count background pages are kept). Reload to continue browsing.';
  }

  @override
  String get sidePanelEvictedTooltip => 'Unloaded · reload to continue';

  @override
  String get sidePanelFileMissing => 'File unavailable';

  @override
  String sidePanelFileMissingBody(String path) {
    return '$path was deleted or moved.';
  }

  @override
  String get sidePanelRelocate => 'Find again';

  @override
  String sidePanelBackgroundIn(String topic) {
    return 'Running in “$topic”';
  }

  @override
  String sidePanelWidth(int px) {
    return '${px}px';
  }

  @override
  String get sidePanelWidthMax => 'max';

  @override
  String get sidePanelWidthMin => 'min';

  @override
  String get sidePanelRecentFiles => 'Recent outputs and attachments';

  @override
  String get sidePanelOpenExternalUrl => 'Open URL in system browser…';

  @override
  String get sidePanelWebPages => 'Web pages';

  @override
  String get hotkeyToggleSidePanel => 'Toggle side panel';

  @override
  String get hotkeySidePanelNewWeb => 'New web tab';

  @override
  String get hotkeySidePanelFiles => 'Show files';

  @override
  String get hotkeySidePanelExpand => 'Expand side panel';

  @override
  String get hotkeySidePanelReopenTab => 'Reopen closed tab';

  @override
  String get hotkeySidePanelNextTab => 'Next panel tab';

  @override
  String get hotkeySidePanelPreviousTab => 'Previous panel tab';

  @override
  String get hotkeySidePanelAddress => 'Focus web address';

  @override
  String get hotkeySidePanelFocus => 'Cycle chat and panel focus';

  @override
  String get selectionQuote => 'Quote';

  @override
  String selectionQuoteMarker(int index) {
    return '[Quote $index]';
  }

  @override
  String get selectionTranslate => 'Translate';

  @override
  String get selectionAiTranslateIos => 'AI Translate';

  @override
  String get selectionCopyMarkdown => 'Copy as Markdown';

  @override
  String get selectionCopyRich => 'Copy rich text';

  @override
  String get quoteJumpToSource => 'Jump to source';

  @override
  String get quoteRemove => 'Remove quote';

  @override
  String get quoteDuplicate => 'Already quoted';

  @override
  String get quoteLimit => 'Up to 10 quotes per message';

  @override
  String get quoteLocated => 'Jumped to quoted text';

  @override
  String get quoteSourceMissing => 'Source no longer exists';

  @override
  String get selectionRegenerate => 'Regenerate';

  @override
  String get translating => 'Translating…';

  @override
  String get retry => 'Retry';

  @override
  String get recoveryGuideTitle => 'Let’s recover your chats';

  @override
  String get recoveryGuideBody =>
      'Kelivo paused loading your data. We’ll look for local copies so you can choose what to recover. Existing files will be kept.';

  @override
  String get recoverySpaceTitle => 'Some free space is needed';

  @override
  String get recoveryChecksNeedSpace =>
      'Local copies were found, but there is not enough space to check them. This does not mean they are damaged. Free some space, then check again.';

  @override
  String get recoveryChecksUnavailable =>
      'Some local copies could not be checked yet. Their files are still available. Check again, or export your data for help.';

  @override
  String get recoveryRecheckCopies => 'Check local copies again';

  @override
  String get recoveryCopyPreview => 'Copy preview';

  @override
  String get recoveryRestoreRetryBody =>
      'The restore could not be completed. The selected copy has been kept. Check local copies again or reopen Kelivo to continue.';

  @override
  String recoverySpaceAmount(String required, String available) {
    return 'Last check: $available available; at least $required of free space is needed to prepare your data safely.';
  }

  @override
  String get recoveryCopiesNeedUpdate =>
      'Some copies were made by a newer version of Kelivo. Update Kelivo before restoring them. These copies have been kept.';

  @override
  String get imageContextAllowRecall => 'Allow the model to recall images';

  @override
  String get imageContextAllowRecallDescription =>
      'Let view_image retrieve historical images from this conversation when needed. Turning this off does not affect images sent directly with messages, automatic image management, or workspace file access.';

  @override
  String get imageContextTitle => 'Image context';

  @override
  String get imageContextAutomatic => 'Manage history images automatically';

  @override
  String get imageContextDescription =>
      'Manage the images included in this turn. Originals stay in your chat.';

  @override
  String get imageContextIncluded => 'Included';

  @override
  String get imageContextOmitted => 'Not included';

  @override
  String get imageContextExclude => 'Exclude from context';

  @override
  String get imageContextRestore => 'Remove exclusion';

  @override
  String get imageContextExcluded => 'Excluded by you';

  @override
  String get imageContextExcludedWithOriginal => 'Original image excluded';

  @override
  String get imageContextPin => 'Pin image';

  @override
  String get imageContextUnpin => 'Unpin image';

  @override
  String get imageContextAttachAgain => 'Add to composer again';

  @override
  String get imageContextEmpty => 'No images yet';

  @override
  String get imageContextUnavailable =>
      'This image is unavailable in the current context.';

  @override
  String get imageContextEntryDescription =>
      'Review and manage images for this turn';

  @override
  String get imageContextAutomaticDescription =>
      'Set aside older images when the count or image budget is exceeded. Your uploads have priority.';

  @override
  String get imageContextHistoryLimit => 'History image limit';

  @override
  String get imageContextBudgetOnly => 'Use image budget only';

  @override
  String get imageContextActionsHint =>
      'Exclude individual images, pin them for priority, or add them to the composer again.';

  @override
  String get imageContextEmptyDescription =>
      'Images you send or tools read will appear here.';

  @override
  String get imageContextUserImages => 'Your images';

  @override
  String get imageContextToolImages => 'Tool images';

  @override
  String get imageContextAssistantImages => 'Generated images';

  @override
  String imageContextImageNumber(int index) {
    return 'Image $index';
  }

  @override
  String imageContextIncludedCount(int included, int total) {
    return '$included of $total images included';
  }

  @override
  String get imageContextMissing => 'Unavailable';

  @override
  String get imageContextLoadFailed => 'Could not load images. Try again.';

  @override
  String get imageContextUpdateFailed =>
      'Could not save your changes. Try again.';

  @override
  String get contextOperationsTitle => 'Compression and clear history';

  @override
  String get contextOperationsLoadMore => 'Show more';

  @override
  String get contextOperationsDescription =>
      'Review compressions and clears, and undo them if needed.';

  @override
  String get contextOperationsEmpty => 'No records yet';

  @override
  String contextOperationsStored(int count) {
    return '$count saved';
  }

  @override
  String contextOperationsEffective(int summaries, int messages) {
    String _temp0 = intl.Intl.pluralLogic(
      summaries,
      locale: localeName,
      other: '$summaries summaries + ',
      one: '1 summary + ',
      zero: '',
    );
    String _temp1 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages original messages',
      one: '1 original message',
    );
    return 'Next send · $_temp0$_temp1';
  }

  @override
  String get contextOperationsScope =>
      'This uses the current history-length limit. System instructions, memory, tools, and unsent input are also added to the context. Open a record to view its summary, original range, or undo it.';

  @override
  String get contextOperationsLoadFailed =>
      'Couldn’t load these records. Please try again.';

  @override
  String get compressNewConversation => 'Compress into a new chat';

  @override
  String get compressNewConversationDescription =>
      'When on, creates a new chat with the summary and kept messages, and leaves the original chat unchanged. When off, compresses in this chat.';

  @override
  String get contextViewBoundary => 'Jump to where the context was cleared';

  @override
  String get contextFixedStart => 'Fixed context start';

  @override
  String get contextSetFixedStart => 'Start context here';

  @override
  String get contextCancelFixedStart => 'Cancel fixed context start';

  @override
  String get contextFixedStartDescription =>
      'Send history from this message onward, without the rolling message-count limit.';

  @override
  String get contextBeforeFixedStart =>
      'This message is before the fixed context start. Move or cancel the start before regenerating it.';

  @override
  String get contextRegenerateFixedStart =>
      'This reply is the fixed context start, so its question is excluded. Move the start to an earlier message or cancel it before regenerating.';

  @override
  String get responseSpeedLabel => 'Response speed';

  @override
  String get responseSpeedStandard => 'Standard';

  @override
  String get responseSpeedUsageHint =>
      'Faster modes use more quota or credits.';

  @override
  String get responseSpeedLoading => 'Checking availability…';

  @override
  String get responseSpeedUnavailable =>
      'No acceleration tier is available for this model.';

  @override
  String get responseSpeedSaveFailed =>
      'Could not save the response speed. Try again.';

  @override
  String responseSpeedRequestFailed(String mode) {
    return '$mode request failed. Check model and account availability, or switch to Standard and retry.';
  }

  @override
  String get responseSpeedSelectionUnavailable =>
      'The saved speed is no longer available. This chat will use Standard.';

  @override
  String get responseSpeedProviderDependent =>
      'Availability depends on your provider.';

  @override
  String responseSpeedTapTo(String mode) {
    return 'Tap to switch to $mode';
  }

  @override
  String get responseSpeedUltrafastNeedsResponses =>
      'UltraFast requires the Responses API.';

  @override
  String get compressionTemplate => 'Summary template';

  @override
  String get compressionGeneral => 'General';

  @override
  String get compressionCode => 'Code';

  @override
  String get compressionWriting => 'Writing';

  @override
  String get compressionResearch => 'Research';

  @override
  String get compressionRoleplay => 'Roleplay';

  @override
  String get compressionOriginalPrompt => 'My original prompt';

  @override
  String get compressionMore => 'More settings';

  @override
  String get compressionFocus => 'Summary focus (optional)';

  @override
  String get compressionFocusHint => 'For example, decisions and open tasks';

  @override
  String get compressionForConversation => 'For this conversation';

  @override
  String get compressionFollowGlobal => 'Follow global defaults';

  @override
  String get compressionSetGlobal => 'Set as global defaults';

  @override
  String get compressionGlobalDescription =>
      'Only affects conversations that follow the global defaults. Conversations with their own settings are unchanged.';

  @override
  String get compressionAutoTitle => 'Automatic compression';

  @override
  String get compressionAutoOff => 'Off';

  @override
  String get compressionAutoNotify => 'Ask';

  @override
  String get compressionAutoOn => 'Automatic';

  @override
  String get compressionNearLimit =>
      'This chat is close to what the model can hold. You can keep sending, or compress first.';

  @override
  String get compressionKeepTurns => 'Keep recent';

  @override
  String get compressionKeepHint =>
      'A turn is one user message plus the replies and tool activity that follow it.';

  @override
  String get compressionLength => 'Summary length (tokens)';

  @override
  String get compressionTrigger => 'Start at';

  @override
  String get compressionTarget => 'Aim for';

  @override
  String get compressionWindow => 'Auto compression planning window';

  @override
  String get compressionReference => 'Use system prompt, world book and memory';

  @override
  String get compressionReferenceHint =>
      'The summary can draw on the assistant’s system prompt, world book entries matched to this part of the chat, and memories saved at the time. The chat history establishes what happened and what each character knows.';

  @override
  String get compressionInstructionInjections =>
      'Include instruction injections';

  @override
  String get compressionInstructionInjectionsHint =>
      'Send the instruction cards enabled for this chat to the summary model as background references.';

  @override
  String get compressionToolReferences =>
      'Use references for read tool results';

  @override
  String get compressionToolReferencesHint =>
      'Only applies when tools are available. The latest unread results are kept in full. Results already read are kept as references — you can look them up, but not edit them.';

  @override
  String get compressionSummaryScan => 'Match world book keywords in summaries';

  @override
  String get compressionChatModel => 'Follow the current chat model';

  @override
  String get compressionManageTemplates => 'Manage templates';

  @override
  String get compressionLocalPreview => 'Preview request · no model call';

  @override
  String get compressionTry => 'Try a summary · uses model tokens';

  @override
  String get compressionPreviewOnly =>
      'This only creates a preview. Use it after you’ve reviewed it.';

  @override
  String get compressionTemplateChanged =>
      'The new template applies to future summaries only. Existing summaries stay as they are. To fill in details, regenerate from the originals.';

  @override
  String compressionRange(int count, int turns) {
    String _temp0 = intl.Intl.pluralLogic(
      turns,
      locale: localeName,
      other: ' · keep the last $turns turns',
      one: ' · keep the last turn',
      zero: '',
    );
    return 'Summarize $count messages$_temp0';
  }

  @override
  String compressionCalls(int count) {
    return '$count model request(s)';
  }

  @override
  String get compressionActualUsage => 'Summary model usage';

  @override
  String compressionUsageValues(String input, String output) {
    return 'Input $input · output $output tokens';
  }

  @override
  String compressionUsageUnknown(int count) {
    return '$count request(s) didn’t return usage data. That doesn’t mean they were free.';
  }

  @override
  String get compressionIncomplete =>
      'The summary was cut off or refused, and the context is unchanged. Raise the output limit, or try a different model.';

  @override
  String get compressionProviderContextRejected =>
      'The provider reported that the request was too large. Try a model with a larger context.';

  @override
  String get compressionReferenceChanged =>
      'The referenced background has changed. Review this summary, or generate a new one.';

  @override
  String get compressionTargetNotReached =>
      'The result is estimated to use at least as much context as the original. You can review and shorten the summary.';

  @override
  String get compressionTemplateMissing =>
      'The selected template isn’t available. Please choose another.';

  @override
  String get compressionTemplates => 'Templates';

  @override
  String get compressionRecipes => 'Recipes';

  @override
  String get compressionNewTemplate => 'New template';

  @override
  String get compressionEditTemplate => 'Edit template';

  @override
  String get compressionRestoreDefault => 'Restore defaults';

  @override
  String get compressionCopyEdit => 'Copy & edit';

  @override
  String get compressionTemplateName => 'Name';

  @override
  String get compressionPrompt => 'Summary instructions';

  @override
  String get compressionLanguage => 'Output language';

  @override
  String get compressionLanguageConversation => 'Follow the conversation';

  @override
  String get compressionLanguageLegacy =>
      'Keep the original template’s language setting';

  @override
  String get compressionLanguageHint =>
      'Enter a language name or code. You can also use conversation (follow the chat) or legacy (keep the original template).';

  @override
  String get compressionVariables =>
      'You can use these variables. If the prompt doesn’t include the history, it will be appended automatically:';

  @override
  String get compressionDeleteTemplate =>
      'Choose a replacement and delete this template? Summaries already in use, and copies saved in recipes, are kept.';

  @override
  String compressionTemplateReferences(int count) {
    return 'Used as a per-conversation override in $count chat(s).';
  }

  @override
  String get compressionSaveRecipe => 'Save these settings as a recipe';

  @override
  String get compressionBindModel =>
      'Also save the summary model currently selected';

  @override
  String get compressionRecipeHint =>
      'Saving or importing a recipe doesn’t turn on automatic compression, and doesn’t apply it to the current chat. It only adds the recipe to your library.';

  @override
  String get compressionImport => 'Import JSON';

  @override
  String get compressionExport => 'Export JSON';

  @override
  String get compressionCopyJson => 'Copy JSON';

  @override
  String get compressionApplyRecipe => 'Apply recipe';

  @override
  String get compressionInvalidSettings =>
      'Check these values: Compress to must be lower than Start at, and request and token limits must be greater than 0.';

  @override
  String get compressionOverflowAction =>
      'Compress once, then retry the reply that failed';

  @override
  String compressionPlannedCalls(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'About $count requests',
      one: 'About 1 request',
    );
    return '$_temp0';
  }

  @override
  String get compressionGlobalTemplateReference =>
      'Also used as the global default.';

  @override
  String compressionRecipeReferences(int count) {
    return '$count recipe(s) keep their own copy of the template from that time.';
  }

  @override
  String get compressionReplacementTemplate => 'Replacement template';

  @override
  String get compressionGeneralDescription =>
      'Current topic, decisions and unresolved questions.';

  @override
  String get compressionCodeDescription =>
      'Code changes, actual checks and the next engineering step.';

  @override
  String get compressionWritingDescription =>
      'Accepted text, structure, voice and editing constraints.';

  @override
  String get compressionResearchDescription =>
      'Evidence, sources, measurements and uncertainty.';

  @override
  String get compressionRoleplayDescription =>
      'Scene continuity, character state and who knows what.';

  @override
  String compressionLastUsed(String date) {
    return 'Last used: $date';
  }

  @override
  String get compressionManage => 'Manage';

  @override
  String get compressionOutputSettings => 'Summary settings';

  @override
  String get compressionSourceSettings => 'References & original text';

  @override
  String get compressionSavedSettings => 'Preview & saved settings';

  @override
  String get compressionNoRecipes => 'No saved recipes yet';

  @override
  String get compressionNoTemplatesFound => 'No matching templates';

  @override
  String get compressionBuiltIn => 'Built-in';

  @override
  String get compressionGlobalDefault => 'Global default';

  @override
  String get compressionCustomLanguage => 'Other language';

  @override
  String get compressionCustomLanguageHint =>
      'Language name or code, e.g. Japanese / ja';

  @override
  String get compressionLibraryTitle => 'Templates & recipes';

  @override
  String get compressionBuiltInTemplates => 'Built-in templates';

  @override
  String get compressionMyTemplates => 'My templates';

  @override
  String get compressionSearchTemplates => 'Search templates';

  @override
  String get compressionSearchRecipes => 'Search recipes';

  @override
  String get compressionRecipeCreateHint =>
      'Save a recipe from More settings to reuse a configuration.';

  @override
  String get compressionTurnUnit => 'turns';

  @override
  String get compressionRequestTimeout => 'Compression request timeout';

  @override
  String get compressionMinuteUnit => 'min';

  @override
  String get compressionRequestTimeoutDefault => 'Default';

  @override
  String get compressionRequestTimeoutHint =>
      'Enter a number of minutes greater than 0. Leave blank to keep the current default (5 minutes for server-side compression). When summarizing in parts, each part and the merge is timed separately.';

  @override
  String compressionRequestTimedOut(num minutes) {
    return 'Compression stopped after $minutes minutes and the context is unchanged. Try again, or allow a longer timeout.';
  }

  @override
  String get compressionAdvancedOptions => 'Compression details';

  @override
  String get compressionAdvancedHint =>
      'Background references, original history, and planning estimates';

  @override
  String get compressionAutomaticWindow => 'Auto';

  @override
  String compressionSummaryWindowEstimate(String tokens, String source) {
    return 'Summary model window · $tokens tokens · $source';
  }

  @override
  String get compressionAutoOffHint => 'Compress manually whenever you need.';

  @override
  String get compressionAutoNotifyHint =>
      'You’ll be notified when usage is close to the limit, and you decide when to compress.';

  @override
  String get compressionAutoOnHint =>
      'When usage reaches the set percentage, earlier history is summarized automatically. This uses additional model tokens.';

  @override
  String get compressionBudgetHint =>
      'These percentages are based on the input capacity still available.';

  @override
  String get compressionPreviewAction => 'Local preview';

  @override
  String get compressionSaveRecipeAction => 'Save recipe';

  @override
  String get compressionManualRange => 'History range';

  @override
  String get compressionScopeKeepHint =>
      'Keep the most recent turns as-is, and summarize earlier history. Automatic compression uses this same turn count.';

  @override
  String get compressionScopeAllHint =>
      'Summarize all history currently in context, without keeping a separate recent original. The original messages can still be viewed.';

  @override
  String get compressionScopeStartHint =>
      'Within the character limit, compress earlier complete messages. Messages not selected stay as original text.';

  @override
  String get compressionScopeRecentHint =>
      'Within the character limit, compress more recent complete messages. Messages not selected stay as original text.';

  @override
  String get compressionAutoKeepHint =>
      'Automatic compression keeps recent turns when there is room. It can summarize additional older turns and always protects the current request.';

  @override
  String get requestBudgetTitle => 'Image & request budgets';

  @override
  String get requestBudgetInherited => 'Inherited';

  @override
  String get requestBudgetCustom => 'Custom';

  @override
  String get requestBudgetReset => 'Reset';

  @override
  String get requestBudgetSingleImage => 'Single image (MiB)';

  @override
  String get requestBudgetTotalImages => 'All images (MiB)';

  @override
  String get requestBudgetUnlimited => 'No limit';

  @override
  String get requestBudgetImageCount => 'Image count';

  @override
  String get requestBudgetBody => 'Request body (MiB)';

  @override
  String get requestBudgetProviderHelp =>
      'Local checks before sending, not provider limits. Leave a field empty to use the default shown. Image sizes include Base64 encoding; request size includes the complete JSON body.';

  @override
  String get requestBudgetModelHelp =>
      'Override local sending limits for this model. Empty fields inherit the provider settings shown. Image sizes include Base64 encoding; request size includes the complete JSON body.';

  @override
  String get requestBudgetRetentionHelp =>
      'Automatic image management uses these limits and any image count you set in Image context. Larger budgets can increase device memory use.';

  @override
  String get requestBudgetInvalid =>
      'Enter positive sizes and a positive whole image count, or leave fields empty to inherit.';

  @override
  String requestBudgetBytes(String mib, int bytes) {
    return '$mib MiB ($bytes bytes)';
  }

  @override
  String requestBudgetSingleError(int index, String actual, String limit) {
    return 'Kelivo local preflight: image $index has an encoded size of $actual, exceeding the single-image limit of $limit.';
  }

  @override
  String requestBudgetTotalError(String actual, String limit) {
    return 'Kelivo local preflight: encoded images total $actual, exceeding the image budget of $limit.';
  }

  @override
  String requestBudgetCountError(String actual, int limit) {
    return 'Kelivo local preflight: the request contains $actual images, exceeding the limit of $limit.';
  }

  @override
  String requestBudgetBodyError(String actual, String limit) {
    return 'Kelivo local preflight: the complete request body is $actual, exceeding the request budget of $limit.';
  }

  @override
  String get requestBudgetPinnedError => 'This image is pinned.';

  @override
  String get requestBudgetImageHint =>
      'Open Image context to review included images and pins. Reduce image size or count, unpin older images, or adjust the budget in provider/model settings.';

  @override
  String get requestBudgetBodyHint =>
      'Shorten or compress the conversation, including tool results, or adjust the request body budget in provider/model settings.';

  @override
  String imageContextEncodedSize(String size) {
    return '$size MiB encoded';
  }

  @override
  String get imageContextPinned => 'Pinned';

  @override
  String get imageContextSizeUnknown => 'Size checked when sending';

  @override
  String requestBudgetAtLeast(String value) {
    return 'at least $value';
  }

  @override
  String get compressionNativeTitle => 'Use OpenAI server-side compression';

  @override
  String get compressionNativeHint =>
      'Uses the current chat model, and compression happens on the server. If automatic compression is on in this chat, it will use this method too. Your provider needs to support OpenAI’s Responses API.';

  @override
  String get compressionNativeScopeHint =>
      'Keep the most recent turns as-is, and send earlier history to server-side compression. Automatic server-side compression uses this same count; the text-summary count is unchanged.';

  @override
  String get compressionNativeLabel => 'Server-side compression';

  @override
  String get compressionNativeDescription =>
      'The server’s compressed result is saved locally and will be used on the next send. It can’t be viewed or edited as text. Original messages are kept, and you can undo this compression.';

  @override
  String get compressionNativeIncomplete =>
      'The server didn’t return a complete compressed result. The original context is unchanged.';

  @override
  String get compressionNativeScopeChanged =>
      'This server-side result belongs to another connection or account. Switch back to the original connection to continue, or undo this compression in the chat that still has the originals and create a text summary.';

  @override
  String get compressionNativeTokenHint =>
      'Token usage for server-side compression is reported by the server.';

  @override
  String get compressionNativeCopyHint =>
      'The new chat only keeps the complete server-side result and the recent turns you kept. Originals stay in the original chat and can’t be restored by undoing here.';

  @override
  String get compressionNativeInputOverride =>
      'A custom input parameter in the model or assistant settings would overwrite the server-side result. Remove that parameter before continuing.';

  @override
  String get compressionNativeAllHint =>
      'Send all current history to server-side compression, without keeping a separate recent original. Original messages can still be viewed.';

  @override
  String get compressionNativeAutoHint =>
      'When usage reaches the set percentage, the current chat model runs server-side compression, then sending continues. If it fails, the original context is kept and it won’t fall back to a text summary.';

  @override
  String get languageDisplayRussian => 'Russian';

  @override
  String get languageDisplayTurkish => 'Turkish';

  @override
  String get languageDisplayBangla => 'Bangla';

  @override
  String get languageDisplayArabic => 'Arabic';

  @override
  String get translationLanguageManagerTitle => 'Translation languages';

  @override
  String get translationLanguageManagerHint =>
      'Turn on the languages to show. Drag to reorder.';

  @override
  String get translationLanguageManagerAdd => 'Add language';

  @override
  String get translationLanguageManagerEdit => 'Edit language';

  @override
  String get translationLanguageManagerDelete => 'Delete language';

  @override
  String get translationLanguageManagerName => 'Language name';

  @override
  String get translationLanguageManagerFlag => 'Flag emoji (optional)';

  @override
  String get translationLanguageManagerInvalidFlag =>
      'Enter a single flag emoji.';

  @override
  String get translationLanguageManagerAddAction => 'Add';

  @override
  String get translationLanguageManagerDuplicate =>
      'This language is already in the list.';

  @override
  String get translationLanguageManagerShown => 'Shown in menus';

  @override
  String get translationLanguageManagerHidden => 'Hidden';

  @override
  String get translationLanguageManagerKeepOne =>
      'Keep at least one translation language visible.';

  @override
  String get translationLanguageManagerSaveFailed =>
      'Could not save the translation languages. Try again.';

  @override
  String sideDrawerDeleteConfirmContent(String title) {
    return 'Delete \"$title\"?';
  }

  @override
  String get backupPageCherryImportWarning =>
      'This feature is experimental. It imports assistants, conversations, providers, and files. Some providers require /v1 or /v1beta at the end of the base URL. Back up your data before importing. Continue to choose a file?';

  @override
  String get themePaletteDefault => 'Default';

  @override
  String get themePaletteBlue => 'Aether Blue';

  @override
  String get themePaletteGreen => 'Bamboo Green';

  @override
  String get themePalettePurple => 'Twilight Purple';

  @override
  String get themePaletteYellow => 'Amber Gold';

  @override
  String get themePaletteSmokyRose => 'Smoky Rose';

  @override
  String get themePaletteTerracotta => 'Terracotta Clay';

  @override
  String get themePaletteMonochrome => 'Frost Gray';

  @override
  String get themePaletteDocument => 'Verdant Mint';

  @override
  String get themePaletteCustom => 'Custom';

  @override
  String get statsPageClose => 'Close';

  @override
  String get statsPageRangeToday => 'Today';

  @override
  String get statsPageRangeLast7Days => '7 Days';

  @override
  String get statsPageRangeThisMonth => 'This Month';

  @override
  String get statsPageTabOverview => 'Overview';

  @override
  String get statsPageTabRequests => 'Requests';

  @override
  String get statsPageHeatMessages => 'Messages';

  @override
  String statsPageHeatmapDayDetails(
    String date,
    String messages,
    String tokens,
    String cost,
  ) {
    return '$date\nMessages: $messages\nTokens: $tokens\nCost: $cost';
  }

  @override
  String get statsPageMetricTokens => 'Tokens';

  @override
  String get statsPageMetricCost => 'Cost';

  @override
  String get statsPageMetricRequests => 'Requests';

  @override
  String statsPageHeatmapSummary(int active, int streak) {
    return 'Past year · $active active days · longest streak $streak days';
  }

  @override
  String get statsPageCostTitle => 'Spent';

  @override
  String statsPageCostChange(String change) {
    return '$change vs. previous period';
  }

  @override
  String statsPageRequestCount(String count) {
    return '$count requests';
  }

  @override
  String statsPageRequestTimes(String count) {
    return '$count×';
  }

  @override
  String statsPageTokenCount(String count) {
    return '$count tokens';
  }

  @override
  String statsPageCacheHit(String rate) {
    return 'Cache hit $rate';
  }

  @override
  String get statsPageByProvider => 'By Provider';

  @override
  String get statsPageByModel => 'By Model';

  @override
  String get statsPageByPurpose => 'By Purpose';

  @override
  String get statsPageByAssistant => 'By Assistant';

  @override
  String get statsPageDimensionProvider => 'Provider';

  @override
  String get statsPageOther => 'Other';

  @override
  String get statsPageTrendTitle => 'Trend';

  @override
  String get statsPageCompositionTitle => 'Token Breakdown';

  @override
  String get statsPageUncachedInput => 'Uncached input';

  @override
  String get statsPageCacheRead => 'Cache read';

  @override
  String get statsPageCacheWrite => 'Cache write';

  @override
  String get statsPageOutput => 'Output';

  @override
  String get statsPageReasoning => 'Of which reasoning';

  @override
  String get statsPageCacheHint =>
      'Cache reads are billed at the cache price, so a higher hit rate makes the same input cheaper.';

  @override
  String get statsPagePurposeTitle => 'Purpose';

  @override
  String get statsPagePurposeHint =>
      'Requests besides chat are counted here too';

  @override
  String get statsPagePurposeChat => 'Chat';

  @override
  String get statsPagePurposeToolRound => 'Tool rounds';

  @override
  String get statsPagePurposeTitleGeneration => 'Titles';

  @override
  String get statsPagePurposeSummary => 'Summaries';

  @override
  String get statsPagePurposeTranslate => 'Translation';

  @override
  String get statsPagePurposeOcr => 'OCR';

  @override
  String get statsPagePurposeSuggestion => 'Suggestions';

  @override
  String get statsPagePurposeMemory => 'Memory';

  @override
  String get statsPagePurposeCompression => 'Context compression';

  @override
  String get statsPagePurposeScheduled => 'Scheduled tasks';

  @override
  String get statsPagePurposeMedia => 'Creation';

  @override
  String get statsPageModelTitle => 'Models';

  @override
  String get statsPageRequestsColumn => 'Requests';

  @override
  String get statsPageInputColumn => 'Input';

  @override
  String get statsPageOutputColumn => 'Output';

  @override
  String get statsPageCacheHitColumn => 'Cache hit';

  @override
  String get statsPageSpeedColumn => 'Speed';

  @override
  String get statsPageCostColumn => 'Cost';

  @override
  String get statsPageTimeColumn => 'Time';

  @override
  String get statsPageDurationColumn => 'Duration';

  @override
  String statsPageSpeedValue(String speed) {
    return '$speed tok/s';
  }

  @override
  String get statsPageEstimatedHint =>
      '≈ marks usage the provider did not report; it was estimated locally.';

  @override
  String get statsPageUnpriced => 'No price';

  @override
  String get statsPageSetPrice => 'Set price';

  @override
  String get statsPageShowMore => 'Show more';

  @override
  String get statsPageShowLess => 'Show less';

  @override
  String get statsPageConversationTitle => 'Top Conversations';

  @override
  String get statsPageModelUsageTitle => 'Model Usage';

  @override
  String get statsPageAssistantUsageTitle => 'Assistant Usage';

  @override
  String get statsPageTopicVolumeTitle => 'Topic Volume';

  @override
  String get statsPageTopicColumn => 'Topic';

  @override
  String get statsPageMessagesColumn => 'Messages';

  @override
  String get statsPageTopicsColumn => 'Topics';

  @override
  String get statsPageShowAll => 'Show all';

  @override
  String get statsPageRankEmpty => 'Nothing yet';

  @override
  String get statsPageDeletedConversation => 'Deleted conversation';

  @override
  String get statsPageDeletedAssistant => 'Deleted assistant';

  @override
  String get statsPageQuotaTitle => 'Subscription Quota';

  @override
  String get statsPageEmptyBody =>
      'Usage is recorded from your next message on. Deleting a conversation does not erase what it already used.';

  @override
  String statsPageUnpricedNotice(int count, String tokens) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count models have no price',
      one: '1 model has no price',
    );
    return '$_temp0; $tokens tokens are not included in the cost.';
  }

  @override
  String statsPageOtherCurrencyNotice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests are',
      one: '1 request is',
    );
    return '$_temp0 priced in another currency and not included. Set an exchange rate to include them.';
  }

  @override
  String get statsPageFootnote =>
      'Costs are estimated locally from your prices, rates and exchange rate. Your provider\'s bill is authoritative.';

  @override
  String get statsPageReprice => 'Recalculate at current prices';

  @override
  String get statsPageRepriceBody =>
      'Costs in the selected date range will be recalculated with today\'s model prices, provider rates and exchange rate. Requests whose model no longer has a price keep their cost.';

  @override
  String get statsPageCurrencyTitle => 'Display currency';

  @override
  String get statsPageCurrencyRateLabel => 'Exchange rate';

  @override
  String get statsPageCurrencyRateHint =>
      'Used to convert prices listed in the other currency. Leave empty to keep them unconverted.';

  @override
  String get statsPageRequestStopped => 'Stopped';

  @override
  String get statsPageRequestFailed => 'Failed';

  @override
  String get statsPageRequestBackfilled => 'History';

  @override
  String providerPricingTitle(String name) {
    return 'Pricing · $name';
  }

  @override
  String get providerPricingEntry => 'Pricing';

  @override
  String get providerPricingRateLabel => 'Price rate';

  @override
  String get providerPricingRateSuffix => '× list price';

  @override
  String get providerPricingRateHint =>
      'What this provider bills relative to the model\'s list price. 1 means the list price.';

  @override
  String get providerPricingTopUpLabel => 'Top-up rate';

  @override
  String get providerPricingTopUpSuffix => '= 1 credit';

  @override
  String get providerPricingTopUpHint =>
      'What one unit of this provider\'s credit cost you. Leave empty to use the list currency.';

  @override
  String get providerPricingExampleTitle =>
      'A model listed at \$1.00 per million tokens costs';

  @override
  String get providerPricingExampleList => 'List price';

  @override
  String providerPricingExampleRate(String rate) {
    return '× price rate $rate';
  }

  @override
  String providerPricingExampleTopUp(String rate) {
    return '× top-up rate $rate';
  }

  @override
  String get compressionNativeImported => 'Server-side compression loaded';

  @override
  String get compressionNativeImportedDescription =>
      'This chat starts with the server-side compressed result and the most recent turns. The result can’t be viewed or edited as text. Earlier originals remain in the original chat and can’t be restored by undoing here.';

  @override
  String get compressionNativeOpenSource => 'Open original chat';

  @override
  String get compressionNativeOriginalsUnavailable =>
      'This chat has no originals for the loaded server-side result. You can keep using server-side compression, or go back to the original chat to view the originals or create a text summary.';

  @override
  String get compressionNativeTemporaryCopyHint =>
      'The new temporary chat only keeps the complete server-side result and recent turns. When you leave the original temporary chat, it and any originals not carried over are deleted and can’t be restored here.';

  @override
  String get compressionNativeSourceUnavailable =>
      'This chat has the complete server-side result and the recent turns you kept. The original chat is no longer available. Originals not copied here can’t be restored, and the result can’t be viewed or edited as text.';

  @override
  String get modelDetailSheetImageGenerationModel => 'Image model';

  @override
  String get modelDetailSheetImageGenerationAuto => 'Auto';

  @override
  String get modelDetailSheetImageGenerationComplexity => 'Image complexity';

  @override
  String get modelDetailSheetImageGenerationComplexityDefault => 'Default';

  @override
  String get modelDetailSheetImageGenerationComplexityLow => 'Low';

  @override
  String get modelDetailSheetImageGenerationComplexityMedium => 'Medium';

  @override
  String get modelDetailSheetImageGenerationComplexityHigh => 'High';

  @override
  String get modelDetailSheetImageGenerationComplexityDescription =>
      'Controls image planning separately from chat reasoning. Default uses server behavior and may inherit chat reasoning.';

  @override
  String get modelDetailSheetImageGenerationOAuthHint =>
      'ChatGPT sign-in may use a different image model. Model and complexity settings depend on server support.';

  @override
  String get imageGenerationComplexityErrorHint =>
      'Set chat reasoning to Auto and image complexity to Default, then retry image generation. ChatGPT sign-in may use a different image model or reject explicit complexity.';

  @override
  String get workspaceEnvNativeShellTitle => 'Default shell';

  @override
  String get workspaceEnvNativeShellHint =>
      'Leave empty for automatic detection. Otherwise, enter the absolute path to PowerShell, cmd, or a shell that supports -lc (such as bash, zsh, or fish). This setting applies only to this device.';

  @override
  String get workspaceEnvNativeShellInvalid =>
      'Could not start this shell. Check its absolute path and supported command syntax.';

  @override
  String get workspaceEnvNativeShellUnavailable => 'Shell unavailable';

  @override
  String get workspaceEnvNativeShellDetect => 'Detect again';

  @override
  String get workspaceEnvNativeShellSave => 'Save';

  @override
  String get desktopAutostartTitle => 'Launch at startup';

  @override
  String get desktopAutostartDescription =>
      'Start Kelivo when you sign in to this computer.';

  @override
  String get desktopAutostartHiddenTitle => 'Hide to tray on automatic startup';

  @override
  String get desktopAutostartHiddenDescription =>
      'Requires launch at startup and the tray icon. Opening Kelivo manually still shows the window.';

  @override
  String get desktopAutostartUnsupported =>
      'Launch at startup requires macOS 13 or later.';

  @override
  String get desktopAutostartError =>
      'Could not apply the startup setting. Check this app in your system startup or login-item settings and try again.';

  @override
  String get compressionOutputBudget => 'Total output limit (tokens)';

  @override
  String get compressionOutputBudgetHint =>
      'Includes thinking and the summary itself. Leave blank to use the summary length. If thinking is on, you can raise this limit without making the summary longer. The model’s own output limit still applies.';

  @override
  String get responseOutputLimitReached =>
      'Response truncated: the output limit includes reasoning. Increase the output limit or reduce reasoning before retrying.';

  @override
  String responseContextLimitReached(int inputTokens, int contextWindow) {
    return 'Response truncated: this request used $inputTokens input tokens, close to the $contextWindow-token context limit. Shorten the context before retrying.';
  }

  @override
  String get responseRetryWithoutImages =>
      'Retry without images (keep originals)';

  @override
  String get browserOperationTimeout => 'Operation timeout';

  @override
  String get browserOperationTimeoutDescription =>
      'Maximum wait for a browser command. The assistant can check the page after a timeout.';

  @override
  String browserOperationTimeoutSeconds(int seconds) {
    return '$seconds seconds';
  }

  @override
  String get browserErrObservationRequired =>
      'Inspect the page before continuing; the previous operation is unconfirmed.';

  @override
  String get storageAttachmentRetention => 'Auto-clean attachments';

  @override
  String get storageAttachmentRetentionDays => 'Days before cleanup';

  @override
  String get storageAttachmentRetentionImmediately => 'Clean immediately';

  @override
  String get storageAttachmentRetentionHint =>
      'After you delete messages or chats, automatically remove images and files that are no longer used.';

  @override
  String get storageAttachmentUnused => 'Unused';

  @override
  String storageAttachmentPending(String date) {
    return 'Waiting for cleanup · $date';
  }

  @override
  String storageAttachmentConversations(String names) {
    return 'Chats: $names';
  }

  @override
  String get storageAttachmentCleanUnused => 'Clean unused';

  @override
  String get storageAttachmentProtectedHint =>
      'Files still in use will be kept.';

  @override
  String storageAttachmentDeleteConfirm(int count) {
    return 'Delete $count unused files now? Files that are still in use will be kept.';
  }

  @override
  String get storageAttachmentRetentionDelayed => 'Clean later';

  @override
  String get storageAttachmentRetentionInvalidDays => 'Enter 1–3650 days.';

  @override
  String get storageAttachmentDeleteLocalImage => 'Delete local image';

  @override
  String get storageAttachmentDeleteLocalImageConfirm =>
      'Delete this image from this device? The chats listed below will keep their messages, but the image will no longer be available to view or send.';

  @override
  String get storageAttachmentRetained =>
      'The attachment was kept. Its usage changed or another feature still needs it.';

  @override
  String get storageAttachmentImageDeleted => 'Image deleted';

  @override
  String get storageAttachmentFileDeleted => 'File deleted';

  @override
  String get storageAttachmentDeleting => 'Deleting attachments…';

  @override
  String get storageAttachmentFilesCleanupHint =>
      'Select files to delete them, including chat attachments. Use “Clean unused” to keep all files in use.';

  @override
  String get storageAttachmentImagesCleanupHint =>
      'Select photos to delete. Tap a chat name below a photo to view its original message.';

  @override
  String get storageAttachmentShowUsage => 'Usage details';

  @override
  String storageImagesConfirmRemoval(int count, int chats) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count local images',
      one: '$count local image',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chats,
      locale: localeName,
      other:
          '$chats chats will show “Image deleted” in place of their pictures.',
      one: '$chats chat will show “Image deleted” in place of its pictures.',
      zero: 'No chats use these images.',
    );
    return 'Delete $_temp0? $_temp1';
  }

  @override
  String storageFilesConfirmRemoval(int count, int chats) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count local files',
      one: '$count local file',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chats,
      locale: localeName,
      other: '$chats chats will keep the filenames and show “File deleted”.',
      one: '$chats chat will keep the filenames and show “File deleted”.',
      zero: 'No chats use these files.',
    );
    return 'Delete $_temp0? $_temp1';
  }

  @override
  String storageAttachmentKeptCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected attachments will be kept.',
      one: '$count selected attachment will be kept.',
    );
    return '$_temp0';
  }

  @override
  String get storageAttachmentCopiesPending =>
      'Attachments deleted. Kelivo will retry cleaning up their chat copies.';

  @override
  String get storageAttachmentImageFrozen =>
      'This image is protected because a compressed chat context may still send a saved copy.';

  @override
  String get storageImageShowSource => 'View original message';

  @override
  String get storageImageSourceNotFound =>
      'No message using this image was found in the current version of this chat.';

  @override
  String get storageImageSourceBusy =>
      'A reply is being generated. Try again when it finishes.';

  @override
  String get storageImageSourceFailed =>
      'Couldn’t look up the original message. Try again.';

  @override
  String get storageAttachmentDetailsTitle => 'File info';

  @override
  String get compressionCarryTitle => 'Keep my messages verbatim';

  @override
  String get compressionCarryHint =>
      'From the part that becomes a summary, your own messages are sent to the model as you wrote them, not just as the summary retells them.';

  @override
  String get compressionCarryCountLabel => 'Send the latest';

  @override
  String get compressionCarryUnit => 'messages';

  @override
  String get compressionCarryAll => 'As many as fit';

  @override
  String get compressionCarryAllHint =>
      'No set number. Starts from the newest and goes back until it’s nearly full; if the oldest one is too long, only its start and end are sent.';

  @override
  String get compressionCarryEarlier =>
      'Also bring back messages from earlier summaries';

  @override
  String get compressionCarryEarlierHint =>
      'Your messages from parts compressed earlier can be included too.';

  @override
  String compressionCarryPreview(int count, int replyCount, String tokens) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count user messages',
      one: '1 user message',
    );
    String _temp1 = intl.Intl.pluralLogic(
      replyCount,
      locale: localeName,
      other: '$replyCount replies',
      one: '1 reply',
    );
    return '$_temp0 · $_temp1 · about $tokens tokens';
  }

  @override
  String get compressionCarryNone =>
      'The part being summarized has no messages from you.';

  @override
  String compressionCarryNotFit(int count) {
    return '$count older messages don’t fit and won’t be sent this time.';
  }

  @override
  String compressionCarryMoreRows(int count) {
    return '$count more';
  }

  @override
  String get compressionCarryOverBudget =>
      'These messages would likely be more than the current model can take. Send fewer, or switch to a model with a larger context.';

  @override
  String compressionCarryFitAction(int count) {
    return 'Change to $count';
  }

  @override
  String get compressionCarryTruncated =>
      'Too long; only the start and end are sent';

  @override
  String get compressionCarryAutoToo =>
      'Automatic compression will do the same.';

  @override
  String get compressionCarryNewChatText =>
      'Images and files aren’t carried to the new chat; only the text is.';

  @override
  String get compressionCarryServerKeeps =>
      'This service keeps your earlier messages on its own when compressing.';

  @override
  String get contextDetailCarried => 'Sent as written';

  @override
  String contextDetailCarriedCount(int count) {
    return '$count of your earlier messages';
  }

  @override
  String get contextDetailServerKept => 'Kept by the service';

  @override
  String get contextCarriedEditHint =>
      'This only changes the text sent to the model. The original message in the chat stays the same.';

  @override
  String get contextCarriedEmpty =>
      'This can’t be empty. To stop sending it, choose “Stop sending”.';

  @override
  String get contextCarriedRemove => 'Stop sending';

  @override
  String get contextCarriedRemoveConfirm =>
      'This won’t be sent to the model anymore. The original message in the chat isn’t affected.';

  @override
  String get contextCarriedSourceDeleted =>
      'The original was deleted; only this text remains';

  @override
  String get compressionCarryReply => 'Include the reply too';

  @override
  String compressionCarryReplyTokens(String tokens) {
    return '+about $tokens';
  }

  @override
  String get compressionCarryReplyInKept =>
      'The reply is already in the kept turns';

  @override
  String get contextCarriedReplyLabel => 'The reply';

  @override
  String get contextCarriedRemoveReply => 'Don’t send the reply';

  @override
  String get imageEditorCancel => 'Cancel';

  @override
  String get imageEditorDone => 'Done';

  @override
  String get imageEditorUndo => 'Undo';

  @override
  String get imageEditorRedo => 'Redo';

  @override
  String get imageEditorToolCrop => 'Crop';

  @override
  String get imageEditorToolDraw => 'Draw';

  @override
  String get imageEditorToolText => 'Text';

  @override
  String get imageEditorToolMosaic => 'Mosaic';

  @override
  String get imageEditorPen => 'Pen';

  @override
  String get imageEditorArrow => 'Arrow';

  @override
  String get imageEditorEraser => 'Eraser';

  @override
  String get imageEditorAspectFree => 'Free';

  @override
  String get imageEditorAspectOriginal => 'Original';

  @override
  String get imageEditorRotate => 'Rotate left';

  @override
  String get imageEditorFlip => 'Flip';

  @override
  String get imageEditorTextPlain => 'Plain';

  @override
  String get imageEditorTextOutline => 'Outline';

  @override
  String get imageEditorTextFill => 'Fill';

  @override
  String get imageEditorAlign => 'Align';

  @override
  String get imageEditorMosaicBrush => 'Brush';

  @override
  String get imageEditorMosaicRect => 'Box';

  @override
  String get imageEditorDiscardTitle => 'Discard changes?';

  @override
  String get imageEditorKeepEditing => 'Keep editing';

  @override
  String get imageEditorDiscard => 'Discard';

  @override
  String get imageEditorProcessFailed => 'Couldn\'t process image';

  @override
  String get imageEditorRetry => 'Retry';

  @override
  String get imageEditorRemove => 'Remove';

  @override
  String get imageEditorRestore => 'Revert';

  @override
  String imageEditorColor(String color) {
    return 'Color $color';
  }

  @override
  String get imageViewerPageEditButton => 'Edit';

  @override
  String get imageViewerPageFileSize => 'Image size';

  @override
  String get compressionCarryModeCount => 'Latest messages';

  @override
  String get compressionCarryListTitle => 'Message preview';

  @override
  String get compressionCarrySelectAllReplies => 'Select all replies';

  @override
  String get compressionCarryDeselectAllReplies => 'Deselect all replies';

  @override
  String get compressionCarryPairNotFit =>
      'This message and its reply exceed the remaining budget. Both will be left out.';

  @override
  String compressionCarryImageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images',
      one: '1 image',
    );
    return '$_temp0';
  }

  @override
  String compressionCarryAttachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attachments',
      one: '1 attachment',
    );
    return '$_temp0';
  }

  @override
  String get compressionCarryNoText => 'No message text';

  @override
  String get compressionCarryInvalidCount => 'Enter a number from 1 to 10,000.';

  @override
  String get backupRunningInBackground =>
      'Backup will continue in the background';

  @override
  String backupBackgroundFailed(String error) {
    return 'Background backup failed: $error';
  }

  @override
  String get backupAutoEnableTitle => 'Back up automatically when due';

  @override
  String get backupAutoEnableHint =>
      'When the scheduled time arrives, Kelivo backs up while the app is in the foreground. If the app is closed or killed, the backup does not keep running and is not resumed; the next time you open the app, a single full backup runs if it is still due.';

  @override
  String get backupAutoDestinationTitle => 'Automatic backup destination';

  @override
  String get backupAutoDestinationWebDav => 'WebDAV';

  @override
  String get backupAutoDestinationS3 => 'S3';

  @override
  String get backupAutoDestinationLocal => 'Local folder';

  @override
  String get backupAutoNeedRemoteHint => 'Set up WebDAV or S3 first.';

  @override
  String get backupAutoNeedDestinationHint =>
      'Set up WebDAV or S3, or choose a local folder first.';

  @override
  String get backupAutoNeedFolderHint => 'Choose a backup folder first.';

  @override
  String get backupAutoLocalFolderChoose => 'Choose folder…';

  @override
  String get backupAutoLocalFolderChange => 'Change folder';

  @override
  String get backupAutoLocalFolderInvalid =>
      'Choose a folder outside the app\'s own data directory.';

  @override
  String get backupAutoLocalRetentionTitle => 'Keep at most';

  @override
  String backupAutoLocalRetentionCount(int count) {
    return '$count backups';
  }

  @override
  String get backupAutoLocalRetentionUnlimited => 'No limit';

  @override
  String get backupAutoLocalNow => 'Back up to this folder now';

  @override
  String get backupAutoLocalDirUnavailable =>
      'Can\'t write to the chosen folder. Check that it is still available, or choose another one. Kelivo won\'t change the saved location on its own.';

  @override
  String get backupAutoLocalDirPermission =>
      'You don\'t have permission to write to the chosen folder. Please choose the folder again. Kelivo won\'t change the saved location on its own.';

  @override
  String get backupAutoLocalDirFull =>
      'There isn\'t enough disk space, so the backup didn\'t finish. Your earlier backups are still there.';

  @override
  String get backupAutoLocalBookmarkLost =>
      'Kelivo can\'t access the chosen folder. Please choose it again. The saved location won\'t be changed automatically.';

  @override
  String get backupAutoNextTitle => 'Next automatic backup';

  @override
  String get backupAutoRememberPasswordTitle =>
      'Remember the password on this device?';

  @override
  String get backupAutoRememberPasswordMessage =>
      'Remember the password on this device so automatic backups can run. It stays on this device and is never uploaded.';

  @override
  String get backupAutoRememberPasswordConfirm => 'Remember';

  @override
  String get backupAutoRememberPasswordDecline => 'Not now';

  @override
  String get backupAutoRememberDeclined =>
      'Automatic backup was not turned on. You\'ll still get a reminder when it\'s due.';

  @override
  String get backupAutoKeychainUnavailable =>
      'Kelivo can’t access the system keychain for the backup password. You can still back up manually.';

  @override
  String get backupAutoSucceeded => 'Automatic backup finished';

  @override
  String backupAutoFailed(String error) {
    return 'Automatic backup failed: $error';
  }

  @override
  String get backupAutoFailedPassword =>
      'Automatic backup failed: the password is incorrect.';

  @override
  String get backupReminderSidebarSubtitleAutoFailed =>
      'The automatic backup didn\'t finish. Check the network or back up manually.';

  @override
  String get backupEncryptionOnHintRemembered =>
      'Backups are encrypted. The password is saved on this device.';

  @override
  String get backupRememberPasswordOnDevice =>
      'Remember password on this device';

  @override
  String get backupForgetDisablesAutomaticHint =>
      'Turning this off also turns off automatic backups.';

  @override
  String get backupManualPasswordHint =>
      'Enter the password you set for encrypted backups.';

  @override
  String get backupManualPasswordNotSaved =>
      'The password couldn’t be saved on this device. This backup will continue.';

  @override
  String get backupEncryptionAlgorithm => 'Encryption algorithm';

  @override
  String get backupEncryptionAlgorithmHint =>
      'AES-256-GCM is the default. ChaCha20-Poly1305 can speed up large backups. To restore them, use a version of Kelivo that supports ChaCha20-Poly1305.';

  @override
  String get backupEncryptionChangePassword => 'Change backup password';

  @override
  String get backupMacKeychainNeedsUnlock =>
      'macOS couldn’t unlock the login keychain. Open Keychain Access, unlock “login”, then try again in Kelivo.';

  @override
  String get backupMacOpenKeychainAccess => 'Open Keychain Access';

  @override
  String get backupMacKeychainAccessDenied =>
      'macOS denied access to the backup password. If a system prompt appears, allow Kelivo to access it. You can also check the default keychain and the password item’s permissions in Keychain Access.';

  @override
  String get worldBookGroupActions => 'Group actions';

  @override
  String get worldBookGroupLabel => 'Group';

  @override
  String get worldBookOrder => 'Arrange injection order';

  @override
  String get worldBookGroupOrder => 'Reorder groups';

  @override
  String worldBookGroupSelectedBooks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count books selected',
      one: '1 book selected',
    );
    return '$_temp0';
  }

  @override
  String get worldBookGroupUngrouped => 'Ungrouped';

  @override
  String get worldBookGroupNew => 'New group';

  @override
  String get worldBookGroupName => 'Group name';

  @override
  String get worldBookGroupNameInvalid => 'Enter a unique group name.';

  @override
  String get worldBookGroupRename => 'Rename group';

  @override
  String get worldBookGroupDelete => 'Delete group';

  @override
  String worldBookGroupDeleteMessage(String group) {
    return 'Books in “$group” will move to Ungrouped.';
  }

  @override
  String get worldBookGroupMove => 'Move to group';

  @override
  String get worldBookGroupSelectBooks => 'Select World Books';

  @override
  String get worldBookGroupSaveFailed =>
      'Could not save your changes. Try again.';

  @override
  String get worldBookGroupSelectAll => 'Select all in group';

  @override
  String get worldBookGroupClearSelection => 'Clear group selection';

  @override
  String get sidebarSettingsTitle => 'Sidebar';

  @override
  String get sidebarCustomize => 'Customize sidebar';

  @override
  String get sidebarLayoutTitle => 'Layout';

  @override
  String get sidebarPresetCurrent => 'Classic';

  @override
  String get sidebarPresetNavigation => 'Navigation list';

  @override
  String get sidebarPresetAssistantBottom => 'Assistant at bottom';

  @override
  String get sidebarPresetAllTop => 'Top navigation';

  @override
  String get sidebarPresetCustom => 'Custom layout';

  @override
  String get sidebarReorderTitle => 'Sidebar order';

  @override
  String get sidebarReorderHint =>
      'Drag a handle to move an item above or below the conversation list.';

  @override
  String get sidebarReorderHandle => 'Reorder';

  @override
  String get sidebarBlockUser => 'User bar';

  @override
  String get sidebarBlockSearch => 'Search bar';

  @override
  String get sidebarBlockEntries => 'Entries';

  @override
  String get sidebarBlockAssistant => 'Assistant';

  @override
  String get sidebarBlockConversations => 'Conversation list';

  @override
  String get sidebarBlockTop => 'Top';

  @override
  String get sidebarBlockBottom => 'Bottom';

  @override
  String get sidebarDisplayAs => 'Shortcut style';

  @override
  String get sidebarStyleList => 'List';

  @override
  String get sidebarStyleIcons => 'Icons';

  @override
  String get sidebarVisibilityShow => 'Show';

  @override
  String get sidebarMore => 'More';

  @override
  String get sidebarVisibilityHidden => 'Hide';

  @override
  String get sidebarLocationEntries => 'Entry list';

  @override
  String get sidebarLocationSearch => 'Beside search';

  @override
  String get sidebarLocationUserBar => 'User bar icons';

  @override
  String get sidebarLocationMore => 'In More';

  @override
  String get sidebarLocationHidden => 'Hidden from the sidebar';

  @override
  String get sidebarLocationRail => 'Left icon rail';

  @override
  String get sidebarMenuShow => 'Show in sidebar';

  @override
  String get sidebarMenuMore => 'Move to More';

  @override
  String get sidebarMenuHide => 'Hide from sidebar';

  @override
  String get sidebarHideCustomize => 'Hide from More';

  @override
  String get sidebarShowCustomizeInMore => 'Show sidebar settings in More';

  @override
  String get sidebarShowCustomizeInMoreHint =>
      'Also available in Settings › Preferences › Sidebar.';

  @override
  String get sidebarCenterSearchContent => 'Center the icon and hint text';

  @override
  String get sidebarHideSingleAssistant =>
      'Hide the switcher when there is only one assistant';

  @override
  String get sidebarRestoreDefaults => 'Restore defaults';

  @override
  String get sidebarOpenSettings => 'Open sidebar settings…';

  @override
  String get creationTitle => 'Create';

  @override
  String get creationTopics => 'Topics';

  @override
  String get creationNewTopic => 'New topic';

  @override
  String get creationNameAfterSending => 'Named after the first prompt';

  @override
  String get creationPromptTitle =>
      'Uses the start of your prompt as the title';

  @override
  String get creationSearchTopics => 'Search topics and prompts';

  @override
  String get creationTopicsEmpty =>
      'Topics appear here after your first prompt';

  @override
  String get creationNaming => 'Naming topic…';

  @override
  String get creationRenameTopic => 'Rename topic';

  @override
  String get creationDeleteTopic => 'Delete topic';

  @override
  String get creationDeleteTopicBody =>
      'Delete this topic and all its creations? Linked images in chats and reference lists will also become unavailable.';

  @override
  String get creationImage => 'Image';

  @override
  String get creationVideo => 'Video';

  @override
  String get creationImagePrompt => 'Describe the image to create';

  @override
  String get creationVideoPrompt => 'Describe the video to generate';

  @override
  String get creationNewImagePrompt => 'Describe an image to start a new topic';

  @override
  String get creationNewVideoPrompt => 'Describe a video to start a new topic';

  @override
  String get creationSelectModel => 'Select model';

  @override
  String get creationSearchModels => 'Search models or providers';

  @override
  String get creationNoModelTitle => 'No image or video models yet';

  @override
  String get creationNoModelBody =>
      'Create uses image and video models configured in Providers. Sign in with a subscription, or enter an API key for fal or another provider.';

  @override
  String get creationEmptyTitle => 'Start with an idea';

  @override
  String get creationEmptyBody =>
      'Describe what to create. Sending the first prompt starts a topic for the result and later edits.';

  @override
  String get creationReferenceMedia => 'References';

  @override
  String get creationAddMedia => 'Add reference';

  @override
  String get creationReferenceVideo => 'Reference video';

  @override
  String get creationPickVideo => 'Choose video';

  @override
  String get creationUseVideo => 'Use as reference video';

  @override
  String get creationVideoLink => 'Video URL';

  @override
  String get creationVideoLinkOrAsset => 'Video URL or asset ID';

  @override
  String get creationVideoLinkHint =>
      'Only sent to this provider. Enter the link again to retry.';

  @override
  String creationVideoReenter(int index) {
    return 'Re-enter video $index';
  }

  @override
  String creationVideoLimit(int count, int seconds) {
    return 'Up to $count videos · ${seconds}s total';
  }

  @override
  String creationVideoLocalLimit(int min, int max, int size) {
    return 'MP4 or MOV, $min–${max}s per clip, up to $size MB each.';
  }

  @override
  String get creationVideoUnsupported =>
      'Remove the video or switch to a model that accepts it.';

  @override
  String creationVideoDurationLimit(int seconds) {
    return 'Input and output videos can total up to ${seconds}s.';
  }

  @override
  String get creationReferenceMediaDrop => 'Drop to add references';

  @override
  String creationKeptMedia(int count) {
    return '$count references kept';
  }

  @override
  String get creationRecentVideos => 'Recent videos';

  @override
  String get creationMediaUse => 'Reference mode';

  @override
  String get creationVideoLinkRequired => 'Use a video URL for this model.';

  @override
  String get creationVideoLinkMissing => 'Video link not saved';

  @override
  String get creationRecentVideosEmpty => 'No recent videos';

  @override
  String get creationVideoDifferentProvider =>
      'Remove the video link or switch back to the provider where you added it.';

  @override
  String get creationAddReference => 'Add reference image';

  @override
  String creationReferenceTooLarge(int limit) {
    return 'Each reference image must be $limit MiB or smaller.';
  }

  @override
  String get creationImageUse => 'Image use';

  @override
  String creationAutoProtocol(String protocol) {
    return 'Auto · $protocol';
  }

  @override
  String creationProtocolFirstFrameOnly(String protocol) {
    return '$protocol (first frame only)';
  }

  @override
  String get creationSeedanceProtocolHint =>
      'The name suggests a Seedance model';

  @override
  String get creationSwitchToArk => 'Use Ark / Seedance';

  @override
  String get creationArkRelayHint =>
      'Using Ark / Seedance. Your gateway must support the Ark API.';

  @override
  String get creationArkEndpointNameHint =>
      'Enter the model name, such as Seedance 2.5, to identify this endpoint.';

  @override
  String creationArkEndpointRecognized(String model) {
    return 'Recognized from the name as $model';
  }

  @override
  String get creationVideoReferenceLimitHelp =>
      'Set to zero to disable reference images for this video model.';

  @override
  String creationKeptImageCount(int count) {
    return '$count images kept';
  }

  @override
  String get creationApiProtocol => 'Creation API protocol';

  @override
  String get creationApiProtocolHelp =>
      'Auto uses the provider’s API. For a custom gateway, choose the protocol listed in its documentation.';

  @override
  String get creationAspectRatio => 'Aspect ratio';

  @override
  String get creationCountLabel => 'Image count';

  @override
  String get creationDuration => 'Duration';

  @override
  String creationDurationSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$seconds seconds',
      one: '1 second',
    );
    return '$_temp0';
  }

  @override
  String get creationResolution => 'Resolution';

  @override
  String get creationFirstLastFrame => 'First and last frames';

  @override
  String get creationFirstFrame => 'First frame';

  @override
  String get creationLastFrame => 'Last frame';

  @override
  String get creationBothFramesRequired =>
      'Choose both a first and a last frame.';

  @override
  String get creationFirstFrameRequired =>
      'Choose a first frame. The last frame is optional.';

  @override
  String get creationFirstFrameOnly => 'This model supports a first frame.';

  @override
  String get creationImageModels => 'Image models';

  @override
  String get creationVideoModels => 'Video models';

  @override
  String get creationPlayVideo => 'Play video';

  @override
  String get creationPauseVideo => 'Pause video';

  @override
  String get creationMuteVideo => 'Mute';

  @override
  String get creationUnmuteVideo => 'Unmute';

  @override
  String get creationOpenVideo => 'Open in system player';

  @override
  String get creationFullScreen => 'Full screen';

  @override
  String get creationExitFullScreen => 'Exit full screen';

  @override
  String get creationSaveVideo => 'Save video';

  @override
  String get creationParameters => 'Generation options';

  @override
  String get creationAuto => 'Auto';

  @override
  String get creationGenerate => 'Generate';

  @override
  String get creationWaitingImage => 'Creating image';

  @override
  String get creationWaitingVideo => 'Preparing video';

  @override
  String get creationDownloading => 'Downloading';

  @override
  String get creationFailed => 'Generation failed';

  @override
  String get creationInterrupted =>
      'Generation interrupted when the app closed';

  @override
  String get creationCancelled => 'Cancelled';

  @override
  String get creationPartial => 'Some results could not be saved';

  @override
  String get creationRetry => 'Try again';

  @override
  String get creationCopyPrompt => 'Copy prompt';

  @override
  String get creationReuseSettings => 'Reuse inputs';

  @override
  String get creationReuseDraftReplaced => 'Draft inputs replaced';

  @override
  String get creationReuseUndo => 'Undo';

  @override
  String get creationReuseUndoUnavailable =>
      'The draft has changed. Undo is no longer available.';

  @override
  String creationReuseSkippedReferences(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reference images could not be added to the draft.',
      one: 'One reference image could not be added to the draft.',
    );
    return '$_temp0';
  }

  @override
  String get creationSaveImage => 'Save image';

  @override
  String get creationCopyImage => 'Copy image';

  @override
  String get creationShare => 'Share';

  @override
  String get creationReferenceImagesLabel => 'Reference images';

  @override
  String get creationReferenceDeleted => 'This reference image was deleted';

  @override
  String get creationOriginalDeleted => 'Image deleted from Creation';

  @override
  String get creationMaskLabel => 'Mask';

  @override
  String get creationDeleteItem => 'Delete creation';

  @override
  String get creationDeleteItemBody =>
      'Delete this creation? Linked images in chats and reference lists will also become unavailable.';

  @override
  String get creationActionFailed => 'Could not complete the action';

  @override
  String get creationOptionSaved => 'Saved';

  @override
  String get creationOptionCopied => 'Copied';

  @override
  String get backupScopeCreations => 'Creations';

  @override
  String creationQueuePosition(int count) {
    return 'Queued · $count ahead';
  }

  @override
  String creationImagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images',
      one: '1 image',
    );
    return '$_temp0';
  }

  @override
  String creationGenerationCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count generations',
      one: '1 generation',
    );
    return '$_temp0';
  }

  @override
  String creationWorksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count creations',
      one: '1 creation',
    );
    return '$_temp0';
  }

  @override
  String creationTopicCount(int count) {
    return 'Topics $count';
  }

  @override
  String get creationMoreOptions => 'More options';

  @override
  String get creationImageSize => 'Image size';

  @override
  String get creationCustomImageSize => 'Custom size';

  @override
  String get creationCustomImageSizeHint => 'Width × height, e.g. 1536×864';

  @override
  String get creationInvalidImageSize =>
      'Use multiples of 16, up to 3840 px per side and 8,294,400 pixels total. The ratio must be between 1:3 and 3:1. Still images need at least 655,360 pixels.';

  @override
  String get creationInvalidImageDimensions =>
      'Enter two positive whole numbers for width and height, e.g. 1536×864.';

  @override
  String get creationExtraHighQuality => 'Extra high';

  @override
  String get creationMaxQuality => 'Max';

  @override
  String get creationOutputCompression => 'Output compression';

  @override
  String get creationGifFrameCount => 'GIF frames';

  @override
  String get creationGifFrameDuration => 'Frame duration (ms)';

  @override
  String get creationImageModeration => 'Moderation level';

  @override
  String get creationGoogleSearch => 'Google Search';

  @override
  String get creationImageResponse => 'Response content';

  @override
  String get creationImagesOnly => 'Images only';

  @override
  String get creationImagesAndText => 'Images and text';

  @override
  String get creationQuality => 'Quality';

  @override
  String get creationStandardQuality => 'Standard';

  @override
  String get creationHdQuality => 'HD';

  @override
  String get creationLowQuality => 'Low';

  @override
  String get creationMediumQuality => 'Medium';

  @override
  String get creationHighQuality => 'High';

  @override
  String get creationNegativePrompt => 'Negative prompt';

  @override
  String get creationSeed => 'Seed';

  @override
  String get creationTransparentBackground => 'Transparent background';

  @override
  String get creationOutputFormat => 'Output format';

  @override
  String get creationExtraJson => 'Extra parameters (JSON)';

  @override
  String get creationExtraJsonHint =>
      'These values are sent with each request. You can override them in More options.';

  @override
  String get creationModelKnown =>
      'Defaults come from Kelivo’s built-in model data. Changes apply to this model only.';

  @override
  String get creationModelUnknown =>
      'Kelivo filled in common parameters. You can adjust them using your provider’s documentation.';

  @override
  String get creationMaxPerRequest => 'Maximum per request';

  @override
  String get creationMaxPerRequestHelp =>
      'Larger batches are split into multiple requests and kept in one group.';

  @override
  String get creationSplitLayers => 'Split into layers';

  @override
  String get creationLayerCount => 'Target layers';

  @override
  String get creationLayerHelp =>
      'Add one reference image. The model returns a background and transparent PNG layers in one request. The actual count may vary and each layer may be billed separately.';

  @override
  String get creationLayerPrompt =>
      'Optional: describe which elements to separate';

  @override
  String get creationGeminiCountHelp =>
      'Gemini may return several images at once. Kelivo keeps them all and stops sending requests once it reaches the selected total.';

  @override
  String get creationReferenceLimit => 'Reference images';

  @override
  String get creationReferenceLimitHelp =>
      'Set to zero to hide reference images and editing for this model.';

  @override
  String get creationRatioHelp =>
      'Select the ratios available in Create. Auto lets the model decide.';

  @override
  String get creationMediaOther => 'Other options';

  @override
  String get creationEnableOptionHelp => 'Show this control in More options.';

  @override
  String get creationImageTypeHelp =>
      'Image models appear in Create and in the Image Generation tool.';

  @override
  String get creationVideoTypeHelp => 'Video models appear in Create.';

  @override
  String get creationFalKeyHint =>
      'Create a key in fal.ai › Dashboard › API Keys';

  @override
  String get creationFalCatalogHint =>
      'Use Fetch to browse fal’s live catalog, or use + to add a model by its endpoint ID.';

  @override
  String falUnsupportedInput(String field) {
    return 'This model requires $field, which Creation cannot supply.';
  }

  @override
  String get falUnsupportedOutput =>
      'This model does not return an image or video that Creation can save.';

  @override
  String get falAdditionalSettings => 'Additional Settings';

  @override
  String get falRefreshAdditionalSettings => 'Refresh model settings';

  @override
  String get falNoPublishedSettings =>
      'fal has not published settings for this endpoint.';

  @override
  String get falNoAdditionalSettings =>
      'This model has no additional settings.';

  @override
  String get falCopyDraftId => 'Copy draft ID';

  @override
  String get falOptionalPrompt => 'Prompt (optional)';

  @override
  String get falWatermark => 'Watermark';

  @override
  String get falSyncMode => 'Sync Mode';

  @override
  String get falSafetyChecker => 'Enable Safety Checker';

  @override
  String get falCheckingModel => 'Checking model…';

  @override
  String get falInvalidEndpointId =>
      'Enter a fal endpoint ID, such as fal-ai/flux/dev.';

  @override
  String get creationOptionalTitle => 'Name this work (optional)';

  @override
  String get falCatalogMore => 'Load more models';

  @override
  String get falCatalogNoMatch => 'No matching image or video models';

  @override
  String falCatalogLoadFailed(String error) {
    return 'Could not load fal model data ($error)';
  }

  @override
  String get creationFalModelId => 'model ID';

  @override
  String get creationSelectPlatformImage => 'Choose image';

  @override
  String get creationPlatformOptions => 'Model-specific options';

  @override
  String get creationParameterRequired => 'Required';

  @override
  String get creationBackground => 'Background';

  @override
  String get creationOpaqueBackground => 'Opaque';

  @override
  String get creationTransparentOption => 'Transparent';

  @override
  String get creationChatModelBadge => 'Chat model';

  @override
  String get creationCommonOptions => 'Common options';

  @override
  String get creationNoCommonOptions => 'This model has no common options.';

  @override
  String get creationGallery => 'All creations';

  @override
  String get creationFilterAll => 'All';

  @override
  String get creationFilterImages => 'Images';

  @override
  String get creationFilterVideos => 'Videos';

  @override
  String get creationFilterFavorites => 'Favorites';

  @override
  String get creationSearchGallery => 'Search prompts or topics';

  @override
  String get creationGalleryEmpty => 'No creations yet';

  @override
  String get creationFavoritesEmpty => 'No favorites yet';

  @override
  String get creationGalleryNoResults => 'No matching creations';

  @override
  String get creationShowInTopic => 'Show in topic';

  @override
  String get creationFavorite => 'Favorite';

  @override
  String get creationUnfavorite => 'Remove favorite';

  @override
  String get creationFavorited => 'Added to favorites';

  @override
  String get creationUnfavorited => 'Removed from favorites';

  @override
  String get creationTopicDisplay => 'Topic display';

  @override
  String get creationCoversAndTitles => 'Covers and titles';

  @override
  String get creationCoversOnly => 'Covers only';

  @override
  String get creationTopicList => 'List';

  @override
  String get creationAutoTitle => 'Name topics automatically';

  @override
  String get creationAutoTitleHelp =>
      'Use the title summary model to name a topic from its first prompt.';

  @override
  String get creationAutoTitleOffHelp =>
      'Use the beginning of the first prompt as the title.';

  @override
  String get creationCustomCount => 'Custom';

  @override
  String get creationCustomCountMaximum => 'Up to 16';

  @override
  String creationRequestSplit(String model, int limit, int requests) {
    return '$model produces up to $limit images per request. $requests requests will be grouped together.';
  }

  @override
  String get creationNoModelPlaceholder =>
      'Add a model that can create media first';

  @override
  String get creationConnectChatGPT => 'Sign in to ChatGPT';

  @override
  String get creationConnectGrok => 'Sign in to Grok';

  @override
  String get creationConfigureFal => 'Set up fal';

  @override
  String get creationOtherProviders => 'Other providers';

  @override
  String get creationChooseReferenceFile => 'Choose files…';

  @override
  String get creationChooseFromLibrary => 'Choose from Photos';

  @override
  String get creationTakeReferencePhoto => 'Take a photo';

  @override
  String get creationPasteReference => 'Paste image';

  @override
  String get creationRecentImages => 'Recent images';

  @override
  String get creationReferenceDrop => 'Drop to add reference images';

  @override
  String get creationLastFrameDrop => 'Drop to set the last frame';

  @override
  String get creationFirstFrameDrop => 'Drop to set the first frame';

  @override
  String get creationReferenceDropHint =>
      'You can also drop images onto Create.';

  @override
  String get creationNoClipboardImage => 'No image on the clipboard';

  @override
  String get creationReferenceAdded => 'Added to references';

  @override
  String get creationReferenceAlreadyAdded => 'Already in your references';

  @override
  String creationReferenceLimitReached(int count) {
    return 'This model accepts up to $count reference images.';
  }

  @override
  String creationReferenceUnsupported(String model) {
    return '$model does not support reference images';
  }

  @override
  String get creationReferenceIgnored =>
      'Your references stay in the draft. A model that accepts them can use them.';

  @override
  String get creationRecentChat => 'Chat';

  @override
  String get creationRecentCreation => 'Create';

  @override
  String creationReferenceSlotsAvailable(int count) {
    return 'Choose up to $count more';
  }

  @override
  String get creationTapToSelect => 'Tap an image to select it';

  @override
  String creationSelectedImages(int count) {
    return '$count selected';
  }

  @override
  String creationAddSelected(int count) {
    return 'Add ($count)';
  }

  @override
  String get creationRecentEmpty => 'No recent images';

  @override
  String get creationEditImage => 'Edit image';

  @override
  String get creationUseReference => 'Use as reference';

  @override
  String get creationEditReference => 'Editing with this image';

  @override
  String get creationEditPrompt => 'What should change?';

  @override
  String get creationEditPromptExample =>
      'For example, use a beach background and keep the person and lighting';

  @override
  String get creationEditOriginalRatio => 'Original ratio';

  @override
  String get creationEditNewGroup => 'Generate a new group';

  @override
  String get creationEditHelp =>
      'The edit appears as a new group in this topic.';

  @override
  String get creationEditStarted =>
      'Editing started. The result will appear at the bottom of this topic.';

  @override
  String get creationEditedResult => 'Edited result';

  @override
  String get creationEditedFrom => 'Edited from';

  @override
  String get creationRepeat => 'Generate again';

  @override
  String get creationDeleteBatch => 'Delete group';

  @override
  String creationDeleteBatchBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete this group and its $count files from this device?',
      one: 'Delete this group and its file from this device?',
      zero: 'Delete this generation record from this device?',
    );
    return '$_temp0 Linked images in chats and reference lists will also become unavailable.';
  }

  @override
  String get creationRequestDetails => 'Request details';

  @override
  String get creationNoRequestDetails => 'No request details are available.';

  @override
  String creationReferenceSummary(int count, int limit) {
    return 'References $count / $limit';
  }

  @override
  String get creationPrevious => 'Previous creation';

  @override
  String get creationNext => 'Next creation';

  @override
  String get creationWaitingSketch => 'Sketching the composition';

  @override
  String get creationWaitingDetails => 'Refining the details';

  @override
  String get creationWaitingFinish => 'Finishing the image';

  @override
  String get creationWaitingVideoMotion => 'Planning the motion';

  @override
  String get creationWaitingVideoFrames => 'Generating frames';

  @override
  String get creationWaitingVideoFinish => 'Finishing the video';

  @override
  String get creationWaitingLong => 'Taking a little longer';

  @override
  String get creationSuggestionPoster => 'Design a minimalist concert poster';

  @override
  String get creationSuggestionLandscape => 'Paint a mountain village at dawn';

  @override
  String get creationSuggestionProduct =>
      'Photograph a ceramic cup in soft daylight';

  @override
  String get creationSuggestionIllustration =>
      'Illustrate a fox under a starry sky';

  @override
  String get creationSuggestionRoom => 'Sketch a reading nook with warm wood';

  @override
  String get creationSuggestionSticker =>
      'Make a set of playful plant stickers';

  @override
  String get creationSuggestionMotion => 'A slow push in on a rainy garden';

  @override
  String get creationSuggestionOcean => 'Waves rolling onto a beach at sunset';

  @override
  String get creationWaitingDraft => 'Generating the first draft';

  @override
  String get creationWaitingScene => 'Setting up the scene';

  @override
  String get creationWaitingVideoRendering => 'Rendering motion';

  @override
  String get creationWaitingVideoComposite => 'Compositing the video';

  @override
  String get creationWaitingNearlyDone => 'Almost done';

  @override
  String creationUseGroupReferences(int count) {
    return 'Use all $count as references';
  }

  @override
  String get creationDownloadFailed => 'Download failed';

  @override
  String get creationAutomaticRetry => 'Automatic retry';

  @override
  String get creationNoAutomaticRetry => 'Manual retry';

  @override
  String get creationRetryHistory => 'Retry history';

  @override
  String get creationLoggedRequest => 'Request metadata';

  @override
  String get creationLoggedResponse => 'Response metadata';

  @override
  String get creationDefaultImage => 'Image generation model';

  @override
  String get creationDefaultImageHelp =>
      'Used for images in Creation and the image generation tool in chat.';

  @override
  String get creationDefaultVideo => 'Video generation model';

  @override
  String get creationDefaultVideoHelp => 'Used in video mode in Creation.';

  @override
  String get creationDefaultEnhance => 'Prompt enhancement model';

  @override
  String get creationDefaultEnhanceHelp =>
      'Refines prompts in Creation. Reference images are included if this model supports image input.';

  @override
  String creationEnhanceTemplateVariable(String variable) {
    return 'Use $variable for the current creation prompt.';
  }

  @override
  String get creationLocalToolTitle => 'Image generation';

  @override
  String get creationToolDefaultsHelp =>
      'These defaults apply to this assistant and image model. Ask for different settings in chat to override them for one request.';

  @override
  String get creationLocalToolHelp =>
      'Let this assistant draw or edit images in chat using the default image generation model.';

  @override
  String creationStorageFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String get creationSelectDefaultImage => 'Choose a default image model';

  @override
  String get creationConfigureImageProvider =>
      'Add or enable an image model in Providers first.';

  @override
  String get displayChatImagesAtToolCall =>
      'Show generated images at the tool call';

  @override
  String get displayChatImageInfo => 'Show generated image details';

  @override
  String get displayChatImageLink => 'Show link to Creation';

  @override
  String get creationLocalToolNeedsModel =>
      'Choose an image generation model in Default models first.';

  @override
  String creationChatSource(String title) {
    return 'Chat · $title';
  }

  @override
  String get creationSendToChat => 'Send to chat';

  @override
  String get creationShowInConversation => 'Show in conversation';

  @override
  String get creationShowInCreation => 'Show in Creation';

  @override
  String get creationChatCancelled => 'Image creation cancelled';

  @override
  String get creationChatRegenerate => 'Generate again';

  @override
  String get creationChatImageUnavailable => 'Image unavailable';

  @override
  String creationChatResultCaption(int count, String model, String ratio) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Generated $count images',
      one: 'Generated 1 image',
    );
    return '$_temp0 · $model · $ratio';
  }

  @override
  String get creationEnhance => 'Enhance prompt';

  @override
  String get creationEnhanceLoading => 'Rewriting prompt…';

  @override
  String get creationEnhanceResult => 'Rewritten prompt';

  @override
  String get creationEnhanceOriginal => 'Original';

  @override
  String get creationEnhanceAgain => 'Try another';

  @override
  String get creationEnhanceApply => 'Replace';

  @override
  String get creationEnhanceNeedsModel =>
      'Choose a prompt enhancement model in Default models.';

  @override
  String get creationStorageHint =>
      'Images, videos, thumbnails, and reference images stored by Creation.';

  @override
  String get creationStorageDate => 'Clear creations through this date';

  @override
  String creationStorageConfirm(String date) {
    return 'Delete finished generations through $date, including their images, videos, and reference copies? Images from these generations will also be unavailable in chat.';
  }

  @override
  String creationStorageRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cleared $count generations',
      one: 'Cleared 1 generation',
      zero: 'No generations to clear',
    );
    return '$_temp0';
  }

  @override
  String get creationStorageClean => 'Clear by date';

  @override
  String get creationDisplayAndGames => 'Display and waiting games';

  @override
  String get creationWaitGame => 'Waiting game';

  @override
  String get creationGameRandom => 'Random';

  @override
  String get creationGameOff => 'Off';

  @override
  String get creationGameSnake => 'Snake';

  @override
  String get creationGameBrick => 'Brick Breaker';

  @override
  String get creationGameSnakeControls =>
      'Snake. Use arrow keys, W A S D, or swipes to steer. Press Space to pause or resume and Escape to exit.';

  @override
  String get creationGameBrickControls =>
      'Brick Breaker. Drag the paddle or hold Left, Right, A, or D to move. Press Space to pause or resume and Escape to exit.';

  @override
  String creationGameDuringImage(String game) {
    return 'Play $game during image generation';
  }

  @override
  String creationGameDuringVideo(String game) {
    return 'Play $game during video generation';
  }

  @override
  String creationGameScore(int score) {
    return 'Score $score';
  }

  @override
  String creationGamePaused(int score) {
    return 'Paused · $score';
  }

  @override
  String creationGameEnded(int score) {
    return 'Game over · $score';
  }

  @override
  String creationGameCompleted(int score) {
    return 'Creation ready · $score';
  }

  @override
  String get creationNoSelectableModels => 'No models available';

  @override
  String get creationNoMatchingTopics => 'No matching topics';

  @override
  String creationAllTopicCount(int count) {
    return 'All topics $count';
  }

  @override
  String get creationNoImageModels => 'No image generation models yet';

  @override
  String get creationNoVideoModels => 'No video generation models yet';

  @override
  String get creationFrameSources =>
      'Add from recent images, files, or the clipboard';

  @override
  String creationFrameModelFirstOnly(String model) {
    return '$model supports the first frame only';
  }

  @override
  String get creationSubscriptionLogin => 'Subscription';

  @override
  String creationModelReferenceLimit(int count) {
    return 'Up to $count references';
  }

  @override
  String get creationTextOnlyImage => 'Text to image';

  @override
  String get creationTextOnlyVideo => 'Text to video';

  @override
  String get creationCustomCountLabel => 'Custom count';

  @override
  String get creationPaymentHint =>
      'Check the provider balance and the spending limit for this API key.';

  @override
  String creationReceiveTimeoutHint(int minutes) {
    return 'No data received for $minutes minutes. The provider may still be processing your request. Check its status before retrying to avoid duplicate charges.';
  }

  @override
  String creationFailureCategory(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'network': 'Network connection',
      'receiveTimeout': 'Response timed out',
      'rateLimited': 'Rate limit',
      'server': 'Provider error',
      'rejected': 'Request rejected',
      'login': 'Sign-in required',
      'unavailable': 'Model or endpoint unavailable',
      'parameters': 'Invalid parameters',
      'referenceTooLarge': 'Reference too large',
      'download': 'Download failed',
      'paymentRequired': 'Payment required',
      'invalidResponse': 'Invalid response',
      'other': 'Generation error',
    });
    return '$_temp0';
  }

  @override
  String get creationInterruptedHelp =>
      'The app closed before this request finished. Your prompt and settings are saved.';

  @override
  String get creationCancelledHelp =>
      'Your prompt and settings are saved. You can generate again at any time.';

  @override
  String get creationChatImageReady => 'Image created';

  @override
  String get conversationSearchHint => 'Search topics and messages';

  @override
  String get conversationSearchCancel => 'Cancel';

  @override
  String get conversationSearchScopeAll => 'All assistants';

  @override
  String get conversationSearchRecentQueries => 'Recent searches';

  @override
  String get conversationSearchClearRecent => 'Clear';

  @override
  String get conversationSearchRecentTopics => 'Recent topics';

  @override
  String get conversationSearchTopicsSection => 'Topics';

  @override
  String get conversationSearchMessagesSection => 'Messages';

  @override
  String conversationSearchShowAllTopics(int count) {
    return 'Show all $count topics';
  }

  @override
  String conversationSearchMoreMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more matches',
      one: '1 more match',
    );
    return '$_temp0';
  }

  @override
  String get conversationSearchCollapse => 'Collapse';

  @override
  String conversationSearchHiddenMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more matches are not shown',
      one: '1 more match is not shown',
    );
    return '$_temp0';
  }

  @override
  String get conversationSearchRoleUser => 'You: ';

  @override
  String get conversationSearchRoleAssistant => 'Assistant: ';

  @override
  String get conversationSearchIndexingTitle => 'Indexing your message history';

  @override
  String get conversationSearchIndexingBody =>
      'This happens once. You can keep typing or leave; messages indexed so far appear below.';

  @override
  String conversationSearchNoResultsTitle(String query) {
    return 'No results for “$query”';
  }

  @override
  String conversationSearchNoResultsInAssistant(String assistant) {
    return 'No topic title or message of $assistant contains it.';
  }

  @override
  String get conversationSearchNoResultsAnywhere =>
      'No topic title or message contains it.';

  @override
  String get conversationSearchSearchAll => 'Search all assistants';

  @override
  String conversationSearchTruncated(int count) {
    return 'Showing the $count most recent matching messages. Add words to narrow the search.';
  }

  @override
  String conversationSearchSummary(int topics, String messages) {
    String _temp0 = intl.Intl.pluralLogic(
      topics,
      locale: localeName,
      other: '$topics topics',
      one: '1 topic',
    );
    return '$_temp0 · $messages messages';
  }

  @override
  String get conversationSearchKeySelect => 'Select';

  @override
  String get conversationSearchKeyOpen => 'Open';

  @override
  String get conversationSearchKeyScope => 'Switch scope';

  @override
  String get conversationSearchKeyClose => 'Close';

  @override
  String get appUpdateSection => 'Software update';

  @override
  String appUpdateAboutVersion(String version, String build, String system) {
    return 'Version $version ($build) · $system';
  }

  @override
  String get appUpdateOther => 'Other';

  @override
  String get appUpdateCheck => 'Check for updates';

  @override
  String get appUpdateChecking => 'Checking…';

  @override
  String appUpdateLastCheck(String time) {
    return 'Last checked $time';
  }

  @override
  String get appUpdateLatest => 'Up to date';

  @override
  String get appUpdateCheckFailed => 'Could not reach the update server';

  @override
  String appUpdateAvailable(String version) {
    return '$version available';
  }

  @override
  String get appUpdateAuto => 'Automatically check for updates';

  @override
  String get appUpdateAutoHint =>
      'Check once at startup and show new versions in the sidebar';

  @override
  String appUpdateNew(String version) {
    return 'New version $version';
  }

  @override
  String appUpdateCurrent(String version) {
    return 'Current $version';
  }

  @override
  String get appUpdateView => 'View';

  @override
  String get appUpdateUpdate => 'Update';

  @override
  String get appUpdateStoreHint => 'Update in the App Store';

  @override
  String get appUpdateReleaseHint => 'Update from the Kelivo website';

  @override
  String appUpdateDownloading(String version) {
    return 'Downloading $version';
  }

  @override
  String get appUpdateProgress => 'Downloading';

  @override
  String appUpdateRemaining(int seconds) {
    return 'About ${seconds}s left';
  }

  @override
  String get appUpdateReady => 'Update ready';

  @override
  String appUpdateRestartHint(String version) {
    return 'Restart to update to $version';
  }

  @override
  String appUpdateInstallHint(String version) {
    return 'Install to update to $version';
  }

  @override
  String get appUpdateRestart => 'Restart';

  @override
  String get appUpdateInstall => 'Install';

  @override
  String appUpdateManualTitle(String version) {
    return '$version downloaded';
  }

  @override
  String get appUpdateManualHint => 'Manual installation required';

  @override
  String get appUpdateInterrupted => 'Download interrupted';

  @override
  String appUpdatePartial(String size) {
    return '$size downloaded · Can resume';
  }

  @override
  String get appUpdateResume => 'Resume';

  @override
  String get appUpdateCancelDownload => 'Cancel download';

  @override
  String get appUpdateSkip => 'Skip this version';

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateDownload => 'Download update';

  @override
  String get appUpdateDownloadInstall => 'Download and install';

  @override
  String get appUpdateStore => 'Update in the App Store';

  @override
  String get appUpdateBackground => 'Continue in background';

  @override
  String get appUpdateDownloaded => 'Downloaded';

  @override
  String get appUpdateRestartInstall => 'Restart and update';

  @override
  String appUpdateInterruptedHint(String size) {
    return 'Download stopped. The $size already downloaded will be kept so you can resume.';
  }

  @override
  String get appUpdateResumeDownload => 'Resume download';

  @override
  String get appUpdateReleaseLink => 'Download from the Kelivo website';

  @override
  String get appUpdateManual => 'Automatic installation unavailable';

  @override
  String get appUpdateManualMac =>
      'Open the downloaded disk image and drag Kelivo into Applications.';

  @override
  String get appUpdateManualDesktop =>
      'Open the downloaded package to finish installing this update.';

  @override
  String get appUpdateOpenPackage => 'Open package';

  @override
  String appUpdateInstalling(String version) {
    return 'Installing $version';
  }

  @override
  String get appUpdateReopen => 'Kelivo will reopen automatically';

  @override
  String get appUpdateAndroidHint =>
      'If asked, choose Package installer. Kelivo will close during installation. Once installed, tap Open to return to your chat.';

  @override
  String get appUpdatePermission => 'Allow Kelivo to install updates';

  @override
  String get appUpdatePermissionHint =>
      'Android requires the “Install unknown apps” permission for Kelivo to install its own updates.';

  @override
  String get appUpdatePermissionOpen => 'Open settings';

  @override
  String get appUpdatePermissionLater => 'Not now';

  @override
  String appUpdateBusy(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replies are being generated',
      one: 'One reply is being generated',
    );
    return '$_temp0';
  }

  @override
  String get appUpdateBusyHint =>
      'Restarting now will interrupt the replies. Kelivo can wait until they finish, then restart and update.';

  @override
  String get appUpdateRestartNow => 'Restart anyway';

  @override
  String get appUpdateWait => 'Restart after replies finish';

  @override
  String get appUpdateWaiting => 'Waiting for replies to finish';

  @override
  String appUpdateInstalled(String version) {
    return 'Updated to $version';
  }

  @override
  String get appUpdateWhatsNew => 'See what changed';

  @override
  String get appUpdateNotesAction => 'What’s new';

  @override
  String appUpdateNotes(String version) {
    return 'What’s new in Kelivo $version';
  }

  @override
  String get appUpdateAllNotes => 'See full release on GitHub';

  @override
  String get appUpdateDone => 'Got it';

  @override
  String appUpdateDate(String date) {
    return 'Released $date';
  }

  @override
  String get appUpdateOpenFailed =>
      'Could not open the installer or link. Please try again.';

  @override
  String get appUpdateInvalidPackage => 'Invalid update package';

  @override
  String get appUpdateInvalidHint =>
      'This package could not be used for this update. Download a fresh copy to try again.';

  @override
  String get appUpdateDownloadAgain => 'Download again';

  @override
  String get appUpdateManualLinux =>
      'Open the folder and move the new AppImage to a writable location where you keep Kelivo. Launch it from there.';

  @override
  String get appUpdateOpenFolder => 'Open folder';

  @override
  String get appUpdateCannotRead => 'Could not open the disk image';

  @override
  String get appUpdateCannotReadHint =>
      'The download is still available. Retry installation or download a fresh copy.';

  @override
  String get tokenUsageDisplayTitle => 'Token usage display';

  @override
  String get tokenUsageDetails => 'Token usage details';

  @override
  String get tokenUsageTotal => 'Total';

  @override
  String get tokenUsageTotalItem => 'Total tokens';

  @override
  String get tokenUsageInputOutput => 'Input and output';

  @override
  String get tokenUsageCacheRate => 'Cache hit rate';

  @override
  String tokenUsageCachePercent(String percent) {
    return 'Cache $percent';
  }

  @override
  String get tokenUsageSpeed => 'Speed';

  @override
  String get tokenUsageRequests => 'Request count';

  @override
  String get tokenUsageUncached => 'Uncached';

  @override
  String get tokenUsageThinking => 'Reasoning';

  @override
  String get tokenUsageAnswer => 'Answer';

  @override
  String get tokenUsageFirstResponse => 'First response';

  @override
  String get tokenUsageFirstOutput => 'First output';

  @override
  String get tokenUsageLastRequest => 'Last request';

  @override
  String get tokenUsageWholeTurn => 'Whole turn';

  @override
  String tokenUsageContext(String percent, String window) {
    return '$percent of context window · $window';
  }

  @override
  String get tokenUsageConversationTotals => 'Conversation totals';

  @override
  String get tokenUsageConversationCost => 'Conversation total';

  @override
  String get tokenUsagePricedConversationCost =>
      'Conversation total (priced only)';

  @override
  String get tokenUsagePricedCost => 'Cost (priced only)';

  @override
  String get tokenUsageShowConversationTokens =>
      'Show conversation tokens in usage details';

  @override
  String get tokenUsageShowConversationCost =>
      'Show conversation cost in usage details';

  @override
  String tokenUsageCacheSavings(String amount) {
    return 'Cache savings $amount';
  }

  @override
  String get tokenUsagePosition => 'Position';

  @override
  String get tokenUsageCorner => 'Bottom right';

  @override
  String get tokenUsageBelow => 'Below actions';

  @override
  String get tokenUsageCornerHint =>
      'Shares a line with the actions. If space is tight, it wraps and stays right-aligned.';

  @override
  String get tokenUsageBelowHint =>
      'Always on its own line, aligned with the start of the message.';

  @override
  String get tokenUsageInlineMobile =>
      'Show below messages. Tap the label for other details.';

  @override
  String get tokenUsageInlineDesktop => 'Show below messages';

  @override
  String get tokenUsageHoverHint => 'Hover over the label for other details.';

  @override
  String get tokenUsageRequestsHint =>
      'Request count appears only for replies with multiple requests.';

  @override
  String get tokenUsageEnglishFooter => 'Use English for the token usage line';

  @override
  String get tokenUsageEnglishFooterHint =>
      'Only the usage line below each reply changes. Details still use the app language.';

  @override
  String get tokenUsageMultiRequest => 'Replies with multiple requests';

  @override
  String get tokenUsageShowWholeTurn => 'Show whole-turn totals';

  @override
  String get tokenUsagePreviewMobile =>
      'The server can then detect duplicates.';

  @override
  String get tokenUsagePreviewDesktop =>
      'Move it outside the loop so all three retries share the same key and the server can detect duplicates.';

  @override
  String get mediaPricingTitle => 'Generation pricing';

  @override
  String get mediaPricingCatalog => 'Catalog reference price';

  @override
  String get mediaPricingUnit => 'Billing unit';

  @override
  String get mediaPricingRate => 'Unit price';

  @override
  String get mediaPricingRequest => 'Per request';

  @override
  String get mediaPricingImage => 'Per image';

  @override
  String get mediaPricingVideo => 'Per video';

  @override
  String get mediaPricingSecond => 'Per second of video';

  @override
  String get mediaPricingMegapixel => 'Per megapixel';

  @override
  String get mediaPricingTokens => 'Per 1M tokens';

  @override
  String get mediaPricingRefresh => 'Refresh reference price';

  @override
  String statsMediaVideoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count videos',
      one: '1 video',
    );
    return '$_temp0';
  }

  @override
  String statsMediaSeconds(String seconds) {
    return '$seconds s of video';
  }

  @override
  String statsMediaUnpriced(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count models have unpriced requests',
      one: '1 model has unpriced requests',
    );
    return '$_temp0';
  }

  @override
  String get messageFavoriteAdd => 'Favorite';

  @override
  String get messageFavoriteRemove => 'Unfavorite';

  @override
  String get messageFavoriteAdded => 'Added to favorites';

  @override
  String get messageFavoriteRemoved => 'Removed from favorites';

  @override
  String get messageFavoriteView => 'View';

  @override
  String get messageFavoriteUndo => 'Undo';

  @override
  String get messageFavoritesTitle => 'Favorites';

  @override
  String messageFavoritesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replies',
      one: '1 reply',
    );
    return '$_temp0';
  }

  @override
  String get messageFavoritesEmptyTitle => 'No favorites yet';

  @override
  String get messageFavoritesEmptyBody =>
      'Open the More menu below a reply and choose Favorite. It stays here, one tap away from its conversation.';

  @override
  String messageFavoritesVersion(int index, int count) {
    return 'Version $index/$count';
  }

  @override
  String messageFavoritesDeleteNotice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'This includes $count favorited replies, which will also leave your favorites.',
      one:
          'This includes 1 favorited reply, which will also leave your favorites.',
    );
    return '$_temp0';
  }

  @override
  String get messageFavoritesKeyOpen => 'Open in chat';

  @override
  String get messageFavoritesCopy => 'Copy';

  @override
  String get compressionSettingsTitle => 'Context compression';

  @override
  String get compressionQuickAction => 'Compress now';

  @override
  String get compressionCustomAction => 'Custom compression';

  @override
  String get compressionEnableGlobal => 'Enable auto-compression globally';

  @override
  String get compressionDisableChat => 'Stop asking in this chat';

  @override
  String get compressionCompressAndSend => 'Compress and send';

  @override
  String get compressionConfirmMultiple =>
      'Ask before using multiple summary requests';

  @override
  String compressionMultipleNotice(int count, String tokens) {
    return 'Compression may take about $count requests and read $tokens tokens.';
  }

  @override
  String get compressionAlwaysAllow => 'Always allow multiple requests';

  @override
  String get compressionOverflowNotice =>
      'This request exceeded the model’s context limit.';

  @override
  String get compressionLearnedWindow => 'Reported by the service';

  @override
  String get compressionProviderWindow =>
      'Default context window for unknown models';

  @override
  String get compressionProviderWindowHint => 'Tokens, optional';

  @override
  String compressionTriggerPoint(String tokens) {
    return 'Compression starts at about $tokens input tokens.';
  }

  @override
  String compressionProgressAvailable(int count) {
    return '$count parts saved. Resume to continue.';
  }

  @override
  String get compressionTruncated =>
      'The model stopped before finishing the summary.';

  @override
  String get compressionModelRefused =>
      'The model declined to summarize this content.';

  @override
  String get compressionThisChatAuto => 'Auto-compress this chat';

  @override
  String get compressionCustomize => 'Customize';

  @override
  String get compressionSources => 'Source messages and attachments';

  @override
  String get compressionContinueInNewChat => 'Continue in a new chat';

  @override
  String get compressionViaServer => 'OpenAI server compaction';

  @override
  String get compressionFollowChat => 'Use chat model';

  @override
  String get compressionAutoRules => 'Automatic compression rules';

  @override
  String get compressionSummaryContent => 'Summary content';

  @override
  String compressionHttpSource(int status) {
    return 'Model service (HTTP $status)';
  }

  @override
  String get compressionProviderSource => 'Model service';

  @override
  String get compressionLocalSource => 'On this device';

  @override
  String get compressionNetworkSource => 'Connection';

  @override
  String get compressionUnknownSource => 'Cause unknown';

  @override
  String get compressionHttpAuthFailed =>
      'Authentication failed. Check the model credentials.';

  @override
  String get compressionHttpDenied => 'Access denied.';

  @override
  String get compressionHttpUnavailable => 'Service temporarily unavailable.';

  @override
  String compressionPartsDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parts complete',
      one: '1 part complete',
    );
    return '$_temp0';
  }

  @override
  String get compressionMethod => 'Compression method';

  @override
  String get compressionTextSummary => 'Text summary';

  @override
  String get compressionBackgroundAndTools => 'Background and tools';

  @override
  String get displaySettingsPageModelSelectorTitle => 'Model Selector';

  @override
  String get displaySettingsPageModelSelectorTwoLineTitle =>
      'Two-Line Model Rows';

  @override
  String get displaySettingsPageModelSelectorTwoLineSubtitle =>
      'Show the model name on top and capability badges below. Helpful for long relay model IDs and multimodal models.';

  @override
  String get displaySettingsPageModelSelectorRightRailTitle =>
      'Right-Side Provider Index';

  @override
  String get displaySettingsPageModelSelectorRightRailSubtitle =>
      'Slide up or down to jump to a group. Hold a provider icon still to open its model list.';

  @override
  String get displaySettingsPageModelSelectorAutoExpandTitle =>
      'Expand Groups on Tap';

  @override
  String get displaySettingsPageModelSelectorAutoExpandSubtitle =>
      'Tap the right-side index to expand a group. Sliding keeps groups folded.';

  @override
  String modelSelectSheetRailModelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count models',
      one: '1 model',
    );
    return '$_temp0';
  }

  @override
  String get modelSelectSheetRailExpandedBadge => 'Expanded';

  @override
  String get modelSelectSheetRailSemanticsLabel => 'Provider quick index';

  @override
  String get appControlTitle => 'App control';

  @override
  String get appControlSubtitle =>
      'Let this assistant manage Kelivo settings and look up app capabilities.';

  @override
  String get appControlEnableAction => 'Enable';

  @override
  String get appControlEnableTitle => 'Enable app control';

  @override
  String appControlEnableIntro(String name) {
    return '$name will be able to view and change Kelivo settings.';
  }

  @override
  String get appControlDirectTitle => 'Runs directly';

  @override
  String get appControlDirectBody =>
      'Read logs and settings, add providers, and edit prompts or world books. Reversible changes have an Undo button.';

  @override
  String get appControlAskTitle => 'Asks first';

  @override
  String get appControlAskBody =>
      'Deletes, replacing credentials, changing endpoints, local MCP commands, scheduled tasks, higher subtask limits, and bulk edits ask for approval.';

  @override
  String get appControlLimitsTitle => 'Outside its permissions';

  @override
  String get appControlLimitsBody =>
      'Reading saved credentials, granting tool access, and backing up or restoring the app are unavailable.';

  @override
  String get appControlWebNotice =>
      'This assistant can also read web content. A page could influence the changes it requests.';

  @override
  String get appControlReadGroup => 'Lookups';

  @override
  String get appControlFillKey => 'Enter API key';

  @override
  String get appControlUndoChanged =>
      'The object or its references have changed since this step.';

  @override
  String get appControlUndoUnavailable =>
      'This step can no longer be undone here.';

  @override
  String get appControlImpact => 'Impact';

  @override
  String appControlEffect(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'credential': 'The previous credential will be lost.',
      'endpoint': 'Saved credentials may be sent to the new endpoint.',
      'localCommand': 'Connecting starts this process on your device.',
      'schedule': 'This task can run and use model credits while you are away.',
      'bulk': 'Multiple existing entries will be updated.',
      'delete': 'Deletion cannot be undone.',
      'overwrite': 'Existing file contents will be replaced.',
      'currentConversation': 'This conversation is using the provider.',
      'selected': 'The current selection will change.',
      'other': '$kind',
    });
    return '$_temp0';
  }

  @override
  String appControlConversationReferences(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count conversations will switch back to their assistants’ models.',
      one: 'One conversation will switch back to its assistant’s model.',
    );
    return '$_temp0';
  }

  @override
  String appControlModelReference(String slot) {
    return 'The $slot model selection will be cleared.';
  }

  @override
  String appControlAction(String action, String object, String target) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'list': 'List',
      'show': 'View',
      'help': 'Look up',
      'add': 'Add',
      'set': 'Update',
      'remove': 'Delete',
      'enable': 'Enable',
      'disable': 'Disable',
      'fetch': 'Fetch',
      'clear': 'Clear',
      'open': 'Open',
      'assign': 'Assign',
      'choose': 'Select',
      'import': 'Import',
      'export': 'Export',
      'other': 'View',
    });
    return '$_temp0 $object $target';
  }

  @override
  String get appControlFailed => 'Not executed';

  @override
  String appControlKeyState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'set': 'Set',
      'other': 'Not set',
    });
    return '$_temp0';
  }

  @override
  String get appControlEditConflict =>
      'These settings changed while the editor was open. Reopen it to review the current values.';

  @override
  String get appControlUndoHistoryFailed =>
      'The change was undone, but the chat could not save the updated step.';

  @override
  String get toolApprovalFullAccessScope =>
      'Approves pending requests in the parent chat and its subtasks, except calendar deletions.';

  @override
  String get appControlSubagentLimit =>
      'Raising this limit affects all assistants and may increase usage costs.';

  @override
  String get subagentDelegation => 'Delegation';

  @override
  String get subagentEnable => 'Delegate subtasks';

  @override
  String get subagentEnableHelp =>
      'Send independent tasks to subagents and collect their conclusions.';

  @override
  String get subagentEligible => 'Available as a subagent';

  @override
  String get subagentRole => 'As a subagent';

  @override
  String get subagentEligibleHelp =>
      'Let other assistants assign tasks to it, or mention it with @.';

  @override
  String get subagentDescriptionHelp =>
      'Helps other assistants decide when to delegate.';

  @override
  String get subagentRoster => 'Available subagents';

  @override
  String get subagentRosterEmpty =>
      'Select at least one subagent to delegate tasks.';

  @override
  String get subagentGeneral => 'General subagent';

  @override
  String get subagentGeneralHelp => 'Uses the current model and tools';

  @override
  String get subagentDescription => 'Description';

  @override
  String get subagentDescriptionHint =>
      'What tasks is this assistant suited for?';

  @override
  String get subagentRunSettings => 'Run settings for all assistants';

  @override
  String subagentGroupWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subtasks',
      one: '1 subtask',
    );
    return '$_temp0';
  }

  @override
  String get subagentGenerate => 'Generate from instructions';

  @override
  String get subagentConcurrency => 'Concurrent subtasks';

  @override
  String get subagentRounds => 'Model requests per run';

  @override
  String get subagentRoundsHelp =>
      'For multi-round tasks, the last request is reserved for reporting. At the limit, the main assistant can resume the task once with a fresh request budget.';

  @override
  String get subagentModelChoices => 'Model overrides';

  @override
  String get subagentModelChoicesHelp =>
      'The parent assistant can only specify models you select here. If you leave this empty, general subagents use the current chat model and other assistants use their own default.';

  @override
  String subagentModelChoicesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      zero: 'None',
    );
    return '$_temp0';
  }

  @override
  String get modelSelectSheetClearSelection => 'Clear';

  @override
  String get modelSelectSheetSelected => 'Selected';

  @override
  String get subagentPlanning => 'Splitting the task';

  @override
  String subagentGroup(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delegated $count subtasks',
      one: 'Delegated 1 subtask',
    );
    return '$_temp0';
  }

  @override
  String get subagentQueued => 'Queued';

  @override
  String get subagentRunning => 'Working';

  @override
  String get subagentApproval => 'Awaiting approval';

  @override
  String get subagentCompleted => 'Completed';

  @override
  String get subagentFailed => 'Failed';

  @override
  String subagentFailedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count failed',
      one: '1 failed',
    );
    return '$_temp0';
  }

  @override
  String get subagentStopped => 'Stopped';

  @override
  String get subagentInterrupted => 'Interrupted';

  @override
  String get subagentLimit => 'Request limit reached';

  @override
  String get subagentStop => 'Stop subtask';

  @override
  String get subagentContinue =>
      'Continue and report back to the main assistant';

  @override
  String get subagentFollowUp => 'Ask a follow-up';

  @override
  String get subagentSteer => 'Add instructions';

  @override
  String get subagentPromote => 'Keep as a separate chat';

  @override
  String subagentBackground(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count background subtasks',
      one: '1 background subtask',
    );
    return '$_temp0';
  }

  @override
  String get subagentReport => 'Subagent report';

  @override
  String get subagentReportReady => 'Your subagent results are ready.';

  @override
  String get subagentNotificationHelp =>
      'Notify when background subtasks finish while you are away from their chat.';

  @override
  String get subagentBrief => 'Task brief';

  @override
  String get subagentMention => 'Delegate to';

  @override
  String get subagentGone => 'This subtask is no longer available.';

  @override
  String get subagentContinuePrompt =>
      'Continue the assigned task from the existing work and return your conclusion.';

  @override
  String get subagentUsagePurpose => 'Subtask';

  @override
  String subagentQueueAhead(int count) {
    return 'Queued · $count ahead';
  }

  @override
  String get subagentSend => 'Send instructions';

  @override
  String get chatArchiveTitle => 'Archived chats';

  @override
  String get chatArchiveAction => 'Archive';

  @override
  String chatArchiveSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Archived $count chats',
      one: 'Archived 1 chat',
    );
    return '$_temp0';
  }

  @override
  String get chatArchiveAutoDelete => 'Auto-delete';

  @override
  String get chatArchiveForever => 'Keep forever';

  @override
  String chatArchivePeriod(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
    );
    return '$_temp0';
  }

  @override
  String chatArchiveAutoDeleteConfirm(int days) {
    return 'On this device, chats will be permanently deleted $days days after you archive them. This includes chats restored from backups. Chats already past this limit will be deleted now.';
  }

  @override
  String chatArchiveArchivedOn(String date) {
    return 'Archived $date';
  }

  @override
  String chatArchiveDeletesOn(String date) {
    return 'Deletes $date';
  }

  @override
  String get chatArchiveRestore => 'Restore';

  @override
  String get chatArchiveRestored => 'Chat restored';

  @override
  String get chatArchiveDelete => 'Delete permanently';

  @override
  String chatArchiveDeleteConfirm(String title) {
    return 'Permanently delete “$title” and all its messages? This cannot be undone.';
  }

  @override
  String get chatArchiveEmpty => 'No archived chats';

  @override
  String get chatArchiveFailed =>
      'Could not update the archive. Please try again.';

  @override
  String get chatArchiveBusy =>
      'Wait for the replies to finish before archiving these chats.';

  @override
  String get chatArchiveOpenHint =>
      'Restore this chat in Settings → Archived chats to open it.';

  @override
  String get modelApiProtocol => 'API protocol';

  @override
  String get modelProtocolAuto => 'Auto · Follow provider';

  @override
  String get modelProtocolHint =>
      'Uses the provider default unless you select another API at the same address.';

  @override
  String get modelProtocolSupported => 'Listed by relay';

  @override
  String get modelProtocolSupportHint =>
      'Listed APIs may depend on your key group. Check the connection before use.';

  @override
  String get modelProtocolFromRelay => 'Use the relay’s declarations';

  @override
  String modelProtocolApplied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Set the API for $count models using relay declarations',
      one: 'Set the API for one model using the relay’s declaration',
    );
    return '$_temp0';
  }

  @override
  String modelProtocolUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updated the API for $count models',
      one: 'Updated the API for one model',
    );
    return '$_temp0';
  }

  @override
  String get modelProtocolDefaultHint =>
      'This is the default API. You can choose a different API in each model’s settings.';

  @override
  String modelProtocolDifferent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count models use a different API.',
      one: 'One model uses a different API.',
    );
    return 'This is the default API. $_temp0';
  }

  @override
  String modelProtocolFailure(String protocol) {
    return 'This model uses a custom $protocol API. Check that the address supports it.';
  }

  @override
  String get modelProtocolReset => 'Switch back to Auto';

  @override
  String get modelProtocolUrl => 'Request URL';

  @override
  String get keyGroupTitle => 'Key group';

  @override
  String get keyGroupDefault => 'Default group';

  @override
  String get keyGroupNew => 'New group';

  @override
  String get keyGroupSettings => 'Group settings';

  @override
  String get keyGroupName => 'Group name';

  @override
  String get keyGroupRateHint =>
      'Only affects cost estimates. Leave blank to use the provider rate.';

  @override
  String get keyGroupEnabled => 'Enable group';

  @override
  String get keyGroupEnabledHint =>
      'When off, this group’s models are hidden in the model picker.';

  @override
  String get keyGroupHint =>
      'Keys rotate within a group. Put keys with different prices in separate groups.';

  @override
  String keyGroupSummary(int models, int keys) {
    String _temp0 = intl.Intl.pluralLogic(
      models,
      locale: localeName,
      other: '$models models',
      one: '1 model',
    );
    String _temp1 = intl.Intl.pluralLogic(
      keys,
      locale: localeName,
      other: '$keys keys',
      one: '1 key',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String keyGroupInUse(int count) {
    return 'Move or remove the keys and models before deleting this group. Models using it: $count.';
  }

  @override
  String keyGroupNoModel(String group) {
    return 'Add a model to $group before testing its keys.';
  }

  @override
  String keyGroupUnavailable(String group) {
    return 'No available API key in $group. Check the group and its keys.';
  }

  @override
  String get keyGroupAll => 'All groups';

  @override
  String get keyGroupSearch => 'Search models, providers or key groups';

  @override
  String keyGroupFetchFailed(String group) {
    return 'Couldn’t load the model list for $group, so it’s missing below.';
  }

  @override
  String keyGroupKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You can still use the $count models you added earlier.',
      one: 'You can still use the model you added earlier.',
    );
    return '$_temp0';
  }

  @override
  String keyGroupSplitTitle(int count) {
    return 'Split these keys into $count groups?';
  }

  @override
  String keyGroupSplitHint(String group) {
    return 'Keys in $group returned different model lists. Rotating them together can cause failures. Existing models will go to the first matching group.';
  }

  @override
  String get keyGroupSplit => 'Split keys';

  @override
  String get keyGroupKeep => 'Keep together';
}
