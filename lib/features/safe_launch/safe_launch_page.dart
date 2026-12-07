import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/database/chat_database_repository.dart';
import '../../core/services/backup/backup_activity.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/ios_settings_rows.dart';
import '../../shared/widgets/ios_tactile.dart';
import '../../theme/app_font_weights.dart';
import '../../theme/app_semantic_colors.dart';
import '../../shared/widgets/snackbar.dart';
import '../../theme/palettes.dart';
import '../../theme/theme_factory.dart';
import '../media/widgets/creation_controls.dart';
import 'safe_launch.dart';

class SafeLaunchApp extends StatelessWidget {
  const SafeLaunchApp({super.key, required this.startup});
  final SafeLaunchStartup startup;

  @override
  Widget build(BuildContext context) {
    final palette = ThemePalettes.defaultPalette;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildLightThemeForScheme(palette.light),
      darkTheme: buildDarkThemeForScheme(palette.dark),
      builder: (_, child) => AppSnackBarOverlay(child: child!),
      home: Builder(
        builder: (menu) => SafeLaunchPage(
          access: startup.access,
          onStart: (id) async {
            final data = await startup.access();
            if (!menu.mounted) return;
            await data.preferences.load();
            // Admission may have replaced this menu with the restore/retry UI.
            if (menu.mounted) await startup.start(id);
          },
        ),
      ),
    );
  }
}

/// The recovery navigator is a sibling of the ordinary app navigator. A
/// finishing task can dismiss its own dialog without popping the recovery UI.
class SafeLaunchHost extends StatefulWidget {
  const SafeLaunchHost({super.key, required this.child});
  final Widget child;

  static Future<void> show(
    BuildContext context, {
    required Future<SafeLaunchData> Function() access,
    required Future<void> Function(String?) onStart,
    SafeChatStart? failedStart,
  }) => context.findAncestorStateOfType<_SafeLaunchHostState>()!.show(
    Navigator.of(context),
    ModalRoute.of(context),
    access,
    onStart,
    failedStart,
  );

  @override
  State<SafeLaunchHost> createState() => _SafeLaunchHostState();
}

class _SafeLaunchHostState extends State<SafeLaunchHost> {
  final _navigator = GlobalKey<NavigatorState>();
  SafeLaunchPage? _page;
  Completer<void>? _dismissed;
  bool _showingTask = false;

  void _syncAndroidBack() {
    unawaited(
      SafeLaunchShortcut.setAndroidBackHandler(
        _page != null && !_showingTask
            ? () => _navigator.currentState?.maybePop()
            : null,
      ),
    );
  }

  Future<void> show(
    NavigatorState navigator,
    Route<dynamic>? home,
    Future<SafeLaunchData> Function() access,
    Future<void> Function(String?) onStart,
    SafeChatStart? failedStart,
  ) {
    final existing = _dismissed;
    if (existing != null) return existing.future;
    final dismissed = _dismissed = Completer<void>();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(
      () => _page = SafeLaunchPage(
        access: access,
        beforeDelete: () =>
            _finishBlockingRoutes(navigator, home, unwind: false),
        failedStart: failedStart,
        onStart: (id) async {
          // A restore/export may still need its native picker or password.
          await _finishBlockingRoutes(navigator, home, unwind: false);
          if (!mounted) return;
          await onStart(id);
          if (!mounted) return;
          await _finishBlockingRoutes(navigator, home, unwind: true);
          if (!mounted) return;
          setState(() {
            _page = null;
            _dismissed = null;
          });
          _syncAndroidBack();
          dismissed.complete();
        },
      ),
    );
    _syncAndroidBack();
    return dismissed.future;
  }

  Future<void> _finishBlockingRoutes(
    NavigatorState navigator,
    Route<dynamic>? home, {
    required bool unwind,
  }) async {
    while (mounted && navigator.mounted) {
      Route<dynamic>? waiting;
      navigator.popUntil((route) {
        if (route == home || route.isFirst) return true;
        if (route.popDisposition == RoutePopDisposition.doNotPop ||
            (route is PopupRoute<dynamic> && BackupActivity.isActive)) {
          waiting = route;
          return true;
        }
        return !unwind;
      });
      final blocker = waiting;
      if (blocker == null) break;
      if (!_showingTask) {
        setState(() => _showingTask = true);
        _syncAndroidBack();
      }
      await blocker.popped;
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted && _showingTask) {
      setState(() => _showingTask = false);
      _syncAndroidBack();
    }
  }

