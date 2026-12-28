import 'creation_reference_actions.dart';
import 'creation_video_reference.dart';
import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/media_creation.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/models/request_budget.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/media/creation_prompt_enhancer.dart';
import '../../../core/services/media/media_models.dart';
import '../../../core/services/media/media_request.dart';
import '../../../desktop/desktop_context_menu.dart' show DesktopContextMenuItem;
import '../../../desktop/model_spec_edit_dialog.dart';
import 'creation_picker.dart';
import 'creation_ratio_grid.dart';
import '../../../desktop/desktop_settings_navigation_bus.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../chat/pages/image_viewer_page.dart';
import '../../home/widgets/model_icon.dart';
import '../../model/pages/default_model_page.dart';
import '../../model/pages/model_spec_edit_page.dart';
import '../../settings/widgets/settings_search_target.dart';
import '../providers/media_creation_controller.dart';
import 'creation_advanced_options.dart';
import 'creation_controls.dart';
import '../../../shared/widgets/plain_text_input.dart';
import 'creation_enhancement_panel.dart';
import 'creation_lightbox.dart';
import 'creation_menu.dart';
import 'creation_reference_picker.dart';
import 'creation_slider.dart';

typedef _Enhancement = ({
  String requestId,
  String original,
  MediaMode mode,
  String? modelKey,
  String template,
  List<String>? references,
  String modelName,
  List<CreationPromptSpan>? spans,
  String? rewrite,
});

class CreationComposer extends StatefulWidget {
  const CreationComposer({
    super.key,
    this.topicId,
    required this.desktop,
    required this.onSent,
  });

  final String? topicId;
  final bool desktop;
  final ValueChanged<String> onSent;

  @override
  State<CreationComposer> createState() => _CreationComposerState();
}

class _CreationComposerState extends State<CreationComposer> {
  late final TextEditingController _prompt;
  final _focus = FocusNode();
  _Enhancement? _enhancement;

  MediaCreationController get _controller =>
      context.read<MediaCreationController>();

  @override
  void initState() {
    super.initState();
    _prompt = TextEditingController(
      text: _controller.draftFor(widget.topicId).prompt,
    );
  }

