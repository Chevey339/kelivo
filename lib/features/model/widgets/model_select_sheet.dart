import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderProxySliver, SliverLayoutDimensions;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/media_creation.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/model_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/haptics.dart';
import '../../../core/services/media/media_models.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../desktop/desktop_settings_page.dart'
    show openDesktopProviderSettings;
import '../../../desktop/model_spec_edit_dialog.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_checkbox.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/keyboard_shortcut_hint.dart';
import '../../../shared/widgets/model_tag_wrap.dart';
import '../../../shared/widgets/optional_shader_mask.dart';
import '../../../shared/widgets/plain_text_input.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart'
    show handoffCurve, handoffDuration;
import '../../../shared/widgets/tip_icon.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../theme/palettes.dart';
import '../../../utils/platform_utils.dart';
import '../../../utils/provider_grouping_logic.dart';
import '../../home/controllers/home_page_controller.dart';
import '../../home/utils/model_display_helper.dart';
import '../../home/widgets/model_icon.dart';
import '../../media/widgets/creation_controls.dart';
import '../../provider/pages/provider_detail_page.dart';
import '../../provider/widgets/provider_avatar.dart';
import '../../provider/widgets/provider_balance_badge.dart';
import '../pages/model_spec_edit_page.dart';

part 'model_selector_catalog.dart';
part 'model_selector_controls.dart';
part 'model_selector_list.dart';
part 'model_selector_rail.dart';
part 'model_selector_rows.dart';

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

final _modelSelectorOpen = Expando<bool>();

/// Returns the chosen model, or an explicit inherit action when offered.
Future<ModelSelection?> showModelSelector(
  BuildContext context, {
  String? limitProviderKey,
  CreationModelSlot? creationSlot,
  String? initialProviderKey,
  String? initialModelId,
  bool allowInherit = false,
  String? inheritLabel,
  String? inheritModelName,
  bool pinInheritAction = false,
}) => _showModelPicker<ModelSelection>(
  context,
  _ModelPicker(
    limitProviderKey: limitProviderKey,
    creationSlot: creationSlot,
    initialProviderKey: initialProviderKey,
    initialModelId: initialModelId,
    allowInherit: allowInherit,
    inheritLabel: inheritLabel,
    inheritModelName: inheritModelName,
    pinInheritAction: pinInheritAction,
    parentContext: context,
  ),
);

/// Returns the checked chat models on Done, or null on dismissal.
Future<List<ModelRoute>?> showChatModelMultiSelector(
  BuildContext context, {
  required String title,
  required String help,
  required Iterable<ModelRoute> initial,
  required int limit,
}) => _showModelPicker<List<ModelRoute>>(
  context,
  _ModelPicker(
    multiSelect: (title: title, help: help, initial: initial, limit: limit),
    parentContext: context,
  ),
);

