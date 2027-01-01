import '../features/chat/widgets/compression_settings_page.dart';
import '../features/provider/widgets/provider_pricing_form.dart';
import '../features/provider/pages/multi_key_manager_page.dart';
import '../features/provider/widgets/request_budget_settings.dart';
import '../features/home/widgets/model_icon.dart';
import '../core/models/avatar_config.dart';
import '../features/provider/widgets/avatar_input_dialog.dart';
import '../core/utils/provider_url.dart';
import '../features/provider/utils/provider_model_search.dart';
import '../features/provider/utils/provider_test_failure.dart';
import 'package:collection/collection.dart' show DeepCollectionEquality;
import '../features/provider/widgets/provider_test_details.dart';
import '../features/provider/widgets/model_protocol.dart';
import '../features/provider/utils/provider_url_editor.dart';
import '../features/provider/widgets/provider_input_row.dart';
import '../features/provider/widgets/fal_catalog_notice.dart';
import '../features/provider/widgets/fal_model_picker.dart';
import '../features/provider/widgets/provider_base_url_field.dart';
import '../features/provider/widgets/provider_icon_picker.dart';
import '../features/provider/widgets/provider_sponsor_card.dart';
import 'macos_window_drag_area.dart';
import 'desktop_window_controller.dart';
import '../features/provider/widgets/oauth_connection_info.dart';
import '../features/provider/widgets/oauth_model_switch.dart';
import '../features/provider/pages/oauth_provider_detail_page.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:ui' as ui;

import '../icons/lucide_adapter.dart' as lucide;
import '../l10n/app_localizations.dart';
import '../l10n/app_language.dart';
import '../features/settings/pages/google_fonts_picker_page.dart';
import '../features/settings/pages/chat_archive_page.dart';
import '../features/settings/font_size_input.dart';
import '../theme/app_font_weights.dart';
import '../theme/palettes.dart';
import '../core/providers/settings_provider.dart';
import '../core/services/chat/chat_service.dart';
import '../core/providers/model_provider.dart';
import '../core/services/logging/flutter_logger.dart';
import '../core/services/model_catalog/model_catalog_service.dart';
import '../core/services/model_spec/model_spec_resolver.dart';
import '../core/services/linux_window_service.dart';
import 'model_fetch_dialog.dart' show showModelFetchDialog;
import 'widgets/desktop_select_dropdown.dart';
import 'widgets/desktop_adaptive_panes.dart';
import 'widgets/desktop_form_dialog.dart';
import 'widgets/desktop_labeled_control.dart';
import '../shared/widgets/ios_switch.dart';
import '../shared/widgets/ios_tactile.dart' show IosCardPress, IosIconButton;
import '../shared/widgets/ios_checkbox.dart';
// Desktop assistants panel dependencies
import '../features/assistant/pages/assistant_settings_edit_page.dart'
    show showAssistantDesktopDialog; // dialog opener only
import '../core/providers/assistant_provider.dart';
import '../features/assistant/widgets/assistant_copy_dialog.dart';
import '../features/home/controllers/chat_actions.dart' show ChatActions;
import '../core/models/assistant.dart';
import '../shared/widgets/avatar_image.dart';
import 'dart:io' show Directory, File, Platform;
import '../utils/app_directories.dart';
import 'add_provider_dialog.dart' show showDesktopAddProviderDialog;
import 'import_provider_dialog.dart' show showDesktopImportProviderDialog;
import 'model_catalog_popover.dart' show showDesktopModelCatalogPopover;
import 'model_spec_edit_dialog.dart'
    show showDesktopCreateModelSpecDialog, showDesktopModelSpecEditDialog;
// Use the unified model selector (desktop dialog on desktop platforms)
import '../features/model/widgets/model_select_sheet.dart'
    show showModelSelector;