  @override
  void didUpdateWidget(covariant CreationComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topicId != widget.topicId) {
      _discardEnhancement();
      _prompt.text = _controller.draftFor(widget.topicId).prompt;
    }
  }

  @override
  void dispose() {
    _discardEnhancement();
    _prompt.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final origin = widget.topicId;
    try {
      final id = await _controller.submit(origin);
      if (!mounted || id == null || widget.topicId != origin) return;
      _dismissEnhancement();
      _prompt.text = _controller.draftFor(origin).prompt;
      if (!widget.desktop) _focus.unfocus();
      widget.onSent(id);
    } catch (error) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        showAppSnackBar(
          context,
          type: NotificationType.error,
          message: switch (error) {
            MediaFailure(kind: MediaFailureKind.referenceTooLarge) =>
              l10n.creationReferenceTooLarge(
                RequestBudget.defaultSingleImageBytes ~/ RequestBudget.mib,
              ),
            _ => l10n.creationActionFailed,
          },
        );
      }
    }
  }

  Future<void> _pickReferences(
    BuildContext context, {
    MediaReferenceRole? role,
  }) async {
    final id = widget.topicId;
    final media = _controller;
    final model = media.model;
    if (model == null) return;
    final maximum = role == null
        ? media.referenceLimitFor(id) - media.imageReferences(id).length
        : 1;
    final videoLimits = role == null
        ? model.capabilities.videoReferences
        : null;
    final videoSlots =
        (videoLimits?.count ?? 0) - media.videoReferences(id).length;
    if (maximum <= 0 && videoSlots <= 0) return;
    await showCreationReferenceSources(
      context,
      desktop: widget.desktop,
      limit: maximum,
      videoLimits: videoLimits,
      videoSlots: videoSlots,
      onVideos: (paths) {
        if (!mounted || widget.topicId != id || model.key != media.model?.key) {
          return;
        }
        unawaited(addCreationVideos(this.context, media, id, paths));
      },
      frameRole: role,
      onSelected: (paths) {
        if (!mounted || widget.topicId != id || model.key != media.model?.key) {
          return;
        }
        addCreationReferences(this.context, media, id, paths, frameRole: role);
      },
    );
  }

  Future<void> _paste() async {
    final topicId = widget.topicId;
    try {
      final result = await readCreationClipboard();
      if (!mounted || topicId != widget.topicId) return;
      if (result.paths.isNotEmpty) {
        addCreationReferences(context, _controller, topicId, result.paths);
      } else if (result.text case final text?) {
        _dismissEnhancement();
        final value = _prompt.value;
        final selection = value.selection;
        final start = selection.isValid ? selection.start : value.text.length;
        final end = selection.isValid ? selection.end : value.text.length;
        final next = value.text.replaceRange(start, end, text);
        _prompt.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: start + text.length),
        );
        _controller.updatePrompt(topicId, next);
      }
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      showAppSnackBar(
        context,
        type: NotificationType.error,
        message:
            error is MediaFailure &&
                error.kind == MediaFailureKind.referenceTooLarge
            ? l10n.creationReferenceTooLarge(
                RequestBudget.defaultSingleImageBytes ~/ RequestBudget.mib,
              )
            : l10n.creationActionFailed,
      );
    }
  }

  void _discardEnhancement() {
    if (_enhancement case final pending?) {
      ChatApiService.cancelRequest(pending.requestId);
      _enhancement = null;
    }
  }

  void _dismissEnhancement() {
    if (_enhancement != null) setState(_discardEnhancement);
  }

  bool _matchesEnhancement(_Enhancement value, MediaCreationController media) =>
      value.mode == media.mode &&
      value.original == media.draftFor(widget.topicId).prompt &&
      value.modelKey ==
          media.settings.creationModelKey(CreationModelSlot.promptEnhance) &&
      value.template == media.settings.promptEnhancePrompt &&
      (value.references == null ||
          listEquals(
            value.references,
            media.enhancementReferencePaths(widget.topicId),
          ));

  Future<void> _enhance({bool again = false}) async {
    final media = _controller;
    final l10n = AppLocalizations.of(context)!;
    final original = media.draftFor(widget.topicId).prompt;
    if (original.trim().isEmpty) return;
    final selected = resolvePromptEnhancementModel(media.settings);
    if (selected == null) {
      showAppSnackBar(
        context,
        type: NotificationType.warning,
        message: l10n.creationEnhanceNeedsModel,
        duration: const Duration(seconds: 6),
        actionLabel: l10n.creationDefaultEnhance,
        onAction: () {
          if (!mounted) return;
          if (widget.desktop) {
            DesktopSettingsNavigationBus.instance.openDefaultModel();
          } else {
            Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => SettingsSearchTarget(
                  label: l10n.creationDefaultEnhance,
                  child: const DefaultModelPage(),
                ),
              ),
            );
          }
        },
      );
      return;
    }
    if (!widget.desktop) _focus.unfocus();
    final _Enhancement request = (
      requestId: const Uuid().v4(),
      original: original,
      mode: media.mode,
      modelKey: media.settings.creationModelKey(
        CreationModelSlot.promptEnhance,
      ),
      template: media.settings.promptEnhancePrompt,
      references: selected.spec.supportsImageInput
          ? media.enhancementReferencePaths(widget.topicId)
          : null,
      modelName: selected.spec.displayName,
      spans: null,
      rewrite: null,
    );
    setState(() {
      _discardEnhancement();
      _enhancement = request;
    });
    bool current() =>
        mounted &&
        _enhancement?.requestId == request.requestId &&
        _matchesEnhancement(request, media);
    try {
      final rewrite = await CreationPromptEnhancer.rewrite(
        provider: selected.provider,
        model: selected.spec,
        original: request.original,
        template: request.template,
        references: request.references ?? const [],
        requestId: request.requestId,
        again: again,
      );
      if (!current()) return;
      if (rewrite.isEmpty) throw StateError('Empty rewritten prompt');
      final spans = await CreationPromptEnhancer.diff(
        request.original,
        rewrite,
      );
      if (!current()) return;
      setState(
        () => _enhancement = (
          requestId: request.requestId,
          original: request.original,
          mode: request.mode,
          modelKey: request.modelKey,
          template: request.template,
          references: request.references,
          modelName: request.modelName,
          spans: spans,
          rewrite: rewrite,
        ),
      );
    } catch (_) {
      if (!mounted || !current()) return;
      _dismissEnhancement();
      showAppSnackBar(
        context,
        type: NotificationType.error,
        message: l10n.creationActionFailed,
      );
    }
  }

  void _applyEnhancement() {
    final result = _enhancement;
    final rewrite = result?.rewrite;
    if (result == null ||
        rewrite == null ||
        !_matchesEnhancement(result, _controller)) {
      return;
    }
    _controller.updatePrompt(widget.topicId, rewrite);
    _prompt.value = TextEditingValue(
      text: rewrite,
      selection: TextSelection.collapsed(offset: rewrite.length),
    );
    _dismissEnhancement();
  }

  KeyEventResult _handleDesktopKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final composing = _prompt.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final modified = keyboard.isControlPressed || keyboard.isMetaPressed;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyV && modified) {
      unawaited(_paste());
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    final ctrlEnter =
        _controller.settings.desktopSendShortcut ==
        DesktopSendShortcut.ctrlEnter;
    if (ctrlEnter ? modified : !modified && !keyboard.isShiftPressed) {
      unawaited(_send());
    } else {
      final value = _prompt.value;
      final selection = value.selection;
      final start = selection.isValid ? selection.start : value.text.length;
      final end = selection.isValid ? selection.end : value.text.length;
      final text = value.text.replaceRange(start, end, '\n');
      _dismissEnhancement();
      _prompt.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: start + 1),
      );
      _controller.updatePrompt(widget.topicId, text);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final model = state.model;
    final video = state.mode == MediaMode.video;
    final draftPrompt = state.draftFor(widget.topicId).prompt;
    if (draftPrompt != _prompt.text) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final text = _controller.draftFor(widget.topicId).prompt;
        if (_prompt.text != text) {
          _prompt.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        }
      });
    }
    final references = state.imageReferences(widget.topicId);
    final frames = state.showsFrames(widget.topicId);
    final caps = model?.capabilities;
    final videos = video && !frames
        ? state.videoReferences(widget.topicId)
        : const <MediaReference>[];
    final videoLimits = caps?.videoReferences;
    final videoError = state.videoReferenceError(widget.topicId);
    final layers = state.layersFor(widget.topicId);
    final countLabel = layers == null
        ? l10n.creationImagesCount(state.count)
        : l10n.creationSplitLayers;
    final videoFrames = state.addsImagesAsFrames(widget.topicId);
    final aspectRatio = state.ratioFor(widget.topicId);
    final selectedDuration = state.durationFor(widget.topicId);
    final hint = model == null
        ? l10n.creationNoModelPlaceholder
        : layers != null
        ? l10n.creationLayerPrompt
        : caps?.acceptsPrompt == false
        ? l10n.creationOptionalTitle
        : caps?.requiresPrompt == false
        ? l10n.falOptionalPrompt
        : switch ((state.mode, widget.desktop && widget.topicId == null)) {
            (MediaMode.image, true) => l10n.creationNewImagePrompt,
            (MediaMode.image, false) => l10n.creationImagePrompt,
            (MediaMode.video, true) => l10n.creationNewVideoPrompt,
            (MediaMode.video, false) => l10n.creationVideoPrompt,
          };
    if (_enhancement case final value?
        when !_matchesEnhancement(value, state)) {
      _discardEnhancement();
    }
    final enhancement = _enhancement;
    final limit = state.referenceLimitFor(widget.topicId);
    final radius = BorderRadius.circular(widget.desktop ? 28 : 26);
    final unavailable =
        model == null &&
        state.modelsFor(video ? MediaMode.image : MediaMode.video).isEmpty;
    return ExcludeFocus(
      excluding: unavailable,
      child: IgnorePointer(
        ignoring: unavailable,
        child: Opacity(
          opacity: unavailable ? .6 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: cs.shadow.withValues(alpha: .07),
                    offset: const Offset(0, 8),
                    blurRadius: 28,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      color: context.appColors.surfaceCard.withValues(
                        alpha: .93,
                      ),
                      border: Border.all(
                        color: cs.onSurface.withValues(
                          alpha: cs.brightness == Brightness.dark ? .14 : .11,
                        ),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact =
                            !widget.desktop || constraints.maxWidth < 650;
                        final buttonSize = widget.desktop ? 34.0 : 36.0;
                        final fontSize = widget.desktop ? 15.0 : 16.0;
                        final lineHeight = 24 / fontSize;
                        final scaledLineHeight =
                            MediaQuery.textScalerOf(context).scale(fontSize) *
                            lineHeight;
                        final actionRowHeight =
                            buttonSize +
                            (scaledLineHeight - 24).clamp(0.0, double.infinity);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (enhancement != null)
                              CreationEnhancementPanel(
                                key: ValueKey(enhancement.requestId),
                                desktop: widget.desktop,
                                original: enhancement.original,
                                modelName: enhancement.modelName,
                                spans: enhancement.spans,
                                onClose: _dismissEnhancement,
                                onAgain: () => _enhance(again: true),
                                onApply: _applyEnhancement,
                              ),
                            if (!frames &&
                                (references.isNotEmpty || videos.isNotEmpty))
                              _ReferenceStrip(
                                desktop: widget.desktop,
                                video: video,
                                references: references,
                                videos: videos,
                                videoLimits: videoLimits,
                                videoError: videoError,
                                limit: limit,
                                model:
                                    model?.spec.displayName ??
                                    l10n.creationSelectModel,
                                onRemove: (ref) =>
                                    state.removeReference(widget.topicId, ref),
                                onAdd: (anchor) => _pickReferences(anchor),
                              ),
                            if (frames && caps != null)
                              _VideoFrames(
                                desktop: widget.desktop,
                                topicId: widget.topicId,
                                capabilities: caps,
                                onPick: (anchor, role) =>
                                    _pickReferences(anchor, role: role),
                              ),
                            Padding(
                              padding: EdgeInsetsDirectional.fromSTEB(
                                widget.desktop ? 20 : 18,
                                10,
                                10,
                                2,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Focus(
                                      canRequestFocus: false,
                                      onKeyEvent: widget.desktop
                                          ? _handleDesktopKey
                                          : null,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minHeight: buttonSize,
                                        ),
                                        child: PlainTextInput(
                                          controller: _prompt,
                                          singleLinePlaceholder: true,
                                          focusNode: _focus,
                                          enabled: model != null,
                                          minLines: 1,
                                          maxLines: 6,
                                          style: TextStyle(
                                            fontSize: fontSize,
                                            height: lineHeight,
                                          ),
                                          placeholder: hint,
                                          padding: EdgeInsets.symmetric(
                                            vertical: (buttonSize - 24) / 2,
                                          ),
                                          textCapitalization:
                                              TextCapitalization.sentences,
                                          onChanged: (value) {
                                            _dismissEnhancement();
                                            state.updatePrompt(
                                              widget.topicId,
                                              value,
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: actionRowHeight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ValueListenableBuilder(
                                          valueListenable: _prompt,
                                          builder: (context, value, _) =>
                                              IosIconButton(
                                                icon: Lucide.WandSparkles,
                                                size: widget.desktop ? 16 : 17,
                                                visualSize: widget.desktop
                                                    ? 27
                                                    : 30,
                                                color: cs.onSurfaceVariant,
                                                tooltip: l10n.creationEnhance,
                                                minSize: buttonSize,
                                                padding: EdgeInsets.zero,
                                                enabled:
                                                    model != null &&
                                                    value.text
                                                        .trim()
                                                        .isNotEmpty,
                                                onTap: () => _enhance(),
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        ValueListenableBuilder(
                                          valueListenable: _prompt,
                                          builder: (context, value, _) {
                                            final enabled =
                                                (value.text.trim().isNotEmpty ||
                                                    layers != null ||
                                                    caps?.requiresPrompt ==
                                                        false) &&
                                                state.canSubmit(widget.topicId);
                                            return IosCardPress(
                                              focusable: true,
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                              baseColor: enabled
                                                  ? cs.primary
                                                  : context
                                                        .appColors
                                                        .surfaceFill,
                                              onTap: enabled ? _send : null,
                                              child: Tooltip(
                                                message: l10n.creationGenerate,
                                                child: SizedBox.square(
                                                  dimension: buttonSize,
                                                  child: Icon(
                                                    Lucide.ArrowUp,
                                                    size: 19,
                                                    color: enabled
                                                        ? cs.onPrimary
                                                        : cs.onSurfaceVariant,
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: EdgeInsetsDirectional.fromSTEB(
                                widget.desktop ? 12 : 10,
                                widget.desktop ? 6 : 4,
                                10,
                                10,
                              ),
                              child: Row(
                                children: [
                                  Builder(
                                    builder: (anchor) => IosIconButton(
                                      icon: LucideIcons.imagePlus,
                                      size: 17,
                                      minSize: 30,
                                      tooltip:
                                          videoLimits != null && !videoFrames
                                          ? l10n.creationAddMedia
                                          : l10n.creationAddReference,
                                      enabled: videoFrames
                                          ? caps?.frameRoles.isNotEmpty == true
                                          : references.length < limit ||
                                                videos.length <
                                                    (videoLimits?.count ?? 0),
                                      onTap: () => _pickReferences(
                                        anchor,
                                        role: state.nextImageFrame(
                                          widget.topicId,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  SizedBox(
                                    width: compact ? 64 : 132,
                                    child: SlidingSegmentedTabs(
                                      height: 30,
                                      compact: true,
                                      iconOnly: compact,

                                      index: state.mode.index,
                                      tabs: [
                                        SegmentedTab(
                                          label: l10n.creationImage,
                                          icon: Lucide.Image,
                                        ),
                                        SegmentedTab(
                                          label: l10n.creationVideo,
                                          icon: LucideIcons.video,
                                        ),
                                      ],
                                      onChanged: (index) => state.setMode(
                                        MediaMode.values[index],
                                      ),
                                    ),
                                  ),
                                  if (!compact)
                                    Container(
                                      height: 16,
                                      width: 1,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      color: cs.onSurface.withValues(
                                        alpha: .11,
                                      ),
                                    ),
                                  const SizedBox(width: 2),
                                  Flexible(
                                    child: _ComposerChip(
                                      label:
                                          model?.spec.displayName ??
                                          l10n.creationNoSelectableModels,
                                      strong: true,
                                      maxWidth: 190,
                                      leading: model == null
                                          ? null
                                          : CurrentModelIcon(
                                              providerKey: model.provider.id,
                                              modelId: model.spec.id,
                                              withBackground: false,
                                              iconScale: 1,
                                              size: 16,
                                            ),
                                      trailing: model == null
                                          ? null
                                          : Lucide.ChevronDown,
                                      onTap: model == null
                                          ? null
                                          : (anchor) => _showPicker(
                                              anchor,
                                              width: 340,
                                              scroll: false,
                                              title: video
                                                  ? l10n.creationVideoModels
                                                  : l10n.creationImageModels,
                                              content: (close) => _ModelOptions(
                                                desktop: widget.desktop,
                                                onSelected: (value) {
                                                  state.selectModel(value);
                                                  close();
                                                },
                                              ),
                                            ),
                                    ),
                                  ),
                                  if (model != null) ...[
                                    if (compact)
                                      _ComposerChip(
                                        maxWidth: (constraints.maxWidth - 170)
                                            .clamp(80.0, 300.0),
                                        label: [
                                          aspectRatio == 'auto'
                                              ? l10n.creationAuto
                                              : aspectRatio,
                                          if (!video) countLabel,
                                          if (selectedDuration
                                              case final int duration
                                              when video)
                                            creationDurationLabel(
                                              l10n,
                                              duration,
                                            ),
                                        ].join(' · '),
                                        leading: const Icon(
                                          Lucide.SlidersHorizontal,
                                          size: 15,
                                        ),
                                        trailing: frames
                                            ? LucideIcons.film
                                            : null,
                                        onTap: (anchor) => _showPicker(
                                          anchor,
                                          width: 320,
                                          title:
                                              '${l10n.creationParameters} · ${model.spec.displayName}',
                                          content: (_) => _ParameterOptions(
                                            ratio: true,
                                            count: !video,
                                            duration: video,
                                            resolution: video,
                                            frames: video,
                                            advanced: true,
                                            topicId: widget.topicId,
                                          ),
                                        ),
                                      )
                                    else ...[
                                      _ComposerChip(
                                        maxWidth: 84,
                                        label: aspectRatio == 'auto'
                                            ? l10n.creationAuto
                                            : aspectRatio,
                                        leading: CreationRatioGlyph(
                                          aspectRatio,
                                          size: 14,
                                        ),
                                        onTap:
                                            state.framesLockRatio(
                                              widget.topicId,
                                            )
                                            ? null
                                            : (anchor) => _showPicker(
                                                anchor,
                                                width: 300,
                                                title: l10n.creationAspectRatio,
                                                content: (close) =>
                                                    _ParameterOptions(
                                                      ratio: true,
                                                      topicId: widget.topicId,
                                                      afterRatio: close,
                                                    ),
                                              ),
                                      ),
                                      if (selectedDuration
                                          case final int duration when video)
                                        _ComposerChip(
                                          maxWidth: 96,
                                          label: creationDurationLabel(
                                            l10n,
                                            duration,
                                          ),
                                          leading: const Icon(
                                            Lucide.Timer,
                                            size: 15,
                                          ),
                                          onTap: (anchor) => _showPicker(
                                            anchor,
                                            width: 280,
                                            title: l10n.creationDuration,
                                            content: (_) => _ParameterOptions(
                                              duration: true,
                                              resolution: true,
                                              topicId: widget.topicId,
                                            ),
                                          ),
                                        ),
                                      if (state.resolutionFor(widget.topicId)
                                          case final String resolution
                                          when video)
                                        _ComposerChip(
                                          maxWidth: 72,
                                          label: resolution,
                                          onTap: (anchor) => _showPicker(
                                            anchor,
                                            width: 280,
                                            title: l10n.creationResolution,
                                            content: (_) => _ParameterOptions(
                                              resolution: true,
                                              duration: true,
                                              topicId: widget.topicId,
                                            ),
                                          ),
                                        ),
                                      if (video &&
                                          caps != null &&
                                          caps.usesReferences &&
                                          caps.frameRoles.isNotEmpty)
                                        _VideoImageUse(
                                          topicId: widget.topicId,
                                          inToolbar: true,
                                        )
                                      else if (video &&
                                          caps?.frameRoles.isNotEmpty == true)
                                        _FrameToggle(
                                          label:
                                              caps!.frameRoles.contains(
                                                MediaReferenceRole.lastFrame,
                                              )
                                              ? l10n.creationFirstLastFrame
                                              : l10n.creationFirstFrame,
                                          selected: frames,
                                          onTap: caps.requiresFirstFrame
                                              ? null
                                              : () => state.showFrames(
                                                  widget.topicId,
                                                  !frames,
                                                ),
                                        ),
                                      if (!video)
                                        _ComposerChip(
                                          maxWidth: 100,
                                          label: countLabel,
                                          leading: const Icon(
                                            LucideIcons.images,
                                            size: 15,
                                          ),
                                          onTap: (anchor) => _showPicker(
                                            anchor,
                                            width: 304,
                                            title: l10n.creationCountLabel,
                                            content: (_) => _ParameterOptions(
                                              count: true,
                                              topicId: widget.topicId,
                                            ),
                                          ),
                                        ),
                                      _ComposerChip(
                                        maxWidth: 109,
                                        label: l10n.creationMoreOptions,
                                        leading: const Icon(
                                          Lucide.SlidersHorizontal,
                                          size: 14,
                                        ),
                                        onTap: (anchor) => _showPicker(
                                          anchor,
                                          width: 360,
                                          title: l10n.creationMoreOptions,
                                          content: (_) => ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxHeight:
                                                  (MediaQuery.sizeOf(
                                                            context,
                                                          ).height -
                                                          144)
                                                      .clamp(160.0, 500.0),
                                            ),
                                            child: SingleChildScrollView(
                                              child: CreationAdvancedOptions(
                                                topicId: widget.topicId,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPicker(
    BuildContext anchor, {
    required double width,
    required String title,
    required Widget Function(VoidCallback) content,
    bool scroll = true,
  }) {
    return showCreationPicker<void>(
      anchor,
      desktop: widget.desktop,
      width: width,
      scroll: scroll,
      title: title,
      builder: (context) => content(() => Navigator.of(context).pop()),
    );
  }
}

class _ComposerChip extends StatelessWidget {
  const _ComposerChip({
    required this.label,
    this.leading,
    this.trailing,
    this.strong = false,
    this.maxWidth,
    required this.onTap,
  });

  final String label;
  final Widget? leading;
  final IconData? trailing;
  final bool strong;
  final double? maxWidth;
  final ValueChanged<BuildContext>? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final chip = IosCardPress(
      focusable: true,
      baseColor: Colors.transparent,
      borderRadius: BorderRadius.circular(15),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      onTap: onTap == null ? null : () => onTap!(context),
      child: SizedBox(
        height: 30,
        child: LayoutBuilder(
          builder: (context, bounds) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null && bounds.maxWidth >= 35) ...[
                leading!,
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: strong
                        ? AppFontWeights.semibold
                        : AppFontWeights.medium,
                    color: strong ? cs.onSurface : cs.onSurfaceVariant,
                  ),
                ),
              ),
              if (trailing != null && bounds.maxWidth >= 60) ...[
                const SizedBox(width: 3),
                Icon(trailing, size: 13, color: cs.onSurfaceVariant),
              ],
            ],
          ),
        ),
      ),
    );
    return maxWidth == null
        ? chip
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth!),
            child: chip,
          );
  }
}

class _ModelOptions extends StatefulWidget {
  const _ModelOptions({required this.onSelected, required this.desktop});
  final bool desktop;
  final ValueChanged<MediaModelChoice> onSelected;

  @override
  State<_ModelOptions> createState() => _ModelOptionsState();
}

class _ModelOptionsState extends State<_ModelOptions> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final groups = <String, List<MediaModelChoice>>{};
    final models = state.models;
    for (final model in models) {
      final search =
          '${model.provider.name} ${model.spec.displayName} ${model.spec.id}'
              .toLowerCase();
      if (search.contains(_query)) {
        (groups[model.provider.id] ??= []).add(model);
      }
    }
    final rows = [
      for (final group in groups.values) ...[
        (model: group.first, heading: true),
        for (final model in group) (model: model, heading: false),
      ],
    ];
    final selectedKey = state.model?.key;
    // Keep the search box in place while filtering a long mobile catalog.
    final fillHeight = !widget.desktop && models.length >= 8;
    return Column(
      mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreationSearchBox(
          hint: l10n.creationSearchModels,
          mobile: !widget.desktop,
          autofocus: widget.desktop,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              l10n.providerDetailPageNoModelsTitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
          ),
        if (groups.isNotEmpty)
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: widget.desktop ? 320 : double.infinity,
              ),
              child: ListView.builder(
                primary: false,
                padding: EdgeInsets.zero,
                shrinkWrap: !fillHeight,
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final model = row.model;
                  if (row.heading) {
                    return Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 5),
                      child: Text(
                        [
                          model.provider.name,
                          if (model.provider.isOAuth)
                            l10n.creationSubscriptionLogin,
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: .42),
                        ),
                      ),
                    );
                  }
                  final option = Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: IosCardPress(
                      onTap: () => widget.onSelected(model),
                      onLongPress: widget.desktop
                          ? null
                          : () => showModelSpecEditPage(
                              context,
                              providerKey: model.provider.id,
                              modelKey: model.spec.id,
                            ),
                      focusable: true,
                      baseColor: selectedKey == model.key
                          ? cs.primary.withValues(
                              alpha: cs.brightness == Brightness.dark
                                  ? .16
                                  : .12,
                            )
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      child: Row(
                        children: [
                          CurrentModelIcon(
                            providerKey: model.provider.id,
                            modelId: model.spec.id,
                            withBackground: false,
                            iconScale: .85,
                            size: 26,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        model.spec.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (model.spec.type == ModelType.chat)
                                      Padding(
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                              start: 5,
                                            ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color:
                                                context.appColors.surfaceFill,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 2,
                                            ),
                                            child: Text(
                                              l10n.creationChatModelBadge,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Text(
                                  [
                                    if (model.spec.displayName != model.spec.id)
                                      model.spec.id,
                                    if (model.provider.isOAuth)
                                      l10n.creationSubscriptionLogin,
                                    if (state.mode == MediaMode.video) ...[
                                      if (model
                                          .capabilities
                                          .durations
                                          .isNotEmpty)
                                        _durationSummary(
                                          model.capabilities.durations,
                                          l10n,
                                        ),
                                      if (model.capabilities.videoReferences
                                          case final limits?)
                                        l10n.creationVideoLimit(
                                          limits.count,
                                          limits.seconds,
                                        ),
                                      if (model
                                          .capabilities
                                          .usesReferenceImages)
                                        l10n.creationModelReferenceLimit(
                                          model.capabilities.maxReferenceImages,
                                        )
                                      else if (model
                                          .capabilities
                                          .frameRoles
                                          .isEmpty)
                                        l10n.creationTextOnlyVideo,
                                    ] else
                                      model.capabilities.maxReferences > 0
                                          ? l10n.creationModelReferenceLimit(
                                              model.capabilities
                                                  .referenceLimits(
                                                    selectedKey == model.key
                                                        ? state.parameters
                                                        : const {},
                                                  )
                                                  .max,
                                            )
                                          : l10n.creationTextOnlyImage,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selectedKey == model.key)
                            Icon(Lucide.Check, size: 16, color: cs.primary),
                        ],
                      ),
                    ),
                  );
                  return widget.desktop
                      ? GestureDetector(
                          onSecondaryTap: () => showDesktopModelSpecEditDialog(
                            context,
                            providerKey: model.provider.id,
                            modelKey: model.spec.id,
                          ),
                          child: option,
                        )
                      : option;
                },
              ),
            ),
          ),
      ],
    );
  }
}

String _durationSummary(List<int> values, AppLocalizations l10n) {
  final seconds = values.where((v) => v > 0).toList();
  final consecutive =
      seconds.length > 3 &&
      seconds.indexed.every((entry) => entry.$2 == seconds.first + entry.$1);
  return [
    if (values.contains(-1)) l10n.creationAuto,
    if (consecutive)
      '${l10n.creationDurationSeconds(seconds.first)}–${l10n.creationDurationSeconds(seconds.last)}'
    else
      ...seconds.map(l10n.creationDurationSeconds),
  ].join(' / ');
}

class _ParameterOptions extends StatelessWidget {
  const _ParameterOptions({
    this.ratio = false,
    this.count = false,
    this.duration = false,
    this.resolution = false,
    this.frames = false,
    this.advanced = false,
    this.topicId,
    this.afterRatio,
  });

  final bool ratio, count, duration, resolution, frames, advanced;
  final VoidCallback? afterRatio;
  final String? topicId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final caps = state.model?.capabilities;
    final ratios = state.ratiosFor(topicId);
    final locked = state.framesLockRatio(topicId);
    final durations = state.durationsFor(topicId);
    final selectedDuration = state.durationFor(topicId);
    final resolutions = state.resolutionsFor(topicId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ratio && ratios.isNotEmpty) ...[
          if (advanced) ...[
            Text(l10n.creationAspectRatio),
            const SizedBox(height: 6),
          ],
          CreationRatioGrid(
            values: locked
                ? {
                    'auto',
                    ...caps!.ratiosFor(state.resolutionFor(topicId)),
                  }.toList()
                : ratios,
            readOnly: locked,
            selected: state.ratioFor(topicId),
            onChanged: (ratio) {
              state.selectRatio(ratio);
              afterRatio?.call();
            },
          ),
        ],
        if (ratio && count) const SizedBox(height: 12),
        if (count) _ImageCountOptions(topicId: topicId, showLabel: advanced),
        if (duration && durations.isNotEmpty) ...[
          if (ratio) const SizedBox(height: 12),
          Text(l10n.creationDuration),
          const SizedBox(height: 6),
          if (durations.length > 6)
            Row(
              children: [
                Expanded(
                  child: CreationSlider(
                    label: l10n.creationDuration,
                    formatValue: (index) =>
                        creationDurationLabel(l10n, durations[index.round()]),
                    value: durations.indexOf(selectedDuration!).toDouble(),
                    max: (durations.length - 1).toDouble(),
                    divisions: durations.length - 1,
                    onChanged: (index) =>
                        state.selectDuration(durations[index.round()]),
                  ),
                ),
                const SizedBox(width: 8),
                Text(creationDurationLabel(l10n, selectedDuration)),
              ],
            )
          else
            SlidingSegmentedTabs(
              fitLabels: true,
              height: 36,

              tabs: [
                for (final value in durations)
                  SegmentedTab(label: creationDurationLabel(l10n, value)),
              ],
              index: durations.indexOf(selectedDuration!),
              onChanged: (index) => state.selectDuration(durations[index]),
            ),
        ],
        if (resolution && resolutions.isNotEmpty) ...[
          if (ratio || duration) const SizedBox(height: 12),
          Text(l10n.creationResolution),
          const SizedBox(height: 6),
          SlidingSegmentedTabs(
            height: 36,
            fitLabels: true,
            tabs: [for (final value in resolutions) SegmentedTab(label: value)],
            index: resolutions.indexOf(state.resolutionFor(topicId)!),
            onChanged: (index) => state.selectResolution(resolutions[index]),
          ),
        ],
        if (frames && caps != null && caps.frameRoles.isNotEmpty) ...[
          const SizedBox(height: 12),
          if (caps.usesReferences) ...[
            Text(
              caps.videoReferences == null
                  ? l10n.creationImageUse
                  : l10n.creationMediaUse,
            ),
            const SizedBox(height: 6),
            _VideoImageUse(topicId: topicId),
          ] else
            Row(
              children: [
                Expanded(
                  child: Text(
                    caps.frameRoles.contains(MediaReferenceRole.lastFrame)
                        ? l10n.creationFirstLastFrame
                        : l10n.creationFirstFrame,
                  ),
                ),
                IosSwitch(
                  value: state.showsFrames(topicId),
                  onChanged: caps.requiresFirstFrame
                      ? null
                      : (enabled) => state.showFrames(topicId, enabled),
                  width: 40,
                  height: 24,
                  animationDuration: handoffDuration(context, 220),
                  animationCurve: handoffCurve,
                ),
              ],
            ),
        ],
        if (advanced) ...[
          const SizedBox(height: 20),
          CreationAdvancedOptions(topicId: topicId),
        ],
      ],
    );
  }
}

class _ImageCountOptions extends StatefulWidget {
  const _ImageCountOptions({this.topicId, required this.showLabel});
  final bool showLabel;

  final String? topicId;

  @override
  State<_ImageCountOptions> createState() => _ImageCountOptionsState();
}

class _ImageCountOptionsState extends State<_ImageCountOptions> {
  bool _custom = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final count = state.count;
    final custom = _custom || count > 4;
    final model = state.model;
    final layers = state.layersFor(widget.topicId);
    final counts = model?.capabilities.layerCounts ?? const <String>[];
    final max = state.requestLimitFor(widget.topicId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showLabel) ...[
          Text(l10n.creationCountLabel),
          const SizedBox(height: 6),
        ],
        if (model?.capabilities.supportsLayers == true) ...[
          SlidingSegmentedTabs(
            height: 36,
            fitLabels: true,
            tabs: [
              SegmentedTab(label: l10n.creationGenerate),
              SegmentedTab(label: l10n.creationSplitLayers),
            ],
            index: layers == null ? 0 : 1,
            onChanged: (i) =>
                state.selectLayers(widget.topicId, i == 0 ? null : 'auto'),
          ),
          const SizedBox(height: 10),
        ],
        if (layers != null) ...[
          Text(l10n.creationLayerCount),
          const SizedBox(height: 6),
          SlidingSegmentedTabs(
            height: 36,
            fitLabels: true,
            tabs: [
              for (final value in counts)
                SegmentedTab(
                  label: value == 'auto' ? l10n.creationAuto : value,
                ),
            ],
            index: counts.indexOf(layers),
            onChanged: (i) => state.selectLayers(widget.topicId, counts[i]),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.creationLayerHelp,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ] else ...[
          SlidingSegmentedTabs(
            fitLabels: true,
            height: 36,

            tabs: [
              for (var i = 1; i <= 4; i++) SegmentedTab(label: '$i'),
              SegmentedTab(label: l10n.creationCustomCount),
            ],
            index: custom ? 4 : count - 1,
            onChanged: (index) {
              setState(() => _custom = index == 4);
              if (index != 4) state.selectCount(index + 1);
            },
          ),
          if (custom)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: CreationLabeledActions(
                  label: Text(
                    l10n.creationCustomCountLabel,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  actions: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceCard,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IosIconButton(
                              icon: Lucide.Minus,
                              size: 14,
                              minSize: 32,
                              enabled: count > 1,
                              tooltip: l10n.genuiDecrease(
                                l10n.creationCountLabel,
                              ),
                              onTap: count > 1
                                  ? () => state.selectCount(count - 1)
                                  : null,
                            ),
                            _CountInput(
                              value: count,
                              onChanged: state.selectCount,
                              label: l10n.creationCountLabel,
                            ),
                            IosIconButton(
                              icon: Lucide.Plus,
                              size: 14,
                              minSize: 32,
                              enabled: count < 16,
                              tooltip: l10n.genuiIncrease(
                                l10n.creationCountLabel,
                              ),
                              onTap: count < 16
                                  ? () => state.selectCount(count + 1)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        l10n.creationCustomCountMaximum,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (model != null && max > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                model.capabilities.variableImageCount
                    ? l10n.creationGeminiCountHelp
                    : count <= max
                    ? '${model.spec.displayName} · ${l10n.creationMaxPerRequest} ${l10n.creationImagesCount(max)}'
                    : l10n.creationRequestSplit(
                        model.spec.displayName,
                        max,
                        (count / max).ceil(),
                      ),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _CountInput extends StatefulWidget {
  const _CountInput({
    required this.value,
    required this.onChanged,
    required this.label,
  });
  final int value;
  final ValueChanged<int> onChanged;
  final String label;
  @override
  State<_CountInput> createState() => _CountInputState();
}

class _CountInputState extends State<_CountInput> {
  late final _text = TextEditingController(text: widget.value.toString());
  void _write(int value) {
    final text = value.toString();
    if (_text.text != text) {
      _text.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void didUpdateWidget(_CountInput old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _write(widget.value);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 32,
    child: Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (!focused) _write(widget.value);
      },
      child: Semantics(
        label: widget.label,
        child: PlainTextInput(
          controller: _text,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          onChanged: (entry) {
            final value = int.tryParse(entry);
            if (value == null) return;
            final bounded = value.clamp(1, 16);
            widget.onChanged(bounded);
            if (value != bounded) _write(bounded);
          },
        ),
      ),
    ),
  );
}

class _ReferenceStrip extends StatefulWidget {
  const _ReferenceStrip({
    required this.desktop,
    required this.video,
    required this.references,
    required this.videos,
    required this.videoLimits,
    required this.videoError,
    required this.limit,
    required this.model,
    required this.onRemove,
    required this.onAdd,
  });
  final bool desktop, video;
  final List<MediaReference> references, videos;
  final VideoReferenceLimits? videoLimits;
  final VideoReferenceError? videoError;
  final int limit;
  final String model;
  final ValueChanged<MediaReference> onRemove;
  final ValueChanged<BuildContext> onAdd;
  @override
  State<_ReferenceStrip> createState() => _ReferenceStripState();
}

class _ReferenceStripState extends State<_ReferenceStrip> {
  bool _expanded = false;

  @override
  void didUpdateWidget(_ReferenceStrip old) {
    super.didUpdateWidget(old);
    if (old.limit != widget.limit || old.model != widget.model) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final references = widget.references;
    final limit = widget.limit;
    final desktop = widget.desktop;
    final left = limit - references.length;
    final unavailable = limit == 0 && references.isNotEmpty;
    final over = widget.video && left < 0;
    final videoLimits = widget.videoLimits;
    final videoError = widget.videoError;
    final style = TextStyle(
      fontSize: 11.5,
      height: 1.4,
      color: unavailable || over || videoError != null
          ? context.appColors.warning
          : cs.onSurface.withValues(alpha: .42),
    );
    Widget tile(int i) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: _ReferenceTile(
        key: ValueKey(references[i].path),
        references: references,
        index: i,
        desktop: desktop,
        unavailable: unavailable || widget.video && i >= limit,
        onRemove: () => widget.onRemove(references[i]),
      ),
    );
    Widget more(int count, {bool dim = false}) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: IosCardPress(
        focusable: true,
        baseColor: context.appColors.surfaceFill,
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _expanded = true),
        child: SizedBox.square(
          dimension: 56,
          child: Center(
            child: Text(
              '+$count',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant.withValues(alpha: dim ? .45 : 1),
              ),
            ),
          ),
        ),
      ),
    );
    final visible = desktop
        ? 6
        : left <= 3
        ? 2
        : 3;
    final count = references.length;
    final tiles = <Widget>[];
    if (!widget.video || _expanded || unavailable || count <= visible) {
      for (var i = 0; i < count; i++) {
        tiles.add(tile(i));
      }
    } else if (over) {
      final start = (limit - (desktop ? 3 : 1)).clamp(0, limit);
      if (start > 0) tiles.add(more(start));
      for (var i = start; i < limit; i++) {
        tiles.add(tile(i));
      }
      if (desktop && count - limit <= 3) {
        for (var i = limit; i < count; i++) {
          tiles.add(tile(i));
        }
      } else {
        tiles.add(more(count - limit, dim: true));
      }
    } else {
      for (var i = 0; i < visible - 1; i++) {
        tiles.add(tile(i));
      }
      tiles.add(more(count - visible + 1));
    }
    final summary = switch (true) {
      _ when videoError != null => videoReferenceErrorMessage(
        l10n,
        videoError,
        videoLimits,
      ),
      _ when unavailable => l10n.creationReferenceUnsupported(widget.model),
      _ when over => l10n.creationReferenceLimitReached(limit),
      _ when videoLimits != null => l10n.creationVideoLimit(
        videoLimits.count,
        videoLimits.seconds,
      ),
      _ when !widget.video || left == 0 => l10n.creationReferenceSummary(
        count,
        limit,
      ),
      _ when left <= 3 => l10n.creationReferenceSlotsAvailable(left),
      _ => l10n.creationReferenceImagesLabel,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ...tiles,
            for (final (index, ref) in widget.videos.indexed)
              Padding(
                key: ObjectKey(ref),
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: _ReferenceTile(
                  references: widget.videos,
                  index: index,
                  desktop: desktop,
                  unavailable: videoError != null,
                  onRemove: () => widget.onRemove(ref),
                ),
              ),
            if (references.length < limit ||
                widget.videos.length < (videoLimits?.count ?? 0))
              Builder(
                builder: (anchor) => CustomPaint(
                  foregroundPainter: _AddRefBorder(
                    cs.onSurface.withValues(alpha: .23),
                  ),
                  child: IosCardPress(
                    focusable: true,
                    baseColor: Colors.transparent,
                    onTap: () => widget.onAdd(anchor),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox.square(
                      dimension: 56,
                      child: Center(
                        child: Icon(
                          Lucide.Plus,
                          size: 16,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: desktop ? 240 : 165),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary, style: style),
                  const SizedBox(height: 2),
                  Text(
                    unavailable
                        ? l10n.creationReferenceIgnored
                        : videoLimits != null && count > 0
                        ? l10n.creationReferenceSummary(count, limit)
                        : widget.model,
                    style: style,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReferenceTile extends StatefulWidget {
  const _ReferenceTile({
    super.key,
    required this.references,
    required this.index,
    required this.desktop,
    required this.unavailable,
    required this.onRemove,
  });
  final List<MediaReference> references;
  final int index;
  final bool desktop, unavailable;
  final VoidCallback onRemove;
  @override
  State<_ReferenceTile> createState() => _ReferenceTileState();
}

class _ReferenceTileState extends State<_ReferenceTile> {
  bool _hover = false, _focused = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ref = widget.references[widget.index];
    final l = AppLocalizations.of(context)!;
    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(
            dimension: 56,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  button: !ref.isVideoLink,
                  label:
                      '${ref.isVideo ? l.creationReferenceVideo : l.creationReferenceImagesLabel} ${widget.index + 1}',
                  child: IosCardPress(
                    focusable: !ref.isVideoLink,
                    baseColor: Colors.transparent,
                    onTap: ref.isVideoLink
                        ? null
                        : ref.isVideo
                        ? () => previewCreationVideo(context, ref)
                        : () => ImageViewerPage(
                            images: [
                              for (final image in widget.references) image.path,
                            ],
                            initialIndex: widget.index,
                            dismissOnTap: true,
                            resolveLocalPath: SandboxPathResolver.resolveForIo,
                          ).open(context),
                    child: ref.isVideo
                        ? ReferenceVideoCover(
                            reference: ref,
                            index: widget.index + 1,
                          )
                        : CreationFileImage(ref.path, cacheWidth: 140),
                  ),
                ),
                if (widget.unavailable)
                  IgnorePointer(
                    child: ColoredBox(color: cs.surface.withValues(alpha: .55)),
                  ),
                PositionedDirectional(
                  top: 3,
                  end: 3,
                  child: CreationHoverActions(
                    visible: !widget.desktop || _hover || _focused,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black54,
                      ),
                      child: IosIconButton(
                        shape: BoxShape.circle,
                        icon: Lucide.X,
                        size: 11,
                        minSize: 18,
                        padding: EdgeInsets.zero,
                        color: Colors.white,
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).deleteButtonTooltip,
                        onTap: widget.onRemove,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddRefBorder extends CustomPainter {
  const _AddRefBorder(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.75),
          const Radius.circular(12),
        ),
      );
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (final part in path.computeMetrics()) {
      for (double i = 0; i < part.length; i += 7) {
        canvas.drawPath(part.extractPath(i, i + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_AddRefBorder old) => old.color != color;
}

class _VideoImageUse extends StatelessWidget {
  const _VideoImageUse({required this.topicId, this.inToolbar = false});
  final String? topicId;
  final bool inToolbar;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final l = AppLocalizations.of(context)!;
    final caps = state.model!.capabilities;
    final frames = state.showsFrames(topicId);
    final limits = caps.videoReferences;
    final use = limits == null ? l.creationImageUse : l.creationMediaUse;
    final videos = state.videoReferences(topicId).length;
    final retained = frames
        ? state.imageReferences(topicId).length + videos
        : caps.frameRoles
              .where((role) => state.frame(topicId, role) != null)
              .length;
    final referencesLabel = limits == null
        ? l.creationReferenceImagesLabel
        : l.creationReferenceMedia;
    final kept = frames && videos > 0
        ? l.creationKeptMedia(retained)
        : l.creationKeptImageCount(retained);
    final hasLast = caps.frameRoles.contains(MediaReferenceRole.lastFrame);
    final framesLabel = hasLast
        ? l.creationFirstLastFrame
        : l.creationFirstFrame;
    if (inToolbar) {
      final frameHint = caps.requiresLastFrame
          ? l.creationBothFramesRequired
          : hasLast
          ? l.creationFirstFrameRequired
          : l.creationFirstFrameOnly;
      return Tooltip(
        message: use,
        child: Semantics(
          button: true,
          child: _ComposerChip(
            maxWidth: 180,
            label: frames ? framesLabel : referencesLabel,
            leading: Icon(
              frames ? LucideIcons.film : LucideIcons.images,
              size: 15,
            ),
            trailing: Lucide.ChevronDown,
            onTap: (anchor) => showCreationMenu(
              anchor,
              preferAbove: true,
              items: [
                DesktopContextMenuItem(
                  groupLabel: use,
                  icon: LucideIcons.images,
                  label: referencesLabel,
                  subtitle: frames && retained > 0
                      ? kept
                      : limits != null
                      ? l.creationVideoLimit(limits.count, limits.seconds)
                      : l.creationModelReferenceLimit(
                          caps.referenceLimits(state.parameters).max,
                        ),
                  checked: !frames,
                  onTap: () => state.showFrames(topicId, false),
                ),
                DesktopContextMenuItem(
                  icon: LucideIcons.film,
                  label: framesLabel,
                  subtitle: !frames && retained > 0 ? kept : frameHint,
                  checked: frames,
                  onTap: () => state.showFrames(topicId, true),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: retained > 0 ? kept : use,
      child: SlidingSegmentedTabs(
        fitLabels: true,
        selectedForegroundColor: Theme.of(context).colorScheme.primary,
        tabs: [
          SegmentedTab(
            label: frames && retained > 0
                ? '$referencesLabel  $retained'
                : referencesLabel,
          ),
          SegmentedTab(
            label: !frames && retained > 0
                ? '$framesLabel  $retained'
                : framesLabel,
          ),
        ],
        index: frames ? 1 : 0,
        onChanged: (index) => state.showFrames(topicId, index == 1),
      ),
    );
  }
}

class _FrameToggle extends StatelessWidget {
  const _FrameToggle({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final foreground = selected ? cs.primary : cs.onSurfaceVariant;
    return Semantics(
      toggled: selected,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 158),
        child: IosCardPress(
          focusable: true,
          borderRadius: BorderRadius.circular(15),
          baseColor: selected
              ? cs.primary.withValues(alpha: .08)
              : Colors.transparent,
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.film, size: 15, color: foreground),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VideoFrames extends StatelessWidget {
  const _VideoFrames({
    required this.topicId,
    required this.desktop,
    required this.capabilities,
    required this.onPick,
  });

  final String? topicId;
  final bool desktop;
  final MediaCapabilities capabilities;
  final void Function(BuildContext, MediaReferenceRole) onPick;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MediaCreationController>();
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final hasLast = capabilities.frameRoles.contains(
      MediaReferenceRole.lastFrame,
    );
    final missingFirst =
        hasLast &&
        state.frame(topicId, MediaReferenceRole.lastFrame) != null &&
        state.frame(topicId, MediaReferenceRole.firstFrame) == null;
    final style = TextStyle(
      fontSize: 11.5,
      height: 1.4,
      color: cs.onSurface.withValues(alpha: .42),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Row(
        children: [
          for (final role in capabilities.frameRoles) ...[
            _FrameSlot(
              desktop: desktop,
              label: role == MediaReferenceRole.firstFrame
                  ? l10n.creationFirstFrame
                  : l10n.creationLastFrame,
              value: state.frame(topicId, role),
              warn: missingFirst && role == MediaReferenceRole.firstFrame,
              onPick: () => onPick(context, role),
              onRemove: () => state.setFrame(topicId, role, null),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  capabilities.requiresLastFrame
                      ? l10n.creationBothFramesRequired
                      : hasLast
                      ? l10n.creationFirstFrameRequired
                      : l10n.creationFrameModelFirstOnly(
                          state.model!.spec.displayName,
                        ),
                  style: missingFirst
                      ? style.copyWith(color: context.appColors.warning)
                      : style,
                ),
                const SizedBox(height: 2),
                Text(l10n.creationFrameSources, style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FrameSlot extends StatefulWidget {
  const _FrameSlot({
    required this.desktop,
    required this.label,
    required this.value,
    required this.warn,
    required this.onPick,
    required this.onRemove,
  });
  final bool desktop, warn;
  final String label;
  final MediaReference? value;
  final VoidCallback onPick, onRemove;
  @override
  State<_FrameSlot> createState() => _FrameSlotState();
}

class _FrameSlotState extends State<_FrameSlot> {
  bool _hover = false, _focus = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(12);
    final value = widget.value;
    final color = widget.warn
        ? context.appColors.warning
        : _hover || _focus
        ? cs.primary
        : cs.onSurface.withValues(alpha: .42);
    final remove = value != null && (!widget.desktop || _hover || _focus);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (v) => setState(() => _focus = v),
        child: SizedBox.square(
          dimension: 56,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: widget.label,
                  child: IosCardPress(
                    focusable: true,
                    borderRadius: radius,
                    baseColor: Colors.transparent,
                    onTap: widget.onPick,
                    border: Border.all(
                      color: widget.warn
                          ? context.appColors.warning
                          : _hover || _focus
                          ? cs.primary
                          : cs.onSurface.withValues(
                              alpha: value == null ? .12 : .06,
                            ),
                      width: value == null ? 1.5 : 1,
                    ),
                    child: ClipRRect(
                      borderRadius: radius,
                      child: value == null
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Lucide.Plus, size: 16, color: color),
                                const SizedBox(height: 3),
                                Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            )
                          : Stack(
                              fit: StackFit.expand,
                              children: [
                                CreationFileImage(value.path),
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    width: double.infinity,
                                    color: Colors.black.withValues(alpha: .45),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      widget.label,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              if (value != null)
                PositionedDirectional(
                  top: 3,
                  end: 3,
                  child: CreationHoverActions(
                    visible: remove,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: IosIconButton(
                        shape: BoxShape.circle,
                        icon: Lucide.X,
                        size: 11,
                        minSize: 18,
                        padding: EdgeInsets.zero,
                        color: Colors.white,
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).deleteButtonTooltip,
                        onTap: widget.onRemove,
                      ),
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
