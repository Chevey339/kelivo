import '../../../shared/widgets/ios_date_picker.dart';
import '../widgets/custom_theme_widgets.dart';
import '../widgets/attachment_cleanup_button.dart';
import '../widgets/storage_image_sources.dart';
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../../../desktop/macos_window_drag_area.dart';
import '../../../desktop/hotkeys/chat_action_bus.dart';
import '../../../core/database/business_repository.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/haptics.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../core/services/logging/log_redactor.dart';
import '../../../core/services/media/media_generation_runner.dart';
import '../../../core/services/native_file_save.dart';
import '../../../core/services/storage/attachment_file_lock.dart';
import '../../../core/services/storage/storage_usage_service.dart';
import '../../../core/services/storage/storage_attachment_usage.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_checkbox.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_tile_button.dart';
import '../../../shared/widgets/selection_back_scope.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';
import '../../../utils/platform_utils.dart';
import '../../../utils/safe_resize_image.dart';
import '../../backup/pages/local_snapshots_page.dart';
import '../../chat/pages/image_viewer_page.dart';
import '../../workspace/pages/environment_page.dart';
import '../../workspace/pages/skills_page.dart';
import '../../workspace/pages/workspaces_page.dart';
import 'log_viewer_page.dart';
import '../widgets/storage_contents_list.dart';
import '../widgets/windows_data_directory_tile.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';

Set<String>? _conversationIdsOrNull(BuildContext context) {
  try {
    return context
        .read<ChatService>()
        .getAllCompleteConversations()
        .map((conversation) => conversation.id)
        .toSet();
  } catch (_) {
    return null;
  }
}

class StorageSpacePage extends StatefulWidget {
  const StorageSpacePage({
    super.key,
    this.embedded = false,
    this.active = true,
  });

  final bool embedded;
  final bool active;

  @override
  State<StorageSpacePage> createState() => _StorageSpacePageState();
}

class _StorageSpacePageState extends State<StorageSpacePage> {
  StorageUsageReport? _report;
  late final StorageUploadSession _uploads;
  int _reportRequest = 0;
  bool _loading = false;
  bool _clearing = false;
  StorageUsageCategoryKey _selected = StorageUsageCategoryKey.images;

  @override
  void initState() {
    super.initState();
    _uploads = StorageUploadSession(
      readVersion: context
          .read<BusinessRepository?>()
          ?.readStorageChangeVersion,
    );
    if (widget.active) _refreshReport();
  }