import 'dart:async';
import '../shared/widgets/model_tag_wrap.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'desktop_context_menu.dart';
import 'desktop_settings_navigation_bus.dart';
import '../features/settings/pages/settings_search_page.dart';
import '../features/settings/search/settings_search_index.dart';
import '../features/settings/widgets/settings_search_entry.dart';
import '../features/settings/widgets/settings_search_target.dart';
import '../features/settings/widgets/text_attachment_limit_row.dart';
import '../shared/widgets/snackbar.dart';
import 'setting/default_model_pane.dart';
import 'setting/search_services_pane.dart';
import 'setting/tool_schemas_pane.dart';
import 'setting/mcp_pane.dart';
import 'setting/workspace_pane.dart';
import 'setting/skills_settings_pane.dart';
import 'setting/tts_services_pane.dart';
import 'setting/memory_settings_pane.dart';
import 'setting/quick_phrases_pane.dart';
import 'setting/instruction_injection_pane.dart';
import 'setting/world_book_pane.dart';
import 'setting/backup_pane.dart';
import 'setting/scheduled_tasks_pane.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'setting/hotkeys_pane.dart';
import 'setting/network_proxy_pane.dart';
import 'setting/client_certificates_pane.dart';
import '../features/settings/widgets/client_certificate_field.dart';
import 'setting/auto_retry_pane.dart';
import 'setting/about_pane.dart';
import 'setting/stats_pane.dart';
import 'setting/token_usage_settings.dart';
import 'package:system_fonts/system_fonts.dart';
import 'package:flutter/gestures.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:super_clipboard/super_clipboard.dart';
import '../features/provider/widgets/provider_avatar.dart';
import '../features/provider/widgets/provider_balance_badge.dart';
import '../features/provider/pages/provider_balance_page.dart';
import '../features/provider/widgets/provider_custom_request_editor.dart';
import '../features/provider/widgets/share_provider_sheet.dart'
    show encodeProviderConfig;
import '../utils/clipboard_images.dart';
import '../utils/provider_grouping_logic.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import '../theme/custom_theme.dart';
import '../features/settings/widgets/custom_theme_widgets.dart';
import '../features/settings/pages/message_style_settings_page.dart';
import '../shared/widgets/tip_icon.dart';

part 'setting/assistants_pane.dart';
part 'setting/providers_pane.dart';
part 'setting/display_pane.dart';

/// Desktop settings layout: left menu + vertical divider + right content.
/// For now, only the left menu and the Display Settings content are implemented.
class DesktopSettingsPage extends StatefulWidget {
  const DesktopSettingsPage({super.key});

  @override
  State<DesktopSettingsPage> createState() => _DesktopSettingsPageState();
}

enum _SettingsMenuItem {
  display,
  assistant,
  providers,
  defaultModel,
  search,
  toolSchemas,
  mcp,
  workspace,
  skills,
  quickPhrases,
  instructionInjection,
  worldBook,
  memory,
  tts,
  networkProxy,
  clientCertificates,
  backup,
  archive,
  scheduledTasks,
  hotkeys,
  stats,
  about,
}

class _DesktopSettingsPageState extends State<DesktopSettingsPage> {
  _SettingsMenuItem _selected = _SettingsMenuItem.display;
  StreamSubscription<DesktopSettingsNavigationTarget>? _settingsNavSub;
  SettingsSearchItem? _searchTarget;
  int _searchNavigation = 0;
  bool _showTopicPosition = false;
  String? _providerKey;
  int _providerNavigation = 0;
  GlobalKey<NavigatorState>? _tasksNavigatorKey;
  bool _showDetail = false;

  void _selectMenuItem(_SettingsMenuItem item, {String? providerKey}) {
    if (_selected != item) {
      _tasksNavigatorKey = item == _SettingsMenuItem.scheduledTasks
          ? GlobalKey<NavigatorState>()
          : null;
    }
    _selected = item;
    _showDetail = true;
    _providerKey = providerKey;
  }

