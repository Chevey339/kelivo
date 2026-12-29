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
  ).push<void>(MaterialPageRoute(builder: (_) => ImmersiveMode(child: page)));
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
    actionButtonBuilder: (context, action) {
      if (action.kind != MarkstreamActionKind.showMore) {
        return markdownActionButton(context, action);
      }
      return IosTextButton(
        label: action.label,
        onPressed: () => unawaited(Future<void>.sync(action.onInvoke)),
      );
    },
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
    final media = MediaQuery.of(context);
    final safe = _safePadding(media);
    return PopScope<void>(
      canPop: !_menu,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _menu) _closeMenu();
      },
      child: Scaffold(
        body: SafeArea(
          minimum: safe,
          child: RotatedBox(
            quarterTurns: _rotated ? 1 : 0,
            child: Stack(
              children: [
                Column(
                  children: [
                    _toolbar(context),
                    Expanded(
                      child: Padding(
                        padding: _contentPadding(safe),
                        child: ChatTextScale(
                          media: media,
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
                    top: kToolbarHeight,
                    right: 14,
                    left: 14,
                    bottom: 8,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: SizedBox(
                        width: 232,
                        child: SectionCard(
                          shadow: AppShadows.soft,
                          child: SingleChildScrollView(
                            primary: false,
                            padding: const EdgeInsets.symmetric(vertical: 4),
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

  // Android 9 and 10 report cutouts separately when the bars are hidden.
  // For an uncovered cutout, inset only the nearest edge of the window.
  EdgeInsets _safePadding(MediaQueryData media) {
    var safe = media.padding;
    final screen = Offset.zero & media.size;
    for (final feature in media.displayFeatures) {
      if (feature.type != DisplayFeatureType.cutout) continue;
      final rect = feature.bounds;
      if (!rect.overlaps(safe.deflateRect(screen))) continue;
      final right = screen.right - rect.left;
      final bottom = screen.bottom - rect.top;
      final depth = math.min(
        math.min(rect.right, right),
        math.min(rect.bottom, bottom),
      );
      if (depth == rect.bottom) {
        safe = safe.copyWith(top: depth);
      } else if (depth == rect.right) {
        safe = safe.copyWith(left: depth);
      } else if (depth == right) {
        safe = safe.copyWith(right: depth);
      } else {
        safe = safe.copyWith(bottom: depth);
      }
    }
    return safe;
  }

  // SafeArea already protects the toolbar and block from display cutouts.
  // Count that space toward the usual margins, including after a manual turn.
  EdgeInsetsGeometry _contentPadding(EdgeInsets safe) {
    const margins = EdgeInsets.fromLTRB(14, 4, 14, 12);
    final occupied = _rotated
        ? EdgeInsets.fromLTRB(safe.top, 0, safe.bottom, safe.left)
        : safe.copyWith(top: 0);
    return (margins - occupied).clamp(EdgeInsets.zero, margins);
  }

  Widget _content(BuildContext context, Size size, SettingsProvider settings) {
    if (size.isEmpty) return const SizedBox.shrink();
    final node = widget.node;
    final theme = mapMarkdownTheme(context, settings, null);
    final Widget body;
    final double fontSize;
    if (node is CodeBlockNode) {
      fontSize = ChatTextScale.codeFontSizeOf(context) ?? 15;
      body = MarkstreamCodeContent(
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
        // The viewer supplies the line width. Only a virtual list needs
        // horizontal scrolling inside its bounded window.
        wrap: !_virtualized || _wrap,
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
      windowSize: MediaQuery.sizeOf(context),
      size: size,
      fontSize: fontSize * settings.chatFontScale,
      wrap: _wrap,
      virtualized: _virtualized,
      rotated: _rotated,
      child: body,
    );
  }

  Widget _toolbar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final table = widget.node is TableNode;
    return AppBar(
      primary: false,
      leading: Center(
        child: IosIconButton(
          icon: Lucide.X,
          tooltip: l10n.commonClose,
          minSize: 44,
          onTap: () => Navigator.pop(context),
        ),
      ),
      titleSpacing: 0,
      title: Text(
        table
            ? l10n.markdownTableLabel
            : widget.language.isEmpty
            ? l10n.markdownCodeLabel
            : widget.language,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        IosIconButton(
          icon: LucideIcons.rotateCwSquare,
          tooltip: l10n.markdownReaderRotate,
          minSize: 44,
          onTap: () => setState(() => _rotated = !_rotated),
        ),
        if (!table)
          Semantics(
            selected: _wrap,
            child: IosIconButton(
              icon: Lucide.WrapText,
              tooltip: l10n.workspacePreviewWrap,
              minSize: 44,
              color: _wrap ? Theme.of(context).colorScheme.primary : null,
              onTap: () => setState(() => _wrap = !_wrap),
            ),
          ),
        IosIconButton(
          icon: Lucide.Copy,
          tooltip: table
              ? l10n.markdownCopyMarkdownAction
              : l10n.shareProviderSheetCopyButton,
          minSize: 44,
          onTap: () => unawaited(_copyBlock(context, widget.node)),
        ),
        IosIconButton(
          icon: Lucide.Ellipsis,
          tooltip: l10n.chatMessageWidgetMoreTooltip,
          minSize: 44,
          onTap: () => setState(() => _menu = true),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  void _closeMenu() => setState(() => _menu = false);

  Widget _options(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final node = widget.node;
    final colors = Theme.of(context).colorScheme;
    Widget item(
      IconData icon,
      String label,
      VoidCallback tap, {
      bool checked = false,
    }) => IosNavRow(
      icon: icon,
      label: label,
      labelMaxLines: null,
      padding: const EdgeInsets.fromLTRB(6, 12, 16, 12),
      trailing: checked
          ? Icon(Lucide.Check, size: 18, color: colors.primary)
          : const SizedBox.shrink(),
      onTap: () {
        _closeMenu();
        tap();
      },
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      IosIconButton(
                        icon: Lucide.Minus,
                        tooltip: l10n.markdownReaderZoomOut,
                        minSize: 44,
                        enabled: scale > _transform.minZoom,
                        onTap: () => _transform.step(-.2),
                      ),
                      Expanded(
                        child: Semantics(
                          hint: l10n.markdownReaderActualSize,
                          child: IosTextButton(
                            label: '${(scale * 100).round()}%',
                            color: colors.onSurface,
                            fontSize: 15,
                            onPressed: () => _transform.zoomTo(1),
                          ),
                        ),
                      ),
                      IosIconButton(
                        icon: Lucide.Plus,
                        tooltip: l10n.markdownReaderZoomIn,
                        minSize: 44,
                        enabled: scale < MarkdownReaderTransform.maxZoom,
                        onTap: () => _transform.step(.2),
                      ),
                    ],
                  ),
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
        const IosRowDivider(indent: 12),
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