  @override
  void didUpdateWidget(covariant StorageSpacePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      _reportRequest++;
      _loading = false;
      _report = null;
      _uploads.reset(const StorageUploadFiles());
      if (widget.active) _refreshReport();
    }
  }

  @override
  void dispose() {
    _uploads.reset(const StorageUploadFiles());
    super.dispose();
  }

  Future<StorageUsageReport?> _refreshReport() async {
    if (_loading) return _report;
    final request = ++_reportRequest;
    setState(() => _loading = true);
    try {
      final rep = await StorageUsageService.computeReport(
        includeUploadFiles: true,
      );
      if (!mounted || request != _reportRequest) return null;
      setState(() {
        _uploads.reset(rep.uploads);
        _report = rep;
        _loading = false;
        final keys = rep.categories.map((c) => c.key).toSet();
        if (!keys.contains(_selected)) {
          _selected = StorageUsageCategoryKey.images;
        }
      });
      return rep;
    } catch (_) {
      if (!mounted || request != _reportRequest) return null;
      setState(() => _loading = false);
      return null;
    }
  }

  String _fmtBytes(int bytes) {
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(2)} MB';
    if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  Color _barColorFor(
    StorageUsageCategoryKey key,
    ColorScheme cs,
    AppSemanticColors appColors,
  ) {
    if (key == StorageUsageCategoryKey.other) {
      return cs.onSurface.withValues(alpha: 0.22);
    }
    const order = [
      StorageUsageCategoryKey.images,
      StorageUsageCategoryKey.files,
      StorageUsageCategoryKey.creations,
      StorageUsageCategoryKey.chatData,
      StorageUsageCategoryKey.legacyChatData,
      StorageUsageCategoryKey.restoreTraces,
      StorageUsageCategoryKey.displacedDatabases,
      StorageUsageCategoryKey.localSnapshots,
      StorageUsageCategoryKey.cache,
      StorageUsageCategoryKey.logs,
      StorageUsageCategoryKey.workspaceFiles,
      StorageUsageCategoryKey.sandboxEnvironment,
      StorageUsageCategoryKey.skills,
      StorageUsageCategoryKey.sessionFiles,
    ];
    final series = appColors.chartSeries;
    return series[order.indexOf(key) % series.length];
  }

  IconData _iconFor(StorageUsageCategoryKey key) {
    switch (key) {
      case StorageUsageCategoryKey.images:
        return Lucide.Image;
      case StorageUsageCategoryKey.files:
        return Lucide.Paperclip;
      case StorageUsageCategoryKey.creations:
        return Lucide.Palette;
      case StorageUsageCategoryKey.chatData:
        return Lucide.MessagesSquare;
      case StorageUsageCategoryKey.legacyChatData:
        return Lucide.History;
      case StorageUsageCategoryKey.restoreTraces:
        return Lucide.RotateCcw;
      case StorageUsageCategoryKey.displacedDatabases:
        return Lucide.Database;
      case StorageUsageCategoryKey.localSnapshots:
        return Lucide.Shield;
      case StorageUsageCategoryKey.cache:
        return Lucide.Boxes;
      case StorageUsageCategoryKey.logs:
        return Lucide.FileText;
      case StorageUsageCategoryKey.other:
        return Lucide.Box;
      case StorageUsageCategoryKey.workspaceFiles:
        return Lucide.FolderCode;
      case StorageUsageCategoryKey.sandboxEnvironment:
        return Lucide.Box;
      case StorageUsageCategoryKey.skills:
        return Lucide.WandSparkles;
      case StorageUsageCategoryKey.sessionFiles:
        return Lucide.Paperclip;
    }
  }

  String _titleFor(StorageUsageCategoryKey key, AppLocalizations l10n) {
    switch (key) {
      case StorageUsageCategoryKey.images:
        return l10n.storageSpaceCategoryImages;
      case StorageUsageCategoryKey.files:
        return l10n.storageSpaceCategoryFiles;
      case StorageUsageCategoryKey.creations:
        return l10n.creationTitle;
      case StorageUsageCategoryKey.chatData:
        return l10n.storageSpaceCategoryChatData;
      case StorageUsageCategoryKey.legacyChatData:
        return l10n.storageSpaceCategoryLegacyChatData;
      case StorageUsageCategoryKey.restoreTraces:
        return l10n.storageSpaceCategoryRestoreTraces;
      case StorageUsageCategoryKey.displacedDatabases:
        return l10n.storageSpaceCategoryDisplacedDatabases;
      case StorageUsageCategoryKey.localSnapshots:
        return l10n.localSnapshotSectionTitle;
      case StorageUsageCategoryKey.cache:
        return l10n.storageSpaceCategoryCache;
      case StorageUsageCategoryKey.logs:
        return l10n.storageSpaceCategoryLogs;
      case StorageUsageCategoryKey.other:
        return l10n.storageSpaceCategoryOther;
      case StorageUsageCategoryKey.workspaceFiles:
        return l10n.storageSpaceCategoryWorkspaceFiles;
      case StorageUsageCategoryKey.sandboxEnvironment:
        return l10n.storageSpaceCategorySandboxEnvironment;
      case StorageUsageCategoryKey.skills:
        return l10n.storageSpaceCategorySkills;
      case StorageUsageCategoryKey.sessionFiles:
        return l10n.storageSpaceCategorySessionFiles;
    }
  }

  String _subTitleFor(String id, AppLocalizations l10n) {
    switch (id) {
      case 'messages':
        return l10n.storageSpaceSubChatMessages;
      case 'conversations':
        return l10n.storageSpaceSubChatConversations;
      case 'tool_events_v1':
        return l10n.storageSpaceSubChatToolEvents;
      case 'sqlite_database':
        return l10n.storageSpaceSubChatDatabase;
      case 'sqlite_wal':
        return l10n.storageSpaceSubChatWriteAheadLog;
      case 'sqlite_shm':
        return l10n.storageSpaceSubChatSharedMemory;
      case 'completed_restore_runs':
        return l10n.storageSpaceSubCompletedRestoreRuns;
      case 'displaced_databases':
        return l10n.storageSpaceSubDisplacedDatabases;
      case 'local_snapshots':
        return l10n.localSnapshotEnabledSubtitle;
      case 'fonts':
        return l10n.storageSpaceCategoryFonts;
      case 'local_models':
        return l10n.storageSpaceCategoryLocalModels;
      case 'retained_data':
        return l10n.recoveryRetainedData;
      case 'app_documents':
      case 'app':
        return l10n.storageSpaceSubOtherApp;
      case 'avatar_cache':
        return l10n.storageSpaceSubCacheAvatars;
      case 'other_cache':
        return l10n.storageSpaceSubCacheOther;
      case 'system_cache':
        return l10n.storageSpaceSubCacheSystem;
      case 'context_logs':
        return l10n.storageSpaceSubLogsContext;
      case 'flutter_logs':
        return l10n.storageSpaceSubLogsFlutter;
      case 'request_logs':
        return l10n.storageSpaceSubLogsRequests;
      case 'other_logs':
        return l10n.storageSpaceSubLogsOther;
      default:
        return id;
    }
  }

  Future<void> _doClearCache({required bool avatarsOnly}) async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = avatarsOnly
        ? l10n.storageSpaceSubCacheAvatars
        : l10n.storageSpaceCategoryCache;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearCache(avatarsOnly: avatarsOnly);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearOtherCache() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceSubCacheOther;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearOtherCache();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearSystemCache() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceSubCacheSystem;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearSystemCache();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearLogs() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryLogs;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearLogs();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearLegacyChatData() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryLegacyChatData;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearLegacyChatDataConfirmMessage,
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearLegacyChatData();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearRestoreTraces() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryRestoreTraces;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearRestoreTracesConfirmMessage,
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearRestoreTraces();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearDisplacedDatabases() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryDisplacedDatabases;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearDisplacedDatabasesConfirmMessage,
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearDisplacedDatabases();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearFonts() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryFonts;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearFonts();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doClearLocalModels() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryLocalModels;
    final ok = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearLocalModels();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refreshReport();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _doCleanOrphanSessionFiles() async {
    if (_clearing) return;
    await _cleanSessionFiles(
      context,
      fmtBytes: _fmtBytes,
      setClearing: (value) => setState(() => _clearing = value),
      refresh: _refreshReport,
    );
  }

  Future<void> _openCategoryDetail(StorageUsageCategoryKey key) async {
    final report = _report;
    if (report == null) return;
    final l10n = AppLocalizations.of(context)!;
    final title = _titleFor(key, l10n);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _StorageCategoryPage(
          uploads: _uploads,
          title: title,
          categoryKey: key,
          initialReport: report,
          fmtBytes: _fmtBytes,
          subTitleFor: (id) => _subTitleFor(id, l10n),
          refreshReport: _refreshReport,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final isDesktop = PlatformUtils.isDesktopTarget;

    final body = _loading && _report == null
        ? const Center(child: CircularProgressIndicator())
        : _report == null
        ? Center(
            child: Text(
              l10n.storageSpaceLoadFailed,
              style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7)),
            ),
          )
        : isDesktop
        ? _buildDesktop(context, _report!)
        : _buildMobile(context, _report!);

    if (widget.embedded) {
      // Desktop pages in the main IndexedStack are not wrapped by Scaffold/AppBar.
      // Ensure a Material ancestor + correct background to avoid odd text artifacts
      // (e.g., yellow underlines) and unreadable contrast in light mode.
      if (isDesktop) {
        return Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: body,
        );
      }
      return body;
    }

    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.storageSpacePageTitle),
        actions: [
          AttachmentCleanupButton(
            onChanged: () async {
              await _refreshReport();
            },
          ),
          IosIconButton(
            icon: Lucide.RefreshCw,
            size: 20,
            minSize: 44,
            enabled: !_loading,
            onTap: _loading ? null : _refreshReport,
            semanticLabel: l10n.storageSpaceRefreshTooltip,
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildDesktop(BuildContext context, StorageUsageReport report) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final total = report.totalBytes;
    final clearable = report.clearable.bytes;
    final showTopBar = widget.embedded;

    StorageUsageCategory cat(StorageUsageCategoryKey k) =>
        report.categories.firstWhere((c) => c.key == k);

    final selectedCat = cat(_selected);

    final topBar = SizedBox(
      height: 36,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 8),
            child: Text(
              l10n.storageSpacePageTitle,
              style: TextStyle(
                fontSize: 14,
                fontWeight: AppFontWeights.semibold,
                color: cs.onSurface,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          const Spacer(),
          AttachmentCleanupButton(
            size: 18,
            minSize: 32,
            onChanged: () async {
              await _refreshReport();
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 2),
            child: IosIconButton(
              icon: Lucide.RefreshCw,
              size: 18,
              enabled: !_loading,
              onTap: _loading ? null : _refreshReport,
              semanticLabel: l10n.storageSpaceRefreshTooltip,
            ),
          ),
        ],
      ),
    );

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (PlatformUtils.isWindows) const WindowsDataDirectoryTile(),
              Row(
                children: [
                  Text(
                    '${l10n.storageSpaceTotalLabel}: ${_fmtBytes(total)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.onSurface.withValues(alpha: 0.7),
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (clearable > 0) ...[
                    const SizedBox(width: 12),
                    Text(
                      l10n.storageSpaceClearableLabel(_fmtBytes(clearable)),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurface.withValues(alpha: 0.7),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 280,
                      child: _CategoryMenu(
                        categories: report.categories,
                        selected: _selected,
                        iconFor: _iconFor,
                        titleFor: (k) => _titleFor(k, l10n),
                        fmtBytes: _fmtBytes,
                        onSelect: (k) => setState(() => _selected = k),
                      ),
                    ),
                    VerticalDivider(
                      width: 24,
                      color: cs.onSurface.withValues(alpha: 0.08),
                    ),
                    Expanded(
                      child: _CategoryDetail(
                        uploads: _uploads,
                        category: selectedCat,
                        title: _titleFor(selectedCat.key, l10n),
                        fmtBytes: _fmtBytes,
                        subTitleFor: (id) => _subTitleFor(id, l10n),
                        clearing: _clearing,
                        onClearCache: _clearing ? null : _doClearCache,
                        onClearOtherCache: _clearing
                            ? null
                            : _doClearOtherCache,
                        onClearSystemCache: _clearing
                            ? null
                            : _doClearSystemCache,
                        onClearLogs: _clearing ? null : _doClearLogs,
                        onClearLegacyChatData: _clearing
                            ? null
                            : _doClearLegacyChatData,
                        onClearRestoreTraces: _clearing
                            ? null
                            : _doClearRestoreTraces,
                        onClearDisplacedDatabases: _clearing
                            ? null
                            : _doClearDisplacedDatabases,
                        onClearFonts: _clearing ? null : _doClearFonts,
                        onClearLocalModels: _clearing
                            ? null
                            : _doClearLocalModels,
                        onCleanOrphanSessionFiles: _clearing
                            ? null
                            : _doCleanOrphanSessionFiles,
                        refreshReport: _refreshReport,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (showTopBar) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MacosWindowDragArea(child: topBar),
          Expanded(child: content),
        ],
      );
    }

    return content;
  }

  Widget _buildMobile(BuildContext context, StorageUsageReport report) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final total = report.totalBytes;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.storageSpaceTotalLabel,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: AppFontWeights.semibold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _fmtBytes(total),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: AppFontWeights.emphasis,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                _UsageBar(
                  categories: report.categories,
                  totalBytes: total,
                  colorFor: (k) => _barColorFor(k, cs, context.appColors),
                ),
                const SizedBox(height: 10),
                _UsageLegend(
                  categories: report.categories,
                  colorFor: (k) => _barColorFor(k, cs, context.appColors),
                  titleFor: (k) => _titleFor(k, l10n),
                ),
                if (report.clearable.bytes > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.storageSpaceClearableHint(
                      _fmtBytes(report.clearable.bytes),
                    ),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            children: [
              for (int i = 0; i < report.categories.length; i++) ...[
                _iosNavRow(
                  context,
                  icon: _iconFor(report.categories[i].key),
                  label: _titleFor(report.categories[i].key, l10n),
                  detailText: _fmtBytes(report.categories[i].stats.bytes),
                  onTap: () => _openCategoryDetail(report.categories[i].key),
                ),
                if (i != report.categories.length - 1) _iosDivider(context),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StorageCategoryPage extends StatefulWidget {
  const _StorageCategoryPage({
    required this.uploads,
    required this.title,
    required this.categoryKey,
    required this.initialReport,
    required this.fmtBytes,
    required this.subTitleFor,
    required this.refreshReport,
  });

  final String title;
  final StorageUploadSession uploads;
  final StorageUsageCategoryKey categoryKey;
  final StorageUsageReport initialReport;
  final String Function(int) fmtBytes;
  final String Function(String) subTitleFor;
  final Future<StorageUsageReport?> Function() refreshReport;

  @override
  State<_StorageCategoryPage> createState() => _StorageCategoryPageState();
}

class _StorageCategoryPageState extends State<_StorageCategoryPage> {
  late StorageUsageReport _report = widget.initialReport;
  bool _refreshing = false;
  bool _clearing = false;

  StorageUsageCategory _cat(StorageUsageCategoryKey k) =>
      _report.categories.firstWhere((c) => c.key == k);

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final next = await widget.refreshReport();
      if (!mounted) return;
      if (next != null) setState(() => _report = next);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String actionLabel,
  }) => _confirmStorageAction(
    context,
    title: title,
    message: message,
    actionLabel: actionLabel,
  );

  Future<void> _clearCache({required bool avatarsOnly}) async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = avatarsOnly
        ? l10n.storageSpaceSubCacheAvatars
        : l10n.storageSpaceCategoryCache;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearCache(avatarsOnly: avatarsOnly);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearOtherCache() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceSubCacheOther;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearOtherCache();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearSystemCache() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceSubCacheSystem;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearSystemCache();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearLogs() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryLogs;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearLogs();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearLegacyChatData() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryLegacyChatData;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearLegacyChatDataConfirmMessage,
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearLegacyChatData();
      final next = await widget.refreshReport();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      if (next != null &&
          !next.categories.any(
            (category) =>
                category.key == StorageUsageCategoryKey.legacyChatData,
          )) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearDisplacedDatabases() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryDisplacedDatabases;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearDisplacedDatabasesConfirmMessage,
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearDisplacedDatabases();
      final next = await widget.refreshReport();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      if (next != null &&
          !next.categories.any(
            (category) =>
                category.key == StorageUsageCategoryKey.displacedDatabases,
          )) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearRestoreTraces() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryRestoreTraces;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearRestoreTracesConfirmMessage,
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearRestoreTraces();
      final next = await widget.refreshReport();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      if (next != null &&
          !next.categories.any(
            (category) => category.key == StorageUsageCategoryKey.restoreTraces,
          )) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearFonts() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryFonts;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearFonts();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearLocalModels() async {
    if (_clearing) return;
    final l10n = AppLocalizations.of(context)!;
    final targetName = l10n.storageSpaceCategoryLocalModels;
    final ok = await _confirmAction(
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSpaceClearConfirmMessage(targetName),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!ok || !mounted) return;

    setState(() => _clearing = true);
    try {
      await StorageUsageService.clearLocalModels();
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearDone(targetName),
        type: NotificationType.success,
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(e.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearOrphanSessionFiles() async {
    if (_clearing) return;
    await _cleanSessionFiles(
      context,
      fmtBytes: widget.fmtBytes,
      setClearing: (value) => setState(() => _clearing = value),
      refresh: _refresh,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final category = _cat(widget.categoryKey);

    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: _TactileIconButton(
            icon: Lucide.ArrowLeft,
            color: Theme.of(context).colorScheme.onSurface,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(widget.title),
        actions: [
          IosIconButton(
            icon: Lucide.RefreshCw,
            size: 20,
            minSize: 44,
            enabled: !_refreshing,
            onTap: _refreshing ? null : _refresh,
            semanticLabel: l10n.storageSpaceRefreshTooltip,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _CategoryDetail(
          uploads: widget.uploads,
          category: category,
          title: widget.title,
          fmtBytes: widget.fmtBytes,
          subTitleFor: widget.subTitleFor,
          clearing: _clearing,
          onClearCache: (category.key == StorageUsageCategoryKey.cache)
              ? _clearCache
              : null,
          onClearOtherCache: (category.key == StorageUsageCategoryKey.cache)
              ? _clearOtherCache
              : null,
          onClearSystemCache: (category.key == StorageUsageCategoryKey.cache)
              ? _clearSystemCache
              : null,
          onClearLogs: (category.key == StorageUsageCategoryKey.logs)
              ? _clearLogs
              : null,
          onClearLegacyChatData:
              (category.key == StorageUsageCategoryKey.legacyChatData)
              ? _clearLegacyChatData
              : null,
          onClearRestoreTraces:
              (category.key == StorageUsageCategoryKey.restoreTraces)
              ? _clearRestoreTraces
              : null,
          onClearDisplacedDatabases:
              (category.key == StorageUsageCategoryKey.displacedDatabases)
              ? _clearDisplacedDatabases
              : null,
          onClearFonts: (category.key == StorageUsageCategoryKey.other)
              ? _clearFonts
              : null,
          onClearLocalModels: (category.key == StorageUsageCategoryKey.other)
              ? _clearLocalModels
              : null,
          onCleanOrphanSessionFiles:
              (category.key == StorageUsageCategoryKey.sessionFiles)
              ? _clearOrphanSessionFiles
              : null,
          refreshReport: _refresh,
        ),
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.categories,
    required this.totalBytes,
    required this.colorFor,
  });

  final List<StorageUsageCategory> categories;
  final int totalBytes;
  final Color Function(StorageUsageCategoryKey) colorFor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = categories.where((c) => c.stats.bytes > 0).toList();
    if (items.isEmpty || totalBytes <= 0) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 12,
          color: cs.onSurface.withValues(alpha: 0.08),
        ),
      );
    }

    int flexFor(int bytes) {
      final f = ((bytes / totalBytes) * 1000).round();
      return f <= 0 ? 1 : f;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          for (final c in items)
            Expanded(
              flex: flexFor(c.stats.bytes),
              child: Container(height: 12, color: colorFor(c.key)),
            ),
        ],
      ),
    );
  }
}

class _UsageLegend extends StatelessWidget {
  const _UsageLegend({
    required this.categories,
    required this.colorFor,
    required this.titleFor,
  });

  final List<StorageUsageCategory> categories;
  final Color Function(StorageUsageCategoryKey) colorFor;
  final String Function(StorageUsageCategoryKey) titleFor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = categories.where((c) => c.stats.bytes > 0).toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 14,
      runSpacing: 8,
      children: [
        for (final c in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colorFor(c.key),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                titleFor(c.key),
                style: TextStyle(
                  fontSize: 12.5,
                  color: cs.onSurface.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _CategoryMenu extends StatelessWidget {
  const _CategoryMenu({
    required this.categories,
    required this.selected,
    required this.iconFor,
    required this.titleFor,
    required this.fmtBytes,
    required this.onSelect,
  });

  final List<StorageUsageCategory> categories;
  final StorageUsageCategoryKey selected;
  final IconData Function(StorageUsageCategoryKey) iconFor;
  final String Function(StorageUsageCategoryKey) titleFor;
  final String Function(int) fmtBytes;
  final ValueChanged<StorageUsageCategoryKey> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final border = cs.onSurface.withValues(alpha: 0.08);

    return ListView(
      children: [
        for (final c in categories)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              clipBehavior: Clip.antiAlias,
              child: IosCardPress(
                onTap: () => onSelect(c.key),
                haptics: false,
                pressedScale: 1.0,
                borderRadius: BorderRadius.circular(10),
                baseColor: c.key == selected
                    ? cs.onSurface.withValues(alpha: 0.06)
                    : cs.onSurface.withValues(alpha: 0.03),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      iconFor(c.key),
                      size: 18,
                      color: c.key == selected
                          ? cs.onSurface.withValues(alpha: 0.9)
                          : cs.onSurface.withValues(alpha: 0.82),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        titleFor(c.key),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: AppFontWeights.semibold,
                          color: c.key == selected
                              ? cs.onSurface.withValues(alpha: 0.92)
                              : cs.onSurface.withValues(alpha: 0.88),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      fmtBytes(c.stats.bytes),
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> _cleanSessionFiles(
  BuildContext context, {
  required String Function(int) fmtBytes,
  required ValueChanged<bool> setClearing,
  required Future<void> Function() refresh,
}) async {
  final l10n = AppLocalizations.of(context)!;
  setClearing(true);
  try {
    final reclaimable = await StorageUsageService.measureOrphanSessionFiles(
      conversationIds: _conversationIdsOrNull(context),
    );
    if (!context.mounted) return;
    final confirmed = await _confirmStorageAction(
      context,
      title: l10n.storageSpaceClearConfirmTitle,
      message: l10n.storageSessionFilesCleanOrphansHint(
        fmtBytes(reclaimable.bytes),
      ),
      actionLabel: l10n.storageSpaceClearButton,
    );
    if (!confirmed || !context.mounted) return;

    final result = await StorageUsageService.clearOrphanSessionFiles();
    if (!context.mounted) return;
    final partial = result.failedDirectories > 0;
    showAppSnackBar(
      context,
      message: partial
          ? l10n.storageSpaceDeletedUploadsPartial(
              result.directories,
              result.failedDirectories,
            )
          : l10n.storageSpaceClearDone(l10n.storageSpaceCategorySessionFiles),
      type: partial ? NotificationType.warning : NotificationType.success,
    );
    await refresh();
  } catch (e) {
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: l10n.storageSpaceClearFailed(e.toString()),
      type: NotificationType.error,
    );
  } finally {
    if (context.mounted) setClearing(false);
  }
}

Future<bool> _confirmStorageAction(
  BuildContext context, {
  required String title,
  required String message,
  required String actionLabel,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.homePageCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(actionLabel),
          ),
        ],
      );
    },
  );
  return res ?? false;
}

class _CreationStorageCleanup extends StatefulWidget {
  const _CreationStorageCleanup({required this.refresh});
  final Future<void> Function() refresh;

  @override
  State<_CreationStorageCleanup> createState() =>
      _CreationStorageCleanupState();
}

class _CreationStorageCleanupState extends State<_CreationStorageCleanup> {
  bool _running = false;

  Future<void> _choose(MediaGenerationRunner runner) async {
    if (_running) return;
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    setState(() => _running = true);
    try {
      final date = await showIosDatePicker(
        context,
        title: l10n.creationStorageDate,
        firstDate: DateTime(2000),
        lastDate: now,
        initialDate: now.subtract(const Duration(days: 30)),
      );
      if (date == null || !mounted) return;
      final label = MaterialLocalizations.of(context).formatFullDate(date);
      final confirmed = await _confirmStorageAction(
        context,
        title: l10n.storageSpaceClearConfirmTitle,
        message: l10n.creationStorageConfirm(label),
        actionLabel: l10n.storageSpaceClearButton,
      );
      if (!confirmed || !mounted) return;
      final nextDay = DateTime(date.year, date.month, date.day + 1);
      final removed = await StorageUsageService.clearCreationBatches(
        runner,
        cutoff: nextDay.isBefore(now) ? nextDay : now,
      );
      if (!mounted) return;
      await widget.refresh();
      if (!mounted) return;
      showAppSnackBar(context, message: l10n.creationStorageRemoved(removed));
    } catch (_) {
      if (mounted) {
        await widget.refresh();
      }
      if (mounted) {
        showAppSnackBar(
          context,
          message: l10n.creationActionFailed,
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final runner = context.read<MediaGenerationRunner?>();
    return IosTileButton(
      label: AppLocalizations.of(context)!.creationStorageClean,
      icon: Lucide.Trash2,
      backgroundColor: Theme.of(context).colorScheme.primary,
      enabled: !_running && runner != null,
      onTap: () {
        if (runner != null) _choose(runner);
      },
    );
  }
}

class _CategoryDetail extends StatelessWidget {
  const _CategoryDetail({
    required this.uploads,
    required this.category,
    required this.title,
    required this.fmtBytes,
    required this.subTitleFor,
    required this.clearing,
    required this.onClearCache,
    required this.onClearOtherCache,
    required this.onClearSystemCache,
    required this.onClearLogs,
    required this.onClearLegacyChatData,
    required this.onClearRestoreTraces,
    required this.onClearDisplacedDatabases,
    required this.onClearFonts,
    required this.onClearLocalModels,
    required this.onCleanOrphanSessionFiles,
    required this.refreshReport,
  });

  final StorageUsageCategory category;
  final StorageUploadSession uploads;
  final String title;
  final String Function(int) fmtBytes;
  final String Function(String) subTitleFor;
  final bool clearing;
  final Future<void> Function({required bool avatarsOnly})? onClearCache;
  final Future<void> Function()? onClearOtherCache;
  final Future<void> Function()? onClearSystemCache;
  final Future<void> Function()? onClearLogs;
  final Future<void> Function()? onClearLegacyChatData;
  final Future<void> Function()? onClearRestoreTraces;
  final Future<void> Function()? onClearDisplacedDatabases;
  final Future<void> Function()? onClearFonts;
  final Future<void> Function()? onClearLocalModels;
  final Future<void> Function()? onCleanOrphanSessionFiles;
  final Future<void> Function() refreshReport;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final subtitle = fmtBytes(category.stats.bytes);
    final bool safeToClear =
        category.key == StorageUsageCategoryKey.cache ||
        category.key == StorageUsageCategoryKey.logs ||
        category.key == StorageUsageCategoryKey.legacyChatData ||
        category.key == StorageUsageCategoryKey.restoreTraces;
    final String hint = switch (category.key) {
      StorageUsageCategoryKey.legacyChatData =>
        l10n.storageSpaceLegacyChatDataHint,
      StorageUsageCategoryKey.restoreTraces =>
        l10n.storageSpaceRestoreTracesHint,
      StorageUsageCategoryKey.other => l10n.storageSpaceOtherHint,
      StorageUsageCategoryKey.creations => l10n.creationStorageHint,
      StorageUsageCategoryKey.workspaceFiles =>
        l10n.storageSpaceCategoryWorkspaceFilesHint,
      StorageUsageCategoryKey.sandboxEnvironment =>
        l10n.storageSpaceCategorySandboxEnvironmentHint,
      StorageUsageCategoryKey.skills => l10n.storageSpaceCategorySkillsHint,
      StorageUsageCategoryKey.sessionFiles =>
        l10n.storageSpaceCategorySessionFilesHint,
      _ =>
        safeToClear
            ? l10n.storageSpaceSafeToClearHint
            : l10n.storageSpaceNotSafeToClearHint,
    };

    Future<void> openManager(Widget page) async {
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => page));
      await refreshReport();
    }

    Widget? actions;
    if (category.key == StorageUsageCategoryKey.creations) {
      actions = _CreationStorageCleanup(refresh: refreshReport);
    } else if (category.key == StorageUsageCategoryKey.cache) {
      actions = Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          IosTileButton(
            label: l10n.storageSpaceClearAvatarCacheButton,
            icon: Lucide.User,
            backgroundColor: cs.primary,
            enabled: !clearing && onClearCache != null,
            onTap: () => onClearCache?.call(avatarsOnly: true),
          ),
          IosTileButton(
            label: l10n.storageSpaceClearCacheButton,
            icon: Lucide.Trash2,
            backgroundColor: cs.primary,
            enabled: !clearing && onClearCache != null,
            onTap: () => onClearCache?.call(avatarsOnly: false),
          ),
        ],
      );
    } else if (category.key == StorageUsageCategoryKey.logs) {
      actions = Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          IosTileButton(
            label: l10n.storageSpaceViewLogsButton,
            icon: Lucide.Eye,
            backgroundColor: cs.primary,
            onTap: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const LogViewerPage()));
            },
          ),
          IosTileButton(
            label: l10n.storageSpaceClearLogsButton,
            icon: Lucide.Trash2,
            backgroundColor: cs.primary,
            enabled: !clearing && onClearLogs != null,
            onTap: () => onClearLogs?.call(),
          ),
        ],
      );
    } else if (category.key == StorageUsageCategoryKey.legacyChatData) {
      actions = IosTileButton(
        label: l10n.storageSpaceClearLegacyChatDataButton,
        icon: Lucide.Trash2,
        backgroundColor: cs.primary,
        enabled: !clearing && onClearLegacyChatData != null,
        onTap: () => onClearLegacyChatData?.call(),
      );
    } else if (category.key == StorageUsageCategoryKey.restoreTraces) {
      actions = IosTileButton(
        label: l10n.storageSpaceClearRestoreTracesButton,
        icon: Lucide.Trash2,
        backgroundColor: cs.primary,
        enabled: !clearing && onClearRestoreTraces != null,
        onTap: () => onClearRestoreTraces?.call(),
      );
    } else if (category.key == StorageUsageCategoryKey.displacedDatabases) {
      actions = IosTileButton(
        label: l10n.storageSpaceClearDisplacedDatabasesButton,
        icon: Lucide.Trash2,
        backgroundColor: cs.error,
        enabled: !clearing && onClearDisplacedDatabases != null,
        onTap: () => onClearDisplacedDatabases?.call(),
      );
    } else if (category.key == StorageUsageCategoryKey.localSnapshots) {
      // Managed rather than cleared: each of these is a restorable copy, and
      // the screen that lists them can say what every one of them holds.
      actions = IosTileButton(
        label: l10n.localSnapshotManageCopies,
        icon: Lucide.ChevronRight,
        enabled: !clearing,
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const LocalSnapshotsPage()),
        ),
      );
    } else if (category.key == StorageUsageCategoryKey.workspaceFiles) {
      actions = IosTileButton(
        label: l10n.workspaceEntryManage,
        icon: Lucide.ChevronRight,
        enabled: !clearing,
        onTap: () => openManager(const WorkspacesPage()),
      );
    } else if (category.key == StorageUsageCategoryKey.sandboxEnvironment) {
      actions = IosTileButton(
        label: l10n.workspaceEnvTitle,
        icon: Lucide.ChevronRight,
        enabled: !clearing,
        onTap: () => openManager(const EnvironmentPage()),
      );
    } else if (category.key == StorageUsageCategoryKey.skills) {
      actions = IosTileButton(
        label: l10n.storageSpaceManageSkills,
        icon: Lucide.ChevronRight,
        enabled: !clearing,
        onTap: () => openManager(const SkillsPage()),
      );
    } else if (category.key == StorageUsageCategoryKey.sessionFiles) {
      actions = IosTileButton(
        label: l10n.storageSessionFilesCleanOrphans,
        icon: Lucide.Trash2,
        backgroundColor: cs.primary,
        enabled: !clearing && onCleanOrphanSessionFiles != null,
        onTap: () => onCleanOrphanSessionFiles?.call(),
      );
    }

    if (category.key == StorageUsageCategoryKey.images ||
        category.key == StorageUsageCategoryKey.files) {
      return _UploadManager(
        key: ValueKey(category.key),
        uploads: uploads,
        images: category.key == StorageUsageCategoryKey.images,
        category: category,
        title: title,
        refreshReport: refreshReport,
        fmtBytes: fmtBytes,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(fontSize: 16, fontWeight: AppFontWeights.emphasis),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12.5,
            color: cs.onSurface.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          hint,
          style: TextStyle(
            fontSize: 12.5,
            color: cs.onSurface.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 14),
        if (actions != null) actions,
        if (actions != null) const SizedBox(height: 14),
        if (StorageContentsList.supports(category.key))
          Expanded(
            child: StorageContentsList(category: category, fmtBytes: fmtBytes),
          ),
        if (!StorageContentsList.supports(category.key))
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (category.subcategories.isNotEmpty) ...[
                    Text(
                      l10n.storageSpaceBreakdownTitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final s in category.subcategories)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: cs.onSurface.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        subTitleFor(s.id),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: AppFontWeights.semibold,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        fmtBytes(s.stats.bytes),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.65,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (category.key ==
                                        StorageUsageCategoryKey.cache &&
                                    s.id == 'avatar_cache')
                                  _MiniActionButton(
                                    label: l10n.storageSpaceClearButton,
                                    enabled: !clearing,
                                    onTap: () =>
                                        onClearCache?.call(avatarsOnly: true),
                                  ),
                                if (category.key ==
                                        StorageUsageCategoryKey.cache &&
                                    s.id == 'other_cache')
                                  _MiniActionButton(
                                    label: l10n.storageSpaceClearButton,
                                    enabled: !clearing,
                                    onTap: () => onClearOtherCache?.call(),
                                  ),
                                if (category.key ==
                                        StorageUsageCategoryKey.cache &&
                                    s.id == 'system_cache')
                                  _MiniActionButton(
                                    label: l10n.storageSpaceClearButton,
                                    enabled: !clearing,
                                    onTap: () => onClearSystemCache?.call(),
                                  ),
                                if (category.key ==
                                        StorageUsageCategoryKey
                                            .legacyChatData &&
                                    s.path != null &&
                                    s.path!.isNotEmpty)
                                  _MiniActionButton(
                                    label: l10n
                                        .storageSpaceExportLegacyChatFileButton,
                                    enabled: true,
                                    onTap: () => _exportLegacyHiveFile(
                                      context,
                                      sourcePath: s.path!,
                                      fileName: s.id,
                                    ),
                                  ),
                                if (category.key ==
                                        StorageUsageCategoryKey.other &&
                                    s.id == 'fonts')
                                  _MiniActionButton(
                                    label: l10n.storageSpaceClearButton,
                                    enabled: !clearing && onClearFonts != null,
                                    onTap: () => onClearFonts?.call(),
                                  ),
                                if (category.key ==
                                        StorageUsageCategoryKey.other &&
                                    s.id == 'local_models')
                                  _MiniActionButton(
                                    label: l10n.storageSpaceClearButton,
                                    enabled:
                                        !clearing && onClearLocalModels != null,
                                    onTap: () => onClearLocalModels?.call(),
                                  ),
                              ],
                            ),
                            if (s.path != null && s.path!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                _wrapableFilePath(s.path!),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.35,
                                  color: cs.onSurface.withValues(alpha: 0.55),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _exportLegacyHiveFile(
    BuildContext context, {
    required String sourcePath,
    required String fileName,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final saved = await NativeFileSave.saveFileFromPath(
          sourcePath: sourcePath,
          fileName: fileName,
        );
        if (saved && context.mounted) {
          showAppSnackBar(
            context,
            message: l10n.storageSpaceExportDone(fileName),
            type: NotificationType.success,
          );
        }
        return;
      }
      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: l10n.backupPageExportToFile,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['hive'],
      );
      if (savePath == null) return;
      await File(savePath).parent.create(recursive: true);
      await File(sourcePath).copy(savePath);
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: l10n.storageSpaceExportDone(fileName),
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceExportFailed(e.toString()),
        type: NotificationType.error,
      );
    }
  }
}