  Future<void> _openSearch() async {
    final item = await showDesktopSettingsSearch(context);
    if (!mounted || item == null) return;
    final menu = switch (item.destination) {
      SettingsSearchDestination.display ||
      SettingsSearchDestination.colorMode ||
      SettingsSearchDestination.theme ||
      SettingsSearchDestination.themeAdvanced ||
      SettingsSearchDestination.chatDisplay ||
      SettingsSearchDestination.tokenUsage ||
      SettingsSearchDestination.rendering ||
      SettingsSearchDestination.behavior ||
      SettingsSearchDestination.image ||
      SettingsSearchDestination.messageStyle ||
      SettingsSearchDestination.autoRetry => _SettingsMenuItem.display,
      SettingsSearchDestination.assistant => _SettingsMenuItem.assistant,
      SettingsSearchDestination.providers => _SettingsMenuItem.providers,
      SettingsSearchDestination.defaultModel ||
      SettingsSearchDestination.compression => _SettingsMenuItem.defaultModel,
      SettingsSearchDestination.search => _SettingsMenuItem.search,
      SettingsSearchDestination.tts => _SettingsMenuItem.tts,
      SettingsSearchDestination.mcp => _SettingsMenuItem.mcp,
      SettingsSearchDestination.workspace => _SettingsMenuItem.workspace,
      SettingsSearchDestination.skills => _SettingsMenuItem.skills,
      SettingsSearchDestination.quickPhrases => _SettingsMenuItem.quickPhrases,
      SettingsSearchDestination.instructionInjection =>
        _SettingsMenuItem.instructionInjection,
      SettingsSearchDestination.worldBook => _SettingsMenuItem.worldBook,
      SettingsSearchDestination.memory => _SettingsMenuItem.memory,
      SettingsSearchDestination.networkProxy => _SettingsMenuItem.networkProxy,
      SettingsSearchDestination.clientCertificates =>
        _SettingsMenuItem.clientCertificates,
      SettingsSearchDestination.backup => _SettingsMenuItem.backup,
      SettingsSearchDestination.archive => _SettingsMenuItem.archive,
      SettingsSearchDestination.scheduledTasks =>
        _SettingsMenuItem.scheduledTasks,
      SettingsSearchDestination.hotkeys => _SettingsMenuItem.hotkeys,
      SettingsSearchDestination.stats => _SettingsMenuItem.stats,
      SettingsSearchDestination.toolSchemas => _SettingsMenuItem.toolSchemas,
      SettingsSearchDestination.about => _SettingsMenuItem.about,
      _ => throw StateError(
        'Mobile-only settings destination: ${item.destination}',
      ),
    };
    setState(() {
      _selectMenuItem(menu);
      _searchTarget = item;
      _showTopicPosition = false;
      _searchNavigation++;
    });
    if (item.destination == SettingsSearchDestination.messageStyle) {
      await showMessageStyleSettingsDialog(context);
    } else if (item.destination == SettingsSearchDestination.autoRetry) {
      await showDesktopAutoRetryDialog(context);
    } else if (item.destination == SettingsSearchDestination.compression) {
      await showDesktopCompressionSettings(context);
    }
  }

  @override
  void initState() {
    super.initState();
    _settingsNavSub = DesktopSettingsNavigationBus.instance.listenForPane((
      target,
    ) {
      final providerKey = target.providerKey;
      // A link from chat can arrive while settings still holds an unsaved task.
      if (providerKey != null &&
          _tasksNavigatorKey?.currentState?.canPop() == true) {
        _showDesktopProviderDialog(context, providerKey);
        return;
      }
      setState(() {
        final menu = switch (target.pane) {
          DesktopSettingsPane.topicPosition => _SettingsMenuItem.display,
          DesktopSettingsPane.backup => _SettingsMenuItem.backup,
          DesktopSettingsPane.mcp => _SettingsMenuItem.mcp,
          DesktopSettingsPane.providers => _SettingsMenuItem.providers,
          DesktopSettingsPane.defaultModel => _SettingsMenuItem.defaultModel,
          DesktopSettingsPane.voice => _SettingsMenuItem.tts,
        };
        _selectMenuItem(menu, providerKey: providerKey);
        if (menu == _SettingsMenuItem.providers) _providerNavigation++;
        _showTopicPosition = target.pane == DesktopSettingsPane.topicPosition;
        _searchNavigation++;
      });
    });
  }

