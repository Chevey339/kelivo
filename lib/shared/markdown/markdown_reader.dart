part of 'markdown_actions.dart';

/// Open the parsed block that the user tapped. A streaming message can change
/// underneath the route, so copy, save and rendering all use this snapshot.
Future<void> _openReader(
  BuildContext context,
  BlockNode node, {
  String language = '',
}) {
  final scope = MarkdownLinkScope.read(context);
  // Table cells use source ranges relative to the original message.
  Widget page = _MarkdownReader(
    node: node,
    language: language,
    source: node is TableNode ? scope!.source : '',
    conversationId: scope?.conversationId,
  );
  // A root route is outside the message's citation and quote scopes. Copy
  // their data without keeping the original widget subtree or context.
  final citations = context.getInheritedWidgetOfExactType<CitationScope>();
  if (node is TableNode && citations != null) {
    page = CitationScope(
      onTap: citations.onTap,
      resolve: citations.resolve,
      resolveUrl: citations.resolveUrl,
      child: page,
    );
  }
  final quotes = context.getInheritedWidgetOfExactType<QuoteRenderScope>();
  if (quotes != null && quotes.quotes.isNotEmpty) {
    page = QuoteRenderScope(
      source: quotes.source,
      sourceMap: quotes.sourceMap,
      quotes: quotes.quotes,
      child: page,
    );
  }
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<void>(MaterialPageRoute(builder: (_) => page));
}

class _MarkdownReader extends StatefulWidget {
  const _MarkdownReader({
    required this.node,
    required this.language,
    required this.source,
    required this.conversationId,
  });

  final BlockNode node;
  final String language;
  final String source;
  final String? conversationId;

  @override
  State<_MarkdownReader> createState() => _MarkdownReaderState();
}

class _MarkdownReaderState extends State<_MarkdownReader> {
  final _transform = MarkdownReaderTransform();
  bool _wrap = false;
  bool _menu = false;
  bool _rotated = false;
  Orientation? _orientation;

