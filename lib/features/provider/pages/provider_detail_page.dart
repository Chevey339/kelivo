import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:collection/collection.dart' show DeepCollectionEquality;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/models/avatar_config.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/model_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/haptics.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/utils/provider_url.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/animations/widgets.dart';
import '../../../shared/widgets/ios_checkbox.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/model_tag_wrap.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/selection_back_scope.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../home/widgets/model_icon.dart';
import '../../model/pages/model_spec_edit_page.dart';
import '../../model/widgets/model_select_sheet.dart';
import '../utils/provider_model_search.dart';
import '../utils/provider_test_failure.dart';
import '../utils/provider_url_editor.dart';
import '../utils/removed_provider_models.dart';
import '../widgets/avatar_input_dialog.dart';
import '../widgets/fal_catalog_notice.dart';
import '../widgets/fal_model_picker.dart';
import '../widgets/model_fetch_picker.dart';
import '../widgets/provider_avatar.dart';
import '../widgets/provider_balance_badge.dart';
import '../widgets/provider_base_url_field.dart';
import '../widgets/provider_group_picker_sheet.dart';
import '../widgets/provider_icon_picker.dart';
import '../widgets/provider_input_row.dart';
import '../widgets/provider_sponsor_card.dart';
import '../widgets/provider_test_details.dart';
import '../widgets/llamacpp_models.dart';
import '../widgets/model_protocol.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import '../widgets/share_provider_sheet.dart';
import 'multi_key_manager_page.dart';
import 'provider_more_page.dart';

part 'provider_detail_models.dart';
part 'provider_detail_controls.dart';

enum _TestState { idle, loading, success, error, stale }

class ProviderDetailPage extends StatefulWidget {
  const ProviderDetailPage({
    super.key,
    required this.keyName,
    required this.displayName,
    this.initialTabIndex = 0,
  });
  final String keyName;
  final String displayName;
  final int initialTabIndex;

  @override
  State<ProviderDetailPage> createState() => _ProviderDetailPageState();
}

class _ProviderDetailPageState extends State<ProviderDetailPage> {
  late final PageController _pc;
  late int _index;
  late ProviderConfig _cfg;
  late final SettingsProvider _settings;
  late ProviderKind _kind;
  final _nameCtrl = TextEditingController();
  final _keyCtrl = TextEditingController();
  final _baseCtrl = TextEditingController();
  late final ProviderUrlEditor _baseEditor;
  final _baseFieldKey = GlobalKey<ProviderBaseUrlFieldState>();
  final _urlHintKey = GlobalKey();
  final _pathCtrl = TextEditingController();
  // Google Vertex AI extras
  final _locationCtrl = TextEditingController();
  final _projectCtrl = TextEditingController();
  final _saJsonCtrl = TextEditingController();
  bool _enabled = true;
  bool _useResp = false; // openai
  bool _promptCacheKeyEnabled = false; // openai
  bool _vertexAI = false; // google
  bool _showApiKey = false; // toggle visibility
  bool _multiKeyEnabled = false; // single/multi key mode

  // 模型选择模式相关
  bool _isSelectionMode = false;
  final Set<String> _selectedModels = {};
  bool _isDetecting = false;
  bool _detectUseStream = false;
  final Map<String, bool> _detectionResults = {};
  final Map<String, String> _detectionErrorMessages = {};
  String? _currentDetectingModel;
  final Set<String> _pendingModels = {};
  bool _aihubmixAppCodeEnabled = false;
  bool _claudePromptCachingEnabled = false;
  String _claudePromptCachingTtl = ProviderConfig.claudePromptCachingTtl5m;

  final _configScroll = ScrollController();
  final _modelsScroll = ScrollController();
  final _nameFocus = FocusNode();
  final _keyFocus = FocusNode();
  final _searchFocus = FocusNode();
  final _search = TextEditingController();
  bool _editingName = false;
  String _query = '';
  bool get _searching => _searchFocus.hasFocus || _search.text.isNotEmpty;
  int _detectionRun = 0;
  int _completed = 0;
  int _total = 0;
  ProviderConfig? _beforeRemoval;
  Set<String> _leaving = {};
  Set<String> _restoring = {};

  String? _testModel;
  _TestState _test = _TestState.idle;
  ProviderTestFailure? _failure;
  String _requestUrl = '';
  String _testBaseUrl = '';
  int _latencyMs = 0;
  bool _showDetails = false;
  int _testRun = 0;

  String get _name => _nameCtrl.text.trim().isEmpty
      ? widget.displayName
      : _nameCtrl.text.trim();
  AppLocalizations get _l => AppLocalizations.of(context)!;
  ColorScheme get _cs => Theme.of(context).colorScheme;
  double get _top => MediaQuery.paddingOf(context).top + 56;