  @override
  void dispose() {
    _settingsNavSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    const double menuWidth = 250;
    final topBar = SizedBox(
      height: 36,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, top: 8),
          child: Text(
            l10n.settingsPageTitle, // 固定显示“设置”
            style: TextStyle(
              fontSize: 14,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MacosWindowDragArea(child: topBar),
          Expanded(
            child: DesktopAdaptivePanes(
              sidebarWidth: menuWidth,
              showDetail: _showDetail,
              onBack: () => setState(() => _showDetail = false),
              backLabel: l10n.settingsPageTitle,
              sidebar: _SettingsMenu(
                width: menuWidth,
                selected: _selected,
                onSearch: _openSearch,
                onSelect: (it) => setState(() {
                  _selectMenuItem(it);
                  _searchTarget = null;
                }),
              ),
              detail: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                child: () {
                  switch (_selected) {
                    case _SettingsMenuItem.display:
                      return SettingsSearchTarget(
                        key: ValueKey(('display', _searchNavigation)),
                        label:
                            (_showTopicPosition
                                ? l10n.desktopDisplaySettingsTopicPositionTitle
                                : _searchTarget?.targetLabel) ??
                            switch (_searchTarget?.destination) {
                              SettingsSearchDestination.messageStyle =>
                                l10n.messageStyleSettingsPageTitle,
                              SettingsSearchDestination.autoRetry =>
                                l10n.settingsPageAutoRetry,
                              _ => null,
                            },
                        child: const _DisplaySettingsBody(),
                      );
                    case _SettingsMenuItem.assistant:
                      return const _DesktopAssistantsBody(
                        key: ValueKey('assistants'),
                      );
                    case _SettingsMenuItem.providers:
                      return _DesktopProvidersBody(
                        key: const ValueKey('providers'),
                        providerKey: _providerKey,
                        navigationRevision: _providerNavigation,
                      );
                    case _SettingsMenuItem.defaultModel:
                      return const DesktopDefaultModelPane(
                        key: ValueKey('defaultModel'),
                      );
                    case _SettingsMenuItem.search:
                      return const DesktopSearchServicesPane(
                        key: ValueKey('search'),
                      );
                    case _SettingsMenuItem.toolSchemas:
                      return DesktopToolSchemasPane(
                        key: ValueKey(('toolSchemas', _searchNavigation)),
                        initialToolName: _searchTarget?.targetLabel == null
                            ? null
                            : _searchTarget?.id,
                      );
                    case _SettingsMenuItem.mcp:
                      return const DesktopMcpPane(key: ValueKey('mcp'));
                    case _SettingsMenuItem.workspace:
                      return const DesktopWorkspacePane(
                        key: ValueKey('workspace'),
                      );
                    case _SettingsMenuItem.skills:
                      return const DesktopSkillsSettingsPane(
                        key: ValueKey('skills'),
                      );
                    case _SettingsMenuItem.networkProxy:
                      return const DesktopNetworkProxyPane(
                        key: ValueKey('networkProxy'),
                      );
                    case _SettingsMenuItem.clientCertificates:
                      return const DesktopClientCertificatesPane(
                        key: ValueKey('clientCertificates'),
                      );
                    case _SettingsMenuItem.backup:
                      return const DesktopBackupPane(key: ValueKey('backup'));
                    case _SettingsMenuItem.archive:
                      return const ChatArchivePage(
                        key: ValueKey('archive'),
                        embedded: true,
                      );
                    case _SettingsMenuItem.scheduledTasks:
                      return DesktopScheduledTasksPane(
                        key: const ValueKey('scheduledTasks'),
                        navigatorKey: _tasksNavigatorKey,
                      );
                    case _SettingsMenuItem.hotkeys:
                      return const DesktopHotkeysPane(key: ValueKey('hotkeys'));
                    case _SettingsMenuItem.quickPhrases:
                      return const DesktopQuickPhrasesPane(
                        key: ValueKey('quickPhrases'),
                      );
                    case _SettingsMenuItem.instructionInjection:
                      return const DesktopInstructionInjectionPane(
                        key: ValueKey('instructionInjection'),
                      );
                    case _SettingsMenuItem.worldBook:
                      return const DesktopWorldBookPane(
                        key: ValueKey('worldBook'),
                      );
                    case _SettingsMenuItem.memory:
                      return const DesktopMemorySettingsPane(
                        key: ValueKey('memory'),
                      );
                    case _SettingsMenuItem.tts:
                      return const DesktopTtsServicesPane(key: ValueKey('tts'));
                    case _SettingsMenuItem.stats:
                      return const DesktopStatsPane(key: ValueKey('stats'));
                    case _SettingsMenuItem.about:
                      return const DesktopAboutPane(key: ValueKey('about'));
                  }
                }(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsMenu extends StatelessWidget {
  const _SettingsMenu({
    required this.width,
    required this.selected,
    required this.onSelect,
    required this.onSearch,
  });
  final VoidCallback onSearch;
  final double width;
  final _SettingsMenuItem selected;
  final ValueChanged<_SettingsMenuItem> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = [
      (
        _SettingsMenuItem.display,
        lucide.Lucide.Monitor,
        l10n.settingsPageDisplay,
      ),
      (
        _SettingsMenuItem.providers,
        lucide.Lucide.Boxes,
        l10n.settingsPageProviders,
      ),
      (
        _SettingsMenuItem.assistant,
        lucide.Lucide.Bot,
        l10n.settingsPageAssistant,
      ),
      (
        _SettingsMenuItem.defaultModel,
        lucide.Lucide.Heart,
        l10n.settingsPageDefaultModel,
      ),
      (_SettingsMenuItem.search, lucide.Lucide.Earth, l10n.settingsPageSearch),
      (_SettingsMenuItem.mcp, lucide.Lucide.Terminal, l10n.settingsPageMcp),
      (
        _SettingsMenuItem.workspace,
        lucide.Lucide.FolderCode,
        l10n.workspaceDeskMenuWorkspace,
      ),
      (
        _SettingsMenuItem.skills,
        lucide.Lucide.WandSparkles,
        l10n.workspaceDeskMenuSkills,
      ),
      (
        _SettingsMenuItem.quickPhrases,
        lucide.Lucide.Zap,
        l10n.settingsPageQuickPhrase,
      ),
      (
        _SettingsMenuItem.instructionInjection,
        lucide.Lucide.Layers,
        l10n.settingsPageInstructionInjection,
      ),
      (
        _SettingsMenuItem.worldBook,
        lucide.Lucide.BookOpen,
        l10n.settingsPageWorldBook,
      ),
      (_SettingsMenuItem.memory, lucide.Lucide.Brain, l10n.settingsPageMemory),
      (_SettingsMenuItem.tts, lucide.Lucide.Volume2, l10n.settingsPageTts),
      (
        _SettingsMenuItem.networkProxy,
        lucide.Lucide.EthernetPort,
        l10n.settingsPageNetworkProxy,
      ),
      (
        _SettingsMenuItem.clientCertificates,
        lucide.Lucide.FileKey,
        l10n.settingsPageClientCertificates,
      ),
      (
        _SettingsMenuItem.backup,
        lucide.Lucide.Database,
        l10n.settingsPageBackup,
      ),
      (_SettingsMenuItem.archive, LucideIcons.archive, l10n.chatArchiveTitle),
      (
        _SettingsMenuItem.scheduledTasks,
        LucideIcons.clock,
        l10n.scheduledTasksTitle,
      ),
      (
        _SettingsMenuItem.hotkeys,
        lucide.Lucide.Keyboard,
        l10n.settingsPageHotkeys,
      ),
      (
        _SettingsMenuItem.stats,
        lucide.Lucide.ChartColumnBig,
        l10n.settingsPageStatistics,
      ),
      (
        _SettingsMenuItem.toolSchemas,
        lucide.Lucide.Wrench,
        l10n.toolSchemaSettingsPageTitle,
      ),
      (
        _SettingsMenuItem.about,
        lucide.Lucide.BadgeInfo,
        l10n.settingsPageAbout,
      ),
    ];
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: width,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        children: [
          SettingsSearchEntry(onTap: onSearch),
          const SizedBox(height: 16),
          for (int i = 0; i < items.length; i++) ...[
            _MenuItem(
              icon: items[i].$2,
              label: items[i].$3,
              selected: selected == items[i].$1,
              onTap: () => onSelect(items[i].$1),
              color: cs.onSurface.withValues(alpha: 0.9),
              selectedColor: cs.primary,
              hoverBg: cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.04),
            ),
            if (i != items.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _MenuItem extends StatefulWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.color,
    required this.selectedColor,
    required this.hoverBg,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;
  final Color selectedColor;
  final Color hoverBg;

  @override
  State<_MenuItem> createState() => _MenuItemState();
}

class _MenuItemState extends State<_MenuItem> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = widget.selected
        ? cs.primary.withValues(alpha: 0.10)
        : _hover
        ? widget.hoverBg
        : Colors.transparent;
    final fg = widget.selected ? widget.selectedColor : widget.color;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 18, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: AppFontWeights.regular,
                    color: fg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