  late final _virtualized =
      widget.node is CodeBlockNode &&
      MarkstreamCodeContent.usesVirtualLayout(widget.node as CodeBlockNode);
  late final _document = DocumentNode(
    source: widget.source,
    children: [widget.node],
  );
  TableActionContext? _table;
  late final _extensions = MarkstreamExtensions(
    proseDirection: kelivoMarkdownExtensions.proseDirection,
    namedInlineBuilders: kelivoMarkdownExtensions.namedInlineBuilders,
    actionButtonBuilder: markdownActionButton,
    tableBodyBuilder: (_, action, child) {
      _table = action;
      return child;
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect system rotation and its lock. A manual quarter turn never
    // changes the orientation policy of this or any other route.
    final orientation = MediaQuery.orientationOf(context);
    if (_orientation != orientation) _rotated = false;
    _orientation = orientation;
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return PopScope<void>(
      canPop: !_menu,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _menu) _closeMenu();
      },
      child: Scaffold(
        body: SafeArea(
          child: RotatedBox(
            quarterTurns: _rotated ? 1 : 0,
            child: Stack(
              children: [
                Column(
                  children: [
                    _toolbar(context),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                        child: ChatTextScale(
                          media: MediaQuery.of(context),
                          chatFontScale: settings.chatFontScale,
                          codeFontSize: settings.codeFontSize,
                          child: LayoutBuilder(
                            builder: (context, constraints) => _content(
                              context,
                              constraints.biggest,
                              settings,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_menu) ...[
                  ModalBarrier(
                    onDismiss: _closeMenu,
                    semanticsLabel: MaterialLocalizations.of(
                      context,
                    ).modalBarrierDismissLabel,
                  ),
                  Positioned.fill(
                    top: 50,
                    right: 14,
                    left: 14,
                    bottom: 8,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: SizedBox(
                        width: 232,
                        child: SectionCard(
                          radius: 20,
                          shadow: AppShadows.soft,
                          backgroundColor: context.overlaySurface,
                          child: SingleChildScrollView(
                            primary: false,
                            padding: const EdgeInsets.all(6),
                            child: _options(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Size size, SettingsProvider settings) {
    if (size.isEmpty) return const SizedBox.shrink();
    final node = widget.node;
    final theme = mapMarkdownTheme(context, settings, null);
    final Widget body;
    final double fontSize;
    if (node is CodeBlockNode) {
      fontSize = ChatTextScale.codeFontSizeOf(context) ?? 15;
      body = SizedBox(
        width: _wrap && !_virtualized ? size.width : null,
        child: MarkstreamCodeContent(
          node: node,
          theme: theme.copyWith(
            code: theme.code.copyWith(
              text: theme.code.text.copyWith(fontSize: fontSize, height: 1.72),
            ),
          ),
          highlighter: KelivoCodeHighlighter.forTheme(theme),
          literalSpanBuilder: QuoteRenderScope.of(context) == null
              ? null
              : buildQuoteLiteralSpan,
          // With unbounded width the viewer owns horizontal scrolling. A
          // virtual list needs its own scrollables inside the finite window.
          wrap: !_virtualized || _wrap,
        ),
      );
    } else {
      fontSize = 15;
      body = MediaQuery(
        data: MediaQuery.of(context).copyWith(size: size),
        child: MarkdownLinkScope(
          source: widget.source,
          conversationId: widget.conversationId,
          child: MarkstreamView(
            document: _document,
            theme: theme.copyWith(
              table: theme.table.copyWith(
                heading: theme.table.heading.copyWith(fontSize: 14),
                body: theme.table.body.copyWith(fontSize: fontSize),
                cellPadding: size.width > size.height
                    ? const EdgeInsets.symmetric(vertical: 13, horizontal: 14)
                    : const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              ),
            ),
            extensions: _extensions,
            labels: markdownLabels(context),
            mathRenderer: const KelivoMathRenderer(),
            imageBuilder: const KelivoImageBuilder(),
            linkHandler: const KelivoLinkHandler(),
          ),
        ),
      );
    }
    return MarkdownReaderViewport(
      controller: _transform,
      size: size,
      fontSize: fontSize * settings.chatFontScale,
      wrap: _wrap,
      virtualized: _virtualized,
      rotated: _rotated,
      child: body,
    );
  }

  Widget _button(
    IconData icon,
    String label,
    VoidCallback? tap, {
    bool active = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final button = IosIconButton(
      icon: icon,
      size: 20,
      minSize: 44,
      visualSize: 34,
      shape: BoxShape.circle,
      color: active ? colors.primary : colors.onSurface,
      semanticLabel: label,
      tooltip: label,
      enabled: tap != null,
      onTap: tap,
    );
    if (!active) return button;
    return Semantics(
      selected: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.primary.withValues(alpha: .10),
            ),
            child: const SizedBox.square(dimension: 34),
          ),
          button,
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final table = widget.node is TableNode;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.appColors.hairline, width: .5),
        ),
      ),
      child: Row(
        children: [
          _button(Lucide.X, l10n.commonClose, () => Navigator.pop(context)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                table
                    ? l10n.markdownTableLabel
                    : widget.language.isEmpty
                    ? l10n.markdownCodeLabel
                    : widget.language,
                style: Theme.of(context).textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          _button(
            LucideIcons.rotateCwSquare,
            l10n.markdownReaderRotate,
            () => setState(() => _rotated = !_rotated),
          ),
          if (!table)
            _button(
              Lucide.WrapText,
              l10n.workspacePreviewWrap,
              () => setState(() => _wrap = !_wrap),
              active: _wrap,
            ),
          _button(
            Lucide.Copy,
            table
                ? l10n.markdownCopyMarkdownAction
                : l10n.shareProviderSheetCopyButton,
            () => unawaited(_copyBlock(context, widget.node)),
          ),
          _button(
            Lucide.Ellipsis,
            l10n.chatMessageWidgetMoreTooltip,
            () => setState(() => _menu = true),
          ),
        ],
      ),
    );
  }

  void _closeMenu() => setState(() => _menu = false);

  Widget _options(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final node = widget.node;
    Widget item(
      IconData icon,
      String label,
      VoidCallback tap, {
      bool checked = false,
    }) => IosCardPress(
      onTap: () {
        _closeMenu();
        tap();
      },
      baseColor: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 18),
          Expanded(child: Text(label)),
          if (checked)
            Icon(
              Lucide.Check,
              size: 17,
              color: Theme.of(context).colorScheme.primary,
            ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<Matrix4>(
          valueListenable: _transform,
          builder: (_, matrix, _) {
            final scale = _transform.zoom;
            return Column(
              children: [
                Row(
                  children: [
                    _button(
                      Lucide.Minus,
                      l10n.markdownReaderZoomOut,
                      scale <= _transform.minZoom
                          ? null
                          : () => _transform.step(-.2),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: () => _transform.zoomTo(1),
                        child: Text(
                          '${(scale * 100).round()}%',
                          semanticsLabel:
                              '${(scale * 100).round()}% ${l10n.markdownReaderActualSize}',
                        ),
                      ),
                    ),
                    _button(
                      Lucide.Plus,
                      l10n.markdownReaderZoomIn,
                      scale >= MarkdownReaderTransform.maxZoom
                          ? null
                          : () => _transform.step(.2),
                    ),
                  ],
                ),
                item(
                  LucideIcons.moveHorizontal,
                  l10n.markdownReaderFitWidth,
                  _transform.fitWidth,
                  checked: _transform.fitted,
                ),
              ],
            );
          },
        ),
        Divider(height: 8, thickness: .5, color: context.appColors.hairline),
        if (node is CodeBlockNode)
          item(
            Lucide.Download,
            l10n.codeBlockSaveAsButton,
            () => unawaited(_saveCode(context, node, widget.language)),
          ),
        if (node is TableNode) ...[
          item(
            Lucide.Download,
            l10n.markdownTableExportCsvTooltip,
            () => unawaited(_saveCsv(context, node)),
          ),
          item(
            Lucide.ImageDown,
            l10n.imageViewerPageSaveButton,
            () => unawaited(
              _tableImage(context, _table!, copy: false, gallery: true),
            ),
          ),
        ],
      ],
    );
  }
}
