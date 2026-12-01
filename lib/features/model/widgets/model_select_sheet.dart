import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../../../core/models/media_creation.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/services/media/media_models.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/model_provider.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../desktop/model_spec_edit_dialog.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../pages/model_spec_edit_page.dart';
import '../../provider/pages/provider_detail_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../home/widgets/model_icon.dart';
import '../../../utils/provider_grouping_logic.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/model_tag_wrap.dart';
import '../../../desktop/desktop_settings_page.dart'
    show openDesktopProviderSettings;
import '../../home/controllers/home_page_controller.dart';
import '../../home/utils/model_display_helper.dart';
import '../../provider/widgets/provider_avatar.dart';
import '../../provider/widgets/provider_balance_badge.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

class ModelSelection {
  final String providerKey;
  final String modelId;
  const ModelSelection(this.providerKey, this.modelId);

  /// "Clear the override and follow the tier above" — the assistant's model,
  /// then the global default.
  ///
  /// A real model always has a non-empty provider key and id, so empty strings
  /// are a safe sentinel. Only a picker opened with `allowInherit: true` can
  /// return this.
  const ModelSelection.inherit() : providerKey = '', modelId = '';

  bool get isInherit => providerKey.isEmpty || modelId.isEmpty;
}

// Prevent re-entrant model selector dialogs
bool _modelSelectorOpen = false;

// Data class for compute function
class _ModelProcessingData {
  final Map<String, ProviderConfig> providerConfigs;
  final Set<String> pinnedModels;
  final String currentModelKey;
  final List<String> providersOrder;
  final String? limitProviderKey;
  final CreationModelSlot? creationSlot;

  _ModelProcessingData({
    required this.providerConfigs,
    required this.pinnedModels,
    required this.currentModelKey,
    required this.providersOrder,
    this.limitProviderKey,
    this.creationSlot,
  });
}

_ModelItem? _favoriteModel(
  _ProviderGroup group,
  String modelId,
  ProviderConfig provider,
  CreationModelSlot? creationSlot,
) {
  final inGroup = group.items.where((item) => item.id == modelId).firstOrNull;
  if (inGroup != null || creationSlot != null) return inGroup;
  final spec = ModelSpecResolver.instance.spec(provider, modelId);
  if (spec.type.isMedia || spec.type == ModelType.other) return null;
  return _ModelItem(
    providerKey: provider.id,
    providerName: group.name,
    id: modelId,
    info: spec,
    pinned: true,
    selected: false,
  );
}

class _ModelProcessingResult {
  final Map<String, _ProviderGroup> groups;
  final List<String> orderedKeys;

  _ModelProcessingResult({required this.groups, required this.orderedKeys});
}

List<String> _buildDisplayProvidersOrder(
  SettingsProvider settings,
  Iterable<String> providerKeys,
) {
  final knownKeys = providerKeys.where((e) => e.trim().isNotEmpty);
  final providerGroupMap = <String, String>{};
  for (final key in knownKeys) {
    final groupId = settings.groupIdForProvider(key);
    if (groupId != null) providerGroupMap[key] = groupId;
  }
  return buildProviderKeysInGroupedDisplayOrder(
    providersOrder: settings.providersOrder,
    groups: settings.providerGroups,
    ungroupedIndex: settings.providerUngroupedDisplayIndex,
    providerGroupMap: providerGroupMap,
    knownProviderKeys: providerKeys,
  );
}

_ModelProcessingResult _processModelsInBackground(_ModelProcessingData data) {
  final providers = data.limitProviderKey == null
      ? data.providerConfigs
      : {
          if (data.providerConfigs.containsKey(data.limitProviderKey))
            data.limitProviderKey!:
                data.providerConfigs[data.limitProviderKey]!,
        };

  final Map<String, _ProviderGroup> groups = {};

  providers.forEach((key, cfg) {
    if (!cfg.enabled) return;
    if (cfg.enabledModels.isEmpty) return;

    final name = cfg.name;
    final list = <_ModelItem>[];
    for (final mid in cfg.enabledModels) {
      final spec = ModelSpecResolver.instance.spec(cfg, mid);
      final slot = data.creationSlot;
      if (slot == null) {
        if (spec.type.isMedia || spec.type == ModelType.other) continue;
      } else if (slot.mode case final mode?) {
        if (resolveMediaModel(cfg, mid, mode, resolvedSpec: spec) == null) {
          continue;
        }
      } else if (spec.type != ModelType.chat ||
          cfg.isOAuth && cfg.oauthCredentials?.requiresLogin != false) {
        continue;
      }
      list.add(
        _ModelItem(
          providerKey: key,
          providerName: name.isNotEmpty ? name : key,
          id: mid,
          info: spec,
          pinned: data.pinnedModels.contains('$key::$mid'),
          selected: data.currentModelKey == '$key::$mid',
        ),
      );
    }
    if (list.isEmpty) return;
    groups[key] = _ProviderGroup(
      name: name.isNotEmpty ? name : key,
      items: list,
    );
  });

  // Provider sections ordered by ProvidersPage order
  final orderedKeys = <String>[];
  for (final k in data.providersOrder) {
    if (groups.containsKey(k)) orderedKeys.add(k);
  }
  for (final k in groups.keys) {
    if (!orderedKeys.contains(k)) orderedKeys.add(k);
  }

  return _ModelProcessingResult(groups: groups, orderedKeys: orderedKeys);
}

/// Opens the model picker and returns the chosen model.
///
/// With [allowInherit] the sheet shows a "follow the tier above" BUTTON at the
/// top, labelled [inheritLabel]; pressing it returns [ModelSelection.inherit].
/// It carries no selected state — [initialProviderKey] and [initialModelId]
/// should name the model actually in effect, so the checkmark answers "which
/// model is this using?" whether or not an override is set.
Future<ModelSelection?> showModelSelector(
  BuildContext context, {
  String? limitProviderKey,
  CreationModelSlot? creationSlot,
  String? initialProviderKey,
  String? initialModelId,
  bool allowInherit = false,
  String? inheritLabel,
}) async {
  if (_modelSelectorOpen) return null;
  _modelSelectorOpen = true;
  try {
    // Desktop platforms use a custom dialog, mobile keeps the bottom sheet UX.
    final platform = defaultTargetPlatform;
    if (platform == TargetPlatform.macOS ||
        platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux) {
      return await _showDesktopModelSelector(
        context,
        limitProviderKey: limitProviderKey,
        creationSlot: creationSlot,
        initialProviderKey: initialProviderKey,
        initialModelId: initialModelId,
        allowInherit: allowInherit,
        inheritLabel: inheritLabel,
      );
    }
    return await showModalBottomSheet<ModelSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ModelSelectSheet(
        limitProviderKey: limitProviderKey,
        creationSlot: creationSlot,
        initialProviderKey: initialProviderKey,
        initialModelId: initialModelId,
        allowInherit: allowInherit,
        inheritLabel: inheritLabel,
      ),
    );
  } finally {
    _modelSelectorOpen = false;
  }
}

/// Opens a configured background model, or the model the current chat actually
/// uses when that background task is set to follow the chat.
Future<ModelSelection?> showModelSelectorWithCurrentChatFallback(
  BuildContext context, {
  String? initialProviderKey,
  String? initialModelId,
}) {
  if (initialProviderKey != null && initialModelId != null) {
    return showModelSelector(
      context,
      initialProviderKey: initialProviderKey,
      initialModelId: initialModelId,
    );
  }

  final settings = context.read<SettingsProvider>();
  final chats = context.read<ChatService>();
  final conversationId = chats.currentConversationId;
  final conversation = conversationId == null
      ? null
      : chats.getConversation(conversationId);
  final assistants = context.read<AssistantProvider>();
  final assistantId = conversation?.assistantId;
  final assistant = assistants.resolveConversationAssistant(assistantId);
  final current = resolveChatModel(
    settings,
    conversation: conversation,
    assistant: assistant,
  );
  return showModelSelector(
    context,
    initialProviderKey: current.providerKey,
    initialModelId: current.modelId,
  );
}

