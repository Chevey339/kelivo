part of 'provider_detail_page.dart';

const _easeOut = Cubic(.16, 1, .3, 1);
const _pop = Cubic(.2, 1.3, .4, 1);
const _rowPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 10);

Color _muted(BuildContext context) {
  final theme = Theme.of(context);
  return theme.colorScheme.onSurface.withValues(
    alpha: theme.brightness == Brightness.dark ? .46 : .42,
  );
}

// Keep each slot in the layout while the old content fades out. Removed
// controls must stop receiving taps as soon as the new state takes over.
Widget _swap(
  BuildContext context,
  Object? state,
  Widget child, {
  double offset = 0,
  double scale = 1,
  bool fill = false,
  bool pop = false,
  int milliseconds = 200,
  AlignmentGeometry alignment = Alignment.center,
}) {
  return AnimatedSwitcher(
    duration: handoffDuration(context, pop ? 220 : milliseconds),
    switchInCurve: pop ? Curves.linear : _easeOut,
    switchOutCurve: _easeOut.flipped,
    transitionBuilder: (child, animation) {
      Widget result = FadeTransition(opacity: animation, child: child);
      if (scale != 1) {
        final size = pop ? animation.drive(CurveTween(curve: _pop)) : animation;
        result = ScaleTransition(
          scale: size.drive(Tween(begin: scale, end: 1.0)),
          child: result,
        );
      }
      if (offset == 0) return result;
      return AnimatedBuilder(
        animation: animation,
        child: result,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            0,
            (animation.status == AnimationStatus.reverse ? -offset : offset) *
                (1 - animation.value),
          ),
          child: child,
        ),
      );
    },
    layoutBuilder: (current, previous) => Stack(
      alignment: alignment,
      fit: fill ? StackFit.expand : StackFit.loose,
      children: [
        for (final old in previous)
          ExcludeSemantics(child: IgnorePointer(child: old)),
        ?current,
      ],
    ),
    child: KeyedSubtree(key: ValueKey(state), child: child),
  );
}

Widget _reveal(
  BuildContext context,
  bool visible,
  Widget child, {
  Axis axis = Axis.vertical,
}) {
  return TweenAnimationBuilder<double>(
    tween: Tween(end: visible ? 1 : 0),
    duration: handoffDuration(context, 260),
    curve: _easeOut,
    builder: (context, t, child) => t == 0
        ? const SizedBox.shrink()
        : ClipRect(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              heightFactor: axis == Axis.vertical ? t : 1,
              widthFactor: axis == Axis.horizontal ? t : 1,
              child: IgnorePointer(
                ignoring: !visible,
                child: Opacity(opacity: t, child: child),
              ),
            ),
          ),
    child: child,
  );
}

Widget _spinner(BuildContext context, double size) => SizedBox.square(
  dimension: size,
  child: CircularProgressIndicator(
    strokeWidth: 2,
    color: Theme.of(context).colorScheme.onSurface,
    backgroundColor: Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: .12),
  ),
);

class _TopFade extends StatelessWidget {
  const _TopFade({required this.controller, required this.height});
  final ScrollController controller;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surface;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, child) => AnimatedOpacity(
            opacity: controller.hasClients && controller.offset > 2 ? 1 : 0,
            duration: handoffDuration(context, 180),
            curve: Curves.ease,
            child: child,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, .54, .76, 1],
                colors: [
                  color,
                  color,
                  color.withValues(alpha: .8),
                  color.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomFade extends StatelessWidget {
  const _BottomFade({required this.height, this.dock = false});
  final double height;
  final bool dock;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surface;
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, dock ? .78 : .86],
              colors: [color.withValues(alpha: 0), color],
            ),
          ),
        ),
      ),
    );
  }
}

// Keep the connection card, URL hint and options in sync with the segmented
// control when switching provider types changes several heights at once.
Widget _resize(BuildContext context, Widget child) => AnimatedSize(
  alignment: Alignment.topCenter,
  duration: handoffDuration(context, 280),
  curve: handoffCurve,
  child: child,
);