  @override
  void initState() {
    super.initState();
    _index = widget.initialTabIndex.clamp(0, 1);
    _pc = PageController(initialPage: _index);
    final settings = context.read<SettingsProvider>();
    _settings = settings;
    _cfg = settings.getProviderConfig(
      widget.keyName,
      defaultName: widget.displayName,
    );
    _kind = ProviderConfig.classify(
      widget.keyName,
      explicitType: _cfg.providerType,
    );
    _enabled = _cfg.enabled;
    _nameCtrl.text = _cfg.name;
    _keyCtrl.text = _cfg.apiKey;
    _baseCtrl.text = _cfg.baseUrl;
    _baseEditor = ProviderUrlEditor(
      _baseCtrl,
      llamaCpp: _cfg.isLlamaCpp,
      autoVersionDisabled: _cfg.isFal || _cfg.autoVersionDisabled,
    );
    _pathCtrl.text = _cfg.chatPath ?? '/chat/completions';
    _useResp = _cfg.useResponseApi ?? false;
    _promptCacheKeyEnabled = _cfg.promptCacheKeyEnabled;
    _vertexAI = _cfg.vertexAI ?? false;
    _locationCtrl.text = _cfg.location ?? '';
    _projectCtrl.text = _cfg.projectId ?? '';
    _saJsonCtrl.text = _cfg.serviceAccountJson ?? '';
    _multiKeyEnabled = _cfg.multiKeyEnabled ?? false;
    _aihubmixAppCodeEnabled = _cfg.aihubmixAppCodeEnabled ?? false;
    _claudePromptCachingEnabled = _cfg.claudePromptCachingEnabled ?? false;
    _claudePromptCachingTtl = ProviderConfig.resolveClaudePromptCachingTtl(
      _cfg.claudePromptCachingTtl,
    );
    _testModel = connectionTestModels(_cfg).firstOrNull;
    _nameFocus.addListener(_finishName);
    _searchFocus.addListener(_updateSearch);
    _baseEditor.addListener(_onBaseDraft);
    _settings.addListener(_syncProviderSettings);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _cfg.enabled && _cfg.llamaCatalog?.stale == true) {
        _cfg.llamaCatalog!.refresh(_cfg);
      }
    });
  }

  void _syncProviderSettings() {
    final next = _settings.providerConfigs[widget.keyName];
    if (next == null || (identical(_cfg, next) && !next.isLlamaCpp)) return;
    final previous = _cfg;
    _cfg = next;
    if (previous.enabled != next.enabled ||
        previous.models != next.models ||
        previous.keyGroups != next.keyGroups ||
        previous.multiKeyEnabled != next.multiKeyEnabled ||
        previous.disabledModels != next.disabledModels ||
        previous.modelOverrides != next.modelOverrides ||
        previous.kind != next.kind ||
        previous.baseUrl != next.baseUrl) {
      final candidates = connectionTestModels(next);
      if (_testModel == null || !candidates.contains(_testModel)) {
        _testModel = candidates.firstOrNull;
        _resetTest();
      }
    }
    if (_test != _TestState.idle &&
        _test != _TestState.stale &&
        !const DeepCollectionEquality().equals(
          connectionTestSettings(previous, _testModel!),
          connectionTestSettings(next, _testModel!),
        )) {
      _markStale();
    }
    if (previous.name == next.name &&
        previous.apiKey == next.apiKey &&
        previous.enabled == next.enabled &&
        previous.baseUrl == next.baseUrl &&
        previous.isLlamaCpp == next.isLlamaCpp &&
        previous.providerType == next.providerType &&
        previous.multiKeyEnabled == next.multiKeyEnabled) {
      return;
    }
    if (_nameCtrl.text == previous.name) _nameCtrl.text = next.name;
    if (_keyCtrl.text == previous.apiKey) _keyCtrl.text = next.apiKey;
    if (_enabled == previous.enabled) _enabled = next.enabled;
    if (_multiKeyEnabled == (previous.multiKeyEnabled ?? false)) {
      _multiKeyEnabled = next.multiKeyEnabled ?? false;
    }
    if (_kind == previous.kind) _kind = next.kind;
    _baseEditor.sync(next);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _settings.removeListener(_syncProviderSettings);
    _configScroll.dispose();
    _modelsScroll.dispose();
    _nameFocus.dispose();
    _keyFocus.dispose();
    _searchFocus.dispose();
    _search.dispose();
    _pc.dispose();
    _nameCtrl.dispose();
    _keyCtrl.dispose();
    _baseEditor.dispose();
    _baseCtrl.dispose();
    _pathCtrl.dispose();
    _locationCtrl.dispose();
    _projectCtrl.dispose();
    _saJsonCtrl.dispose();
    super.dispose();
  }

  void _finishName() {
    if (_nameFocus.hasFocus || !_editingName) return;
    _nameCtrl.text = _name;
    setState(() => _editingName = false);
  }

  void _changeTab(int index) {
    if (index == _index) return;
    FocusScope.of(context).unfocus();
    if (index == 1) _commitBaseUrlDraft();
    setState(() => _index = index);
  }

  void _openTab(int index) {
    _changeTab(index);
    final duration = handoffDuration(context, 280);
    if (duration == Duration.zero) {
      _pc.jumpToPage(index);
    } else {
      _pc.animateToPage(index, duration: duration, curve: handoffCurve);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final selecting = _index == 1 && _isSelectionMode;
    final tabs = [
      Stack(
        children: [
          _buildConfigTab(sp),
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
            const _BottomFade(height: 72),
        ],
      ),
      _buildModelsTab(sp),
    ];
    return SelectionBackScope(
      selecting: _isSelectionMode,
      onCancel: _exitSelectionMode,
      child: PopScope<Object?>(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) _commitBaseUrlDraft();
        },
        child: Scaffold(
          backgroundColor: _cs.surface,
          body: SafeArea(
            top: false,
            bottom: false,
            child: DefaultTextStyle.merge(
              style: const TextStyle(letterSpacing: 0),
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                child: Stack(
                  children: [
                    ListenableBuilder(
                      listenable: _keyFocus,
                      builder: (context, _) => PageView(
                        controller: _pc,
                        onPageChanged: _changeTab,
                        physics: _keyFocus.hasFocus
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        children: tabs,
                      ),
                    ),
                    _TopFade(
                      controller: _index == 0 ? _configScroll : _modelsScroll,
                      height: _top + 28,
                    ),
                    Positioned(
                      top: MediaQuery.paddingOf(context).top,
                      left: 8,
                      right: 8,
                      height: 52,
                      child: _swap(
                        context,
                        selecting,
                        selecting ? _selectionBar() : _normalBar(),
                        offset: 6,
                        fill: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _normalBar() => Row(
    children: [
      IosIconButton(
        icon: Lucide.ArrowLeft,
        size: 22,
        minSize: 44,
        tooltip: _l.settingsPageBackButton,
        semanticLabel: _l.settingsPageBackButton,
        onTap: () => Navigator.of(context).maybePop(),
      ),
      Expanded(
        child: Center(
          child: SizedBox(
            width: 184,
            child: SlidingSegmentedTabs(
              tabs: [
                SegmentedTab(label: _l.providerDetailPageConfigTab),
                SegmentedTab(label: _l.providerDetailPageModelsTab),
              ],
              index: _index,
              borderRadius: 18,
              onChanged: _openTab,
            ),
          ),
        ),
      ),
      IosIconButton(
        icon: Lucide.Share2,
        size: 20,
        minSize: 44,
        tooltip: _l.providerDetailPageShareTooltip,
        semanticLabel: _l.providerDetailPageShareTooltip,
        onTap: () => showShareProviderSheet(context, widget.keyName),
      ),
    ],
  );

  Widget _selectionBar() {
    final all =
        _selectedModels.length == _cfg.models.length && _cfg.models.isNotEmpty;
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: IosIconButton(
              icon: Lucide.X,
              size: 22,
              minSize: 44,
              tooltip: _l.providerDetailPageCancelButton,
              semanticLabel: _l.providerDetailPageCancelButton,
              onTap: _exitSelectionMode,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _SelectedCount(count: _selectedModels.length),
            ),
          ),
        ),
        SizedBox(
          width: 80,
          child: IosCardPress(
            onTap: _isDetecting
                ? null
                : () => setState(() {
                    _selectedModels.clear();
                    if (!all) _selectedModels.addAll(_cfg.models);
                  }),
            baseColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    all
                        ? _l.sideDrawerSelectionDeselectAll
                        : _l.sideDrawerSelectionSelectAll,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: AppFontWeights.semibold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _deleteProvider() async {
    final l10n = _l;
    final assistantProvider = context.read<AssistantProvider>();
    final chatService = context.read<ChatService>();
    final settings = context.read<SettingsProvider>();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.providerDetailPageDeleteProviderTitle),
        content: Text(l10n.providerDetailPageDeleteProviderContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.providerDetailPageCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.providerDetailPageDeleteButton,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) {
      // Clear assistant-level model selections that reference this provider
      try {
        for (final a in assistantProvider.assistants) {
          if (a.chatModelProvider == widget.keyName) {
            await assistantProvider.updateAssistant(
              a.copyWith(clearChatModel: true),
            );
          }
        }
        // Conversations can pin a model too.
        await chatService.clearConversationModelOverrides(
          providerKey: widget.keyName,
        );
      } catch (_) {}

      // Remove provider config and related selections/pins
      await settings.removeProviderConfig(widget.keyName);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.providerDetailPageProviderDeletedSnackbar,
        type: NotificationType.success,
      );
      Navigator.of(context).pop();
    }
  }

  Future<void> _editProviderAvatar(BuildContext context) async {
    final source = await showProviderAvatarSourceMenu(context, desktop: false);
    if (source == null || !context.mounted) return;
    final settings = context.read<SettingsProvider>();
    switch (source) {
      case AvatarSource.builtin:
        await _pickProviderIcon();
      case AvatarSource.lobehub:
        await _inputLobehubIcon();
      case AvatarSource.image:
        try {
          final image = await ImagePicker().pickImage(
            source: ImageSource.gallery,
            requestFullMetadata: false,
          );
          if (image != null && image.path.isNotEmpty) {
            await settings.setProviderAvatarFilePath(
              widget.keyName,
              image.path,
            );
          }
        } catch (_) {}
      case AvatarSource.url:
        await _inputProviderAvatarUrl();
      case AvatarSource.reset:
        await settings.resetProviderAvatar(widget.keyName);
      case AvatarSource.emoji:
        break; // Only MCP opts into emoji sources.
    }
  }

  Future<void> _inputProviderAvatarUrl() async {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<SettingsProvider>();
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        bool valid(String s) =>
            s.trim().startsWith('http://') || s.trim().startsWith('https://');
        String value = '';
        return StatefulBuilder(
          builder: (ctx2, setLocal) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              backgroundColor: context.overlaySurface,
              title: Text(l10n.sideDrawerImageUrlDialogTitle),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.sideDrawerImageUrlDialogHint,
                  filled: true,
                  fillColor: ctx2.appColors.surfaceFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.transparent),
                  ),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    borderSide: BorderSide(color: Colors.transparent),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: cs.primary.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                onChanged: (v) => setLocal(() => value = v),
                onSubmitted: (_) {
                  if (valid(value)) Navigator.of(ctx2).pop(true);
                },
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(l10n.sideDrawerCancel),
                ),
                TextButton(
                  onPressed: valid(value)
                      ? () => Navigator.of(ctx).pop(true)
                      : null,
                  child: Text(
                    l10n.sideDrawerSave,
                    style: TextStyle(
                      color: valid(value)
                          ? cs.primary
                          : cs.onSurface.withValues(alpha: 0.38),
                      fontWeight: AppFontWeights.semibold,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok == true) {
      final url = controller.text.trim();
      if (url.isNotEmpty) {
        await settings.setProviderAvatarUrl(widget.keyName, url);
      }
    }
  }

  Future<void> _inputLobehubIcon() async {
    final settings = context.read<SettingsProvider>();
    final avatar = await showAvatarInputDialog(
      context,
      type: AvatarType.lobehub,
      desktop: false,
      initial: settings.getProviderConfig(widget.keyName).avatar,
      keyPrefix: 'provider-lobehub-icon',
    );
    if (avatar != null && mounted) {
      await settings.setProviderAvatarLobehub(
        widget.keyName,
        avatar.value,
        monochrome: avatar.monochrome,
      );
    }
  }

  Future<void> _pickProviderIcon() async {
    final settings = context.read<SettingsProvider>();
    final current = settings.getProviderConfig(widget.keyName);
    final asset = await showProviderIconPicker(
      context,
      selectedAsset: current.avatarType == 'icon' ? current.avatarValue : null,
    );
    if (asset != null && mounted) {
      await settings.setProviderAvatarIcon(widget.keyName, asset);
    }
  }

  Future<void> _copyApiKey() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: key));
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: _l.providerDetailPageCopyApiKeyFailed,
        type: NotificationType.error,
      );
      return;
    }
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: _l.chatMessageWidgetCopiedToClipboard,
      type: NotificationType.success,
    );
  }

  Widget _buildConfigTab(SettingsProvider settings) {
    final gid = settings.groupIdForProvider(widget.keyName);
    final groupName = gid == null
        ? _l.providerGroupsOther
        : (settings.groupById(gid)?.name ?? _l.providerGroupsOther);
    final key = widget.keyName.toLowerCase();
    final fixed = key == 'kelivoin';
    final vertex = _kind == ProviderKind.google && _vertexAI;
    final config = _cfg.copyWith(
      providerType: _kind,
      useResponseApi: _useResp,
      chatPath: _pathCtrl.text,
      vertexAI: _vertexAI,
      location: _locationCtrl.text,
      projectId: _projectCtrl.text,
    );
    return SingleChildScrollView(
      key: const PageStorageKey('provider-config'),
      controller: _configScroll,
      padding: EdgeInsets.fromLTRB(16, _top + 4, 16, 112),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProviderSponsorCard(providerKey: widget.keyName, inline: true),
          _Card([
            _identity(fixed),
            ProviderBalanceBadge(
              providerKey: widget.keyName,
              displayName: widget.displayName,
              showManualResultWhenDisabled: true,
              layout: ProviderBalanceLayout.detail,
            ),
            _ValueRow(
              _l.providerGroupsGroupLabel,
              value: Text(groupName),
              onTap: () => showProviderGroupPickerSheet(
                context,
                providerKey: widget.keyName,
              ),
            ),
          ]),
          _heading(context, _l.providerDetailConnection),
          _Card.resizing([
            if (!vertex) ...[
              if (!fixed && !_multiKeyEnabled)
                ProviderInputRow(
                  key: const ValueKey('provider-key'),
                  inCard: true,
                  label: _cfg.isLlamaCpp
                      ? _l.searchServicesDialogApiKeyOptional
                      : _l.multiKeyPageKey,
                  controller: _keyCtrl,
                  focusNode: _keyFocus,
                  hint: _cfg.isFal
                      ? _l.creationFalKeyHint
                      : _l.providerDetailPageApiKeyExample,
                  obscure: !_showApiKey,
                  enableSuggestions: false,
                  trailing: TrailingKind.eye,
                  onCopyApiKey: _copyApiKey,
                  onTrailingTap: () =>
                      setState(() => _showApiKey = !_showApiKey),
                  onChanged: (_) => _save(),
                ),
              ProviderBaseUrlField(
                key: _baseFieldKey,
                hintKey: _urlHintKey,
                editor: _baseEditor,
                config: config,
                defaultBaseUrl: ProviderConfig.defaultsFor(
                  widget.keyName,
                  displayName: widget.displayName,
                ).baseUrl,
                onDetachedUndo: (bare, replaced) => undoSavedProviderUrl(
                  settings,
                  widget.keyName,
                  bare,
                  replaced,
                ),
                restoreDefault: SettingsProvider.isBuiltInProvider(
                  widget.keyName,
                ),
                enabled: !fixed,
                onCommit: _applyBaseUrlCommit,
              ),
              if (_kind == ProviderKind.openai &&
                  !_cfg.isLlamaCpp &&
                  !_cfg.isFal &&
                  !fixed &&
                  !_useResp)
                ProviderInputRow(
                  key: const ValueKey('provider-path'),
                  inCard: true,
                  label: _l.providerDetailPageApiPathLabel,
                  controller: _pathCtrl,
                  enabled: key != 'openai',
                  hint: '/chat/completions',
                  onChanged: (_) {
                    setState(() {});
                    _save();
                  },
                ),
            ] else ...[
              ProviderInputRow(
                key: const ValueKey('provider-location'),
                inCard: true,
                label: _l.providerDetailPageLocationLabel,
                controller: _locationCtrl,
                hint: 'us-central1',
                onChanged: (_) => _save(),
              ),
              ProviderInputRow(
                key: const ValueKey('provider-project'),
                inCard: true,
                label: _l.providerDetailPageProjectIdLabel,
                controller: _projectCtrl,
                hint: 'my-project-id',
                onChanged: (_) => _save(),
              ),
              Padding(
                padding: _rowPadding,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _l.providerDetailPageServiceAccountJsonLabel,
                            style: TextStyle(
                              fontSize: 12,
                              color: _cs.onSurfaceVariant,
                              fontWeight: AppFontWeights.medium,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _importServiceAccountJson,
                          icon: const Icon(Lucide.Upload, size: 16),
                          label: Text(_l.providerDetailPageImportJsonButton),
                        ),
                      ],
                    ),
                    TextField(
                      controller: _saJsonCtrl,
                      minLines: 4,
                      maxLines: 8,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration.collapsed(
                        hintText: '{\n  "type": "service_account", ...\n}',
                      ),
                      onChanged: (_) => _save(),
                    ),
                  ],
                ),
              ),
            ],
          ]),
          _resize(
            context,
            Padding(
              key: _urlHintKey,
              padding: const EdgeInsets.fromLTRB(4, 7, 4, 0),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: _muted(context),
                ),
                child: vertex
                    ? ProviderRequestUrlPreview(config: config, compact: true)
                    : ProviderUrlHint(
                        editor: _baseEditor,
                        source: config,
                        compact: true,
                      ),
              ),
            ),
          ),
          if (!_cfg.isFal) ...[
            _heading(context, _l.providerDetailInterface),
            _Card.resizing([
              if (!fixed)
                _ChoiceRow(
                  _l.providerDetailPageProviderTypeTitle,
                  [
                    'OpenAI',
                    'Gemini',
                    'Claude',
                    if (!SettingsProvider.isBuiltInProvider(widget.keyName))
                      'llama.cpp',
                  ],
                  _cfg.isLlamaCpp ? 3 : _kind.index,
                  (index) {
                    // Normalize the draft using the protocol it was entered for.
                    _commitBaseUrlDraft();
                    FocusScope.of(context).unfocus();
                    setState(
                      () => _kind = index == 3
                          ? ProviderKind.openai
                          : ProviderKind.values[index],
                    );
                    _save(llamaCpp: index == 3);
                  },
                ),
              if (!_cfg.isLlamaCpp) _interfaceOptions(),
            ]),
            ProtocolHint(_cfg),
          ],
          _heading(context, _l.providerDetailTestHeading),
          _testCard(),
          const SizedBox(height: 20),
          _Card([
            _OptionRow(
              _l.providerDetailPageMultiKeyModeTitle,
              subtitle: _l.providerDetailMultiKeyHint,
              value: _multiKeyEnabled,
              onChanged: (value) {
                setState(() => _multiKeyEnabled = value);
                _save();
              },
            ),
            if (_multiKeyEnabled)
              _ValueRow(
                _l.providerDetailPageManageKeysButton,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => MultiKeyManagerPage(
                      providerKey: widget.keyName,
                      providerDisplayName: widget.displayName,
                    ),
                  ),
                ),
              ),
            _ValueRow(
              _l.providerDetailPageMore,
              subtitle: _l.providerDetailMoreHint,
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ProviderMorePage(
                    providerKey: widget.keyName,
                    providerDisplayName: widget.displayName,
                  ),
                ),
              ),
            ),
          ]),
          if (!SettingsProvider.isBuiltInProvider(widget.keyName)) ...[
            const SizedBox(height: 20),
            _Card([
              IosCardPress(
                onTap: _deleteProvider,
                baseColor: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(Lucide.Trash2, size: 18, color: _cs.error),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _l.providerDetailPageDeleteProviderTitle,
                          style: TextStyle(
                            fontSize: 15,
                            height: 20 / 15,
                            color: _cs.error,
                            fontWeight: AppFontWeights.medium,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ]),
          ],
          if (key == 'siliconflow')
            Padding(
              padding: const EdgeInsets.only(top: 26),
              child: Opacity(
                opacity: .9,
                child: Image.asset(
                  Theme.of(context).brightness == Brightness.dark
                      ? 'assets/icons/Powered-by-dark.png'
                      : 'assets/icons/Powered-by-light.png',
                  height: 40,
                  fit: BoxFit.contain,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _identity(bool fixed) {
    final style = TextStyle(
      fontSize: 17,
      height: 22 / 17,
      fontWeight: AppFontWeights.semibold,
      color: _cs.onSurface,
    );
    final status = _enabled
        ? _l.providerDetailEnabled
        : _l.providerDetailDisabled;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: _l.providerDetailChangeAvatar,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ProviderAvatar(
                  providerKey: widget.keyName,
                  displayName: _name,
                  size: 44,
                  iconScale: 26 / 44,
                  onTap: () {
                    Haptics.light();
                    _editProviderAvatar(context);
                  },
                ),
                PositionedDirectional(
                  end: -3,
                  bottom: -3,
                  child: IgnorePointer(
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.appColors.surfaceCard,
                        border: Border.all(
                          width: .6,
                          color: context.appColors.hairlineStrong,
                        ),
                      ),
                      child: Icon(
                        Lucide.Camera,
                        size: 10,
                        color: _cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: _swap(
                context,
                _editingName,
                _editingName
                    ? Container(
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          10,
                          0,
                          4,
                          0,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const ValueKey('provider-name'),
                                controller: _nameCtrl,
                                focusNode: _nameFocus,
                                autocorrect: false,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 20 / 15,
                                  fontWeight: AppFontWeights.regular,
                                  color: _cs.onSurface,
                                ),
                                onChanged: (_) => _save(),
                                decoration: InputDecoration.collapsed(
                                  hintText: widget.displayName,
                                ),
                              ),
                            ),
                            _ClearButton(
                              onTap: () {
                                _nameCtrl.clear();
                                _nameFocus.requestFocus();
                                _save();
                              },
                            ),
                          ],
                        ),
                      )
                    : Semantics(
                        label: fixed ? null : _l.providerDetailEditName,
                        child: IosCardPress(
                          onTap: fixed
                              ? null
                              : () {
                                  _nameCtrl.selection = TextSelection.collapsed(
                                    offset: _nameCtrl.text.length,
                                  );
                                  setState(() => _editingName = true);
                                  _nameFocus.requestFocus();
                                },
                          baseColor: Colors.transparent,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _name,
                                      style: style,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (!fixed) ...[
                                    const SizedBox(width: 6),
                                    Icon(
                                      Lucide.Pencil,
                                      size: 14,
                                      color: _muted(context),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '$status · ${_l.modelCatalogModelCount(_cfg.models.length)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 18 / 13,
                                  color: _cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                alignment: AlignmentDirectional.centerStart,
                scale: .98,
              ),
            ),
          ),
          const SizedBox(width: 12),
          IosSwitch(
            value: _enabled,
            semanticLabel: _l.providerDetailPageEnabledTitle,
            onChanged: (v) {
              setState(() => _enabled = v);
              _save();
            },
          ),
        ],
      ),
    );
  }

  Widget _interfaceOptions() {
    final rows = [
      if (_kind == ProviderKind.openai) ...[
        _OptionRow(
          _l.providerDetailResponsesTitle,
          value: _useResp,
          subtitle: _l.providerDetailResponsesHint,
          onChanged: (v) {
            setState(() => _useResp = v);
            _save();
          },
        ),
        if (!_cfg.isOAuth)
          _OptionRow(
            _l.providerDetailPagePromptCacheKeyTitle,
            value: _promptCacheKeyEnabled,
            subtitle: _l.providerDetailCacheKeyHint,
            help: _l.providerDetailPagePromptCacheKeyHelp,
            onChanged: (v) {
              setState(() => _promptCacheKeyEnabled = v);
              _save();
            },
          ),
      ],
      if (_kind == ProviderKind.google)
        _OptionRow(
          _l.providerDetailPageVertexAiTitle,
          value: _vertexAI,
          subtitle: _l.providerDetailVertexHint,
          onChanged: (v) {
            _commitBaseUrlDraft();
            FocusScope.of(context).unfocus();
            setState(() => _vertexAI = v);
            _save();
          },
        ),
      if (_isAihubmix)
        _OptionRow(
          _l.providerDetailPageAihubmixAppCodeLabel,
          subtitle: _l.providerDetailPageAihubmixAppCodeHelp,
          value: _aihubmixAppCodeEnabled,
          onChanged: (v) {
            setState(() => _aihubmixAppCodeEnabled = v);
            _save();
          },
        ),
      if (_supportsClaudePromptCaching)
        _OptionRow(
          _l.providerDetailPageClaudePromptCachingTitle,
          subtitle: _l.providerDetailClaudeCacheHint,
          help: _l.providerDetailPageClaudePromptCachingHelp,
          value: _claudePromptCachingEnabled,
          onChanged: (v) {
            setState(() => _claudePromptCachingEnabled = v);
            _save();
          },
        ),
      if (_supportsClaudePromptCaching && _claudePromptCachingEnabled)
        _ChoiceRow(
          _l.providerDetailPageClaudePromptCachingTtlTitle,
          [
            _l.providerDetailPageClaudePromptCachingTtl5m,
            _l.providerDetailPageClaudePromptCachingTtl1h,
          ],
          _claudePromptCachingTtl == ProviderConfig.claudePromptCachingTtl5m
              ? 0
              : 1,
          (index) {
            setState(
              () => _claudePromptCachingTtl = index == 0
                  ? ProviderConfig.claudePromptCachingTtl5m
                  : ProviderConfig.claudePromptCachingTtl1h,
            );
            _save();
          },
          help: _l.providerDetailPageClaudePromptCachingTtlHelp,
        ),
    ];
    // Only the active controls are painted, even when switching repeatedly.
    final options = _cardRows(context, rows);
    if (MediaQuery.disableAnimationsOf(context)) return options;
    return KeyedSubtree(
      key: ValueKey(_kind),
      child: options.appear(
        duration: const Duration(milliseconds: 200),
        begin: .45,
      ),
    );
  }

  bool get _isAihubmix {
    final keyLower = widget.keyName.toLowerCase();
    final baseLower = _baseCtrl.text.toLowerCase();
    return keyLower.contains('aihubmix') || baseLower.contains('aihubmix.com');
  }

  bool get _isOpenRouter {
    final keyLower = widget.keyName.toLowerCase();
    final baseLower = _baseCtrl.text.toLowerCase();
    return keyLower.contains('openrouter') || baseLower.contains('openrouter');
  }

  bool get _supportsClaudePromptCaching {
    return _cfg.hasClaudeModels ||
        _kind == ProviderKind.claude ||
        (_kind == ProviderKind.openai && _isOpenRouter);
  }

  void _applyBaseUrlCommit(NormalizeResult result) {
    if (_kind == ProviderKind.openai && result.movedPath != null) {
      _pathCtrl.text = result.movedPath!;
    }
    setState(() {});
    _save();
  }

  // The config page can be unmounted by PageView before the route is popped.
  // Commit through the page-owned editor so leaving either page cannot lose it.
  void _commitBaseUrlDraft() {
    if (!_baseEditor.dirty) return;
    final settings = context.read<SettingsProvider>();
    final kind = _kind;
    final bare = normalizeBaseUrl(
      _baseCtrl.text,
      kind,
      allowAutoVersion: false,
    ).value;
    final result = _baseEditor.commit(kind);
    if (result.error != null) return;
    _applyBaseUrlCommit(result);
    if (!result.notes.contains(NormalizeNote.addedVersion)) return;
    final l10n = AppLocalizations.of(context)!;
    showAppSnackBar(
      context,
      message: l10n.providerAutoVersionAdded(providerUrlVersion(kind)),
      actionLabel: l10n.providerUndo,
      onAction: () {
        if (!mounted) {
          undoSavedProviderUrl(settings, widget.keyName, bare, result.value);
          return;
        }
        if (_baseCtrl.text != result.value) return;
        final undone = _baseEditor.undoAutoVersion(kind);
        if (undone != null) _applyBaseUrlCommit(undone);
      },
    );
  }

  Future<void> _save({bool? llamaCpp}) async {
    final settings = context.read<SettingsProvider>();
    if (!SettingsProvider.isBuiltInProvider(widget.keyName) &&
        !settings.providerConfigs.containsKey(widget.keyName)) {
      showAppSnackBar(
        context,
        message: AppLocalizations.of(context)!.appControlEditConflict,
        type: NotificationType.warning,
      );
      return;
    }
    final assistantProvider = context.read<AssistantProvider>();
    final chatService = context.read<ChatService>();
    final old = settings.getProviderConfig(
      widget.keyName,
      defaultName: widget.displayName,
    );
    String projectId = _projectCtrl.text.trim();
    if ((_kind == ProviderKind.google) && _vertexAI && projectId.isEmpty) {
      try {
        final obj = jsonDecode(_saJsonCtrl.text) as Map<String, dynamic>;
        projectId = (obj['project_id'] as String?)?.trim() ?? '';
      } catch (_) {}
    }
    final updated = old.copyWith(
      enabled: _enabled,
      name: _nameCtrl.text.trim().isEmpty
          ? widget.displayName
          : _nameCtrl.text.trim(),
      apiKey: _keyCtrl.text.trim(),
      baseUrl: _baseEditor.valueForSave(_kind) ?? old.baseUrl,
      autoVersionDisabled: _baseEditor.autoVersionDisabled,
      llamaCpp: llamaCpp,
      providerType: _kind, // Save the selected provider type
      chatPath: _kind == ProviderKind.openai
          ? _pathCtrl.text.trim()
          : old.chatPath,
      useResponseApi: _kind == ProviderKind.openai
          ? _useResp
          : old.useResponseApi,
      promptCacheKeyEnabled: _kind == ProviderKind.openai
          ? _promptCacheKeyEnabled
          : old.promptCacheKeyEnabled,
      vertexAI: _kind == ProviderKind.google ? _vertexAI : old.vertexAI,
      location: _kind == ProviderKind.google
          ? _locationCtrl.text.trim()
          : old.location,
      projectId: _kind == ProviderKind.google ? projectId : old.projectId,
      serviceAccountJson: _kind == ProviderKind.google
          ? _saJsonCtrl.text.trim()
          : old.serviceAccountJson,
      multiKeyEnabled: _multiKeyEnabled,
      aihubmixAppCodeEnabled: _aihubmixAppCodeEnabled,
      claudePromptCachingEnabled: _supportsClaudePromptCaching
          ? _claudePromptCachingEnabled
          : false,
      claudePromptCachingTtl: _supportsClaudePromptCaching
          ? _claudePromptCachingTtl
          : ProviderConfig.claudePromptCachingTtl5m,
      // preserve models and modelOverrides and proxy fields implicitly via copyWith
    );
    await settings.setProviderConfig(widget.keyName, updated);

    // If provider is now disabled but was previously enabled, clear model selections
    if (!_enabled && old.enabled) {
      await settings.clearSelectionsForProvider(widget.keyName);
      // Also clear assistant-level model selections referencing this provider
      try {
        for (final a in assistantProvider.assistants) {
          if (a.chatModelProvider == widget.keyName) {
            await assistantProvider.updateAssistant(
              a.copyWith(clearChatModel: true),
            );
          }
        }
        // Conversations can pin a model too.
        await chatService.clearConversationModelOverrides(
          providerKey: widget.keyName,
        );
      } catch (_) {}
    }

    if (!mounted) return;
    // Silent auto-save (no snackbar) for immediate-save UX
  }

  Future<void> _importServiceAccountJson() async {
    try {
      // Lazy import to avoid hard dependency errors in web
      // ignore: avoid_dynamic_calls
      // ignore: import_of_legacy_library_into_null_safe
      // Using file_picker which is already in pubspec
      // import placed at top-level of this file
      final picker = await _pickJsonFile();
      if (picker == null) return;
      _saJsonCtrl.text = picker;
      // Auto-fill projectId if available
      try {
        final obj = jsonDecode(_saJsonCtrl.text) as Map<String, dynamic>;
        final pid = (obj['project_id'] as String?)?.trim();
        if ((pid ?? '').isNotEmpty && _projectCtrl.text.trim().isEmpty) {
          _projectCtrl.text = pid!;
        }
      } catch (_) {}
      if (mounted) {
        setState(() {});
        await _save();
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, message: '$e', type: NotificationType.error);
    }
  }

  Future<String?> _pickJsonFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return null;
      final file = result.files.single;
      final path = file.path;
      if (path == null) return null;
      final text = await File(path).readAsString();
      return text;
    } catch (e) {
      return null;
    }
  }

  void _onBaseDraft() {
    if (_baseEditor.dirty &&
        _test != _TestState.idle &&
        _test != _TestState.stale) {
      setState(_markStale);
    }
  }

  void _markStale() {
    if (_test == _TestState.idle) return;
    _testRun++;
    _test = _TestState.stale;
    _showDetails = false;
  }

  void _resetTest() {
    _testRun++;
    _test = _TestState.idle;
    _showDetails = false;
    _failure = null;
  }

  Future<void> _pickTestModel() async {
    if (_test == _TestState.loading) return;
    if (_testModel == null) {
      _openTab(1);
      return;
    }
    final selected = await showModelPickerForTest(
      context,
      widget.keyName,
      widget.displayName,
      initialModelId: _testModel,
    );
    if (!mounted || selected == null || _testModel == selected) return;
    setState(() {
      _testModel = selected;
      _resetTest();
    });
  }

  Future<void> _testConnection() async {
    if (_test == _TestState.loading || _isDetecting) return;
    if (_baseFieldKey.currentState?.commit() == false) return;
    FocusScope.of(context).unfocus();
    final modelId = _testModel;
    if (modelId == null) return _pickTestModel();
    final cfg = _settings.getProviderConfig(
      widget.keyName,
      defaultName: widget.displayName,
    );
    final run = ++_testRun;
    final watch = Stopwatch()..start();
    setState(() {
      _test = _TestState.loading;
      _showDetails = false;
      _testBaseUrl = cfg.baseUrl;
      _requestUrl = '';
    });
    try {
      _requestUrl = ProviderManager.connectionTestUrl(
        cfg,
        modelId,
        useStream: _detectUseStream,
      );
      await ProviderManager.testConnection(
        cfg,
        modelId,
        useStream: _detectUseStream,
        onRequestUrl: (url) {
          if (run == _testRun) _requestUrl = url;
        },
      );
      if (!mounted || run != _testRun) return;
      setState(() {
        _test = _TestState.success;
        _latencyMs = watch.elapsedMilliseconds;
        _failure = null;
      });
    } catch (error) {
      if (!mounted || run != _testRun) return;
      setState(() {
        _test = _TestState.error;
        _failure = ProviderTestFailure(error, _l);
      });
    } finally {
      watch.stop();
    }
  }

  void _toggleStream(bool value) {
    setState(() {
      _detectUseStream = value;
      if (_test == _TestState.loading) _resetTest();
    });
  }

  Widget _testCard() {
    final busy = _test == _TestState.loading;
    final stale = _test == _TestState.stale;
    final modelId = _testModel;
    final (icon, title, subtitle) = switch (_test) {
      _TestState.idle => (
        Icon(Lucide.HeartPulse, color: _cs.onSurfaceVariant, size: 20),
        _l.providerDetailUntested,
        _l.providerDetailTestHint,
      ),
      _TestState.loading => (
        _spinner(context, 18),
        _l.providerDetailPageTestingMessage,
        _l.providerDetailAwaiting,
      ),
      _TestState.success => (
        Icon(Lucide.CheckCircle, color: context.appColors.success, size: 20),
        _l.providerDetailPageTestSuccessMessage,
        '$_latencyMs ms',
      ),
      _TestState.error => (
        Icon(Lucide.CircleX, color: _cs.error, size: 20),
        _l.providerDetailTestFailed,
        _failure!.inlineReason,
      ),
      _TestState.stale => (
        Icon(Lucide.CircleAlert, color: context.appColors.warning, size: 20),
        _l.providerDetailModified,
        _l.providerDetailRetestHint,
      ),
    };
    return _Card([
      Column(
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: _rowPadding,
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 24,
                  child: _swap(context, _test, icon, scale: .6, pop: true),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _swap(
                    context,
                    _test,
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            height: 20 / 15,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 18 / 13,
                            color: _cs.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    offset: 3,
                    alignment: AlignmentDirectional.centerStart,
                  ),
                ),
                const SizedBox(width: 12),
                IosCardPress(
                  onTap: busy || _isDetecting ? null : _testConnection,
                  baseColor: stale
                      ? _cs.primary
                      : context.appColors.surfaceFill,
                  duration: handoffDuration(context, 200),
                  pressedScale: .97,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    height: 36,
                    constraints: const BoxConstraints(
                      minWidth: 64,
                      maxWidth: 112,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedOpacity(
                          opacity: busy ? 0 : 1,
                          duration: handoffDuration(context, 200),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _l.providerDetailPageTestButton,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: AppFontWeights.semibold,
                                color: stale ? _cs.onPrimary : _cs.onSurface,
                              ),
                            ),
                          ),
                        ),
                        if (busy) _spinner(context, 14),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_test == _TestState.success || _test == _TestState.error)
            Padding(
              padding: _rowPadding,
              child: Text(
                Uri.tryParse(_requestUrl)?.path ?? _requestUrl,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: _cs.onSurfaceVariant,
                ),
              ),
            ),
          if (_test == _TestState.error && modelId != null)
            ProtocolFailureHint(
              _cfg,
              modelId,
              onReset: () => setState(_resetTest),
            ),
          _reveal(
            context,
            _test == _TestState.error,
            Column(
              children: [
                _divider(context),
                _ValueRow(
                  _l.providerDetailRequestDetails,
                  onTap: () => setState(() => _showDetails = !_showDetails),
                  trailing: AnimatedRotation(
                    turns: _showDetails ? .5 : 0,
                    curve: _easeOut,
                    duration: handoffDuration(context, 200),
                    child: Icon(
                      Lucide.ChevronDown,
                      size: 16,
                      color: _muted(context),
                    ),
                  ),
                ),
                _reveal(
                  context,
                  _showDetails,
                  Container(
                    width: double.infinity,
                    padding: _rowPadding,
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: context.appColors.surfaceFill,
                    ),
                    child: ProviderTestDetails(
                      requestUrl: _requestUrl,
                      baseUrl: _testBaseUrl,
                      failure: _failure,
                      inline: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      _ValueRow(
        _l.providerDetailTestModel,
        value: Text(
          modelId == null
              ? _l.providerDetailPageSelectModelButton
              : modelRouteLabel(_cfg, modelId),
        ),
        onTap: busy ? null : _pickTestModel,
      ),
      _OptionRow(
        _l.providerDetailPageUseStreamingLabel,
        value: _detectUseStream,
        onChanged: busy || _isDetecting ? null : _toggleStream,
      ),
    ]);
  }

  void _updateSearch() {
    final next = _search.text.trim();
    if (_query != next && _modelsScroll.hasClients) _modelsScroll.jumpTo(0);
    setState(() => _query = next);
  }

  void _cancelSearch() {
    _searchFocus.unfocus();
    _search.clear();
    _updateSearch();
  }

  Widget _buildModelsTab(SettingsProvider settings) {
    if (!settings.providersOrder.contains(widget.keyName) &&
        !settings.providerConfigs.containsKey(widget.keyName)) {
      return Center(child: Text(_l.providerDetailPageProviderRemovedMessage));
    }
    if (_cfg.isLlamaCpp) {
      return ListView(
        controller: _modelsScroll,
        padding: EdgeInsets.fromLTRB(16, _top, 16, 96),
        children: [LlamaCppModels(config: _cfg)],
      );
    }
    final cfg = _beforeRemoval ?? _cfg;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final empty = cfg.models.isEmpty;
    final models = filterProviderModels(cfg, _query);
    final pattern = _query.isEmpty
        ? null
        : RegExp(RegExp.escape(_query), caseSensitive: false);
    final failed = _failedDetectedModels(_cfg.models);
    // The scaffold already follows the keyboard. Keep the dock above the
    // home indicator throughout the last frames of an interactive dismissal.
    final restingInset = MediaQuery.viewPaddingOf(context).bottom + 12;
    final inset = math.max(8.0, restingInset - keyboard);
    final mode = _isDetecting
        ? _DockMode.progress
        : _isSelectionMode
        ? _DockMode.batch
        : _DockMode.main;
    return Stack(
      children: [
        if (!empty)
          ReorderableListView.builder(
            key: const PageStorageKey('provider-models'),
            scrollController: _modelsScroll,
            buildDefaultDragHandles: false,
            padding: EdgeInsets.fromLTRB(8, _top, 8, inset + 116),
            header: Column(
              children: [
                if (cfg.isFal)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: FalCatalogNotice(),
                  ),
                _modelHeader(models.length),
                if (models.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 28,
                    ),
                    child: Text(
                      _l.providerDetailNoMatch(_query),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: _cs.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            itemCount: models.length,
            onReorderItem: (from, to) {
              if (_isSelectionMode ||
                  _query.isNotEmpty ||
                  _beforeRemoval != null) {
                return;
              }
              final reordered = [...models];
              reordered.insert(to, reordered.removeAt(from));
              _settings.setProviderConfig(
                widget.keyName,
                _cfg.copyWith(models: reordered),
              );
            },
            proxyDecorator: (child, index, animation) => ScaleTransition(
              scale: animation.drive(Tween(begin: .98, end: 1.0)),
              child: child,
            ),
            itemBuilder: (context, i) {
              final id = models[i];
              final leaving = _leaving.contains(id);
              final restoring = _restoring.contains(id);
              final row = Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ReorderableDelayedDragStartListener(
                  index: i,
                  enabled:
                      !_isSelectionMode &&
                      _query.isEmpty &&
                      _beforeRemoval == null,
                  child: Slidable(
                    key: ValueKey('model-$id'),
                    enabled: !_isSelectionMode && !leaving,
                    endActionPane: ActionPane(
                      motion: const StretchMotion(),
                      extentRatio: .41,
                      children: [
                        CustomSlidableAction(
                          padding: EdgeInsets.zero,
                          backgroundColor: Colors.transparent,
                          onPressed: (_) => _removeModels({id}),
                          child: Container(
                            margin: const EdgeInsetsDirectional.only(start: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: _cs.error.withValues(alpha: .08),
                              border: Border.all(
                                color: _cs.error.withValues(alpha: .22),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Lucide.Trash2,
                                    size: 18,
                                    color: _cs.error,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _l.providerDetailPageDeleteModelButton,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: _cs.error,
                                      fontWeight: AppFontWeights.semibold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    child: _ModelCard(
                      config: cfg,
                      modelId: id,
                      pattern: pattern,
                      selecting: _isSelectionMode,
                      selected: _selectedModels.contains(id),
                      onSelectionChanged: (value) {
                        if (_isDetecting) return;
                        setState(() {
                          if (value) {
                            _selectedModels.add(id);
                          } else {
                            _selectedModels.remove(id);
                          }
                        });
                      },
                      result: _detectionResults[id],
                      error: _detectionErrorMessages[id],
                      detecting: _currentDetectingModel == id,
                      pending: _pendingModels.contains(id),
                    ),
                  ),
                ),
              );
              return TweenAnimationBuilder<double>(
                key: ValueKey('reorder-model-$id'),
                tween: Tween(begin: restoring ? 0 : 1, end: leaving ? 0 : 1),
                duration: handoffDuration(context, 260),
                curve: _easeOut,
                builder: (_, t, child) => ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: t,
                    child: IgnorePointer(
                      ignoring: leaving,
                      child: Opacity(opacity: t, child: child),
                    ),
                  ),
                ),
                child: row,
              );
            },
          ),
        if (empty)
          _EmptyModels(
            name: _name,
            top: _top,
            fal: cfg.isFal,
            onFetch: () => _showModelPicker(context),
            onAdd: () =>
                showCreateModelSpecPage(context, providerKey: widget.keyName),
          ),
        if (!empty) ...[
          _BottomFade(
            height: math.max(80.0, restingInset + 86 - keyboard),
            dock: true,
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: inset,
            child: _ModelDock(
              mode: mode,
              search: _search,
              focus: _searchFocus,
              searching: _searching,
              onSearch: _updateSearch,
              onCancel: _cancelSearch,
              onAdd: () =>
                  showCreateModelSpecPage(context, providerKey: widget.keyName),
              onFetch: () => _showModelPicker(context),
              stream: _detectUseStream,
              onStream: _toggleStream,
              selected: _selectedModels.length,
              failed: failed.length,
              onDelete: () => _removeModels({..._selectedModels}),
              onDeleteFailed: () => _removeModels(failed),
              onProtocol:
                  cfg.supportsChatProtocols &&
                      _selectedModels.any(
                        (id) =>
                            ModelSpecResolver.instance.spec(cfg, id).type ==
                            ModelType.chat,
                      )
                  ? () => showBatchProtocols(
                      context,
                      cfg,
                      _selectedModels,
                      onApplied: _exitSelectionMode,
                    )
                  : null,
              onDetect: _startDetection,
              completed: _completed,
              total: _total,
            ),
          ),
        ],
      ],
    );
  }

  Widget _modelHeader(int count) {
    final hideActions = _isSelectionMode || _searching;
    return DefaultTextStyle(
      style: TextStyle(
        fontSize: 13,
        height: 18 / 13,
        color: _muted(context),
        fontWeight: AppFontWeights.semibold,
      ),
      child: Container(
        height: 40,
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: Row(
          children: [
            Expanded(
              child: _query.isNotEmpty
                  ? Text(
                      _l.providerDetailMatches(count),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : Row(
                      children: [
                        ProviderAvatar(
                          providerKey: widget.keyName,
                          displayName: _name,
                          size: 18,
                          iconScale: 12 / 18,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _name,
                            style: TextStyle(color: _cs.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('·'),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .26,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _l.modelCatalogModelCount(count),
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            IgnorePointer(
              ignoring: hideActions,
              child: AnimatedOpacity(
                opacity: hideActions ? 0 : 1,
                duration: handoffDuration(context, 200),
                curve: _easeOut,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: _l.providerDetailPageMultiSelectButton,
                      child: IosCardPress(
                        baseColor: Colors.transparent,
                        onTap: _enterSelectionMode,
                        child: Container(
                          height: 36,
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .35,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              children: [
                                Icon(
                                  Lucide.CheckSquare,
                                  size: 15,
                                  color: _cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _l.providerDetailPageMultiSelectButton,
                                  style: TextStyle(color: _cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IosIconButton(
                      icon: Lucide.Trash2,
                      size: 17,
                      minSize: 36,
                      color: _cs.onSurfaceVariant,
                      semanticLabel:
                          _l.providerDetailPageDeleteAllModelsTooltip,
                      tooltip: _l.providerDetailPageDeleteAllModelsTooltip,
                      onTap: _deleteAllModels,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _enterSelectionMode() {
    setState(() {
      _isSelectionMode = true;
      _selectedModels.clear();
      _detectionResults.clear();
      _detectionErrorMessages.clear();
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _detectionRun++;
      _isDetecting = false;
      _isSelectionMode = false;
      _selectedModels.clear();
      _detectionResults.clear();
      _detectionErrorMessages.clear();
      _pendingModels.clear();
      _currentDetectingModel = null;
    });
  }

  Set<String> _failedDetectedModels(Iterable<String> models) {
    final currentModels = models.toSet();
    return {
      for (final entry in _detectionResults.entries)
        if (!entry.value && currentModels.contains(entry.key)) entry.key,
    };
  }

  Future<void> _clearAssistantSelectionsForModels(
    String providerKey,
    Set<String> modelIds,
    AssistantProvider assistantProvider,
    ChatService chatService,
  ) async {
    if (modelIds.isEmpty) return;
    try {
      for (final assistant in assistantProvider.assistants) {
        if (assistant.chatModelProvider == providerKey &&
            assistant.chatModelId != null &&
            modelIds.contains(assistant.chatModelId)) {
          await assistantProvider.updateAssistant(
            assistant.copyWith(clearChatModel: true),
          );
        }
      }
      // Conversations can pin a model too.
      for (final modelId in modelIds) {
        await chatService.clearConversationModelOverrides(
          providerKey: providerKey,
          modelId: modelId,
        );
      }
    } catch (e, st) {
      FlutterLogger.log(
        '[ProviderDetail] clear assistant model selections failed: $e\n$st',
        tag: 'Provider',
      );
    }
  }

  Future<void> _removeModels(Set<String> ids) async {
    if (ids.isEmpty || _isDetecting || _beforeRemoval != null) return;
    final host = Navigator.of(context).context;
    final settings = _settings;
    final before = _cfg;
    final removed = RemovedProviderModels(before, ids);
    final assistant = context.read<AssistantProvider>();
    final chat = context.read<ChatService>();
    final l10n = _l;
    final selection = _selectedModels.intersection(ids);
    final wasSelecting = _isSelectionMode;
    final results = {
      for (final id in ids)
        if (_detectionResults.containsKey(id)) id: _detectionResults[id]!,
    };
    final errors = {
      for (final id in ids)
        if (_detectionErrorMessages.containsKey(id))
          id: _detectionErrorMessages[id]!,
    };
    final duration = handoffDuration(context, 260);
    setState(() {
      _beforeRemoval = before;
      _leaving = ids;
      _restoring = {};
    });
    // Keep the outgoing rows just long enough to finish their height transition.
    final animation = Future<void>.delayed(duration);
    final int count;
    try {
      count = await settings.deleteModels(before.id, ids);
    } catch (_) {
      if (mounted) {
        setState(() {
          _beforeRemoval = null;
          _leaving = {};
        });
      }
      if (!host.mounted) return;
      showAppSnackBar(
        host,
        message: l10n.modelDetailSheetSaveFailedMessage,
        type: NotificationType.error,
      );
      return;
    }
    await _clearAssistantSelectionsForModels(before.id, ids, assistant, chat);
    await animation;
    if (mounted) {
      setState(() {
        _beforeRemoval = null;
        _leaving = {};
        _selectedModels.removeAll(ids);
        _detectionResults.removeWhere((id, _) => ids.contains(id));
        _detectionErrorMessages.removeWhere((id, _) => ids.contains(id));
        if (_cfg.models.isEmpty) {
          _isSelectionMode = false;
          _search.clear();
          _query = '';
        }
      });
    }
    // Reference cleanup may finish after the user has left this page.
    if (count == 0 || !host.mounted) return;
    showAppSnackBar(
      host,
      message: l10n.providerDetailPageSelectedModelsDeletedSnackbar(count),
      type: NotificationType.success,
      duration: const Duration(seconds: 5),
      actionLabel: l10n.providerDetailPageUndoButton,
      onAction: () async {
        // setProviderConfig notifies before the storage write completes.
        // Start expanding the rows on that first frame.
        if (mounted) _restoring = ids;
        final Set<String> restored;
        try {
          restored = await removed.restore(settings);
        } catch (_) {
          if (!host.mounted) return;
          _restoring = {};
          showAppSnackBar(
            host,
            message: l10n.modelDetailSheetSaveFailedMessage,
            type: NotificationType.error,
          );
          return;
        }
        if (restored.isEmpty) {
          _restoring = {};
          return;
        }
        if (mounted && wasSelecting && !_isDetecting && !_searching) {
          setState(() {
            _isSelectionMode = true;
            _selectedModels.addAll(selection.intersection(restored));
            for (final id in restored) {
              if (results[id] case final result?) {
                _detectionResults[id] = result;
              }
              if (errors[id] case final error?) {
                _detectionErrorMessages[id] = error;
              }
            }
          });
        }
        if (!host.mounted) return;
        showAppSnackBar(
          host,
          message: l10n.providerDetailRestored,
          type: NotificationType.success,
        );
        await Future<void>.delayed(duration);
        if (mounted && identical(_restoring, ids)) _restoring = {};
      },
    );
  }

  Future<void> _startDetection() async {
    if (_selectedModels.isEmpty || _isDetecting || _beforeRemoval != null) {
      return;
    }
    final cfg = _cfg;
    final models = cfg.models.where(_selectedModels.contains).toList();
    final run = ++_detectionRun;
    setState(() {
      _isDetecting = true;
      _completed = 0;
      _total = models.length;
      _detectionResults.clear();
      _detectionErrorMessages.clear();
      _pendingModels
        ..clear()
        ..addAll(models);
    });
    // Keep the existing sequential request pacing.
    for (final id in models) {
      if (!mounted || run != _detectionRun) return;
      setState(() {
        _currentDetectingModel = id;
        _pendingModels.remove(id);
      });
      ProviderTestFailure? failure;
      try {
        await ProviderManager.testConnection(
          cfg,
          id,
          useStream: _detectUseStream,
        );
      } catch (error) {
        if (!mounted) return;
        failure = ProviderTestFailure(error, _l);
      }
      if (!mounted || run != _detectionRun) return;
      setState(() {
        _currentDetectingModel = null;
        _detectionResults[id] = failure == null;
        if (failure != null) _detectionErrorMessages[id] = failure.inlineReason;
        _completed++;
      });
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (mounted && run == _detectionRun) setState(() => _isDetecting = false);
  }

  Future<void> _deleteAllModels() async {
    final settings = context.read<SettingsProvider>();
    final cfg = settings.getProviderConfig(
      widget.keyName,
      defaultName: widget.displayName,
    );
    if (cfg.models.isEmpty) return;
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.overlaySurface,
        title: Text(l10n.providerDetailPageConfirmDeleteTitle),
        content: Text(l10n.providerDetailPageDeleteAllModelsWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.providerDetailPageCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.providerDetailPageDeleteButton,
              style: TextStyle(color: cs.error),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!mounted) return;
    final assistantProvider = context.read<AssistantProvider>();
    final chatService = context.read<ChatService>();
    final modelsToDelete = Set<String>.from(cfg.models);
    await settings.deleteModels(widget.keyName, modelsToDelete);
    await _clearAssistantSelectionsForModels(
      cfg.id,
      modelsToDelete,
      assistantProvider,
      chatService,
    );
    if (!mounted) return;
    setState(() {
      _selectedModels.clear();
      _detectionResults.clear();
      _detectionErrorMessages.clear();
      _pendingModels.clear();
      _currentDetectingModel = null;
      _isSelectionMode = false;
    });
  }

  Future<void> _showModelPicker(BuildContext context) async {
    final cfg = context.read<SettingsProvider>().getProviderConfig(
      widget.keyName,
      defaultName: widget.displayName,
    );
    if (cfg.isFal) {
      await showFalModelPicker(context, cfg, desktop: false);
      return;
    }
    await showModelFetchSheet(
      context,
      providerKey: widget.keyName,
      providerDisplayName: widget.displayName,
    );
  }
}

Future<String?> showModelPickerForTest(
  BuildContext context,
  String providerKey,
  String providerDisplayName, {
  String? initialModelId,
}) async {
  final sel = await showModelSelector(
    context,
    limitProviderKey: providerKey,
    initialProviderKey: initialModelId == null ? null : providerKey,
    initialModelId: initialModelId,
  );
  return sel?.modelId;
}