/// Opens the model picker from the chat UI and pins the choice to the current
/// conversation.
///
/// The chat page deliberately writes conversation scope only: picking a model
/// here used to rewrite the assistant's default, which changed every other
/// conversation under that assistant. The assistant's default is edited in
/// assistant settings and the app-wide default in the default-model page; both
/// call [showModelSelector] directly.
///
/// When the conversation is pinned to a model, the sheet also shows a "follow
/// assistant" button that clears the pin so the conversation resolves through
/// assistant -> global default again. It is an action, never an option: the
/// checkmark always stays on the model actually in use, so opening the sheet
/// answers "what am I talking to right now?" before anything else.
///
/// With [SettingsProvider.perChatModelEnabled] off the pick lands on the
/// current assistant instead, so every chat under it follows the last model
/// chosen. There is no pin to undo then, so the "follow assistant" action is
/// hidden.
Future<void> showModelSelectSheet(
  BuildContext context, {
  required HomePageController controller,
}) async {
  final settings = context.read<SettingsProvider>();
  final assistantProvider = context.read<AssistantProvider>();
  final perChat = settings.perChatModelEnabled;
  final conversation = controller.currentConversation;
  final assistant = assistantProvider.resolveConversationAssistant(
    conversation?.assistantId,
  );
  final resolved = resolveChatModel(
    settings,
    conversation: conversation,
    assistant: assistant,
  );

  final sel = await showModelSelector(
    context,
    // The model this chat actually sends with, whichever layer it came from.
    initialProviderKey: resolved.providerKey,
    initialModelId: resolved.modelId,
    // Nothing to undo when the conversation is already following.
    allowInherit:
        perChat &&
        conversation?.chatModelProvider != null &&
        conversation?.chatModelId != null,
  );
  if (sel == null) return;

  if (!perChat) {
    if (assistant == null) return;
    await assistantProvider.updateAssistant(
      assistant.copyWith(
        chatModelProvider: sel.providerKey,
        chatModelId: sel.modelId,
      ),
    );
    return;
  }

  await controller.setConversationModel(
    providerKey: sel.isInherit ? null : sel.providerKey,
    modelId: sel.isInherit ? null : sel.modelId,
  );
}

class _ModelSelectSheet extends StatefulWidget {
  const _ModelSelectSheet({
    this.limitProviderKey,
    this.creationSlot,
    this.initialProviderKey,
    this.initialModelId,
    this.allowInherit = false,
    this.inheritLabel,
  });
  final String? limitProviderKey;
  final CreationModelSlot? creationSlot;
  final String? initialProviderKey;
  final String? initialModelId;
  final bool allowInherit;
  final String? inheritLabel;
  @override
  State<_ModelSelectSheet> createState() => _ModelSelectSheetState();
}