Future<T?> _showModelPicker<T>(
  BuildContext context,
  _ModelPicker picker,
) async {
  // Desktop shortcuts target the root dialog. On mobile, a provider page
  // pushed over a picker needs its own picker. Use the route's storage bucket
  // without subscribing the calling page to route changes.
  final scope = picker.desktop
      ? Navigator.of(context, rootNavigator: true)
      : PageStorage.maybeOf(context) ?? Navigator.of(context);
  if (_modelSelectorOpen[scope] == true) return null;
  _modelSelectorOpen[scope] = true;
  try {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final barrier = Colors.black.withValues(alpha: dark ? .54 : .30);
    if (picker.desktop) {
      return await showGeneralDialog<T>(
        context: context,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: barrier,
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => picker,
        transitionBuilder: (_, animation, _, child) {
          final curved = animation.drive(
            CurveTween(curve: Curves.easeOutCubic),
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween(begin: .97, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      );
    }
    return await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      barrierColor: barrier,
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        const radius = BorderRadius.vertical(top: Radius.circular(24));
        return DecoratedBox(
          decoration: BoxDecoration(
            color: context._panelSurface,
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .55 : .12),
                blurRadius: dark ? 40 : 36,
                offset: Offset(0, dark ? -12 : -10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: DefaultTextStyle.merge(
              style: const TextStyle(letterSpacing: 0),
              child: picker,
            ),
          ),
        );
      },
    );
  } finally {
    _modelSelectorOpen[scope] = null;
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
/// highlight always stays on the model actually in use, so opening the sheet
/// answers "what am I talking to right now?" before anything else.
///
/// With [SettingsProvider.perChatModelEnabled] off the pick lands on the
/// current assistant instead, so every chat under it follows the last model
/// chosen. There is no pin to undo then, so the "follow assistant" action is
/// hidden.
Future<void> showModelSelectSheet(
  BuildContext context, {
  required HomePageController controller,
  Future<void> Function()? onSelected,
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
    inheritModelName: getModelDisplayInfo(
      settings,
      assistant: assistant,
    ).modelDisplay,
    // Nothing to undo when the conversation is already following.
    allowInherit:
        perChat &&
        conversation?.chatModelProvider != null &&
        conversation?.chatModelId != null,
  );
  if (sel == null ||
      !context.mounted ||
      controller.currentConversation?.id != conversation?.id) {
    return;
  }
  if (!perChat) {
    if (assistant == null) return;
    await assistantProvider.updateAssistant(
      assistant.copyWith(
        chatModelProvider: sel.providerKey,
        chatModelId: sel.modelId,
      ),
    );
  } else {
    await controller.setConversationModel(
      providerKey: sel.isInherit ? null : sel.providerKey,
      modelId: sel.isInherit ? null : sel.modelId,
    );
  }
  if (context.mounted &&
      controller.currentConversation?.id == conversation?.id) {
    await onSelected?.call();
  }
}

class _ModelPicker extends StatefulWidget {
  _ModelPicker({
    required BuildContext parentContext,
    this.limitProviderKey,
    this.creationSlot,
    this.initialProviderKey,
    this.initialModelId,
    this.allowInherit = false,
    this.multiSelect,
    this.inheritLabel,
    this.inheritModelName,
    this.pinInheritAction = false,
  }) : onOpenProvider = ((key) {
         if (parentContext.mounted) {
           openDesktopProviderSettings(parentContext, key);
         }
       });

  final bool desktop = !kIsWeb && PlatformUtils.isDesktopTarget;
  final bool allowInherit;
  final ({String title, String help, Iterable<ModelRoute> initial, int limit})?
  multiSelect;
  final String? limitProviderKey, initialProviderKey, initialModelId;
  final String? inheritLabel, inheritModelName;
  final bool pinInheritAction;
  final CreationModelSlot? creationSlot;
  final ValueChanged<String> onOpenProvider;

  @override
  State<_ModelPicker> createState() => _ModelPickerState();
}

class _ModelPickerState extends State<_ModelPicker> {
  final _search = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _list = GlobalKey<_PickerListState>();
  final _dock = GlobalKey<_ProviderDockState>();
  final _rail = GlobalKey<_MobileProviderRailBodyState>();
  final _filteredCollapsed = <String?>{};
  final _dockExpanded = <String?>{};
  var _filter = _ModelFilter.all;
  var _sort = false;
  late List<_PickerModel> _models;
  bool _hasKeyGroups = false;
  late Map<String, String> _providers;
  final _providerCounts = <String, int>{};
  int _favoriteCount = 0;
  late _PickerResults _results;
  late List<String> _pins;
  ModelRoute? _selected;
  late final _CheckedModels? _checked = switch (widget.multiSelect) {
    final options? => _CheckedModels(options.initial, options.limit),
    null => null,
  };
  bool get _filtering =>
      _search.text.trim().isNotEmpty || _filter != _ModelFilter.all;
  Set<String?> get _folded {
    if (_filtering) return Set.of(_filteredCollapsed);
    final saved = context.read<SettingsProvider>().collapsedModelSelectorGroups;
    return _dockExpanded.isEmpty ? saved : saved.difference(_dockExpanded);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SettingsProvider>().refreshLlamaCppIfStale();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = Provider.of<SettingsProvider>(context);
    if (_checked == null) {
      final explicit =
          widget.initialModelId != null && widget.initialProviderKey != null;
      final fallback = resolveChatModel(
        settings,
        assistant: Provider.of<AssistantProvider>(context).currentAssistant,
      );
      final pk = explicit ? widget.initialProviderKey : fallback.providerKey;
      final id = explicit ? widget.initialModelId : fallback.modelId;
      _selected =
          (explicit || widget.creationSlot == null) && pk != null && id != null
          ? (providerKey: pk, modelId: id)
          : null;
    }
    _pins = settings.pinnedModels.toList();
    _models = _pickerModels(
      settings,
      widget.limitProviderKey,
      widget.creationSlot,
      chatOnly: _checked != null,
    );
    _providers = {};
    _providerCounts.clear();
    _favoriteCount = 0;
    _hasKeyGroups = false;
    final unavailable = _checked?.value.toSet();
    for (final model in _models) {
      if (unavailable != null && unavailable.isNotEmpty) {
        unavailable.remove(model.route);
      }
      if (model.group != null) _hasKeyGroups = true;
      if (model.pinned) _favoriteCount++;
      if (model.favoriteOnly) continue;
      _providers[model.providerKey] = model.providerName;
      _providerCounts.update(
        model.providerKey,
        (n) => n + 1,
        ifAbsent: () => 1,
      );
    }
    if (unavailable != null && unavailable.isNotEmpty) {
      _checked!.value = _checked.value.difference(unavailable);
    }
    _applyFilters();
    if (!_results.sections.any(
      (s) => s.providerKey == null && s.models.length > 1,
    )) {
      _sort = false;
    }
  }

  void _applyFilters() {
    _results = _PickerResults(
      _models,
      _pins,
      _search.text.trim().toLowerCase(),
      _filter,
      grouped: widget.limitProviderKey == null,
      checked: _checked?.value,
    );
  }

  @override
  void dispose() {
    _checked?.dispose();
    _focus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _resetFilters() => _changeFilter(_ModelFilter.all, clearSearch: true);

  void _changeFilter(_ModelFilter filter, {bool clearSearch = false}) {
    if (clearSearch) _search.clear();
    setState(() {
      _filter = filter;
      _sort = false;
      _filteredCollapsed.clear();
      _dockExpanded.clear();
      _applyFilters();
    });
    _list.currentState?.resetPosition();
    if (widget.desktop) _focus.requestFocus();
  }

  void _pick(_PickerModel model) {
    final checked = _checked;
    if (checked == null) {
      Navigator.of(context).pop(ModelSelection(model.providerKey, model.id));
      return;
    }
    checked.toggle(model.route);
    if (_filter == _ModelFilter.selected) {
      if (checked.value.isEmpty) {
        _resetFilters();
      } else {
        setState(_applyFilters);
      }
    }
  }

  void _setGroupsCollapsed(Iterable<String?> keys, {required bool collapsed}) {
    if (_filtering) {
      if (collapsed) {
        _filteredCollapsed.addAll(keys);
      } else {
        _filteredCollapsed.removeAll(keys);
      }
      return;
    }
    _dockExpanded.removeAll(keys);
    unawaited(
      context.read<SettingsProvider>().setModelSelectorGroupsCollapsed(
        keys,
        collapsed: collapsed,
      ),
    );
  }

  void _toggleGroup(String? key) {
    setState(() {
      _setGroupsCollapsed([key], collapsed: !_folded.contains(key));
      if (key == null) _sort = false;
    });
  }

  void _toggleAll(bool expand) {
    setState(() {
      final keys = _results.sections.map((s) => s.providerKey);
      _setGroupsCollapsed(keys, collapsed: !expand);
      _sort = false;
    });
    _list.currentState?.resetPosition();
  }

  bool _jumpTo(String? key, {bool animate = true, bool autoExpand = true}) {
    // A dock/rail shortcut should reveal its group even when a filter hides it.
    if (_filter == _ModelFilter.selected ||
        (key != null && _filter == _ModelFilter.favorites) ||
        !_results.sections.any((s) => s.providerKey == key)) {
      _resetFilters();
    }
    var expanded = false;
    if (autoExpand && _folded.contains(key)) {
      expanded = true;
      setState(() {
        if (_filtering) {
          _filteredCollapsed.remove(key);
        } else {
          _dockExpanded.add(key);
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _list.currentState?.jumpToGroup(key, animate: animate),
    );
    return expanded;
  }

  Future<void> _edit(_PickerModel model) async {
    if (widget.desktop) {
      await showDesktopModelSpecEditDialog(
        context,
        providerKey: model.providerKey,
        modelKey: model.id,
      );
      if (mounted) _focus.requestFocus();
    } else {
      await showModelSpecEditPage(
        context,
        providerKey: model.providerKey,
        modelKey: model.id,
      );
    }
  }

  void _providerSettings(String key) {
    if (widget.desktop) {
      Navigator.of(context).pop();
      widget.onOpenProvider(key);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProviderDetailPage(
            keyName: key,
            displayName: _providers[key] ?? key,
            initialTabIndex: 1,
          ),
        ),
      );
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.desktop ||
        event is KeyUpEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        !_search.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (HardwareKeyboard.instance.isShiftPressed &&
        key != LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    final list = _list.currentState;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      list?.moveHighlight(key == LogicalKeyboardKey.arrowDown ? 1 : -1);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      list?.activateHighlight();
    } else if ((key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight) &&
        (_search.text.isEmpty || list?.navigating == true)) {
      list?.foldHighlight(key == LogicalKeyboardKey.arrowLeft);
    } else if (key == LogicalKeyboardKey.tab && _checked == null) {
      final filters = _ModelFilter.standard;
      final step = HardwareKeyboard.instance.isShiftPressed ? -1 : 1;
      _changeFilter(
        filters[(filters.indexOf(_filter) + step) % filters.length],
      );
    } else if (key == LogicalKeyboardKey.escape) {
      if (_search.text.isNotEmpty) {
        _changeFilter(_filter, clearSearch: true);
      } else {
        Navigator.of(context).pop();
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final desktop = widget.desktop;
    final settings = context.watch<SettingsProvider>();
    final twoLine = !desktop && settings.mobileModelSelectorTwoLine;
    final grouped = widget.limitProviderKey == null;
    final useRightRail =
        !desktop &&
        grouped &&
        _providers.isNotEmpty &&
        settings.mobileModelSelectorRightRail;
    final l10n = AppLocalizations.of(context)!;
    final canFold = grouped && _results.sections.isNotEmpty;
    final folded = _folded;
    final allFolded =
        canFold &&
        _results.sections.every((s) => folded.contains(s.providerKey));
    final toolbar = _PickerToolbar(
      hasKeyGroups: _hasKeyGroups,
      desktop: desktop,
      search: _search,
      focus: _focus,
      filter: _filter,
      checked: _checked,
      counts: _results.counts,
      onSearch: (_) => _changeFilter(_filter),
      onFilter: (filter) {
        if (filter == _ModelFilter.selected && filter == _filter) {
          _resetFilters();
        } else {
          _changeFilter(filter, clearSearch: filter == _ModelFilter.selected);
        }
      },
      onClear: () => _changeFilter(_filter, clearSearch: true),
      allFolded: allFolded,
      onFold: canFold ? () => _toggleAll(allFolded) : null,
      grouped: grouped,
    );
    final inherit = widget.allowInherit && _search.text.trim().isEmpty
        ? _InheritButton(
            desktop: desktop,
            label: widget.inheritLabel ?? l10n.modelSelectSheetFollowAssistant,
            model: widget.inheritModelName,
          )
        : null;
    final pinned = desktop && widget.pinInheritAction && inherit != null;
    final header = _checked != null || pinned
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_checked != null)
                _ModelSelectionBar(
                  title: widget.multiSelect!.title,
                  help: widget.multiSelect!.help,
                  checked: _checked,
                  onClear: () {
                    _checked.value = {};
                    if (_filter == _ModelFilter.selected) {
                      _resetFilters();
                    }
                  },
                ),
              toolbar,
              if (pinned)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: inherit,
                ),
            ],
          )
        : toolbar;
    final list = _PickerList(
      key: _list,
      desktop: desktop,
      twoLine: twoLine,
      rightRail: useRightRail,
      grouped: grouped,
      sections: _results.sections,
      folded: folded,
      selected: _selected,
      checked: _checked,
      onPick: _pick,
      query: _search.text.trim(),
      sorting: _sort,
      inherit: desktop && !pinned ? inherit : null,
      onToggle: _toggleGroup,
      onEdit: _edit,
      onSort: () => setState(() => _sort = !_sort),
      onProviderSettings: _providerSettings,
      onVisibleGroup: (key) {
        if (useRightRail) {
          _rail.currentState?.showGroup(key);
        } else {
          _dock.currentState?.showProvider(key);
        }
      },
      onReset: _filtering ? _resetFilters : null,
    );
    if (desktop) {
      return TextFieldTapRegion(
        child: _DesktopPickerPanel(
          toolbar: header,
          list: list,
          grouped: grouped,
        ),
      );
    }
    final Widget body;
    if (useRightRail) {
      final stops = <_RailStop>[
        if (_favoriteCount > 0)
          _RailStop(
            providerKey: null,
            name: l10n.modelSelectSheetFavoritesSection,
            modelCount: _favoriteCount,
            folded: folded.contains(null),
          ),
        for (final entry in _providers.entries)
          _RailStop(
            providerKey: entry.key,
            name: entry.value,
            modelCount: _providerCounts[entry.key]!,
            folded: folded.contains(entry.key),
          ),
      ];
      body = _MobileProviderRailBody(
        key: _rail,
        stops: stops,
        list: list,
        onOpenProvider: _providerSettings,
        onJump: (key, {required isTap}) => _jumpTo(
          key,
          animate: isTap,
          autoExpand: isTap && settings.mobileModelSelectorAutoExpand,
        ),
      );
    } else {
      body = list;
    }
    return _MobilePickerSheet(
      toolbar: header,
      list: body,
      inherit: inherit,
      dock: !useRightRail && grouped && _providers.isNotEmpty
          ? _ProviderDock(
              key: _dock,
              providers: _providers,
              selected: _selected?.providerKey,
              onJump: (key) => _jumpTo(key),
              onSettings: _providerSettings,
            )
          : null,
    );
  }
}
