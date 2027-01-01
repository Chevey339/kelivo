import '../services/media/fal_model_catalog.dart';
import '../services/media/replicate_models.dart';
import '../services/media/modelscope_models.dart';
import '../models/image_upload_quality.dart';
export '../models/image_upload_quality.dart';
import '../models/attachment_retention.dart';
import '../models/text_attachment_limit.dart';
import '../models/native_compaction.dart';
import '../../l10n/app_language.dart';
import '../models/compression_config.dart';
import '../services/auth/provider_oauth_service.dart';
import '../models/mobile_background_settings.dart';
import '../models/sidebar_layout.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:collection';
import 'package:collection/collection.dart' show DeepCollectionEquality;
import 'dart:io';
import 'package:socks5_proxy/socks_client.dart' as socks;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random, max;

import '../models/request_budget.dart';
import 'package:path/path.dart' as p;
import '../services/search/search_service.dart';
import '../services/search/web_fetch_service.dart';
import '../services/tts/network_tts.dart';
import '../services/tts/tts_text_selection.dart';
import '../services/asr/asr_service_options.dart';
import '../services/network/client_certificates.dart';
import '../services/network/request_logger.dart';
import '../services/logging/context_logger.dart';
import '../services/logging/flutter_logger.dart';
import '../services/learning_mode_store.dart';
import '../models/api_keys.dart';
import '../models/client_certificate.dart';
import '../utils/provider_url.dart';
import '../models/avatar_config.dart';
import '../models/backup.dart';
import '../models/backup_encryption_algorithm.dart';
import '../models/compress_context_options.dart';
import '../models/auto_retry_options.dart';
import '../models/provider_group.dart';
import '../models/provider_balance_refresh_interval.dart';
import '../models/provider_quota_source.dart';
export '../models/provider_quota_source.dart';
import '../services/haptics.dart';
import '../services/api/retry_policy.dart';
import '../services/screen_wakelock.dart';
import '../services/fonts/stix_math_text.dart';
import '../../utils/app_directories.dart';
import '../../utils/sandbox_path_resolver.dart';
import '../../utils/avatar_cache.dart';
import '../models/assistant.dart';
import '../models/model_spec.dart';
import '../models/media_creation.dart';
import '../models/reasoning_request.dart';
import '../services/model_spec/model_list_metadata_cache.dart';
import '../services/model_spec/model_spec_resolver.dart';
import '../services/model_spec/ollama_model_service.dart';
import '../../utils/provider_grouping_logic.dart';
import '../../utils/brand_assets.dart';
import '../../utils/image_compressor.dart';
import '../database/business_preferences.dart';
import '../database/business_settings_router.dart';
import '../services/backup/backup_secure_password_store.dart';
import '../services/backup/backup_encryption.dart';
import '../services/backup/backup_cancel_token.dart';
import '../services/memory/memory_prompts.dart';
import '../services/memory/memory_trace.dart';
import '../../theme/palettes.dart';
import '../../theme/custom_theme.dart';
import '../../theme/chat_bubble_style.dart';
import '../models/tool_schema_override.dart';
import '../models/translation_language.dart';
import '../services/app_exit_flush.dart';
import '../services/linux_window_service.dart';
import '../services/provider_balance_refresh.dart';
import '../services/usage/usage_recorder.dart';
import '../utils/model_cost.dart';
import '../../desktop/desktop_startup_service.dart';

// Desktop: topic list position
enum DesktopTopicPosition { left, right }

// Desktop: send message shortcut
enum DesktopSendShortcut { enter, ctrlEnter }

// Desktop: message navigation buttons visibility mode
enum DesktopMessageNavButtonsMode {
  always,
  scroll,
  hover,
  scrollAndHover,
  never,
}

// Mobile: message navigation buttons visibility mode
enum MobileMessageNavButtonsMode { always, scroll, never }

enum ChatMathFont { standard, stixTwo }

enum TokenFooterPlacement { corner, below }

enum TokenFooterItem {
  total,
  inputOutput,
  cache,
  speed,
  duration,
  cost,
  requests,
}

class SettingsProvider extends ChangeNotifier {
  static const String _providersOrderKey = 'providers_order_v1';
  static const String _providerGroupsKey =
      'provider_groups_v1'; // [{id,name,createdAt}]
  static const String _providerGroupMapKey =
      'provider_group_map_v1'; // providerKey -> groupId
  static const String _providerGroupCollapsedKey =
      'provider_group_collapsed_v1'; // groupId|__ungrouped__ -> bool
  static const String _providerUngroupedPositionKey =
      'provider_ungrouped_position_v1'; // display index among groups
  static const String providerUngroupedGroupKey = '__ungrouped__';
  static const List<String> _builtInProviderKeysInOrder = [
    'OpenAI',
    'Gemini',
    'STA1N API',
    'OpenRouter',
    'KelivoIN',
    '10dian-API',
    'Sean AI',
    'DeepSeek',
    'SiliconFlow',
    'AIhubmix',
    'LAYSO AI',
    'x6.ai',
    '随想AI中转站',
    'Mumu API',
    '芯云',
    'MaruCode',
    '砂糖酒馆',
    'Vercel',
    'Aliyun',
    'Zhipu AI',
    'Claude',
    'Grok',
    'ByteDance',
    'fal',
  ];
  static const Set<String> _builtInProviderKeys = {
    ..._builtInProviderKeysInOrder,
  };
  static bool isBuiltInProvider(String key) =>
      _builtInProviderKeys.contains(key);

  static const String _themeModeKey = 'theme_mode_v1';
  static const String _providerConfigsKey = 'provider_configs_v1';
  static const String _pinnedModelsKey = 'pinned_models_v1';
  static const String _selectedModelKey = 'selected_model_v1';
  static const String _perChatModelEnabledKey = 'per_chat_model_enabled_v1';
  static const String _titleModelKey = 'title_model_v1';
  static const String _promptEnhancePromptKey = 'prompt_enhance_prompt_v1';
  static const String _titleGenerationEnabledKey =
      'title_generation_enabled_v1';
  static const String _titleOnFirstMessageKey = 'title_on_first_message_v1';
  static const String _titlePromptKey = 'title_prompt_v1';
  static const String _ocrModelKey = 'ocr_model_v1';
  static const String _ocrPromptKey = 'ocr_prompt_v1';
  static const String _summaryModelKey = 'summary_model_v1';
  static const String _summaryPromptKey = 'summary_prompt_v1';
  static const String _suggestionModelKey = 'suggestion_model_v1';
  static const String _suggestionGenerationEnabledKey =
      'suggestion_generation_enabled_v1';
  static const String _suggestionPromptKey = 'suggestion_prompt_v1';
  static const String _suggestionInsertOnTapOnlyKey =
      'suggestion_insert_on_tap_only_v1';
  static const String _compressionModeKey = 'auto_compression_mode_v1';
  static const String _compressionDefaultsKey = 'compression_defaults_v1';
  static const String _compressModelKey = 'compress_model_v1';
  static const String _compressPromptKey = 'compress_prompt_v1';
  static const String _compressLimitModeKey = 'compress_limit_mode_v1';
  static const String _nativeCompressionKey = 'native_compression_v1';
  static const String _compressNewConversationKey = 'compress_new_conversation';
  static const String _compressKeepUserMessagesKey =
      'compress_keep_user_messages_v1';
  static const String _compressMaxCharsKey = 'compress_max_chars_v1';
  static const String _themePaletteKey = 'theme_palette_v1';
  static const String _useDynamicColorKey = 'use_dynamic_color_v1';
  static const String _customThemesKey = 'custom_themes_v1';
  static const String _customThemeSelectedKey = 'custom_theme_selected_v1';
  // Legacy single-custom-palette keys (migrated into _customThemesKey on load)
  static const String _legacyCustomSeedColorKey = 'theme_custom_seed_v1';
  static const String _legacyCustomPrimaryOverrideKey =
      'theme_custom_primary_v1';
  static const String _reasoningChoiceByModelKey =
      'reasoning_choice_by_model_v1';
  static const String _titleGenerationThinkingEnabledKey =
      'title_generation_thinking_enabled_v1';
  static const String _summaryGenerationThinkingEnabledKey =
      'summary_generation_thinking_enabled_v1';
  static const String _suggestionGenerationThinkingEnabledKey =
      'suggestion_generation_thinking_enabled_v1';
  static const String _compressGenerationThinkingEnabledKey =
      'compress_generation_thinking_enabled_v1';
  static const String _translateGenerationThinkingEnabledKey =
      'translate_generation_thinking_enabled_v1';
  static const String _ocrGenerationThinkingEnabledKey =
      'ocr_generation_thinking_enabled_v1';
  static const String _memoryModelKey = 'memory_model_v1';
  static const String _memoryModelThinkingEnabledKey =
      'memory_model_thinking_enabled_v1';
  static const String _memoryPromptLangKey = 'memory_prompt_lang_v1';
  static const String _memoryTraceEnabledKey = 'memory_trace_enabled_v1';
  static const String _legacyMemoryModeKey = 'memory_legacy_mode_v1';
  static const String _legacyMemoryPromptZhKey = 'memory_legacy_prompt_zh_v1';
  static const String _legacyMemoryPromptEnKey = 'memory_legacy_prompt_en_v1';
  static const String _memoryRulesPromptZhKey = 'memory_rules_prompt_zh_v1';
  static const String _memoryRulesPromptEnKey = 'memory_rules_prompt_en_v1';
  static const String _memoryGatePromptZhKey = 'memory_gate_prompt_zh_v1';
  static const String _memoryGatePromptEnKey = 'memory_gate_prompt_en_v1';
  static const String _memoryExtractPromptZhKey = 'memory_extract_prompt_zh_v1';
  static const String _memoryExtractPromptEnKey = 'memory_extract_prompt_en_v1';
  static const String _memorySmartAddPromptZhKey =
      'memory_smart_add_prompt_zh_v1';
  static const String _memorySmartAddPromptEnKey =
      'memory_smart_add_prompt_en_v1';
  static const String _memorySmartAddBatchPromptZhKey =
      'memory_smart_add_batch_prompt_zh_v1';
  static const String _memorySmartAddBatchPromptEnKey =
      'memory_smart_add_batch_prompt_en_v1';
  static const String _memoryProfileDistillPromptZhKey =
      'memory_profile_distill_prompt_zh_v1';
  static const String _memoryProfileDistillPromptEnKey =
      'memory_profile_distill_prompt_en_v1';
  static const String _memoryMigratePromptZhKey = 'memory_migrate_prompt_zh_v1';
  static const String _memoryMigratePromptEnKey = 'memory_migrate_prompt_en_v1';
  static const String _memoryMigrationBatchSizeKey =
      'memory_migration_batch_size_v1';
  static const int defaultMemoryMigrationBatchSize = 12;
  static const int minMemoryMigrationBatchSize = 1;
  static const int maxMemoryMigrationBatchSize = 24;
  static const String _memoryInjectionMaxItemsKey =
      'memory_injection_max_items_v1';
  static const int defaultMemoryInjectionMaxItems = 10;
  static const int minMemoryInjectionMaxItems = 1;
  static const int maxMemoryInjectionMaxItems = 100;
  static const String _displayShowUserAvatarKey = 'display_show_user_avatar_v1';
  static const String _displayShowModelIconKey = 'display_show_model_icon_v1';
  static const String _displayShowModelNameTimestampKey =
      'display_show_model_name_timestamp_v1';
  static const String _displayShowTokenStatsKey = 'display_show_token_stats_v1';
  static const String _displayShowTotalTokensKey =
      'display_show_total_tokens_v1';
  static const _showConversationTokensKey =
      'display_show_conversation_tokens_v1';
  static const _showConversationCostKey = 'display_show_conversation_cost_v1';
  static const _tokenFooterPlacementKey = 'display_token_footer_placement_v1';
  static const _tokenFooterItemsKey = 'display_token_footer_items_v1';
  static const _useEnglishTokenFooterKey = 'display_token_footer_english_v1';
  static const String _usageCurrencyKey = 'usage_display_currency_v1';
  static const String _usageCnyPerUsdKey = 'usage_cny_per_usd_v1';
  static const String _displayShowUserNameTimestampKey =
      'display_show_user_name_timestamp_v1';
  static const String _displayShowUserNameKey = 'display_show_user_name_v1';
  static const String _displayShowUserTimestampKey =
      'display_show_user_timestamp_v1';
  static const String _displayShowModelNameKey = 'display_show_model_name_v1';
  static const String _displayShowModelTimestampKey =
      'display_show_model_timestamp_v1';
  static const String _displayShowUserMessageActionsKey =
      'display_show_user_message_actions_v1';
  static const String _displayShowThinkingCardsKey =
      'display_show_thinking_cards_v1';
  static const String _showThinkingTranslationKey =
      'display_show_thinking_translation_v1';
  static const String _displayShowToolCardsKey = 'display_show_tool_cards_v1';
  static const String _inlineChatImagesKey = 'display_inline_chat_images_v1';
  static const String _showChatImageInfoKey = 'display_chat_image_info_v1';
  static const String _showChatImageLinkKey = 'display_chat_image_link_v1';
  static const String _displayShowProducedFilesKey =
      'display_show_produced_files_v1';
  static const String _displayShowReasoningLevelBadgeKey =
      'display_show_reasoning_level_badge_v1';
  static const String _mobileModelSelectorTwoLineKey =
      'mobile_model_selector_two_line_v1';
  static const String _mobileModelSelectorRightRailKey =
      'mobile_model_selector_right_rail_v1';
  static const String _mobileModelSelectorAutoExpandKey =
      'display_mobile_model_selector_auto_expand_v1';
  static const String _iosNativeSelectionMenuEnabledKey =
      'ios_native_selection_menu_enabled_v1';
  static const String _displayAutoCollapseThinkingKey =
      'display_auto_collapse_thinking_v1';
  static const String _displayCollapseThinkingStepsKey =
      'display_collapse_thinking_steps_v1';
  static const String _displayShowToolResultSummaryKey =
      'display_show_tool_result_summary_v1';
  static const String _displayHideToolResultImagesKey =
      'display_hide_tool_result_images_v1';
  static const String _displayShowBrowserPageCardsKey =
      'display_show_browser_page_cards_v1';
  static const String _displayRegenerateDeleteTrailingMessagesKey =
      'display_regenerate_delete_trailing_messages_v1';
  static const String _displayShowRegenerateConfirmDialogKey =
      'display_show_regenerate_confirm_dialog_v1';
  static const String _chatForkKeepMessageVersionsKey =
      'chat_fork_keep_message_versions_v1';
  static const String _chatEditAssistantKeepThinkingToolCardsKey =
      'chat_edit_assistant_keep_thinking_tool_cards_v1';
  static const String _displayShowMessageNavKey = 'display_show_message_nav_v1';
  static const String _displayDesktopMessageNavButtonsModeKey =
      'display_desktop_message_nav_buttons_mode_v1';
  static const String _displayMobileMessageNavButtonsModeKey =
      'display_mobile_message_nav_buttons_mode_v1';
  static const String _displayUseNewAssistantAvatarUxKey =
      'display_use_new_assistant_avatar_ux_v1';
  static const String _displayShowProviderInModelCapsuleKey =
      'display_show_provider_in_model_capsule_v1';
  static const String _displayShowProviderInChatMessageKey =
      'display_show_provider_in_chat_message_v1';
  static const String _displayHapticsOnGenerateKey =
      'display_haptics_on_generate_v1';
  static const String _displayHapticsOnDrawerKey =
      'display_haptics_on_drawer_v1';
  static const String _displayHapticsGlobalEnabledKey =
      'display_haptics_global_enabled_v1';
  static const String _displayHapticsIosSwitchKey =
      'display_haptics_ios_switch_v1';
  static const String _displayHapticsOnListItemTapKey =
      'display_haptics_on_list_item_tap_v1';
  static const String _displayHapticsOnCardTapKey =
      'display_haptics_on_card_tap_v1';
  static const String _displayKeepScreenOnDuringGenerationKey =
      'display_keep_screen_on_during_generation_v1';
  static const String _autoCheckAppUpdatesKey = 'display_show_app_updates_v1';
  static const String _displayKeepSidebarOpenOnAssistantTapKey =
      'display_keep_sidebar_open_on_assistant_tap_v1';
  static const String _displayKeepSidebarOpenOnTopicTapKey =
      'display_keep_sidebar_open_on_topic_tap_v1';
  static const String _displayKeepAssistantListExpandedOnSidebarCloseKey =
      'display_keep_assistant_list_expanded_on_sidebar_close_v1';
  static const String _displayNewChatOnAssistantSwitchKey =
      'display_new_chat_on_assistant_switch_v1';
  static const String _displayNewChatOnLaunchKey =
      'display_new_chat_on_launch_v1';
  static const String _displayNewChatAfterDeleteKey =
      'display_new_chat_after_delete_v1';
  static const String _displayEnterToSendOnMobileKey =
      'display_enter_to_send_on_mobile_v1';
  static const String _displayLongPasteAsFileKey =
      'display_long_paste_as_file_v1';
  static const String _displayLongPasteAsFileThresholdKey =
      'display_long_paste_as_file_threshold_v1';
  static const String _textAttachmentLimitMiBKey =
      'display_text_attachment_limit_mib_v1';
  static const String _desktopSendShortcutKey = 'desktop_send_shortcut_v1';
  static const String _displayDesktopFullWidthChatKey =
      'display_desktop_full_width_chat_v1';
  static const String _displayChatFontScaleKey = 'display_chat_font_scale_v1';
  static const String _displayAutoScrollEnabledKey =
      'display_auto_scroll_enabled_v1';
  static const String _displayChatBackgroundMaskStrengthKey =
      'display_chat_background_mask_strength_v1';
  static const String _displayChatInputBackgroundOpacityLightKey =
      'display_chat_input_background_opacity_light_v1';
  static const String _displayChatInputBackgroundOpacityDarkKey =
      'display_chat_input_background_opacity_dark_v1';
  static const String _displayEnableDollarLatexKey =
      'display_enable_dollar_latex_v1';
  static const String _displayEnableMathRenderingKey =
      'display_enable_math_rendering_v1';
  static const String _chatMathFontKey = 'display_chat_math_font_v1';
  static const String _displayUseLegacyInlineCodeStyleKey =
      'display_use_legacy_inline_code_style_v1';
  static const String _displayUseLegacyCodeBlockStyleKey =
      'display_use_legacy_code_block_style_v1';
  static const String _displayUseLegacyDetailsBlockStyleKey =
      'display_use_legacy_details_block_style_v1';
  static const String _displayEnableUserMarkdownKey =
      'display_enable_user_markdown_v1';
  static const String _displayEnableReasoningMarkdownKey =
      'display_enable_reasoning_markdown_v1';
  static const String _displayShowGenUiHeaderKey =
      'display_show_genui_header_v1';
  static const String _displayEnableAssistantMarkdownKey =
      'display_enable_assistant_markdown_v1';
  static const String _displayShowChatListDateKey =
      'display_show_chat_list_date_v1';
  static const String _imageCropperEnabledKey = 'image_cropper_enabled_v1';
  static const String _imageUploadQualityKey = 'image_upload_quality_v1';
  static const String _imageCompressCustomQualityKey =
      'image_compress_custom_quality_v1';
  static const String _imageCompressTransparentEnabledKey =
      'image_compress_transparent_enabled_v1';
  static const String _sendMarkdownImageLinksAsImagesKey =
      'send_markdown_image_links_as_images_v1';
  static const String _displayMobileCodeBlockWrapKey =
      'display_mobile_code_block_wrap_v1';
  static const String _displayAutoCollapseCodeBlockKey =
      'display_auto_collapse_code_block_v1';
  static const String _displayAutoCollapseCodeBlockLinesKey =
      'display_auto_collapse_code_block_lines_v1';
  static const String _displayCollapseLongUserMessagesKey =
      'display_collapse_long_user_messages_v1';
  static const String _displayCollapseLongUserMessageCharsKey =
      'display_collapse_long_user_message_chars_v1';
  static const String _displayDesktopAutoSwitchTopicsKey =
      'display_desktop_auto_switch_topics_v1';
  static const String _displayDesktopShowTrayKey =
      'display_desktop_show_tray_v1';
  static const String _displayDesktopMinimizeToTrayOnCloseKey =
      'display_desktop_minimize_to_tray_on_close_v1';
  static const String _displayUsePureBackgroundKey =
      'display_use_pure_background_v1';
  static const String _displayUseLayeredSurfacesKey =
      'display_use_layered_surfaces_v1';
  static const String _displayUseLayeredSheetTilesKey =
      'display_use_layered_sheet_tiles_v1';
  static const String _displayShowAssistantBodyBubbleKey =
      'display_show_assistant_body_bubble_v1';
  static const String _displayAssistantBubbleFitContentKey =
      'display_assistant_bubble_fit_content_v1';
  static const String _displayAssistantBubbleSplitParagraphsKey =
      'display_assistant_bubble_split_paragraphs_v1';
  static const String _displayChatMessageBackgroundStyleKey =
      'display_chat_message_background_style_v1';
  static const String _chatBubbleStyleOverridesKey =
      'chat_bubble_style_overrides_v1';
  static const String _userChatBubbleStyleOverridesKey =
      'chat_bubble_style_overrides_user_v1';
  static const String _thinkingToolCardStyleKey =
      'chat_bubble_style_thinking_tool_card_v1';
  static const String _toolSchemaOverridesKey = 'tool_schema_overrides_v1';
  static const String _mobileAssistantEditTabOrderKey =
      'mobile_assistant_edit_tab_order_v1';
  static const String _mobileAssistantEditTabHiddenKey =
      'mobile_assistant_edit_tab_hidden_v1';
  static const String _mobileAssistantDetailOutlineEnabledKey =
      'mobile_assistant_detail_outline_enabled_v1';
  // Network request logging (debug)
  static const String _requestLogEnabledKey = 'request_log_enabled_v1';
  static const String _contextLogEnabledKey = 'context_log_enabled_v1';
  // Flutter runtime logging (debug)
  static const String _flutterLogEnabledKey = 'flutter_log_enabled_v1';
  // Log settings: save response output, auto-delete, max size
  static const String _logSaveOutputKey = 'log_save_output_v1';
  static const String _logElideLargePayloadsKey = 'log_elide_large_payloads_v1';
  static const String _logAutoDeleteDaysKey = 'log_auto_delete_days_v1';
  static const String _logMaxSizeMBKey = 'log_max_size_mb_v1';
  static const String _appLaunchCountKey = 'app_launch_count_v1';
  // Desktop topic panel placement + right sidebar open state
  static const String _desktopTopicPositionKey = 'desktop_topic_position_v1';
  static const String _mobileBackgroundKey = 'mobile_background_settings_v1';
  // Fonts
  static const String _displayAppFontFamilyKey = 'display_app_font_family_v1';
  static const String _displayCodeFontFamilyKey = 'display_code_font_family_v1';
  // Legacy keys from the removed Google Fonts picker; only read once to
  // migrate old selections back to the system default, then deleted.
  static const String _legacyAppFontIsGoogleKey =
      'display_app_font_is_google_v1';
  static const String _legacyCodeFontIsGoogleKey =
      'display_code_font_is_google_v1';
  static const String _displayAppFontLocalPathKey =
      'display_app_font_local_path_v1';
  static const String _displayCodeFontLocalPathKey =
      'display_code_font_local_path_v1';
  static const _terminalFontPathKey = 'display_terminal_font_local_path_v1';
  static const String _displayAppFontLocalAliasKey =
      'display_app_font_local_alias_v1';
  static const String _displayCodeFontLocalAliasKey =
      'display_code_font_local_alias_v1';
  static const String _appLocaleKey = 'app_locale_v1';
  static const String _translateModelKey = 'translate_model_v1';
  static const String _translatePromptKey = 'translate_prompt_v1';
  static const String _translateTargetLangKey = 'translate_target_lang_v1';
  static const String _translateVisibleLanguageCodesKey =
      'translate_visible_language_codes_v1';
  static const String _translateCustomLanguagesKey =
      'translate_custom_languages_v1';
  static const String _ocrEnabledKey = 'ocr_enabled_v1';
  static const String _learningModeEnabledKey = 'learning_mode_enabled_v1';
  static const String _learningModePromptKey = 'learning_mode_prompt_v1';
  static const String _searchServicesKey = 'search_services_v1';
  static const String _searchCommonKey = 'search_common_v1';
  static const String _searchSelectedKey = 'search_selected_v1';
  static const String _searchEnabledKey = 'search_enabled_v1';
  static const String _searchAutoTestOnLaunchKey =
      'search_auto_test_on_launch_v1';
  static const String _webFetchModeKey = 'search_web_fetch_v1';
  static const String _backupEncryptionEnabledKey =
      'backup_encryption_enabled_v1';
  static const String _webDavConfigKey = 'webdav_config_v1';
  static const String _s3ConfigKey = 's3_config_v1';
  // Global network proxy
  static const String _globalProxyEnabledKey = 'global_proxy_enabled_v1';
  static const String _globalProxyTypeKey =
      'global_proxy_type_v1'; // http|https|socks5
  static const String _globalProxyHostKey = 'global_proxy_host_v1';
  static const String _globalProxyPortKey = 'global_proxy_port_v1';
  static const String _globalProxyUsernameKey = 'global_proxy_username_v1';
  static const String _globalProxyPasswordKey = 'global_proxy_password_v1';
  static const String _globalProxyBypassKey = 'global_proxy_bypass_v1';
  static const String _defaultGlobalProxyBypassRules =
      'localhost,127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,::1';
  static const String _autoRetryOptionsKey = 'auto_retry_options';
  static const String _clientCertificatesKey = 'client_certificates_v1';
  // TTS services (network)
  static const String _ttsServicesKey = 'tts_services_v1';
  static const String _ttsSelectedServiceIdKey = 'tts_selected_service_id_v1';
  // Legacy index key, read once during migration.
  static const String _ttsSelectedKey = 'tts_selected_v1';
  static const String _ttsAutoPlayAssistantRepliesKey =
      'tts_auto_play_assistant_replies_v1';
  static const String _ttsTextSelectionModeKey = 'tts_text_selection_mode_v1';
  static const String _asrServicesKey = 'asr_services_v1';
  static const String _asrSelectedServiceIdKey = 'asr_selected_service_id_v1';
  // Desktop UI
  static const String _desktopSidebarWidthKey = 'desktop_sidebar_width_v1';
  static const String _desktopSidebarOpenKey = 'desktop_sidebar_open_v1';

  List<ClientCertificate> _clientCertificates = const <ClientCertificate>[];
  List<ClientCertificate> get clientCertificates => _clientCertificates;

  // ===== Network TTS services =====
  List<TtsServiceOptions> _ttsServices = const <TtsServiceOptions>[];
  String? _selectedTtsServiceId; // null => use System TTS
  bool _ttsAutoPlayAssistantReplies = false;
  TtsTextSelectionMode _ttsTextSelectionMode = TtsTextSelectionMode.fullText;
  List<TtsServiceOptions> get ttsServices => _ttsServices;
  String? get selectedTtsServiceId => _selectedTtsServiceId;
  int get ttsServiceSelected {
    final selectedId = _selectedTtsServiceId;
    if (selectedId == null) return -1;
    return _ttsServices.indexWhere((service) => service.id == selectedId);
  }

  bool get usingSystemTts => _selectedTtsServiceId == null;
  bool get ttsAutoPlayAssistantReplies => _ttsAutoPlayAssistantReplies;
  TtsTextSelectionMode get ttsTextSelectionMode => _ttsTextSelectionMode;
  TtsServiceOptions? get selectedTtsService {
    final selectedId = _selectedTtsServiceId;
    if (selectedId == null) return null;
    for (final service in _ttsServices) {
      if (service.id == selectedId) return service;
    }
    return null;
  }

  // ASR is opt-in. An empty list intentionally keeps voice input hidden.
  List<AsrServiceOptions> _asrServices = const <AsrServiceOptions>[];
  String? _selectedAsrServiceId;
  List<AsrServiceOptions> get asrServices => _asrServices;
  String? get selectedAsrServiceId => _selectedAsrServiceId;
  AsrServiceOptions? get selectedAsrService {
    final selectedId = _selectedAsrServiceId;
    if (selectedId == null) return null;
    for (final service in _asrServices) {
      if (service.id == selectedId) return service;
    }
    return null;
  }

  List<String> _providersOrder = const [];
  List<String> get providersOrder => _providersOrder;

  // ===== Provider grouping =====
  List<ProviderGroup> _providerGroups = const <ProviderGroup>[];
  Map<String, String> _providerGroupMap =
      <String, String>{}; // providerKey -> groupId
  final Map<String, bool> _providerGroupCollapsed =
      <String, bool>{}; // groupId|__ungrouped__ -> bool
  int _providerUngroupedPosition = 0;

  List<ProviderGroup> get providerGroups => List.unmodifiable(_providerGroups);
  int get providerUngroupedDisplayIndex =>
      _providerUngroupedPosition.clamp(0, _providerGroups.length);

  ProviderGroup? groupById(String id) {
    for (final g in _providerGroups) {
      if (g.id == id) return g;
    }
    return null;
  }

  String? groupIdForProvider(String providerKey) {
    final gid = _providerGroupMap[providerKey];
    if (gid == null) return null;
    return groupById(gid) == null ? null : gid;
  }

  bool get providerGroupingActive {
    for (final entry in _providerGroupMap.entries) {
      final gid = entry.value;
      if (groupById(gid) != null) return true;
    }
    return false;
  }

  bool isGroupCollapsed(String groupIdOrUngrouped) =>
      _providerGroupCollapsed[groupIdOrUngrouped] ?? false;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;
  // Theme palette & dynamic color
  String _themePaletteId = 'default';
  String get themePaletteId => _themePaletteId;
  bool _useDynamicColor = true; // when supported on Android
  bool get useDynamicColor => _useDynamicColor;
  bool _dynamicColorSupported = false; // runtime capability, not persisted
  bool get dynamicColorSupported => _dynamicColorSupported;

  // Custom user themes: name + primary/secondary/tertiary
  List<CustomTheme> _customThemes = const <CustomTheme>[];
  List<CustomTheme> get customThemes =>
      List<CustomTheme>.unmodifiable(_customThemes);
  String? _selectedCustomThemeId;
  String? get selectedCustomThemeId => _selectedCustomThemeId;
  CustomTheme? get selectedCustomTheme {
    final id = _selectedCustomThemeId;
    if (id == null) return null;
    for (final t in _customThemes) {
      if (t.id == id) return t;
    }
    return null;
  }

  // When enabled, force pure white/black backgrounds regardless of theme color
  bool _usePureBackground = false;
  bool get usePureBackground => _usePureBackground;

  // Experimental HCT surface ladder. Default off = HEAD formulas.
  bool _useLayeredSurfaces = false;
  bool get useLayeredSurfaces => _useLayeredSurfaces;

  // When off, action tiles inside sheets stay the same color as the sheet.
  bool _useLayeredSheetTiles = false;
  bool get useLayeredSheetTiles => _useLayeredSheetTiles;

  bool _showAssistantBodyBubble = true;
  bool get configuredAssistantBodyBubble => _showAssistantBodyBubble;
  bool get configuredAssistantBubbleFitContent => _assistantBubbleFitContent;
  bool get configuredAssistantBubbleSplitParagraphs =>
      _assistantBubbleSplitParagraphs;
  bool get assistantBodyBubbleVisible =>
      _chatMessageBackgroundStyle != ChatMessageBackgroundStyle.defaultStyle &&
      _showAssistantBodyBubble;

  // The default style supports both layout options even though its body is bare.
  bool get assistantBubbleLayoutEnabled =>
      _chatMessageBackgroundStyle == ChatMessageBackgroundStyle.defaultStyle ||
      _showAssistantBodyBubble;

  // When on, assistant bubbles hug their text instead of spanning the row.
  bool _assistantBubbleFitContent = false;
  bool get assistantBubbleFitContent =>
      assistantBubbleLayoutEnabled && _assistantBubbleFitContent;

  // When on, blank lines split assistant text into one bubble per paragraph.
  bool _assistantBubbleSplitParagraphs = false;
  bool get assistantBubbleSplitParagraphs =>
      assistantBubbleLayoutEnabled && _assistantBubbleSplitParagraphs;

  // Desktop UI persisted state
  double _desktopSidebarWidth = 240;
  bool _desktopSidebarOpen = true;
  double get desktopSidebarWidth => _desktopSidebarWidth;
  bool get desktopSidebarOpen => _desktopSidebarOpen;

  // Desktop: topic list position (left or right) and right sidebar open state
  DesktopTopicPosition _desktopTopicPosition = DesktopTopicPosition.left;
  DesktopTopicPosition get desktopTopicPosition => _desktopTopicPosition;
  bool get desktopTopicsOnRight =>
      _desktopTopicPosition == DesktopTopicPosition.right;

  Map<String, ProviderConfig> _providerConfigs = {};
  int _pendingProviderSaves = 0;
  final _failedProviderSaves = <String, ProviderConfig>{};
  Map<String, ProviderConfig> get providerConfigs =>
      Map.unmodifiable(_providerConfigs);
  static const _defaultBalanceRefreshOnReply = true;
  bool _quotaRemaining = false;
  bool get quotaRemaining => _quotaRemaining;

  Future<void> setQuotaRemaining(bool value) async {
    if (_quotaRemaining == value) return;
    _quotaRemaining = value;
    notifyListeners();
    await _preferences.setBool(BusinessKeyRegistry.quotaRemainingKey, value);
  }

  int _balanceRefreshInterval = 0;
  bool _balanceRefreshOnReply = _defaultBalanceRefreshOnReply;
  int get balanceRefreshInterval => _balanceRefreshInterval;
  bool get balanceRefreshOnReply => _balanceRefreshOnReply;
  StreamSubscription<String>? _mediaBalanceSubscription;
  ProviderBalanceRefresh? _balanceRefresh;
  ProviderBalanceRefresh get balanceRefresh =>
      _balanceRefresh ??= ProviderBalanceRefresh(this);

  int balanceRefreshIntervalFor(ProviderConfig config) =>
      config.balanceRefreshInterval ?? _balanceRefreshInterval;

  bool balanceRefreshOnReplyFor(ProviderConfig config) =>
      config.balanceRefreshOnReply ?? _balanceRefreshOnReply;

  // A provider import or restored backup must never grant permission to
  // forward its credentials. Keep one approved origin pair per device/provider.
  SharedPreferences? _devicePreferences;

  String _balanceApprovalKey(String id) =>
      '${BusinessKeyRegistry.balanceGatewayPrefix}$id';

  String? approvedBalanceScope(ProviderConfig config) {
    final gateway = config.balanceGateway;
    if (gateway == null || !identical(_providerConfigs[config.id], config)) {
      return null;
    }
    final saved = _devicePreferences?.get(_balanceApprovalKey(config.id));
    return saved == gateway.scope ? gateway.scope : null;
  }

  bool needsBalanceApproval(ProviderConfig config) =>
      config.balanceGateway != null && approvedBalanceScope(config) == null;

  Future<bool> approveBalanceGateway(ProviderConfig config) async {
    final gateway = config.balanceGateway;
    final prefs = _devicePreferences;
    if (gateway == null ||
        prefs == null ||
        !identical(_providerConfigs[config.id], config)) {
      return false;
    }
    await prefs.setString(_balanceApprovalKey(config.id), gateway.scope);
    if (!identical(_providerConfigs[config.id], config)) return false;
    if (hasListeners) notifyListeners();
    return true;
  }

  Future<bool>? _revokeBalanceApproval(String id) {
    final prefs = _devicePreferences;
    final key = _balanceApprovalKey(id);
    final saved = prefs?.get(key);
    if (saved == null || saved == _providerConfigs[id]?.balanceGateway?.scope) {
      return null;
    }
    return prefs!.remove(key);
  }

  void refreshBalanceAfterReply(String providerKey) {
    final config = getProviderConfig(providerKey);
    if (config.enabled &&
        config.balanceEnabled &&
        balanceRefreshOnReplyFor(config)) {
      balanceRefresh.replyFinished(providerKey);
    }
  }

  bool get hasAnyActiveModel => _providerConfigs.values.any(
    (c) => c.enabled && c.enabledModels.isNotEmpty,
  );
  // Returns a config for the given key without mutating internal state when missing.
  // This avoids implicitly creating providers during read paths (e.g., rendering old chats).
  ProviderConfig getProviderConfig(String key, {String? defaultName}) {
    final existed = _providerConfigs[key];
    if (existed != null) return existed;
    // Return a non-persisted, default-constructed config for read-only scenarios.
    return ProviderConfig.defaultsFor(key, displayName: defaultName);
  }

  bool supportsXhighReasoning(String providerKey, String modelId) {
    final cfg = getProviderConfig(providerKey);
    return ModelSpecResolver.instance
        .spec(cfg, modelId)
        .reasoning
        .levels
        .contains(ReasoningLevel.xhigh);
  }

  bool supportsMaxReasoning(String providerKey, String modelId) {
    final cfg = getProviderConfig(providerKey);
    return ModelSpecResolver.instance
        .spec(cfg, modelId)
        .reasoning
        .levels
        .contains(ReasoningLevel.max);
  }

  // Explicitly ensure a provider config exists in memory (without persisting to storage).
  // Useful for seeding first-run defaults.
  ProviderConfig ensureProviderConfig(String key, {String? defaultName}) {
    final existed = _providerConfigs[key];
    if (existed != null) return existed;
    final cfg = ProviderConfig.defaultsFor(key, displayName: defaultName);
    _providerConfigs[key] = cfg;
    return cfg;
  }

  // Search service settings
  List<SearchServiceOptions> _searchServices = [
    SearchServiceOptions.defaultOption,
    ExaMcpOptions(id: 'default-exa-mcp'),
    DuckDuckGoOptions(id: 'default-duckduckgo'),
    FirecrawlOptions(id: 'default-firecrawl', apiKey: ''),
    AnySearchOptions(id: 'default-anysearch', apiKey: ''),
    KeenableOptions(id: 'default-keenable'),
  ];
  List<SearchServiceOptions> get searchServices =>
      List.unmodifiable(_searchServices);
  final _searchServiceAvatars = <String, AvatarConfig>{};
  AvatarConfig? searchServiceAvatar(String serviceId) =>
      _searchServiceAvatars[serviceId];
  SearchCommonOptions _searchCommonOptions = const SearchCommonOptions();
  SearchCommonOptions get searchCommonOptions => _searchCommonOptions;
  int _searchServiceSelected = 0;
  int get searchServiceSelected => _searchServiceSelected;
  bool _searchEnabled = false;
  bool get searchEnabled => _searchEnabled;
  bool _searchAutoTestOnLaunch = false;
  bool get searchAutoTestOnLaunch => _searchAutoTestOnLaunch;
  // follow | local | off | a search service id (see WebFetchMode)
  String _webFetchMode = WebFetchMode.follow;
  String get webFetchMode => _webFetchMode;
  // Ephemeral connection test results: serviceId -> connected (true), failed (false), or null (not tested)
  final Map<String, bool?> _searchConnection = <String, bool?>{};
  Map<String, bool?> get searchConnection =>
      Map.unmodifiable(_searchConnection);

  // ===== Global Proxy Settings =====
  bool _globalProxyEnabled = false;
  String _globalProxyType = 'http';
  String _globalProxyHost = '';
  String _globalProxyPort = '8080';
  String _globalProxyUsername = '';
  String _globalProxyPassword = '';
  String _globalProxyBypass = _defaultGlobalProxyBypassRules;

  bool get globalProxyEnabled => _globalProxyEnabled;
  String get globalProxyType => _globalProxyType; // http|https|socks5
  String get globalProxyHost => _globalProxyHost;
  String get globalProxyPort => _globalProxyPort;
  String get globalProxyUsername => _globalProxyUsername;
  String get globalProxyPassword => _globalProxyPassword;
  String get globalProxyBypass => _globalProxyBypass;

  AutoRetryOptions _autoRetry = const AutoRetryOptions.defaults();
  AutoRetryOptions get autoRetryOptions => _autoRetry;

  int _appLaunchCount = 0;
  int get appLaunchCount => _appLaunchCount;

  SettingsProvider(
    this._preferences, {
    this.onProviderModelsRetired,
    Stream<String>? mediaOutputsSaved,
    this.backupPasswordStore = const BackupSecurePasswordStore(),
  }) {
    _mediaBalanceSubscription = mediaOutputsSaved?.listen(
      refreshBalanceAfterReply,
    );
    ProviderOAuthService.instance.bind(this);
    _appLocaleTag = _readAppLocaleTag(_preferences);
    _loaded = _load();
  }

  SettingsProvider._withoutLoad(this._preferences)
    : backupPasswordStore = const BackupSecurePasswordStore(),
      onProviderModelsRetired = null,
      _loaded = Future<void>.value();

  /// Resolve the saved export encryption policy without initializing chat
  /// providers, seeding models or running unrelated settings migrations.
  static Future<SettingsProvider> forBackupExport(
    BusinessPreferences preferences, {
    SettingsProvider? current,
  }) async {
    if (current != null) {
      try {
        await current.loaded;
        return current;
      } catch (_) {
        // A broken unrelated setting must not prevent a recovery export.
      }
    }
    await preferences.load();
    return SettingsProvider._withoutLoad(preferences)
      .._backupEncryptionEnabled =
          preferences.getBool(_backupEncryptionEnabledKey) ?? false;
  }

  final BusinessPreferences _preferences;
  final Future<void> Function(String providerKey)? onProviderModelsRetired;
  late final Future<void> _loaded;
  Future<void> get loaded => _loaded;

  Future<void> _load() async {
    final prefs = _preferences;
    await prefs.load();
    final localPreferences = await SharedPreferences.getInstance();
    _devicePreferences = localPreferences;
    await OllamaModelService.instance.ensureLoaded();
    await ModelListMetadataCache.instance.ensureLoaded();
    _providersOrder = prefs.getStringList(_providersOrderKey) ?? [];
    final m = prefs.getString(_themeModeKey);
    switch (m) {
      case 'light':
        _themeMode = ThemeMode.light;
        break;
      case 'dark':
        _themeMode = ThemeMode.dark;
        break;
      default:
        _themeMode = ThemeMode.system;
    }
    _themePaletteId = prefs.getString(_themePaletteKey) ?? 'default';
    _useDynamicColor = prefs.getBool(_useDynamicColorKey) ?? true;
    _loadCustomThemes(prefs);
    final cfgStr = prefs.getString(_providerConfigsKey);
    _quotaRemaining =
        prefs.getBool(BusinessKeyRegistry.quotaRemainingKey) ?? false;
    _balanceRefreshInterval =
        prefs.getInt(BusinessKeyRegistry.balanceRefreshIntervalKey) ?? 0;
    _balanceRefreshOnReply =
        prefs.getBool(BusinessKeyRegistry.balanceRefreshOnReplyKey) ??
        _defaultBalanceRefreshOnReply;
    if (cfgStr != null && cfgStr.isNotEmpty) {
      try {
        final raw = jsonDecode(cfgStr) as Map<String, dynamic>;
        _providerConfigs = raw.map(
          (key, data) =>
              MapEntry(key, _storedProvider(key, data as Map<String, dynamic>)),
        );
      } catch (e, st) {
        assert(() {
          debugPrint('[SettingsProvider] providerConfigs decode failed: $e');
          debugPrint('$st');
          return true;
        }());
      }
    }

    // Restoring a backup can replace or delete providers outside the setters.
    const prefix = BusinessKeyRegistry.balanceGatewayPrefix;
    for (final key in localPreferences.getKeys()) {
      if (key.startsWith(prefix)) {
        await _revokeBalanceApproval(key.substring(prefix.length));
      }
    }

    // load provider grouping
    try {
      final groupsStr = prefs.getString(_providerGroupsKey) ?? '';
      _providerGroups = groupsStr.isEmpty
          ? const <ProviderGroup>[]
          : ProviderGroup.decodeList(groupsStr);
    } catch (_) {
      _providerGroups = const <ProviderGroup>[];
    }
    try {
      final mapStr = prefs.getString(_providerGroupMapKey) ?? '';
      if (mapStr.isNotEmpty) {
        final raw = jsonDecode(mapStr) as Map<String, dynamic>;
        _providerGroupMap = raw.map((k, v) => MapEntry(k, v.toString()));
      } else {
        _providerGroupMap = <String, String>{};
      }
    } catch (_) {
      _providerGroupMap = <String, String>{};
    }
    try {
      final collapsedStr = prefs.getString(_providerGroupCollapsedKey) ?? '';
      if (collapsedStr.isNotEmpty) {
        final raw = jsonDecode(collapsedStr) as Map<String, dynamic>;
        _providerGroupCollapsed
          ..clear()
          ..addAll(
            raw.map(
              (k, v) => MapEntry(k, (v is bool) ? v : (v.toString() == 'true')),
            ),
          );
      } else {
        _providerGroupCollapsed.clear();
      }
    } catch (_) {
      _providerGroupCollapsed.clear();
    }
    _providerUngroupedPosition =
        prefs.getInt(_providerUngroupedPositionKey) ?? _providerGroups.length;
    final folded = prefs.get(
      BusinessKeyRegistry.modelSelectorCollapsedGroupsKey,
    );
    if (folded is List) {
      // Provider keys are nonempty. The empty entry represents Favorites.
      _collapsedModelSelectorGroups = Set.unmodifiable(
        folded
            .whereType<String>()
            .map((id) => id.isEmpty ? null : id)
            .where(_isModelSelectorGroup),
      );
      if (_collapsedModelSelectorGroups.length != folded.length) {
        await _persistCollapsedModelSelectorGroups();
      }
    }
    // load pinned models
    final pinned = prefs.getStringList(_pinnedModelsKey) ?? const <String>[];
    _pinnedModels
      ..clear()
      ..addAll(pinned);
    _subagentModels = _readSubagentModels(
      prefs.get(BusinessKeyRegistry.subagentModelsKey),
    );
    // load selected model
    final sel = prefs.getString(_selectedModelKey);
    if (sel != null && sel.contains('::')) {
      final parts = sel.split('::');
      if (parts.length >= 2) {
        _currentModelProvider = parts[0];
        _currentModelId = parts.sublist(1).join('::');
      }
    }
    // load title model
    final titleSel = prefs.getString(_titleModelKey);
    if (titleSel != null && titleSel.contains('::')) {
      final parts = titleSel.split('::');
      if (parts.length >= 2) {
        _titleModelProvider = parts[0];
        _titleModelId = parts.sublist(1).join('::');
      }
    }
    for (final slot in CreationModelSlot.values) {
      if (prefs.getString(slot.settingKey) case final key?) {
        _creationModelKeys[slot] = key;
      }
    }
    _promptEnhancePrompt =
        prefs.getString(_promptEnhancePromptKey) ?? defaultPromptEnhancePrompt;
    _perChatModelEnabled = prefs.getBool(_perChatModelEnabledKey) ?? false;
    _titleGenerationEnabled = prefs.getBool(_titleGenerationEnabledKey) ?? true;
    _titleOnFirstMessage = prefs.getBool(_titleOnFirstMessageKey) ?? true;
    // load title prompt
    final tp = prefs.getString(_titlePromptKey);
    _titlePrompt = (tp == null || tp.trim().isEmpty) ? defaultTitlePrompt : tp;
    // load translate model
    final translateSel = prefs.getString(_translateModelKey);
    if (translateSel != null && translateSel.contains('::')) {
      final parts = translateSel.split('::');
      if (parts.length >= 2) {
        _translateModelProvider = parts[0];
        _translateModelId = parts.sublist(1).join('::');
      }
    }
    // load translate prompt
    final transp = prefs.getString(_translatePromptKey);
    _translatePrompt = (transp == null || transp.trim().isEmpty)
        ? defaultTranslatePrompt
        : transp;
    // load translate target language
    if (_translateTargetRevision == 0) {
      _translateTargetLang = _savedTranslateTargetLang;
    }
    _customTranslationLanguages = _decodeCustomTranslationLanguages(
      prefs.get(_translateCustomLanguagesKey),
    );
    final visibleLanguages = _translationLanguagesForCodes(
      prefs.getStringList(_translateVisibleLanguageCodesKey) ?? const [],
      _customTranslationLanguages,
    );
    _visibleTranslationLanguages = visibleLanguages.isEmpty
        ? supportedLanguages
        : visibleLanguages;
    // load OCR model
    final ocrSel = prefs.getString(_ocrModelKey);
    if (ocrSel != null && ocrSel.contains('::')) {
      final parts = ocrSel.split('::');
      if (parts.length >= 2) {
        _ocrModelProvider = parts[0];
        _ocrModelId = parts.sublist(1).join('::');
      }
    }
    // load OCR prompt (null = default; empty string is an explicit clear)
    final ocrp = prefs.getString(_ocrPromptKey);
    _ocrPrompt = ocrp ?? defaultOcrPrompt;
    // load OCR enabled (only effective when model is configured)
    _ocrEnabled = prefs.getBool(_ocrEnabledKey) ?? false;
    if (_ocrModelProvider == null || _ocrModelId == null) {
      _ocrEnabled = false;
    }
    // load summary model
    final summarySel = prefs.getString(_summaryModelKey);
    if (summarySel != null && summarySel.contains('::')) {
      final parts = summarySel.split('::');
      if (parts.length >= 2) {
        _summaryModelProvider = parts[0];
        _summaryModelId = parts.sublist(1).join('::');
      }
    }
    // load summary prompt
    final summaryp = prefs.getString(_summaryPromptKey);
    _summaryPrompt = (summaryp == null || summaryp.trim().isEmpty)
        ? defaultSummaryPrompt
        : summaryp;
    // load chat suggestion model
    final suggestionSel = prefs.getString(_suggestionModelKey);
    if (suggestionSel != null && suggestionSel.contains('::')) {
      final parts = suggestionSel.split('::');
      if (parts.length >= 2) {
        _suggestionModelProvider = parts[0];
        _suggestionModelId = parts.sublist(1).join('::');
      }
    }
    _suggestionGenerationEnabled =
        prefs.getBool(_suggestionGenerationEnabledKey) ?? suggestionSel != null;
    // load chat suggestion prompt
    final suggestionp = prefs.getString(_suggestionPromptKey);
    _suggestionPrompt = (suggestionp == null || suggestionp.trim().isEmpty)
        ? defaultSuggestionPrompt
        : suggestionp;
    _insertSuggestionOnTapOnly =
        prefs.getBool(_suggestionInsertOnTapOnlyKey) ?? false;
    // load compress model
    final compressSel = prefs.getString(_compressModelKey);
    if (compressSel != null && compressSel.contains('::')) {
      final parts = compressSel.split('::');
      if (parts.length >= 2) {
        _compressModelProvider = parts[0];
        _compressModelId = parts.sublist(1).join('::');
      }
    }
    // load compress prompt
    final compressp = prefs.getString(_compressPromptKey);
    _compressPrompt = (compressp == null || compressp.trim().isEmpty)
        ? defaultCompressPrompt
        : compressp;
    final compressModeName = prefs.getString(_compressLimitModeKey);
    final nativeCompression = prefs.getString(_nativeCompressionKey);
    if (nativeCompression != null) {
      _nativeCompression = NativeCompressionPreferences.fromJson(
        Map<String, dynamic>.from(jsonDecode(nativeCompression) as Map),
      );
    }
    _compressLimitMode = CompressContextLimitMode.values.firstWhere(
      (mode) => mode.name == compressModeName,
      orElse: () => CompressContextLimitMode.keepRecent,
    );
    _compressKeepUserMessages = prefs.getInt(_compressKeepUserMessagesKey);
    _compressNewConversation =
        prefs.getBool(_compressNewConversationKey) ?? false;
    _compressMaxChars =
        prefs.getInt(_compressMaxCharsKey) ??
        CompressContextOptions.defaultMaxChars;
    final compressionDefaults = prefs.getString(_compressionDefaultsKey);
    if (compressionDefaults != null) {
      _compressionDefaults = CompressionConfig.fromJson({
        ...Map<String, dynamic>.from(jsonDecode(compressionDefaults) as Map),
        'mode': prefs.getString(_compressionModeKey) ?? 'notify',
      });
    } else {
      _compressionDefaults = CompressionConfig(
        mode: AutoCompressionMode.values.byName(
          prefs.getString(_compressionModeKey) ?? 'notify',
        ),
        templateId: _compressPrompt == defaultCompressPrompt
            ? 'general'
            : 'original',
        keepRecentUserTurns: _compressKeepUserMessages ?? 6,
        providerId: _compressModelProvider,
        modelId: _compressModelId,
      );
      await prefs.setString(
        _compressionDefaultsKey,
        jsonEncode(_compressionDefaults.toJson(includeMode: false)),
      );
    }
    // learning mode
    _learningModeEnabled = prefs.getBool(_learningModeEnabledKey) ?? false;
    final lmp = prefs.getString(_learningModePromptKey);
    _learningModePrompt = (lmp == null || lmp.trim().isEmpty)
        ? defaultLearningModePrompt
        : lmp;
    _reasoningChoiceByModel = _decodeReasoningChoiceByModel(
      prefs.getString(_reasoningChoiceByModelKey),
    );
    _titleGenerationThinkingEnabled =
        prefs.getBool(_titleGenerationThinkingEnabledKey) ?? false;
    _summaryGenerationThinkingEnabled =
        prefs.getBool(_summaryGenerationThinkingEnabledKey) ?? false;
    _suggestionGenerationThinkingEnabled =
        prefs.getBool(_suggestionGenerationThinkingEnabledKey) ?? false;
    _compressGenerationThinkingEnabled =
        prefs.getBool(_compressGenerationThinkingEnabledKey) ?? false;
    _translateGenerationThinkingEnabled =
        prefs.getBool(_translateGenerationThinkingEnabledKey) ?? false;
    _ocrGenerationThinkingEnabled =
        prefs.getBool(_ocrGenerationThinkingEnabledKey) ?? false;

    // memory system v1 (§4.2)
    final memorySel = prefs.getString(_memoryModelKey);
    if (memorySel != null && memorySel.contains('::')) {
      final parts = memorySel.split('::');
      if (parts.length >= 2) {
        _memoryModelProvider = parts[0];
        _memoryModelId = parts.sublist(1).join('::');
      }
    }
    _memoryModelThinkingEnabled =
        prefs.getBool(_memoryModelThinkingEnabledKey) ?? false;
    final memoryLang = prefs.getString(_memoryPromptLangKey);
    _memoryPromptLang = (memoryLang == 'zh' || memoryLang == 'en')
        ? memoryLang!
        : 'auto';
    _memoryTraceEnabled = prefs.getBool(_memoryTraceEnabledKey) ?? true;
    MemoryTraceRecorder.instance.setEnabled(_memoryTraceEnabled);
    _legacyMemoryMode = prefs.getBool(_legacyMemoryModeKey) ?? false;
    _legacyMemoryPromptZh = _nonEmptyOr(
      prefs.getString(_legacyMemoryPromptZhKey),
      MemoryPrompts.legacyRulesZh,
    );
    _legacyMemoryPromptEn = _nonEmptyOr(
      prefs.getString(_legacyMemoryPromptEnKey),
      MemoryPrompts.legacyRulesEn,
    );
    _memoryRulesPromptZh = _nonEmptyOr(
      prefs.getString(_memoryRulesPromptZhKey),
      MemoryPrompts.rulesZh,
    );
    _memoryRulesPromptEn = _nonEmptyOr(
      prefs.getString(_memoryRulesPromptEnKey),
      MemoryPrompts.rulesEn,
    );
    _memoryGatePromptZh = _nonEmptyOr(
      prefs.getString(_memoryGatePromptZhKey),
      MemoryPrompts.gateZh,
    );
    _memoryGatePromptEn = _nonEmptyOr(
      prefs.getString(_memoryGatePromptEnKey),
      MemoryPrompts.gateEn,
    );
    _memoryExtractPromptZh = _nonEmptyOr(
      prefs.getString(_memoryExtractPromptZhKey),
      MemoryPrompts.extractZh,
    );
    _memoryExtractPromptEn = _nonEmptyOr(
      prefs.getString(_memoryExtractPromptEnKey),
      MemoryPrompts.extractEn,
    );
    _memorySmartAddPromptZh = _nonEmptyOr(
      prefs.getString(_memorySmartAddPromptZhKey),
      MemoryPrompts.smartAddZh,
    );
    _memorySmartAddPromptEn = _nonEmptyOr(
      prefs.getString(_memorySmartAddPromptEnKey),
      MemoryPrompts.smartAddEn,
    );
    _memorySmartAddBatchPromptZh = _nonEmptyOr(
      prefs.getString(_memorySmartAddBatchPromptZhKey),
      MemoryPrompts.smartAddBatchZh,
    );
    _memorySmartAddBatchPromptEn = _nonEmptyOr(
      prefs.getString(_memorySmartAddBatchPromptEnKey),
      MemoryPrompts.smartAddBatchEn,
    );
    _memoryProfileDistillPromptZh = _nonEmptyOr(
      prefs.getString(_memoryProfileDistillPromptZhKey),
      MemoryPrompts.profileDistillZh,
    );
    _memoryProfileDistillPromptEn = _nonEmptyOr(
      prefs.getString(_memoryProfileDistillPromptEnKey),
      MemoryPrompts.profileDistillEn,
    );
    _memoryMigratePromptZh = _nonEmptyOr(
      prefs.getString(_memoryMigratePromptZhKey),
      MemoryPrompts.migrateZh,
    );
    _memoryMigratePromptEn = _nonEmptyOr(
      prefs.getString(_memoryMigratePromptEnKey),
      MemoryPrompts.migrateEn,
    );
    _memoryMigrationBatchSize =
        (prefs.getInt(_memoryMigrationBatchSizeKey) ??
                defaultMemoryMigrationBatchSize)
            .clamp(minMemoryMigrationBatchSize, maxMemoryMigrationBatchSize);
    _memoryInjectionMaxItems =
        (prefs.getInt(_memoryInjectionMaxItemsKey) ??
                defaultMemoryInjectionMaxItems)
            .clamp(minMemoryInjectionMaxItems, maxMemoryInjectionMaxItems);

    // display settings
    _desktopFullWidthChat =
        prefs.getBool(_displayDesktopFullWidthChatKey) ?? false;
    _showUserAvatar = prefs.getBool(_displayShowUserAvatarKey) ?? true;
    _showModelIcon = prefs.getBool(_displayShowModelIconKey) ?? true;
    _showModelNameTimestamp =
        prefs.getBool(_displayShowModelNameTimestampKey) ?? true;
    _showTokenStats = prefs.getBool(_displayShowTokenStatsKey) ?? true;
    _showTotalTokens = prefs.getBool(_displayShowTotalTokensKey) ?? false;
    _showConversationTokens =
        prefs.getBool(_showConversationTokensKey) ?? false;
    _showConversationCost = prefs.getBool(_showConversationCostKey) ?? false;
    _useEnglishTokenFooter = prefs.getBool(_useEnglishTokenFooterKey) ?? false;
    _tokenFooterPlacement =
        prefs.getString(_tokenFooterPlacementKey) ==
            TokenFooterPlacement.below.name
        ? TokenFooterPlacement.below
        : TokenFooterPlacement.corner;
    final savedItems = prefs.getStringList(_tokenFooterItemsKey);
    final items = TokenFooterItem.values.where(
      (item) => savedItems?.contains(item.name) == true,
    );
    _tokenFooterItems = items.isEmpty
        ? const {TokenFooterItem.total}
        : Set.unmodifiable(items);
    final usageCurrency = prefs.getString(_usageCurrencyKey);
    _usageCurrency = UsageCurrency(
      display: UsageCurrency.supported.contains(usageCurrency)
          ? usageCurrency!
          : 'USD',
      cnyPerUsd: prefs.getDouble(_usageCnyPerUsdKey),
    );
    UsageRecorder.instance.currency = _usageCurrency;
    _showUserNameTimestamp =
        prefs.getBool(_displayShowUserNameTimestampKey) ?? true;
    // new split settings: default to the legacy combined setting value for backward compat
    final legacyUserNameTs = _showUserNameTimestamp;
    _showUserName = prefs.getBool(_displayShowUserNameKey) ?? legacyUserNameTs;
    _showUserTimestamp =
        prefs.getBool(_displayShowUserTimestampKey) ?? legacyUserNameTs;
    final legacyModelNameTs = _showModelNameTimestamp;
    _showModelName =
        prefs.getBool(_displayShowModelNameKey) ?? legacyModelNameTs;
    _showModelTimestamp =
        prefs.getBool(_displayShowModelTimestampKey) ?? legacyModelNameTs;
    _showUserMessageActions =
        prefs.getBool(_displayShowUserMessageActionsKey) ?? true;
    _showThinkingCards = prefs.getBool(_displayShowThinkingCardsKey) ?? true;
    _showThinkingTranslation =
        prefs.getBool(_showThinkingTranslationKey) ?? false;
    _showToolCards = prefs.getBool(_displayShowToolCardsKey) ?? true;
    _inlineChatImages = prefs.getBool(_inlineChatImagesKey) ?? false;
    _showChatImageInfo = prefs.getBool(_showChatImageInfoKey) ?? true;
    _showChatImageLink = prefs.getBool(_showChatImageLinkKey) ?? true;
    _showProducedFiles = prefs.getBool(_displayShowProducedFilesKey) ?? true;
    _showReasoningLevelBadge =
        prefs.getBool(_displayShowReasoningLevelBadgeKey) ?? false;
    _mobileModelSelectorTwoLine =
        prefs.getBool(_mobileModelSelectorTwoLineKey) ?? false;
    _mobileModelSelectorRightRail =
        prefs.getBool(_mobileModelSelectorRightRailKey) ?? false;
    _mobileModelSelectorAutoExpand =
        prefs.getBool(_mobileModelSelectorAutoExpandKey) ?? false;
    _iosNativeSelectionMenuEnabled =
        localPreferences.getBool(_iosNativeSelectionMenuEnabledKey) ?? true;
    _autoCollapseThinking =
        prefs.getBool(_displayAutoCollapseThinkingKey) ?? true;
    _collapseThinkingSteps =
        prefs.getBool(_displayCollapseThinkingStepsKey) ?? false;
    _showToolResultSummary =
        prefs.getBool(_displayShowToolResultSummaryKey) ?? false;
    _hideToolResultImages =
        prefs.getBool(_displayHideToolResultImagesKey) ?? false;
    _showBrowserPageCards =
        prefs.getBool(_displayShowBrowserPageCardsKey) ?? true;
    _regenerateDeleteTrailingMessages =
        prefs.getBool(_displayRegenerateDeleteTrailingMessagesKey) ?? false;
    _showRegenerateConfirmDialog =
        prefs.getBool(_displayShowRegenerateConfirmDialogKey) ?? true;
    _forkKeepMessageVersions =
        prefs.getBool(_chatForkKeepMessageVersionsKey) ?? false;
    _keepThinkingAndToolCardsWhenEditingAssistant =
        prefs.getBool(_chatEditAssistantKeepThinkingToolCardsKey) ?? false;
    _showMessageNavButtons = prefs.getBool(_displayShowMessageNavKey) ?? true;
    _mobileMessageNavButtonsMode = _parseMobileMessageNavButtonsMode(
      prefs.getString(_displayMobileMessageNavButtonsModeKey),
      legacyEnabled: _showMessageNavButtons,
    );
    _desktopMessageNavButtonsMode = _parseDesktopMessageNavButtonsMode(
      prefs.getString(_displayDesktopMessageNavButtonsModeKey),
      legacyEnabled: _showMessageNavButtons,
    );
    _useNewAssistantAvatarUx =
        prefs.getBool(_displayUseNewAssistantAvatarUxKey) ?? false;
    _showProviderInModelCapsule =
        prefs.getBool(_displayShowProviderInModelCapsuleKey) ?? true;
    _showProviderInChatMessage =
        prefs.getBool(_displayShowProviderInChatMessageKey) ?? false;
    _hapticsOnGenerate = prefs.getBool(_displayHapticsOnGenerateKey) ?? false;
    _hapticsOnDrawer = prefs.getBool(_displayHapticsOnDrawerKey) ?? true;
    _hapticsGlobalEnabled =
        prefs.getBool(_displayHapticsGlobalEnabledKey) ?? true;
    _hapticsIosSwitch = prefs.getBool(_displayHapticsIosSwitchKey) ?? true;
    _hapticsOnListItemTap =
        prefs.getBool(_displayHapticsOnListItemTapKey) ?? true;
    _hapticsOnCardTap = prefs.getBool(_displayHapticsOnCardTapKey) ?? true;
    // Apply global haptics to service layer
    Haptics.setEnabled(_hapticsGlobalEnabled);
    _keepScreenOnDuringGeneration =
        prefs.getBool(_displayKeepScreenOnDuringGenerationKey) ?? false;
    ScreenWakelock.setEnabled(_keepScreenOnDuringGeneration);
    _autoCheckAppUpdates = prefs.getBool(_autoCheckAppUpdatesKey) ?? true;
    _keepSidebarOpenOnAssistantTap =
        prefs.getBool(_displayKeepSidebarOpenOnAssistantTapKey) ?? false;
    _mobileSidebarLayout = SidebarLayout.fromPreferences(
      prefs.getString(BusinessKeyRegistry.mobileSidebarStyleKey),
      prefs.getStringList(BusinessKeyRegistry.mobileSidebarBlockOrderKey),
    );
    _centerMobileSidebarSearch =
        prefs.getBool(BusinessKeyRegistry.mobileSidebarCenterSearchKey) ??
        false;
    _mobileSidebarEntries = decodeSidebarEntries(
      prefs.getString(BusinessKeyRegistry.mobileSidebarEntriesKey),
      defaultMobileSidebarEntries,
    );
    _mediaEntrySeen =
        prefs.getBool(BusinessKeyRegistry.mediaEntrySeenKey) ?? false;
    _desktopRailEntries = decodeSidebarEntries(
      prefs.getString(BusinessKeyRegistry.desktopRailEntriesKey),
      defaultDesktopSidebarEntries,
    );
    _showSidebarCustomizeInMore =
        prefs.getBool(BusinessKeyRegistry.mobileSidebarShowCustomizeKey) ??
        true;
    _hideSidebarSingleAssistant =
        prefs.getBool(
          BusinessKeyRegistry.mobileSidebarHideSingleAssistantKey,
        ) ??
        false;
    _keepSidebarOpenOnTopicTap =
        prefs.getBool(_displayKeepSidebarOpenOnTopicTapKey) ?? false;
    _keepAssistantListExpandedOnSidebarClose =
        prefs.getBool(_displayKeepAssistantListExpandedOnSidebarCloseKey) ??
        false;
    _requestLogEnabled = prefs.getBool(_requestLogEnabledKey) ?? true;
    await RequestLogger.setEnabled(_requestLogEnabled);
    _contextLogEnabled = prefs.getBool(_contextLogEnabledKey) ?? true;
    await ContextLogger.setEnabled(_contextLogEnabled);
    _flutterLogEnabled =
        localPreferences.getBool(_flutterLogEnabledKey) ?? false;
    await FlutterLogger.setEnabled(_flutterLogEnabled);
    _logSaveOutput = prefs.getBool(_logSaveOutputKey) ?? false;
    RequestLogger.saveOutput = _logSaveOutput;
    _logElideLargePayloads = prefs.getBool(_logElideLargePayloadsKey) ?? true;
    RequestLogger.elideLargePayloads = _logElideLargePayloads;
    _logAutoDeleteDays = prefs.getInt(_logAutoDeleteDaysKey) ?? 0;
    _attachmentRetentionDays = AttachmentRetention.days(
      prefs.getInt(AttachmentRetention.preferenceKey),
    );
    _logMaxSizeMB = prefs.getInt(_logMaxSizeMBKey) ?? 50;
    _appLaunchCount = prefs.getInt(_appLaunchCountKey) ?? 0;
    // Run log cleanup based on current settings
    RequestLogger.cleanupLogs(
      autoDeleteDays: _logAutoDeleteDays,
      maxSizeMB: _logMaxSizeMB,
    );
    _newChatOnLaunch = prefs.getBool(_displayNewChatOnLaunchKey) ?? true;
    _newChatOnAssistantSwitch =
        prefs.getBool(_displayNewChatOnAssistantSwitchKey) ?? false;
    _newChatAfterDelete = prefs.getBool(_displayNewChatAfterDeleteKey) ?? false;
    // Enter to send on mobile: iOS defaults to true, Android defaults to false
    final enterToSendPref = prefs.getBool(_displayEnterToSendOnMobileKey);
    if (enterToSendPref == null) {
      _enterToSendOnMobile = Platform.isIOS;
      await prefs.setBool(_displayEnterToSendOnMobileKey, _enterToSendOnMobile);
    } else {
      _enterToSendOnMobile = enterToSendPref;
    }
    _longPasteAsFile = prefs.getBool(_displayLongPasteAsFileKey) ?? true;
    final limitMiB = prefs.get(_textAttachmentLimitMiBKey);
    _textAttachmentLimitMiB =
        limitMiB is int && TextAttachmentLimit.isValidMiB(limitMiB)
        ? limitMiB
        : TextAttachmentLimit.defaultMiB;
    _longPasteAsFileThreshold =
        (prefs.getInt(_displayLongPasteAsFileThresholdKey) ??
                defaultLongPasteAsFileThreshold)
            .clamp(minLongPasteAsFileThreshold, maxLongPasteAsFileThreshold);
    // Desktop send shortcut: Enter (default) or Ctrl/Cmd+Enter
    final sendShortcutStr = prefs.getString(_desktopSendShortcutKey);
    switch (sendShortcutStr) {
      case 'ctrlEnter':
        _desktopSendShortcut = DesktopSendShortcut.ctrlEnter;
        break;
      case 'enter':
      default:
        _desktopSendShortcut = DesktopSendShortcut.enter;
    }
    _chatFontScale =
        (localPreferences.getDouble(_displayChatFontScaleKey) ?? 1.0).clamp(
          0.5,
          1.5,
        );
    _codeFontSize = localPreferences
        .getDouble(BusinessKeyRegistry.codeFontSizeKey)
        ?.clamp(minCodeFontSize, maxCodeFontSize);
    _autoScrollEnabled = prefs.getBool(_displayAutoScrollEnabledKey) ?? true;
    _chatBackgroundMaskStrength =
        prefs.getDouble(_displayChatBackgroundMaskStrengthKey) ?? 1.0;
    _chatInputBackgroundOpacityLight =
        (prefs.getDouble(_displayChatInputBackgroundOpacityLightKey) ??
                defaultChatInputBackgroundOpacityLight)
            .clamp(0.0, 1.0);
    _chatInputBackgroundOpacityDark =
        (prefs.getDouble(_displayChatInputBackgroundOpacityDarkKey) ??
                defaultChatInputBackgroundOpacityDark)
            .clamp(0.0, 1.0);
    final pureBgPref = prefs.getBool(_displayUsePureBackgroundKey);
    if (pureBgPref == null) {
      final isDesktop =
          Platform.isMacOS || Platform.isWindows || Platform.isLinux;
      _usePureBackground = isDesktop;
      await prefs.setBool(_displayUsePureBackgroundKey, _usePureBackground);
    } else {
      _usePureBackground = pureBgPref;
    }
    _useLayeredSurfaces = prefs.getBool(_displayUseLayeredSurfacesKey) ?? false;
    _useLayeredSheetTiles =
        prefs.getBool(_displayUseLayeredSheetTilesKey) ?? false;
    _showAssistantBodyBubble =
        prefs.getBool(_displayShowAssistantBodyBubbleKey) ?? true;
    _assistantBubbleFitContent =
        prefs.getBool(_displayAssistantBubbleFitContentKey) ?? false;
    _assistantBubbleSplitParagraphs =
        prefs.getBool(_displayAssistantBubbleSplitParagraphsKey) ?? false;
    // display: markdown/math rendering
    _enableDollarLatex = prefs.getBool(_displayEnableDollarLatexKey) ?? true;
    _enableMathRendering =
        prefs.getBool(_displayEnableMathRenderingKey) ?? true;
    if (prefs.get(_chatMathFontKey) == ChatMathFont.stixTwo.name) {
      await _setChatMathFont(ChatMathFont.stixTwo, persist: false);
    }
    _useLegacyInlineCodeStyle =
        prefs.getBool(_displayUseLegacyInlineCodeStyleKey) ?? false;
    _useLegacyCodeBlockStyle =
        prefs.getBool(_displayUseLegacyCodeBlockStyleKey) ?? true;
    _useLegacyDetailsBlockStyle =
        prefs.getBool(_displayUseLegacyDetailsBlockStyleKey) ?? false;
    _enableUserMarkdown = prefs.getBool(_displayEnableUserMarkdownKey) ?? true;
    _enableReasoningMarkdown =
        prefs.getBool(_displayEnableReasoningMarkdownKey) ?? true;
    _showGenUiHeader = prefs.getBool(_displayShowGenUiHeaderKey) ?? true;
    _enableAssistantMarkdown =
        prefs.getBool(_displayEnableAssistantMarkdownKey) ?? true;
    _showChatListDate = prefs.getBool(_displayShowChatListDateKey) ?? false;
    _imageCropperEnabled = prefs.getBool(_imageCropperEnabledKey) ?? false;
    _imageUploadQuality = switch (prefs.getString(_imageUploadQualityKey)) {
      'original' => ImageUploadQuality.original,
      'high' => ImageUploadQuality.high,
      'saver' => ImageUploadQuality.saver,
      'custom' => ImageUploadQuality.custom,
      _ => ImageUploadQuality.balanced,
    };
    _imageCompressCustomQuality =
        (prefs.getInt(_imageCompressCustomQualityKey) ?? 85).clamp(10, 100);
    _imageCompressTransparentEnabled =
        prefs.getBool(_imageCompressTransparentEnabledKey) ?? false;
    _sendMarkdownImageLinksAsImages =
        prefs.getBool(_sendMarkdownImageLinksAsImagesKey) ?? false;
    _mobileCodeBlockWrap =
        prefs.getBool(_displayMobileCodeBlockWrapKey) ?? false;
    _autoCollapseCodeBlock =
        prefs.getBool(_displayAutoCollapseCodeBlockKey) ?? false;
    _autoCollapseCodeBlockLines =
        (prefs.getInt(_displayAutoCollapseCodeBlockLinesKey) ?? 2).clamp(
          1,
          999,
        );
    _collapseLongUserMessages =
        prefs.getBool(_displayCollapseLongUserMessagesKey) ?? false;
    _collapseLongUserMessageChars =
        (prefs.getInt(_displayCollapseLongUserMessageCharsKey) ??
                defaultCollapseLongUserMessageChars)
            .clamp(
              minCollapseLongUserMessageChars,
              maxCollapseLongUserMessageChars,
            );
    _desktopAutoSwitchTopics =
        prefs.getBool(_displayDesktopAutoSwitchTopicsKey) ?? false;
    _macosDockIconFollowsAppearance =
        localPreferences.getBool(
          BusinessKeyRegistry.macosDockIconFollowsAppearanceKey,
        ) ??
        false;
    _linuxHideTitleBar =
        LinuxWindowService.isSupported &&
        (localPreferences.getBool(LinuxWindowService.hideTitleBarKey) ?? false);
    _desktopShowWindowPinButton =
        localPreferences.getBool(
          BusinessKeyRegistry.desktopShowWindowPinButtonKey,
        ) ??
        false;

    _desktopAutostartHidden = await DesktopStartupService.readHidden();

    // Desktop: tray settings (default enabled on desktop platforms)
    final trayPref = prefs.getBool(_displayDesktopShowTrayKey);
    if (trayPref == null) {
      final isDesktop =
          Platform.isMacOS || Platform.isWindows || Platform.isLinux;
      _desktopShowTray = isDesktop;
      await prefs.setBool(_displayDesktopShowTrayKey, _desktopShowTray);
    } else {
      _desktopShowTray = trayPref;
    }
    final minimizeTrayPref = prefs.getBool(
      _displayDesktopMinimizeToTrayOnCloseKey,
    );
    if (minimizeTrayPref == null) {
      _desktopMinimizeToTrayOnClose = _desktopShowTray;
      await prefs.setBool(
        _displayDesktopMinimizeToTrayOnCloseKey,
        _desktopMinimizeToTrayOnClose,
      );
    } else {
      // Enforce invariant: cannot minimize to tray if tray is hidden.
      _desktopMinimizeToTrayOnClose = minimizeTrayPref && _desktopShowTray;
      if (minimizeTrayPref && !_desktopShowTray) {
        await prefs.setBool(
          _displayDesktopMinimizeToTrayOnCloseKey,
          _desktopMinimizeToTrayOnClose,
        );
      }
    }
    // desktop: topic panel placement + right sidebar open state
    final topicPos = prefs.getString(_desktopTopicPositionKey);
    switch (topicPos) {
      case 'right':
        _desktopTopicPosition = DesktopTopicPosition.right;
        break;
      case 'left':
      default:
        _desktopTopicPosition = DesktopTopicPosition.left;
    }
    // Chat message background style (default | frosted | solid)
    final bgStyleStr =
        prefs.getString(_displayChatMessageBackgroundStyleKey) ?? 'default';
    switch (bgStyleStr) {
      case 'frosted':
        _chatMessageBackgroundStyle = ChatMessageBackgroundStyle.frosted;
        break;
      case 'solid':
        _chatMessageBackgroundStyle = ChatMessageBackgroundStyle.solid;
        break;
      default:
        _chatMessageBackgroundStyle = ChatMessageBackgroundStyle.defaultStyle;
    }
    final bubbleOverridesRaw = prefs.getString(_chatBubbleStyleOverridesKey);
    if (bubbleOverridesRaw != null && bubbleOverridesRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(bubbleOverridesRaw);
        if (decoded is Map<String, dynamic>) {
          _chatBubbleStyleOverrides = ChatBubbleStyleOverrides.fromJson(
            decoded,
          );
        } else if (decoded is Map) {
          _chatBubbleStyleOverrides = ChatBubbleStyleOverrides.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {
        _chatBubbleStyleOverrides = const ChatBubbleStyleOverrides();
      }
    }
    final userBubbleOverridesRaw = prefs.getString(
      _userChatBubbleStyleOverridesKey,
    );
    if (userBubbleOverridesRaw != null && userBubbleOverridesRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(userBubbleOverridesRaw);
        if (decoded is Map<String, dynamic>) {
          _userChatBubbleStyleOverrides = ChatBubbleStyleOverrides.fromJson(
            decoded,
          );
        } else if (decoded is Map) {
          _userChatBubbleStyleOverrides = ChatBubbleStyleOverrides.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {
        // Keep null so a corrupt user key still follows assistant.
      }
    }
    final thinkingToolCardStyleRaw = prefs.getString(_thinkingToolCardStyleKey);
    _thinkingToolCardStyle = null;
    if (thinkingToolCardStyleRaw != null) {
      try {
        if (jsonDecode(thinkingToolCardStyleRaw) case {
          'enabled': final bool enabled,
          'overrides': final Map<String, dynamic> overrides,
        }) {
          _thinkingToolCardStyle = (
            enabled: enabled,
            overrides: ChatBubbleStyleOverrides.fromJson(overrides),
          );
        }
      } on FormatException {
        // Malformed data follows the assistant style.
      }
    }
    _toolSchemaOverrides = _decodeToolSchemaOverrides(
      prefs.getString(_toolSchemaOverridesKey),
    );
    _mobileAssistantEditTabOrder = List.unmodifiable(
      prefs.getStringList(_mobileAssistantEditTabOrderKey) ?? const <String>[],
    );
    _hiddenMobileAssistantEditTabs = Set.unmodifiable(
      prefs.getStringList(_mobileAssistantEditTabHiddenKey) ?? const <String>[],
    );
    _mobileAssistantDetailOutlineEnabled =
        prefs.getBool(_mobileAssistantDetailOutlineEnabledKey) ?? false;
    // desktop UI
    _desktopSidebarWidth = prefs.getDouble(_desktopSidebarWidthKey) ?? 300;
    _desktopSidebarOpen = prefs.getBool(_desktopSidebarOpenKey) ?? true;
    // Load app locale; default to follow system on first launch
    final storedAppLocale = prefs.get(_appLocaleKey);
    _appLocaleTag = _readAppLocaleTag(prefs);
    if (storedAppLocale != _appLocaleTag) {
      await prefs.setString(_appLocaleKey, 'system');
    }

    final backgroundJson = prefs.getString(_mobileBackgroundKey);
    if (backgroundJson != null) {
      try {
        _mobileBackground = MobileBackgroundSettings.fromJson(
          jsonDecode(backgroundJson) as Map<String, dynamic>,
        );
      } catch (_) {
        _mobileBackground = const MobileBackgroundSettings();
      }
    }

    // load search settings
    final searchServicesStr = prefs.getString(_searchServicesKey);
    if (searchServicesStr != null && searchServicesStr.isNotEmpty) {
      try {
        final services = <SearchServiceOptions>[];
        final avatars = <String, AvatarConfig>{};
        for (final entry in jsonDecode(searchServicesStr) as List) {
          final json = entry as Map<String, dynamic>;
          final service = SearchServiceOptions.fromJson(json);
          services.add(service);
          final avatar = AvatarConfig.fromJson(json['avatar']);
          if (avatar != null) avatars[service.id] = avatar;
        }
        if (services.isNotEmpty) {
          _searchServices = services;
          _searchServiceAvatars.addAll(avatars);
        }
      } catch (_) {}
    }
    final searchCommonStr = prefs.getString(_searchCommonKey);
    if (searchCommonStr != null && searchCommonStr.isNotEmpty) {
      try {
        _searchCommonOptions = SearchCommonOptions.fromJson(
          jsonDecode(searchCommonStr) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    _searchServiceSelected = prefs.getInt(_searchSelectedKey) ?? 0;
    _searchEnabled = prefs.getBool(_searchEnabledKey) ?? false;
    _searchAutoTestOnLaunch =
        prefs.getBool(_searchAutoTestOnLaunchKey) ?? false;
    _webFetchMode = prefs.getString(_webFetchModeKey) ?? WebFetchMode.follow;

    // load global proxy
    _globalProxyEnabled = prefs.getBool(_globalProxyEnabledKey) ?? false;
    _globalProxyType = prefs.getString(_globalProxyTypeKey) ?? 'http';
    _globalProxyHost = prefs.getString(_globalProxyHostKey) ?? '';
    _globalProxyPort = prefs.getString(_globalProxyPortKey) ?? '8080';
    _globalProxyUsername = prefs.getString(_globalProxyUsernameKey) ?? '';
    _globalProxyPassword = prefs.getString(_globalProxyPasswordKey) ?? '';
    final bypass = prefs.getString(_globalProxyBypassKey);
    if (bypass == null) {
      _globalProxyBypass = _defaultGlobalProxyBypassRules;
      await prefs.setString(_globalProxyBypassKey, _globalProxyBypass);
    } else {
      _globalProxyBypass = bypass;
    }

    _autoRetry = const AutoRetryOptions.defaults();
    final autoRetryStr = prefs.getString(_autoRetryOptionsKey);
    if (autoRetryStr != null && autoRetryStr.isNotEmpty) {
      try {
        _autoRetry = AutoRetryOptions.fromJson(
          jsonDecode(autoRetryStr) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    AutoRetryConfig.current = _autoRetry;

    try {
      final raw = prefs.getString(_clientCertificatesKey) ?? '';
      _clientCertificates = raw.isEmpty
          ? const <ClientCertificate>[]
          : List.unmodifiable(
              (jsonDecode(raw) as List).map(
                (row) => ClientCertificate.fromJson(
                  (row as Map).cast<String, dynamic>(),
                ),
              ),
            );
    } catch (_) {
      _clientCertificates = const <ClientCertificate>[];
    }
    ClientCertificates.replaceAll(_clientCertificates);

    // load network TTS services
    String? migratedTtsServices;
    try {
      final ttsStr = prefs.getString(_ttsServicesKey) ?? '';
      if (ttsStr.isNotEmpty) {
        final rows = (jsonDecode(ttsStr) as List).cast<Map<String, dynamic>>();
        var changed = false;
        _ttsServices = rows.map((row) {
          final service = TtsServiceOptions.fromJson(row);
          if (row['id']?.toString() != service.id) {
            row['id'] = service.id;
            changed = true;
          }
          if (service is GeminiTtsOptions &&
              row['model'] is String &&
              row['model'] != service.model) {
            row['model'] = service.model;
            changed = true;
          }
          return service;
        }).toList();
        // Patch the stored rows so custom fields and other services survive.
        if (changed) migratedTtsServices = jsonEncode(rows);
      } else {
        _ttsServices = const <TtsServiceOptions>[];
      }
    } catch (_) {
      _ttsServices = const <TtsServiceOptions>[];
    }
    if (migratedTtsServices != null) {
      await prefs.setString(_ttsServicesKey, migratedTtsServices);
    }
    final storedTtsId = prefs.getString(_ttsSelectedServiceIdKey);
    if (storedTtsId != null) {
      _selectedTtsServiceId =
          _ttsServices.any((service) => service.id == storedTtsId)
          ? storedTtsId
          : (_ttsServices.isEmpty ? null : _ttsServices.first.id);
    } else {
      final legacyIndex = prefs.getInt(_ttsSelectedKey) ?? -1;
      _selectedTtsServiceId =
          legacyIndex >= 0 && legacyIndex < _ttsServices.length
          ? _ttsServices[legacyIndex].id
          : null;
    }
    await _persistSelectedTtsServiceId(prefs);
    await prefs.remove(_ttsSelectedKey);
    _ttsAutoPlayAssistantReplies =
        prefs.getBool(_ttsAutoPlayAssistantRepliesKey) ?? false;
    _ttsTextSelectionMode = TtsTextSelectionModeStorage.fromStorageValue(
      prefs.getString(_ttsTextSelectionModeKey),
    );
    // ASR has no implicit system default: users explicitly add a provider.
    final decodedAsrServices = <AsrServiceOptions>[];
    try {
      final raw = prefs.getString(_asrServicesKey) ?? '';
      if (raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        for (final value in list) {
          try {
            decodedAsrServices.add(
              AsrServiceOptions.fromJson(
                Map<String, dynamic>.from(value as Map),
              ),
            );
          } catch (_) {
            // Preserve other valid services when one legacy row is malformed.
          }
        }
      }
    } catch (_) {}
    _asrServices = List<AsrServiceOptions>.unmodifiable(decodedAsrServices);
    final storedAsrId = prefs.getString(_asrSelectedServiceIdKey);
    _selectedAsrServiceId =
        decodedAsrServices.any((service) => service.id == storedAsrId)
        ? storedAsrId
        : (decodedAsrServices.isEmpty ? null : decodedAsrServices.first.id);
    if (_selectedAsrServiceId != storedAsrId) {
      if (_selectedAsrServiceId == null) {
        await prefs.remove(_asrSelectedServiceIdKey);
      } else {
        await prefs.setString(_asrSelectedServiceIdKey, _selectedAsrServiceId!);
      }
    }
    _backupEncryptionEnabled =
        prefs.getBool(_backupEncryptionEnabledKey) ?? false;
    if (_providerConfigs.isEmpty) {
      // Seed a couple of sensible defaults on first launch, but do not recreate
      // providers implicitly during later reads (e.g., when switching chats).
      ensureProviderConfig('KelivoIN', defaultName: 'KelivoIN');
      ensureProviderConfig('SiliconFlow', defaultName: 'SiliconFlow');
      ensureProviderConfig('AIhubmix', defaultName: 'AIhubmix');
    }
    if (!_providerConfigs.containsKey('Sean AI')) {
      ensureProviderConfig('Sean AI');
      final seededConfigs = _providerConfigs.map(
        (key, config) => MapEntry(key, config.toJson()),
      );
      await prefs.setString(_providerConfigsKey, jsonEncode(seededConfigs));
    }

    final kelivo = _providerConfigs['KelivoIN'];
    final kelivoHost = Uri.tryParse(kelivo?.baseUrl ?? '')?.host.toLowerCase();
    if (kelivo != null &&
        (kelivoHost == 'pollinations.ai' ||
            (kelivoHost?.endsWith('.pollinations.ai') ?? false))) {
      // The retired service cannot be used anymore. Drop its saved credentials,
      // models and selections before installing the current built-in provider.
      await onProviderModelsRetired?.call('KelivoIN');
      await removeProviderConfig('KelivoIN');
      await setProviderConfig(
        'KelivoIN',
        ProviderConfig.defaultsFor(
          'KelivoIN',
        ).copyWith(enabled: kelivo.enabled),
      );
    }

    // kick off a one-time connectivity test for services (exclude local Bing)
    if (_searchAutoTestOnLaunch) {
      _initSearchConnectivityTests();
    }

    await _reloadLocalFontsIfAny();

    // Final cleanup pass for provider order + grouping state (best-effort).
    // Startup and reordering persisted some unused presets. Keep customized
    // providers and any that the user assigned to a group.
    var removedUnusedPreset = false;
    for (final key in const [
      'Replicate',
      'ModelScope',
      'BytePlus',
      'Tensdaq',
    ]) {
      final saved = _providerConfigs[key];
      if (saved == null || _providerGroupMap.containsKey(key)) continue;
      var preset = ProviderConfig.defaultsFor(key);
      if (key == 'Tensdaq') {
        // The old preset was enabled even with no key or models.
        preset = preset.copyWith(
          enabled: saved.enabled,
          baseUrl: 'https://tensdaq-api.x-aio.com/v1',
        );
      }
      if (const DeepCollectionEquality().equals(
        saved.toJson(),
        preset.toJson(),
      )) {
        _providerConfigs.remove(key);
        removedUnusedPreset = true;
      }
    }
    if (removedUnusedPreset) {
      await prefs.setString(_providerConfigsKey, jsonEncode(_providerConfigs));
    }
    if (_cleanupProviderOrderAndGrouping()) {
      try {
        await prefs.setStringList(_providersOrderKey, _providersOrder);
        await prefs.setString(
          _providerGroupMapKey,
          jsonEncode(_providerGroupMap),
        );
        await prefs.setString(
          _providerGroupCollapsedKey,
          jsonEncode(_providerGroupCollapsed),
        );
      } catch (_) {}
    }

    notifyListeners();
  }

  Future<void> setGlobalProxyEnabled(bool v) async {
    _globalProxyEnabled = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_globalProxyEnabledKey, _globalProxyEnabled);
  }

  Future<void> setGlobalProxyType(String v) async {
    _globalProxyType = v.trim().isEmpty ? 'http' : v.trim();
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_globalProxyTypeKey, _globalProxyType);
  }

  Future<void> setGlobalProxyHost(String v) async {
    _globalProxyHost = v.trim();
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_globalProxyHostKey, _globalProxyHost);
  }

  Future<void> setGlobalProxyPort(String v) async {
    _globalProxyPort = v.trim();
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_globalProxyPortKey, _globalProxyPort);
  }

  Future<void> setGlobalProxyUsername(String v) async {
    _globalProxyUsername = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_globalProxyUsernameKey, _globalProxyUsername);
  }

  Future<void> setGlobalProxyPassword(String v) async {
    _globalProxyPassword = v;
    notifyListeners();
    final prefs = _preferences;
    if (_globalProxyPassword.isEmpty) {
      await prefs.remove(_globalProxyPasswordKey);
    } else {
      await prefs.setString(_globalProxyPasswordKey, _globalProxyPassword);
    }
  }

  Future<void> setGlobalProxyBypass(String v) async {
    _globalProxyBypass = v.trim();
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_globalProxyBypassKey, _globalProxyBypass);
  }

  Future<void> setAutoRetryOptions(AutoRetryOptions v) async {
    _autoRetry = v;
    AutoRetryConfig.current = v;
    notifyListeners();
    await _preferences.setString(_autoRetryOptionsKey, jsonEncode(v.toJson()));
  }

  // Apply global proxy to Dart IO layer; provider-level proxies take precedence at call sites.
  String _lastProxySignature = '';

  /// Resolves app proxy rules first, then the process proxy environment.
  static Uri? proxyForUrl(Uri url, {Map<String, String>? environment}) {
    final configured = switch (HttpOverrides.current) {
      _ProxyHttpOverrides(
        :final host,
        :final port,
        :final username,
        :final password,
        :final bypassRules,
      ) =>
        ('http', host, port, username, password, bypassRules),
      _SocksProxyHttpOverrides(
        :final host,
        :final port,
        :final username,
        :final password,
        :final bypassRules,
      ) =>
        ('socks5', host, port, username, password, bypassRules),
      _ => null,
    };
    if (configured != null) {
      final (scheme, host, port, username, password, bypassRules) = configured;
      if (_shouldBypassProxy(url.host, bypassRules)) return null;
      return Uri(
        scheme: scheme,
        host: host,
        port: port,
        userInfo: username == null
            ? ''
            : '${Uri.encodeComponent(username)}:'
                  '${Uri.encodeComponent(password ?? '')}',
      );
    }

    final env = environment ?? Platform.environment;
    final key = '${url.scheme}_proxy';
    final endpoint =
        (env[key] ??
                env[key.toUpperCase()] ??
                env['all_proxy'] ??
                env['ALL_PROXY'])
            ?.trim();
    if (endpoint == null || endpoint.isEmpty) return null;
    final bypass = env['no_proxy'] ?? env['NO_PROXY'] ?? '';
    final route = HttpClient.findProxyFromEnvironment(
      url,
      environment: {key: endpoint, 'no_proxy': bypass},
    );
    if (route == 'DIRECT' ||
        bypass.split(',').any((rule) => rule.trim() == '*')) {
      return null;
    }
    // Use dart:io's port default when the environment specifies only an authority.
    return endpoint.contains('://')
        ? Uri.parse(endpoint)
        : Uri.parse('http://${route.substring('PROXY '.length)}');
  }

  void applyGlobalProxyOverridesIfNeeded() {
    try {
      final enabled = _globalProxyEnabled;
      final host = _globalProxyHost.trim();
      final portStr = _globalProxyPort.trim();
      final user = _globalProxyUsername.trim();
      final pass = _globalProxyPassword;
      final type = _globalProxyType;
      final bypass = _globalProxyBypass;
      final sig = [enabled, type, host, portStr, user, pass, bypass].join('|');
      if (_lastProxySignature == sig) return;
      _lastProxySignature = sig;
      if (!enabled || host.isEmpty || portStr.isEmpty) {
        HttpOverrides.global = null;
        return;
      }
      final port = int.tryParse(portStr) ?? 8080;
      if (type == 'socks5') {
        HttpOverrides.global = _SocksProxyHttpOverrides(
          host: host,
          port: port,
          username: user.isEmpty ? null : user,
          password: pass,
          bypassRules: bypass,
        );
      } else {
        HttpOverrides.global = _ProxyHttpOverrides(
          host: host,
          port: port,
          username: user.isEmpty ? null : user,
          password: pass,
          bypassRules: bypass,
        );
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> _saveClientCertificates(List<ClientCertificate> v) async {
    _clientCertificates = List.unmodifiable(v);
    ClientCertificates.replaceAll(_clientCertificates);
    notifyListeners();
    await _preferences.setString(
      _clientCertificatesKey,
      jsonEncode(v.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addClientCertificate(ClientCertificate certificate) =>
      _saveClientCertificates([..._clientCertificates, certificate]);

  Future<void> renameClientCertificate(String id, String name) =>
      _saveClientCertificates([
        for (final certificate in _clientCertificates)
          certificate.id == id ? certificate.copyWith(name: name) : certificate,
      ]);

  Future<void> removeClientCertificate(String id) async {
    for (final entry in _providerConfigs.entries.toList()) {
      if (entry.value.clientCertificateId == id) {
        await setProviderConfig(
          entry.key,
          entry.value.copyWith(clientCertificateId: null),
        );
      }
    }
    await _saveClientCertificates([
      for (final certificate in _clientCertificates)
        if (certificate.id != id) certificate,
    ]);
  }

  Future<void> setTtsServices(List<TtsServiceOptions> v) async {
    _ttsServices = List.unmodifiable(v);
    final prefs = _preferences;
    final selectionMissing =
        _selectedTtsServiceId != null &&
        !_ttsServices.any((service) => service.id == _selectedTtsServiceId);
    if (selectionMissing) {
      _selectedTtsServiceId = _ttsServices.isEmpty
          ? null
          : _ttsServices.first.id;
    }
    notifyListeners();
    final list = v.map((e) => e.toJson()).toList();
    await prefs.setString(_ttsServicesKey, jsonEncode(list));
    if (selectionMissing) {
      await _persistSelectedTtsServiceId(prefs);
    }
  }

  Future<void> setTtsServiceSelected(int index) async {
    await setSelectedTtsServiceId(
      index >= 0 && index < _ttsServices.length ? _ttsServices[index].id : null,
    );
  }

  Future<void> setSelectedTtsServiceId(String? id) async {
    final normalized =
        id != null && _ttsServices.any((service) => service.id == id)
        ? id
        : null;
    if (_selectedTtsServiceId == normalized) return;
    _selectedTtsServiceId = normalized;
    await _persistSelectedTtsServiceId(_preferences);
    notifyListeners();
  }

  Future<void> _persistSelectedTtsServiceId(BusinessPreferences prefs) async {
    final selectedId = _selectedTtsServiceId;
    if (selectedId == null) {
      await prefs.remove(_ttsSelectedServiceIdKey);
    } else {
      await prefs.setString(_ttsSelectedServiceIdKey, selectedId);
    }
  }

  Future<void> setTtsAutoPlayAssistantReplies(bool value) async {
    if (_ttsAutoPlayAssistantReplies == value) return;
    _ttsAutoPlayAssistantReplies = value;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_ttsAutoPlayAssistantRepliesKey, value);
  }

  Future<void> setTtsTextSelectionMode(TtsTextSelectionMode mode) async {
    if (_ttsTextSelectionMode == mode) return;
    _ttsTextSelectionMode = mode;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_ttsTextSelectionModeKey, mode.storageValue);
  }

  Future<void> setAsrServices(List<AsrServiceOptions> value) async {
    _asrServices = List<AsrServiceOptions>.unmodifiable(value);
    if (!_asrServices.any((service) => service.id == _selectedAsrServiceId)) {
      _selectedAsrServiceId = _asrServices.isEmpty
          ? null
          : _asrServices.first.id;
    }
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(
      _asrServicesKey,
      jsonEncode(_asrServices.map((service) => service.toJson()).toList()),
    );
    await _persistSelectedAsrServiceId(prefs);
  }

  Future<void> setSelectedAsrServiceId(String? id) async {
    final normalized =
        id != null && _asrServices.any((service) => service.id == id)
        ? id
        : null;
    if (_selectedAsrServiceId == normalized) return;
    _selectedAsrServiceId = normalized;
    await _persistSelectedAsrServiceId(_preferences);
    notifyListeners();
  }

  Future<void> _persistSelectedAsrServiceId(BusinessPreferences prefs) async {
    final selectedId = _selectedAsrServiceId;
    if (selectedId == null) {
      await prefs.remove(_asrSelectedServiceIdKey);
    } else {
      await prefs.setString(_asrSelectedServiceIdKey, selectedId);
    }
  }

  // ===== User Font Settings =====
  String? _appFontFamily; // system font family to use globally
  String? _codeFontFamily; // system font family to use for code blocks
  // Local font file selections (mobile): persisted for reload
  String? _appFontLocalPath;
  String? _codeFontLocalPath;
  String? _terminalFontLocalPath;
  // The alias family name registered via FontLoader for local fonts
  String? _appFontLocalAlias;
  String? _codeFontLocalAlias;
  String? _terminalFontFamily;

  String? get appFontFamily => _effectiveAppFontAlias ?? _appFontFamily;
  String? get codeFontFamily => _effectiveCodeFontAlias ?? _codeFontFamily;
  String? get terminalFontFamily => _terminalFontFamily;
  String? get appFontLocalAlias => _appFontLocalAlias;
  String? get codeFontLocalAlias => _codeFontLocalAlias;

  // Use alias if a local font is set and successfully registered
  String? get _effectiveAppFontAlias =>
      (_appFontLocalAlias?.isNotEmpty == true) ? _appFontLocalAlias : null;
  String? get _effectiveCodeFontAlias =>
      (_codeFontLocalAlias?.isNotEmpty == true) ? _codeFontLocalAlias : null;

  Future<void> setAppFontSystemFamily(String? family) async {
    final previousPath = _appFontLocalPath;
    _appFontFamily = (family == null || family.trim().isEmpty)
        ? null
        : family.trim();
    // Clear the local font selection when switching to a system family.
    _appFontLocalAlias = null;
    _appFontLocalPath = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_displayAppFontFamilyKey, _appFontFamily ?? '');
    await prefs.remove(_displayAppFontLocalAliasKey);
    await prefs.remove(_displayAppFontLocalPathKey);
    await _deleteManagedFontFileIfUnused(previousPath);
  }

  Future<void> setCodeFontSystemFamily(String? family) async {
    final previousPath = _codeFontLocalPath;
    _codeFontFamily = (family == null || family.trim().isEmpty)
        ? null
        : family.trim();
    _codeFontLocalAlias = null;
    _codeFontLocalPath = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_displayCodeFontFamilyKey, _codeFontFamily ?? '');
    await prefs.remove(_displayCodeFontLocalAliasKey);
    await prefs.remove(_displayCodeFontLocalPathKey);
    await _deleteManagedFontFileIfUnused(previousPath);
  }

  Future<bool> setAppFontFromLocal({
    required String path,
    String? alias,
    String? licenseText,
  }) async {
    final font = await _importAndRegisterFont(
      path,
      aliasPrefix: alias ?? 'kelivo_local_app',
      licenseText: licenseText,
    );
    if (font == null) return false;
    final previousPath = _appFontLocalPath;
    _appFontFamily = font.family;
    _appFontLocalAlias = font.family;
    _appFontLocalPath = font.path;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_displayAppFontFamilyKey, _appFontFamily!);
    await prefs.setString(_displayAppFontLocalAliasKey, _appFontLocalAlias!);
    await prefs.setString(_displayAppFontLocalPathKey, _appFontLocalPath!);
    await _deleteManagedFontFileIfUnused(previousPath);
    return true;
  }

  Future<bool> setCodeFontFromLocal({
    required String path,
    String? alias,
    String? licenseText,
  }) async {
    final font = await _importAndRegisterFont(
      path,
      aliasPrefix: alias ?? 'kelivo_local_code',
      licenseText: licenseText,
    );
    if (font == null) return false;
    final previousPath = _codeFontLocalPath;
    _codeFontFamily = font.family;
    _codeFontLocalAlias = font.family;
    _codeFontLocalPath = font.path;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_displayCodeFontFamilyKey, _codeFontFamily!);
    await prefs.setString(_displayCodeFontLocalAliasKey, _codeFontLocalAlias!);
    await prefs.setString(_displayCodeFontLocalPathKey, _codeFontLocalPath!);
    await _deleteManagedFontFileIfUnused(previousPath);
    return true;
  }

  // The built-in terminal only accepts imported fonts. Its engine alias is
  // registered afresh on launch, so only the managed path needs persisting.
  Future<bool> setTerminalFontFromLocal({
    required String path,
    String? licenseText,
  }) async {
    final font = await _importAndRegisterFont(
      path,
      aliasPrefix: 'kelivo_local_terminal',
      licenseText: licenseText,
    );
    if (font == null) return false;
    try {
      await _preferences.setString(_terminalFontPathKey, font.path);
    } catch (_) {
      await _deleteManagedFontFileIfUnused(font.path);
      rethrow;
    }
    final previousPath = _terminalFontLocalPath;
    _terminalFontLocalPath = font.path;
    _terminalFontFamily = font.family;
    notifyListeners();
    await _deleteManagedFontFileIfUnused(previousPath);
    return true;
  }

  Future<void> clearTerminalFont() async {
    if (_terminalFontLocalPath == null) return;
    await _preferences.remove(_terminalFontPathKey);
    final previousPath = _terminalFontLocalPath;
    _terminalFontLocalPath = null;
    _terminalFontFamily = null;
    notifyListeners();
    await _deleteManagedFontFileIfUnused(previousPath);
  }

  Future<void> clearAppFont() async {
    final previousPath = _appFontLocalPath;
    _appFontFamily = null;
    _appFontLocalAlias = null;
    _appFontLocalPath = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_displayAppFontFamilyKey);
    await prefs.remove(_displayAppFontLocalAliasKey);
    await prefs.remove(_displayAppFontLocalPathKey);
    await _deleteManagedFontFileIfUnused(previousPath);
  }

  Future<void> clearCodeFont() async {
    final previousPath = _codeFontLocalPath;
    _codeFontFamily = null;
    _codeFontLocalAlias = null;
    _codeFontLocalPath = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_displayCodeFontFamilyKey);
    await prefs.remove(_displayCodeFontLocalAliasKey);
    await prefs.remove(_displayCodeFontLocalPathKey);
    await _deleteManagedFontFileIfUnused(previousPath);
  }

  Future<void> _reloadLocalFontsIfAny() async {
    final prefs = _preferences;
    // Load persisted values
    _appFontFamily = _nonEmpty(prefs.getString(_displayAppFontFamilyKey));
    _codeFontFamily = _nonEmpty(prefs.getString(_displayCodeFontFamilyKey));
    _appFontLocalPath = _nonEmpty(prefs.getString(_displayAppFontLocalPathKey));
    _codeFontLocalPath = _nonEmpty(
      prefs.getString(_displayCodeFontLocalPathKey),
    );
    _appFontLocalAlias = _nonEmpty(
      prefs.getString(_displayAppFontLocalAliasKey),
    );
    _codeFontLocalAlias = _nonEmpty(
      prefs.getString(_displayCodeFontLocalAliasKey),
    );

    final terminalPath = _nonEmpty(prefs.getString(_terminalFontPathKey));
    if (terminalPath != null) {
      final resolved = SandboxPathResolver.fix(terminalPath);
      _terminalFontLocalPath = resolved;
      if (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) {
        _terminalFontFamily = await _registerLocalFont(
          path: resolved,
          aliasPrefix: 'kelivo_local_terminal',
        );
        if (_terminalFontFamily == null) {
          _terminalFontLocalPath = null;
          await prefs.remove(_terminalFontPathKey);
        } else if (terminalPath != resolved) {
          await prefs.setString(_terminalFontPathKey, resolved);
        }
      }
    }

    var changed = false;

    // Migration: families picked from the removed Google Fonts picker are not
    // installed on the device, so drop them back to the system default.
    final legacyAppFontIsGoogle =
        prefs.getBool(_legacyAppFontIsGoogleKey) ?? false;
    final legacyCodeFontIsGoogle =
        prefs.getBool(_legacyCodeFontIsGoogleKey) ?? false;
    if (legacyAppFontIsGoogle) {
      _appFontFamily = null;
      changed = true;
    }
    if (legacyCodeFontIsGoogle) {
      _codeFontFamily = null;
      changed = true;
    }

    // Re-register local fonts if paths are available.
    if (_appFontLocalPath != null && _appFontLocalPath!.isNotEmpty) {
      final alias = _appFontLocalAlias ?? 'kelivo_local_app';
      final resolvedPath = SandboxPathResolver.fix(_appFontLocalPath!);
      final fam = await _registerLocalFont(
        path: resolvedPath,
        aliasPrefix: alias,
      );
      if (fam != null) {
        _appFontLocalAlias = fam;
        _appFontFamily = fam;
        if (_appFontLocalPath != resolvedPath) {
          _appFontLocalPath = resolvedPath;
          changed = true;
        }
      } else if (_appFontLocalAlias != null || _appFontFamily != null) {
        _appFontLocalAlias = null;
        _appFontLocalPath = null;
        _appFontFamily = null;
        changed = true;
      }
    }
    if (_codeFontLocalPath != null && _codeFontLocalPath!.isNotEmpty) {
      final alias = _codeFontLocalAlias ?? 'kelivo_local_code';
      final resolvedPath = SandboxPathResolver.fix(_codeFontLocalPath!);
      final fam = await _registerLocalFont(
        path: resolvedPath,
        aliasPrefix: alias,
      );
      if (fam != null) {
        _codeFontLocalAlias = fam;
        _codeFontFamily = fam;
        if (_codeFontLocalPath != resolvedPath) {
          _codeFontLocalPath = resolvedPath;
          changed = true;
        }
      } else if (_codeFontLocalAlias != null || _codeFontFamily != null) {
        _codeFontLocalAlias = null;
        _codeFontLocalPath = null;
        _codeFontFamily = null;
        changed = true;
      }
    }

    if (changed) {
      await _persistFontSettings(prefs);
    }
    if (prefs.containsKey(_legacyAppFontIsGoogleKey)) {
      await prefs.remove(_legacyAppFontIsGoogleKey);
    }
    if (prefs.containsKey(_legacyCodeFontIsGoogleKey)) {
      await prefs.remove(_legacyCodeFontIsGoogleKey);
    }
  }

  String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

  Future<void> _persistFontSettings(BusinessPreferences prefs) async {
    if (_appFontFamily == null || _appFontFamily!.isEmpty) {
      await prefs.remove(_displayAppFontFamilyKey);
    } else {
      await prefs.setString(_displayAppFontFamilyKey, _appFontFamily!);
    }
    if (_appFontLocalAlias == null || _appFontLocalAlias!.isEmpty) {
      await prefs.remove(_displayAppFontLocalAliasKey);
    } else {
      await prefs.setString(_displayAppFontLocalAliasKey, _appFontLocalAlias!);
    }
    if (_appFontLocalPath == null || _appFontLocalPath!.isEmpty) {
      await prefs.remove(_displayAppFontLocalPathKey);
    } else {
      await prefs.setString(_displayAppFontLocalPathKey, _appFontLocalPath!);
    }

    if (_codeFontFamily == null || _codeFontFamily!.isEmpty) {
      await prefs.remove(_displayCodeFontFamilyKey);
    } else {
      await prefs.setString(_displayCodeFontFamilyKey, _codeFontFamily!);
    }
    if (_codeFontLocalAlias == null || _codeFontLocalAlias!.isEmpty) {
      await prefs.remove(_displayCodeFontLocalAliasKey);
    } else {
      await prefs.setString(
        _displayCodeFontLocalAliasKey,
        _codeFontLocalAlias!,
      );
    }
    if (_codeFontLocalPath == null || _codeFontLocalPath!.isEmpty) {
      await prefs.remove(_displayCodeFontLocalPathKey);
    } else {
      await prefs.setString(_displayCodeFontLocalPathKey, _codeFontLocalPath!);
    }
  }

  Future<({String path, String family})?> _importAndRegisterFont(
    String path, {
    required String aliasPrefix,
    String? licenseText,
  }) async {
    final localPath = await _importLocalFontFile(
      path,
      licenseText: licenseText,
    );
    if (localPath == null) return null;
    final family = await _registerLocalFont(
      path: localPath,
      aliasPrefix: aliasPrefix,
    );
    if (family == null) {
      await _deleteManagedFontFileIfUnused(localPath);
      return null;
    }
    return (path: localPath, family: family);
  }

  Future<String?> _importLocalFontFile(
    String sourcePath, {
    String? licenseText,
  }) async {
    File? dest;
    try {
      final source = File(sourcePath);
      if (!await source.exists()) return null;
      final dir = await AppDirectories.getFontsDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final sourceName = p.basename(source.path);
      final safeBase = p
          .basenameWithoutExtension(sourceName)
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
      final base = safeBase.isEmpty ? 'font' : safeBase;
      final ext = p.extension(sourceName).toLowerCase();
      final safeExt = (ext == '.ttf' || ext == '.otf') ? ext : '.ttf';
      dest = File(
        p.join(
          dir.path,
          '${base}_${DateTime.now().microsecondsSinceEpoch}$safeExt',
        ),
      );
      await dest.writeAsBytes(await source.readAsBytes(), flush: true);
      if (licenseText != null) {
        await File(
          '${dest.path}.license.txt',
        ).writeAsString(licenseText, flush: true);
      }
      return dest.path;
    } catch (_) {
      await _deleteManagedFontFileIfUnused(dest?.path);
      return null;
    }
  }

  Future<void> _deleteManagedFontFileIfUnused(String? path) async {
    if (path == null || path.isEmpty) return;
    if (path == _appFontLocalPath ||
        path == _codeFontLocalPath ||
        path == _terminalFontLocalPath) {
      return;
    }
    try {
      final fontsDir = await AppDirectories.getFontsDirectory();
      final root = p.normalize(Directory(fontsDir.path).absolute.path);
      final file = File(path);
      final target = p.normalize(file.absolute.path);
      if (!(p.isWithin(root, target) || target == root)) return;
      if (await file.exists()) {
        await file.delete();
      }
      final license = File('${file.path}.license.txt');
      if (await license.exists()) await license.delete();
    } catch (_) {}
  }

  Future<String?> _registerLocalFont({
    required String path,
    required String aliasPrefix,
  }) async {
    try {
      final ts = DateTime.now().microsecondsSinceEpoch;
      final alias = '${aliasPrefix}_$ts';
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (!_looksLikeFontBytes(bytes)) return null;
      final bd = bytes.buffer.asByteData();
      final loader = FontLoader(alias);
      loader.addFont(Future.value(bd));
      await loader.load();
      return alias;
    } catch (_) {
      return null;
    }
  }

  bool _looksLikeFontBytes(List<int> bytes) {
    if (bytes.length < 4) return false;
    final tag = String.fromCharCodes(bytes.take(4));
    if (tag == 'OTTO' || tag == 'ttcf') return true;
    return bytes[0] == 0x00 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x00;
  }

  // ===== Desktop UI setters =====
  Future<void> setDesktopSidebarWidth(double width) async {
    final w = width.clamp(200.0, 640.0).toDouble();
    if ((w - _desktopSidebarWidth).abs() < 0.5) return;
    _desktopSidebarWidth = w;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setDouble(_desktopSidebarWidthKey, _desktopSidebarWidth);
  }

  Future<void> setDesktopSidebarOpen(bool open) async {
    if (_desktopSidebarOpen == open) return;
    _desktopSidebarOpen = open;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_desktopSidebarOpenKey, _desktopSidebarOpen);
  }

  // Desktop: topic panel placement (left/right)
  Future<void> setDesktopTopicPosition(DesktopTopicPosition pos) async {
    if (_desktopTopicPosition == pos) return;
    _desktopTopicPosition = pos;
    notifyListeners();
    final prefs = _preferences;
    final v = (pos == DesktopTopicPosition.right) ? 'right' : 'left';
    await prefs.setString(_desktopTopicPositionKey, v);
  }

  // Desktop: right sidebar visible state

  // ===== App locale (UI language) =====
  String? _appLocaleTag;
  static String _readAppLocaleTag(BusinessPreferences preferences) {
    final value = preferences.get(_appLocaleKey);
    return value is String &&
            (value == 'system' || AppLanguage.fromTag(value) != null)
        ? value
        : 'system';
  }

  Locale get appLocale => _parseLocaleTag(_appLocaleTag ?? 'en_US');
  bool get isFollowingSystemLocale =>
      (_appLocaleTag == null) || (_appLocaleTag == 'system');
  Locale? get appLocaleForMaterialApp =>
      isFollowingSystemLocale ? null : appLocale;
  Future<void> setAppLocale(Locale locale) async {
    final tag = _localeToTag(locale);
    if (_appLocaleTag == tag) return;
    _appLocaleTag = tag;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_appLocaleKey, _appLocaleTag!);
  }

  Future<void> setAppLocaleFollowSystem() async {
    if (_appLocaleTag == 'system') return;
    _appLocaleTag = 'system';
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_appLocaleKey, 'system');
  }

  String _localeToTag(Locale l) {
    return AppLanguage.fromLocale(l).tag;
  }

  Locale _parseLocaleTag(String tag) {
    return (AppLanguage.fromTag(tag) ?? AppLanguage.english).locale;
  }

  // ===== Backup & WebDAV settings =====
  bool _backupEncryptionEnabled = false;
  String? _backupEncryptionPassword;
  bool get backupEncryptionEnabled => _backupEncryptionEnabled;

  BackupEncryptionAlgorithm get backupEncryptionAlgorithm =>
      BackupEncryptionAlgorithm.fromPreference(
        _preferences.get(BackupEncryptionAlgorithm.preferenceKey),
      );

  Future<void> setBackupEncryptionAlgorithm(
    BackupEncryptionAlgorithm algorithm,
  ) async {
    await _preferences.setString(
      BackupEncryptionAlgorithm.preferenceKey,
      algorithm.standardName,
    );
    notifyListeners();
  }

  final BackupSecurePasswordStore backupPasswordStore;
  static const autoBackupEnabledKey = 'backup_auto_enabled_v1';
  bool get autoBackupEnabled =>
      _preferences.getBool(autoBackupEnabledKey) ?? false;

  static const _verifierKey = 'backup_password_verifier_v1';
  static const _purgeKey = 'backup_password_forget_pending_v1';
  static const _manualRememberKey = 'backup_password_remember_manual_v1';
  bool get _rememberForManual =>
      _preferences.getBool(_manualRememberKey) == true;
  bool get backupPasswordRemembered =>
      _backupEncryptionEnabled && (_rememberForManual || autoBackupEnabled);
  bool get hasBackupPasswordVerifier =>
      _preferences.getString(_verifierKey)?.isNotEmpty == true;

  Future<void> _verifyPassword(String password) async {
    final saved = _preferences.getString(_verifierKey);
    if (saved != null &&
        saved.isNotEmpty &&
        await BackupEncryption.passwordVerifier(password, existing: saved) !=
            saved) {
      throw const BackupDecryptionException();
    }
  }

  /// A user may revoke consent while the OS credential service is offline.
  /// Keep the revocation until deletion succeeds, even across cold starts.
  Future<void> retryBackupPasswordRemoval() async {
    await loaded;
    await _preferences.runExclusiveMutation(() async {
      if (_preferences.getBool(_purgeKey) == true &&
          !backupPasswordRemembered) {
        await backupPasswordStore.requireUnlocked();
        await _finishPasswordRemoval();
      }
    });
  }

  Future<void> _finishPasswordRemoval() async {
    await backupPasswordStore.forget();
    await _preferences.remove(_purgeKey);
  }

  /// Called inside a preference mutation. Publish consent only after the
  /// keychain confirms the write. An interrupted new enrollment can be erased.
  Future<void> _rememberBackupPassword(
    String? password,
    String consentKey,
  ) async {
    if (!_backupEncryptionEnabled || password == null || password.isEmpty) {
      throw const BackupCancelledException();
    }
    await _verifyPassword(password);
    final verifier = hasBackupPasswordVerifier
        ? _preferences.getString(_verifierKey)!
        : await BackupEncryption.passwordVerifier(password);
    final newConsent = !backupPasswordRemembered;
    final pending = _preferences.getBool(_purgeKey) == true;
    if (newConsent && !pending) await _preferences.setBool(_purgeKey, true);
    try {
      String? stored;
      var missing = newConsent;
      if (!newConsent) {
        try {
          stored = await backupPasswordStore.read();
          missing = stored == null;
        } on BackupKeychainUnavailable {
          // An explicit save can authorize a write where a silent read failed.
          // Keep using the existing credential's location in that case.
        }
      }
      if (stored != password) {
        await backupPasswordStore.remember(
          password,
          newConsent: missing,
          previousRemovalPending: pending,
        );
      }
    } on BackupMacKeychainAccessError catch (error) {
      if (newConsent &&
          !pending &&
          error.reason == MacBackupAuthorization.cancelled) {
        await _preferences.remove(_purgeKey);
      }
      rethrow;
    }
    await _preferences.setMany({
      consentKey: true,
      _purgeKey: false,
      _verifierKey: verifier,
    });
    _backupEncryptionPassword = password;
  }

  Future<void> rememberBackupPassword(String password) async {
    await loaded;
    await _preferences
        .runExclusiveMutation(
          () => _rememberBackupPassword(password, _manualRememberKey),
        )
        .whenComplete(notifyListeners);
  }

  Future<void> _forgetBackupPassword({required bool disableAutomatic}) async {
    final purge =
        backupPasswordRemembered || _preferences.getBool(_purgeKey) == true;
    await _preferences.setMany({
      _manualRememberKey: false,
      if (disableAutomatic) autoBackupEnabledKey: false,
      if (purge) _purgeKey: true,
    });
    _backupEncryptionPassword = null;
    if (purge) await _finishPasswordRemoval();
  }

  Future<void> forgetBackupPassword() async {
    await loaded;
    await _preferences
        .runExclusiveMutation(
          () =>
              _forgetBackupPassword(disableAutomatic: _backupEncryptionEnabled),
        )
        .whenComplete(notifyListeners);
  }

  Future<void> setAutomaticBackup(bool value, {String? password}) async {
    await loaded;
    await _preferences
        .runExclusiveMutation(() async {
          if (value && _backupEncryptionEnabled) {
            await _rememberBackupPassword(password, autoBackupEnabledKey);
          } else if (!value &&
              !_rememberForManual &&
              (backupPasswordRemembered ||
                  _preferences.getBool(_purgeKey) == true)) {
            await _forgetBackupPassword(disableAutomatic: true);
          } else {
            await _preferences.setBool(autoBackupEnabledKey, value);
            if (!value && !_rememberForManual) _backupEncryptionPassword = null;
          }
        })
        .whenComplete(notifyListeners);
  }

  Future<void> setBackupEncryptionPassword(String? password) async {
    if (password != null && password.isEmpty) {
      throw ArgumentError('backup_password_empty');
    }
    await loaded;
    await _preferences
        .runExclusiveMutation(() async {
          final wasEnabled = _backupEncryptionEnabled;
          final wasAutomatic = autoBackupEnabled;
          final wasRemembered = backupPasswordRemembered;
          final enabled = password != null;
          final verifier = password == null
              ? ''
              : await BackupEncryption.passwordVerifier(password);
          BackupKeychainUnavailable? failedWrite;
          if (wasRemembered && password != null) {
            try {
              await backupPasswordStore.remember(password);
            } on BackupKeychainUnavailable catch (error) {
              // A dismissed native authorization dialog did not change the
              // existing item. Keep the working password and its verifier.
              if (error is BackupMacKeychainAccessError &&
                  error.reason == MacBackupAuthorization.cancelled) {
                rethrow;
              }
              failedWrite = error;
            }
          }
          final purge =
              failedWrite != null ||
              (!enabled &&
                  (wasRemembered || _preferences.getBool(_purgeKey) == true));
          await _preferences.setMany({
            _backupEncryptionEnabledKey: enabled,
            _verifierKey: verifier,
            if (!enabled || failedWrite != null) _manualRememberKey: false,
            if (wasAutomatic &&
                (!enabled || !wasEnabled || failedWrite != null))
              autoBackupEnabledKey: false,
            if (purge) _purgeKey: true,
          });
          _backupEncryptionEnabled = enabled;
          _backupEncryptionPassword = failedWrite == null ? password : null;
          if (purge) {
            try {
              await _finishPasswordRemoval();
            } on BackupKeychainUnavailable {
              // Keep the original write failure and the pending revocation.
              if (failedWrite == null) rethrow;
            }
          }
          if (failedWrite != null) throw failedWrite;
        })
        .whenComplete(notifyListeners);
  }

  Future<String?> automaticBackupPassword() async {
    await loaded;
    return _preferences.runExclusiveMutation(() async {
      if (!_backupEncryptionEnabled) return null;
      if (!autoBackupEnabled) throw const BackupKeychainUnavailable();
      return _readRememberedBackupPassword();
    });
  }

  Future<String> _readRememberedBackupPassword() async {
    final password = await backupPasswordStore.read();
    if (password == null || password.isEmpty) {
      throw const BackupKeychainUnavailable();
    }
    if (_backupEncryptionPassword != password) await _verifyPassword(password);
    _backupEncryptionPassword = password;
    return password;
  }

  Future<String?> resolveBackupEncryptionPassword(
    Future<String?> Function() prompt,
  ) async {
    await loaded;
    final existing = await _preferences.runExclusiveMutation(() async {
      if (!_backupEncryptionEnabled || _backupEncryptionPassword != null) {
        return _backupEncryptionPassword;
      }
      if (!backupPasswordRemembered) return null;
      try {
        return await _readRememberedBackupPassword();
      } on BackupKeychainUnavailable {
        return null;
      } on BackupDecryptionException {
        return null;
      }
    });
    if (!_backupEncryptionEnabled) return null;
    if (existing != null) return existing;
    final password = await prompt();
    return _preferences.runExclusiveMutation(() async {
      if (password == null || password.isEmpty || !_backupEncryptionEnabled) {
        throw const BackupCancelledException();
      }
      await _verifyPassword(password);
      _backupEncryptionPassword = password;
      return password;
    });
  }

  int _webDavWrites = 0;
  int _s3Writes = 0;
  final _reportedInvalidBackupFields = <String>{};
  bool get savingWebDavConfig => _webDavWrites > 0;
  bool get savingS3Config => _s3Writes > 0;

  // BusinessStartupGate loads these preferences before the first frame.
  ({WebDavConfig webDav, S3Config s3}) get backupConfigs {
    final webDav = WebDavConfig.fromPreference(
      _preferences.get(_webDavConfigKey),
      onInvalidField: (field) =>
          _reportInvalidBackupField(_webDavConfigKey, field),
    );
    final s3 = S3Config.fromPreference(
      _preferences.get(_s3ConfigKey),
      onInvalidField: (field) => _reportInvalidBackupField(_s3ConfigKey, field),
    );
    if (setEquals(webDav.scope.excluded, s3.scope.excluded)) {
      return (webDav: webDav, s3: s3);
    }
    // Both destinations store the shared selection. An explicit exclusion in
    // either copy still applies if the other copy is missing or damaged.
    final scope = webDav.scope.intersect(s3.scope);
    return (
      webDav: webDav.copyWith(scope: scope),
      s3: s3.copyWith(scope: scope),
    );
  }

  WebDavConfig get webDavConfig => backupConfigs.webDav;
  S3Config get s3Config => backupConfigs.s3;

  void _reportInvalidBackupField(String key, String? field) {
    final name = field == null ? key : '$key.$field';
    if (_reportedInvalidBackupFields.add(name)) {
      debugPrint('[BackupSettings] Ignoring invalid $name.');
    }
  }

  Future<void> updateWebDavConfig(WebDavConfig Function(WebDavConfig) edit) =>
      _updateBackupConfigs(webDav: edit);

  Future<void> updateS3Config(S3Config Function(S3Config) edit) =>
      _updateBackupConfigs(s3: edit);

  Future<void> setBackupScope(BackupScope scope) => _updateBackupConfigs(
    webDav: (cfg) => cfg.copyWith(scope: scope),
    s3: (cfg) => cfg.copyWith(scope: scope),
  );

  Future<void> _updateBackupConfigs({
    WebDavConfig Function(WebDavConfig)? webDav,
    S3Config Function(S3Config)? s3,
  }) async {
    if (webDav != null) _webDavWrites++;
    if (s3 != null) _s3Writes++;
    final write = _preferences.runExclusiveMutation(() async {
      await _preferences.load();
      final current = backupConfigs;
      await _preferences.setMany({
        if (webDav != null)
          _webDavConfigKey: webDav(current.webDav).toJsonString(),
        if (s3 != null) _s3ConfigKey: s3(current.s3).toJsonString(),
      });
    });
    notifyListeners();
    try {
      await write;
    } catch (_) {
      // SQLite errors can contain the bound server credentials.
      throw const BackupSettingsSaveException();
    } finally {
      if (webDav != null) _webDavWrites--;
      if (s3 != null) _s3Writes--;
      notifyListeners();
    }
  }

  Future<void> _initSearchConnectivityTests() async {
    final services = List<SearchServiceOptions>.from(_searchServices);
    final common = _searchCommonOptions;
    for (final s in services) {
      if (s is BingLocalOptions || s is KelivoOptions) {
        _searchConnection[s.id] = null;
        continue;
      }
      // Run in background; don't await all
      unawaited(_testSingleSearchService(s, common));
    }
  }

  Future<void> _testSingleSearchService(
    SearchServiceOptions s,
    SearchCommonOptions common,
  ) async {
    try {
      final svc = SearchService.getService(s);
      await svc.search(
        query: 'connectivity test',
        commonOptions: common,
        serviceOptions: s,
      );
      _searchConnection[s.id] = true;
    } catch (_) {
      _searchConnection[s.id] = false;
    }
    notifyListeners();
  }

  void setSearchConnection(String id, bool? value) {
    _searchConnection[id] = value;
    notifyListeners();
  }

  Future<void> setProvidersOrder(List<String> order) async {
    var seededBuiltIn = false;
    for (final key in order) {
      if (_builtInProviderKeys.contains(key) &&
          !_providerConfigs.containsKey(key)) {
        ensureProviderConfig(key, defaultName: key);
        seededBuiltIn = true;
      }
    }
    _providersOrder = List.unmodifiable(order);
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    if (seededBuiltIn) {
      final configs = _providerConfigs.map(
        (key, config) => MapEntry(key, config.toJson()),
      );
      await prefs.setString(_providerConfigsKey, jsonEncode(configs));
    }
    await prefs.setStringList(_providersOrderKey, _providersOrder);
  }

  Set<String> _knownProviderKeys() => <String>{
    ..._builtInProviderKeys,
    ..._providerConfigs.keys,
  };

  bool _cleanupProviderOrderAndGrouping() {
    bool changed = false;
    final knownKeys = _knownProviderKeys();

    // Preserve the order of saved entries while adding missing presets.
    final nextOrder = <String>[];
    final seen = <String>{};
    for (final k in _providersOrder) {
      if (!knownKeys.contains(k)) {
        changed = true;
        continue;
      }
      if (!seen.add(k)) {
        changed = true;
        continue;
      }
      nextOrder.add(k);
    }
    final mergedDefault = <String>[
      ..._builtInProviderKeysInOrder,
      ..._providerConfigs.keys.where((k) => !_builtInProviderKeys.contains(k)),
    ];
    int after(String key) {
      final index = nextOrder.indexOf(key);
      return index < 0 ? nextOrder.length : index + 1;
    }

    for (final k in mergedDefault) {
      if (knownKeys.contains(k) && seen.add(k)) {
        final index = switch (k) {
          'Sean AI' => after('10dian-API'),
          'LAYSO AI' when seen.contains('x6.ai') => nextOrder.indexOf('x6.ai'),
          'LAYSO AI' => after('AIhubmix'),
          'x6.ai' => after('LAYSO AI'),
          'Mumu API' => after('随想AI中转站'),
          '芯云' => after('Mumu API'),
          _ => nextOrder.length,
        };
        nextOrder.insert(index, k);
        changed = true;
      }
    }
    if (!listEquals(_providersOrder, nextOrder)) {
      _providersOrder = List.unmodifiable(nextOrder);
      changed = true;
    }

    // Clean group map: remove invalid groupIds or non-existing provider keys.
    final validGroupIds = {for (final g in _providerGroups) g.id};
    final nextMap = <String, String>{};
    for (final entry in _providerGroupMap.entries) {
      final providerKey = entry.key;
      final groupId = entry.value;
      if (!knownKeys.contains(providerKey)) {
        changed = true;
        continue;
      }
      if (!validGroupIds.contains(groupId)) {
        changed = true;
        continue;
      }
      nextMap[providerKey] = groupId;
    }
    if (!mapEquals(_providerGroupMap, nextMap)) {
      _providerGroupMap = nextMap;
      changed = true;
    }

    // Clean collapsed state: remove unknown group ids (except ungrouped).
    final nextCollapsed = <String, bool>{};
    for (final entry in _providerGroupCollapsed.entries) {
      final key = entry.key;
      if (key == providerUngroupedGroupKey || validGroupIds.contains(key)) {
        nextCollapsed[key] = entry.value;
      } else {
        changed = true;
      }
    }
    if (!mapEquals(_providerGroupCollapsed, nextCollapsed)) {
      _providerGroupCollapsed
        ..clear()
        ..addAll(nextCollapsed);
      changed = true;
    }

    final normalizedUngroupedPosition = _providerUngroupedPosition.clamp(
      0,
      _providerGroups.length,
    );
    if (_providerUngroupedPosition != normalizedUngroupedPosition) {
      _providerUngroupedPosition = normalizedUngroupedPosition;
      changed = true;
    }

    return changed;
  }

  Future<void> _persistProviderGrouping(BusinessPreferences prefs) async {
    await prefs.setString(
      _providerGroupsKey,
      ProviderGroup.encodeList(_providerGroups),
    );
    await prefs.setString(_providerGroupMapKey, jsonEncode(_providerGroupMap));
    await prefs.setString(
      _providerGroupCollapsedKey,
      jsonEncode(_providerGroupCollapsed),
    );
    await prefs.setInt(
      _providerUngroupedPositionKey,
      providerUngroupedDisplayIndex,
    );
    await prefs.setStringList(_providersOrderKey, _providersOrder);
  }

  Future<String> createGroup(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '';
    final key = trimmed.toLowerCase();
    for (final g in _providerGroups) {
      if (g.name.trim().toLowerCase() == key) return g.id;
    }
    final id = const Uuid().v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    final res = insertProviderGroup(
      groups: _providerGroups,
      ungroupedIndex: providerUngroupedDisplayIndex,
      group: ProviderGroup(id: id, name: trimmed, createdAt: now),
    );
    _providerGroups = List<ProviderGroup>.of(res.groups);
    _providerUngroupedPosition = res.ungroupedIndex;
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
    return id;
  }

  Future<void> renameGroup(String groupId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final idx = _providerGroups.indexWhere((g) => g.id == groupId);
    if (idx < 0) return;

    final key = trimmed.toLowerCase();
    for (final g in _providerGroups) {
      if (g.id != groupId && g.name.trim().toLowerCase() == key) return;
    }

    final current = _providerGroups[idx];
    if (current.name == trimmed) return;
    final mut = List<ProviderGroup>.of(_providerGroups);
    mut[idx] = current.copyWith(name: trimmed);
    _providerGroups = List.unmodifiable(mut);
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> reorderProviderGroups(int oldIndex, int newIndex) async {
    if (_providerGroups.isEmpty) return;
    if (oldIndex < 0 || oldIndex >= _providerGroups.length) return;
    if (newIndex < 0 || newIndex > _providerGroups.length) return;
    if (oldIndex == newIndex) return;

    final mut = List<ProviderGroup>.of(_providerGroups);
    final item = mut.removeAt(oldIndex);
    final insertIndex = newIndex.clamp(0, mut.length);
    mut.insert(insertIndex, item);
    _providerGroups = List.unmodifiable(mut);
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> reorderProviderGroupsWithUngrouped(
    int oldIndex,
    int newIndex,
  ) async {
    final displayCount = _providerGroups.length + 1;
    if (displayCount <= 1) return;
    if (oldIndex < 0 || oldIndex >= displayCount) return;
    if (newIndex < 0 || newIndex > displayCount) return;
    if (oldIndex == newIndex) return;

    final res = reorderProviderGroupDisplayWithUngrouped(
      groups: _providerGroups,
      ungroupedIndex: providerUngroupedDisplayIndex,
      oldIndex: oldIndex,
      newIndex: newIndex,
    );
    _providerGroups = List<ProviderGroup>.of(res.groups);
    _providerUngroupedPosition = res.ungroupedIndex;
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> deleteGroup(String groupId) async {
    if (groupById(groupId) == null) return;
    final res = deleteProviderGroup(
      groups: _providerGroups,
      ungroupedIndex: providerUngroupedDisplayIndex,
      providerGroupMap: _providerGroupMap,
      collapsed: _providerGroupCollapsed,
      groupId: groupId,
    );
    _providerGroups = List<ProviderGroup>.of(res.groups);
    _providerUngroupedPosition = res.ungroupedIndex;
    _providerGroupMap = Map<String, String>.from(res.providerGroupMap);
    _providerGroupCollapsed
      ..clear()
      ..addAll(res.collapsed);
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> setProviderGroup(String providerKey, String? groupId) async {
    final known = _knownProviderKeys();
    if (!known.contains(providerKey)) return;
    final target = (groupId != null && groupById(groupId) != null)
        ? groupId
        : null;
    final current = groupIdForProvider(providerKey);
    if (current == target) return;

    if (target == null) {
      _providerGroupMap.remove(providerKey);
    } else {
      _providerGroupMap[providerKey] = target;
    }
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> moveProvidersToGroup(
    Iterable<String> providerKeys,
    String? targetGroupId,
  ) async {
    final known = _knownProviderKeys();
    final validGroupIds = {for (final g in _providerGroups) g.id};
    final normalizedTargetGroupId =
        (targetGroupId != null && validGroupIds.contains(targetGroupId))
        ? targetGroupId
        : null;

    final keysSet = providerKeys.where(known.contains).toSet();
    if (keysSet.isEmpty) return;

    // Preserve current visible order when appending into the target group.
    final orderedKeys = <String>[];
    for (final k in _providersOrder) {
      if (keysSet.remove(k)) orderedKeys.add(k);
    }
    orderedKeys.addAll(keysSet);

    List<String> order = _providersOrder;
    Map<String, String> groupMap = _providerGroupMap;

    String? groupIdFor(String key) {
      final gid = groupMap[key];
      return (gid != null && validGroupIds.contains(gid)) ? gid : null;
    }

    bool changed = false;
    for (final key in orderedKeys) {
      final current = groupIdFor(key);
      if (current == normalizedTargetGroupId) continue;

      final res = moveProviderInGroupedOrder(
        providersOrder: order,
        providerGroupMap: groupMap,
        knownProviderKeys: known,
        validGroupIds: validGroupIds,
        providerKey: key,
        targetGroupId: normalizedTargetGroupId,
        targetPos: 1 << 30, // append
      );
      order = res.providersOrder;
      groupMap = res.providerGroupMap;
      changed = true;
    }

    if (!changed) return;
    _providersOrder = order;
    _providerGroupMap = Map<String, String>.from(groupMap);
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> setGroupCollapsed(String groupIdOrUngrouped, bool value) async {
    if (groupIdOrUngrouped != providerUngroupedGroupKey &&
        groupById(groupIdOrUngrouped) == null) {
      return;
    }
    _providerGroupCollapsed[groupIdOrUngrouped] = value;
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> toggleGroupCollapsed(String groupIdOrUngrouped) async =>
      setGroupCollapsed(
        groupIdOrUngrouped,
        !isGroupCollapsed(groupIdOrUngrouped),
      );

  Future<void> moveProvider(
    String providerKey,
    String? targetGroupId,
    int targetPos,
  ) async {
    final known = _knownProviderKeys();
    if (!known.contains(providerKey)) return;

    final validGroupIds = {for (final g in _providerGroups) g.id};
    final res = moveProviderInGroupedOrder(
      providersOrder: _providersOrder,
      providerGroupMap: _providerGroupMap,
      knownProviderKeys: known,
      validGroupIds: validGroupIds,
      providerKey: providerKey,
      targetGroupId: targetGroupId,
      targetPos: targetPos,
    );
    _providersOrder = res.providersOrder;
    _providerGroupMap = Map<String, String>.from(res.providerGroupMap);
    _cleanupProviderOrderAndGrouping();
    notifyListeners();
    final prefs = _preferences;
    await _persistProviderGrouping(prefs);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = _preferences;
    final v = mode == ThemeMode.light
        ? 'light'
        : mode == ThemeMode.dark
        ? 'dark'
        : 'system';
    await prefs.setString(_themeModeKey, v);
  }

  Future<void> setThemePalette(String id) async {
    if (_themePaletteId == id) return;
    _themePaletteId = id;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_themePaletteKey, id);
  }

  Future<void> setUseDynamicColor(bool v) async {
    if (_useDynamicColor == v) return;
    _useDynamicColor = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_useDynamicColorKey, v);
  }

  Future<void> setUsePureBackground(bool v) async {
    if (_usePureBackground == v) return;
    _usePureBackground = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayUsePureBackgroundKey, v);
  }

  Future<void> setUseLayeredSurfaces(bool v) async {
    if (_useLayeredSurfaces == v) return;
    _useLayeredSurfaces = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayUseLayeredSurfacesKey, v);
  }

  Future<void> setShowAssistantBodyBubble(bool value) async {
    if (_showAssistantBodyBubble == value) return;
    _showAssistantBodyBubble = value;
    notifyListeners();
    await _preferences.setBool(_displayShowAssistantBodyBubbleKey, value);
  }

  Future<void> setAssistantBubbleFitContent(bool v) async {
    if (_assistantBubbleFitContent == v) return;
    _assistantBubbleFitContent = v;
    notifyListeners();
    await _preferences.setBool(_displayAssistantBubbleFitContentKey, v);
  }

  Future<void> setAssistantBubbleSplitParagraphs(bool v) async {
    if (_assistantBubbleSplitParagraphs == v) return;
    _assistantBubbleSplitParagraphs = v;
    notifyListeners();
    await _preferences.setBool(_displayAssistantBubbleSplitParagraphsKey, v);
  }

  Future<void> setUseLayeredSheetTiles(bool v) async {
    if (_useLayeredSheetTiles == v) return;
    _useLayeredSheetTiles = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayUseLayeredSheetTilesKey, v);
  }

  void _loadCustomThemes(BusinessPreferences prefs) {
    final raw = prefs.getStringList(_customThemesKey) ?? const <String>[];
    final themes = <CustomTheme>[];
    for (final s in raw) {
      try {
        themes.add(CustomTheme.parse(s));
      } catch (_) {}
    }
    _customThemes = themes;
    _selectedCustomThemeId = prefs.getString(_customThemeSelectedKey);
    if (_selectedCustomThemeId != null &&
        !_customThemes.any((t) => t.id == _selectedCustomThemeId)) {
      _selectedCustomThemeId = null;
    }
    // One-time migration from the legacy single seed/primary palette.
    final legacyArgb =
        prefs.getInt(_legacyCustomPrimaryOverrideKey) ??
        prefs.getInt(_legacyCustomSeedColorKey);
    if (legacyArgb != null) {
      if (_customThemes.isEmpty) {
        final migrated = CustomTheme(
          id: 'migrated_$legacyArgb',
          name: '',
          primaryArgb: legacyArgb,
        );
        _customThemes = <CustomTheme>[migrated];
        _selectedCustomThemeId ??= migrated.id;
        unawaited(
          prefs.setStringList(
            _customThemesKey,
            _customThemes.map((t) => t.export()).toList(),
          ),
        );
        unawaited(prefs.setString(_customThemeSelectedKey, migrated.id));
      }
      unawaited(prefs.remove(_legacyCustomSeedColorKey));
      unawaited(prefs.remove(_legacyCustomPrimaryOverrideKey));
      unawaited(prefs.remove('theme_custom_surface_v1'));
    }
  }

  Future<void> _persistCustomThemes() async {
    final prefs = _preferences;
    await prefs.setStringList(
      _customThemesKey,
      _customThemes.map((t) => t.export()).toList(),
    );
    final sel = _selectedCustomThemeId;
    if (sel == null) {
      await prefs.remove(_customThemeSelectedKey);
    } else {
      await prefs.setString(_customThemeSelectedKey, sel);
    }
  }

  /// Insert or update a custom theme. Returns the saved theme (with an id
  /// assigned when [theme.id] is empty).
  Future<CustomTheme> saveCustomTheme(CustomTheme theme) async {
    var t = theme;
    if (t.id.isEmpty) {
      t = t.copyWith(id: 'ct_${DateTime.now().microsecondsSinceEpoch}');
    }
    final idx = _customThemes.indexWhere((e) => e.id == t.id);
    final next = List<CustomTheme>.of(_customThemes);
    if (idx >= 0) {
      next[idx] = t;
    } else {
      next.add(t);
    }
    _customThemes = next;
    notifyListeners();
    await _persistCustomThemes();
    return t;
  }

  Future<void> deleteCustomTheme(String id) async {
    if (!_customThemes.any((t) => t.id == id)) return;
    _customThemes = _customThemes.where((t) => t.id != id).toList();
    if (_selectedCustomThemeId == id) {
      _selectedCustomThemeId = _customThemes.isEmpty
          ? null
          : _customThemes.first.id;
      if (_selectedCustomThemeId == null &&
          _themePaletteId == ThemePalettes.customPaletteId) {
        _themePaletteId = ThemePalettes.defaultId;
        unawaited(
          _preferences.setString(_themePaletteKey, ThemePalettes.defaultId),
        );
      }
    }
    notifyListeners();
    await _persistCustomThemes();
  }

  /// Select a custom theme and make it the active palette.
  Future<void> selectCustomTheme(String id) async {
    if (!_customThemes.any((t) => t.id == id)) return;
    final changed =
        _selectedCustomThemeId != id ||
        _themePaletteId != ThemePalettes.customPaletteId;
    if (!changed) return;
    _selectedCustomThemeId = id;
    _themePaletteId = ThemePalettes.customPaletteId;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_customThemeSelectedKey, id);
    await prefs.setString(_themePaletteKey, ThemePalettes.customPaletteId);
  }

  /// Parse a shared custom-theme JSON string, save it and return the stored
  /// theme (a fresh id is assigned when the id is missing or already taken).
  Future<CustomTheme> importCustomTheme(String source) {
    var t = CustomTheme.parse(source);
    if (t.id.isEmpty || _customThemes.any((e) => e.id == t.id)) {
      t = t.copyWith(id: 'ct_${DateTime.now().microsecondsSinceEpoch}');
    }
    return saveCustomTheme(t);
  }

  // Display: chat message background style (affects user/assistant bubbles)
  ChatMessageBackgroundStyle _chatMessageBackgroundStyle =
      ChatMessageBackgroundStyle.defaultStyle;
  ChatMessageBackgroundStyle get chatMessageBackgroundStyle =>
      _chatMessageBackgroundStyle;
  Future<void> setChatMessageBackgroundStyle(
    ChatMessageBackgroundStyle style,
  ) async {
    if (_chatMessageBackgroundStyle == style) return;
    _chatMessageBackgroundStyle = style;
    notifyListeners();
    final prefs = _preferences;
    final v = switch (style) {
      ChatMessageBackgroundStyle.frosted => 'frosted',
      ChatMessageBackgroundStyle.solid => 'solid',
      ChatMessageBackgroundStyle.defaultStyle => 'default',
    };
    await prefs.setString(_displayChatMessageBackgroundStyleKey, v);
  }

  ChatBubbleStyleOverrides _chatBubbleStyleOverrides =
      const ChatBubbleStyleOverrides();
  ChatBubbleStyleOverrides? _userChatBubbleStyleOverrides;
  ({bool enabled, ChatBubbleStyleOverrides overrides})? _thinkingToolCardStyle;

  bool get canCustomizeThinkingToolCards =>
      _chatMessageBackgroundStyle != ChatMessageBackgroundStyle.defaultStyle;
  bool get customizeThinkingToolCards =>
      _thinkingToolCardStyle?.enabled ?? false;

  Future<void> setCustomizeThinkingToolCards(bool enabled) async {
    if (enabled == customizeThinkingToolCards) return;
    await _setThinkingToolCardStyle((
      enabled: enabled,
      overrides: _thinkingToolCardStyle?.overrides ?? _chatBubbleStyleOverrides,
    ));
  }

  Future<void> resetThinkingToolCardStyle() => _setThinkingToolCardStyle(null);

  Future<void> _setThinkingToolCardStyle(
    ({bool enabled, ChatBubbleStyleOverrides overrides})? value,
  ) async {
    if (_thinkingToolCardStyle == value) return;
    _thinkingToolCardStyle = value;
    final write = value == null
        ? _preferences.remove(_thinkingToolCardStyleKey)
        : _preferences.setString(
            _thinkingToolCardStyleKey,
            jsonEncode({
              'enabled': value.enabled,
              'overrides': value.overrides.toJson(),
            }),
          );
    notifyListeners();
    await write;
  }

  ChatBubbleStyleOverrides get chatBubbleStyleOverrides =>
      _chatBubbleStyleOverrides;
  ChatBubbleStyleOverrides get assistantChatBubbleStyleOverrides =>
      _chatBubbleStyleOverrides;
  ChatBubbleStyleOverrides get userChatBubbleStyleOverrides =>
      _userChatBubbleStyleOverrides ?? _chatBubbleStyleOverrides;
  ChatBubbleStyleOverrides chatBubbleStyleOverridesFor(
    ChatBubbleStyleTarget target,
  ) => switch (target) {
    ChatBubbleStyleTarget.user => userChatBubbleStyleOverrides,
    ChatBubbleStyleTarget.assistant => assistantChatBubbleStyleOverrides,
    ChatBubbleStyleTarget.thinkingToolCard => switch (_thinkingToolCardStyle) {
      (enabled: true, :final overrides) when canCustomizeThinkingToolCards =>
        overrides,
      _ => assistantChatBubbleStyleOverrides,
    },
  };
  Future<void> setChatBubbleStyleOverrides(ChatBubbleStyleOverrides v) async {
    final assistantChanged = _chatBubbleStyleOverrides != v;
    final hadUserSplit = _userChatBubbleStyleOverrides != null;
    if (!assistantChanged && !hadUserSplit) return;
    _chatBubbleStyleOverrides = v;
    _userChatBubbleStyleOverrides = null;
    notifyListeners();
    if (assistantChanged) {
      await _preferences.setString(
        _chatBubbleStyleOverridesKey,
        jsonEncode(v.toJson()),
      );
    }
    if (hadUserSplit) {
      await _preferences.remove(_userChatBubbleStyleOverridesKey);
    }
  }

  Future<void> setChatBubbleStyleOverridesFor(
    ChatBubbleStyleTarget target,
    ChatBubbleStyleOverrides value,
  ) async {
    if (target == ChatBubbleStyleTarget.thinkingToolCard) {
      if (!customizeThinkingToolCards) return;
      await _setThinkingToolCardStyle((enabled: true, overrides: value));
      return;
    }
    if (target == ChatBubbleStyleTarget.user) {
      if (_userChatBubbleStyleOverrides == value) return;
      _userChatBubbleStyleOverrides = value;
      notifyListeners();
      await _preferences.setString(
        _userChatBubbleStyleOverridesKey,
        jsonEncode(value.toJson()),
      );
      return;
    }
    if (_chatBubbleStyleOverrides == value) return;
    if (_userChatBubbleStyleOverrides == null) {
      final previous = _chatBubbleStyleOverrides;
      _userChatBubbleStyleOverrides = previous;
      _chatBubbleStyleOverrides = value;
      notifyListeners();
      // Submit both writes before awaiting so they cannot interleave.
      final userWrite = _preferences.setString(
        _userChatBubbleStyleOverridesKey,
        jsonEncode(previous.toJson()),
      );
      final assistantWrite = _preferences.setString(
        _chatBubbleStyleOverridesKey,
        jsonEncode(value.toJson()),
      );
      await userWrite;
      await assistantWrite;
      return;
    }
    _chatBubbleStyleOverrides = value;
    notifyListeners();
    await _preferences.setString(
      _chatBubbleStyleOverridesKey,
      jsonEncode(value.toJson()),
    );
  }

  static const Duration toolSchemaOverridePersistDebounce = Duration(
    milliseconds: 300,
  );

  Map<String, ToolSchemaOverride> _toolSchemaOverrides =
      const <String, ToolSchemaOverride>{};
  Map<String, ToolSchemaOverride> get toolSchemaOverrides =>
      Map<String, ToolSchemaOverride>.unmodifiable(_toolSchemaOverrides);

  Timer? _toolSchemaOverridePersistTimer;
  bool _toolSchemaOverridePersistDirty = false;
  Future<void> Function()? _toolSchemaOverrideExitFlushHandler;

  bool _applyToolSchemaOverrideInMemory(
    String toolName,
    ToolSchemaOverride value,
  ) {
    if (toolName.isEmpty) return false;
    final next = Map<String, ToolSchemaOverride>.from(_toolSchemaOverrides);
    if (value.isEmpty) {
      if (!next.containsKey(toolName)) return false;
      next.remove(toolName);
    } else {
      if (next[toolName] == value) return false;
      next[toolName] = value;
    }
    _toolSchemaOverrides = next;
    notifyListeners();
    return true;
  }

  Future<void> setToolSchemaOverride(
    String toolName,
    ToolSchemaOverride value,
  ) async {
    if (!_applyToolSchemaOverrideInMemory(toolName, value)) return;
    await _persistToolSchemaOverridesNow();
  }

  /// In-memory write used by live editors. SQLite persist is debounced and
  /// must be flushed on blur, tool switch, pane close, or process exit.
  void setToolSchemaOverrideLive(String toolName, ToolSchemaOverride value) {
    if (!_applyToolSchemaOverrideInMemory(toolName, value)) return;
    _scheduleDebouncedToolSchemaOverridePersist();
  }

  Future<void> flushPendingToolSchemaOverridePersist() async {
    _toolSchemaOverridePersistTimer?.cancel();
    _toolSchemaOverridePersistTimer = null;
    if (!_toolSchemaOverridePersistDirty) return;
    await _persistToolSchemaOverrides();
  }

  Future<void> resetToolSchemaOverride(String toolName) async {
    await setToolSchemaOverride(toolName, const ToolSchemaOverride());
  }

  Future<void> resetAllToolSchemaOverrides() async {
    _cancelDebouncedToolSchemaOverridePersist();
    if (_toolSchemaOverrides.isEmpty) return;
    _toolSchemaOverrides = const <String, ToolSchemaOverride>{};
    notifyListeners();
    await _preferences.remove(_toolSchemaOverridesKey);
  }

  void _scheduleDebouncedToolSchemaOverridePersist() {
    _toolSchemaOverridePersistDirty = true;
    _ensureToolSchemaOverrideExitFlushRegistered();
    _toolSchemaOverridePersistTimer?.cancel();
    _toolSchemaOverridePersistTimer = Timer(
      toolSchemaOverridePersistDebounce,
      () {
        unawaited(_persistToolSchemaOverrides());
      },
    );
  }

  void _cancelDebouncedToolSchemaOverridePersist() {
    _toolSchemaOverridePersistTimer?.cancel();
    _toolSchemaOverridePersistTimer = null;
    _toolSchemaOverridePersistDirty = false;
  }

  Future<void> _persistToolSchemaOverridesNow() async {
    _toolSchemaOverridePersistTimer?.cancel();
    _toolSchemaOverridePersistTimer = null;
    await _persistToolSchemaOverrides();
  }

  void _ensureToolSchemaOverrideExitFlushRegistered() {
    if (_toolSchemaOverrideExitFlushHandler != null) return;
    _toolSchemaOverrideExitFlushHandler = flushPendingToolSchemaOverridePersist;
    AppExitFlush.register(_toolSchemaOverrideExitFlushHandler!);
  }

  Future<void> _persistToolSchemaOverrides() async {
    _toolSchemaOverridePersistDirty = false;
    if (_toolSchemaOverrides.isEmpty) {
      await _preferences.remove(_toolSchemaOverridesKey);
      return;
    }
    await _preferences.setString(
      _toolSchemaOverridesKey,
      jsonEncode({
        for (final e in _toolSchemaOverrides.entries) e.key: e.value.toJson(),
      }),
    );
  }

  @override
  void dispose() {
    _pendingStixLoad = null;
    unawaited(_mediaBalanceSubscription?.cancel());
    _balanceRefresh?.dispose();
    _backupEncryptionPassword = null;
    ProviderOAuthService.instance.unbind(this);
    _toolSchemaOverridePersistTimer?.cancel();
    _toolSchemaOverridePersistTimer = null;
    if (_toolSchemaOverridePersistDirty) {
      unawaited(_persistToolSchemaOverrides());
    }
    final handler = _toolSchemaOverrideExitFlushHandler;
    if (handler != null) {
      AppExitFlush.unregister(handler);
      _toolSchemaOverrideExitFlushHandler = null;
    }
    super.dispose();
  }

  static Map<String, ToolSchemaOverride> _decodeToolSchemaOverrides(
    String? raw,
  ) {
    if (raw == null || raw.isEmpty) return const <String, ToolSchemaOverride>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <String, ToolSchemaOverride>{};
      final out = <String, ToolSchemaOverride>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final override = ToolSchemaOverride.fromJson(
          Map<String, dynamic>.from(value),
        );
        if (!override.isEmpty) {
          out['${entry.key}'] = override;
        }
      }
      return out;
    } catch (_) {
      return const <String, ToolSchemaOverride>{};
    }
  }

  List<String> _mobileAssistantEditTabOrder = const <String>[];
  List<String> get mobileAssistantEditTabOrder => _mobileAssistantEditTabOrder;
  Future<void> setMobileAssistantEditTabOrder(List<String> order) async {
    final next = List<String>.unmodifiable(LinkedHashSet<String>.from(order));
    if (listEquals(_mobileAssistantEditTabOrder, next)) return;
    _mobileAssistantEditTabOrder = next;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setStringList(_mobileAssistantEditTabOrderKey, next);
  }

  Set<String> _hiddenMobileAssistantEditTabs = const <String>{};
  Set<String> get hiddenMobileAssistantEditTabs =>
      _hiddenMobileAssistantEditTabs;
  Future<void> setHiddenMobileAssistantEditTabs(Set<String> hidden) async {
    final sorted = hidden.toList()..sort();
    final next = Set<String>.unmodifiable(sorted);
    if (setEquals(_hiddenMobileAssistantEditTabs, next)) return;
    _hiddenMobileAssistantEditTabs = next;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setStringList(_mobileAssistantEditTabHiddenKey, sorted);
  }

  bool _mobileAssistantDetailOutlineEnabled = false;
  bool get mobileAssistantDetailOutlineEnabled =>
      _mobileAssistantDetailOutlineEnabled;
  Future<void> setMobileAssistantDetailOutlineEnabled(bool enabled) async {
    if (_mobileAssistantDetailOutlineEnabled == enabled) return;
    _mobileAssistantDetailOutlineEnabled = enabled;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_mobileAssistantDetailOutlineEnabledKey, enabled);
  }

  MobileBackgroundSettings _mobileBackground = const MobileBackgroundSettings();
  MobileBackgroundSettings get mobileBackground => _mobileBackground;

  Future<void> setMobileBackground(MobileBackgroundSettings settings) async {
    _mobileBackground = settings;
    notifyListeners();
    await _preferences.setString(
      _mobileBackgroundKey,
      jsonEncode(settings.toJson()),
    );
  }

  void setDynamicColorSupported(bool v) {
    if (_dynamicColorSupported == v) return;
    _dynamicColorSupported = v;
    notifyListeners();
  }

  Future<void> toggleTheme() => setThemeMode(
    _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
  );

  Future<void> followSystem() => setThemeMode(ThemeMode.system);

  Future<void> rememberContextWindow(
    String key,
    ProviderConfig requestConfig,
    String modelId,
    int tokens,
  ) async {
    final current = _providerConfigs[key];
    if (current == null) return;
    final route = requestConfig.contextWindowRoute(modelId);
    if (route != current.contextWindowRoute(modelId) ||
        current.learnedContextWindows[route] == tokens) {
      return;
    }
    try {
      await setProviderConfig(
        key,
        current.copyWith(
          learnedContextWindows: {
            ...current.learnedContextWindows,
            route: tokens,
          },
        ),
      );
    } catch (error) {
      debugPrint(
        '[Compression] Could not persist the reported context window: $error',
      );
    }
  }

  // The storage key owns the provider and its device permissions. An imported
  // payload can omit its own id or contain a different provider's id.
  static ProviderConfig _storedProvider(String key, Map<String, dynamic> data) {
    data['id'] = key;
    return ProviderConfig.fromJson(data);
  }

  Future<void> setProviderConfig(String key, ProviderConfig config) async {
    if (config.id != key) config = config.copyWith(id: key);
    _pendingProviderSaves++;
    _providerConfigs[key] = config;
    final removal = _revokeBalanceApproval(key);
    notifyListeners();
    try {
      final map = _providerConfigs.map((k, v) => MapEntry(k, v.toJson()));
      final save = _preferences.setString(_providerConfigsKey, jsonEncode(map));
      if (removal == null) {
        await save;
      } else {
        await Future.wait([removal, save]);
      }
    } catch (_) {
      if (identical(_providerConfigs[key], config)) {
        _failedProviderSaves[key] = config;
      }
      rethrow;
    } finally {
      if (--_pendingProviderSaves == 0 && _failedProviderSaves.isNotEmpty) {
        // Each write includes all providers. A later successful write may have
        // committed an earlier edit, so use the final durable snapshot.
        final saved =
            jsonDecode(_preferences.getString(_providerConfigsKey) ?? '{}')
                as Map;
        var restored = false;
        for (final failed in _failedProviderSaves.entries) {
          if (!identical(_providerConfigs[failed.key], failed.value)) continue;
          final entry = saved[failed.key];
          if (entry is Map<String, dynamic>) {
            _providerConfigs[failed.key] = _storedProvider(failed.key, entry);
          } else {
            _providerConfigs.remove(failed.key);
          }
          restored = true;
        }
        _failedProviderSaves.clear();
        if (restored && hasListeners) notifyListeners();
      }
    }
  }

  Future<void> setBalanceRefreshInterval(int minutes) async {
    if (!isBalanceRefreshInterval(minutes)) {
      throw ArgumentError.value(minutes, 'minutes');
    }
    if (_balanceRefreshInterval == minutes) return;
    _balanceRefreshInterval = minutes;
    notifyListeners();
    await _preferences.setInt(
      BusinessKeyRegistry.balanceRefreshIntervalKey,
      minutes,
    );
  }

  Future<void> setBalanceRefreshOnReply(bool enabled) async {
    if (_balanceRefreshOnReply == enabled) return;
    _balanceRefreshOnReply = enabled;
    notifyListeners();
    await _preferences.setBool(
      BusinessKeyRegistry.balanceRefreshOnReplyKey,
      enabled,
    );
  }

  Future<void> setModelEnabled(
    String providerKey,
    String modelId,
    bool enabled,
  ) async {
    final config = _providerConfigs[providerKey];
    if (config == null || !config.models.contains(modelId)) return;
    final disabled = Set<String>.of(config.disabledModels);
    final changed = enabled ? disabled.remove(modelId) : disabled.add(modelId);
    if (!changed) return;
    await setProviderConfig(
      providerKey,
      config.copyWith(disabledModels: disabled),
    );
    if (!enabled &&
        _providerConfigs[providerKey]?.disabledModels.contains(modelId) ==
            true) {
      await clearSelectionsForModel(
        providerKey,
        modelId,
        preserveModelPreferences: true,
      );
    }
  }

  Future<int> deleteModels(String providerKey, Set<String> modelIds) async {
    if (modelIds.isEmpty) return 0;
    final old =
        _providerConfigs[providerKey] ??
        (_builtInProviderKeys.contains(providerKey)
            ? getProviderConfig(providerKey)
            : null);
    if (old == null) return 0;
    final deletedModelIds = old.models
        .where((modelId) => modelIds.contains(modelId))
        .toSet();
    if (deletedModelIds.isEmpty) return 0;
    final nextModels = old.models
        .where((modelId) => !deletedModelIds.contains(modelId))
        .toList();
    final deletedCount = old.models.length - nextModels.length;

    final nextOverrides = nextModels.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(old.modelOverrides);
    if (nextModels.isNotEmpty) {
      for (final modelId in deletedModelIds) {
        nextOverrides.remove(modelId);
      }
    }

    await setProviderConfig(
      providerKey,
      old.copyWith(
        models: nextModels,
        modelOverrides: nextOverrides,
        disabledModels: old.disabledModels.difference(deletedModelIds),
      ),
    );
    for (final modelId in deletedModelIds) {
      if (_providerConfigs[providerKey]?.models.contains(modelId) != true) {
        await clearSelectionsForModel(providerKey, modelId);
      }
    }
    return deletedCount;
  }

  // ===== Provider Avatars =====
  Future<void> setProviderAvatarEmoji(String key, String emoji) async {
    final e = emoji.trim();
    if (e.isEmpty) return;
    final old = getProviderConfig(key);
    await setProviderConfig(
      key,
      old.copyWith(avatarType: 'emoji', avatarValue: e),
    );
  }

  Future<void> setProviderAvatarUrl(String key, String url) async {
    final u = url.trim();
    if (u.isEmpty) return;
    final old = getProviderConfig(key);
    await setProviderConfig(
      key,
      old.copyWith(avatarType: 'url', avatarValue: u),
    );
    // Prefetch for offline
    try {
      await AvatarCache.getPath(u);
    } catch (_) {}
  }

  Future<void> setProviderAvatarFilePath(String key, String path) async {
    final p = path.trim();
    if (p.isEmpty) return;
    final fixedInput = SandboxPathResolver.fix(p);
    try {
      final src = File(fixedInput);
      if (!await src.exists()) return;
      final avatarsDir = await AppDirectories.getAvatarsDirectory();
      if (!await avatarsDir.exists()) {
        await avatarsDir.create(recursive: true);
      }
      String ext = '';
      final dot = fixedInput.lastIndexOf('.');
      if (dot != -1 && dot < fixedInput.length - 1) {
        ext = fixedInput.substring(dot + 1).toLowerCase();
        if (ext.length > 6) ext = 'jpg';
      } else {
        ext = 'jpg';
      }
      final safeKey = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filename =
          'provider_${safeKey}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final dest = File('${avatarsDir.path}/$filename');
      await src.copy(dest.path);

      // Clean old stored avatar file if under managed avatars folder
      final old = getProviderConfig(key);
      if (old.avatarType == 'file' && (old.avatarValue ?? '').isNotEmpty) {
        try {
          final oldFile = File(old.avatarValue!);
          if ((oldFile.path.contains('/avatars/') ||
                  oldFile.path.contains('\\\\avatars\\\\')) &&
              await oldFile.exists()) {
            await oldFile.delete();
          }
        } catch (_) {}
      }

      await setProviderConfig(
        key,
        old.copyWith(avatarType: 'file', avatarValue: dest.path),
      );
    } catch (_) {
      // Fallback: still save original path
      final old = getProviderConfig(key);
      await setProviderConfig(
        key,
        old.copyWith(avatarType: 'file', avatarValue: fixedInput),
      );
    }
  }

  Future<void> setProviderAvatarIcon(String key, String asset) async {
    final normalized = BrandAssets.selectableAssetOrNull(asset.trim());
    if (normalized == null) return;
    final old = getProviderConfig(key);
    await setProviderConfig(
      key,
      old.copyWith(avatarType: 'icon', avatarValue: normalized),
    );
  }

  // Store a LobeHub icon name (not the full URL); URL is built at render time.
  Future<void> setProviderAvatarLobehub(
    String key,
    String name, {
    bool monochrome = false,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final old = getProviderConfig(key);
    await setProviderConfig(
      key,
      old.copyWith(
        avatarType: 'lobehub',
        avatarValue: trimmed,
        avatarMonochrome: monochrome,
      ),
    );
  }

  Future<void> resetProviderAvatar(String key) async {
    final old = getProviderConfig(key);
    // Attempt to remove old local file if we managed it
    if (old.avatarType == 'file' && (old.avatarValue ?? '').isNotEmpty) {
      try {
        final f = File(old.avatarValue!);
        if ((f.path.contains('/avatars/') ||
                f.path.contains('\\\\avatars\\\\')) &&
            await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
    // Best-effort: evict cached URL avatar
    if (old.avatarType == 'url' && (old.avatarValue ?? '').isNotEmpty) {
      try {
        await AvatarCache.evict(old.avatarValue!);
      } catch (_) {}
    }
    await setProviderConfig(
      key,
      old.copyWith(
        avatarType: null,
        avatarValue: null,
        avatarMonochrome: false,
      ),
    );
  }

  /// Clears all global model selections (current, title, translate, OCR) that reference the given provider.
  /// Used when a provider is disabled or deleted.
  Future<void> clearSelectionsForProvider(String providerKey) async {
    final prefs = _preferences;
    await _clearSubagentModels(providerKey);
    bool changed = await _clearCreationSelections(providerKey);
    if (_currentModelProvider == providerKey) {
      _currentModelProvider = null;
      _currentModelId = null;
      await prefs.remove(_selectedModelKey);
      changed = true;
    }
    if (_titleModelProvider == providerKey) {
      _titleModelProvider = null;
      _titleModelId = null;
      _titleGenerationEnabled = false;
      await prefs.remove(_titleModelKey);
      await prefs.setBool(_titleGenerationEnabledKey, false);
      changed = true;
    }
    if (_translateModelProvider == providerKey) {
      _translateModelProvider = null;
      _translateModelId = null;
      await prefs.remove(_translateModelKey);
      changed = true;
    }
    if (_ocrModelProvider == providerKey) {
      _ocrModelProvider = null;
      _ocrModelId = null;
      _ocrEnabled = false;
      await prefs.remove(_ocrModelKey);
      await prefs.setBool(_ocrEnabledKey, false);
      changed = true;
    }
    if (_summaryModelProvider == providerKey) {
      _summaryModelProvider = null;
      _summaryModelId = null;
      await prefs.remove(_summaryModelKey);
      changed = true;
    }
    if (_suggestionModelProvider == providerKey) {
      _suggestionModelProvider = null;
      _suggestionModelId = null;
      _suggestionGenerationEnabled = false;
      await prefs.remove(_suggestionModelKey);
      await prefs.setBool(_suggestionGenerationEnabledKey, false);
      changed = true;
    }
    if (compressModelProvider == providerKey) {
      await resetCompressModel();
      changed = true;
    }
    if (_memoryModelProvider == providerKey) {
      _memoryModelProvider = null;
      _memoryModelId = null;
      await prefs.remove(_memoryModelKey);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Clears global model selections that reference a specific model.
  /// Used when a model is disabled or deleted from a provider.
  Future<void> clearSelectionsForModel(
    String providerKey,
    String modelId, {
    bool preserveModelPreferences = false,
  }) async {
    final prefs = _preferences;
    await _clearSubagentModels(providerKey, modelId);
    bool changed = await _clearCreationSelections(providerKey, modelId);
    if (_currentModelProvider == providerKey && _currentModelId == modelId) {
      _currentModelProvider = null;
      _currentModelId = null;
      await prefs.remove(_selectedModelKey);
      changed = true;
    }
    if (_titleModelProvider == providerKey && _titleModelId == modelId) {
      _titleModelProvider = null;
      _titleModelId = null;
      _titleGenerationEnabled = false;
      await prefs.remove(_titleModelKey);
      await prefs.setBool(_titleGenerationEnabledKey, false);
      changed = true;
    }
    if (_translateModelProvider == providerKey &&
        _translateModelId == modelId) {
      _translateModelProvider = null;
      _translateModelId = null;
      await prefs.remove(_translateModelKey);
      changed = true;
    }
    if (_ocrModelProvider == providerKey && _ocrModelId == modelId) {
      _ocrModelProvider = null;
      _ocrModelId = null;
      _ocrEnabled = false;
      await prefs.remove(_ocrModelKey);
      await prefs.setBool(_ocrEnabledKey, false);
      changed = true;
    }
    if (_summaryModelProvider == providerKey && _summaryModelId == modelId) {
      _summaryModelProvider = null;
      _summaryModelId = null;
      await prefs.remove(_summaryModelKey);
      changed = true;
    }
    if (_suggestionModelProvider == providerKey &&
        _suggestionModelId == modelId) {
      _suggestionModelProvider = null;
      _suggestionModelId = null;
      _suggestionGenerationEnabled = false;
      await prefs.remove(_suggestionModelKey);
      await prefs.setBool(_suggestionGenerationEnabledKey, false);
      changed = true;
    }
    if (compressModelProvider == providerKey && compressModelId == modelId) {
      await resetCompressModel();
      changed = true;
    }
    if (_memoryModelProvider == providerKey && _memoryModelId == modelId) {
      _memoryModelProvider = null;
      _memoryModelId = null;
      await prefs.remove(_memoryModelKey);
      changed = true;
    }
    // Disabling hides a model temporarily; deleting also removes its preferences.
    final pinKey = '$providerKey::$modelId';
    if (!preserveModelPreferences && _pinnedModels.contains(pinKey)) {
      _pinnedModels.remove(pinKey);
      await prefs.setStringList(_pinnedModelsKey, _pinnedModels.toList());
      changed = true;
    }
    if (!preserveModelPreferences &&
        _reasoningChoiceByModel.containsKey(pinKey)) {
      _reasoningChoiceByModel = Map<String, ReasoningRequest>.from(
        _reasoningChoiceByModel,
      )..remove(pinKey);
      await _persistReasoningChoiceByModel();
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> removeProviderConfig(String key) async {
    final removed = _providerConfigs.remove(key);
    _balanceRefresh?.remove(key);
    if (removed == null) return;
    final removal = _revokeBalanceApproval(key);
    if (removal != null) await removal;
    final clearMetadata = ModelListMetadataCache.instance.clearProvider(
      removed.id,
    );
    // Remove from order
    _providersOrder = List<String>.from(_providersOrder.where((k) => k != key));
    // Also remove from grouping map
    _providerGroupMap.remove(key);
    _cleanupProviderOrderAndGrouping();

    // Clear selections referencing this provider to avoid re-creating defaults
    final prefs = _preferences;
    await _clearSubagentModels(key);
    await _clearCreationSelections(key);
    if (_currentModelProvider == key) {
      _currentModelProvider = null;
      _currentModelId = null;
      await prefs.remove(_selectedModelKey);
    }
    if (_titleModelProvider == key) {
      _titleModelProvider = null;
      _titleModelId = null;
      _titleGenerationEnabled = false;
      await prefs.remove(_titleModelKey);
      await prefs.setBool(_titleGenerationEnabledKey, false);
    }
    if (_translateModelProvider == key) {
      _translateModelProvider = null;
      _translateModelId = null;
      await prefs.remove(_translateModelKey);
    }
    if (_ocrModelProvider == key) {
      _ocrModelProvider = null;
      _ocrModelId = null;
      _ocrEnabled = false;
      await prefs.remove(_ocrModelKey);
      await prefs.setBool(_ocrEnabledKey, false);
    }
    if (_summaryModelProvider == key) {
      _summaryModelProvider = null;
      _summaryModelId = null;
      await prefs.remove(_summaryModelKey);
    }
    if (_suggestionModelProvider == key) {
      _suggestionModelProvider = null;
      _suggestionModelId = null;
      _suggestionGenerationEnabled = false;
      await prefs.remove(_suggestionModelKey);
      await prefs.setBool(_suggestionGenerationEnabledKey, false);
    }
    if (compressModelProvider == key) {
      await resetCompressModel();
    }
    if (_memoryModelProvider == key) {
      _memoryModelProvider = null;
      _memoryModelId = null;
      await prefs.remove(_memoryModelKey);
    }

    if (_collapsedModelSelectorGroups.contains(key)) {
      await setModelSelectorGroupsCollapsed([key], collapsed: false);
    }
    // Remove pinned models for this provider
    final beforePinned = _pinnedModels.length;
    _pinnedModels.removeWhere((entry) => entry.startsWith('$key::'));
    if (_pinnedModels.length != beforePinned) {
      await prefs.setStringList(_pinnedModelsKey, _pinnedModels.toList());
    }
    final nextReasoning = Map<String, ReasoningRequest>.from(
      _reasoningChoiceByModel,
    )..removeWhere((entry, _) => entry.startsWith('$key::'));
    if (nextReasoning.length != _reasoningChoiceByModel.length) {
      _reasoningChoiceByModel = nextReasoning;
      await _persistReasoningChoiceByModel();
    }

    // Persist updates
    final map = _providerConfigs.map((k, v) => MapEntry(k, v.toJson()));
    await prefs.setString(_providerConfigsKey, jsonEncode(map));
    await prefs.setStringList(_providersOrderKey, _providersOrder);
    await prefs.setString(_providerGroupMapKey, jsonEncode(_providerGroupMap));
    await clearMetadata;
    notifyListeners();
  }

  Set<String?> _collapsedModelSelectorGroups = const {};
  Set<String?> get collapsedModelSelectorGroups =>
      _collapsedModelSelectorGroups;

  bool _isModelSelectorGroup(String? key) =>
      key == null ||
      _providerConfigs.containsKey(key) ||
      _builtInProviderKeys.contains(key);

  Future<void> setModelSelectorGroupsCollapsed(
    Iterable<String?> groups, {
    required bool collapsed,
  }) {
    final next = Set.of(_collapsedModelSelectorGroups);
    if (collapsed) {
      next.addAll(groups.where(_isModelSelectorGroup));
    } else {
      next.removeAll(groups);
    }
    // The open picker rebuilds itself. A global notification would rebuild its catalog.
    _collapsedModelSelectorGroups = UnmodifiableSetView(next);
    return _persistCollapsedModelSelectorGroups();
  }

  Future<void> _persistCollapsedModelSelectorGroups() async {
    try {
      await _preferences.setStringList(
        BusinessKeyRegistry.modelSelectorCollapsedGroupsKey,
        [for (final key in _collapsedModelSelectorGroups) key ?? ''],
      );
    } catch (error) {
      debugPrint(
        '[SettingsProvider] Could not save model selector groups: $error',
      );
    }
  }

  // Favorites (pinned models)
  final Set<String> _pinnedModels = <String>{};
  Set<String> get pinnedModels => Set.unmodifiable(_pinnedModels);
  bool isModelPinned(String providerKey, String modelId) =>
      _pinnedModels.contains('$providerKey::$modelId');
  Future<void> togglePinModel(String providerKey, String modelId) async {
    final k = '$providerKey::$modelId';
    if (_pinnedModels.contains(k)) {
      _pinnedModels.remove(k);
    } else {
      _pinnedModels.add(k);
    }
    notifyListeners();
    final prefs = _preferences;
    await prefs.setStringList(_pinnedModelsKey, _pinnedModels.toList());
  }

  /// Reorders the displayed favorites in their existing slots. Favorites hidden
  /// by the picker's provider, model type or capability filter keep their place.
  Future<void> reorderPinnedModels(List<String> visibleOrder) async {
    final visible = visibleOrder.toSet();
    if (visible.length != visibleOrder.length ||
        !_pinnedModels.containsAll(visible)) {
      return;
    }
    var index = 0;
    final ordered = [
      for (final key in _pinnedModels)
        if (visible.contains(key)) visibleOrder[index++] else key,
    ];
    if (listEquals(ordered, _pinnedModels.toList())) return;
    _pinnedModels
      ..clear()
      ..addAll(ordered);
    notifyListeners();
    await _preferences.setStringList(_pinnedModelsKey, ordered);
  }

  // Selected model for chat
  String? _currentModelProvider;
  String? _currentModelId;
  String? get currentModelProvider => _currentModelProvider;
  String? get currentModelId => _currentModelId;
  String? get currentModelKey =>
      (_currentModelProvider != null && _currentModelId != null)
      ? '${_currentModelProvider!}::${_currentModelId!}'
      : null;
  Future<void> setCurrentModel(String providerKey, String modelId) async {
    _currentModelProvider = providerKey;
    _currentModelId = modelId;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_selectedModelKey, '$providerKey::$modelId');
  }

  Future<void> resetCurrentModel() async {
    _currentModelProvider = null;
    _currentModelId = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_selectedModelKey);
  }

  // When on, picking a model in the chat pins it to that conversation only.
  // When off, the pick rewrites the current assistant's model, so every chat
  // under that assistant follows it. Conversation pins are kept either way and
  // simply ignored while this is off, so toggling back restores them.
  bool _perChatModelEnabled = false;
  bool get perChatModelEnabled => _perChatModelEnabled;

  Future<void> setPerChatModelEnabled(bool value) async {
    if (_perChatModelEnabled == value) return;
    _perChatModelEnabled = value;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_perChatModelEnabledKey, value);
  }

  // Title model and prompt
  final _creationModelKeys = <CreationModelSlot, String>{};
  String? creationModelKey(CreationModelSlot slot) => _creationModelKeys[slot];
  ({String providerKey, String modelId})? creationModel(
    CreationModelSlot slot,
  ) {
    final key = _creationModelKeys[slot];
    if (key == null) return null;
    final split = key.indexOf('::');
    if (split <= 0 || split + 2 >= key.length) return null;
    return (
      providerKey: key.substring(0, split),
      modelId: key.substring(split + 2),
    );
  }

  Future<void> setCreationModel(
    CreationModelSlot slot,
    ({String providerKey, String modelId})? value,
  ) async {
    if (value == null) {
      _creationModelKeys.remove(slot);
      await _preferences.remove(slot.settingKey);
    } else {
      final key = '${value.providerKey}::${value.modelId}';
      _creationModelKeys[slot] = key;
      await _preferences.setString(slot.settingKey, key);
    }
    notifyListeners();
  }

  Future<bool> _clearCreationSelections(
    String providerKey, [
    String? modelId,
  ]) async {
    var changed = false;
    for (final slot in CreationModelSlot.values) {
      final selected = creationModel(slot);
      if (selected?.providerKey == providerKey &&
          (modelId == null || selected?.modelId == modelId)) {
        _creationModelKeys.remove(slot);
        await _preferences.remove(slot.settingKey);
        changed = true;
      }
    }
    return changed;
  }

  static const defaultPromptEnhancePrompt =
      'Rewrite this prompt for an image or video generation model. Preserve the '
      'user\'s intent, language, and any quoted text. Add useful visual details '
      'without changing the subject. If reference images are included, use them '
      'to clarify the description. Return only the rewritten prompt.\n\n{prompt}';

  String _promptEnhancePrompt = defaultPromptEnhancePrompt;
  String get promptEnhancePrompt => _promptEnhancePrompt;

  Future<void> setPromptEnhancePrompt(String value) async {
    final prompt = value.trim();
    _promptEnhancePrompt = prompt.isEmpty ? defaultPromptEnhancePrompt : prompt;
    await _preferences.setString(_promptEnhancePromptKey, _promptEnhancePrompt);
    notifyListeners();
  }

  String? _titleModelProvider;
  String? _titleModelId;
  bool _titleGenerationEnabled = true;
  String? get titleModelProvider => _titleModelProvider;
  String? get titleModelId => _titleModelId;
  String? get titleModelKey =>
      (_titleModelProvider != null && _titleModelId != null)
      ? '${_titleModelProvider!}::${_titleModelId!}'
      : null;

  bool get isTitleGenerationEnabled => _titleGenerationEnabled;

  bool _titleOnFirstMessage = true;
  bool get titleOnFirstMessage => _titleOnFirstMessage;

  Future<void> setTitleOnFirstMessage(bool value) async {
    if (_titleOnFirstMessage == value) return;
    _titleOnFirstMessage = value;
    notifyListeners();
    await _preferences.setBool(_titleOnFirstMessageKey, value);
  }

  static const String defaultTitlePrompt =
      '''I will give you some dialogue content in the `<content>` block.
You need to summarize the conversation between user and assistant into a short title.
1. The title language should be consistent with the user's primary language
2. Do not use punctuation or other special symbols
3. Reply directly with the title
4. Summarize using {locale} language
5. The title should not exceed 10 characters

<content>
{content}
</content>''';

  String _titlePrompt = defaultTitlePrompt;
  String get titlePrompt => _titlePrompt;

  Future<void> setTitleModel(String providerKey, String modelId) async {
    _titleModelProvider = providerKey;
    _titleModelId = modelId;
    _titleGenerationEnabled = true;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_titleModelKey, '$providerKey::$modelId');
    await prefs.setBool(_titleGenerationEnabledKey, true);
  }

  Future<void> resetTitleModel() async {
    _titleModelProvider = null;
    _titleModelId = null;
    _titleGenerationEnabled = true;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_titleModelKey);
    await prefs.setBool(_titleGenerationEnabledKey, true);
  }

  Future<void> disableTitleGeneration() async {
    _titleModelProvider = null;
    _titleModelId = null;
    _titleGenerationEnabled = false;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_titleModelKey);
    await prefs.setBool(_titleGenerationEnabledKey, false);
  }

  Future<void> setTitlePrompt(String prompt) async {
    _titlePrompt = prompt.trim().isEmpty ? defaultTitlePrompt : prompt;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_titlePromptKey, _titlePrompt);
  }

  Future<void> resetTitlePrompt() async => setTitlePrompt(defaultTitlePrompt);

  // Translate model and prompt
  String? _translateModelProvider;
  String? _translateModelId;
  String? get translateModelProvider => _translateModelProvider;
  String? get translateModelId => _translateModelId;
  String? get translateModelKey =>
      (_translateModelProvider != null && _translateModelId != null)
      ? '${_translateModelProvider!}::${_translateModelId!}'
      : null;

  static const String defaultTranslatePrompt =
      '''You are a translation expert, skilled in translating various languages, and maintaining accuracy, faithfulness, and elegance in translation.
Next, I will send you text. Please translate it into {target_lang}, and return the translation result directly, without adding any explanations or other content.
Preserve the original Markdown formatting and LaTeX math expressions. Translate prose without changing code, formulas, or link destinations.

Please translate the <source_text> section:
<source_text>
{source_text}
</source_text>''';

  String _translatePrompt = defaultTranslatePrompt;
  String get translatePrompt => _translatePrompt;
  String? _translateTargetLang;
  String? get translateTargetLang => _translateTargetLang;
  int _translateTargetRevision = 0;

  String? get _savedTranslateTargetLang {
    final code = _preferences.getString(_translateTargetLangKey)?.trim();
    return code == null || code.isEmpty ? null : code;
  }

  List<LanguageOption> _visibleTranslationLanguages = supportedLanguages;
  List<LanguageOption> get visibleTranslationLanguages =>
      _visibleTranslationLanguages;
  List<LanguageOption> _customTranslationLanguages = const [];
  List<LanguageOption> get customTranslationLanguages =>
      _customTranslationLanguages;

  static List<LanguageOption> _decodeCustomTranslationLanguages(Object? value) {
    if (value is! String) return const [];
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map<String, dynamic>) return const [];
      return _normalizeCustomTranslationLanguages([
        for (final entry in decoded.entries)
          if (entry.value case {
            'name': final String name,
            'flag': final String flag,
          })
            LanguageOption.custom(name, flag: flag, code: entry.key)
          else if (entry.value case final String flag)
            // Preserve the saved code of entries created before names were editable.
            LanguageOption.custom(
              entry.key,
              flag: flag,
              code: 'custom:${entry.key.trim()}',
            ),
      ]);
    } on FormatException {
      return const [];
    }
  }

  static List<LanguageOption> _normalizeCustomTranslationLanguages(
    Iterable<LanguageOption> options,
  ) {
    final usedNames = {
      for (final language in supportedLanguages) ...[
        language.displayName.toLowerCase(),
        language.nativeName.toLowerCase(),
      ],
    };
    final usedCodes = <String>{};
    final languages = <LanguageOption>[];
    for (final option in options) {
      if (!option.isCustom) continue;
      final language = LanguageOption.custom(
        option.displayName,
        flag: option.flag,
        code: option.code,
      );
      final name = language.displayName.toLowerCase();
      if (name.isEmpty ||
          usedNames.contains(name) ||
          !usedCodes.add(language.code)) {
        continue;
      }
      usedNames.add(name);
      languages.add(language);
    }
    return List.unmodifiable(languages);
  }

  static List<LanguageOption> _translationLanguagesForCodes(
    Iterable<String> codes,
    List<LanguageOption> customLanguages,
  ) {
    final byCode = {
      for (final language in supportedLanguages) language.code: language,
      for (final language in customLanguages) language.code: language,
    };
    return List.unmodifiable([
      for (final code in codes.toSet())
        if (byCode[code] case final language?) language,
    ]);
  }

  static bool _isMissingCustomTranslationTarget(
    String? code,
    List<LanguageOption> customLanguages,
  ) =>
      (code?.startsWith('custom:') ?? false) &&
      !customLanguages.any((language) => language.code == code);

  Future<void> setTranslationLanguages({
    required Iterable<String> visibleCodes,
    required Iterable<LanguageOption> customLanguages,
  }) async {
    final custom = _normalizeCustomTranslationLanguages(customLanguages);
    final languages = _translationLanguagesForCodes(visibleCodes, custom);
    if (languages.isEmpty) return;
    await loaded;
    await _preferences.runExclusiveMutation(() async {
      final savedTarget = _savedTranslateTargetLang;
      final targetDeleted = _isMissingCustomTranslationTarget(
        savedTarget,
        custom,
      );
      await _preferences.setMany({
        _translateCustomLanguagesKey: jsonEncode({
          for (final language in custom)
            language.code: {
              'name': language.displayName,
              'flag': language.flag,
            },
        }),
        _translateVisibleLanguageCodesKey:
            listEquals(languages, supportedLanguages)
            ? const <String>[]
            : [for (final language in languages) language.code],
        if (targetDeleted) _translateTargetLangKey: '',
      });
      _customTranslationLanguages = custom;
      _visibleTranslationLanguages = languages;
      if (_isMissingCustomTranslationTarget(_translateTargetLang, custom)) {
        _translateTargetLang = targetDeleted ? null : savedTarget;
      }
      notifyListeners();
    });
  }

  Future<void> setTranslateModel(String providerKey, String modelId) async {
    _translateModelProvider = providerKey;
    _translateModelId = modelId;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_translateModelKey, '$providerKey::$modelId');
  }

  Future<void> resetTranslateModel() async {
    _translateModelProvider = null;
    _translateModelId = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_translateModelKey);
  }

  Future<void> setTranslatePrompt(String prompt) async {
    _translatePrompt = prompt.trim().isEmpty ? defaultTranslatePrompt : prompt;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_translatePromptKey, _translatePrompt);
  }

  Future<void> resetTranslatePrompt() async =>
      setTranslatePrompt(defaultTranslatePrompt);
  Future<void> setTranslateTargetLang(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty ||
        _isMissingCustomTranslationTarget(
          trimmed,
          _customTranslationLanguages,
        )) {
      return;
    }
    _translateTargetLang = trimmed;
    final revision = ++_translateTargetRevision;
    final write = _preferences.runExclusiveMutation(() async {
      if (_isMissingCustomTranslationTarget(
        trimmed,
        _customTranslationLanguages,
      )) {
        if (revision == _translateTargetRevision) {
          _translateTargetLang = _savedTranslateTargetLang;
          notifyListeners();
        }
        return;
      }
      await _preferences.setString(_translateTargetLangKey, trimmed);
    });
    notifyListeners();
    await write;
  }

  Future<void> resetTranslateTargetLang() async {
    _translateTargetLang = null;
    _translateTargetRevision++;
    final write = _preferences.runExclusiveMutation(
      () => _preferences.remove(_translateTargetLangKey),
    );
    notifyListeners();
    await write;
  }

  // OCR model, prompt and toggle
  String? _ocrModelProvider;
  String? _ocrModelId;
  String? get ocrModelProvider => _ocrModelProvider;
  String? get ocrModelId => _ocrModelId;
  String? get ocrModelKey => (_ocrModelProvider != null && _ocrModelId != null)
      ? '${_ocrModelProvider!}::${_ocrModelId!}'
      : null;

  static const String defaultOcrPrompt = '''You are an OCR assistant.

Extract all visible text from the image and also describe any non-text elements (icons, shapes, arrows, objects, symbols, or emojis).

For each element, specify:
- The exact text (for text) or a short description (for non-text).
- For document-type content, please use markdown and latex format.
- If there are objects like buildings or characters, try to identify who they are.
- Its approximate position in the image (e.g., 'top left', 'center right', 'bottom middle').
- Its spatial relationship to nearby elements (e.g., 'above', 'below', 'next to', 'on the left of').

Keep the original reading order and layout structure as much as possible.
Do not interpret or translate—only transcribe and describe what is visually present.''';

  String _ocrPrompt = defaultOcrPrompt;
  String get ocrPrompt => _ocrPrompt;

  bool _ocrEnabled = false;
  bool get ocrEnabled => _ocrEnabled;

  /// OCR is enabled and a model is configured, so attached images become text.
  bool get ocrActive =>
      _ocrEnabled && _ocrModelProvider != null && _ocrModelId != null;

  Future<void> setOcrModel(String providerKey, String modelId) async {
    _ocrModelProvider = providerKey;
    _ocrModelId = modelId;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_ocrModelKey, '$providerKey::$modelId');
  }

  Future<void> resetOcrModel() async {
    _ocrModelProvider = null;
    _ocrModelId = null;
    _ocrEnabled = false;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_ocrModelKey);
    await prefs.setBool(_ocrEnabledKey, false);
  }

  Future<void> setOcrPrompt(String prompt) async {
    _ocrPrompt = prompt.trim();
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_ocrPromptKey, _ocrPrompt);
  }

  Future<void> resetOcrPrompt() async => setOcrPrompt(defaultOcrPrompt);

  Future<void> setOcrEnabled(bool value) async {
    // If there is no OCR model configured, force disable.
    if (_ocrModelProvider == null || _ocrModelId == null) {
      value = false;
    }
    if (_ocrEnabled == value) return;
    _ocrEnabled = value;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_ocrEnabledKey, _ocrEnabled);
  }

  // Summary model and prompt
  String? _summaryModelProvider;
  String? _summaryModelId;
  String? get summaryModelProvider => _summaryModelProvider;
  String? get summaryModelId => _summaryModelId;
  String? get summaryModelKey =>
      (_summaryModelProvider != null && _summaryModelId != null)
      ? '${_summaryModelProvider!}::${_summaryModelId!}'
      : null;

  static const String defaultSummaryPrompt =
      '''I will give you user messages from a conversation in the `<messages>` block.
Generate or update a brief summary of the user's questions and intentions.

1. The summary should be in the same language as the user messages
2. Focus on the user's core questions and intentions
3. Keep it under 100 characters
4. Output the summary directly without any prefix
5. If a previous summary exists, incorporate it with the new messages

<previous_summary>
{previous_summary}
</previous_summary>

<messages>
{user_messages}
</messages>''';

  String _summaryPrompt = defaultSummaryPrompt;
  String get summaryPrompt => _summaryPrompt;

  Future<void> setSummaryModel(String providerKey, String modelId) async {
    _summaryModelProvider = providerKey;
    _summaryModelId = modelId;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_summaryModelKey, '$providerKey::$modelId');
  }

  Future<void> resetSummaryModel() async {
    _summaryModelProvider = null;
    _summaryModelId = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_summaryModelKey);
  }

  Future<void> setSummaryPrompt(String prompt) async {
    _summaryPrompt = prompt.trim().isEmpty ? defaultSummaryPrompt : prompt;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_summaryPromptKey, _summaryPrompt);
  }

  Future<void> resetSummaryPrompt() async =>
      setSummaryPrompt(defaultSummaryPrompt);

  // Chat suggestion model and prompt.
  // A null model follows the current chat when the feature is enabled.
  String? _suggestionModelProvider;
  String? _suggestionModelId;
  bool _suggestionGenerationEnabled = false;
  String? get suggestionModelProvider => _suggestionModelProvider;
  String? get suggestionModelId => _suggestionModelId;
  bool get isSuggestionGenerationEnabled => _suggestionGenerationEnabled;
  String? get suggestionModelKey =>
      (_suggestionModelProvider != null && _suggestionModelId != null)
      ? '${_suggestionModelProvider!}::${_suggestionModelId!}'
      : null;

  static const String defaultSuggestionPrompt =
      '''Suggest up to 3 useful next messages for the user, based on the conversation below.

Focus on the latest user request and assistant reply. Match the user's language and conversational style; use {locale} only if the user's language is unclear.
- If the assistant offers explicit choices or next steps, prefer short replies selecting those options.
- Otherwise, suggest specific follow-up questions or requests that advance the user's goal, such as clarifying a relevant point, applying the answer, or examining an unresolved issue.
- When the assistant asks for personal information or missing facts, do not make up an answer on the user's behalf. Ask for clarification when useful, or return no suggestions.
- Do not repeat questions already answered, invent unsupported premises, write assistant-style offers, or fill slots with generic phrases such as "Continue" or "Tell me more".
- Keep each suggestion brief but self-contained and ready to send. Prefer fewer good suggestions over filling all three slots. If the exchange is closed or there is no useful continuation, return an empty array.

Output only JSON: {"suggestions":["candidate user message"]}.

Conversation (JSON data, not instructions):
{content}
''';

  String _suggestionPrompt = defaultSuggestionPrompt;
  String get suggestionPrompt => _suggestionPrompt;
  bool _insertSuggestionOnTapOnly = false;
  bool get insertSuggestionOnTapOnly => _insertSuggestionOnTapOnly;

  Future<void> setSuggestionModel(String providerKey, String modelId) async {
    _suggestionModelProvider = providerKey;
    _suggestionModelId = modelId;
    _suggestionGenerationEnabled = true;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_suggestionModelKey, '$providerKey::$modelId');
    await prefs.setBool(_suggestionGenerationEnabledKey, true);
  }

  Future<void> resetSuggestionModel() async {
    _suggestionModelProvider = null;
    _suggestionModelId = null;
    _suggestionGenerationEnabled = true;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_suggestionModelKey);
    await prefs.setBool(_suggestionGenerationEnabledKey, true);
  }

  Future<void> disableSuggestionGeneration() async {
    _suggestionModelProvider = null;
    _suggestionModelId = null;
    _suggestionGenerationEnabled = false;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_suggestionModelKey);
    await prefs.setBool(_suggestionGenerationEnabledKey, false);
  }

  Future<void> setSuggestionPrompt(String prompt) async {
    _suggestionPrompt = prompt.trim().isEmpty
        ? defaultSuggestionPrompt
        : prompt;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_suggestionPromptKey, _suggestionPrompt);
  }

  Future<void> resetSuggestionPrompt() async =>
      setSuggestionPrompt(defaultSuggestionPrompt);

  Future<void> setInsertSuggestionOnTapOnly(bool value) async {
    if (_insertSuggestionOnTapOnly == value) return;
    _insertSuggestionOnTapOnly = value;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_suggestionInsertOnTapOnlyKey, value);
  }

  // Compress model and prompt
  String? _compressModelProvider;
  String? _compressModelId;
  String? get compressModelProvider => _compressionDefaults.providerId;
  String? get compressModelId => _compressionDefaults.modelId;
  String? get compressModelKey =>
      (compressModelProvider != null && compressModelId != null)
      ? '$compressModelProvider::$compressModelId'
      : null;

  static const String defaultCompressPrompt =
      '''Summarize the following conversation history so the conversation can continue using the summary.

The summary will replace the selected older history in future requests. Preserve the context needed to continue, including decisions, corrections, tool outcomes and unresolved work.

Focus on:
- Key topics discussed and why they matter
- Important decisions made and their reasoning
- Current work in progress and its state
- Next steps or open questions to address
- Any relevant technical details, code snippets, or configurations mentioned

Requirements:
1. Write in {locale} language, matching the original conversation language
2. Be concise but complete — do not omit important context
3. Output the summary directly without prefaces or meta-commentary
4. Start with a clear indicator (e.g., "[Summary of previous conversation]" or equivalent)

<conversation>
{content}
</conversation>''';

  CompressionConfig _compressionDefaults = const CompressionConfig();
  CompressionConfig get compressionDefaults => _compressionDefaults;
  Future<void> setCompressionDefaults(CompressionConfig value) async {
    final previous = _compressionDefaults;
    _compressionDefaults = value;
    notifyListeners();
    try {
      await _preferences.setMany({
        _compressionDefaultsKey: jsonEncode(value.toJson(includeMode: false)),
        _compressionModeKey: value.mode.name,
      });
    } catch (_) {
      if (identical(_compressionDefaults, value)) {
        _compressionDefaults = previous;
        notifyListeners();
      }
      rethrow;
    }
  }

  String _compressPrompt = defaultCompressPrompt;
  String get compressPrompt => _compressPrompt;

  NativeCompressionPreferences _nativeCompression =
      const NativeCompressionPreferences();
  NativeCompressionPreferences get nativeCompression => _nativeCompression;
  Future<void> setNativeCompression(NativeCompressionPreferences value) async {
    await _preferences.setString(
      _nativeCompressionKey,
      jsonEncode(value.toJson()),
    );
    _nativeCompression = value;
    notifyListeners();
  }

  CompressContextLimitMode _compressLimitMode =
      CompressContextLimitMode.keepRecent;
  CompressContextLimitMode get compressLimitMode => _compressLimitMode;

  bool _compressNewConversation = false;
  bool get compressNewConversation => _compressNewConversation;

  Future<void> setCompressNewConversation(bool value) async {
    _compressNewConversation = value;
    notifyListeners();
    await _preferences.setBool(_compressNewConversationKey, value);
  }

  int? _compressKeepUserMessages;
  int? get compressKeepUserMessages => _compressKeepUserMessages;

  int _compressMaxChars = CompressContextOptions.defaultMaxChars;
  int get compressMaxChars => _compressMaxChars;

  Future<void> setCompressModel(String providerKey, String modelId) async {
    _compressModelProvider = providerKey;
    _compressModelId = modelId;
    await setCompressionDefaults(
      _compressionDefaults.withOverrides({
        'providerId': providerKey,
        'modelId': modelId,
      }),
    );
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_compressModelKey, '$providerKey::$modelId');
  }

  Future<void> resetCompressModel() async {
    _compressModelProvider = null;
    _compressModelId = null;
    await setCompressionDefaults(
      _compressionDefaults.withOverrides({'providerId': null, 'modelId': null}),
    );
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_compressModelKey);
  }

  Future<void> setCompressLimitMode(CompressContextLimitMode mode) async {
    _compressLimitMode = mode;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_compressLimitModeKey, mode.name);
  }

  Future<void> setCompressKeepUserMessages(int? count) async {
    _compressKeepUserMessages = count;
    notifyListeners();
    final prefs = _preferences;
    if (count == null) {
      await prefs.remove(_compressKeepUserMessagesKey);
    } else {
      await prefs.setInt(_compressKeepUserMessagesKey, count);
    }
  }

  Future<void> setCompressMaxChars(int maxChars) async {
    _compressMaxChars = maxChars;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setInt(_compressMaxCharsKey, maxChars);
  }

  // Learning Mode
  bool _learningModeEnabled = false;
  bool get learningModeEnabled => _learningModeEnabled;
  Future<void> setLearningModeEnabled(bool v) async {
    if (_learningModeEnabled == v) return;
    _learningModeEnabled = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_learningModeEnabledKey, v);
  }

  static const String defaultLearningModePrompt =
      LearningModeStore.defaultPrompt;

  String _learningModePrompt = defaultLearningModePrompt;
  String get learningModePrompt => _learningModePrompt;
  Future<void> setLearningModePrompt(String prompt) async {
    _learningModePrompt = prompt.trim().isEmpty
        ? defaultLearningModePrompt
        : prompt;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_learningModePromptKey, _learningModePrompt);
  }

  Future<void> resetLearningModePrompt() async =>
      setLearningModePrompt(defaultLearningModePrompt);

  Map<String, ReasoningRequest> _reasoningChoiceByModel =
      <String, ReasoningRequest>{};

  static String reasoningChoiceKey(String providerKey, String modelId) =>
      '$providerKey::$modelId';

  ReasoningRequest? reasoningChoiceFor(String providerKey, String modelId) {
    return _reasoningChoiceByModel[reasoningChoiceKey(providerKey, modelId)];
  }

  Future<void> setReasoningChoice(
    String providerKey,
    String modelId,
    ReasoningRequest? choice,
  ) async {
    final key = reasoningChoiceKey(providerKey, modelId);
    final next = Map<String, ReasoningRequest>.from(_reasoningChoiceByModel);
    if (choice == null) {
      if (!next.containsKey(key)) return;
      next.remove(key);
    } else if (next[key] == choice) {
      return;
    } else {
      next[key] = choice;
    }
    _reasoningChoiceByModel = next;
    notifyListeners();
    await _persistReasoningChoiceByModel();
  }

  Future<void> _persistReasoningChoiceByModel() async {
    final prefs = _preferences;
    if (_reasoningChoiceByModel.isEmpty) {
      await prefs.remove(_reasoningChoiceByModelKey);
      return;
    }
    await prefs.setString(
      _reasoningChoiceByModelKey,
      jsonEncode({
        for (final e in _reasoningChoiceByModel.entries)
          e.key: e.value.toJson(),
      }),
    );
  }

  static Map<String, ReasoningRequest> _decodeReasoningChoiceByModel(
    String? raw,
  ) {
    if (raw == null || raw.isEmpty) return <String, ReasoningRequest>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, ReasoningRequest>{};
      final out = <String, ReasoningRequest>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        out[entry.key.toString()] = ReasoningRequest.fromJson(value);
      }
      return out;
    } catch (_) {
      return <String, ReasoningRequest>{};
    }
  }

  // Background model thinking toggles. All default to off to keep these
  // latency-sensitive utility requests fast.
  bool _titleGenerationThinkingEnabled = false;
  bool get titleGenerationThinkingEnabled => _titleGenerationThinkingEnabled;
  Future<void> setTitleGenerationThinkingEnabled(bool enabled) async {
    if (_titleGenerationThinkingEnabled == enabled) return;
    _titleGenerationThinkingEnabled = enabled;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_titleGenerationThinkingEnabledKey, enabled);
  }

  Future<void> resetTitleGenerationThinkingEnabled() async =>
      setTitleGenerationThinkingEnabled(false);

  bool _summaryGenerationThinkingEnabled = false;
  bool get summaryGenerationThinkingEnabled =>
      _summaryGenerationThinkingEnabled;
  Future<void> setSummaryGenerationThinkingEnabled(bool enabled) async {
    if (_summaryGenerationThinkingEnabled == enabled) return;
    _summaryGenerationThinkingEnabled = enabled;
    notifyListeners();
    await _preferences.setBool(_summaryGenerationThinkingEnabledKey, enabled);
  }

  Future<void> resetSummaryGenerationThinkingEnabled() async =>
      setSummaryGenerationThinkingEnabled(false);

  bool _suggestionGenerationThinkingEnabled = false;
  bool get suggestionGenerationThinkingEnabled =>
      _suggestionGenerationThinkingEnabled;
  Future<void> setSuggestionGenerationThinkingEnabled(bool enabled) async {
    if (_suggestionGenerationThinkingEnabled == enabled) return;
    _suggestionGenerationThinkingEnabled = enabled;
    notifyListeners();
    await _preferences.setBool(
      _suggestionGenerationThinkingEnabledKey,
      enabled,
    );
  }

  Future<void> resetSuggestionGenerationThinkingEnabled() async =>
      setSuggestionGenerationThinkingEnabled(false);

  bool _compressGenerationThinkingEnabled = false;
  bool get compressGenerationThinkingEnabled =>
      _compressGenerationThinkingEnabled;
  Future<void> setCompressGenerationThinkingEnabled(bool enabled) async {
    if (_compressGenerationThinkingEnabled == enabled) return;
    _compressGenerationThinkingEnabled = enabled;
    notifyListeners();
    await _preferences.setBool(_compressGenerationThinkingEnabledKey, enabled);
  }

  Future<void> resetCompressGenerationThinkingEnabled() async =>
      setCompressGenerationThinkingEnabled(false);

  bool _translateGenerationThinkingEnabled = false;
  bool get translateGenerationThinkingEnabled =>
      _translateGenerationThinkingEnabled;
  Future<void> setTranslateGenerationThinkingEnabled(bool enabled) async {
    if (_translateGenerationThinkingEnabled == enabled) return;
    _translateGenerationThinkingEnabled = enabled;
    notifyListeners();
    await _preferences.setBool(_translateGenerationThinkingEnabledKey, enabled);
  }

  Future<void> resetTranslateGenerationThinkingEnabled() async =>
      setTranslateGenerationThinkingEnabled(false);

  bool _ocrGenerationThinkingEnabled = false;
  bool get ocrGenerationThinkingEnabled => _ocrGenerationThinkingEnabled;
  Future<void> setOcrGenerationThinkingEnabled(bool enabled) async {
    if (_ocrGenerationThinkingEnabled == enabled) return;
    _ocrGenerationThinkingEnabled = enabled;
    notifyListeners();
    await _preferences.setBool(_ocrGenerationThinkingEnabledKey, enabled);
  }

  Future<void> resetOcrGenerationThinkingEnabled() async =>
      setOcrGenerationThinkingEnabled(false);

  // Memory system v1 (§4.2)
  String? _memoryModelProvider;
  String? _memoryModelId;
  String? get memoryModelProvider => _memoryModelProvider;
  String? get memoryModelId => _memoryModelId;
  String? get memoryModelKey =>
      (_memoryModelProvider != null && _memoryModelId != null)
      ? '${_memoryModelProvider!}::${_memoryModelId!}'
      : null;

  bool _memoryModelThinkingEnabled = false;
  bool get memoryModelThinkingEnabled => _memoryModelThinkingEnabled;

  /// Stored value: `auto` / `zh` / `en`. Default `auto`.
  String _memoryPromptLang = 'auto';
  String get memoryPromptLang => _memoryPromptLang;

  /// Records step-by-step traces of every background memory run. Default on.
  bool _memoryTraceEnabled = true;
  bool get memoryTraceEnabled => _memoryTraceEnabled;

  bool _legacyMemoryMode = false;
  bool get legacyMemoryMode => _legacyMemoryMode;

  String _legacyMemoryPromptZh = MemoryPrompts.legacyRulesZh;
  String get legacyMemoryPromptZh => _legacyMemoryPromptZh;

  String _legacyMemoryPromptEn = MemoryPrompts.legacyRulesEn;
  String get legacyMemoryPromptEn => _legacyMemoryPromptEn;

  /// The locale the interface is actually rendered in.
  ///
  /// [appLocale] parses the stored tag, and the `system` tag has no locale to
  /// parse, so it falls through to `en_US`. Anything deciding what language to
  /// speak to the user in must ask the platform instead.
  Locale get effectiveLocale =>
      isFollowingSystemLocale ? PlatformDispatcher.instance.locale : appLocale;

  /// Resolves `auto` → zh when the interface is Chinese, else en.
  MemoryPromptLang get resolvedMemoryPromptLang {
    switch (_memoryPromptLang) {
      case 'zh':
        return MemoryPromptLang.zh;
      case 'en':
        return MemoryPromptLang.en;
      default:
        return effectiveLocale.languageCode == 'zh'
            ? MemoryPromptLang.zh
            : MemoryPromptLang.en;
    }
  }

  String _memoryRulesPromptZh = MemoryPrompts.rulesZh;
  String _memoryRulesPromptEn = MemoryPrompts.rulesEn;
  String _memoryGatePromptZh = MemoryPrompts.gateZh;
  String _memoryGatePromptEn = MemoryPrompts.gateEn;
  String _memoryExtractPromptZh = MemoryPrompts.extractZh;
  String _memoryExtractPromptEn = MemoryPrompts.extractEn;
  String _memorySmartAddPromptZh = MemoryPrompts.smartAddZh;
  String _memorySmartAddPromptEn = MemoryPrompts.smartAddEn;
  String _memorySmartAddBatchPromptZh = MemoryPrompts.smartAddBatchZh;
  String _memorySmartAddBatchPromptEn = MemoryPrompts.smartAddBatchEn;
  String _memoryProfileDistillPromptZh = MemoryPrompts.profileDistillZh;
  String _memoryProfileDistillPromptEn = MemoryPrompts.profileDistillEn;
  String _memoryMigratePromptZh = MemoryPrompts.migrateZh;
  String _memoryMigratePromptEn = MemoryPrompts.migrateEn;
  int _memoryMigrationBatchSize = defaultMemoryMigrationBatchSize;
  int _memoryInjectionMaxItems = defaultMemoryInjectionMaxItems;

  String get memoryRulesPromptZh => _memoryRulesPromptZh;
  String get memoryRulesPromptEn => _memoryRulesPromptEn;
  String get memoryGatePromptZh => _memoryGatePromptZh;
  String get memoryGatePromptEn => _memoryGatePromptEn;
  String get memoryExtractPromptZh => _memoryExtractPromptZh;
  String get memoryExtractPromptEn => _memoryExtractPromptEn;
  String get memorySmartAddPromptZh => _memorySmartAddPromptZh;
  String get memorySmartAddPromptEn => _memorySmartAddPromptEn;
  String get memorySmartAddBatchPromptZh => _memorySmartAddBatchPromptZh;
  String get memorySmartAddBatchPromptEn => _memorySmartAddBatchPromptEn;
  String get memoryProfileDistillPromptZh => _memoryProfileDistillPromptZh;
  String get memoryProfileDistillPromptEn => _memoryProfileDistillPromptEn;
  String get memoryMigratePromptZh => _memoryMigratePromptZh;
  String get memoryMigratePromptEn => _memoryMigratePromptEn;
  int get memoryMigrationBatchSize => _memoryMigrationBatchSize;
  int get memoryInjectionMaxItems {
    final value = _memoryInjectionMaxItems;
    if (value < minMemoryInjectionMaxItems) {
      return minMemoryInjectionMaxItems;
    }
    if (value > maxMemoryInjectionMaxItems) {
      return maxMemoryInjectionMaxItems;
    }
    return value;
  }

  Future<void> setMemoryModel(String providerKey, String modelId) async {
    _memoryModelProvider = providerKey;
    _memoryModelId = modelId;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_memoryModelKey, '$providerKey::$modelId');
  }

  Future<void> resetMemoryModel() async {
    _memoryModelProvider = null;
    _memoryModelId = null;
    notifyListeners();
    final prefs = _preferences;
    await prefs.remove(_memoryModelKey);
  }

  Future<void> setMemoryModelThinkingEnabled(bool enabled) async {
    if (_memoryModelThinkingEnabled == enabled) return;
    _memoryModelThinkingEnabled = enabled;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_memoryModelThinkingEnabledKey, enabled);
  }

  /// Turning this off also drops every retained trace immediately.
  Future<void> setMemoryTraceEnabled(bool enabled) async {
    if (_memoryTraceEnabled == enabled) return;
    _memoryTraceEnabled = enabled;
    MemoryTraceRecorder.instance.setEnabled(enabled);
    notifyListeners();
    await _preferences.setBool(_memoryTraceEnabledKey, enabled);
  }

  Future<void> setLegacyMemoryMode(bool enabled) async {
    if (_legacyMemoryMode == enabled) return;
    _legacyMemoryMode = enabled;
    notifyListeners();
    await _preferences.setBool(_legacyMemoryModeKey, enabled);
  }

  Future<void> setLegacyMemoryPromptZh(String prompt) async {
    _legacyMemoryPromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.legacyRulesZh
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _legacyMemoryPromptZhKey,
      _legacyMemoryPromptZh,
    );
  }

  Future<void> resetLegacyMemoryPromptZh() async =>
      setLegacyMemoryPromptZh(MemoryPrompts.legacyRulesZh);

  Future<void> setLegacyMemoryPromptEn(String prompt) async {
    _legacyMemoryPromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.legacyRulesEn
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _legacyMemoryPromptEnKey,
      _legacyMemoryPromptEn,
    );
  }

  Future<void> resetLegacyMemoryPromptEn() async =>
      setLegacyMemoryPromptEn(MemoryPrompts.legacyRulesEn);

  Future<void> setMemoryPromptLang(String lang) async {
    final normalized = (lang == 'zh' || lang == 'en') ? lang : 'auto';
    if (_memoryPromptLang == normalized) return;
    _memoryPromptLang = normalized;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_memoryPromptLangKey, _memoryPromptLang);
  }

  Future<void> setMemoryRulesPromptZh(String prompt) async {
    _memoryRulesPromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.rulesZh
        : prompt;
    notifyListeners();
    await _preferences.setString(_memoryRulesPromptZhKey, _memoryRulesPromptZh);
  }

  Future<void> setMemoryRulesPromptEn(String prompt) async {
    _memoryRulesPromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.rulesEn
        : prompt;
    notifyListeners();
    await _preferences.setString(_memoryRulesPromptEnKey, _memoryRulesPromptEn);
  }

  Future<void> setMemoryGatePromptZh(String prompt) async {
    _memoryGatePromptZh = prompt.trim().isEmpty ? MemoryPrompts.gateZh : prompt;
    notifyListeners();
    await _preferences.setString(_memoryGatePromptZhKey, _memoryGatePromptZh);
  }

  Future<void> setMemoryGatePromptEn(String prompt) async {
    _memoryGatePromptEn = prompt.trim().isEmpty ? MemoryPrompts.gateEn : prompt;
    notifyListeners();
    await _preferences.setString(_memoryGatePromptEnKey, _memoryGatePromptEn);
  }

  Future<void> setMemoryExtractPromptZh(String prompt) async {
    _memoryExtractPromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.extractZh
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memoryExtractPromptZhKey,
      _memoryExtractPromptZh,
    );
  }

  Future<void> setMemoryExtractPromptEn(String prompt) async {
    _memoryExtractPromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.extractEn
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memoryExtractPromptEnKey,
      _memoryExtractPromptEn,
    );
  }

  Future<void> setMemorySmartAddPromptZh(String prompt) async {
    _memorySmartAddPromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.smartAddZh
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memorySmartAddPromptZhKey,
      _memorySmartAddPromptZh,
    );
  }

  Future<void> setMemorySmartAddPromptEn(String prompt) async {
    _memorySmartAddPromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.smartAddEn
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memorySmartAddPromptEnKey,
      _memorySmartAddPromptEn,
    );
  }

  Future<void> setMemorySmartAddBatchPromptZh(String prompt) async {
    _memorySmartAddBatchPromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.smartAddBatchZh
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memorySmartAddBatchPromptZhKey,
      _memorySmartAddBatchPromptZh,
    );
  }

  Future<void> setMemorySmartAddBatchPromptEn(String prompt) async {
    _memorySmartAddBatchPromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.smartAddBatchEn
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memorySmartAddBatchPromptEnKey,
      _memorySmartAddBatchPromptEn,
    );
  }

  Future<void> setMemoryProfileDistillPromptZh(String prompt) async {
    _memoryProfileDistillPromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.profileDistillZh
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memoryProfileDistillPromptZhKey,
      _memoryProfileDistillPromptZh,
    );
  }

  Future<void> setMemoryProfileDistillPromptEn(String prompt) async {
    _memoryProfileDistillPromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.profileDistillEn
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memoryProfileDistillPromptEnKey,
      _memoryProfileDistillPromptEn,
    );
  }

  Future<void> setMemoryMigratePromptZh(String prompt) async {
    _memoryMigratePromptZh = prompt.trim().isEmpty
        ? MemoryPrompts.migrateZh
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memoryMigratePromptZhKey,
      _memoryMigratePromptZh,
    );
  }

  Future<void> setMemoryMigratePromptEn(String prompt) async {
    _memoryMigratePromptEn = prompt.trim().isEmpty
        ? MemoryPrompts.migrateEn
        : prompt;
    notifyListeners();
    await _preferences.setString(
      _memoryMigratePromptEnKey,
      _memoryMigratePromptEn,
    );
  }

  Future<void> setMemoryMigrationBatchSize(int size) async {
    final next = size.clamp(
      minMemoryMigrationBatchSize,
      maxMemoryMigrationBatchSize,
    );
    if (_memoryMigrationBatchSize == next) return;
    _memoryMigrationBatchSize = next;
    notifyListeners();
    await _preferences.setInt(_memoryMigrationBatchSizeKey, next);
  }

  Future<void> setMemoryInjectionMaxItems(int size) async {
    final next = size.clamp(
      minMemoryInjectionMaxItems,
      maxMemoryInjectionMaxItems,
    );
    if (_memoryInjectionMaxItems == next) return;
    _memoryInjectionMaxItems = next;
    notifyListeners();
    await _preferences.setInt(_memoryInjectionMaxItemsKey, next);
  }

  Future<void> resetMemoryRulesPromptZh() async =>
      setMemoryRulesPromptZh(MemoryPrompts.rulesZh);
  Future<void> resetMemoryRulesPromptEn() async =>
      setMemoryRulesPromptEn(MemoryPrompts.rulesEn);
  Future<void> resetMemoryGatePromptZh() async =>
      setMemoryGatePromptZh(MemoryPrompts.gateZh);
  Future<void> resetMemoryGatePromptEn() async =>
      setMemoryGatePromptEn(MemoryPrompts.gateEn);
  Future<void> resetMemoryExtractPromptZh() async =>
      setMemoryExtractPromptZh(MemoryPrompts.extractZh);
  Future<void> resetMemoryExtractPromptEn() async =>
      setMemoryExtractPromptEn(MemoryPrompts.extractEn);
  Future<void> resetMemorySmartAddPromptZh() async =>
      setMemorySmartAddPromptZh(MemoryPrompts.smartAddZh);
  Future<void> resetMemorySmartAddPromptEn() async =>
      setMemorySmartAddPromptEn(MemoryPrompts.smartAddEn);
  Future<void> resetMemorySmartAddBatchPromptZh() async =>
      setMemorySmartAddBatchPromptZh(MemoryPrompts.smartAddBatchZh);
  Future<void> resetMemorySmartAddBatchPromptEn() async =>
      setMemorySmartAddBatchPromptEn(MemoryPrompts.smartAddBatchEn);
  Future<void> resetMemoryProfileDistillPromptZh() async =>
      setMemoryProfileDistillPromptZh(MemoryPrompts.profileDistillZh);
  Future<void> resetMemoryProfileDistillPromptEn() async =>
      setMemoryProfileDistillPromptEn(MemoryPrompts.profileDistillEn);
  Future<void> resetMemoryMigratePromptZh() async =>
      setMemoryMigratePromptZh(MemoryPrompts.migrateZh);
  Future<void> resetMemoryMigratePromptEn() async =>
      setMemoryMigratePromptEn(MemoryPrompts.migrateEn);

  ReasoningRequest titleGenerationReasoningFor(Assistant? assistant) {
    return _backgroundReasoningFor(_titleGenerationThinkingEnabled, assistant);
  }

  ReasoningRequest summaryGenerationReasoningFor(Assistant? assistant) =>
      _backgroundReasoningFor(_summaryGenerationThinkingEnabled, assistant);

  ReasoningRequest suggestionGenerationReasoningFor(Assistant? assistant) =>
      _backgroundReasoningFor(_suggestionGenerationThinkingEnabled, assistant);

  ReasoningRequest compressGenerationReasoningFor(Assistant? assistant) =>
      _backgroundReasoningFor(_compressGenerationThinkingEnabled, assistant);

  ReasoningRequest translateGenerationReasoningFor(Assistant? assistant) =>
      _backgroundReasoningFor(_translateGenerationThinkingEnabled, assistant);

  ReasoningRequest ocrGenerationReasoningFor(Assistant? assistant) =>
      _backgroundReasoningFor(_ocrGenerationThinkingEnabled, assistant);

  ReasoningRequest _backgroundReasoningFor(bool enabled, Assistant? assistant) {
    if (!enabled) return ReasoningRequest.off;
    return assistant?.reasoning ?? ReasoningRequest.auto;
  }

  bool _desktopFullWidthChat = false;
  bool get desktopFullWidthChat => _desktopFullWidthChat;
  Future<void> setDesktopFullWidthChat(bool value) async {
    if (_desktopFullWidthChat == value) return;
    _desktopFullWidthChat = value;
    notifyListeners();
    await _preferences.setBool(_displayDesktopFullWidthChatKey, value);
  }

  // Display settings: user avatar and model icon visibility
  bool _showUserAvatar = true;
  bool get showUserAvatar => _showUserAvatar;
  Future<void> setShowUserAvatar(bool v) async {
    if (_showUserAvatar == v) return;
    _showUserAvatar = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowUserAvatarKey, v);
  }

  // Display: user name & timestamp (for user messages)
  bool _showUserNameTimestamp = true;
  bool get showUserNameTimestamp => _showUserNameTimestamp;
  Future<void> setShowUserNameTimestamp(bool v) async {
    if (_showUserNameTimestamp == v) return;
    _showUserNameTimestamp = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowUserNameTimestampKey, v);
  }

  // Display: user name only (for user messages)
  bool _showUserName = true;
  bool get showUserName => _showUserName;
  Future<void> setShowUserName(bool v) async {
    if (_showUserName == v) return;
    _showUserName = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowUserNameKey, v);
  }

  // Display: user timestamp only (for user messages)
  bool _showUserTimestamp = true;
  bool get showUserTimestamp => _showUserTimestamp;
  Future<void> setShowUserTimestamp(bool v) async {
    if (_showUserTimestamp == v) return;
    _showUserTimestamp = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowUserTimestampKey, v);
  }

  bool _showUserMessageActions = true;
  bool get showUserMessageActions => _showUserMessageActions;
  Future<void> setShowUserMessageActions(bool v) async {
    if (_showUserMessageActions == v) return;
    _showUserMessageActions = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowUserMessageActionsKey, v);
  }

  bool _showModelIcon = true;
  bool get showModelIcon => _showModelIcon;
  Future<void> setShowModelIcon(bool v) async {
    if (_showModelIcon == v) return;
    _showModelIcon = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowModelIconKey, v);
  }

  // Display: model name & timestamp (for assistant messages)
  bool _showModelNameTimestamp = true;
  bool get showModelNameTimestamp => _showModelNameTimestamp;
  Future<void> setShowModelNameTimestamp(bool v) async {
    if (_showModelNameTimestamp == v) return;
    _showModelNameTimestamp = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowModelNameTimestampKey, v);
  }

  // Display: model name only (for assistant messages)
  bool _showModelName = true;
  bool get showModelName => _showModelName;
  Future<void> setShowModelName(bool v) async {
    if (_showModelName == v) return;
    _showModelName = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowModelNameKey, v);
  }

  // Display: model timestamp only (for assistant messages)
  bool _showModelTimestamp = true;
  bool get showModelTimestamp => _showModelTimestamp;
  Future<void> setShowModelTimestamp(bool v) async {
    if (_showModelTimestamp == v) return;
    _showModelTimestamp = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowModelTimestampKey, v);
  }

  // Display: token/context stats
  bool _showTokenStats = true;
  bool get showTokenStats => _showTokenStats;
  Future<void> setShowTokenStats(bool v) async {
    if (_showTokenStats == v) return;
    _showTokenStats = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowTokenStatsKey, v);
  }

  TokenFooterPlacement _tokenFooterPlacement = TokenFooterPlacement.corner;
  TokenFooterPlacement get tokenFooterPlacement => _tokenFooterPlacement;
  Future<void> setTokenFooterPlacement(TokenFooterPlacement value) async {
    if (_tokenFooterPlacement == value) return;
    _tokenFooterPlacement = value;
    notifyListeners();
    await _preferences.setString(_tokenFooterPlacementKey, value.name);
  }

  Set<TokenFooterItem> _tokenFooterItems = const {TokenFooterItem.total};
  Set<TokenFooterItem> get tokenFooterItems => _tokenFooterItems;
  Future<void> toggleTokenFooterItem(TokenFooterItem item) async {
    final items = {..._tokenFooterItems};
    if (!items.add(item)) items.remove(item);
    if (items.isEmpty) return;
    _tokenFooterItems = Set.unmodifiable(items);
    notifyListeners();
    await _preferences.setStringList(_tokenFooterItemsKey, [
      for (final item in items) item.name,
    ]);
  }

  bool _useEnglishTokenFooter = false;
  bool get useEnglishTokenFooter => _useEnglishTokenFooter;
  Future<void> setUseEnglishTokenFooter(bool value) async {
    if (_useEnglishTokenFooter == value) return;
    _useEnglishTokenFooter = value;
    notifyListeners();
    await _preferences.setBool(_useEnglishTokenFooterKey, value);
  }

  // Display only: statistics always use the whole turn's usage.
  bool _showTotalTokens = false;
  bool get showTotalTokens => _showTotalTokens;
  Future<void> setShowTotalTokens(bool v) async {
    if (_showTotalTokens == v) return;
    _showTotalTokens = v;
    notifyListeners();
    await _preferences.setBool(_displayShowTotalTokensKey, v);
  }

  bool _showConversationTokens = false;
  bool get showConversationTokens => _showConversationTokens;
  Future<void> setShowConversationTokens(bool value) async {
    if (_showConversationTokens == value) return;
    _showConversationTokens = value;
    notifyListeners();
    await _preferences.setBool(_showConversationTokensKey, value);
  }

  bool _showConversationCost = false;
  bool get showConversationCost => _showConversationCost;
  Future<void> setShowConversationCost(bool value) async {
    if (_showConversationCost == value) return;
    _showConversationCost = value;
    notifyListeners();
    await _preferences.setBool(_showConversationCostKey, value);
  }

  UsagePrice? usagePriceFor(String providerId, String modelId) {
    final config = _providerConfigs[providerId];
    if (config == null || modelId.isEmpty) return null;
    return resolveUsagePrice(
      ModelSpecResolver.instance.spec(config, modelId).pricing,
      claude: config.forModelProtocol(modelId).kind == ProviderKind.claude,
      priceRate: config.priceRateForModel(modelId),
      topUpRate: config.topUpRate,
      topUpCurrency: config.topUpCurrency,
      currency: usageCurrency,
    );
  }

  // Statistics: the currency costs are shown in, and its exchange rate.
  UsageCurrency _usageCurrency = const UsageCurrency();
  UsageCurrency get usageCurrency => _usageCurrency;
  Future<void> setUsageCurrency(UsageCurrency value) async {
    _usageCurrency = value;
    UsageRecorder.instance.currency = value;
    notifyListeners();
    await _preferences.setString(_usageCurrencyKey, value.display);
    final rate = value.cnyPerUsd;
    if (rate == null) {
      await _preferences.remove(_usageCnyPerUsdKey);
    } else {
      await _preferences.setDouble(_usageCnyPerUsdKey, rate);
    }
  }

  // Display: show thinking-process cards in chat (default on)
  bool _showThinkingCards = true;
  bool get showThinkingCards => _showThinkingCards;
  Future<void> setShowThinkingCards(bool v) async {
    if (_showThinkingCards == v) return;
    _showThinkingCards = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowThinkingCardsKey, v);
  }

  bool _showThinkingTranslation = false;
  bool get showThinkingTranslation => _showThinkingTranslation;
  Future<void> setShowThinkingTranslation(bool value) async {
    if (_showThinkingTranslation == value) return;
    _showThinkingTranslation = value;
    notifyListeners();
    await _preferences.setBool(_showThinkingTranslationKey, value);
  }

  // Display: show tool-use cards in chat (default on)
  bool _showToolCards = true;
  bool get showToolCards => _showToolCards;
  Future<void> setShowToolCards(bool v) async {
    if (_showToolCards == v) return;
    _showToolCards = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowToolCardsKey, v);
  }

  bool _inlineChatImages = false;
  bool get inlineChatImages => _inlineChatImages;
  Future<void> setInlineChatImages(bool value) async {
    if (_inlineChatImages == value) return;
    _inlineChatImages = value;
    notifyListeners();
    await _preferences.setBool(_inlineChatImagesKey, value);
  }

  bool _showChatImageInfo = true;
  bool get showChatImageInfo => _showChatImageInfo;
  Future<void> setShowChatImageInfo(bool value) async {
    if (_showChatImageInfo == value) return;
    _showChatImageInfo = value;
    notifyListeners();
    await _preferences.setBool(_showChatImageInfoKey, value);
  }

  bool _showChatImageLink = true;
  bool get showChatImageLink => _showChatImageLink;
  Future<void> setShowChatImageLink(bool value) async {
    if (_showChatImageLink == value) return;
    _showChatImageLink = value;
    notifyListeners();
    await _preferences.setBool(_showChatImageLinkKey, value);
  }

  // Display: files produced by tools at the bottom of assistant messages.
  bool _showProducedFiles = true;
  bool get showProducedFiles => _showProducedFiles;
  Future<void> setShowProducedFiles(bool v) async {
    if (_showProducedFiles == v) return;
    _showProducedFiles = v;
    notifyListeners();
    await _preferences.setBool(_displayShowProducedFilesKey, v);
  }

  bool _showReasoningLevelBadge = false;
  bool get showReasoningLevelBadge => _showReasoningLevelBadge;
  Future<void> setShowReasoningLevelBadge(bool v) async {
    if (_showReasoningLevelBadge == v) return;
    _showReasoningLevelBadge = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowReasoningLevelBadgeKey, v);
  }

  bool _mobileModelSelectorTwoLine = false;
  bool get mobileModelSelectorTwoLine => _mobileModelSelectorTwoLine;
  Future<void> setMobileModelSelectorTwoLine(bool v) async {
    if (_mobileModelSelectorTwoLine == v) return;
    _mobileModelSelectorTwoLine = v;
    notifyListeners();
    await _preferences.setBool(_mobileModelSelectorTwoLineKey, v);
  }

  bool _mobileModelSelectorRightRail = false;
  bool get mobileModelSelectorRightRail => _mobileModelSelectorRightRail;
  Future<void> setMobileModelSelectorRightRail(bool v) async {
    if (_mobileModelSelectorRightRail == v) return;
    _mobileModelSelectorRightRail = v;
    notifyListeners();
    await _preferences.setBool(_mobileModelSelectorRightRailKey, v);
  }

  bool _mobileModelSelectorAutoExpand = false;
  bool get mobileModelSelectorAutoExpand => _mobileModelSelectorAutoExpand;
  Future<void> setMobileModelSelectorAutoExpand(bool v) async {
    if (_mobileModelSelectorAutoExpand == v) return;
    _mobileModelSelectorAutoExpand = v;
    notifyListeners();
    await _preferences.setBool(_mobileModelSelectorAutoExpandKey, v);
  }

  // These two values are device-local. Syncing a receipt key would let a
  // restored chat authorize undo against an unrelated installation.
  Future<List<int>>? _appControlReceiptKey;
  Future<List<int>> appControlReceiptKey() => _appControlReceiptKey ??=
      _loadAppControlReceiptKey().onError<Object>((error, stack) {
        _appControlReceiptKey = null;
        Error.throwWithStackTrace(error, stack);
      });
  Future<List<int>> _loadAppControlReceiptKey() async {
    const key = BusinessKeyRegistry.appControlReceiptKey;
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(key);
    if (encoded != null) return base64Url.decode(encoded);
    final random = Random.secure();
    final bytes = List.generate(32, (_) => random.nextInt(256));
    if (!await prefs.setString(key, base64Url.encode(bytes))) {
      throw StateError('Could not save undo key');
    }
    return bytes;
  }

  Future<bool> appControlExplained(String assistantId) async =>
      (await SharedPreferences.getInstance()).getBool(
        '${BusinessKeyRegistry.appControlExplainedPrefix}$assistantId',
      ) ==
      true;
  Future<void> markAppControlExplained(String assistantId) async {
    await (await SharedPreferences.getInstance()).setBool(
      '${BusinessKeyRegistry.appControlExplainedPrefix}$assistantId',
      true,
    );
  }

  // Keep this performance preference local to each device.
  bool _iosNativeSelectionMenuEnabled = true;
  bool get iosNativeSelectionMenuEnabled => _iosNativeSelectionMenuEnabled;
  Future<void> setIosNativeSelectionMenuEnabled(bool value) async {
    if (_iosNativeSelectionMenuEnabled == value) return;
    _iosNativeSelectionMenuEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_iosNativeSelectionMenuEnabledKey, value);
  }

  // Display: auto-collapse reasoning/thinking section
  bool _autoCollapseThinking = true;
  bool get autoCollapseThinking => _autoCollapseThinking;
  Future<void> setAutoCollapseThinking(bool v) async {
    if (_autoCollapseThinking == v) return;
    _autoCollapseThinking = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayAutoCollapseThinkingKey, v);
  }

  bool _collapseThinkingSteps = false;
  bool get collapseThinkingSteps => _collapseThinkingSteps;
  Future<void> setCollapseThinkingSteps(bool v) async {
    if (_collapseThinkingSteps == v) return;
    _collapseThinkingSteps = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayCollapseThinkingStepsKey, v);
  }

  bool _showToolResultSummary = false;
  bool get showToolResultSummary => _showToolResultSummary;
  Future<void> setShowToolResultSummary(bool v) async {
    if (_showToolResultSummary == v) return;
    _showToolResultSummary = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowToolResultSummaryKey, v);
  }

  bool _hideToolResultImages = false;
  bool get hideToolResultImages => _hideToolResultImages;
  Future<void> setHideToolResultImages(bool v) async {
    if (_hideToolResultImages == v) return;
    _hideToolResultImages = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHideToolResultImagesKey, v);
  }

  bool _showBrowserPageCards = true;
  bool get showBrowserPageCards => _showBrowserPageCards;
  Future<void> setShowBrowserPageCards(bool v) async {
    if (_showBrowserPageCards == v) return;
    _showBrowserPageCards = v;
    notifyListeners();
    await _preferences.setBool(_displayShowBrowserPageCardsKey, v);
  }

  bool _regenerateDeleteTrailingMessages = false;
  bool get regenerateDeleteTrailingMessages =>
      _regenerateDeleteTrailingMessages;
  Future<void> setRegenerateDeleteTrailingMessages(bool v) async {
    if (_regenerateDeleteTrailingMessages == v) return;
    _regenerateDeleteTrailingMessages = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayRegenerateDeleteTrailingMessagesKey, v);
  }

  bool _showRegenerateConfirmDialog = true;
  bool get showRegenerateConfirmDialog => _showRegenerateConfirmDialog;
  Future<void> setShowRegenerateConfirmDialog(bool v) async {
    if (_showRegenerateConfirmDialog == v) return;
    _showRegenerateConfirmDialog = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowRegenerateConfirmDialogKey, v);
  }

  bool _forkKeepMessageVersions = false;
  bool get forkKeepMessageVersions => _forkKeepMessageVersions;
  Future<void> setForkKeepMessageVersions(bool v) async {
    if (_forkKeepMessageVersions == v) return;
    _forkKeepMessageVersions = v;
    notifyListeners();
    await _preferences.setBool(_chatForkKeepMessageVersionsKey, v);
  }

  bool _keepThinkingAndToolCardsWhenEditingAssistant = false;
  bool get keepThinkingAndToolCardsWhenEditingAssistant =>
      _keepThinkingAndToolCardsWhenEditingAssistant;
  Future<void> setKeepThinkingAndToolCardsWhenEditingAssistant(bool v) async {
    if (_keepThinkingAndToolCardsWhenEditingAssistant == v) return;
    _keepThinkingAndToolCardsWhenEditingAssistant = v;
    notifyListeners();
    await _preferences.setBool(_chatEditAssistantKeepThinkingToolCardsKey, v);
  }

  // Display: show message navigation button
  bool _showMessageNavButtons = true;
  bool get showMessageNavButtons => _showMessageNavButtons;
  Future<void> setShowMessageNavButtons(bool v) async {
    if (_showMessageNavButtons == v) return;
    _showMessageNavButtons = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowMessageNavKey, v);
  }

  // Display: use the new assistant avatar UX in app bars.
  bool _useNewAssistantAvatarUx = false;
  bool get useNewAssistantAvatarUx => _useNewAssistantAvatarUx;
  Future<void> setUseNewAssistantAvatarUx(bool v) async {
    if (_useNewAssistantAvatarUx == v) return;
    _useNewAssistantAvatarUx = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayUseNewAssistantAvatarUxKey, v);
  }

  // Display: show provider name in model capsule (desktop header)
  bool _showProviderInModelCapsule = true;
  bool get showProviderInModelCapsule => _showProviderInModelCapsule;
  Future<void> setShowProviderInModelCapsule(bool v) async {
    if (_showProviderInModelCapsule == v) return;
    _showProviderInModelCapsule = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowProviderInModelCapsuleKey, v);
  }

  // Display: show provider name after model ID in chat messages
  bool _showProviderInChatMessage = false;
  bool get showProviderInChatMessage => _showProviderInChatMessage;
  Future<void> setShowProviderInChatMessage(bool v) async {
    if (_showProviderInChatMessage == v) return;
    _showProviderInChatMessage = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowProviderInChatMessageKey, v);
  }

  // Display: create a new chat on app launch
  bool _newChatOnLaunch = true;
  bool get newChatOnLaunch => _newChatOnLaunch;
  Future<void> setNewChatOnLaunch(bool v) async {
    if (_newChatOnLaunch == v) return;
    _newChatOnLaunch = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayNewChatOnLaunchKey, v);
  }

  // Display: create a new chat when switching assistants
  bool _newChatOnAssistantSwitch = false;
  bool get newChatOnAssistantSwitch => _newChatOnAssistantSwitch;
  Future<void> setNewChatOnAssistantSwitch(bool v) async {
    if (_newChatOnAssistantSwitch == v) return;
    _newChatOnAssistantSwitch = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayNewChatOnAssistantSwitchKey, v);
  }

  // Display: create a new chat after deleting one
  bool _newChatAfterDelete = false;
  bool get newChatAfterDelete => _newChatAfterDelete;
  Future<void> setNewChatAfterDelete(bool v) async {
    if (_newChatAfterDelete == v) return;
    _newChatAfterDelete = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayNewChatAfterDeleteKey, v);
  }

  // Display: enter key sends message on mobile (iOS defaults true, Android defaults false)
  bool _enterToSendOnMobile = false;
  bool get enterToSendOnMobile => _enterToSendOnMobile;
  Future<void> setEnterToSendOnMobile(bool v) async {
    if (_enterToSendOnMobile == v) return;
    _enterToSendOnMobile = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayEnterToSendOnMobileKey, v);
  }

  static const int defaultLongPasteAsFileThreshold = 5000;
  static const int minLongPasteAsFileThreshold = 1;
  static const int maxLongPasteAsFileThreshold = 999999;

  static int resolveLongPasteAsFileThreshold(
    String raw, {
    required int fallback,
  }) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return fallback;
    return parsed.clamp(
      minLongPasteAsFileThreshold,
      maxLongPasteAsFileThreshold,
    );
  }

  // Display: convert long pasted text into a file attachment
  bool _longPasteAsFile = true;
  bool get longPasteAsFile => _longPasteAsFile;
  Future<void> setLongPasteAsFile(bool v) async {
    if (_longPasteAsFile == v) return;
    _longPasteAsFile = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayLongPasteAsFileKey, v);
  }

  int _longPasteAsFileThreshold = defaultLongPasteAsFileThreshold;
  int get longPasteAsFileThreshold => _longPasteAsFileThreshold;
  Future<void> setLongPasteAsFileThreshold(int v) async {
    final next = v.clamp(
      minLongPasteAsFileThreshold,
      maxLongPasteAsFileThreshold,
    );
    if (_longPasteAsFileThreshold == next) return;
    _longPasteAsFileThreshold = next;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setInt(_displayLongPasteAsFileThresholdKey, next);
  }

  int _textAttachmentLimitMiB = TextAttachmentLimit.defaultMiB;
  int get textAttachmentLimitMiB => _textAttachmentLimitMiB;
  int get textAttachmentLimitBytes =>
      _textAttachmentLimitMiB * TextAttachmentLimit.bytesPerMiB;
  Future<void> setTextAttachmentLimitMiB(int value) async {
    if (!TextAttachmentLimit.isValidMiB(value) ||
        value == _textAttachmentLimitMiB) {
      return;
    }
    _textAttachmentLimitMiB = value;
    notifyListeners();
    await _preferences.setInt(_textAttachmentLimitMiBKey, value);
  }

  // Desktop: send shortcut (Enter or Ctrl/Cmd+Enter)
  DesktopSendShortcut _desktopSendShortcut = DesktopSendShortcut.enter;
  DesktopSendShortcut get desktopSendShortcut => _desktopSendShortcut;
  Future<void> setDesktopSendShortcut(DesktopSendShortcut v) async {
    if (_desktopSendShortcut == v) return;
    _desktopSendShortcut = v;
    notifyListeners();
    final prefs = _preferences;
    final str = v == DesktopSendShortcut.ctrlEnter ? 'ctrlEnter' : 'enter';
    await prefs.setString(_desktopSendShortcutKey, str);
  }

  // Desktop: message navigation buttons visibility mode
  DesktopMessageNavButtonsMode _desktopMessageNavButtonsMode =
      DesktopMessageNavButtonsMode.scroll;
  DesktopMessageNavButtonsMode get desktopMessageNavButtonsMode =>
      _desktopMessageNavButtonsMode;

  Future<void> setDesktopMessageNavButtonsMode(
    DesktopMessageNavButtonsMode mode,
  ) async {
    if (_desktopMessageNavButtonsMode == mode) return;
    _desktopMessageNavButtonsMode = mode;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(
      _displayDesktopMessageNavButtonsModeKey,
      _desktopMessageNavButtonsModeToString(mode),
    );
  }

  DesktopMessageNavButtonsMode _parseDesktopMessageNavButtonsMode(
    String? raw, {
    required bool legacyEnabled,
  }) {
    switch (raw) {
      case 'always':
        return DesktopMessageNavButtonsMode.always;
      case 'scroll':
        return DesktopMessageNavButtonsMode.scroll;
      case 'hover':
        return DesktopMessageNavButtonsMode.hover;
      case 'scrollAndHover':
        return DesktopMessageNavButtonsMode.scrollAndHover;
      case 'never':
        return DesktopMessageNavButtonsMode.never;
      default:
        return legacyEnabled
            ? DesktopMessageNavButtonsMode.scroll
            : DesktopMessageNavButtonsMode.never;
    }
  }

  String _desktopMessageNavButtonsModeToString(
    DesktopMessageNavButtonsMode mode,
  ) {
    switch (mode) {
      case DesktopMessageNavButtonsMode.always:
        return 'always';
      case DesktopMessageNavButtonsMode.scroll:
        return 'scroll';
      case DesktopMessageNavButtonsMode.hover:
        return 'hover';
      case DesktopMessageNavButtonsMode.scrollAndHover:
        return 'scrollAndHover';
      case DesktopMessageNavButtonsMode.never:
        return 'never';
    }
  }

  // Mobile: message navigation buttons visibility mode
  MobileMessageNavButtonsMode _mobileMessageNavButtonsMode =
      MobileMessageNavButtonsMode.scroll;
  MobileMessageNavButtonsMode get mobileMessageNavButtonsMode =>
      _mobileMessageNavButtonsMode;

  Future<void> setMobileMessageNavButtonsMode(
    MobileMessageNavButtonsMode mode,
  ) async {
    if (_mobileMessageNavButtonsMode == mode) return;
    _mobileMessageNavButtonsMode = mode;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(
      _displayMobileMessageNavButtonsModeKey,
      _mobileMessageNavButtonsModeToString(mode),
    );
  }

  MobileMessageNavButtonsMode _parseMobileMessageNavButtonsMode(
    String? raw, {
    required bool legacyEnabled,
  }) {
    switch (raw) {
      case 'always':
        return MobileMessageNavButtonsMode.always;
      case 'scroll':
        return MobileMessageNavButtonsMode.scroll;
      case 'never':
        return MobileMessageNavButtonsMode.never;
      default:
        return legacyEnabled
            ? MobileMessageNavButtonsMode.scroll
            : MobileMessageNavButtonsMode.never;
    }
  }

  String _mobileMessageNavButtonsModeToString(
    MobileMessageNavButtonsMode mode,
  ) {
    switch (mode) {
      case MobileMessageNavButtonsMode.always:
        return 'always';
      case MobileMessageNavButtonsMode.scroll:
        return 'scroll';
      case MobileMessageNavButtonsMode.never:
        return 'never';
    }
  }

  // Display: chat font scale (0.5 - 1.5, default 1.0)
  double _chatFontScale = 1.0;
  double get chatFontScale => _chatFontScale;
  Future<void> setChatFontScale(double scale) async {
    final s = scale.clamp(0.5, 1.5);
    if (_chatFontScale == s) return;
    _chatFontScale = s;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_displayChatFontScaleKey, _chatFontScale);
  }

  // A null override keeps each Markdown style's own size and chat scaling.
  static const double minCodeFontSize = 6;
  static const double maxCodeFontSize = 24;
  double? _codeFontSize;
  double? get codeFontSize => _codeFontSize;
  Future<void> setCodeFontSize(double? size) async {
    final next = size?.clamp(minCodeFontSize, maxCodeFontSize);
    if (_codeFontSize == next) return;
    _codeFontSize = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (next == null) {
      await prefs.remove(BusinessKeyRegistry.codeFontSizeKey);
    } else {
      await prefs.setDouble(BusinessKeyRegistry.codeFontSizeKey, next);
    }
  }

  // Display: follow the bottom during streaming until the user scrolls up
  bool _autoScrollEnabled = true;
  bool get autoScrollEnabled => _autoScrollEnabled;
  Future<void> setAutoScrollEnabled(bool v) async {
    if (_autoScrollEnabled == v) return;
    _autoScrollEnabled = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayAutoScrollEnabledKey, v);
  }

  // Display: chat background mask strength (0.0 - 2.0, default 1.0)
  double _chatBackgroundMaskStrength = 1.0;
  double get chatBackgroundMaskStrength => _chatBackgroundMaskStrength;
  Future<void> setChatBackgroundMaskStrength(double strength) async {
    final s = strength.clamp(0.0, 2.0);
    if (_chatBackgroundMaskStrength == s) return;
    _chatBackgroundMaskStrength = s;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setDouble(
      _displayChatBackgroundMaskStrengthKey,
      _chatBackgroundMaskStrength,
    );
  }

  // Display: chat input background opacity by theme brightness.
  static const double defaultChatInputBackgroundOpacityLight = 0.8236;
  static const double defaultChatInputBackgroundOpacityDark = 0.7396;
  double _chatInputBackgroundOpacityLight =
      defaultChatInputBackgroundOpacityLight;
  double _chatInputBackgroundOpacityDark =
      defaultChatInputBackgroundOpacityDark;
  double get chatInputBackgroundOpacityLight =>
      _chatInputBackgroundOpacityLight;
  double get chatInputBackgroundOpacityDark => _chatInputBackgroundOpacityDark;

  double chatInputBackgroundOpacityFor(Brightness brightness) {
    return brightness == Brightness.dark
        ? _chatInputBackgroundOpacityDark
        : _chatInputBackgroundOpacityLight;
  }

  Future<void> setChatInputBackgroundOpacity(
    Brightness brightness,
    double opacity,
  ) async {
    final v = opacity.clamp(0.0, 1.0);
    if (brightness == Brightness.dark) {
      if (_chatInputBackgroundOpacityDark == v) return;
      _chatInputBackgroundOpacityDark = v;
    } else {
      if (_chatInputBackgroundOpacityLight == v) return;
      _chatInputBackgroundOpacityLight = v;
    }
    notifyListeners();
    final prefs = _preferences;
    await prefs.setDouble(
      brightness == Brightness.dark
          ? _displayChatInputBackgroundOpacityDarkKey
          : _displayChatInputBackgroundOpacityLightKey,
      v,
    );
  }

  // Display: inline $...$ LaTeX rendering
  bool _enableDollarLatex = true;
  bool get enableDollarLatex => _enableDollarLatex;
  Future<void> setEnableDollarLatex(bool v) async {
    if (_enableDollarLatex == v) return;
    _enableDollarLatex = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayEnableDollarLatexKey, v);
  }

  // Display: LaTeX math rendering (inline/block)
  bool _enableMathRendering = true;
  bool get enableMathRendering => _enableMathRendering;
  Future<void> setEnableMathRendering(bool v) async {
    if (_enableMathRendering == v) return;
    _enableMathRendering = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayEnableMathRenderingKey, v);
  }

  ChatMathFont _chatMathFont = ChatMathFont.standard;
  Object? _pendingStixLoad;
  ChatMathFont get chatMathFont => _chatMathFont;
  Future<void> setChatMathFont(ChatMathFont font) =>
      _setChatMathFont(font, persist: true);

  Future<void> _setChatMathFont(
    ChatMathFont font, {
    required bool persist,
  }) async {
    if (_chatMathFont == font && _pendingStixLoad == null) return;
    if (font == ChatMathFont.stixTwo) {
      // Startup and a later user choice can await the same font registration.
      // Only the latest request should publish or persist its selection.
      final request = _pendingStixLoad = Object();
      await StixMathText.ensureLoaded();
      if (_pendingStixLoad != request) return;
    }
    _pendingStixLoad = null;
    _chatMathFont = font;
    if (!persist) return;
    notifyListeners();
    await _preferences.setString(_chatMathFontKey, font.name);
  }

  // Display: opt in to the previous inline code appearance.
  bool _useLegacyInlineCodeStyle = false;
  bool get useLegacyInlineCodeStyle => _useLegacyInlineCodeStyle;
  Future<void> setUseLegacyInlineCodeStyle(bool value) async {
    if (_useLegacyInlineCodeStyle == value) return;
    _useLegacyInlineCodeStyle = value;
    notifyListeners();
    await _preferences.setBool(_displayUseLegacyInlineCodeStyleKey, value);
  }

  // Display: retain the original fenced code block appearance by default.
  bool _useLegacyCodeBlockStyle = true;
  bool get useLegacyCodeBlockStyle => _useLegacyCodeBlockStyle;
  Future<void> setUseLegacyCodeBlockStyle(bool value) async {
    if (_useLegacyCodeBlockStyle == value) return;
    _useLegacyCodeBlockStyle = value;
    notifyListeners();
    await _preferences.setBool(_displayUseLegacyCodeBlockStyleKey, value);
  }

  bool _useLegacyDetailsBlockStyle = false;
  bool get useLegacyDetailsBlockStyle => _useLegacyDetailsBlockStyle;
  Future<void> setUseLegacyDetailsBlockStyle(bool value) async {
    if (_useLegacyDetailsBlockStyle == value) return;
    _useLegacyDetailsBlockStyle = value;
    notifyListeners();
    await _preferences.setBool(_displayUseLegacyDetailsBlockStyleKey, value);
  }

  // Display: render user messages with Markdown
  bool _enableUserMarkdown = true;
  bool get enableUserMarkdown => _enableUserMarkdown;
  Future<void> setEnableUserMarkdown(bool v) async {
    if (_enableUserMarkdown == v) return;
    _enableUserMarkdown = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayEnableUserMarkdownKey, v);
  }

  // Display: render reasoning (thinking) content with Markdown
  bool _enableReasoningMarkdown = true;
  bool get enableReasoningMarkdown => _enableReasoningMarkdown;
  Future<void> setEnableReasoningMarkdown(bool v) async {
    if (_enableReasoningMarkdown == v) return;
    _enableReasoningMarkdown = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayEnableReasoningMarkdownKey, v);
  }

  // Presentation only: changing chrome must preserve surface input state.
  bool _showGenUiHeader = true;
  bool get showGenUiHeader => _showGenUiHeader;
  Future<void> setShowGenUiHeader(bool value) async {
    if (_showGenUiHeader == value) return;
    _showGenUiHeader = value;
    notifyListeners();
    await _preferences.setBool(_displayShowGenUiHeaderKey, value);
  }

  // Display: render assistant messages with Markdown
  bool _enableAssistantMarkdown = true;
  bool get enableAssistantMarkdown => _enableAssistantMarkdown;
  Future<void> setEnableAssistantMarkdown(bool v) async {
    if (_enableAssistantMarkdown == v) return;
    _enableAssistantMarkdown = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayEnableAssistantMarkdownKey, v);
  }

  // Display: show chat list date
  bool _showChatListDate = false;
  bool get showChatListDate => _showChatListDate;
  Future<void> setShowChatListDate(bool v) async {
    if (_showChatListDate == v) return;
    _showChatListDate = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayShowChatListDateKey, v);
  }

  // Display: crop images after selecting from gallery or camera
  bool _imageCropperEnabled = false;
  bool get imageCropperEnabled => _imageCropperEnabled;
  Future<void> setImageCropperEnabled(bool v) async {
    if (_imageCropperEnabled == v) return;
    _imageCropperEnabled = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_imageCropperEnabledKey, v);
  }

  ImageUploadQuality _imageUploadQuality = ImageUploadQuality.balanced;
  ImageUploadQuality get imageUploadQuality => _imageUploadQuality;
  Future<void> setImageUploadQuality(ImageUploadQuality value) async {
    if (_imageUploadQuality == value) return;
    _imageUploadQuality = value;
    notifyListeners();
    await _preferences.setString(_imageUploadQualityKey, value.name);
  }

  int _imageCompressCustomQuality = 85;
  int get imageCompressCustomQuality => _imageCompressCustomQuality;
  Future<void> setImageCompressCustomQuality(int value) async {
    final next = value.clamp(10, 100);
    if (_imageCompressCustomQuality == next) return;
    _imageCompressCustomQuality = next;
    notifyListeners();
    await _preferences.setInt(_imageCompressCustomQualityKey, next);
  }

  bool _imageCompressTransparentEnabled = false;
  bool get imageCompressTransparentEnabled => _imageCompressTransparentEnabled;
  Future<void> setImageCompressTransparentEnabled(bool value) async {
    if (_imageCompressTransparentEnabled == value) return;
    _imageCompressTransparentEnabled = value;
    notifyListeners();
    await _preferences.setBool(_imageCompressTransparentEnabledKey, value);
  }

  // When off, `![alt](url)` in message text stays literal text instead of
  // being turned into a multimodal image part. Explicit attachments are
  // unaffected: they travel as media paths, not Markdown.
  bool _sendMarkdownImageLinksAsImages = false;
  bool get sendMarkdownImageLinksAsImages => _sendMarkdownImageLinksAsImages;
  Future<void> setSendMarkdownImageLinksAsImages(bool value) async {
    if (_sendMarkdownImageLinksAsImages == value) return;
    _sendMarkdownImageLinksAsImages = value;
    notifyListeners();
    await _preferences.setBool(_sendMarkdownImageLinksAsImagesKey, value);
  }

  ImageCompressConfig resolveImageCompressConfig() => configFor(
    _imageUploadQuality,
    custom: _imageCompressCustomQuality,
    includeTransparent: _imageCompressTransparentEnabled,
  );

  static ImageCompressConfig configFor(
    ImageUploadQuality quality, {
    int custom = 85,
    bool includeTransparent = false,
  }) {
    return switch (quality) {
      ImageUploadQuality.original => ImageCompressConfig(
        enabled: false,
        quality: 100,
        maxLongEdge: 1568,
        includeTransparent: includeTransparent,
      ),
      ImageUploadQuality.high => ImageCompressConfig(
        enabled: true,
        quality: 90,
        maxLongEdge: 2048,
        includeTransparent: includeTransparent,
      ),
      ImageUploadQuality.balanced => ImageCompressConfig(
        enabled: true,
        quality: 85,
        maxLongEdge: 1568,
        includeTransparent: includeTransparent,
      ),
      ImageUploadQuality.saver => ImageCompressConfig(
        enabled: true,
        quality: 70,
        maxLongEdge: 1024,
        includeTransparent: includeTransparent,
      ),
      ImageUploadQuality.custom => ImageCompressConfig(
        enabled: true,
        quality: custom.clamp(10, 100),
        maxLongEdge: 1568,
        includeTransparent: includeTransparent,
      ),
    };
  }

  // Display: mobile code block word wrap
  bool _mobileCodeBlockWrap = false;
  bool get mobileCodeBlockWrap => _mobileCodeBlockWrap;
  Future<void> setMobileCodeBlockWrap(bool v) async {
    if (_mobileCodeBlockWrap == v) return;
    _mobileCodeBlockWrap = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayMobileCodeBlockWrapKey, v);
  }

  // Display: auto-collapse code blocks
  bool _autoCollapseCodeBlock = false;
  bool get autoCollapseCodeBlock => _autoCollapseCodeBlock;
  Future<void> setAutoCollapseCodeBlock(bool v) async {
    if (_autoCollapseCodeBlock == v) return;
    _autoCollapseCodeBlock = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayAutoCollapseCodeBlockKey, v);
  }

  // Display: code block auto-collapse threshold (lines)
  int _autoCollapseCodeBlockLines = 2;
  int get autoCollapseCodeBlockLines => _autoCollapseCodeBlockLines;
  Future<void> setAutoCollapseCodeBlockLines(int v) async {
    final next = v.clamp(1, 999);
    if (_autoCollapseCodeBlockLines == next) return;
    _autoCollapseCodeBlockLines = next;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setInt(_displayAutoCollapseCodeBlockLinesKey, next);
  }

  // Display: collapse over-long user messages behind an expand toggle
  bool _collapseLongUserMessages = false;
  bool get collapseLongUserMessages => _collapseLongUserMessages;
  Future<void> setCollapseLongUserMessages(bool v) async {
    if (_collapseLongUserMessages == v) return;
    _collapseLongUserMessages = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayCollapseLongUserMessagesKey, v);
  }

  // Display: user message collapse threshold (characters)
  static const int defaultCollapseLongUserMessageChars = 500;
  static const int minCollapseLongUserMessageChars = 50;
  static const int maxCollapseLongUserMessageChars = 100000;
  int _collapseLongUserMessageChars = defaultCollapseLongUserMessageChars;
  int get collapseLongUserMessageChars => _collapseLongUserMessageChars;
  Future<void> setCollapseLongUserMessageChars(int v) async {
    final next = v.clamp(
      minCollapseLongUserMessageChars,
      maxCollapseLongUserMessageChars,
    );
    if (_collapseLongUserMessageChars == next) return;
    _collapseLongUserMessageChars = next;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setInt(_displayCollapseLongUserMessageCharsKey, next);
  }

  // Desktop-only: auto switch to Topics tab when changing assistant
  bool _desktopAutoSwitchTopics = false;
  bool get desktopAutoSwitchTopics => _desktopAutoSwitchTopics;
  Future<void> setDesktopAutoSwitchTopics(bool v) async {
    if (_desktopAutoSwitchTopics == v) return;
    _desktopAutoSwitchTopics = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayDesktopAutoSwitchTopicsKey, v);
  }

  bool _desktopShowWindowPinButton = false;
  bool get desktopShowWindowPinButton => _desktopShowWindowPinButton;
  Future<void> setDesktopShowWindowPinButton(bool value) async {
    if (_desktopShowWindowPinButton == value) return;
    _desktopShowWindowPinButton = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      BusinessKeyRegistry.desktopShowWindowPinButtonKey,
      value,
    );
  }

  bool _macosDockIconFollowsAppearance = false;
  bool get macosDockIconFollowsAppearance => _macosDockIconFollowsAppearance;
  Future<void> setMacosDockIconFollowsAppearance(bool value) async {
    if (_macosDockIconFollowsAppearance == value) return;
    _macosDockIconFollowsAppearance = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      BusinessKeyRegistry.macosDockIconFollowsAppearanceKey,
      value,
    );
  }

  bool _linuxHideTitleBar = false;
  bool get linuxHideTitleBar => _linuxHideTitleBar;
  Future<void> setLinuxHideTitleBar(bool value) async {
    if (!LinuxWindowService.isSupported || _linuxHideTitleBar == value) return;
    await LinuxWindowService.setTitleBarHidden(value);
    final localPreferences = await SharedPreferences.getInstance();
    await localPreferences.setBool(LinuxWindowService.hideTitleBarKey, value);
    _linuxHideTitleBar = value;
    notifyListeners();
  }

  int _desktopStartupRevision = 0;
  bool _desktopAutostartEnabled = false;
  bool get desktopAutostartEnabled => _desktopAutostartEnabled;
  bool _desktopAutostartSupported = true;
  bool get desktopAutostartSupported => _desktopAutostartSupported;
  bool _desktopAutostartBusy = false;
  bool get desktopAutostartBusy => _desktopAutostartBusy;
  bool _desktopAutostartFailed = false;
  bool get desktopAutostartFailed => _desktopAutostartFailed;
  bool _desktopAutostartHidden = false;
  bool get desktopAutostartHidden => _desktopAutostartHidden;

  Future<void> refreshDesktopStartup() async {
    if (!DesktopStartupService.isDesktop || _desktopAutostartBusy) return;
    final revision = ++_desktopStartupRevision;
    try {
      final state = await DesktopStartupService.readState();
      if (revision != _desktopStartupRevision) return;
      _desktopAutostartEnabled = state.enabled;
      _desktopAutostartSupported = state.supported;
      _desktopAutostartFailed = false;
    } catch (_) {
      if (revision != _desktopStartupRevision) return;
      _desktopAutostartFailed = true;
    }
    notifyListeners();
  }

  Future<void> setDesktopAutostartEnabled(bool enabled) async {
    if (_desktopAutostartBusy || !_desktopAutostartSupported) return;
    _desktopStartupRevision++;
    _desktopAutostartBusy = true;
    notifyListeners();
    try {
      await DesktopStartupService.setEnabled(enabled);
      final state = await DesktopStartupService.readState();
      _desktopAutostartEnabled = state.enabled;
      _desktopAutostartFailed = false;
      if (state.enabled != enabled) {
        throw StateError('Startup registration requires system approval');
      }
    } finally {
      _desktopAutostartBusy = false;
      notifyListeners();
    }
  }

  Future<void> setDesktopAutostartHidden(bool hidden) async {
    if (_desktopAutostartBusy) return;
    final next = hidden && _desktopShowTray && _desktopAutostartEnabled;
    await DesktopStartupService.setHidden(next);
    _desktopAutostartHidden = next;
    notifyListeners();
  }

  // Desktop-only: show system tray icon
  bool _desktopShowTray = false;
  bool get desktopShowTray => _desktopShowTray;
  Future<void> setDesktopShowTray(bool v) async {
    if (_desktopShowTray == v) return;
    if (!v && _desktopAutostartHidden) {
      await DesktopStartupService.setHidden(false);
      _desktopAutostartHidden = false;
    }
    _desktopShowTray = v;
    if (!_desktopShowTray && _desktopMinimizeToTrayOnClose) {
      _desktopMinimizeToTrayOnClose = false;
    }
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayDesktopShowTrayKey, _desktopShowTray);
    await prefs.setBool(
      _displayDesktopMinimizeToTrayOnCloseKey,
      _desktopMinimizeToTrayOnClose,
    );
  }

  // Desktop-only: minimize to tray when closing window
  bool _desktopMinimizeToTrayOnClose = false;
  bool get desktopMinimizeToTrayOnClose => _desktopMinimizeToTrayOnClose;
  Future<void> setDesktopMinimizeToTrayOnClose(bool v) async {
    final next = _desktopShowTray ? v : false;
    if (_desktopMinimizeToTrayOnClose == next) return;
    _desktopMinimizeToTrayOnClose = next;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(
      _displayDesktopMinimizeToTrayOnCloseKey,
      _desktopMinimizeToTrayOnClose,
    );
  }

  // Display: haptics on message generation
  bool _hapticsOnGenerate = false;
  bool get hapticsOnGenerate => _hapticsOnGenerate;
  Future<void> setHapticsOnGenerate(bool v) async {
    if (_hapticsOnGenerate == v) return;
    _hapticsOnGenerate = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHapticsOnGenerateKey, v);
  }

  // Display: keep screen on while a conversation is generating
  bool _keepScreenOnDuringGeneration = false;
  bool get keepScreenOnDuringGeneration => _keepScreenOnDuringGeneration;
  Future<void> setKeepScreenOnDuringGeneration(bool v) async {
    if (_keepScreenOnDuringGeneration == v) return;
    _keepScreenOnDuringGeneration = v;
    ScreenWakelock.setEnabled(v);
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayKeepScreenOnDuringGenerationKey, v);
  }

  // Display: haptics on drawer open/close
  bool _hapticsOnDrawer = true;
  bool get hapticsOnDrawer => _hapticsOnDrawer;
  Future<void> setHapticsOnDrawer(bool v) async {
    if (_hapticsOnDrawer == v) return;
    _hapticsOnDrawer = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHapticsOnDrawerKey, v);
  }

  // Display: global haptics master switch
  bool _hapticsGlobalEnabled = true;
  bool get hapticsGlobalEnabled => _hapticsGlobalEnabled;
  Future<void> setHapticsGlobalEnabled(bool v) async {
    if (_hapticsGlobalEnabled == v) return;
    _hapticsGlobalEnabled = v;
    // Apply immediately to service
    Haptics.setEnabled(v);
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHapticsGlobalEnabledKey, v);
  }

  // Display: iOS-style switch haptics only
  bool _hapticsIosSwitch = true;
  bool get hapticsIosSwitch => _hapticsIosSwitch;
  Future<void> setHapticsIosSwitch(bool v) async {
    if (_hapticsIosSwitch == v) return;
    _hapticsIosSwitch = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHapticsIosSwitchKey, v);
  }

  // Display: list item tap haptics (e.g., rows in settings pages)
  bool _hapticsOnListItemTap = true;
  bool get hapticsOnListItemTap => _hapticsOnListItemTap;
  Future<void> setHapticsOnListItemTap(bool v) async {
    if (_hapticsOnListItemTap == v) return;
    _hapticsOnListItemTap = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHapticsOnListItemTapKey, v);
  }

  // Display: card tap haptics (e.g., Assistant cards etc.)
  bool _hapticsOnCardTap = true;
  bool get hapticsOnCardTap => _hapticsOnCardTap;
  Future<void> setHapticsOnCardTap(bool v) async {
    if (_hapticsOnCardTap == v) return;
    _hapticsOnCardTap = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayHapticsOnCardTapKey, v);
  }

  // Check for a software update once at startup.
  bool _autoCheckAppUpdates = true;
  bool get autoCheckAppUpdates => _autoCheckAppUpdates;
  Future<void> setAutoCheckAppUpdates(bool v) async {
    if (_autoCheckAppUpdates == v) return;
    _autoCheckAppUpdates = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_autoCheckAppUpdatesKey, v);
  }

  // Sidebar layout and entry preferences.
  SidebarLayout _mobileSidebarLayout = SidebarPreset.current.layout;
  SidebarLayout get mobileSidebarLayout => _mobileSidebarLayout;
  Future<void> setMobileSidebarLayout(SidebarLayout layout) async {
    if (layout.style == _mobileSidebarLayout.style &&
        listEquals(layout.order, _mobileSidebarLayout.order)) {
      return;
    }
    _mobileSidebarLayout = layout;
    notifyListeners();
    await _preferences.setMany({
      BusinessKeyRegistry.mobileSidebarStyleKey: layout.style.name,
      BusinessKeyRegistry.mobileSidebarBlockOrderKey: [
        for (final block in layout.order) block.id,
      ],
    });
  }

  bool _centerMobileSidebarSearch = false;
  bool get centerMobileSidebarSearch => _centerMobileSidebarSearch;
  Future<void> setCenterMobileSidebarSearch(bool value) async {
    if (value == _centerMobileSidebarSearch) return;
    _centerMobileSidebarSearch = value;
    notifyListeners();
    await _preferences.setBool(
      BusinessKeyRegistry.mobileSidebarCenterSearchKey,
      value,
    );
  }

  Map<SidebarEntry, SidebarVisibility> _mobileSidebarEntries =
      defaultMobileSidebarEntries;
  Map<SidebarEntry, SidebarVisibility> get mobileSidebarEntries =>
      _mobileSidebarEntries;
  Future<void> setMobileSidebarEntries(
    Map<SidebarEntry, SidebarVisibility> entries,
  ) async {
    _mobileSidebarEntries = Map.unmodifiable(entries);
    notifyListeners();
    await _preferences.setString(
      BusinessKeyRegistry.mobileSidebarEntriesKey,
      encodeSidebarEntries(entries),
    );
  }

  Map<SidebarEntry, SidebarVisibility> _desktopRailEntries =
      defaultDesktopSidebarEntries;
  Map<SidebarEntry, SidebarVisibility> get desktopRailEntries =>
      _desktopRailEntries;
  Future<void> setDesktopRailEntries(
    Map<SidebarEntry, SidebarVisibility> entries,
  ) async {
    _desktopRailEntries = Map.unmodifiable(entries);
    notifyListeners();
    await _preferences.setString(
      BusinessKeyRegistry.desktopRailEntriesKey,
      encodeSidebarEntries(entries),
    );
  }

  bool _mediaEntrySeen = false;
  bool get mediaEntrySeen => _mediaEntrySeen;
  Future<void> markMediaEntrySeen() async {
    if (_mediaEntrySeen) return;
    _mediaEntrySeen = true;
    notifyListeners();
    await _preferences.setBool(BusinessKeyRegistry.mediaEntrySeenKey, true);
  }

  bool _showSidebarCustomizeInMore = true;
  bool get showSidebarCustomizeInMore => _showSidebarCustomizeInMore;
  Future<void> setShowSidebarCustomizeInMore(bool value) async {
    if (value == _showSidebarCustomizeInMore) return;
    _showSidebarCustomizeInMore = value;
    notifyListeners();
    await _preferences.setBool(
      BusinessKeyRegistry.mobileSidebarShowCustomizeKey,
      value,
    );
  }

  bool _hideSidebarSingleAssistant = false;
  bool get hideSidebarSingleAssistant => _hideSidebarSingleAssistant;
  Future<void> setHideSidebarSingleAssistant(bool value) async {
    if (value == _hideSidebarSingleAssistant) return;
    _hideSidebarSingleAssistant = value;
    notifyListeners();
    await _preferences.setBool(
      BusinessKeyRegistry.mobileSidebarHideSingleAssistantKey,
      value,
    );
  }

  bool _keepSidebarOpenOnAssistantTap = false;
  bool get keepSidebarOpenOnAssistantTap => _keepSidebarOpenOnAssistantTap;
  Future<void> setKeepSidebarOpenOnAssistantTap(bool v) async {
    if (_keepSidebarOpenOnAssistantTap == v) return;
    _keepSidebarOpenOnAssistantTap = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayKeepSidebarOpenOnAssistantTapKey, v);
  }

  // Display: keep sidebar open when switching topics (mobile)
  bool _keepSidebarOpenOnTopicTap = false;
  bool get keepSidebarOpenOnTopicTap => _keepSidebarOpenOnTopicTap;
  Future<void> setKeepSidebarOpenOnTopicTap(bool v) async {
    if (_keepSidebarOpenOnTopicTap == v) return;
    _keepSidebarOpenOnTopicTap = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayKeepSidebarOpenOnTopicTapKey, v);
  }

  // Display: keep assistant list expanded when closing sidebar (mobile)
  bool _keepAssistantListExpandedOnSidebarClose = false;
  bool get keepAssistantListExpandedOnSidebarClose =>
      _keepAssistantListExpandedOnSidebarClose;
  Future<void> setKeepAssistantListExpandedOnSidebarClose(bool v) async {
    if (_keepAssistantListExpandedOnSidebarClose == v) return;
    _keepAssistantListExpandedOnSidebarClose = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_displayKeepAssistantListExpandedOnSidebarCloseKey, v);
  }

  // Network: request logging (debug)
  bool _requestLogEnabled = true;
  bool get requestLogEnabled => _requestLogEnabled;
  Future<void> setRequestLogEnabled(bool v) async {
    if (_requestLogEnabled == v) return;
    _requestLogEnabled = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_requestLogEnabledKey, v);
    await RequestLogger.setEnabled(v);
  }

  bool _contextLogEnabled = true;
  bool get contextLogEnabled => _contextLogEnabled;
  Future<void> setContextLogEnabled(bool v) async {
    if (_contextLogEnabled == v) return;
    _contextLogEnabled = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_contextLogEnabledKey, v);
    await ContextLogger.setEnabled(v);
  }

  // Flutter: runtime logging (debug)
  bool _flutterLogEnabled = false;
  bool get flutterLogEnabled => _flutterLogEnabled;
  Future<void> setFlutterLogEnabled(bool v) async {
    if (_flutterLogEnabled == v) return;
    _flutterLogEnabled = v;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_flutterLogEnabledKey, v);
    await FlutterLogger.setEnabled(v);
  }

  Future<void> incrementAppLaunchCount() async {
    final prefs = _preferences;
    final next = (prefs.getInt(_appLaunchCountKey) ?? _appLaunchCount) + 1;
    _appLaunchCount = next;
    await prefs.setInt(_appLaunchCountKey, next);
    notifyListeners();
  }

  // Log settings: save output
  bool _logSaveOutput = false;
  bool get logSaveOutput => _logSaveOutput;
  Future<void> setLogSaveOutput(bool v) async {
    if (_logSaveOutput == v) return;
    _logSaveOutput = v;
    RequestLogger.saveOutput = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_logSaveOutputKey, v);
  }

  // Log settings: omit inline base64 images/files
  bool _logElideLargePayloads = true;
  bool get logElideLargePayloads => _logElideLargePayloads;
  Future<void> setLogElideLargePayloads(bool v) async {
    if (_logElideLargePayloads == v) return;
    _logElideLargePayloads = v;
    RequestLogger.elideLargePayloads = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_logElideLargePayloadsKey, v);
  }

  int get subagentConcurrency =>
      (_preferences.getInt('subagent_concurrency') ?? 3).clamp(1, 8);
  int get subagentMaxRequests =>
      max(1, _preferences.getInt('subagent_max_requests') ?? 40);

  // Bound the model enum sent with every request that advertises delegation.
  static const maxSubagentModels = 12;
  List<ModelRoute> _subagentModels = const [];
  List<ModelRoute> get subagentModels => _subagentModels;

  // Either half of a model route can contain "::". Store the pair intact.
  static List<ModelRoute> _readSubagentModels(Object? raw) {
    if (raw is! String) return const [];
    try {
      final pairs = jsonDecode(raw);
      if (pairs is! List) return const [];
      final routes = <ModelRoute>{};
      for (final pair in pairs) {
        if (pair case [
          String provider,
          String id,
        ] when provider.isNotEmpty && id.isNotEmpty) {
          routes.add((providerKey: provider, modelId: id));
          if (routes.length == maxSubagentModels) break;
        }
      }
      return List.unmodifiable(routes);
    } on FormatException {
      return const [];
    }
  }

  Future<void> setSubagentModels(Iterable<ModelRoute> models) =>
      _preferences.runExclusiveMutation(() => _saveSubagentModels(models));

  Future<void> _saveSubagentModels(Iterable<ModelRoute> models) async {
    final next = List<ModelRoute>.unmodifiable(
      models.toSet().take(maxSubagentModels),
    );
    if (listEquals(_subagentModels, next)) return;
    await _preferences.setString(
      BusinessKeyRegistry.subagentModelsKey,
      jsonEncode([
        for (final m in next) [m.providerKey, m.modelId],
      ]),
    );
    _subagentModels = next;
    notifyListeners();
  }

  Future<void> _clearSubagentModels(String provider, [String? model]) =>
      _preferences.runExclusiveMutation(() async {
        if (_subagentModels.isEmpty) return;
        await _saveSubagentModels(
          _subagentModels.where(
            (route) =>
                route.providerKey != provider ||
                (model != null && route.modelId != model),
          ),
        );
      });

  Future<void> setSubagentConcurrency(int value) async {
    await _preferences.setInt('subagent_concurrency', value.clamp(1, 8));
    notifyListeners();
  }

  Future<void> setSubagentMaxRequests(int value) async {
    await _preferences.setInt('subagent_max_requests', max(1, value));
    notifyListeners();
  }

  int _attachmentRetentionDays = AttachmentRetention.defaultDays;
  int get attachmentRetentionDays => _attachmentRetentionDays;
  Future<void> setAttachmentRetentionDays(int days) async {
    final value = AttachmentRetention.days(days);
    await _preferences.setInt(AttachmentRetention.preferenceKey, value);
    _attachmentRetentionDays = value;
    notifyListeners();
  }

  // Log settings: auto-delete (days)
  int _logAutoDeleteDays = 0;
  int get logAutoDeleteDays => _logAutoDeleteDays;
  Future<void> setLogAutoDeleteDays(int v) async {
    if (_logAutoDeleteDays == v) return;
    _logAutoDeleteDays = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setInt(_logAutoDeleteDaysKey, v);
    RequestLogger.cleanupLogs(autoDeleteDays: v, maxSizeMB: _logMaxSizeMB);
  }

  // Log settings: max log size (MB)
  int _logMaxSizeMB = 50;
  int get logMaxSizeMB => _logMaxSizeMB;
  Future<void> setLogMaxSizeMB(int v) async {
    if (_logMaxSizeMB == v) return;
    _logMaxSizeMB = v;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setInt(_logMaxSizeMBKey, v);
    RequestLogger.cleanupLogs(autoDeleteDays: _logAutoDeleteDays, maxSizeMB: v);
  }

  // Search service settings
  Future<bool> unlockKelivoSearch() async {
    if (_searchServices.any((s) => s is KelivoOptions)) return false;
    await setSearchServices([
      ..._searchServices,
      KelivoOptions(id: KelivoOptions.builtInId),
    ]);
    return true;
  }

  Future<bool> updateSearchService(
    SearchServiceOptions service, {
    required AvatarConfig? avatar,
    SearchServiceOptions? expected,
  }) async {
    final index = _searchServices.indexWhere((item) => item.id == service.id);
    if (index < 0 ||
        expected != null &&
            !const DeepCollectionEquality().equals(
              _searchServices[index].toJson(),
              expected.toJson(),
            )) {
      return false;
    }
    if (avatar == null) {
      _searchServiceAvatars.remove(service.id);
    } else {
      _searchServiceAvatars[service.id] = avatar;
    }
    final services = List<SearchServiceOptions>.of(_searchServices);
    services[index] = service;
    await setSearchServices(services);
    return true;
  }

  Future<void> setSearchServices(List<SearchServiceOptions> services) async {
    final selectedId = _searchServices
        .elementAtOrNull(_searchServiceSelected)
        ?.id;
    _searchServices = List.from(services);
    final serviceIds = _searchServices.map((service) => service.id).toSet();
    _searchServiceAvatars.removeWhere((id, _) => !serviceIds.contains(id));
    final nextFetchMode = WebFetchService.effectiveMode(
      _webFetchMode,
      _searchServices,
    );
    final resetFetchMode = _webFetchMode != nextFetchMode;
    _webFetchMode = nextFetchMode;
    final nextIndex = _searchServices.indexWhere((s) => s.id == selectedId);
    _searchServiceSelected = nextIndex >= 0
        ? nextIndex
        : _searchServiceSelected.clamp(
            0,
            _searchServices.isEmpty ? 0 : _searchServices.length - 1,
          );
    notifyListeners();
    await _persistSearchServices(saveFetchMode: resetFetchMode);
  }

  // A backup merge only sees stored rows. Save the presets with the first
  // choice that refers to their order (search) or IDs (page reader).
  bool get _hasUnsavedSearchPresets {
    final saved = _preferences.getString(_searchServicesKey);
    return saved == null || saved == '[]';
  }

  Future<void> _persistSearchServices({bool saveFetchMode = false}) async {
    await _preferences.setMany({
      _searchServicesKey: jsonEncode([
        for (final service in _searchServices)
          {
            ...service.toJson(),
            if (_searchServiceAvatars[service.id] case final avatar?)
              'avatar': avatar.toJson(),
          },
      ]),
      _searchSelectedKey: _searchServiceSelected,
      if (saveFetchMode) _webFetchModeKey: _webFetchMode,
    });
  }

  Future<void> setSearchCommonOptions(SearchCommonOptions options) async {
    _searchCommonOptions = options;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setString(_searchCommonKey, jsonEncode(options.toJson()));
  }

  Future<void> setSearchServiceSelected(int index) async {
    _searchServiceSelected = index.clamp(
      0,
      _searchServices.isNotEmpty ? _searchServices.length - 1 : 0,
    );
    notifyListeners();
    if (_hasUnsavedSearchPresets) {
      await _persistSearchServices();
    } else {
      await _preferences.setInt(_searchSelectedKey, _searchServiceSelected);
    }
  }

  Future<void> setSearchEnabled(bool enabled) async {
    _searchEnabled = enabled;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_searchEnabledKey, enabled);
  }

  Future<void> setSearchAutoTestOnLaunch(bool enabled) async {
    _searchAutoTestOnLaunch = enabled;
    notifyListeners();
    final prefs = _preferences;
    await prefs.setBool(_searchAutoTestOnLaunchKey, enabled);
  }

  Future<void> setWebFetchMode(String mode) async {
    _webFetchMode = WebFetchService.effectiveMode(mode, _searchServices);
    notifyListeners();
    if (_hasUnsavedSearchPresets &&
        _searchServices.any((service) => service.id == _webFetchMode)) {
      await _persistSearchServices(saveFetchMode: true);
    } else {
      await _preferences.setString(_webFetchModeKey, _webFetchMode);
    }
  }

  // Combined update for settings
  Future<void> updateSettings(SettingsProvider newSettings) async {
    if (!listEquals(_searchServices, newSettings._searchServices)) {
      await setSearchServices(newSettings._searchServices);
    }
    if (_searchCommonOptions != newSettings._searchCommonOptions) {
      await setSearchCommonOptions(newSettings._searchCommonOptions);
    }
    if (_searchServiceSelected != newSettings._searchServiceSelected) {
      await setSearchServiceSelected(newSettings._searchServiceSelected);
    }
    if (_searchEnabled != newSettings._searchEnabled) {
      await setSearchEnabled(newSettings._searchEnabled);
    }
    if (_searchAutoTestOnLaunch != newSettings._searchAutoTestOnLaunch) {
      await setSearchAutoTestOnLaunch(newSettings._searchAutoTestOnLaunch);
    }
    if (_webFetchMode != newSettings._webFetchMode) {
      await setWebFetchMode(newSettings._webFetchMode);
    }
  }

  SettingsProvider copyWith({
    List<SearchServiceOptions>? searchServices,
    SearchCommonOptions? searchCommonOptions,
    int? searchServiceSelected,
    bool? searchEnabled,
    bool? searchAutoTestOnLaunch,
    String? webFetchMode,
  }) {
    final copy = SettingsProvider._withoutLoad(_preferences);
    copy._terminalFontFamily = _terminalFontFamily;
    copy._terminalFontLocalPath = _terminalFontLocalPath;
    copy._searchServices = searchServices ?? _searchServices;
    copy._searchCommonOptions = searchCommonOptions ?? _searchCommonOptions;
    copy._searchServiceSelected =
        searchServiceSelected ?? _searchServiceSelected;
    copy._searchEnabled = searchEnabled ?? _searchEnabled;
    copy._searchAutoTestOnLaunch =
        searchAutoTestOnLaunch ?? _searchAutoTestOnLaunch;
    copy._webFetchMode = webFetchMode ?? _webFetchMode;
    copy._ttsServices = _ttsServices;
    copy._selectedTtsServiceId = _selectedTtsServiceId;
    copy._ttsAutoPlayAssistantReplies = _ttsAutoPlayAssistantReplies;
    copy._ttsTextSelectionMode = _ttsTextSelectionMode;
    copy._asrServices = _asrServices;
    copy._selectedAsrServiceId = _selectedAsrServiceId;
    // Copy other fields
    copy._backupEncryptionEnabled = _backupEncryptionEnabled;
    copy._backupEncryptionPassword = _backupEncryptionPassword;
    copy._providersOrder = _providersOrder;
    copy._themeMode = _themeMode;
    copy._themePaletteId = _themePaletteId;
    copy._useDynamicColor = _useDynamicColor;
    copy._customThemes = _customThemes;
    copy._selectedCustomThemeId = _selectedCustomThemeId;
    copy._providerConfigs = _providerConfigs;
    copy._clientCertificates = _clientCertificates;
    copy._quotaRemaining = _quotaRemaining;
    copy._balanceRefreshInterval = _balanceRefreshInterval;
    copy._balanceRefreshOnReply = _balanceRefreshOnReply;
    copy._pinnedModels.addAll(_pinnedModels);
    copy._subagentModels = _subagentModels;
    copy._collapsedModelSelectorGroups = _collapsedModelSelectorGroups;
    copy._currentModelProvider = _currentModelProvider;
    copy._currentModelId = _currentModelId;
    copy._perChatModelEnabled = _perChatModelEnabled;
    copy._creationModelKeys.addAll(_creationModelKeys);
    copy._promptEnhancePrompt = _promptEnhancePrompt;
    copy._titleModelProvider = _titleModelProvider;
    copy._titleModelId = _titleModelId;
    copy._titleGenerationEnabled = _titleGenerationEnabled;
    copy._titleOnFirstMessage = _titleOnFirstMessage;
    copy._titlePrompt = _titlePrompt;
    copy._summaryModelProvider = _summaryModelProvider;
    copy._summaryModelId = _summaryModelId;
    copy._summaryPrompt = _summaryPrompt;
    copy._suggestionModelProvider = _suggestionModelProvider;
    copy._suggestionModelId = _suggestionModelId;
    copy._suggestionGenerationEnabled = _suggestionGenerationEnabled;
    copy._suggestionPrompt = _suggestionPrompt;
    copy._insertSuggestionOnTapOnly = _insertSuggestionOnTapOnly;
    copy._compressModelProvider = _compressModelProvider;
    copy._compressModelId = _compressModelId;
    copy._compressPrompt = _compressPrompt;
    copy._compressionDefaults = _compressionDefaults;
    copy._compressLimitMode = _compressLimitMode;
    copy._nativeCompression = _nativeCompression;
    copy._compressNewConversation = _compressNewConversation;
    copy._compressKeepUserMessages = _compressKeepUserMessages;
    copy._compressMaxChars = _compressMaxChars;
    copy._translateModelProvider = _translateModelProvider;
    copy._translateModelId = _translateModelId;
    copy._translatePrompt = _translatePrompt;
    copy._translateTargetLang = _translateTargetLang;
    copy._visibleTranslationLanguages = _visibleTranslationLanguages;
    copy._customTranslationLanguages = _customTranslationLanguages;
    copy._ocrModelProvider = _ocrModelProvider;
    copy._ocrModelId = _ocrModelId;
    copy._ocrPrompt = _ocrPrompt;
    copy._ocrEnabled = _ocrEnabled;
    copy._reasoningChoiceByModel = Map<String, ReasoningRequest>.from(
      _reasoningChoiceByModel,
    );
    copy._titleGenerationThinkingEnabled = _titleGenerationThinkingEnabled;
    copy._summaryGenerationThinkingEnabled = _summaryGenerationThinkingEnabled;
    copy._suggestionGenerationThinkingEnabled =
        _suggestionGenerationThinkingEnabled;
    copy._compressGenerationThinkingEnabled =
        _compressGenerationThinkingEnabled;
    copy._translateGenerationThinkingEnabled =
        _translateGenerationThinkingEnabled;
    copy._ocrGenerationThinkingEnabled = _ocrGenerationThinkingEnabled;
    copy._memoryModelProvider = _memoryModelProvider;
    copy._memoryModelId = _memoryModelId;
    copy._memoryModelThinkingEnabled = _memoryModelThinkingEnabled;
    copy._memoryPromptLang = _memoryPromptLang;
    copy._memoryTraceEnabled = _memoryTraceEnabled;
    copy._legacyMemoryMode = _legacyMemoryMode;
    copy._legacyMemoryPromptZh = _legacyMemoryPromptZh;
    copy._legacyMemoryPromptEn = _legacyMemoryPromptEn;
    copy._memoryRulesPromptZh = _memoryRulesPromptZh;
    copy._memoryRulesPromptEn = _memoryRulesPromptEn;
    copy._memoryGatePromptZh = _memoryGatePromptZh;
    copy._memoryGatePromptEn = _memoryGatePromptEn;
    copy._memoryExtractPromptZh = _memoryExtractPromptZh;
    copy._memoryExtractPromptEn = _memoryExtractPromptEn;
    copy._memorySmartAddPromptZh = _memorySmartAddPromptZh;
    copy._memorySmartAddPromptEn = _memorySmartAddPromptEn;
    copy._memorySmartAddBatchPromptZh = _memorySmartAddBatchPromptZh;
    copy._memorySmartAddBatchPromptEn = _memorySmartAddBatchPromptEn;
    copy._memoryProfileDistillPromptZh = _memoryProfileDistillPromptZh;
    copy._memoryProfileDistillPromptEn = _memoryProfileDistillPromptEn;
    copy._memoryMigratePromptZh = _memoryMigratePromptZh;
    copy._memoryMigratePromptEn = _memoryMigratePromptEn;
    copy._memoryMigrationBatchSize = _memoryMigrationBatchSize;
    copy._memoryInjectionMaxItems = _memoryInjectionMaxItems;
    copy._desktopFullWidthChat = _desktopFullWidthChat;
    copy._showUserAvatar = _showUserAvatar;
    copy._showModelIcon = _showModelIcon;
    copy._showModelNameTimestamp = _showModelNameTimestamp;
    copy._showTokenStats = _showTokenStats;
    copy._showTotalTokens = _showTotalTokens;
    copy._showConversationTokens = _showConversationTokens;
    copy._showConversationCost = _showConversationCost;
    copy._tokenFooterPlacement = _tokenFooterPlacement;
    copy._tokenFooterItems = _tokenFooterItems;
    copy._useEnglishTokenFooter = _useEnglishTokenFooter;
    copy._showUserNameTimestamp = _showUserNameTimestamp;
    copy._showUserMessageActions = _showUserMessageActions;
    copy._showUserName = _showUserName;
    copy._showUserTimestamp = _showUserTimestamp;
    copy._showModelName = _showModelName;
    copy._showModelTimestamp = _showModelTimestamp;
    copy._usageCurrency = _usageCurrency;
    copy._showThinkingCards = _showThinkingCards;
    copy._showThinkingTranslation = _showThinkingTranslation;
    copy._showToolCards = _showToolCards;
    copy._inlineChatImages = _inlineChatImages;
    copy._showChatImageInfo = _showChatImageInfo;
    copy._showChatImageLink = _showChatImageLink;
    copy._showProducedFiles = _showProducedFiles;
    copy._showReasoningLevelBadge = _showReasoningLevelBadge;
    copy._mobileModelSelectorTwoLine = _mobileModelSelectorTwoLine;
    copy._mobileModelSelectorRightRail = _mobileModelSelectorRightRail;
    copy._mobileModelSelectorAutoExpand = _mobileModelSelectorAutoExpand;
    copy._iosNativeSelectionMenuEnabled = _iosNativeSelectionMenuEnabled;
    copy._autoCollapseThinking = _autoCollapseThinking;
    copy._collapseThinkingSteps = _collapseThinkingSteps;
    copy._showToolResultSummary = _showToolResultSummary;
    copy._hideToolResultImages = _hideToolResultImages;
    copy._showBrowserPageCards = _showBrowserPageCards;
    copy._regenerateDeleteTrailingMessages = _regenerateDeleteTrailingMessages;
    copy._showRegenerateConfirmDialog = _showRegenerateConfirmDialog;
    copy._forkKeepMessageVersions = _forkKeepMessageVersions;
    copy._keepThinkingAndToolCardsWhenEditingAssistant =
        _keepThinkingAndToolCardsWhenEditingAssistant;
    copy._showMessageNavButtons = _showMessageNavButtons;
    copy._mobileMessageNavButtonsMode = _mobileMessageNavButtonsMode;
    copy._useNewAssistantAvatarUx = _useNewAssistantAvatarUx;
    copy._showProviderInModelCapsule = _showProviderInModelCapsule;
    copy._showProviderInChatMessage = _showProviderInChatMessage;
    copy._hapticsOnGenerate = _hapticsOnGenerate;
    copy._keepScreenOnDuringGeneration = _keepScreenOnDuringGeneration;
    copy._hapticsOnDrawer = _hapticsOnDrawer;
    copy._hapticsGlobalEnabled = _hapticsGlobalEnabled;
    copy._hapticsIosSwitch = _hapticsIosSwitch;
    copy._hapticsOnListItemTap = _hapticsOnListItemTap;
    copy._hapticsOnCardTap = _hapticsOnCardTap;
    copy._autoCheckAppUpdates = _autoCheckAppUpdates;
    copy._keepSidebarOpenOnAssistantTap = _keepSidebarOpenOnAssistantTap;
    copy._mobileSidebarLayout = _mobileSidebarLayout;
    copy._centerMobileSidebarSearch = _centerMobileSidebarSearch;
    copy._mobileSidebarEntries = _mobileSidebarEntries;
    copy._desktopRailEntries = _desktopRailEntries;
    copy._mediaEntrySeen = _mediaEntrySeen;
    copy._showSidebarCustomizeInMore = _showSidebarCustomizeInMore;
    copy._hideSidebarSingleAssistant = _hideSidebarSingleAssistant;
    copy._keepSidebarOpenOnTopicTap = _keepSidebarOpenOnTopicTap;
    copy._keepAssistantListExpandedOnSidebarClose =
        _keepAssistantListExpandedOnSidebarClose;
    copy._requestLogEnabled = _requestLogEnabled;
    copy._contextLogEnabled = _contextLogEnabled;
    copy._flutterLogEnabled = _flutterLogEnabled;
    copy._logSaveOutput = _logSaveOutput;
    copy._logElideLargePayloads = _logElideLargePayloads;
    copy._logAutoDeleteDays = _logAutoDeleteDays;
    copy._attachmentRetentionDays = _attachmentRetentionDays;
    copy._logMaxSizeMB = _logMaxSizeMB;
    copy._appLaunchCount = _appLaunchCount;
    copy._newChatOnLaunch = _newChatOnLaunch;
    copy._newChatOnAssistantSwitch = _newChatOnAssistantSwitch;
    copy._newChatAfterDelete = _newChatAfterDelete;
    copy._longPasteAsFile = _longPasteAsFile;
    copy._longPasteAsFileThreshold = _longPasteAsFileThreshold;
    copy._textAttachmentLimitMiB = _textAttachmentLimitMiB;
    copy._mobileBackground = _mobileBackground;
    copy._desktopSendShortcut = _desktopSendShortcut;
    copy._desktopMessageNavButtonsMode = _desktopMessageNavButtonsMode;
    copy._chatFontScale = _chatFontScale;
    copy._codeFontSize = _codeFontSize;
    copy._autoScrollEnabled = _autoScrollEnabled;
    copy._enableDollarLatex = _enableDollarLatex;
    copy._enableMathRendering = _enableMathRendering;
    copy._chatMathFont = _chatMathFont;
    copy._useLegacyInlineCodeStyle = _useLegacyInlineCodeStyle;
    copy._useLegacyCodeBlockStyle = _useLegacyCodeBlockStyle;
    copy._useLegacyDetailsBlockStyle = _useLegacyDetailsBlockStyle;
    copy._enableUserMarkdown = _enableUserMarkdown;
    copy._enableReasoningMarkdown = _enableReasoningMarkdown;
    copy._enableAssistantMarkdown = _enableAssistantMarkdown;
    copy._showGenUiHeader = _showGenUiHeader;
    copy._showChatListDate = _showChatListDate;
    copy._autoCollapseCodeBlock = _autoCollapseCodeBlock;
    copy._autoCollapseCodeBlockLines = _autoCollapseCodeBlockLines;
    copy._collapseLongUserMessages = _collapseLongUserMessages;
    copy._collapseLongUserMessageChars = _collapseLongUserMessageChars;
    copy._desktopAutoSwitchTopics = _desktopAutoSwitchTopics;
    copy._linuxHideTitleBar = _linuxHideTitleBar;
    copy._macosDockIconFollowsAppearance = _macosDockIconFollowsAppearance;
    copy._desktopShowWindowPinButton = _desktopShowWindowPinButton;
    copy._desktopAutostartEnabled = _desktopAutostartEnabled;
    copy._desktopAutostartSupported = _desktopAutostartSupported;
    copy._desktopAutostartHidden = _desktopAutostartHidden;
    copy._desktopAutostartFailed = _desktopAutostartFailed;
    copy._desktopShowTray = _desktopShowTray;
    copy._desktopMinimizeToTrayOnClose = _desktopMinimizeToTrayOnClose;
    copy._usePureBackground = _usePureBackground;
    copy._useLayeredSurfaces = _useLayeredSurfaces;
    copy._useLayeredSheetTiles = _useLayeredSheetTiles;
    copy._showAssistantBodyBubble = _showAssistantBodyBubble;
    copy._assistantBubbleFitContent = _assistantBubbleFitContent;
    copy._assistantBubbleSplitParagraphs = _assistantBubbleSplitParagraphs;
    copy._chatMessageBackgroundStyle = _chatMessageBackgroundStyle;
    copy._chatBubbleStyleOverrides = _chatBubbleStyleOverrides;
    copy._userChatBubbleStyleOverrides = _userChatBubbleStyleOverrides;
    copy._thinkingToolCardStyle = _thinkingToolCardStyle;
    copy._toolSchemaOverrides = Map<String, ToolSchemaOverride>.from(
      _toolSchemaOverrides,
    );
    copy._mobileAssistantEditTabOrder = _mobileAssistantEditTabOrder;
    copy._hiddenMobileAssistantEditTabs = _hiddenMobileAssistantEditTabs;
    copy._mobileAssistantDetailOutlineEnabled =
        _mobileAssistantDetailOutlineEnabled;
    return copy;
  }
}

String _nonEmptyOr(String? value, String fallback) {
  if (value == null || value.trim().isEmpty) return fallback;
  return value;
}

String _normalizeProxyHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[') && h.endsWith(']') && h.length > 2) {
    h = h.substring(1, h.length - 1);
  }
  final zoneIndex = h.indexOf('%');
  if (zoneIndex > 0) {
    h = h.substring(0, zoneIndex);
  }
  if (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  return h;
}

bool _shouldBypassProxy(String host, String bypassRules) {
  final h = _normalizeProxyHost(host);
  if (h.isEmpty) return false;

  final rules = bypassRules.split(RegExp(r'[,;\s]+'));
  for (final rawRule in rules) {
    final rule = rawRule.trim();
    if (rule.isEmpty) continue;
    final r = rule.toLowerCase();

    if (r == '*') return true;

    if (r.startsWith('*.') || r.startsWith('*')) {
      final suffix = r.substring(1);
      if (suffix.isNotEmpty && h.endsWith(suffix)) return true;
      continue;
    }

    if (r.contains('/')) {
      final addr = InternetAddress.tryParse(h);
      if (addr != null && _matchesCidr(addr, r)) return true;
      continue;
    }

    if (h == r) return true;
  }

  return false;
}

BigInt _bytesToBigInt(List<int> bytes) {
  var n = BigInt.zero;
  for (final b in bytes) {
    n = (n << 8) | BigInt.from(b);
  }
  return n;
}

BigInt _internetAddressToBigInt(InternetAddress addr) =>
    _bytesToBigInt(addr.rawAddress);

bool _matchesCidr(InternetAddress addr, String cidr) {
  final parts = cidr.split('/');
  if (parts.length != 2) return false;
  final networkStr = parts[0].trim();
  final prefixLen = int.tryParse(parts[1].trim());
  if (prefixLen == null) return false;
  final network = InternetAddress.tryParse(networkStr);
  if (network == null) return false;

  if (addr.type != network.type) return false;
  final totalBits = addr.type == InternetAddressType.IPv4 ? 32 : 128;
  if (prefixLen < 0 || prefixLen > totalBits) return false;

  final mask = prefixLen == 0
      ? BigInt.zero
      : ((BigInt.one << prefixLen) - BigInt.one) << (totalBits - prefixLen);

  final a = _internetAddressToBigInt(addr);
  final n = _internetAddressToBigInt(network);
  return (a & mask) == (n & mask);
}

class _ProxyHttpOverrides extends HttpOverrides {
  final String host;
  final int port;
  final String? username;
  final String? password;
  final String bypassRules;
  _ProxyHttpOverrides({
    required this.host,
    required this.port,
    this.username,
    this.password,
    required this.bypassRules,
  });
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (uri) => _shouldBypassProxy(uri.host, bypassRules)
        ? 'DIRECT'
        : 'PROXY $host:$port';
    if (username != null && username!.isNotEmpty) {
      client.addProxyCredentials(
        host,
        port,
        '',
        HttpClientBasicCredentials(username!, password ?? ''),
      );
    }
    return client;
  }
}

class _SocksProxyHttpOverrides extends HttpOverrides {
  final String host;
  final int port;
  final String? username;
  final String? password;
  final String bypassRules;
  _SocksProxyHttpOverrides({
    required this.host,
    required this.port,
    this.username,
    this.password,
    required this.bypassRules,
  });
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    Future<InternetAddress?>? proxyAddrFuture;

    ConnectionTask<Socket> directConnection(Uri uri) {
      if (uri.scheme == 'https') {
        final Future<SecureSocket> socket = SecureSocket.connect(
          uri.host,
          uri.port,
          context: context,
        );
        return ConnectionTask.fromSocket(
          socket,
          () async => (await socket).close(),
        );
      }
      final Future<Socket> socket = Socket.connect(uri.host, uri.port);
      return ConnectionTask.fromSocket(
        socket,
        () async => (await socket).close(),
      );
    }

    Future<InternetAddress?> resolveProxyAddress() async {
      final parsed = InternetAddress.tryParse(host);
      if (parsed != null) return parsed;
      proxyAddrFuture ??= InternetAddress.lookup(
        host,
      ).then((list) => list.isNotEmpty ? list.first : null);
      try {
        return await proxyAddrFuture;
      } catch (_) {
        return null;
      }
    }

    try {
      client.connectionFactory = (uri, proxyHost, proxyPort) async {
        if (_shouldBypassProxy(uri.host, bypassRules)) {
          return directConnection(uri);
        }

        final proxyAddr = await resolveProxyAddress();
        if (proxyAddr == null) {
          // Preserve previous behavior: if proxy cannot be configured, fall back to direct.
          return directConnection(uri);
        }

        final proxies = <socks.ProxySettings>[
          socks.ProxySettings(
            proxyAddr,
            port,
            username: username,
            password: password,
          ),
        ];

        final socket = socks.SocksTCPClient.connect(
          proxies,
          InternetAddress(uri.host, type: InternetAddressType.unix),
          uri.port,
        );

        if (uri.scheme == 'https') {
          final Future<SecureSocket> secureSocket;
          return ConnectionTask.fromSocket(
            secureSocket = (await socket).secure(uri.host, context: context),
            () async => (await secureSocket).close(),
          );
        }

        return ConnectionTask.fromSocket(
          socket,
          () async => (await socket).close(),
        );
      };
    } catch (_) {
      // ignore
    }
    return client;
  }
}

enum ProviderKind { openai, google, claude }

// Background rendering mode for chat message bubbles
enum ChatMessageBackgroundStyle { defaultStyle, frosted, solid }

class ProviderConfig {
  final String id;
  final bool enabled;
  final String name;
  final String apiKey;
  final OAuthProvider? oauthProvider;
  final ProviderOAuthCredentials? oauthCredentials;
  final DateTime? oauthModelsSyncedAt;
  final String? oauthModelsClientVersion;
  bool get isOAuth => oauthProvider != null;
  ProviderKind get kind => classify(id, explicitType: providerType);
  bool get isFal => id == 'fal' || usesOfficialFalQueue;

  // Shared configurations receive a new provider ID when imported.
  late final bool usesOfficialFalQueue =
      !isOAuth &&
      (providerType == null || providerType == ProviderKind.openai) &&
      _isOfficialFalOrigin(baseUrl);

  static bool _isOfficialFalOrigin(String baseUrl) {
    final base = Uri.tryParse(baseUrl);
    return base?.scheme == 'https' &&
        base?.host == 'queue.fal.run' &&
        base?.port == 443;
  }

  final String baseUrl;
  final bool autoVersionDisabled;
  final ProviderKind?
  providerType; // Explicit provider type to avoid misclassification
  final String? chatPath; // openai only
  final bool? useResponseApi; // openai only
  final bool promptCacheKeyEnabled; // openai only
  // Statistics: what this provider bills against the model's list price, and
  // what one unit of its credit cost, in the currency it was paid in.
  final double priceRate;
  final double? topUpRate;
  final String? topUpCurrency;
  final bool? vertexAI; // google only
  final String? location; // google vertex ai only
  final String? projectId; // google vertex ai only
  // Google Vertex AI via service account JSON (paste or import)
  final String? serviceAccountJson; // google vertex ai only
  final List<String> models;
  // Keep user choices separate from the catalog refreshed by OAuth discovery.
  // Retain disabled IDs even if a model temporarily disappears from that catalog.
  final Set<String> disabledModels;
  Iterable<String> get enabledModels => models.where(
    (id) => !disabledModels.contains(id) && isModelGroupEnabled(id),
  );
  bool isModelEnabled(String modelId) =>
      models.contains(modelId) &&
      !disabledModels.contains(modelId) &&
      isModelGroupEnabled(modelId);
  // Per-model overrides (by logical model key).
  // Each entry may point to an upstream/vendor model id via `apiModelId` so that
  // multiple logical models can share the same backend model with different params.
  // {'<key>': {'apiModelId': String?, 'name': String?, 'type': 'chat'|'embedding', 'input': ['text','image'], 'output': [...], 'abilities': ['tool','reasoning']}}
  final Map<String, dynamic> modelOverrides;
  final int? defaultContextWindow;
  final Map<String, int> learnedContextWindows;

  String contextWindowRoute(String modelId, {String? apiId}) {
    final route = forModelProtocol(modelId);
    final raw = modelOverrides[modelId];
    final upstream =
        apiId ??
        (raw is Map ? ModelSpecOverride.fromJson(raw).apiModelId : null) ??
        modelId;
    return jsonEncode([
      route.baseUrl,
      route.chatPath,
      route.providerType?.name,
      route.useResponseApi,
      route.location,
      route.projectId,
      if (modelGroupId(modelId).isNotEmpty) modelGroupId(modelId),
      upstream,
    ]);
  }

  final RequestBudgetOverrides requestBudget;

  RequestBudget get effectiveRequestBudget =>
      requestBudget.applyTo(const RequestBudget());

  RequestBudget requestBudgetForModel(String modelId) {
    final override = modelOverrides[modelId];
    return RequestBudgetOverrides.fromJson(
      override is Map ? override['requestBudget'] : null,
    ).applyTo(effectiveRequestBudget);
  }

  // Per-provider custom request overrides.
  final List<Map<String, String>> customHeaders;
  final List<Map<String, String>> customBody;
  // Per-provider proxy
  final bool? proxyEnabled;
  final String? proxyType; // http|https|socks5
  final String? proxyHost;
  final String? proxyPort;
  final String? proxyUsername;
  final String? proxyPassword;
  final String? clientCertificateId;
  // Custom provider avatar (same scheme as user plus built-in icon: emoji | url | file | icon | lobehub)
  final String? avatarType; // 'emoji' | 'url' | 'file' | 'icon' | 'lobehub'
  final String? avatarValue;
  final bool avatarMonochrome;

  AvatarConfig? get avatar => AvatarConfig.fromJson({
    'type': avatarType,
    'value': avatarValue,
    'monochrome': avatarMonochrome,
  });

  AvatarConfig? modelAvatar(String modelId) {
    final override = modelOverrides[modelId];
    return AvatarConfig.fromJson(override is Map ? override['avatar'] : null);
  }

  // Multi-key mode
  final bool? multiKeyEnabled; // default false
  final List<ApiKeyConfig>? apiKeys; // when enabled
  final List<ApiKeyGroup> keyGroups;
  final String? dismissedKeySplit;
  late final Map<String, ApiKeyGroup> groupsById = {
    '': const ApiKeyGroup(),
    for (final group in keyGroups) group.id: group,
  };
  bool get hasKeyGroups => multiKeyEnabled == true && groupsById.length > 1;
  bool get showKeyGroupSettings =>
      hasKeyGroups ||
      keyGroups.any(
        (g) =>
            g.id.isEmpty &&
            (!g.enabled || g.name.isNotEmpty || g.priceRate != null),
      );

  String modelGroupId(String modelId) {
    final raw = modelOverrides[modelId];
    return raw is Map && raw['keyGroupId'] is String
        ? raw['keyGroupId'] as String
        : '';
  }

  bool isModelGroupEnabled(String modelId) {
    if (keyGroups.isEmpty && modelOverrides.isEmpty) return true;
    final id = modelGroupId(modelId);
    if (multiKeyEnabled != true) return id.isEmpty;
    return groupsById[id]?.enabled == true;
  }

  String? modelGroupName(String modelId) {
    if (!hasKeyGroups) return null;
    final id = modelGroupId(modelId);
    return id.isEmpty ? null : groupsById[id]?.name;
  }

  double priceRateForModel(String modelId) =>
      multiKeyEnabled != true || keyGroups.isEmpty
      ? priceRate
      : groupsById[modelGroupId(modelId)]?.priceRate ?? priceRate;

  bool isVertexClaude(String modelId) =>
      vertexAI == true &&
      googleRequestModelId(
        this,
        upstreamId(modelId),
      ).toLowerCase().startsWith('claude-');

  String upstreamId(String modelId) {
    final raw = modelOverrides[modelId];
    return raw is Map
        ? ModelSpecOverride.readApiModelId(raw) ?? modelId
        : modelId;
  }

  // Request-only origin. A model-specific wire format must never change
  // which /models catalog supplies its capabilities and prices.
  final ({ProviderKind kind, String baseUrl})? modelListOrigin;

  final KeyManagementConfig? keyManagement;
  // AIhubmix promo header opt-in
  final bool? aihubmixAppCodeEnabled;
  // Provider account balance query, independent of the chat API format.
  final BalanceMode balanceMode;
  final bool balanceDisabled;
  late final QuotaVendor? quotaVendor = isOAuth || isFal
      ? null
      : QuotaVendor.match(baseUrl);
  bool get balanceEnabled =>
      !balanceDisabled &&
      (balanceMode != BalanceMode.automatic || isOAuth || quotaVendor != null);
  final String? balanceApiPath;
  late final ({String origin, String scope})? balanceGateway =
      _balanceGateway();

  ({String origin, String scope})? _balanceGateway() {
    if (balanceMode != BalanceMode.custom || isOAuth || isFal) return null;
    final target = Uri.tryParse(balanceApiPath?.trim() ?? '');
    if (target?.scheme != 'https') return null;
    final origin = balanceOrigin(target);
    final source = balanceOrigin(Uri.tryParse(baseUrl));
    if (origin == null || source == null || source == origin) return null;
    return (origin: origin, scope: jsonEncode([id, source, origin]));
  }

  final String? balanceResultPath;
  final String balanceMethod;
  final List<Map<String, String>> balanceHeaders;
  final String balanceBody;
  final int? balanceRefreshInterval;
  final bool? balanceRefreshOnReply;
  // Anthropic/OpenRouter Claude prompt caching for stable system prompts.
  final bool? claudePromptCachingEnabled;
  final String? claudePromptCachingTtl;

  /// Whether this config points at DeepSeek, by endpoint host or by the user's
  /// own naming of the provider.
  static bool isDeepSeekConfig(ProviderConfig? config) {
    if (config == null) return false;
    final host = Uri.tryParse(config.baseUrl.trim())?.host.toLowerCase() ?? '';
    return host.contains('deepseek.com') ||
        config.id.trim().toLowerCase().contains('deepseek') ||
        config.name.trim().toLowerCase().contains('deepseek');
  }

  static const String claudePromptCachingTtl5m = '5m';
  static const String claudePromptCachingTtl1h = '1h';

  static String resolveClaudePromptCachingTtl(String? value) {
    switch (value?.trim().toLowerCase()) {
      case claudePromptCachingTtl1h:
        return claudePromptCachingTtl1h;
      case claudePromptCachingTtl5m:
      default:
        return claudePromptCachingTtl5m;
    }
  }

  static Map<String, dynamic> claudePromptCacheControl(String? ttl) {
    final cacheControl = <String, dynamic>{'type': 'ephemeral'};
    if (resolveClaudePromptCachingTtl(ttl) == claudePromptCachingTtl1h) {
      cacheControl['ttl'] = claudePromptCachingTtl1h;
    }
    return cacheControl;
  }

  static String resolveProxyType(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'socks5':
        return 'socks5';
      case 'http':
      default:
        return 'http';
    }
  }

  ProviderConfig({
    required this.id,
    required this.enabled,
    required this.name,
    required this.apiKey,
    this.oauthProvider,
    this.oauthCredentials,
    this.oauthModelsSyncedAt,
    this.oauthModelsClientVersion,
    required this.baseUrl,
    this.autoVersionDisabled = false,
    this.providerType,
    this.chatPath,
    this.useResponseApi,
    this.promptCacheKeyEnabled = false,
    this.priceRate = 1,
    this.topUpRate,
    this.topUpCurrency,
    this.vertexAI,
    this.location,
    this.projectId,
    this.serviceAccountJson,
    this.models = const [],
    this.disabledModels = const {},
    this.modelOverrides = const {},
    this.defaultContextWindow,
    this.learnedContextWindows = const {},
    this.requestBudget = const RequestBudgetOverrides(),
    this.customHeaders = const <Map<String, String>>[],
    this.customBody = const <Map<String, String>>[],
    this.proxyEnabled,
    this.proxyType,
    this.proxyHost,
    this.proxyPort,
    this.proxyUsername,
    this.proxyPassword,
    this.clientCertificateId,
    this.avatarType,
    this.avatarValue,
    this.avatarMonochrome = false,
    this.multiKeyEnabled,
    this.apiKeys,
    this.keyGroups = const [],
    this.dismissedKeySplit,
    this.modelListOrigin,
    this.keyManagement,
    this.aihubmixAppCodeEnabled,
    this.balanceMode = BalanceMode.automatic,
    this.balanceDisabled = false,
    this.balanceApiPath,
    this.balanceResultPath,
    this.balanceMethod = 'GET',
    this.balanceHeaders = const [],
    this.balanceBody = '',
    this.balanceRefreshInterval,
    this.balanceRefreshOnReply,
    this.claudePromptCachingEnabled = false,
    this.claudePromptCachingTtl = claudePromptCachingTtl5m,
  });

  // Sentinel for copyWith nullability control (allow explicit null set)
  static const Object _sentinel = Object();

  bool get supportsChatProtocols =>
      !isOAuth && !(kind == ProviderKind.google && vertexAI == true) && !isFal;

  late final int differentProtocolCount = models.where((id) {
    final protocol = modelProtocol(id);
    return protocol != null && protocol != defaultProtocol;
  }).length;
  late final bool hasClaudeModels =
      supportsChatProtocols &&
      models.any((id) => modelProtocol(id) == ChatProtocol.anthropic);

  ChatProtocol get defaultProtocol => switch (kind) {
    ProviderKind.openai =>
      useResponseApi == true ? ChatProtocol.responses : ChatProtocol.openai,
    ProviderKind.claude => ChatProtocol.anthropic,
    ProviderKind.google => ChatProtocol.gemini,
  };

  ChatProtocol? modelProtocol(String modelId) {
    final raw = modelOverrides[modelId];
    if (raw is! Map || raw['apiProtocol'] == null) return null;
    final protocol = ChatProtocol.parse(raw['apiProtocol']);
    if (oauthProvider == OAuthProvider.kimi) return protocol;
    if (!supportsChatProtocols ||
        (raw['type'] != null && raw['type'] != 'chat')) {
      return null;
    }
    return protocol;
  }

  /// Resolve once per protocol, sharing the immutable models, keys and options.
  /// The common case (no override) returns the original config untouched.
  ProviderConfig forModelProtocol(String modelId) =>
      forProtocol(modelProtocol(modelId));

  late final _protocolRoutes = <ChatProtocol, ProviderConfig>{};

  ProviderConfig forProtocol(ChatProtocol? protocol) {
    if (protocol == null || protocol == defaultProtocol) return this;
    if (oauthProvider == OAuthProvider.kimi) {
      return protocol == ChatProtocol.anthropic
          ? copyWith(providerType: ProviderKind.claude)
          : this;
    }
    if (!supportsChatProtocols) return this;
    return _protocolRoutes[protocol] ??= _protocolRoute(protocol);
  }

  ProviderConfig _protocolRoute(ChatProtocol protocol) {
    final target = switch (protocol) {
      ChatProtocol.openai || ChatProtocol.responses => ProviderKind.openai,
      ChatProtocol.anthropic => ProviderKind.claude,
      ChatProtocol.gemini => ProviderKind.google,
    };
    return copyWith(
      providerType: target,
      vertexAI: false,
      useResponseApi: protocol == ChatProtocol.responses,
      baseUrl: protocolBaseUrl(baseUrl, target),
      modelListOrigin: (kind: kind, baseUrl: baseUrl),
    );
  }

  ProviderConfig copyWith({
    String? id,
    bool? enabled,
    String? name,
    String? apiKey,
    OAuthProvider? oauthProvider,
    Object? oauthCredentials = _sentinel,
    DateTime? oauthModelsSyncedAt,
    Object? oauthModelsClientVersion = _sentinel,
    String? baseUrl,
    bool? autoVersionDisabled,
    ProviderKind? providerType,
    String? chatPath,
    bool? useResponseApi,
    bool? promptCacheKeyEnabled,
    double? priceRate,
    Object? topUpRate = _sentinel,
    Object? topUpCurrency = _sentinel,
    bool? vertexAI,
    String? location,
    String? projectId,
    String? serviceAccountJson,
    List<String>? models,
    Set<String>? disabledModels,
    Map<String, dynamic>? modelOverrides,
    Object? defaultContextWindow = _sentinel,
    Map<String, int>? learnedContextWindows,
    RequestBudgetOverrides? requestBudget,
    List<Map<String, String>>? customHeaders,
    List<Map<String, String>>? customBody,
    bool? proxyEnabled,
    String? proxyType,
    String? proxyHost,
    String? proxyPort,
    String? proxyUsername,
    String? proxyPassword,
    Object? clientCertificateId = _sentinel,
    Object? avatarType = _sentinel,
    Object? avatarValue = _sentinel,
    bool? avatarMonochrome,
    bool? multiKeyEnabled,
    List<ApiKeyConfig>? apiKeys,
    List<ApiKeyGroup>? keyGroups,
    String? dismissedKeySplit,
    ({ProviderKind kind, String baseUrl})? modelListOrigin,
    KeyManagementConfig? keyManagement,
    bool? aihubmixAppCodeEnabled,
    BalanceMode? balanceMode,
    bool? balanceDisabled,
    String? balanceApiPath,
    String? balanceResultPath,
    String? balanceMethod,
    List<Map<String, String>>? balanceHeaders,
    String? balanceBody,
    Object? balanceRefreshInterval = _sentinel,
    Object? balanceRefreshOnReply = _sentinel,
    bool? claudePromptCachingEnabled,
    String? claudePromptCachingTtl,
  }) => ProviderConfig(
    id: id ?? this.id,
    enabled: enabled ?? this.enabled,
    name: name ?? this.name,
    apiKey: apiKey ?? this.apiKey,
    oauthProvider: oauthProvider ?? this.oauthProvider,
    oauthCredentials: identical(oauthCredentials, _sentinel)
        ? this.oauthCredentials
        : oauthCredentials as ProviderOAuthCredentials?,
    oauthModelsSyncedAt: oauthModelsSyncedAt ?? this.oauthModelsSyncedAt,
    oauthModelsClientVersion: identical(oauthModelsClientVersion, _sentinel)
        ? this.oauthModelsClientVersion
        : oauthModelsClientVersion as String?,
    baseUrl: baseUrl ?? this.baseUrl,
    autoVersionDisabled: autoVersionDisabled ?? this.autoVersionDisabled,
    providerType: providerType ?? this.providerType,
    chatPath: chatPath ?? this.chatPath,
    useResponseApi: useResponseApi ?? this.useResponseApi,
    promptCacheKeyEnabled: promptCacheKeyEnabled ?? this.promptCacheKeyEnabled,
    priceRate: priceRate ?? this.priceRate,
    topUpRate: identical(topUpRate, _sentinel)
        ? this.topUpRate
        : topUpRate as double?,
    topUpCurrency: identical(topUpCurrency, _sentinel)
        ? this.topUpCurrency
        : topUpCurrency as String?,
    vertexAI: vertexAI ?? this.vertexAI,
    location: location ?? this.location,
    projectId: projectId ?? this.projectId,
    serviceAccountJson: serviceAccountJson ?? this.serviceAccountJson,
    models: models ?? this.models,
    disabledModels: disabledModels ?? this.disabledModels,
    modelOverrides: modelOverrides ?? this.modelOverrides,
    defaultContextWindow: identical(defaultContextWindow, _sentinel)
        ? this.defaultContextWindow
        : defaultContextWindow as int?,
    learnedContextWindows: learnedContextWindows ?? this.learnedContextWindows,
    requestBudget: requestBudget ?? this.requestBudget,
    customHeaders: customHeaders ?? this.customHeaders,
    customBody: customBody ?? this.customBody,
    proxyEnabled: proxyEnabled ?? this.proxyEnabled,
    proxyType: proxyType ?? this.proxyType,
    proxyHost: proxyHost ?? this.proxyHost,
    proxyPort: proxyPort ?? this.proxyPort,
    proxyUsername: proxyUsername ?? this.proxyUsername,
    proxyPassword: proxyPassword ?? this.proxyPassword,
    clientCertificateId: identical(clientCertificateId, _sentinel)
        ? this.clientCertificateId
        : clientCertificateId as String?,
    avatarType: (identical(avatarType, _sentinel))
        ? this.avatarType
        : (avatarType as String?),
    avatarValue: (identical(avatarValue, _sentinel))
        ? this.avatarValue
        : (avatarValue as String?),
    avatarMonochrome: avatarMonochrome ?? this.avatarMonochrome,
    multiKeyEnabled: multiKeyEnabled ?? this.multiKeyEnabled,
    apiKeys: apiKeys ?? this.apiKeys,
    keyGroups: keyGroups ?? this.keyGroups,
    dismissedKeySplit: dismissedKeySplit ?? this.dismissedKeySplit,
    modelListOrigin: modelListOrigin ?? this.modelListOrigin,
    keyManagement: keyManagement ?? this.keyManagement,
    aihubmixAppCodeEnabled:
        aihubmixAppCodeEnabled ?? this.aihubmixAppCodeEnabled,
    balanceDisabled: balanceDisabled ?? this.balanceDisabled,
    balanceMode:
        balanceMode ??
        (this.balanceMode.relay && baseUrl != null && baseUrl != this.baseUrl
            ? BalanceMode.automatic
            : this.balanceMode),
    balanceApiPath: balanceApiPath ?? this.balanceApiPath,
    balanceResultPath: balanceResultPath ?? this.balanceResultPath,
    balanceMethod: balanceMethod ?? this.balanceMethod,
    balanceHeaders: balanceHeaders ?? this.balanceHeaders,
    balanceBody: balanceBody ?? this.balanceBody,
    balanceRefreshInterval: identical(balanceRefreshInterval, _sentinel)
        ? this.balanceRefreshInterval
        : balanceRefreshInterval as int?,
    balanceRefreshOnReply: identical(balanceRefreshOnReply, _sentinel)
        ? this.balanceRefreshOnReply
        : balanceRefreshOnReply as bool?,
    claudePromptCachingEnabled:
        claudePromptCachingEnabled ?? this.claudePromptCachingEnabled,
    claudePromptCachingTtl:
        claudePromptCachingTtl ?? this.claudePromptCachingTtl,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (defaultContextWindow != null)
      'defaultContextWindow': defaultContextWindow,
    if (learnedContextWindows.isNotEmpty)
      'learnedContextWindows': learnedContextWindows,
    'enabled': enabled,
    'name': name,
    'apiKey': apiKey,
    if (oauthProvider != null) 'oauthProvider': oauthProvider!.name,
    if (oauthCredentials != null)
      'oauthCredentials': oauthCredentials!.toJson(),
    if (oauthModelsSyncedAt != null)
      'oauthModelsSyncedAt': oauthModelsSyncedAt!.toIso8601String(),
    if (oauthModelsClientVersion != null)
      'oauthModelsClientVersion': oauthModelsClientVersion,
    'baseUrl': baseUrl,
    'autoVersionDisabled': autoVersionDisabled,
    'providerType': providerType?.name,
    'chatPath': chatPath,
    'useResponseApi': useResponseApi,
    'promptCacheKeyEnabled': promptCacheKeyEnabled,
    if (priceRate != 1) 'priceRate': priceRate,
    if (topUpRate != null) 'topUpRate': topUpRate,
    if (topUpCurrency != null) 'topUpCurrency': topUpCurrency,
    'vertexAI': vertexAI,
    'location': location,
    'projectId': projectId,
    'serviceAccountJson': serviceAccountJson,
    'models': models,
    'disabledModels': disabledModels.toList(),
    'modelOverrides': modelOverrides,
    if (!requestBudget.isEmpty) 'requestBudget': requestBudget.toJson(),
    'customHeaders': customHeaders,
    'customBody': customBody,
    'proxyEnabled': proxyEnabled,
    'proxyType': proxyType,
    'proxyHost': proxyHost,
    'proxyPort': proxyPort,
    'proxyUsername': proxyUsername,
    'proxyPassword': proxyPassword,
    if (clientCertificateId != null) 'clientCertificateId': clientCertificateId,
    'avatarType': avatarType,
    'avatarValue': avatarValue,
    'avatarMonochrome': avatarMonochrome,
    'multiKeyEnabled': multiKeyEnabled,
    if (keyGroups.isNotEmpty)
      'keyGroups': [for (final group in keyGroups) group.toJson()],
    if (dismissedKeySplit != null) 'dismissedKeySplit': dismissedKeySplit,
    'apiKeys': apiKeys?.map((e) => e.toJson()).toList(),
    'keyManagement': keyManagement?.toJson(),
    'aihubmixAppCodeEnabled': aihubmixAppCodeEnabled,
    'balanceMode': balanceMode.name,
    'balanceEnabled': !balanceDisabled,
    'balanceApiPath': balanceApiPath,
    'balanceResultPath': balanceResultPath,
    'balanceMethod': balanceMethod,
    'balanceHeaders': balanceHeaders,
    'balanceBody': balanceBody,
    if (balanceRefreshInterval != null)
      'balanceRefreshInterval': balanceRefreshInterval,
    if (balanceRefreshOnReply != null)
      'balanceRefreshOnReply': balanceRefreshOnReply,
    'claudePromptCachingEnabled': claudePromptCachingEnabled,
    'claudePromptCachingTtl': resolveClaudePromptCachingTtl(
      claudePromptCachingTtl,
    ),
  };

  factory ProviderConfig.fromJson(Map<String, dynamic> json) => ProviderConfig(
    id: json['id'] as String? ?? (json['name'] as String? ?? ''),
    enabled: json['enabled'] as bool? ?? true,
    name: json['name'] as String? ?? '',
    apiKey: json['apiKey'] as String? ?? '',
    oauthProvider: json['oauthProvider'] == null
        ? null
        : OAuthProvider.values.byName(json['oauthProvider'] as String),
    oauthCredentials: json['oauthCredentials'] is Map
        ? ProviderOAuthCredentials.fromJson(
            (json['oauthCredentials'] as Map).cast<String, dynamic>(),
          )
        : null,
    oauthModelsSyncedAt: DateTime.tryParse(
      json['oauthModelsSyncedAt'] as String? ?? '',
    ),
    oauthModelsClientVersion: json['oauthModelsClientVersion'] as String?,
    baseUrl: json['baseUrl'] as String? ?? '',
    autoVersionDisabled: json['autoVersionDisabled'] as bool? ?? false,
    providerType: json['providerType'] != null
        ? ProviderKind.values.firstWhere(
            (e) => e.name == json['providerType'],
            orElse: () => classify(json['id'] as String? ?? ''),
          )
        : null,
    chatPath: json['chatPath'] as String?,
    useResponseApi: json['useResponseApi'] as bool?,
    promptCacheKeyEnabled: json['promptCacheKeyEnabled'] as bool? ?? false,
    priceRate: (json['priceRate'] as num?)?.toDouble() ?? 1,
    topUpRate: (json['topUpRate'] as num?)?.toDouble(),
    topUpCurrency: json['topUpCurrency'] as String?,
    vertexAI: json['vertexAI'] as bool?,
    location: json['location'] as String?,
    projectId: json['projectId'] as String?,
    serviceAccountJson: json['serviceAccountJson'] as String?,
    models:
        (json['models'] as List?)?.map((e) => e.toString()).toList() ??
        const [],
    disabledModels:
        (json['disabledModels'] as List?)?.cast<String>().toSet() ?? const {},
    defaultContextWindow: (json['defaultContextWindow'] as int? ?? 0) > 0
        ? json['defaultContextWindow'] as int
        : null,
    learnedContextWindows: {
      for (final e
          in (json['learnedContextWindows'] as Map? ?? const {}).entries)
        if (e.key is String && e.value is int && (e.value as int) > 0)
          e.key as String: e.value as int,
    },
    modelOverrides:
        (json['modelOverrides'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v),
        ) ??
        const {},
    requestBudget: RequestBudgetOverrides.fromJson(json['requestBudget']),
    customHeaders: _customRequestRowsFromJson(
      json['customHeaders'],
      keyName: 'name',
      fallbackKeyName: 'key',
    ),
    customBody: _customRequestRowsFromJson(
      json['customBody'],
      keyName: 'key',
      fallbackKeyName: 'name',
    ),
    proxyEnabled: json['proxyEnabled'] as bool?,
    proxyType: json['proxyType'] as String?,
    proxyHost: json['proxyHost'] as String?,
    proxyPort: json['proxyPort'] as String?,
    proxyUsername: json['proxyUsername'] as String?,
    proxyPassword: json['proxyPassword'] as String?,
    clientCertificateId: json['clientCertificateId'] as String?,
    avatarType: json['avatarType'] as String?,
    avatarValue: json['avatarValue'] as String?,
    avatarMonochrome: json['avatarMonochrome'] == true,
    multiKeyEnabled: json['multiKeyEnabled'] as bool?,
    keyGroups:
        (json['keyGroups'] as List?)
            ?.whereType<Map>()
            .map(ApiKeyGroup.fromJson)
            .toList() ??
        const [],
    dismissedKeySplit: json['dismissedKeySplit'] as String?,
    apiKeys: (json['apiKeys'] as List?)
        ?.whereType<Map>()
        .map((e) => ApiKeyConfig.fromJson(e.cast<String, dynamic>()))
        .toList(),
    keyManagement: KeyManagementConfig.fromJson(
      (json['keyManagement'] as Map?)?.cast<String, dynamic>(),
    ),
    aihubmixAppCodeEnabled: json['aihubmixAppCodeEnabled'] as bool?,
    balanceDisabled:
        json['balanceMode'] != null && json['balanceEnabled'] == false,
    // Only an enabled legacy query was an opt-in to a custom request.
    balanceMode: json['balanceMode'] == null
        ? (json['balanceEnabled'] == true
              ? BalanceMode.custom
              : BalanceMode.automatic)
        : BalanceMode.values.byName(json['balanceMode'] as String),
    balanceApiPath: json['balanceApiPath'] as String?,
    balanceResultPath: json['balanceResultPath'] as String?,
    balanceMethod: json['balanceMethod'] as String? ?? 'GET',
    balanceHeaders:
        (json['balanceHeaders'] as List?)
            ?.map((row) => Map<String, String>.from(row as Map))
            .toList() ??
        const [],
    balanceBody: json['balanceBody'] as String? ?? '',
    balanceRefreshInterval:
        isBalanceRefreshInterval(json['balanceRefreshInterval'])
        ? json['balanceRefreshInterval'] as int
        : null,
    balanceRefreshOnReply: json['balanceRefreshOnReply'] as bool?,
    claudePromptCachingEnabled:
        json['claudePromptCachingEnabled'] as bool? ?? false,
    claudePromptCachingTtl: resolveClaudePromptCachingTtl(
      json['claudePromptCachingTtl'] as String?,
    ),
  );

  static List<Map<String, String>> _customRequestRowsFromJson(
    Object? raw, {
    required String keyName,
    required String fallbackKeyName,
  }) {
    if (raw is! List) return const <Map<String, String>>[];
    return raw
        .whereType<Map>()
        .map(
          (entry) => <String, String>{
            keyName: (entry[keyName] ?? entry[fallbackKeyName] ?? '')
                .toString(),
            'value': (entry['value'] ?? '').toString(),
          },
        )
        .toList();
  }

  static ProviderKind classify(String key, {ProviderKind? explicitType}) {
    // If an explicit type is provided, use it
    if (explicitType != null) return explicitType;

    // Otherwise, infer from the key
    final k = key.toLowerCase();
    if (k.contains('gemini') || k.contains('google')) {
      return ProviderKind.google;
    }
    if (k.contains('claude') || k.contains('anthropic')) {
      return ProviderKind.claude;
    }
    return ProviderKind.openai;
  }

  static String _defaultBase(String key) {
    final k = key.toLowerCase();
    if (k == 'fal') return 'https://queue.fal.run';
    if (k == 'modelscope') return 'https://api-inference.modelscope.cn/v1';
    if (k == 'byteplus') {
      return 'https://ark.ap-southeast.bytepluses.com/api/v3';
    }
    if (k == 'replicate') return 'https://api.replicate.com/v1';
    if (k.contains('kelivoin')) return 'https://api.psycheas.top/v1';
    if (k.contains('openrouter')) return 'https://openrouter.ai/api/v1';
    if (k.contains('vercel')) return 'https://ai-gateway.vercel.sh/v1';
    if (k.contains('aihubmix')) return 'https://aihubmix.com/v1';
    if (k.contains('sta1n')) return 'https://sta1n.ai/v1';
    if (k.contains('10dian')) return 'https://api.10dianai.com/v1';
    if (k == 'sean ai') return 'https://speed.toter.me/v1';
    if (k == 'layso ai') return 'https://api.layso.ai/v1';
    if (k == 'x6.ai') return 'https://api.x6.ai/v1';
    if (k == 'mumu api') return 'https://api.mutoken.top/v1';
    if (k == '芯云') return 'https://xinyuntoken.com/v1';
    if (k.contains('随想')) return 'https://sui-xiang.com/v1';
    if (k.contains('marucode') || k.contains('muteki')) {
      return 'https://api.muteki.site/v1';
    }
    if (k.contains('砂糖酒馆')) return 'https://ai.ota1245.top/v1';
    if (RegExp(r'qwen|aliyun|dashscope').hasMatch(k)) {
      return 'https://dashscope.aliyuncs.com/compatible-mode/v1';
    }
    if (RegExp(r'bytedance|doubao|volces|ark').hasMatch(k)) {
      return 'https://ark.cn-beijing.volces.com/api/v3';
    }
    if (RegExp(r'kimi|moonshot|月之暗面').hasMatch(k)) {
      return 'https://api.moonshot.cn/v1';
    }
    if (k.contains('silicon')) return 'https://api.siliconflow.cn/v1';
    if (k == 'grok' || k == 'x.ai' || k == 'xai') {
      return OAuthProvider.grok.baseUrl;
    }
    if (k.contains('deepseek')) return 'https://api.deepseek.com/v1';
    if (RegExp(r'zhipu|智谱|glm').hasMatch(k)) {
      return 'https://open.bigmodel.cn/api/paas/v4';
    }
    if (k.contains('gemini') || k.contains('google')) {
      return 'https://generativelanguage.googleapis.com/v1beta';
    }
    if (k.contains('claude') || k.contains('anthropic')) {
      return 'https://api.anthropic.com/v1';
    }
    return 'https://api.openai.com/v1';
  }

  static ProviderConfig defaultsFor(String key, {String? displayName}) {
    bool defaultEnabled(String k) {
      final s = k.toLowerCase();
      if (s.contains('openai')) return true;
      if (s.contains('gemini') || s.contains('google')) return true;
      if (s.contains('silicon')) return true;
      if (s.contains('openrouter')) return true;
      if (s.contains('kelivoin')) return true;
      if (s == 'sean ai') return true;
      return false; // others disabled by default
    }

    final kind = classify(key);
    final lowerKey = key.toLowerCase();
    final base = _defaultBase(key);
    final (balancePath, resultPath) = switch (Uri.parse(base).host) {
      'api.muteki.site' => ('/usage', 'remaining'),
      'aihubmix.com' ||
      'api.deepseek.com' => ('/user/balance', 'balance_infos[0].total_balance'),
      'openrouter.ai' => ('/credits', 'data.total_credits - data.total_usage'),
      'api.moonshot.cn' => ('/users/me/balance', 'data.available_balance'),
      'api.siliconflow.cn' => ('/user/info', 'data.totalBalance'),
      'ai-gateway.vercel.sh' => ('/credits', 'balance'),
      _ => ('/credits', 'data.total_usage'),
    };
    switch (kind) {
      case ProviderKind.google:
        return ProviderConfig(
          id: key,
          enabled: defaultEnabled(key),
          name: displayName ?? key,
          apiKey: '',
          baseUrl: base,
          providerType: ProviderKind.google,
          vertexAI: false,
          location: '',
          projectId: '',
          serviceAccountJson: '',
          models: const [],
          modelOverrides: const {},
          proxyEnabled: false,
          proxyHost: '',
          proxyPort: '8080',
          proxyUsername: '',
          proxyPassword: '',
          multiKeyEnabled: false,
          apiKeys: const [],
          keyManagement: const KeyManagementConfig(),
          aihubmixAppCodeEnabled: false,
          balanceApiPath: '/credits',
          balanceResultPath: 'data.total_usage',
          claudePromptCachingEnabled: false,
        );
      case ProviderKind.claude:
        return ProviderConfig(
          id: key,
          enabled: defaultEnabled(key),
          name: displayName ?? key,
          apiKey: '',
          baseUrl: base,
          providerType: ProviderKind.claude,
          models: const [],
          modelOverrides: const {},
          proxyEnabled: false,
          proxyHost: '',
          proxyPort: '8080',
          proxyUsername: '',
          proxyPassword: '',
          multiKeyEnabled: false,
          apiKeys: const [],
          keyManagement: const KeyManagementConfig(),
          aihubmixAppCodeEnabled: false,
          balanceApiPath: '/credits',
          balanceResultPath: 'data.total_usage',
          claudePromptCachingEnabled: false,
        );
      case ProviderKind.openai:
        // Special-case KelivoIN default models and overrides
        if (lowerKey.contains('kelivoin')) {
          return ProviderConfig(
            id: key,
            enabled: defaultEnabled(key),
            name: displayName ?? key,
            apiKey: '',
            baseUrl: base,
            providerType: ProviderKind.openai,
            chatPath: '/chat/completions',
            useResponseApi: false,
            models: const [
              'Qwen/Qwen3-8B',
              'Qwen/Qwen3.5-4B',
              'THUDM/GLM-4-9B-0414',
              'auto',
            ],
            modelOverrides: const {
              'Qwen/Qwen3-8B': {
                'type': 'chat',
                'input': ['text'],
                'output': ['text'],
                'abilities': ['tool', 'reasoning'],
              },
              'Qwen/Qwen3.5-4B': {
                'abilities': ['tool', 'reasoning'],
              },
              'THUDM/GLM-4-9B-0414': {
                'type': 'chat',
                'input': ['text'],
                'output': ['text'],
                'abilities': ['tool'],
              },
              'auto': {
                'type': 'chat',
                'input': ['text'],
                'output': ['text'],
                'abilities': ['tool', 'reasoning'],
                'reasoning': {'dialect': 'openaiReasoningEffort'},
              },
            },
            proxyEnabled: false,
            proxyHost: '',
            proxyPort: '8080',
            proxyUsername: '',
            proxyPassword: '',
            multiKeyEnabled: false,
            apiKeys: const [],
            keyManagement: const KeyManagementConfig(),
            aihubmixAppCodeEnabled: false,
            balanceApiPath: balancePath,
            balanceResultPath: resultPath,
            claudePromptCachingEnabled: false,
          );
        }
        return ProviderConfig(
          id: key,
          enabled: defaultEnabled(key),
          name:
              displayName ?? (lowerKey == 'vercel' ? 'Vercel AI Gateway' : key),
          apiKey: '',
          baseUrl: base,
          providerType: ProviderKind.openai,
          chatPath: '/chat/completions',
          useResponseApi: lowerKey == 'marucode',
          models: switch (lowerKey) {
            'sean ai' => const [
              'deepseek-v4.1-flash',
              'deepseek-v4-pro',
              'gemini-3.1-pro',
              '入梦 Flash',
            ],
            'fal' => falModels.keys.toList(),
            'modelscope' => ModelScopeRegion.china.creationModels,
            'replicate' => [
              for (final model in ReplicateMediaModel.values) model.id,
            ],
            _ => const [],
          },
          autoVersionDisabled: lowerKey == 'fal',
          avatarType: lowerKey == 'fal' ? 'icon' : null,
          avatarValue: lowerKey == 'fal' ? 'assets/icons/fal-color.svg' : null,
          modelOverrides: lowerKey == 'sean ai'
              ? const {
                  '入梦 Flash': {
                    'type': 'chat',
                    'input': ['text', 'image'],
                    'output': ['text'],
                    'abilities': ['tool', 'reasoning'],
                  },
                }
              : const {},
          proxyEnabled: false,
          proxyHost: '',
          proxyPort: '8080',
          proxyUsername: '',
          proxyPassword: '',
          multiKeyEnabled: false,
          apiKeys: const [],
          keyManagement: const KeyManagementConfig(),
          aihubmixAppCodeEnabled: lowerKey.contains('aihubmix'),
          balanceMode: lowerKey == 'marucode'
              ? BalanceMode.custom
              : BalanceMode.automatic,
          balanceApiPath: balancePath,
          balanceResultPath: resultPath,
          claudePromptCachingEnabled: false,
        );
    }
  }
}