class _UploadManager extends StatefulWidget {
  const _UploadManager({
    super.key,
    required this.uploads,
    required this.images,
    required this.category,
    required this.title,
    required this.refreshReport,
    required this.fmtBytes,
  });

  final bool images;
  final StorageUploadSession uploads;
  final StorageUsageCategory category;
  final String title;
  final Future<void> Function() refreshReport;
  final String Function(int) fmtBytes;

  @override
  State<_UploadManager> createState() => _UploadManagerState();
}

enum _StorageImageFilter { all, chat, tool, avatar }

enum _StorageEntrySort { newest, oldest, largest, smallest }

class _UploadManagerState extends State<_UploadManager> {
  ({String summary, String details, bool imageTypes})? _loadFailure;
  bool _deleting = false;
  List<StorageFileEntry> _entries = const <StorageFileEntry>[];
  List<StorageFileEntry> _visibleEntries = const <StorageFileEntry>[];
  final _selected = <String, StorageFileEntry>{};
  bool _showUsage = false;
  bool _imageTypesReady = false;
  bool get _filterPending =>
      widget.images &&
      _imageFilter != _StorageImageFilter.all &&
      !_imageTypesReady &&
      _loadFailure == null;
  _StorageImageFilter _imageFilter = _StorageImageFilter.all;
  _StorageEntrySort _sort = _StorageEntrySort.newest;

