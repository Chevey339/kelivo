import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markstream/markstream.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../desktop/desktop_context_menu.dart';
import '../../icons/lucide_adapter.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/snackbar.dart';

final _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');
Uri? linkDestinationUri(String raw) {
  var url = raw.trim();
  if (url.length >= 2 &&
      ((url.startsWith('"') && url.endsWith('"')) ||
          (url.startsWith("'") && url.endsWith("'")))) {
    url = url.substring(1, url.length - 1).trim();
  }
  if (url.isEmpty) return null;
  if (url.startsWith('//')) {
    url = 'https:$url';
  } else if (!_scheme.hasMatch(url)) {
    url = 'https://$url';
  }
  final uri = Uri.tryParse(url);
  if (uri == null ||
      ((uri.isScheme('http') || uri.isScheme('https')) && uri.host.isEmpty)) {
    return null;
  }
  return uri;
}

MarkstreamLinkTarget? externalLinkTarget(String destination) {
  final uri = linkDestinationUri(destination);
  if (uri == null) return null;
  return MarkstreamLinkTarget(uri.toString(), (context) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: l10n.chatMessageWidgetOpenLinkError,
          type: NotificationType.error,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: l10n.chatMessageWidgetCannotOpenUrl(uri.toString()),
          type: NotificationType.error,
        );
      }
    }
  });
}

Future<void> openResolvedLink(
  BuildContext context,
  MarkstreamLinkTarget? target,
) async {
  if (target != null) {
    await target.open(context);
  } else {
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.chatMessageWidgetOpenLinkError,
      type: NotificationType.error,
    );
  }
}

/// A document shares one preview, including links that wrap across text spans.
class DesktopMarkdownLinks extends StatefulWidget {
  const DesktopMarkdownLinks({
    super.key,
    required this.resolve,
    required this.child,
  });
  final MarkstreamLinkTarget? Function(BuildContext, String) resolve;
  final Widget child;

  @override
  State<DesktopMarkdownLinks> createState() => _DesktopMarkdownLinksState();
}

class _DesktopMarkdownLinksState extends State<DesktopMarkdownLinks> {
  final _preview = OverlayPortalController();
  Timer? _showTimer, _exitTimer;
  String? _url;
  Offset _position = Offset.zero;

  void _enter(String url, Offset position) {
    if (!mounted) return;
    _exitTimer?.cancel();
    if (_url == url) {
      if (_position != position) setState(() => _position = position);
      return;
    }
    _hide();
    _url = url;
    _position = position;
    _showTimer = Timer(
      TooltipTheme.of(context).waitDuration ??
          const Duration(milliseconds: 450),
      _preview.show,
    );
  }

  void _exit() {
    if (!mounted) return;
    // Moving between styled fragments of the same label is still one hover.
    _exitTimer?.cancel();
    _exitTimer = Timer(Duration.zero, _hide);
  }

  void _hide() {
    _showTimer?.cancel();
    _exitTimer?.cancel();
    _url = null;
    if (_preview.isShowing) _preview.hide();
  }

  Future<void> _menu(MarkstreamLinkTarget target, Offset position) async {
    _hide();
    final l10n = AppLocalizations.of(context)!;
    // The menu route can outlive the streamed span or its whole message.
    final overlay = Navigator.of(context, rootNavigator: true).overlay!;
    await showDesktopContextMenuAt(
      context,
      globalPosition: position,
      compact: true,
      items: [
        DesktopContextMenuItem(
          icon: Lucide.ExternalLink,
          label: l10n.browserCardOpen,
          onTap: () => target.open(mounted ? context : overlay.context),
        ),
        DesktopContextMenuItem(
          icon: Lucide.Copy,
          label: l10n.browserCopyLink,
          onTap: () async {
            try {
              await Clipboard.setData(ClipboardData(text: target.url));
              if (mounted) {
                showAppSnackBar(context, message: l10n.browserLinkCopied);
              }
            } catch (_) {
              if (mounted) {
                showAppSnackBar(
                  context,
                  message: l10n.markdownCopySelectionFailed,
                  type: NotificationType.error,
                );
              }
            }
          },
        ),
      ],
    );
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    _exitTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LinkPointerScope(
    resolve: widget.resolve,
    onEnter: _enter,
    onExit: _exit,
    onMenu: _menu,
    child: OverlayPortal(
      controller: _preview,
      overlayChildBuilder: (context) {
        final overlay =
            Overlay.of(context).context.findRenderObject()! as RenderBox;
        final theme = Theme.of(context);
        return IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _LinkPreviewPosition(overlay.globalToLocal(_position)),
            child: Material(
              elevation: 3,
              borderRadius: BorderRadius.circular(6),
              color: theme.colorScheme.inverseSurface,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: SelectionContainer.disabled(
                  child: Text(
                    _url!,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onInverseSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: widget.child,
    ),
  );
}

class _LinkPreviewPosition extends SingleChildLayoutDelegate {
  const _LinkPreviewPosition(this.target);
  final Offset target;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints
          .loosen()
          .deflate(const EdgeInsets.all(8))
          .enforce(const BoxConstraints(maxWidth: 540));

  @override
  Offset getPositionForChild(Size size, Size childSize) => positionDependentBox(
    size: size,
    childSize: childSize,
    target: target,
    preferBelow: false,
    verticalOffset: 16,
  );

  @override
  bool shouldRelayout(_LinkPreviewPosition oldDelegate) =>
      target != oldDelegate.target;
}