Widget _cardRows(BuildContext context, List<Widget> rows) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, row) in rows.indexed) ...[if (i > 0) _divider(context), row],
  ],
);

class _Card extends StatelessWidget {
  const _Card(this.rows) : resize = false;
  const _Card.resizing(this.rows) : resize = true;
  final List<Widget> rows;
  final bool resize;

  @override
  Widget build(BuildContext context) {
    final body = _cardRows(context, rows);
    return SectionCard(
      radius: 16,
      child: resize ? _resize(context, body) : body,
    );
  }
}

Widget _divider(BuildContext context) => Divider(
  height: .6,
  thickness: .6,
  indent: 12,
  endIndent: 12,
  color: Theme.of(context).colorScheme.onSurface.withValues(
    alpha: Theme.of(context).brightness == Brightness.dark ? .16 : .12,
  ),
);

Widget _heading(BuildContext context, String label) => Padding(
  padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
  child: Text(
    label,
    style: TextStyle(
      fontSize: 13,
      height: 18 / 13,
      fontWeight: AppFontWeights.semibold,
      color: _muted(context),
    ),
  ),
);

class _ValueRow extends StatelessWidget {
  const _ValueRow(
    this.label, {
    required this.onTap,
    this.value,
    this.subtitle,
    this.trailing,
  });
  final String label;
  final String? subtitle;
  final Widget? value, trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final cs = Theme.of(context).colorScheme;
        return IosNavRow(
          label: label,
          subtitle: subtitle,
          subtitleMaxLines: null,
          labelMaxLines: null,
          onTap: onTap,
          haptics: false,
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (value != null) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (constraints.maxWidth - 24) * .56,
                  ),
                  child: DefaultTextStyle(
                    style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: value!,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              trailing ??
                  Icon(Lucide.ChevronRight, size: 16, color: _muted(context)),
            ],
          ),
        );
      },
    ),
  );
}

class _OptionRow extends StatelessWidget {
  const _OptionRow(
    this.label, {
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.help,
  });
  final String label;
  final String? subtitle, help;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 15, height: 20 / 15, color: cs.onSurface),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: _rowPadding,
        child: Row(
          children: [
            Expanded(
              child: help == null
                  ? content
                  : Tooltip(message: help, child: content),
            ),
            const SizedBox(width: 12),
            IosSwitch(
              value: value,
              onChanged: onChanged,
              hitTestSize: 26,
              semanticLabel: label,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow(
    this.label,
    this.choices,
    this.index,
    this.onChanged, {
    this.help,
  });
  final String label;
  final List<String> choices;
  final int index;
  final ValueChanged<int> onChanged;
  final String? help;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 15, height: 20 / 15);
    final title = Text(label, style: style);
    final scaler = MediaQuery.textScalerOf(context);
    final control = SizedBox(
      width:
          (choices.length == 4
              ? 296
              : choices.length == 3
              ? 204
              : 130) *
          scaler.scale(13) /
          13,
      child: SlidingSegmentedTabs(
        tabs: [for (final label in choices) SegmentedTab(label: label)],
        index: index,
        onChanged: onChanged,
        height: 32,
        trackPadding: 2,
        borderRadius: 10,
      ),
    );
    final caption = help == null ? title : Tooltip(message: help, child: title);
    return Padding(
      padding: _rowPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            text: TextSpan(
              text: label,
              style: DefaultTextStyle.of(context).style.merge(style),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          final wrap =
              painter.width + 12 + control.width! > constraints.maxWidth;
          painter.dispose();
          if (wrap) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                caption,
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: control,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: caption),
              const SizedBox(width: 12),
              control,
            ],
          );
        },
      ),
    );
  }
}

class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context)!.providerDetailPageClearTooltip;
    return TextFieldTapRegion(
      child: IosIconButton(
        minSize: 30,
        padding: EdgeInsets.zero,
        tooltip: label,
        semanticLabel: label,
        builder: (_) => Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _muted(context),
          ),
          child: Icon(Lucide.X, size: 11, color: context.appColors.surfaceFill),
        ),
        onTap: onTap,
      ),
    );
  }
}