  bool get _selectMode =>
      _selected.isNotEmpty && (widget.images || !_showUsage || _usageReady);

  bool _canSelect(StorageFileEntry entry) {
    if (_loadFailure != null || entry.isProtected) return false;
    if (entry.isInUse == null) return widget.images || !_showUsage;
    return entry.canDelete ||
        (widget.images
            ? entry.canRemoveChatImage
            : entry.conversations.isNotEmpty);
  }

  bool get _usageReady => _entries.isNotEmpty && _entries.first.isInUse != null;
  int _request = 0;
  Timer? _changeTimer;
  StreamSubscription<void>? _databaseChanges;
  StreamSubscription<void>? _transientChanges;

  @override
  void initState() {
    super.initState();
    _watchReferences();
    _load();
  }

  void _watchReferences() {
    _databaseChanges?.cancel();
    _transientChanges?.cancel();
    if (!_showUsage) return;
    _databaseChanges = context
        .read<BusinessRepository?>()
        ?.attachmentChanges
        .listen(
          (_) => _referencesChanged(),
          onError: (Object error) {
            if (_loadFailure == null) _referencesChanged();
          },
        );
    _transientChanges = AttachmentFileLock.transientChanges.listen(
      (_) => _referencesChanged(),
    );
  }

  void _toggleUsage(bool value) {
    if (_deleting || value == _showUsage) return;
    setState(() {
      _showUsage = value;
      _watchReferences();
      _load(clearSelection: false);
    });
  }