  @override
  void dispose() {
    if (_page != null) {
      unawaited(SafeLaunchShortcut.setAndroidBackHandler(null));
    }
    _dismissed?.complete();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: page != null && !_showingTask,
          child: ExcludeFocus(
            excluding: page != null && !_showingTask,
            child: widget.child,
          ),
        ),
        if (page != null)
          Offstage(
            offstage: _showingTask,
            child: ExcludeFocus(
              excluding: _showingTask,
              child: HeroControllerScope.none(
                child: ScaffoldMessenger(
                  // Android routes recovery Back through its dedicated callback.
                  // Keep the ordinary navigator's system Back policy intact.
                  child: NotificationListener<NavigationNotification>(
                    onNotification: (_) =>
                        Theme.of(context).platform == TargetPlatform.android,
                    child: Navigator(
                      key: _navigator,
                      onGenerateRoute: (_) =>
                          MaterialPageRoute<void>(builder: (_) => page),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

enum _Menu { actions, assistants, conversations }

class SafeLaunchPage extends StatefulWidget {
  const SafeLaunchPage({
    super.key,
    required this.access,
    required this.onStart,
    this.failedStart,
    this.beforeDelete,
  });
  final Future<SafeLaunchData> Function() access;
  final Future<void> Function(String? assistantId) onStart;
  final SafeChatStart? failedStart;
  final Future<void> Function()? beforeDelete;

  @override
  State<SafeLaunchPage> createState() => _SafeLaunchPageState();
}

class _SafeLaunchPageState extends State<SafeLaunchPage> {
  static const _pageSize = 40;
  _Menu _menu = _Menu.actions;
  final _entries = <SafeLaunchEntry>[];
  bool _more = false;
  bool _busy = false;
  Future<void> Function()? _retry;

  @override
  void initState() {
    super.initState();
    final failed = widget.failedStart;
    if (failed != null) _retry = () => widget.onStart(failed.assistantId);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _retry = null;
    });
    try {
      await action();
    } catch (error) {
      debugPrint('Safe launch action failed: $error');
      if (mounted) setState(() => _retry = action);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) _entries.clear();
    final data = await widget.access();
    if (!mounted) return;
    final rows = await data.repository.safeLaunchEntries(
      assistants: _menu == _Menu.assistants,
      offset: _entries.length,
      limit: _pageSize + 1,
    );
    if (!mounted) return;
    setState(() {
      _entries.addAll(rows.take(_pageSize));
      _more = rows.length > _pageSize;
    });
  }

  void _open(_Menu menu) {
    setState(() {
      _menu = menu;
      _more = false;
    });
    _run(() => _load(reset: true));
  }

  void _back() => setState(() {
    _menu = _Menu.actions;
    _entries.clear();
    _retry = null;
  });

  Future<void> _delete(SafeLaunchEntry entry, String title) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.safeLaunchDeleteChat),
        content: Text(
          '${l.sideDrawerDeleteConfirmContent(title)}\n\n${l.composerDraftDeleteNotice}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l.sideDrawerCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            child: Text(l.sideDrawerMenuDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.beforeDelete?.call();
    if (!mounted) return;
    final data = await widget.access();
    await data.deleteConversation(entry.id);
    if (!mounted) return;
    setState(() => _entries.removeWhere((e) => e.id == entry.id));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l.sideDrawerDeleteSnackbar(title))));
  }

  Future<void> _export() async {
    final data = await widget.access();
    if (mounted) await data.export(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final isRoot = _menu == _Menu.actions;
    final assistants = _menu == _Menu.assistants;
    final retry = _retry;
    final showProgress = _busy && ModalRoute.isCurrentOf(context) != false;
    final page = Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: CreationSurface(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!isRoot)
                      CreationMobileBar(
                        leading: IosIconButton(
                          icon: LucideIcons.arrowLeft,
                          minSize: 44,
                          enabled: !_busy,
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).backButtonTooltip,
                          onTap: _back,
                        ),
                        title: Text(
                          assistants
                              ? l.safeLaunchChooseAssistant
                              : l.safeLaunchDeleteChat,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                      ),
                    if (showProgress)
                      const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: isRoot
                          ? _actions(context, l)
                          : _picker(context, l, assistants),
                    ),
                    if (retry != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.backupProgressFailed,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                            CreationAction(
                              onPressed: () => _run(retry),
                              child: Text(l.retry),
                            ),
                          ],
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _busy) return;
        if (!isRoot) {
          _back();
        } else if (Theme.of(context).platform == TargetPlatform.android) {
          unawaited(SafeLaunchShortcut.backgroundAndroidTask());
        }
      },
      child: page,
    );
  }

  Widget _actions(BuildContext context, AppLocalizations l) {
    final cs = Theme.of(context).colorScheme;
    final chatActions = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          LucideIcons.shieldCheck300,
          size: 48,
          color: cs.onSurface.withValues(alpha: .50),
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(
            l.safeLaunchTitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: AppFontWeights.semibold),
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            l.safeLaunchHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 13,
              height: 1.6,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            CreationAction(
              tone: CreationActionTone.primary,
              pill: true,
              minHeight: 44,
              icon: const Icon(LucideIcons.plus),
              onPressed: _busy ? null : () => _run(() => widget.onStart(null)),
              child: Text(l.safeLaunchNewChat),
            ),
            CreationAction(
              tone: CreationActionTone.tonal,
              pill: true,
              minHeight: 44,
              icon: const Icon(LucideIcons.usersRound),
              onPressed: _busy ? null : () => _open(_Menu.assistants),
              child: Text(l.safeLaunchChooseAssistant),
            ),
          ],
        ),
      ],
    );
    final dataActions = DecoratedBox(
      decoration: BoxDecoration(
        color: context.appColors.surfaceCard,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: context.appColors.hairline),
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: .07),
            offset: const Offset(0, 8),
            blurRadius: 28,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceEvenly,
          overflowAlignment: OverflowBarAlignment.center,
          spacing: 8,
          children: [
            CreationAction(
              pill: true,
              minHeight: 44,
              icon: const Icon(LucideIcons.archive),
              onPressed: _busy ? null : () => _run(_export),
              child: Text(l.safeLaunchExport),
            ),
            CreationAction(
              pill: true,
              minHeight: 44,
              icon: Icon(LucideIcons.trash2, color: cs.error),
              onPressed: _busy ? null : () => _open(_Menu.conversations),
              child: Text(l.safeLaunchDeleteChat),
            ),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, viewport) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: viewport.maxHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: chatActions,
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: dataActions,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _picker(BuildContext context, AppLocalizations l, bool assistants) {
    if (_entries.isEmpty && !_more) {
      if (_busy || _retry != null) return const SizedBox.shrink();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            assistants
                ? l.safeLaunchNoAssistants
                : l.chatHistoryPageNoConversations,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final local = MaterialLocalizations.of(context);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      itemCount: _entries.length + (_more && _retry == null ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _entries.length) {
          return Center(
            child: CreationAction(
              pill: true,
              minHeight: 44,
              onPressed: _busy ? null : () => _run(_load),
              child: Text(l.safeLaunchMore),
            ),
          );
        }
        final entry = _entries[index];
        final name = entry.title.isNotEmpty
            ? entry.title
            : assistants
            ? l.assistantProviderDefaultAssistantName
            : l.chatServiceDefaultConversationTitle;
        final date = entry.updatedAt?.toLocal();
        return IosNavRow(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              assistants ? LucideIcons.userRound : LucideIcons.messageSquare,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          label: name,
          labelWeight: AppFontWeights.medium,
          subtitle: date == null
              ? null
              : '${local.formatShortDate(date)}  ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
          onTap: _busy
              ? null
              : () => _run(
                  () => assistants
                      ? widget.onStart(entry.id)
                      : _delete(entry, name),
                ),
        );
      },
    );
  }
}
