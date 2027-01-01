part of 'provider_detail_page.dart';

class _SelectedCount extends StatelessWidget {
  const _SelectedCount({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!.storageSpaceSelectedCount(count);
    final start = text.indexOf('$count');
    return DefaultTextStyle.merge(
      style: TextStyle(
        fontSize: 16,
        height: 22 / 16,
        fontWeight: AppFontWeights.semibold,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      child: start < 0
          ? Text(text)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text.substring(0, start)),
                _number(context, count),
                Text(text.substring(start + '$count'.length)),
              ],
            ),
    );
  }
}

Widget _number(BuildContext context, int n) => _swap(
  context,
  n,
  Text(
    '$n',
    style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
  ),
  offset: 5,
  milliseconds: 180,
);

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.config,
    required this.modelId,
    required this.pattern,
    required this.selecting,
    required this.selected,
    required this.onSelectionChanged,
    required this.result,
    required this.error,
    required this.detecting,
    required this.pending,
  });
  final ProviderConfig config;
  final String modelId;
  final RegExp? pattern;
  final bool selecting, selected, detecting, pending;
  final ValueChanged<bool> onSelectionChanged;
  final bool? result;
  final String? error;

  Widget _title(BuildContext context, String name) {
    final cs = Theme.of(context).colorScheme;
    final isId = name == modelId;
    final prefix = isId ? name.lastIndexOf('/') + 1 : 0;
    final spans = <TextSpan>[];
    void add(int start, int end, bool highlighted) {
      if (end <= start) return;
      if (start < prefix && end > prefix) {
        add(start, prefix, highlighted);
        add(prefix, end, highlighted);
        return;
      }
      final text = name.substring(start, end);
      spans.add(
        TextSpan(
          text: isId
              ? text.replaceAllMapped(RegExp(r'[/\-]'), (m) => '${m[0]}\u200b')
              : text,
          style: TextStyle(
            fontWeight: start < prefix
                ? AppFontWeights.regular
                : AppFontWeights.medium,
            color: start < prefix ? _muted(context) : cs.onSurface,
            backgroundColor: highlighted
                ? context.appColors.searchHighlight
                : null,
          ),
        ),
      );
    }

    var cursor = 0;
    if (pattern case final search?) {
      for (final match in search.allMatches(name)) {
        add(cursor, match.start, false);
        add(match.start, match.end, true);
        cursor = match.end;
      }
    }
    add(cursor, name.length, false);
    return Text.rich(
      TextSpan(children: spans),
      semanticsLabel: name,
      textDirection: isId ? TextDirection.ltr : null,
      style: const TextStyle(fontSize: 14, height: 19 / 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final model = ModelSpecResolver.instance.spec(config, modelId);
    final status = detecting
        ? _spinner(context, 14)
        : pending
        ? Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                width: 1.6,
                color: cs.onSurface.withValues(alpha: .25),
              ),
            ),
          )
        : result != null
        ? Tooltip(
            message: result!
                ? l.providerDetailPageDetectSuccess
                : error ?? l.providerDetailPageDetectFailed,
            child: Icon(
              result! ? Lucide.CheckCircle : Lucide.CircleX,
              size: 16,
              color: result! ? context.appColors.success : cs.error,
            ),
          )
        : selecting
        ? const SizedBox.shrink()
        : Icon(Lucide.ChevronRight, size: 15, color: _muted(context));
    final fill = Color.alphaBlend(
      cs.primary.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? .22 : .10,
      ),
      cs.surface,
    );
    return Semantics(
      selected: selecting ? selected : null,
      button: true,
      child: IosCardPress(
        onTap: selecting
            ? () => onSelectionChanged(!selected)
            : () => showModelSpecEditPage(
                context,
                providerKey: config.id,
                modelKey: modelId,
              ),
        haptics: false,
        duration: handoffDuration(context, 140),
        baseColor: selected ? fill : cs.surface,
        borderRadius: BorderRadius.circular(12),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 7, 6, 7),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 22,
              child: _swap(
                context,
                selecting,
                selecting
                    ? IosCheckbox(
                        value: selected,
                        onChanged: onSelectionChanged,
                        size: 20,
                        hitTestSize: 22,
                        borderWidth: 1.6,
                        activeColor: cs.primary,
                        checkmarkColor: cs.onPrimary,
                        borderColor: _muted(context),
                      )
                    : CurrentModelIcon(
                        providerKey: config.id,
                        modelId: modelId,
                        size: 22,
                        iconScale: 18 / 22,
                        withBackground: false,
                      ),
                scale: .6,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _title(
                    context,
                    result == false
                        ? modelRouteLabel(config, modelId)
                        : model.displayName,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 20,
                    child: _swap(
                      context,
                      result == false,
                      result == false
                          ? Text(
                              error ?? l.providerDetailPageDetectFailed,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 20 / 12,
                                color: cs.onSurfaceVariant,
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: ModelCapsulesRow.providerList(
                                model: mediaCapsuleModel(config, model),
                                mobile: true,
                                selected: selected,
                                trailing: modelRouteTags(config, modelId),
                              ),
                            ),
                      alignment: AlignmentDirectional.centerStart,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox.square(
              dimension: 22,
              child: _swap(
                context,
                (detecting, pending, result, selecting),
                status,
                scale: .6,
                pop: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyModels extends StatelessWidget {
  const _EmptyModels({
    required this.name,
    required this.top,
    required this.fal,
    required this.onFetch,
    required this.onAdd,
  });
  final String name;
  final double top;
  final bool fal;
  final VoidCallback onFetch, onAdd;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final fill = Color.alphaBlend(
      cs.onSurface.withValues(alpha: .1),
      cs.surface,
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(40, top, 40, 120),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - top - 120).clamp(
              0,
              double.infinity,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (fal)
                const Padding(
                  padding: EdgeInsets.only(bottom: 20),
                  child: FalCatalogNotice(),
                ),
              SizedBox(
                width: 148,
                child: SectionCard(
                  radius: 18,
                  padding: const EdgeInsets.all(12),
                  shadow: [
                    BoxShadow(
                      blurRadius: 28,
                      offset: const Offset(0, 8),
                      color: cs.shadow.withValues(alpha: .07),
                    ),
                  ],
                  child: Column(
                    spacing: 10,
                    children: [
                      for (final width in [62.0, 44.0, 70.0])
                        Opacity(
                          opacity: width == 62 ? 1 : .6,
                          child: Row(
                            children: [
                              Container(
                                height: 14,
                                width: 14,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: fill,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Container(
                                height: 6,
                                width: width,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(3),
                                  color: fill,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                height: 10,
                                width: 14,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: context.appColors.surfaceFill,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                l.providerDetailPageNoModelsTitle,
                style: TextStyle(
                  fontSize: 17,
                  height: 22 / 17,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l.providerDetailEmptyHint(name),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: cs.onSurfaceVariant,
                  letterSpacing: -.15,
                ),
              ),
              const SizedBox(height: 22),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 156),
                child: _Pill(
                  icon: Lucide.Boxes,
                  label: l.modelFetchTitle,
                  primary: true,
                  inset: 22,
                  height: 44,
                  onTap: onFetch,
                ),
              ),
              const SizedBox(height: 4),
              _Pill(
                icon: Lucide.Plus,
                label: l.providerDetailManualAdd,
                plain: true,
                color: cs.onSurfaceVariant,
                onTap: onAdd,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _DockMode { main, batch, progress }

class _ModelDock extends StatelessWidget {
  const _ModelDock({
    required this.mode,
    required this.search,
    required this.focus,
    required this.searching,
    required this.onSearch,
    required this.onCancel,
    required this.onAdd,
    required this.onFetch,
    required this.stream,
    required this.onStream,
    required this.selected,
    required this.failed,
    required this.onDelete,
    required this.onDeleteFailed,
    required this.onProtocol,
    required this.onDetect,
    required this.completed,
    required this.total,
  });
  final _DockMode mode;
  final TextEditingController search;
  final FocusNode focus;
  final bool searching, stream;
  final ValueChanged<bool> onStream;
  final int selected, failed, completed, total;
  final VoidCallback? onProtocol;
  final VoidCallback onSearch,
      onCancel,
      onAdd,
      onFetch,
      onDelete,
      onDeleteFailed,
      onDetect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(26);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            blurRadius: 28,
            offset: const Offset(0, 8),
            color: cs.shadow.withValues(alpha: dark ? .4 : .07),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              color: context.appColors.surfaceCard.withValues(alpha: .93),
              borderRadius: radius,
              border: Border.all(
                color: cs.onSurface.withValues(alpha: dark ? .14 : .11),
              ),
            ),
            padding: const EdgeInsets.all(7),
            child: _swap(
              context,
              mode,
              switch (mode) {
                _DockMode.main => _main(context, l),
                _DockMode.batch => _batch(context, l),
                _DockMode.progress => _progress(context, l),
              },
              offset: 6,
              fill: true,
            ),
          ),
        ),
      ),
    );
  }

  Widget _main(BuildContext context, AppLocalizations l) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 40,
            padding: const EdgeInsetsDirectional.fromSTEB(13, 0, 6, 0),
            decoration: BoxDecoration(
              color: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(Lucide.Search, size: 17, color: _muted(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('provider-model-search'),
                    focusNode: focus,
                    controller: search,
                    textInputAction: TextInputAction.search,
                    autocorrect: false,
                    style: TextStyle(fontSize: 15, color: cs.onSurface),
                    onChanged: (_) => onSearch(),
                    decoration: InputDecoration.collapsed(
                      hintText: l.providerDetailSearch,
                      hintStyle: TextStyle(
                        fontSize: 15,
                        color: _muted(context),
                      ),
                    ),
                  ),
                ),
                if (search.text.isNotEmpty)
                  _ClearButton(
                    onTap: () {
                      search.clear();
                      focus.requestFocus();
                      onSearch();
                    },
                  ),
              ],
            ),
          ),
        ),
        _reveal(
          context,
          !searching,
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 8),
              _Pill(
                icon: Lucide.Plus,
                inset: 10.5,
                tooltip: l.providerDetailPageAddNewModelButton,
                onTap: onAdd,
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: _Pill(
                  icon: Lucide.Boxes,
                  label: l.providerDetailPageFetchModelsButton,
                  primary: true,
                  onTap: onFetch,
                ),
              ),
            ],
          ),
          axis: Axis.horizontal,
        ),
        _reveal(
          context,
          searching,
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 105),
              child: _Pill(
                label: l.providerDetailPageCancelButton,
                plain: true,
                inset: 10,
                onTap: onCancel,
              ),
            ),
          ),
          axis: Axis.horizontal,
        ),
      ],
    );
  }

  Widget _batch(BuildContext context, AppLocalizations l) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final narrow = width <= 310;
        final hasFailed = failed > 0;
        final compact =
            width <= 350 || MediaQuery.textScalerOf(context).scale(14) > 16;
        return Row(
          children: [
            const SizedBox(width: 8),
            Tooltip(
              message: l.providerDetailPageUseStreamingLabel,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onProtocol == null || !hasFailed || !compact)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 50),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l.providerDetailStream,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: AppFontWeights.medium,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  IosSwitch(
                    value: stream,
                    onChanged: onStream,
                    hitTestSize: 40,
                    semanticLabel: l.providerDetailPageUseStreamingLabel,
                  ),
                ],
              ),
            ),
            if (onProtocol != null) ...[
              const SizedBox(width: 8),
              _Pill(
                icon: LucideIcons.plug,
                inset: 10,
                tooltip: l.modelApiProtocol,
                onTap: onProtocol,
              ),
            ],
            _reveal(
              context,
              hasFailed,
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? 62 : 102),
                  child: _Pill(
                    icon: compact ? Lucide.CircleX : null,
                    color: cs.error,
                    label: compact
                        ? null
                        : l.providerDetailPageDeleteFailedDetectedModelsButton,
                    count: failed,
                    plain: true,
                    inset: 8,
                    tooltip:
                        l.providerDetailPageDeleteFailedDetectedModelsTooltip,
                    onTap: onDeleteFailed,
                  ),
                ),
              ),
              axis: Axis.horizontal,
            ),
            const SizedBox(width: 8),
            AnimatedSize(
              duration: handoffDuration(context, 260),
              curve: _easeOut,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: _Pill(
                  icon: Lucide.Trash2,
                  color: cs.error,
                  label: narrow || hasFailed
                      ? null
                      : l.providerDetailPageDeleteSelectedModelsButton,
                  tooltip: l.providerDetailPageDeleteSelectedModelsTooltip,
                  inset: narrow || hasFailed ? 11.5 : 14,
                  onTap: selected == 0 ? null : onDelete,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Pill(
                label: l.providerDetailPageBatchDetectButton,
                icon: narrow ? null : Lucide.HeartPulse,
                primary: true,
                count: selected,
                inset: 12,
                onTap: selected == 0 ? null : onDetect,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _progress(BuildContext context, AppLocalizations l) {
    return Stack(
      alignment: Alignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _spinner(context, 14),
              const SizedBox(width: 8),
              Text(
                l.providerDetailPageBatchDetecting,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$completed / $total',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 0,
          child: TweenAnimationBuilder<double>(
            duration: handoffDuration(context, 420),
            curve: const Cubic(.3, 0, .2, 1),
            tween: Tween(begin: 0, end: total == 0 ? 0 : completed / total),
            builder: (context, t, _) => LinearProgressIndicator(
              value: t,
              minHeight: 2,
              backgroundColor: context.appColors.surfaceFill,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    this.icon,
    this.label,
    this.count = 0,
    this.tooltip,
    this.color,
    this.height = 40,
    this.inset = 15,
    this.plain = false,
    this.primary = false,
    required this.onTap,
  });
  final IconData? icon;
  final String? label, tooltip;
  final Color? color;
  final int count;
  final double height, inset;
  final bool plain, primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final foreground = color ?? (primary ? cs.onPrimary : cs.onSurface);
    final button = AnimatedOpacity(
      opacity: onTap == null ? .4 : 1,
      duration: handoffDuration(context, 140),
      child: IosCardPress(
        onTap: onTap,
        pressedScale: .97,
        duration: handoffDuration(context, 140),
        baseColor: plain
            ? Colors.transparent
            : primary
            ? cs.primary
            : context.appColors.surfaceFill,
        borderRadius: BorderRadius.circular(height / 2),
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: foreground,
                fontSize: height == 44 ? 15 : 14,
                fontWeight: AppFontWeights.semibold,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (icon != null)
                    Icon(
                      icon,
                      size: icon == Lucide.Plus ? 19 : 17,
                      color: foreground,
                    ),
                  if (label != null) Text(label!),
                  if (count > 0) _number(context, count),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