class _ModelSelectSheetState extends State<_ModelSelectSheet> {
  final TextEditingController _search = TextEditingController();
  final DraggableScrollableController _sheetCtrl =
      DraggableScrollableController();
  final ScrollController _providerTabsController = ScrollController();
  final GlobalKey _providerTabsViewportKey = GlobalKey(
    debugLabel: 'model-selector-provider-tabs-viewport',
  );
  final Map<String, GlobalKey> _providerTabKeys = <String, GlobalKey>{};
  static const double _initialSize = 0.8;
  static const double _maxSize = 0.94;
  static const double _stickyProviderHeaderHeight = 30;
  static const double _estimatedHeaderExtent = 39;
  static const double _estimatedModelExtent = 79;
  static const double _listBottomPadding = 12;
  static const _modelRowPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 6,
  );
  // static const double _currentSelectionScrollMargin = 10;
  String _lastQuery = '';
  String? _activeProviderKey;
  int _stickySwitchDirection = 1;
  bool _activeProviderUpdateScheduled = false;
  double _listViewportHeight = 0;
  // ScrollablePositionedList controllers
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();

  // Flattened rows + index maps for precise jumps
  final List<_ListRow> _rows = <_ListRow>[];
  final Map<String, int> _headerIndexMap =
      <String, int>{}; // providerKey or '__fav__' -> index
  final Map<String, int> _modelIndexMap =
      <String, int>{}; // 'pk::modelId' in provider sections -> index
  final Map<String, int> _favModelIndexMap =
      <String, int>{}; // 'pk::modelId' in favorites -> index

  // Async loading state
  bool _isLoading = true;
  Map<String, _ProviderGroup> _groups = {};
  List<String> _orderedKeys = [];
  bool _autoScrolled = false; // ensure we only auto-scroll once per open

  Map<String, ProviderConfig> _providerConfigsForPicker(
    SettingsProvider settings,
  ) {
    final keys = <String>{
      ...settings.providersOrder.where((e) => e.trim().isNotEmpty),
      ...settings.providerConfigs.keys.where((e) => e.trim().isNotEmpty),
    };
    if (widget.limitProviderKey != null &&
        widget.limitProviderKey!.trim().isNotEmpty) {
      keys.add(widget.limitProviderKey!);
    }
    return {
      for (final key in keys)
        key: settings.getProviderConfig(key, defaultName: key),
    };
  }

  String _currentModelKey(
    SettingsProvider settings,
    AssistantProvider assistantProvider,
  ) {
    final hasInitial =
        widget.initialProviderKey != null && widget.initialModelId != null;
    if (!hasInitial && widget.creationSlot != null) return '';
    final provider = hasInitial
        ? widget.initialProviderKey
        : assistantProvider.currentAssistant?.chatModelProvider ??
              settings.currentModelProvider;
    final modelId = hasInitial
        ? widget.initialModelId
        : assistantProvider.currentAssistant?.chatModelId ??
              settings.currentModelId;
    return (provider != null && modelId != null) ? '$provider::$modelId' : '';
  }

  @override
  void initState() {
    super.initState();
    _itemPositionsListener.itemPositions.addListener(
      _scheduleActiveProviderUpdate,
    );
    // Delay loading to allow the sheet to open first
    Future.delayed(const Duration(milliseconds: 50), () {
      if (mounted) {
        _loadModelsAsync();
      }
    });
  }

  Future<void> _loadModelsAsync() async {
    try {
      final settings = context.read<SettingsProvider>();
      final assistantProvider = context.read<AssistantProvider>();
      final providerConfigs = _providerConfigsForPicker(settings);

      final currentKey = _currentModelKey(settings, assistantProvider);

      final processingData = _ModelProcessingData(
        providerConfigs: providerConfigs,
        pinnedModels: settings.pinnedModels,
        currentModelKey: currentKey,
        providersOrder: _buildDisplayProvidersOrder(
          settings,
          providerConfigs.keys,
        ),
        limitProviderKey: widget.limitProviderKey,
        creationSlot: widget.creationSlot,
      );

      final result = _processModelsInBackground(processingData);

      if (mounted) {
        setState(() {
          _groups = result.groups;
          _orderedKeys = result.orderedKeys;
          _isLoading = false;
          _activeProviderKey = null;
        });
        _scheduleAutoScrollToCurrent();
      }
    } catch (e) {
      // If compute fails (e.g., on web), fall back to synchronous processing
      if (mounted) {
        _loadModelsSynchronously();
      }
    }
  }

  Future<void> _expandSheetIfNeeded(
    double target, {
    Duration duration = const Duration(milliseconds: 300),
  }) async {
    // Safely attempt to read size and animate; ignore if controller not yet attached
    try {
      final current = _sheetCtrl.size;
      if (current < target) {
        await _sheetCtrl.animateTo(
          target,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
        // allow a brief settle time after expansion
        await Future.delayed(const Duration(milliseconds: 100));
      }
    } catch (_) {}
  }

  void _loadModelsSynchronously() {
    final settings = context.read<SettingsProvider>();
    final assistantProvider = context.read<AssistantProvider>();
    final providerConfigs = _providerConfigsForPicker(settings);

    final currentKey = _currentModelKey(settings, assistantProvider);

    final processingData = _ModelProcessingData(
      providerConfigs: providerConfigs,
      pinnedModels: settings.pinnedModels,
      currentModelKey: currentKey,
      providersOrder: _buildDisplayProvidersOrder(
        settings,
        providerConfigs.keys,
      ),
      limitProviderKey: widget.limitProviderKey,
      creationSlot: widget.creationSlot,
    );

    final result = _processModelsInBackground(processingData);

    setState(() {
      _groups = result.groups;
      _orderedKeys = result.orderedKeys;
      _isLoading = false;
      _activeProviderKey = null;
    });
    _scheduleAutoScrollToCurrent();
  }

  void _scheduleAutoScrollToCurrent() {
    if (_autoScrolled) return;
    // Wait until the content has been laid out and offsets computed in _buildContent
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _autoScrolled) return;
      await _jumpToCurrentSelection();
    });
  }

  Future<void> _jumpToCurrentSelection() async {
    if (!mounted || _rows.isEmpty) return;
    // If user has entered a search query, decouple from previous selection
    // and jump to the first matching provider group instead.
    final currentQuery = _search.text.trim();
    if (currentQuery.isNotEmpty) {
      await _scrollToFirstSearchGroup(initial: true);
      return;
    }

    // Optionally expand a bit for better context
    await _expandSheetIfNeeded(
      _initialSize.clamp(0.0, _maxSize),
      duration: const Duration(milliseconds: 200),
    );

    // Ensure the list is attached before attempting to scroll
    if (!_itemScrollController.isAttached) {
      // Try again shortly after the list attaches
      Future.delayed(const Duration(milliseconds: 60), () {
        if (mounted && !_autoScrolled) {
          _jumpToCurrentSelection();
        }
      });
      return;
    }

    final targetIndex = _currentSelectionTargetIndex();

    if (targetIndex != null) {
      try {
        await _scrollCurrentSelectionIntoView(targetIndex);
        _autoScrolled = true;
      } catch (_) {
        // If scroll fails for any reason, try again once.
        Future.delayed(const Duration(milliseconds: 80), () async {
          if (!mounted || _autoScrolled) return;
          try {
            await _scrollCurrentSelectionIntoView(targetIndex);
            _autoScrolled = true;
          } catch (_) {}
        });
      }
    }
  }

  Future<void> _scrollCurrentSelectionIntoView(int targetIndex) async {
    if (_isModelCardFullyVisible(targetIndex)) return;
    await _itemScrollController.scrollTo(
      index: targetIndex,
      alignment: _currentSelectionScrollAlignment(targetIndex),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
    // Wrapped names can make the target taller than the initial estimate.
    // Wait for the list to publish its measured bounds before correcting it.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        !_itemScrollController.isAttached ||
        _listViewportHeight <= 0 ||
        _currentSelectionTargetIndex() != targetIndex) {
      return;
    }
    for (final position in _itemPositionsListener.itemPositions.value) {
      if (position.index != targetIndex) continue;
      if (position.itemTrailingEdge <= 1) return;
      final extent = position.itemTrailingEdge - position.itemLeadingEdge;
      final alignment = (1 - extent - _listBottomPadding / _listViewportHeight)
          .clamp(_currentSelectionTopAlignment, 1.0);
      await _itemScrollController.scrollTo(
        index: targetIndex,
        alignment: alignment,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
      return;
    }
  }

  bool _isModelCardFullyVisible(int index) {
    if (_rows.elementAtOrNull(index) is! _ModelRow ||
        _listViewportHeight <= 0) {
      return false;
    }
    final position = _itemPositionsListener.itemPositions.value
        .where((item) => item.index == index)
        .firstOrNull;
    if (position == null) return false;

    final hasStickyHeader =
        widget.limitProviderKey == null &&
        _activeProviderKeyFromVisibleRows() != null;
    final visibleTop = hasStickyHeader ? _stickyProviderHeaderHeight : 0.0;
    // ItemPositionsListener rounds row edges to logical pixels and includes
    // the padding around the card.
    final top =
        (position.itemLeadingEdge * _listViewportHeight).round() +
        _modelRowPadding.top;
    final bottom =
        (position.itemTrailingEdge * _listViewportHeight).round() -
        _modelRowPadding.bottom;
    return top >= visibleTop && bottom <= _listViewportHeight.round();
  }

  int? _currentSelectionTargetIndex() {
    if (_search.text.trim().isNotEmpty) return null;

    final settings = context.read<SettingsProvider>();

    final currentKey = _currentModelKey(
      settings,
      context.read<AssistantProvider>(),
    );
    if (currentKey.isEmpty) return null;

    if (widget.limitProviderKey == null &&
        settings.pinnedModels.contains(currentKey)) {
      final favIndex = _favModelIndexMap[currentKey];
      if (favIndex != null) return favIndex;
    }

    final separator = currentKey.indexOf('::');
    final pk = separator == -1
        ? currentKey
        : currentKey.substring(0, separator);
    return _modelIndexMap[currentKey] ?? _headerIndexMap[pk];
  }

  bool _isSectionReached(int headerIndex) {
    if (_rows.isEmpty || _listViewportHeight <= 0) return false;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return false;

    ItemPosition? first;
    ItemPosition? last;
    ItemPosition? target;
    final lastIndex = _rows.length - 1;
    for (final position in positions) {
      if (position.index == 0) first = position;
      if (position.index == lastIndex) last = position;
      if (position.index == headerIndex) target = position;
    }

    final viewportBottom = _listViewportHeight.round();
    final firstTop = first == null
        ? -1
        : (first.itemLeadingEdge * _listViewportHeight).round();
    final lastBottom = last == null
        ? viewportBottom + 1
        : (last.itemTrailingEdge * _listViewportHeight).round();
    final atTop = firstTop >= 0;
    final atBottom = lastBottom <= viewportBottom;

    // The entire list fits inside the viewport, so there is nowhere to scroll.
    if (atTop && atBottom) return true;

    if (target == null) return false;
    final targetTop = (target.itemLeadingEdge * _listViewportHeight).round();

    // Target header is already aligned at the top of the viewport.
    if (targetTop >= 0 && targetTop <= 1) return true;

    // The list is already at the bottom and the target header is visible.
    return atBottom && targetTop >= 0;
  }

  double _currentSelectionScrollAlignment(int targetIndex) {
    return _clampedScrollAlignment(
      targetIndex,
      topAlignment: _currentSelectionTopAlignment,
      maxTailAlignment: 0.72,
    );
  }

  double _clampedScrollAlignment(
    int targetIndex, {
    double topAlignment = 0,
    double maxTailAlignment = 1.0,
  }) {
    if (_listViewportHeight <= 0) return 0;
    if (_rows.length <= 1) return topAlignment;

    final remainingExtent = _estimatedRemainingExtentFrom(targetIndex);
    final topAlignedRequiredExtent = _listViewportHeight * (1 - topAlignment);
    if (remainingExtent >= topAlignedRequiredExtent) return topAlignment;

    final tailAlignment = 1.0 - (remainingExtent / _listViewportHeight);
    return tailAlignment.clamp(topAlignment, maxTailAlignment);
  }

  double get _currentSelectionTopAlignment =>
      widget.limitProviderKey == null && _listViewportHeight > 0
      ? (_stickyProviderHeaderHeight / _listViewportHeight).clamp(0.0, 0.3)
      : 0.0;

  double _estimatedRemainingExtentFrom(int targetIndex) {
    var extent = _listBottomPadding;
    for (var i = targetIndex; i < _rows.length; i++) {
      final row = _rows[i];
      extent += row is _HeaderRow
          ? _estimatedHeaderExtent
          : _estimatedModelExtent;
    }
    return extent;
  }

  // Scroll to the first matching provider group when searching.
  Future<void> _scrollToFirstSearchGroup({bool initial = false}) async {
    // Expand a bit for better context
    await _expandSheetIfNeeded(
      _initialSize.clamp(0.0, _maxSize),
      duration: const Duration(milliseconds: 200),
    );

    if (!_itemScrollController.isAttached) {
      Future.delayed(const Duration(milliseconds: 60), () {
        if (mounted) {
          _scrollToFirstSearchGroup(initial: initial);
        }
      });
      return;
    }

    int? targetIndex;
    // Prefer favorites section when it exists in current filtered rows
    targetIndex = _headerIndexMap['__fav__'];
    // Otherwise, use the first provider section (per ordered keys) that exists in current rows
    if (targetIndex == null) {
      for (final pk in _orderedKeys) {
        final idx = _headerIndexMap[pk];
        if (idx != null) {
          targetIndex = idx;
          break;
        }
      }
    }

    if (targetIndex == null) return;
    if (_isSectionReached(targetIndex)) {
      if (initial) _autoScrolled = true;
      return;
    }

    try {
      await _itemScrollController.scrollTo(
        index: targetIndex,
        alignment: _clampedScrollAlignment(targetIndex),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
      if (initial) _autoScrolled = true;
    } catch (_) {}
  }

  @override
  void dispose() {
    _itemPositionsListener.itemPositions.removeListener(
      _scheduleActiveProviderUpdate,
    );
    _search.dispose();
    _sheetCtrl.dispose();
    _providerTabsController.dispose();
    super.dispose();
  }

  // Match model name/id only (avoid provider key causing false positives)
  bool _matchesSearch(String query, _ModelItem item, String providerName) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return item.id.toLowerCase().contains(q) ||
        item.info.displayName.toLowerCase().contains(q);
  }

  // Check if a provider should be shown based on search query (match display name only)
  bool _providerMatchesSearch(String query, String providerName) {
    if (query.isEmpty) return true;
    final lowerQuery = query.toLowerCase();
    final lowerProviderName = providerName.toLowerCase();
    return lowerProviderName.contains(lowerQuery);
  }

  GlobalKey _providerTabKeyFor(String providerKey) {
    return _providerTabKeys.putIfAbsent(
      providerKey,
      () => GlobalKey(debugLabel: 'model-selector-provider-tab-$providerKey'),
    );
  }

  String? _providerKeyForRow(int index) {
    if (index < 0 || index >= _rows.length) return null;
    final row = _rows[index];
    if (row is _HeaderRow) return row.providerKey;
    if (row is _ModelRow && !row.showProviderLabel) return row.item.providerKey;
    return null;
  }

  String? _activeProviderKeyFromVisibleRows() {
    final positions =
        _itemPositionsListener.itemPositions.value
            .where((p) => p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1)
            .toList()
          ..sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
    if (positions.isEmpty || _rows.isEmpty) return null;

    final topIndex = positions.first.index;
    final directKey = _providerKeyForRow(topIndex);
    if (directKey != null) return directKey;

    for (var i = topIndex - 1; i >= 0; i--) {
      final key = _providerKeyForRow(i);
      if (key != null) return key;
    }
    return null;
  }

  void _scheduleActiveProviderUpdate() {
    if (!mounted || _activeProviderUpdateScheduled) return;
    _activeProviderUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activeProviderUpdateScheduled = false;
      if (mounted) _syncActiveProviderFromVisibleRows();
    });
  }

  void _syncActiveProviderFromVisibleRows() {
    if (widget.limitProviderKey != null || _rows.isEmpty) return;
    final nextKey = _activeProviderKeyFromVisibleRows();
    if (nextKey == _activeProviderKey) return;
    final previousKey = _activeProviderKey;
    final previousIndex = previousKey == null
        ? -1
        : _orderedKeys.indexOf(previousKey);
    final nextIndex = nextKey == null ? -1 : _orderedKeys.indexOf(nextKey);
    setState(() {
      if (previousIndex != -1 && nextIndex != -1) {
        _stickySwitchDirection = nextIndex >= previousIndex ? 1 : -1;
      }
      _activeProviderKey = nextKey;
    });
    if (nextKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollProviderTabIntoView(nextKey);
      });
    }
  }

  void _scrollProviderTabIntoView(String providerKey) {
    final tabContext = _providerTabKeys[providerKey]?.currentContext;
    final viewportContext = _providerTabsViewportKey.currentContext;
    if (!mounted ||
        tabContext == null ||
        viewportContext == null ||
        !_providerTabsController.hasClients) {
      return;
    }

    final tabBox = tabContext.findRenderObject();
    final viewportBox = viewportContext.findRenderObject();
    if (tabBox is! RenderBox || viewportBox is! RenderBox) return;

    final tabLeft = tabBox.localToGlobal(Offset.zero).dx;
    final tabRight = tabLeft + tabBox.size.width;
    final viewportLeft = viewportBox.localToGlobal(Offset.zero).dx;
    final viewportRight = viewportLeft + viewportBox.size.width;

    var targetOffset = _providerTabsController.offset;
    if (tabLeft < viewportLeft) {
      targetOffset += tabLeft - viewportLeft;
    } else if (tabRight > viewportRight) {
      targetOffset += tabRight - viewportRight;
    } else {
      return;
    }

    targetOffset = targetOffset.clamp(
      _providerTabsController.position.minScrollExtent,
      _providerTabsController.position.maxScrollExtent,
    );
    unawaited(
      _providerTabsController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: LayoutBuilder(builder: _buildSheet),
      ),
    );
  }

  Widget _buildSheet(BuildContext context, BoxConstraints viewport) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    // Keep room for search, the provider tabs and a result when the keyboard
    // shortens the viewport. A compact sheet can be dismissed by its route.
    final available = viewport.maxHeight;
    final labelHeight = MediaQuery.textScalerOf(context).scale(16);
    final minContentHeight = 168 + 2 * labelHeight;
    final minSize = available > 0
        ? (minContentHeight / available).clamp(0.4, _maxSize)
        : _maxSize;
    final compact = minSize >= _initialSize;
    final minHeight = (compact ? _maxSize : minSize) * available;
    final gripHeight = minHeight.clamp(0.0, 32.0);
    return DraggableScrollableSheet(
      controller: _sheetCtrl,
      expand: false,
      initialChildSize: compact ? _maxSize : _initialSize,
      maxChildSize: _maxSize,
      minChildSize: compact ? _maxSize : minSize,
      shouldCloseOnMinExtent: !compact,
      builder: (c, controller) {
        return Column(
          children: [
            // Fixed header section with rounded corners
            Container(
              key: const ValueKey('model-selector-header'),
              decoration: BoxDecoration(
                color: context.overlaySurface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              constraints: BoxConstraints(maxHeight: minHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The indexed model list owns its scroll position. Give
                  // the sheet controller its own drag surface in the header.
                  IgnorePointer(
                    ignoring: compact,
                    child: SingleChildScrollView(
                      controller: controller,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: ClampingScrollPhysics(),
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: gripHeight,
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: cs.onSurface.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        controller: _search,
                        enabled: !_isLoading,
                        onChanged: (_) {
                          final q = _search.text.trim();
                          final enteringSearch =
                              _lastQuery.isEmpty && q.isNotEmpty;
                          setState(() {});
                          if (enteringSearch) {
                            WidgetsBinding.instance.addPostFrameCallback((
                              _,
                            ) async {
                              if (!mounted) return;
                              await _scrollToFirstSearchGroup();
                            });
                          }
                          _lastQuery = q;
                        },
                        // Ensure high-contrast input text in both themes
                        style: TextStyle(color: cs.onSurface),
                        cursorColor: cs.primary,
                        decoration: InputDecoration(
                          hintText: l10n.modelSelectSheetSearchHint,
                          prefixIcon: Icon(
                            Lucide.Search,
                            size: 18,
                            color: cs.onSurface.withValues(
                              alpha: _isLoading ? 0.35 : 0.6,
                            ),
                          ),
                          // Use IconButton for reliable alignment at the far right
                          suffixIcon:
                              (widget.limitProviderKey == null &&
                                  context
                                      .watch<SettingsProvider>()
                                      .pinnedModels
                                      .isNotEmpty)
                              ? ExcludeSemantics(
                                  child: IconButton(
                                    icon: Icon(
                                      Lucide.Bookmark,
                                      size: 18,
                                      color: cs.onSurface.withValues(
                                        alpha: _isLoading ? 0.35 : 0.7,
                                      ),
                                    ),
                                    onPressed: _isLoading
                                        ? null
                                        : _jumpToFavorites,
                                    splashColor: Colors.transparent,
                                    highlightColor: Colors.transparent,
                                    hoverColor: Colors.transparent,
                                    tooltip:
                                        l10n.modelSelectSheetFavoritesSection,
                                  ),
                                )
                              : null,
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          filled: true,
                          fillColor: context.appColors.surfaceFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: cs.outlineVariant.withValues(alpha: 0.4),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: cs.outlineVariant.withValues(alpha: 0.4),
                            ),
                          ),
                          disabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: cs.outlineVariant.withValues(alpha: 0.25),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: cs.primary.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Scrollable content
            Expanded(
              child: Container(
                key: const ValueKey('model-selector-list'),
                // Ensure background color continuity
                color: context.overlaySurface,
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _buildContent(context),
              ),
            ),
            if (minHeight >= minContentHeight - 32)
              Container(
                key: const ValueKey('model-selector-bottom-tabs'),
                // Ensure background color continuity
                color: context.overlaySurface,
                child: _buildBottomTabs(context),
              ),
          ],
        );
      },
    );
  }

  Widget _buildContent(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final query = _search.text.trim();
    // Build flattened rows and index maps for precise positioning
    _rows.clear();
    _headerIndexMap.clear();
    _modelIndexMap.clear();
    _favModelIndexMap.clear();

    final Set<String> favMatchedKeys = <String>{};

    // Offered above everything else, and only when not searching: it is an
    // action, not a search result.
    if (widget.allowInherit && query.isEmpty) {
      _rows.add(
        _InheritRow(
          widget.inheritLabel ?? l10n.modelSelectSheetFollowAssistant,
        ),
      );
    }

    if (widget.limitProviderKey == null) {
      final settings = context.watch<SettingsProvider>();
      final pinned = settings.pinnedModels;
      if (pinned.isNotEmpty) {
        final favs = <_ModelItem>[];
        for (final k in pinned) {
          final parts = k.split('::');
          if (parts.length < 2) continue;
          final pk = parts[0];
          final mid = parts.sublist(1).join('::');
          if (settings.getProviderConfig(pk).disabledModels.contains(mid)) {
            continue;
          }
          final g = _groups[pk];
          if (g == null) continue;
          final found = _favoriteModel(
            g,
            mid,
            settings.getProviderConfig(pk),
            widget.creationSlot,
          );
          if (found != null &&
              _matchesSearch(query, found, found.providerName)) {
            favs.add(found.copyWith(pinned: true));
            favMatchedKeys.add('$pk::$mid');
          }
        }
        if (favs.isNotEmpty) {
          _headerIndexMap['__fav__'] = _rows.length;
          _rows.add(
            _HeaderRow(
              l10n.modelSelectSheetFavoritesSection,
              isFavorites: true,
            ),
          );
          for (final m in favs) {
            _favModelIndexMap['${m.providerKey}::${m.id}'] = _rows.length;
            _rows.add(_ModelRow(m, showProviderLabel: true));
          }
        }
      }
    }

    for (final pk in _orderedKeys) {
      final g = _groups[pk]!;
      List<_ModelItem> items;
      if (query.isEmpty) {
        items = g.items;
      } else {
        final providerMatches = _providerMatchesSearch(query, g.name);
        items = providerMatches
            ? g.items
            : g.items.where((e) => _matchesSearch(query, e, g.name)).toList();
        if (favMatchedKeys.isNotEmpty) {
          items = items
              .where(
                (e) => !favMatchedKeys.contains('${e.providerKey}::${e.id}'),
              )
              .toList();
        }
      }
      if (items.isEmpty) continue;
      _headerIndexMap[pk] = _rows.length;
      _rows.add(_HeaderRow(g.name, providerKey: pk));
      for (final m in items) {
        _modelIndexMap['${m.providerKey}::${m.id}'] = _rows.length;
        _rows.add(_ModelRow(m));
      }
    }

    if (_rows.isEmpty) return const SizedBox.shrink();

    _scheduleActiveProviderUpdate();

    return LayoutBuilder(
      builder: (context, constraints) {
        _listViewportHeight = constraints.maxHeight;
        return Stack(
          children: [
            ScrollablePositionedList.builder(
              itemCount: _rows.length,
              itemScrollController: _itemScrollController,
              itemPositionsListener: _itemPositionsListener,
              padding: const EdgeInsets.only(bottom: 12),
              itemBuilder: (context, index) {
                final row = _rows[index];
                if (row is _InheritRow) {
                  return _inheritTile(context, row);
                } else if (row is _HeaderRow) {
                  return _sectionHeader(
                    context,
                    row.title,
                    providerKey: row.providerKey,
                  );
                } else if (row is _ModelRow) {
                  return _modelTile(
                    context,
                    row.item,
                    showProviderLabel: row.showProviderLabel,
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            if (widget.limitProviderKey == null)
              Positioned(
                top: -1,
                left: 0,
                right: 0,
                child: ColoredBox(
                  key: const ValueKey('model-selector-top-seam-cover'),
                  color: context.overlaySurface,
                  child: const SizedBox(height: 1),
                ),
              ),
            if (_activeProviderKey != null) _stickyProviderHeader(context),
          ],
        );
      },
    );
  }

  Widget _buildBottomTabs(BuildContext context) {
    // Bottom provider tabs (ordered per ProvidersPage order)
    final List<Widget> providerTabs = <Widget>[];
    if (widget.limitProviderKey == null && !_isLoading) {
      String? selectedProviderKey;
      // Find which provider currently holds the selected model
      _groups.forEach((pk, group) {
        if (selectedProviderKey == null && group.items.any((m) => m.selected)) {
          selectedProviderKey = pk;
        }
      });
      _providerTabKeys.removeWhere((key, _) => !_orderedKeys.contains(key));
      for (final k in _orderedKeys) {
        final g = _groups[k];
        if (g != null) {
          providerTabs.add(
            _providerTab(
              context,
              k,
              g.name,
              selected: k == selectedProviderKey,
            ),
          );
        }
      }
    }

    if (providerTabs.isEmpty) return const SizedBox.shrink();

    return Padding(
      // SafeArea already applies bottom inset; avoid doubling it here.
      padding: const EdgeInsets.only(left: 12, right: 12, top: 8, bottom: 10),
      child: SingleChildScrollView(
        key: _providerTabsViewportKey,
        controller: _providerTabsController,
        scrollDirection: Axis.horizontal,
        child: Row(children: providerTabs),
      ),
    );
  }

  Widget _stickyProviderHeader(BuildContext context) {
    if (widget.limitProviderKey != null) return const SizedBox.shrink();
    final providerKey = _activeProviderKey;
    if (providerKey == null) return const SizedBox.shrink();
    final group = _groups[providerKey];
    if (group == null) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    return Positioned(
      top: -1,
      left: 0,
      right: 0,
      child: DecoratedBox(
        key: const ValueKey('model-selector-sticky-provider'),
        decoration: BoxDecoration(color: context.overlaySurface),
        child: SizedBox(
          height: _stickyProviderHeaderHeight + 1,
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              reverseDuration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                );
              },
              transitionBuilder: (child, animation) {
                final isIncoming =
                    child.key == ValueKey('sticky-provider-$providerKey');
                final dy = (isIncoming ? 0.65 : -0.65) * _stickySwitchDirection;
                final offsetAnimation = Tween<Offset>(
                  begin: Offset(0, dy),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: offsetAnimation,
                    child: child,
                  ),
                );
              },
              child: Padding(
                key: ValueKey('sticky-provider-$providerKey'),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        group.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: AppFontWeights.emphasis,
                          color: cs.onSurface.withValues(alpha: 0.68),
                        ),
                      ),
                    ),
                    ProviderBalanceBadge(
                      providerKey: providerKey,
                      displayName: group.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                      color: cs.primary,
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

  Widget _sectionHeader(
    BuildContext context,
    String title, {
    String? providerKey,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: AppFontWeights.semibold,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
          if (providerKey != null)
            ProviderBalanceBadge(
              providerKey: providerKey,
              displayName: title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: AppFontWeights.emphasis,
              ),
              color: cs.primary,
            ),
        ],
      ),
    );
  }

  /// Renders the "follow the tier above" row, styled like a model tile so it
  /// reads as one of the choices.
  /// Styled as a button rather than a list row: an outlined, accent-tinted
  /// strip with no checkmark, so it never competes with the model rows for
  /// "which one am I on".
  Widget _inheritTile(BuildContext context, _InheritRow row) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.primary.withValues(alpha: 0.32)),
          ),
          child: IosCardPress(
            baseColor: cs.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            pressedBlendStrength: 0.10,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            onTap: () =>
                Navigator.of(context).pop(const ModelSelection.inherit()),
            child: SizedBox(
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Lucide.RotateCcw, size: 18, color: cs.primary),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      row.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.primary,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modelTile(
    BuildContext context,
    _ModelItem m, {
    bool showProviderLabel = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final settings = context.read<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = m.selected
        ? (isDark
              ? cs.primary.withValues(alpha: 0.12)
              : cs.primary.withValues(alpha: 0.08))
        : sheetTileColor(context);
    return Padding(
      padding: _modelRowPadding,
      child: RepaintBoundary(
        child: IosCardPress(
          baseColor: bg,
          borderRadius: BorderRadius.circular(14),
          pressedBlendStrength: 0.10,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onTap: () =>
              Navigator.of(context).pop(ModelSelection(m.providerKey, m.id)),
          onLongPress: () async {
            if (ResponsiveHelper.isDesktop(context)) {
              await showDesktopModelSpecEditDialog(
                context,
                providerKey: m.providerKey,
                modelKey: m.id,
              );
            } else {
              await showModelSpecEditPage(
                context,
                providerKey: m.providerKey,
                modelKey: m.id,
              );
            }
            if (mounted) {
              _isLoading = true;
              setState(() {});
              await _loadModelsAsync();
            }
          },
          child: SizedBox(
            width: double.infinity,
            child: Row(
              children: [
                CurrentModelIcon(
                  providerKey: m.providerKey,
                  modelId: m.id,
                  size: 28,
                  iconScale: .62,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!showProviderLabel)
                        Text(
                          m.info.displayName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        )
                      else
                        Text.rich(
                          TextSpan(
                            text: m.info.displayName,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: AppFontWeights.semibold,
                            ),
                            children: [
                              TextSpan(
                                text: ' | ${m.providerName}',
                                style: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.6),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 4),
                      ModelTagWrap(model: m.info),
                    ],
                  ),
                ),
                Builder(
                  builder: (context) {
                    final pinnedNow = context.select<SettingsProvider, bool>(
                      (s) => s.isModelPinned(m.providerKey, m.id),
                    );
                    final icon = pinnedNow
                        ? Icons.favorite
                        : Icons.favorite_border;
                    return Tooltip(
                      message: l10n.modelSelectSheetFavoriteTooltip,
                      child: IosIconButton(
                        icon: icon,
                        size: 20,
                        color: cs.primary,
                        onTap: () =>
                            settings.togglePinModel(m.providerKey, m.id),
                        padding: const EdgeInsets.all(6),
                        minSize: 36,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _providerTab(
    BuildContext context,
    String key,
    String name, {
    bool selected = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      key: _providerTabKeyFor(key),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: _ProviderChip(
        key: ValueKey('model-selector-provider-tab-$key'),
        avatar: ProviderAvatar(providerKey: key, displayName: name, size: 18),
        label: name,
        selected: selected,
        borderColor: cs.outlineVariant.withValues(alpha: 0.25),
        onTap: () async {
          await _jumpToProvider(key);
        },
        onLongPress: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  ProviderDetailPage(keyName: key, displayName: name),
            ),
          );
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Future<void> _jumpToSection(
    int? Function() resolveIndex, {
    required VoidCallback onRetry,
  }) async {
    if (!mounted) return;
    final initialIdx = resolveIndex();
    if (initialIdx == null) return;

    if (!_itemScrollController.isAttached) {
      Future.delayed(const Duration(milliseconds: 60), () {
        if (mounted) onRetry();
      });
      return;
    }

    if (_isSectionReached(initialIdx)) return;

    // Expand sheet first to reveal more content before scrolling.
    await _expandSheetIfNeeded(_maxSize);
    if (!mounted || !_itemScrollController.isAttached) return;

    final idx = resolveIndex();
    if (idx == null || _isSectionReached(idx)) return;

    try {
      await _itemScrollController.scrollTo(
        index: idx,
        alignment: _clampedScrollAlignment(idx),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  Future<void> _jumpToProvider(String pk) {
    return _jumpToSection(
      () => _headerIndexMap[pk],
      onRetry: () => _jumpToProvider(pk),
    );
  }

  Future<void> _jumpToFavorites() async {
    if (widget.limitProviderKey != null) return;

    // If search text hides favorites section, clear it so it becomes visible.
    if (_search.text.isNotEmpty) {
      setState(() => _search.clear());
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
    }

    await _jumpToSection(
      () => _headerIndexMap['__fav__'],
      onRetry: _jumpToFavorites,
    );
  }
}

class _ProviderChip extends StatefulWidget {
  const _ProviderChip({
    super.key,
    required this.avatar,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.borderColor,
    this.selected = false,
  });
  final Widget avatar;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? borderColor;
  final bool selected;

  @override
  State<_ProviderChip> createState() => _ProviderChipState();
}

class _ProviderChipState extends State<_ProviderChip> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isSelected = widget.selected;
    // Subtle background tint when selected (less conspicuous)
    final Color baseBg = isSelected
        ? (isDark
              ? cs.primary.withValues(alpha: 0.08)
              : cs.primary.withValues(alpha: 0.05))
        : sheetTileColor(context);
    final Color overlay = cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05);
    final Color bg = _pressed ? Color.alphaBlend(overlay, baseBg) : baseBg;
    // Slightly stronger border when selected; keep label color unchanged for subtlety
    final Color borderColor =
        widget.borderColor ?? cs.outlineVariant.withValues(alpha: 0.25);
    final Color labelColor = cs.onSurface;
    return Semantics(
      label: widget.label,
      button: true,
      selected: isSelected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              widget.avatar,
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: AppFontWeights.medium,
                  color: labelColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderGroup {
  final String name;
  final List<_ModelItem> items;
  _ProviderGroup({required this.name, required this.items});
}

class _ModelItem {
  final String providerKey;
  final String providerName;
  final String id;
  final ModelSpec info;
  final bool pinned;
  final bool selected;
  _ModelItem({
    required this.providerKey,
    required this.providerName,
    required this.id,
    required this.info,
    this.pinned = false,
    this.selected = false,
  });
  _ModelItem copyWith({bool? pinned, bool? selected}) => _ModelItem(
    providerKey: providerKey,
    providerName: providerName,
    id: id,
    info: info,
    pinned: pinned ?? this.pinned,
    selected: selected ?? this.selected,
  );
}

// Virtualization entry: fixed height + lazy builder
// Rows for flattened list
abstract class _ListRow {}

class _HeaderRow extends _ListRow {
  final String title;
  final String? providerKey;
  final bool isFavorites;
  _HeaderRow(this.title, {this.providerKey, this.isFavorites = false});
}

class _ModelRow extends _ListRow {
  final _ModelItem item;
  final bool showProviderLabel;
  _ModelRow(this.item, {this.showProviderLabel = false});
}

/// The "follow the tier above" row. Selecting it clears the override rather
/// than picking a model.
/// The "follow assistant" action. Deliberately not selectable: it undoes a pin
/// rather than being one of the things you can pick.
class _InheritRow extends _ListRow {
  final String label;
  _InheritRow(this.label);
}

// ===== Desktop dialog implementation =====

Future<ModelSelection?> _showDesktopModelSelector(
  BuildContext context, {
  String? limitProviderKey,
  CreationModelSlot? creationSlot,
  String? initialProviderKey,
  String? initialModelId,
  bool allowInherit = false,
  String? inheritLabel,
}) async {
  return showGeneralDialog<ModelSelection>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'model-select-desktop',
    barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.25),
    pageBuilder: (ctx, _, __) => _DesktopModelSelectDialogBody(
      onOpenProvider: (providerKey) {
        Navigator.of(ctx).pop();
        if (context.mounted) openDesktopProviderSettings(context, providerKey);
      },
      limitProviderKey: limitProviderKey,
      creationSlot: creationSlot,
      initialProviderKey: initialProviderKey,
      initialModelId: initialModelId,
      allowInherit: allowInherit,
      inheritLabel: inheritLabel,
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.98, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _DesktopModelSelectDialogBody extends StatefulWidget {
  const _DesktopModelSelectDialogBody({
    required this.onOpenProvider,
    this.limitProviderKey,
    this.creationSlot,
    this.initialProviderKey,
    this.initialModelId,
    this.allowInherit = false,
    this.inheritLabel,
  });
  final ValueChanged<String> onOpenProvider;
  final String? limitProviderKey;
  final CreationModelSlot? creationSlot;
  final String? initialProviderKey;
  final String? initialModelId;
  final bool allowInherit;
  final String? inheritLabel;
  @override
  State<_DesktopModelSelectDialogBody> createState() =>
      _DesktopModelSelectDialogBodyState();
}

class _DesktopModelSelectDialogBodyState
    extends State<_DesktopModelSelectDialogBody> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _loading = true;
  Map<String, _ProviderGroup> _groups = const {};
  List<String> _orderedKeys = const [];
  // Flattened rows and precise index mapping for jump
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();
  final List<_ListRow> _rows = <_ListRow>[];
  final Map<String, int> _headerIndexMap =
      <String, int>{}; // providerKey or '__fav__' -> index
  final Map<String, int> _modelIndexMap =
      <String, int>{}; // 'pk::modelId' in provider sections -> index
  final Map<String, int> _favModelIndexMap =
      <String, int>{}; // 'pk::modelId' in favorites -> index
  bool _autoScrolled = false; // auto-scroll once when dialog opens

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusSearchField());
    Future.microtask(_loadModels);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Map<String, ProviderConfig> _providerConfigsForPicker(
    SettingsProvider settings,
  ) {
    final keys = <String>{
      ...settings.providersOrder.where((e) => e.trim().isNotEmpty),
      ...settings.providerConfigs.keys.where((e) => e.trim().isNotEmpty),
    };
    if (widget.limitProviderKey != null &&
        widget.limitProviderKey!.trim().isNotEmpty) {
      keys.add(widget.limitProviderKey!);
    }
    return {
      for (final key in keys)
        key: settings.getProviderConfig(key, defaultName: key),
    };
  }

  String _currentModelKey(
    SettingsProvider settings,
    AssistantProvider assistantProvider,
  ) {
    final hasInitial =
        widget.initialProviderKey != null && widget.initialModelId != null;
    if (!hasInitial && widget.creationSlot != null) return '';
    final provider = hasInitial
        ? widget.initialProviderKey
        : assistantProvider.currentAssistant?.chatModelProvider ??
              settings.currentModelProvider;
    final modelId = hasInitial
        ? widget.initialModelId
        : assistantProvider.currentAssistant?.chatModelId ??
              settings.currentModelId;
    return (provider != null && modelId != null) ? '$provider::$modelId' : '';
  }

  Future<void> _loadModels() async {
    final settings = context.read<SettingsProvider>();
    final assistantProvider = context.read<AssistantProvider>();
    final providerConfigs = _providerConfigsForPicker(settings);
    final currentKey = _currentModelKey(settings, assistantProvider);

    final data = _ModelProcessingData(
      providerConfigs: providerConfigs,
      pinnedModels: settings.pinnedModels,
      currentModelKey: currentKey,
      providersOrder: _buildDisplayProvidersOrder(
        settings,
        providerConfigs.keys,
      ),
      limitProviderKey: widget.limitProviderKey,
      creationSlot: widget.creationSlot,
    );
    // Synchronous processing is fast enough here
    final result = _processModelsInBackground(data);
    if (!mounted) return;
    setState(() {
      _groups = result.groups;
      _orderedKeys = result.orderedKeys;
      _loading = false;
    });
    _focusSearchField(defer: true);
    // Defer auto-scroll until list is built and attached
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_autoScrolled) {
        _autoScrollToCurrent();
      }
    });
  }

  bool _matchesSearch(String query, _ModelItem item, String providerName) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return item.id.toLowerCase().contains(q) ||
        item.info.displayName.toLowerCase().contains(q);
  }

  bool _providerMatchesSearch(String query, String providerName) {
    if (query.isEmpty) return true;
    final lowerQuery = query.toLowerCase();
    return providerName.toLowerCase().contains(lowerQuery);
  }

  void _focusSearchField({bool defer = false}) {
    if (!mounted) return;
    void request() {
      if (!mounted) return;
      if (_searchFocusNode.hasFocus) return;
      FocusScope.of(context).requestFocus(_searchFocusNode);
    }

    if (defer) {
      WidgetsBinding.instance.addPostFrameCallback((_) => request());
    } else {
      request();
    }
  }

  void _rebuildRows() {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<SettingsProvider>();
    final query = _searchCtrl.text.trim();
    _rows.clear();
    _headerIndexMap.clear();
    _modelIndexMap.clear();
    _favModelIndexMap.clear();

    final Set<String> favMatchedKeys = <String>{};

    // Offered above everything else, and only when not searching: it is an
    // action, not a search result.
    if (widget.allowInherit && query.isEmpty) {
      _rows.add(
        _InheritRow(
          widget.inheritLabel ?? l10n.modelSelectSheetFollowAssistant,
        ),
      );
    }

    if (widget.limitProviderKey == null) {
      final pinned = settings.pinnedModels;
      if (pinned.isNotEmpty) {
        final favs = <_ModelItem>[];
        for (final k in pinned) {
          final parts = k.split('::');
          if (parts.length < 2) continue;
          final pk = parts[0];
          final mid = parts.sublist(1).join('::');
          if (settings.getProviderConfig(pk).disabledModels.contains(mid)) {
            continue;
          }
          final g = _groups[pk];
          if (g == null) continue;
          final found = _favoriteModel(
            g,
            mid,
            settings.getProviderConfig(pk),
            widget.creationSlot,
          );
          if (found != null &&
              _matchesSearch(query, found, found.providerName)) {
            favs.add(found.copyWith(pinned: true));
            favMatchedKeys.add('$pk::$mid');
          }
        }
        if (favs.isNotEmpty) {
          _headerIndexMap['__fav__'] = _rows.length;
          _rows.add(
            _HeaderRow(
              l10n.modelSelectSheetFavoritesSection,
              isFavorites: true,
            ),
          );
          for (final m in favs) {
            _favModelIndexMap['${m.providerKey}::${m.id}'] = _rows.length;
            _rows.add(_ModelRow(m, showProviderLabel: true));
          }
        }
      }
    }

    for (final pk in _orderedKeys) {
      final g = _groups[pk];
      if (g == null) continue;
      List<_ModelItem> items;
      if (query.isEmpty) {
        items = g.items;
      } else {
        final providerMatches = _providerMatchesSearch(query, g.name);
        items = providerMatches
            ? g.items
            : g.items.where((e) => _matchesSearch(query, e, g.name)).toList();
        if (favMatchedKeys.isNotEmpty) {
          items = items
              .where(
                (e) => !favMatchedKeys.contains('${e.providerKey}::${e.id}'),
              )
              .toList();
        }
      }
      if (items.isEmpty) continue;
      // When limiting to a single provider, hide the provider header (and its settings button)
      if (widget.limitProviderKey == null) {
        _headerIndexMap[pk] = _rows.length;
        _rows.add(_HeaderRow(g.name, providerKey: pk));
      }
      for (final m in items) {
        _modelIndexMap['${m.providerKey}::${m.id}'] = _rows.length;
        _rows.add(_ModelRow(m));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;

    final dialog = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 460,
          maxWidth: 620,
          maxHeight: 560,
        ),
        child: Material(
          color: context.overlaySurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark
                  ? cs.onSurface.withValues(alpha: 0.08)
                  : cs.outlineVariant.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Body
                Expanded(
                  child: Container(
                    color: context.overlaySurface,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocusNode,
                            autofocus: true,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: l10n.modelSelectSheetSearchHint,
                              isDense: true,
                              filled: true,
                              fillColor: context.appColors.surfaceFill,
                              prefixIcon: Icon(
                                Lucide.Search,
                                size: 16,
                                color: cs.onSurface.withValues(alpha: 0.7),
                              ),
                              suffixIcon:
                                  (widget.limitProviderKey == null &&
                                      context
                                          .watch<SettingsProvider>()
                                          .pinnedModels
                                          .isNotEmpty)
                                  ? Tooltip(
                                      message:
                                          l10n.modelSelectSheetFavoritesSection,
                                      child: IconButton(
                                        icon: Icon(
                                          Lucide.Bookmark,
                                          size: 16,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.7,
                                          ),
                                        ),
                                        onPressed: _jumpToFavorites,
                                      ),
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: cs.primary.withValues(alpha: 0.4),
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _loading
                              ? const Center(child: CircularProgressIndicator())
                              : _buildList(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Material(type: MaterialType.transparency, child: dialog);
  }

  Widget _buildList(BuildContext context) {
    // Watch pinned models to keep the favorites section live when user toggles
    // favorites from any item.
    final _ = context.watch<SettingsProvider>().pinnedModels.length;
    // Build flattened rows based on current search and pinned state
    _rebuildRows();
    // After rows are rebuilt and rendered, perform initial auto-scroll
    if (!_autoScrolled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_autoScrolled) {
          _autoScrollToCurrent();
        }
      });
    }
    if (_rows.isEmpty) return const Center(child: SizedBox());
    return ScrollablePositionedList.builder(
      itemCount: _rows.length,
      itemScrollController: _itemScrollController,
      itemPositionsListener: _itemPositionsListener,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
      itemBuilder: (context, index) {
        final row = _rows[index];
        if (row is _InheritRow) {
          return _desktopInheritTile(context, row);
        } else if (row is _HeaderRow) {
          if (row.isFavorites) {
            return _favoritesHeader(context, row.title);
          }
          return _providerHeader(context, row.providerKey, row.title);
        } else if (row is _ModelRow) {
          return _desktopModelTile(
            context,
            row.item,
            showProviderLabel: row.showProviderLabel,
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  Future<void> _autoScrollToCurrent() async {
    if (!mounted || _rows.isEmpty) return;
    // Ensure controller is attached to the list before scrolling
    if (!_itemScrollController.isAttached) {
      Future.delayed(const Duration(milliseconds: 60), () {
        if (mounted && !_autoScrolled) _autoScrollToCurrent();
      });
      return;
    }

    final settings = context.read<SettingsProvider>();
    final currentKey = _currentModelKey(
      settings,
      context.read<AssistantProvider>(),
    );
    if (currentKey.isEmpty) return;

    // Rebuild to ensure index maps are current
    _rebuildRows();

    final bool showFavorites =
        widget.limitProviderKey == null && _searchCtrl.text.isEmpty;
    final bool isPinned = settings.pinnedModels.contains(currentKey);

    int? targetIndex;
    if (showFavorites && isPinned) {
      targetIndex = _favModelIndexMap[currentKey];
    }
    targetIndex ??= _modelIndexMap[currentKey];
    // If provider headers are visible, fall back to its section header
    if (widget.limitProviderKey == null) {
      final separator = currentKey.indexOf('::');
      final pk = separator == -1
          ? currentKey
          : currentKey.substring(0, separator);
      targetIndex ??= _headerIndexMap[pk];
    }

    if (targetIndex == null) return;

    try {
      await _itemScrollController.scrollTo(
        index: targetIndex,
        alignment: 0.5, // try to center the current model
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
      _autoScrolled = true;
    } catch (_) {
      // Retry once shortly after if initial scroll fails
      Future.delayed(const Duration(milliseconds: 80), () async {
        if (!mounted || _autoScrolled) return;
        try {
          await _itemScrollController.scrollTo(
            index: targetIndex!,
            alignment: 0.5,
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
          );
          _autoScrolled = true;
        } catch (_) {}
      });
    }
  }

  /// Desktop twin of [_ModelSelectSheetState._inheritTile].
  Widget _desktopInheritTile(BuildContext context, _InheritRow row) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cs.primary.withValues(alpha: 0.32)),
        ),
        child: IosCardPress(
          baseColor: cs.primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          pressedBlendStrength: 0.10,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          onTap: () =>
              Navigator.of(context).pop(const ModelSelection.inherit()),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Lucide.RotateCcw, size: 14, color: cs.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  row.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.primary,
                    fontWeight: AppFontWeights.semibold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _desktopModelTile(
    BuildContext context,
    _ModelItem m, {
    bool showProviderLabel = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final bg = m.selected
        ? (isDark
              ? cs.primary.withValues(alpha: 0.12)
              : cs.primary.withValues(alpha: 0.08))
        : sheetTileColor(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: IosCardPress(
        baseColor: bg,
        borderRadius: BorderRadius.circular(14),
        pressedBlendStrength: 0.10,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        onTap: () =>
            Navigator.of(context).pop(ModelSelection(m.providerKey, m.id)),
        child: Row(
          children: [
            CurrentModelIcon(
              providerKey: m.providerKey,
              modelId: m.id,
              size: 18,
              iconScale: .62,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: m.info.displayName,
                          style: TextStyle(fontSize: 12.5),
                          children: [
                            if (showProviderLabel)
                              TextSpan(
                                text: ' | ${m.providerName}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      // Keep room for the full name; extra capabilities wrap
                      // within the trailing half instead of squeezing it out.
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth / 2,
                      ),
                      child: ModelCapsulesRow(
                        model: m.info,
                        alignment: WrapAlignment.end,
                        pillPadding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        bgOpacityDark: 0.18,
                        bgOpacityLight: 0.14,
                        borderOpacity: 0.22,
                        itemSpacing: 4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Builder(
              builder: (context) {
                final pinnedNow = context.select<SettingsProvider, bool>(
                  (s) => s.isModelPinned(m.providerKey, m.id),
                );
                final icon = pinnedNow ? Icons.favorite : Icons.favorite_border;
                return IosIconButton(
                  key: ValueKey(
                    'desktop-model-favorite-${m.providerKey}::${m.id}',
                  ),
                  icon: icon,
                  size: 16,
                  color: cs.primary,
                  tooltip: l10n.modelSelectSheetFavoriteTooltip,
                  onTap: () => context.read<SettingsProvider>().togglePinModel(
                    m.providerKey,
                    m.id,
                  ),
                  padding: const EdgeInsets.all(3),
                  minSize: 26,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _favoritesHeader(BuildContext context, String title) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Row(
        children: [
          Icon(
            Lucide.Bookmark,
            size: 14,
            color: cs.onSurface.withValues(alpha: 0.6),
          ),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _providerHeader(
    BuildContext context,
    String? providerKey,
    String displayName,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: Row(
        children: [
          Text(
            displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const Spacer(),
          if (providerKey != null)
            ProviderBalanceBadge(
              providerKey: providerKey,
              displayName: displayName,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: AppFontWeights.emphasis,
              ),
              color: cs.primary,
            ),
          if (providerKey != null) const SizedBox(width: 8),
          if (providerKey != null)
            Tooltip(
              message: AppLocalizations.of(context)!.settingsPageTitle,
              child: IosIconButton(
                icon: Lucide.Settings2,
                size: 16,
                color: cs.onSurface.withValues(alpha: 0.8),
                onTap: () => widget.onOpenProvider(providerKey),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _jumpToFavorites() async {
    // Ensure rows are current
    _rebuildRows();
    final idx = _headerIndexMap['__fav__'];
    if (idx == null) return;
    if (!_itemScrollController.isAttached) {
      Future.delayed(const Duration(milliseconds: 60), _jumpToFavorites);
      return;
    }
    try {
      await _itemScrollController.scrollTo(
        index: idx,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }
}

// (desktop tactile row removed in favor of IosCardPress for consistency)