  @override
  void didUpdateWidget(covariant _UploadManager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.category != oldWidget.category ||
        widget.uploads != oldWidget.uploads) {
      _load(clearSelection: widget.uploads != oldWidget.uploads);
    }
  }

  @override
  void dispose() {
    _changeTimer?.cancel();
    // Changes during the gap between detail routes have no subscriber. A
    // still-running directory walk must not become the next route's inventory.
    widget.uploads.invalidateDirectory();
    _databaseChanges?.cancel();
    _transientChanges?.cancel();
    super.dispose();
  }

  // Keep the last classified gallery usable while a fresh snapshot is read.
  // Selection is revalidated against the actual files when deleting.
  void _showDirectory(StorageUploadFiles files) {
    if (!widget.images || !_showUsage || !_usageReady || files.images.isEmpty) {
      _showFiles(files);
    }
  }

  void _showFiles(StorageUploadFiles files, {bool imageTypesReady = false}) {
    _imageTypesReady = imageTypesReady;
    _entries = widget.images ? files.images : files.files;
    _visibleEntries = _buildVisibleEntries();
    if (_selected.isNotEmpty) {
      final current = {
        for (final e in _entries)
          if (_selected.containsKey(e.path)) e.path: e,
      };
      _selected.removeWhere((path, selected) {
        final file = current[path];
        return file == null || !file.isSameFile(selected);
      });
    }
  }

  void _referencesChanged() {
    if (!mounted) return;
    widget.uploads.invalidateDirectory();
    _request++;
    if (_usageReady || _loadFailure != null) {
      setState(() {
        _loadFailure = null;
        _showDirectory(widget.uploads.directory);
      });
    }
    _changeTimer?.cancel();
    // Streaming changes can arrive in bursts. Refresh once they settle.
    _changeTimer = Timer(const Duration(milliseconds: 300), () {
      _changeTimer = null;
      if (mounted) _checkUsage(_request);
    });
  }

  void _load({bool clearSelection = true}) {
    _changeTimer?.cancel();
    _changeTimer = null;
    final request = ++_request;
    if (clearSelection) _selected.clear();
    _loadFailure = null;
    _showDirectory(widget.uploads.directory);
    // Paint the inventory already gathered by the overview before gathering
    // any live chat references or starting the SQLite worker.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _request == request) _checkUsage(request);
    });
  }

  Future<void> _checkUsage(int request, {bool refreshDirectory = true}) async {
    var readingTypes = false;
    bool current() =>
        mounted &&
        _request == request &&
        (!readingTypes || _imageFilter != _StorageImageFilter.all);
    try {
      final session = widget.uploads;
      final files = refreshDirectory
          ? await session.refreshDirectory()
          : session.directory;
      if (!mounted || _request != request) return;
      if (files == null) {
        _referencesChanged();
        return;
      }
      if (refreshDirectory &&
          !identical(_entries, widget.images ? files.images : files.files)) {
        setState(() => _showDirectory(files));
      }
      if (_entries.isEmpty) return;
      final checkingUsage = _showUsage;
      if (!checkingUsage && _imageFilter == _StorageImageFilter.all) return;
      readingTypes = !checkingUsage;
      final checked = checkingUsage
          ? await session.inspect()
          : await session.classifyImages();
      if (current()) {
        setState(() {
          _loadFailure = null;
          _showFiles(
            checked,
            imageTypesReady: !identical(checked, session.directory),
          );
          if (_selected.isNotEmpty && !_filterPending) {
            final selectable = _visibleEntries
                .where(_canSelect)
                .map((e) => e.path)
                .toSet();
            _selected.removeWhere((path, _) => !selectable.contains(path));
          }
        });
        if (_entries.isNotEmpty &&
            (checkingUsage ? !_usageReady : _filterPending)) {
          _referencesChanged();
        }
      }
    } catch (error, stack) {
      if (!current()) return;
      // A FormatException's source can contain the private message payload.
      final message = error is FormatException
          ? error.message
          : error.toString();
      final reason = LogRedactor.redactText(message.split('\n').first);
      final type = error.runtimeType.toString();
      final summary = reason.startsWith(type) ? reason : '$type: $reason';
      final details = '$summary\n$stack';
      FlutterLogger.log(details, tag: 'StorageAttachments');
      setState(() {
        _loadFailure = (
          summary: summary,
          details: details,
          imageTypes: readingTypes,
        );
        _selected.clear();
        _showFiles(widget.uploads.directory);
      });
    }
  }

  Future<void> _copyLoadFailure(String details) async {
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: details));
    } on Exception {
      copied = false;
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    showAppSnackBar(
      context,
      message: copied
          ? l10n.chatMessageWidgetCopiedToClipboard
          : l10n.storageSpaceCopyErrorFailed,
      type: copied ? NotificationType.success : NotificationType.error,
    );
  }

  List<StorageFileEntry> _buildVisibleEntries() {
    if (!widget.images) return _entries;
    final filter = _imageFilter;
    if (filter == _StorageImageFilter.all &&
        _sort == _StorageEntrySort.newest) {
      return _entries;
    }

    final entries = _entries.where((entry) {
      return switch (filter) {
        _StorageImageFilter.all => true,
        _StorageImageFilter.chat => entry.imageKind == StorageImageKind.chat,
        _StorageImageFilter.tool => entry.imageKind == StorageImageKind.tool,
        _StorageImageFilter.avatar =>
          entry.imageKind == StorageImageKind.avatar,
      };
    }).toList();

    entries.sort((a, b) {
      final order = switch (_sort) {
        _StorageEntrySort.newest => b.modifiedAt.compareTo(a.modifiedAt),
        _StorageEntrySort.oldest => a.modifiedAt.compareTo(b.modifiedAt),
        _StorageEntrySort.largest => b.bytes.compareTo(a.bytes),
        _StorageEntrySort.smallest => a.bytes.compareTo(b.bytes),
      };
      return order != 0 ? order : a.path.compareTo(b.path);
    });
    return entries;
  }

  void _setImageFilter(_StorageImageFilter filter) {
    if (_deleting || _imageFilter == filter) return;
    setState(() {
      if (_loadFailure?.imageTypes == true) _loadFailure = null;
      _imageFilter = filter;
      _visibleEntries = _buildVisibleEntries();
      _selected.clear();
    });
    if (!_showUsage && filter != _StorageImageFilter.all) {
      unawaited(_checkUsage(_request, refreshDirectory: false));
    }
  }

  void _setSort(_StorageEntrySort sort) {
    if (_sort == sort) return;
    setState(() {
      _sort = sort;
      _visibleEntries = _buildVisibleEntries();
    });
  }

  void _toggleSelect(StorageFileEntry entry) {
    if (widget.images && _deleting || !_canSelect(entry)) {
      return;
    }
    setState(() {
      if (_selected.containsKey(entry.path)) {
        _selected.remove(entry.path);
      } else {
        _selected[entry.path] = entry;
      }
    });
  }

  void _selectAll(Iterable<StorageFileEntry> entries) {
    setState(() {
      _selected
        ..clear()
        ..addEntries(entries.where(_canSelect).map((e) => MapEntry(e.path, e)));
    });
  }

  void _clearSelection() {
    setState(() => _selected.clear());
  }

  Future<bool> _confirmDeletion({
    required String message,
    StorageFileEntry? chatImage,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    OpenConversationMessage? source;
    final ok = await showAppDialog<bool>(
      context,
      maxWidth: 420,
      waitForExit: true,
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chatImage == null)
                Text(message)
              else ...[
                Text(
                  l10n.storageAttachmentDetailsTitle,
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                if (chatImage.canRemoveChatImage) ...[
                  const SizedBox(height: 12),
                  Text(l10n.storageAttachmentDeleteLocalImageConfirm),
                ],
                const SizedBox(height: 12),
                Flexible(
                  child: StorageImageSources(
                    entry: chatImage,
                    onFound: (chat, message) {
                      source = OpenConversationMessage(chat, message);
                      Navigator.of(ctx).pop(false);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  IosTileButton(
                    label: l10n.homePageCancel,
                    icon: Lucide.X,
                    onTap: () => Navigator.of(ctx).pop(false),
                  ),
                  if (chatImage == null || chatImage.canRemoveChatImage)
                    IosTileButton(
                      label: chatImage == null
                          ? l10n.homePageDelete
                          : l10n.storageAttachmentDeleteLocalImage,
                      icon: Lucide.Trash2,
                      backgroundColor: Theme.of(ctx).colorScheme.error,
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return false;
    if (source case final target?) {
      final chat = context.read<ChatService?>();
      if (ModalRoute.of(context)?.isCurrent != false &&
          chat != null &&
          !chat.isTemporaryConversation(chat.currentConversationId) &&
          !chat.isTemporaryConversation(target.conversationId)) {
        ChatActionBus.instance.fireNavigation(target);
      }
      return false;
    }
    return ok == true;
  }

  Future<void> _deleteSelected({
    StorageFileEntry? chatImage,
    bool unusedOnly = false,
  }) async {
    if (_deleting) return;
    final selected = chatImage != null
        ? [chatImage]
        : unusedOnly
        ? _visibleEntries.where((entry) => entry.canDelete).toList()
        : _selected.values.toList();
    if (selected.isEmpty) return;
    final count = selected.length;
    final l10n = AppLocalizations.of(context)!;
    final chat = context.read<ChatService?>();
    final category = widget.category.key;
    bool current() =>
        mounted &&
        widget.category.key == category &&
        ModalRoute.of(context)?.isCurrent != false;
    setState(() => _deleting = true);
    try {
      final int deleted;
      String? notice;
      if (unusedOnly) {
        if (!await _confirmDeletion(
              message: l10n.storageAttachmentDeleteConfirm(count),
            ) ||
            !current()) {
          return;
        }
        deleted = await StorageUsageService.deleteUploadFiles(
          selected.map((e) => e.path),
          images: widget.images,
        );
      } else {
        ChatAttachmentRemoval? result;
        if (chatImage != null) {
          if (!await _confirmDeletion(message: '', chatImage: chatImage) ||
              !current()) {
            return;
          }
          await chat?.composerDrafts?.flush();
          result = await StorageUsageService.removeChatImage(
            chatImage,
            deletedLabel: l10n.storageAttachmentImageDeleted,
          );
        } else {
          bool selectionCurrent() =>
              current() &&
              selected.every((e) => identical(_selected[e.path], e));
          // The default action approves the selection across all chats. No
          // reference lookup or draft flush is needed to open or cancel it.
          final quick = !_showUsage;
          if (quick &&
              (!await _confirmDeletion(
                    message: l10n.storageSpaceDeleteUploadsConfirmMessage(
                      count,
                    ),
                  ) ||
                  !selectionCurrent())) {
            return;
          }
          await chat?.composerDrafts?.flush();
          if (!selectionCurrent()) return;
          result = await StorageUsageService.removeChatAttachments(
            selected,
            deletedLabel: widget.images
                ? l10n.storageAttachmentImageDeleted
                : l10n.storageAttachmentFileDeleted,
            confirm: (preview) async {
              if (quick) return true;
              if (!selectionCurrent()) return false;
              final kept = count - preview.count;
              final chats = preview.conversations.length;
              final message = [
                widget.images
                    ? l10n.storageImagesConfirmRemoval(preview.count, chats)
                    : l10n.storageFilesConfirmRemoval(preview.count, chats),
                if (kept > 0) l10n.storageAttachmentKeptCount(kept),
              ].join('\n\n');
              if (!await _confirmDeletion(message: message) ||
                  !selectionCurrent()) {
                return false;
              }
              await chat?.composerDrafts?.flush();
              return selectionCurrent();
            },
          );
        }
        if (result == null) return;
        await chat?.refreshRemovedChatAttachments(
          result.conversations,
          result.changedRevisions,
        );
        deleted = result.paths.length;
        if (mounted && result.paths.isNotEmpty) {
          final removed = result.paths;
          widget.uploads.removeAttachments(removed);
          setState(() {
            _entries = _entries
                .where((e) => !removed.contains(e.path))
                .toList();
            _visibleEntries = _buildVisibleEntries();
          });
        }
        if (result.copiesPending) {
          notice = l10n.storageAttachmentCopiesPending;
        }
        if (widget.images && result.frozen && count == 1) {
          notice = l10n.storageAttachmentImageFrozen;
        }
        if (count == 1 && deleted == 0) {
          notice ??= l10n.storageAttachmentRetained;
        }
      }
      if (!mounted) return;
      _clearSelection();
      showAppSnackBar(
        context,
        message:
            notice ??
            (deleted < count
                ? l10n.storageSpaceDeletedUploadsPartial(
                    deleted,
                    count - deleted,
                  )
                : l10n.storageSpaceDeletedUploadsDone(deleted)),
        type: notice != null || deleted < count
            ? NotificationType.warning
            : NotificationType.success,
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.storageSpaceClearFailed(error.toString()),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
    if (mounted) await widget.refreshReport();
  }

  Future<void> _openImageViewer(
    List<StorageFileEntry> entries,
    int initialIndex,
  ) async {
    final images = entries.map((e) => e.path).toList(growable: false);
    final route = PlatformUtils.isDesktopTarget
        ? PageRouteBuilder(
            pageBuilder: (_, __, ___) =>
                ImageViewerPage(images: images, initialIndex: initialIndex),
            transitionDuration: const Duration(milliseconds: 180),
            reverseTransitionDuration: const Duration(milliseconds: 160),
            transitionsBuilder: (ctx, anim, sec, child) {
              final curved = CurvedAnimation(
                parent: anim,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
              return FadeTransition(opacity: curved, child: child);
            },
          )
        : MaterialPageRoute(
            builder: (_) =>
                ImageViewerPage(images: images, initialIndex: initialIndex),
          );
    await Navigator.of(context).push(route);
  }

  Future<void> _openFile(String path) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final res = await OpenFilex.open(path);
      if (res.type != ResultType.done) {
        if (!mounted) return;
        showAppSnackBar(
          context,
          message: l10n.chatMessageWidgetCannotOpenFile(res.message),
          type: NotificationType.error,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.chatMessageWidgetOpenFileError(e.toString()),
        type: NotificationType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final entries = _visibleEntries;
    final actions = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        Semantics(
          button: true,
          toggled: _showUsage,
          enabled: !_deleting,
          child: IosTileButton(
            label: l10n.storageAttachmentShowUsage,
            icon: _showUsage ? Lucide.Eye : Lucide.EyeOff,
            backgroundColor: _showUsage ? cs.primary : null,
            enabled: !_deleting,
            onTap: () => _toggleUsage(!_showUsage),
          ),
        ),
        if (entries.isNotEmpty && _loadFailure == null) ...[
          if (_showUsage)
            IosTileButton(
              label: l10n.storageAttachmentCleanUnused,
              icon: Lucide.Trash2,
              enabled:
                  _usageReady && !_deleting && entries.any((e) => e.canDelete),
              onTap: () => _deleteSelected(unusedOnly: true),
            ),
          IosTileButton(
            label: _selectMode && !widget.images
                ? l10n.storageSpaceClearSelection
                : l10n.storageSpaceSelectAll,
            icon: _selectMode && !widget.images
                ? Lucide.XCircle
                : Lucide.CheckSquare,
            backgroundColor: cs.primary,
            enabled: !_deleting && !_filterPending && entries.any(_canSelect),
            onTap: _selectMode && !widget.images
                ? _clearSelection
                : () => _selectAll(entries),
          ),
          if (!widget.images)
            IosTileButton(
              label: l10n.homePageDelete,
              icon: Lucide.Trash2,
              backgroundColor: cs.error,
              enabled: !_deleting && _selectMode,
              onTap: _deleteSelected,
            ),
        ],
      ],
    );

    final content = CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.fmtBytes(
                  entries.fold<int>(0, (sum, entry) => sum + entry.bytes),
                ),
                key: const ValueKey('storage-visible-bytes'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: cs.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              if (_loadFailure case final failure?) ...[
                Text(
                  _entries.isEmpty || failure.imageTypes
                      ? l10n.storageSpaceLoadFailed
                      : l10n.storageAttachmentCheckFailed,
                ),
                const SizedBox(height: 6),
                Text(
                  failure.summary,
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                IosTileButton(
                  icon: Lucide.Copy,
                  label: l10n.storageSpaceCopyErrorDetails,
                  onTap: () => _copyLoadFailure(failure.details),
                ),
              ] else if (_entries.isNotEmpty && (_showUsage || _deleting))
                Text(
                  _deleting && !_showUsage
                      ? l10n.storageAttachmentDeleting
                      : _deleting || !_usageReady
                      ? l10n.storageAttachmentChecking
                      : widget.images
                      ? l10n.storageAttachmentImagesCleanupHint
                      : l10n.storageAttachmentFilesCleanupHint,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              const SizedBox(height: 12),
              if (widget.images) ...[
                _StorageImageOrganizer(
                  imageFilter: _imageFilter,
                  sort: _sort,
                  onImageChanged: _deleting ? null : _setImageFilter,
                  onSortChanged: _setSort,
                ),
                const SizedBox(height: 12),
              ],
              actions,
              const SizedBox(height: 12),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _selectMode && !widget.images
                  ? l10n.storageSpaceSelectedCount(_selected.length)
                  : l10n.storageSpaceUploadsCount(entries.length),
              style: TextStyle(
                fontSize: 12.5,
                color: cs.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
        ),
        if (entries.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: _filterPending && _entries.isNotEmpty
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      l10n.storageSpaceNoUploads,
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
            ),
          )
        else if (widget.images)
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 140,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final e = entries[index];
                final selected = _selectMode && _selected.containsKey(e.path);
                return _ImageTile(
                  key: ValueKey('storage-image-${e.path}'),
                  entry: e,
                  selected: selected,
                  selectable: _canSelect(e),
                  onShowDetails: e.conversations.isNotEmpty && !_deleting
                      ? () => _deleteSelected(chatImage: e)
                      : null,
                  onToggle: () => _toggleSelect(e),
                  onTap: () {
                    if (_selectMode && _canSelect(e)) {
                      _toggleSelect(e);
                    } else {
                      _openImageViewer(entries, index);
                    }
                  },
                  onLongPress: () => _toggleSelect(e),
                );
              }, childCount: entries.length),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final e = entries[index];
              final selected = _selectMode && _selected.containsKey(e.path);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FileRow(
                  entry: e,
                  selectable: _canSelect(e),
                  selected: selected,
                  fmtBytes: widget.fmtBytes,
                  onTap: () {
                    if (_selectMode && _canSelect(e)) {
                      _toggleSelect(e);
                    } else {
                      _openFile(e.path);
                    }
                  },
                  onLongPress: () => _toggleSelect(e),
                  onToggle: () => _toggleSelect(e),
                ),
              );
            }, childCount: entries.length),
          ),
      ],
    );
    return SelectionBackScope(
      selecting: _selectMode,
      onCancel: _clearSelection,
      child: !widget.images
          ? content
          : Column(
              children: [
                Expanded(child: content),
                if (_selectMode)
                  ColoredBox(
                    color: cs.surface,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            IosIconButton(
                              icon: Lucide.X,
                              size: 18,
                              minSize: 40,
                              semanticLabel: l10n.storageSpaceClearSelection,
                              onTap: _clearSelection,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                l10n.storageSpaceSelectedCount(
                                  _selected.length,
                                ),
                              ),
                            ),
                            IosTileButton(
                              label: l10n.homePageDelete,
                              icon: Lucide.Trash2,
                              backgroundColor: cs.error,
                              enabled: !_deleting && !_filterPending,
                              onTap: _deleteSelected,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _StorageImageOrganizer extends StatelessWidget {
  const _StorageImageOrganizer({
    required this.imageFilter,
    required this.sort,
    required this.onImageChanged,
    required this.onSortChanged,
  });

  final _StorageImageFilter imageFilter;
  final _StorageEntrySort sort;
  final ValueChanged<_StorageImageFilter>? onImageChanged;
  final ValueChanged<_StorageEntrySort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        _StorageChoiceRow<_StorageImageFilter>(
          label: l10n.storageSpaceImageTypeLabel,
          value: imageFilter,
          options: [
            (_StorageImageFilter.all, l10n.storageSpaceImageTypeAll),
            (_StorageImageFilter.chat, l10n.storageSpaceImageTypeChat),
            (_StorageImageFilter.tool, l10n.storageSpaceImageTypeTool),
            (_StorageImageFilter.avatar, l10n.storageSpaceImageTypeAvatar),
          ],
          onChanged: onImageChanged,
        ),
        const SizedBox(height: 8),
        _StorageChoiceRow<_StorageEntrySort>(
          label: l10n.storageSpaceSortLabel,
          value: sort,
          options: [
            (_StorageEntrySort.newest, l10n.storageSpaceSortNewest),
            (_StorageEntrySort.oldest, l10n.storageSpaceSortOldest),
            (_StorageEntrySort.largest, l10n.storageSpaceSortLargest),
            (_StorageEntrySort.smallest, l10n.storageSpaceSortSmallest),
          ],
          onChanged: onSortChanged,
        ),
      ],
    );
  }
}

class _StorageChoiceRow<T> extends StatelessWidget {
  const _StorageChoiceRow({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final shellColor = cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.05);
    final selectedColor = cs.primary.withValues(alpha: isDark ? 0.22 : 0.13);

    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: shellColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int index = 0; index < options.length; index++) ...[
                      Semantics(
                        button: true,
                        enabled: onChanged != null,
                        selected: options[index].$1 == value,
                        child: IosCardPress(
                          onTap: onChanged == null
                              ? null
                              : () => onChanged!(options[index].$1),
                          haptics: false,
                          pressedScale: 1.0,
                          borderRadius: BorderRadius.circular(8),
                          baseColor: options[index].$1 == value
                              ? selectedColor
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Text(
                            options[index].$2,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: AppFontWeights.semibold,
                              color: options[index].$1 == value
                                  ? cs.primary
                                  : cs.onSurface.withValues(alpha: 0.72),
                            ),
                          ),
                        ),
                      ),
                      if (index != options.length - 1) const SizedBox(width: 2),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    super.key,
    required this.entry,
    required this.selected,
    required this.selectable,
    required this.onToggle,
    required this.onTap,
    required this.onLongPress,
    this.onShowDetails,
  });

  static const _maxTileEdge = 1024;
  static const _maxDecodeEdge = 4096;

  final StorageFileEntry entry;
  final bool selected;
  final bool selectable;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onShowDetails;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cs = Theme.of(context).colorScheme;
        final border = cs.onSurface.withValues(alpha: 0.10);
        final dpr = MediaQuery.of(context).devicePixelRatio;
        final side = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : 140.0;
        final cachePx = (side * dpr).clamp(64, _maxTileEdge).round();

        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? cs.primary.withValues(alpha: 0.55) : border,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: IosCardPress(
            onTap: onTap,
            onLongPress: onLongPress,
            haptics: false,
            pressedScale: 1.0,
            borderRadius: BorderRadius.circular(12),
            baseColor: cs.onSurface.withValues(alpha: 0.03),
            padding: EdgeInsets.zero,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  image: SafeResizeImage.wrap(
                    FileImage(File(entry.path)),
                    width: cachePx,
                    height: cachePx,
                    fit: SafeResizeFit.cover,
                    maxEdge: _maxDecodeEdge,
                    maxPixels: _maxTileEdge * _maxTileEdge,
                  ),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.low,
                  errorBuilder: (_, __, ___) {
                    return Container(
                      color: cs.onSurface.withValues(alpha: 0.04),
                      alignment: Alignment.center,
                      child: Icon(
                        Lucide.ImageOff,
                        size: 18,
                        color: cs.onSurface.withValues(alpha: 0.55),
                      ),
                    );
                  },
                ),
                if (entry.canDelete || entry.conversations.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ColoredBox(
                      color: cs.surface.withValues(alpha: 0.94),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: _AttachmentStatus(
                          entry: entry,
                          onShowDetails: onShowDetails,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: !selectable
                      ? const _StorageInUseLabel()
                      : IosCheckbox(
                          value: selected,
                          size: 20,
                          semanticLabel: entry.name,
                          hitTestSize: 40,
                          visualAlignment: Alignment.topRight,
                          borderWidth: 1.6,
                          activeColor: cs.primary,
                          borderColor: cs.primary.withValues(alpha: 0.55),
                          onChanged: (_) => onToggle(),
                          enableHaptics: false,
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AttachmentStatus extends StatelessWidget {
  const _AttachmentStatus({required this.entry, this.onShowDetails});
  final StorageFileEntry entry;
  final VoidCallback? onShowDetails;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pending = entry.pendingDeletionAt;
    final text = entry.conversations.isNotEmpty
        ? l10n.storageAttachmentConversations(
            entry.conversations.values.join(', '),
          )
        : entry.isInUse == true
        ? l10n.storageSpaceImageInUse
        : pending != null
        ? l10n.storageAttachmentPending(
            MaterialLocalizations.of(
              context,
            ).formatMediumDate(pending.toLocal()),
          )
        : l10n.storageAttachmentUnused;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap:
          onShowDetails ??
          () => showAppDialog<void>(
            context,
            maxWidth: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppDialogHeader(title: l10n.storageAttachmentDetailsTitle),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .5,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Text(text),
                  ),
                ),
              ],
            ),
          ),
      child: Tooltip(
        message: text,
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _StorageInUseLabel extends StatelessWidget {
  const _StorageInUseLabel();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: AppLocalizations.of(context)!.storageAttachmentProtectedHint,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          AppLocalizations.of(context)!.storageSpaceImageInUse,
          style: TextStyle(fontSize: 11, color: cs.onSurface),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.entry,
    required this.selected,
    required this.selectable,
    required this.fmtBytes,
    required this.onTap,
    required this.onLongPress,
    required this.onToggle,
  });

  final StorageFileEntry entry;
  final bool selected;
  final bool selectable;
  final String Function(int) fmtBytes;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final border = cs.onSurface.withValues(alpha: 0.08);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: IosCardPress(
        onTap: onTap,
        onLongPress: onLongPress,
        haptics: false,
        pressedScale: 1.0,
        borderRadius: BorderRadius.circular(12),
        baseColor: cs.onSurface.withValues(alpha: 0.03),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (!selectable && entry.isInUse == true)
              const _StorageInUseLabel()
            else if (selectable)
              IosCheckbox(
                value: selected,
                size: 20,
                hitTestSize: 22,
                borderWidth: 1.6,
                activeColor: cs.primary,
                borderColor: cs.primary.withValues(alpha: 0.55),
                onChanged: (_) => onToggle(),
                enableHaptics: false,
              ),
            const SizedBox(width: 10),
            Icon(
              Lucide.Paperclip,
              size: 18,
              color: cs.onSurface.withValues(alpha: 0.82),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: AppFontWeights.semibold,
                      color: cs.onSurface.withValues(alpha: 0.88),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${fmtBytes(entry.bytes)} · ${_fmtTime(entry.modifiedAt)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (entry.canDelete || entry.conversations.isNotEmpty)
                    _AttachmentStatus(entry: entry),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmtTime(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}

class _MiniActionButton extends StatelessWidget {
  const _MiniActionButton({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color fg = enabled
        ? cs.primary
        : cs.onSurface.withValues(alpha: 0.35);
    final Color bg = enabled
        ? cs.primary.withValues(alpha: 0.12)
        : cs.onSurface.withValues(alpha: 0.03);
    final Color border = enabled
        ? cs.primary.withValues(alpha: 0.35)
        : cs.onSurface.withValues(alpha: 0.10);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: AppFontWeights.semibold,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _TactileIconButton extends StatefulWidget {
  const _TactileIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 22,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final double size;

  @override
  State<_TactileIconButton> createState() => _TactileIconButtonState();
}

class _TactileIconButtonState extends State<_TactileIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final base = widget.color;
    final pressColor = base.withValues(alpha: 0.7);
    final icon = Icon(
      widget.icon,
      size: widget.size,
      color: _pressed ? pressColor : base,
    );

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          Haptics.light();
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: icon,
        ),
      ),
    );
  }
}

String _wrapableFilePath(String path) {
  return path.replaceAllMapped(RegExp(r'[/\\]'), (m) => '${m[0]}\u200B');
}

Widget _iosDivider(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return Divider(
    height: 6,
    thickness: 0.6,
    indent: 54,
    endIndent: 12,
    color: cs.outlineVariant.withValues(alpha: 0.18),
  );
}

Widget _iosNavRow(
  BuildContext context, {
  required IconData icon,
  required String label,
  required String detailText,
  Widget? trailing,
  required VoidCallback onTap,
}) {
  final cs = Theme.of(context).colorScheme;
  return IosCardPress(
    onTap: onTap,
    pressedScale: 1.0,
    borderRadius: BorderRadius.zero,
    baseColor: Colors.transparent,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    child: Row(
      children: [
        SizedBox(
          width: 36,
          child: Icon(
            icon,
            size: 20,
            color: cs.onSurface.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              color: cs.onSurface.withValues(alpha: 0.9),
              fontWeight: AppFontWeights.medium,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Text(
            detailText,
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 6),
          trailing,
          const SizedBox(width: 6),
        ],
        Icon(
          Lucide.ChevronRight,
          size: 16,
          color: cs.onSurface.withValues(alpha: 0.75),
        ),
      ],
    ),
  );
}
