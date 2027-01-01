import 'mcp_presentation_fields.dart';
import '../../../core/models/mcp_presentation.dart';
import 'package:flutter/material.dart';
import '../../../core/services/mcp/stdio_arguments.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import 'mcp_environment_picker.dart';
import 'mcp_oauth_settings.dart';
import 'mcp_workspace_binding_field.dart';
import '../../settings/widgets/client_certificate_field.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/settings_provider.dart';
import 'dart:math' as math;
import '../../../core/services/haptics.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../core/providers/mcp_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tile_button.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';

class _HeaderEntry {
  final TextEditingController key;
  final TextEditingController value;
  _HeaderEntry(this.key, this.value);
  void dispose() {
    key.dispose();
    value.dispose();
  }
}

Future<void> showMcpServerEditSheet(
  BuildContext context, {
  String? serverId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.overlaySurface,
    // Match provider sheet corner radius
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => _McpServerEditSheet(serverId: serverId),
  );
}

class _McpServerEditSheet extends StatefulWidget {
  const _McpServerEditSheet({this.serverId});
  final String? serverId;

  @override
  State<_McpServerEditSheet> createState() => _McpServerEditSheetState();
}

class _McpServerEditSheetState extends State<_McpServerEditSheet>
    with SingleTickerProviderStateMixin {
  late final bool isEdit = widget.serverId != null;
  TabController? _tab;

  late final McpOAuthFormController _oauth;
  McpServerConfig? _original;
  bool _enabled = true;
  McpServerIcon? _icon;
  String? _groupId;
  final _nameCtrl = TextEditingController();
  McpTransportType _transport = McpTransportType.http;
  final _urlCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  final _argsCtrl = TextEditingController();
  String? _argsError;
  final _cwdCtrl = TextEditingController();
  String? _workspaceId;
  bool _followWorkspace = false;
  final List<_HeaderEntry> _env = [];
  final List<_HeaderEntry> _headers = [];
  String? _clientCertificateId;

  @override
  void initState() {
    super.initState();
    _oauth = McpOAuthFormController(
      widget.serverId == null
          ? null
          : context.read<McpProvider>().getById(widget.serverId!),
    );
    if (isEdit) {
      _tab = TabController(length: 2, vsync: this);
      _tab!.addListener(_onTabChanged);
      final server = context.read<McpProvider>().getById(widget.serverId!)!;
      _original = server;
      final presentation = context.read<McpProvider>().presentationFor(
        server.id,
      );
      _icon = presentation.icon;
      _groupId = presentation.groupId;
      _enabled = server.enabled;
      _nameCtrl.text = server.name;
      _transport = server.transport;
      _urlCtrl.text = server.url;
      _clientCertificateId = server.clientCertificateId;
      _cmdCtrl.text = server.command ?? '';
      _argsCtrl.text = StdioArguments.format(server.args);
      _cwdCtrl.text = server.workingDirectory ?? '';
      _workspaceId = server.workspaceId;
      _followWorkspace = server.followConversationWorkspace;
      server.env.forEach(
        (k, v) => _env.add(
          _HeaderEntry(
            TextEditingController(text: k),
            TextEditingController(text: v),
          ),
        ),
      );
      server.headers.forEach((k, v) {
        _headers.add(
          _HeaderEntry(
            TextEditingController(text: k),
            TextEditingController(text: v),
          ),
        );
      });
    }
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _oauth.dispose();
    _tab?.removeListener(_onTabChanged);
    _tab?.dispose();
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _cmdCtrl.dispose();
    _argsCtrl.dispose();
    _cwdCtrl.dispose();
    for (final entry in _env) {
      entry.dispose();
    }
    for (final h in _headers) {
      h.dispose();
    }
    super.dispose();
  }

  // Match provider sheet switch row style
  Widget _switchRow({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 14, fontWeight: AppFontWeights.medium),
          ),
        ),
        IosSwitch(value: value, onChanged: onChanged),
      ],
    );
  }

  // Simple iOS-style card wrapper, same as provider sheet

  Widget _inputRow({
    required String label,
    required TextEditingController controller,
    String? hint,
    int maxLines = 1,
    bool literalInput = false,
  }) {
    return IosFormTextField(
      label: label,
      controller: controller,
      hintText: hint,
      inlineLabel: false,
      maxLines: maxLines,
      minLines: 1,
      outerPadding: EdgeInsets.zero,
      autocorrect: !literalInput,
      enableSuggestions: !literalInput,
    );
  }

  // Segmented choice bar (like top tabs), used for transport type
  Widget _transportPicker() {
    final types = [
      McpTransportType.http,
      McpTransportType.sse,
      if (context.watch<McpProvider>().supportsStdio) McpTransportType.stdio,
    ];
    return _SegChoiceBar(
      labels: [
        for (final type in types)
          switch (type) {
            McpTransportType.http => 'HTTP',
            McpTransportType.sse => 'SSE',
            _ => AppLocalizations.of(context)!.mcpTransportOptionStdio,
          },
      ],
      selectedIndex: types.indexOf(_transport),
      onSelected: (i) => setState(() => _transport = types[i]),
    );
  }

  Widget _basicForm() {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isBuiltin = isEdit && _transport == McpTransportType.inmemory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          dividers: true,
          children: [
            _switchRow(
              label: l10n.mcpServerEditSheetEnabledLabel,
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        McpPresentationFields(
          server: isEdit
              ? context.read<McpProvider>().getById(widget.serverId!)
              : null,
          icon: _icon,
          groupId: _groupId,
          onIconChanged: (value) => setState(() => _icon = value),
          onGroupChanged: (value) => setState(() => _groupId = value),
        ),
        const SizedBox(height: 10),
        if (isBuiltin)
          SectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            dividers: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Text(
                      l10n.mcpServerEditSheetNameLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: AppFontWeights.medium,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _nameCtrl.text,
                        style: TextStyle(fontWeight: AppFontWeights.semibold),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          )
        else ...[
          _inputRow(
            label: l10n.mcpServerEditSheetNameLabel,
            controller: _nameCtrl,
            hint: 'My MCP',
          ),
          const SizedBox(height: 10),
          Text(
            l10n.mcpServerEditSheetTransportLabel,
            style: TextStyle(fontSize: 13, fontWeight: AppFontWeights.medium),
          ),
          const SizedBox(height: 6),
          _transportPicker(),
          const SizedBox(height: 10),
          if (_transport == McpTransportType.stdio) ...[
            McpWorkspaceBindingField(
              workspaceId: _workspaceId,
              onChanged: (id) => setState(() => _workspaceId = id),
              followConversation: _followWorkspace,
              onFollowChanged: (value) =>
                  setState(() => _followWorkspace = value),
            ),
            _inputRow(
              label: l10n.mcpServerEditSheetStdioCommandLabel,
              controller: _cmdCtrl,
              literalInput: true,
              hint: 'npx',
            ),
            const SizedBox(height: 10),
            _argumentsEditor(),
            const SizedBox(height: 10),
            _inputRow(
              label: l10n.mcpServerEditSheetStdioWorkingDirectoryLabel,
              controller: _cwdCtrl,
              literalInput: true,
              hint: _followWorkspace
                  ? null
                  : (_workspaceId == null ? '/root' : '/workspace'),
            ),
            const SizedBox(height: 16),
            Text(l10n.mcpServerEditSheetStdioEnvironmentTitle),
            const SizedBox(height: 8),
            Text(
              l10n.mcpEnvironmentHint,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            _headersEditor(entries: _env, isStdio: true),
            const SizedBox(height: 8),
            IosTileButton(
              icon: Lucide.Download,
              label: l10n.mcpImportEnvironment,
              onTap: _importEnvironment,
            ),
          ] else ...[
            _inputRow(
              label: l10n.mcpServerEditSheetUrlLabel,
              controller: _urlCtrl,
              hint: _transport == McpTransportType.sse
                  ? 'http://localhost:3000/sse'
                  : 'http://localhost:3000',
            ),
            McpOAuthSettings(controller: _oauth),
            const SizedBox(height: 16),
            Text(
              l10n.clientCertificateFieldLabel,
              style: TextStyle(
                fontSize: 13,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
            const SizedBox(height: 8),
            ClientCertificateField(
              value: _clientCertificateId,
              onChanged: (id) => setState(() => _clientCertificateId = id),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.mcpServerEditSheetCustomHeadersTitle,
              style: TextStyle(
                fontSize: 13,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
            const SizedBox(height: 8),
            _headersEditor(entries: _headers),
          ],
        ],
      ],
    );
  }

  Widget _argumentsEditor() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _inputRow(
          label: l10n.mcpServerEditSheetStdioArgumentsLabel,
          controller: _argsCtrl,
          hint: '-y @modelcontextprotocol/server-filesystem',
          maxLines: 4,
          literalInput: true,
        ),
        const SizedBox(height: 6),
        Text(
          _argsError ?? l10n.mcpArgumentsHint,
          style: TextStyle(
            fontSize: 12,
            color: _argsError == null
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    );
  }

  Future<void> _importEnvironment() async {
    final variable = await pickMcpEnvironmentVariable(context);
    if (variable == null || !mounted) return;
    setState(() {
      final index = _env.indexWhere(
        (entry) => entry.key.text.trim() == variable.name,
      );
      if (index < 0) {
        _env.add(
          _HeaderEntry(
            TextEditingController(text: variable.name),
            TextEditingController(text: variable.value),
          ),
        );
      } else {
        _env[index].value.text = variable.value;
      }
    });
  }

  Widget _headersEditor({
    required List<_HeaderEntry> entries,
    bool isStdio = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < entries.length; i++) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _inputRow(
                  label: (isStdio
                      ? l10n.mcpServerEditSheetStdioEnvNameLabel
                      : l10n.mcpServerEditSheetHeaderNameLabel),
                  controller: entries[i].key,
                  literalInput: isStdio,
                  hint: isStdio
                      ? 'ENV_NAME'
                      : l10n.mcpServerEditSheetHeaderNameHint,
                ),
                const SizedBox(height: 10),
                _inputRow(
                  label: (isStdio
                      ? l10n.mcpServerEditSheetStdioEnvValueLabel
                      : l10n.mcpServerEditSheetHeaderValueLabel),
                  controller: entries[i].value,
                  literalInput: isStdio,
                  hint: isStdio
                      ? 'value'
                      : l10n.mcpServerEditSheetHeaderValueHint,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _TactileIconButton(
                    icon: Lucide.Trash,
                    color: cs.error,
                    semanticLabel: l10n.mcpServerEditSheetRemoveHeaderTooltip,
                    onTap: () => setState(() => entries.removeAt(i).dispose()),
                  ),
                ),
              ],
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: IosTileButton(
            icon: Lucide.Plus,
            label: (isStdio
                ? l10n.mcpServerEditSheetStdioAddEnv
                : l10n.mcpServerEditSheetAddHeader),
            backgroundColor: cs.primary,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onTap: () => setState(
              () => entries.add(
                _HeaderEntry(TextEditingController(), TextEditingController()),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _savePresentation(McpProvider mcp, String id) async {
    await mcp.setServerIcon(id, _icon);
    final groupId = mcp.groups.any((g) => g.id == _groupId) ? _groupId : null;
    await mcp.moveServersToGroup({id}, groupId);
  }

  Future<void> _onSave() async {
    try {
      await _saveCurrent();
    } on McpServerEditConflict {
      if (mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.appControlEditConflict,
          type: NotificationType.warning,
        );
      }
    }
  }

  Future<void> _saveCurrent() async {
    var savedId = widget.serverId;
    final mcp = context.read<McpProvider>();
    void check() {
      if (_original case final original?) mcp.checkEditedServer(original);
    }

    check();
    // Built-in: only toggle enabled
    if (isEdit && _transport == McpTransportType.inmemory) {
      final old = mcp.getById(widget.serverId!)!;
      await mcp.updateServerMetadata(
        old.copyWith(enabled: _enabled),
        beforeCommit: check,
      );
      await _savePresentation(mcp, savedId!);
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final name = _nameCtrl.text.trim().isEmpty ? 'MCP' : _nameCtrl.text.trim();
    if (_transport == McpTransportType.stdio) {
      if (!mcp.supportsStdio) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.mcpStdioEnvironmentRequired,
          type: NotificationType.warning,
        );
        return;
      }
      final cmd = _cmdCtrl.text.trim();
      if (cmd.isEmpty) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(
            context,
          )!.mcpServerEditSheetStdioCommandRequired,
          type: NotificationType.warning,
        );
        return;
      }
      final List<String> args;
      try {
        args = StdioArguments.parse(_argsCtrl.text);
      } on FormatException {
        setState(
          () => _argsError = AppLocalizations.of(context)!.mcpArgumentsInvalid,
        );
        return;
      }
      setState(() => _argsError = null);
      final env = <String, String>{
        for (final e in _env)
          if (e.key.text.trim().isNotEmpty) e.key.text.trim(): e.value.text,
      };
      final cwd = _cwdCtrl.text.trim();
      if (isEdit) {
        final old = mcp.getById(widget.serverId!)!;
        final clearing = cwd.isEmpty;
        await mcp.updateServerMetadata(
          old.copyWith(
            enabled: _enabled,
            name: name,
            transport: McpTransportType.stdio,
            url: '',
            headers: const {},
            command: cmd,
            args: args,
            env: env,
            workingDirectory: clearing ? null : cwd,
            clearWorkingDirectory: clearing,
            workspaceId: _workspaceId,
            clearWorkspace: _workspaceId == null,
            followConversationWorkspace: _followWorkspace,
          ),
          beforeCommit: check,
        );
      } else {
        savedId = await mcp.addServer(
          enabled: _enabled,
          name: name,
          transport: McpTransportType.stdio,
          command: cmd,
          args: args,
          env: env,
          workingDirectory: cwd.isEmpty ? null : cwd,
          workspaceId: _workspaceId,
          followConversationWorkspace: _followWorkspace,
        );
      }
      await _savePresentation(mcp, savedId!);
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final oauthError = _oauth.validate(AppLocalizations.of(context)!);
    if (oauthError != null) {
      showAppSnackBar(
        context,
        message: oauthError,
        type: NotificationType.warning,
      );
      return;
    }
    final latest = widget.serverId == null
        ? null
        : mcp.getById(widget.serverId!);
    final oauthClient = _oauth.registrationFor(latest);
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      final l10n = AppLocalizations.of(context)!;
      showAppSnackBar(
        context,
        message: l10n.mcpServerEditSheetUrlRequired,
        type: NotificationType.warning,
      );
      return;
    }
    final headers = <String, String>{
      for (final h in _headers)
        if (h.key.text.trim().isNotEmpty)
          h.key.text.trim(): h.value.text.trim(),
    };
    if (isEdit) {
      final old = mcp.getById(widget.serverId!)!;
      await mcp.updateServerMetadata(
        old.copyWith(
          enabled: _enabled,
          name: name,
          transport: _transport,
          url: url,
          headers: headers,
          clientCertificateId: _clientCertificateId,
          clearClientCertificate: _clientCertificateId == null,
          oauthClient: oauthClient,
          clearOAuthClient: oauthClient == null,
          oauthRedirectUri: _oauth.redirectUri,
          clearOAuthRedirectUri: _oauth.redirectUri == null,
          clearWorkspace: true,
        ),
        beforeCommit: check,
        replaceOAuthSettings: true,
      );
    } else {
      savedId = await mcp.addServer(
        enabled: _enabled,
        name: name,
        transport: _transport,
        url: url,
        headers: headers,
        clientCertificateId: _clientCertificateId,
        oauthClient: oauthClient,
        oauthRedirectUri: _oauth.redirectUri,
      );
    }
    await _savePresentation(mcp, savedId!);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final mcp = context.watch<McpProvider>();
    final server = isEdit ? mcp.getById(widget.serverId!) : null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.9,
          minChildSize: 0.5,
          builder: (c, controller) => Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 12),
              // Header: centered title with close on the left (match provider sheet)
              SizedBox(
                height: 36,
                child: Stack(
                  children: [
                    Align(
                      alignment: Alignment.center,
                      child: Text(
                        isEdit
                            ? l10n.mcpServerEditSheetTitleEdit
                            : l10n.mcpServerEditSheetTitleAdd,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _TactileIconButton(
                          icon: Lucide.X,
                          color: cs.onSurface,
                          size: 22,
                          semanticLabel: l10n.mcpPageCancel,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ),
                    if (isEdit)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _TactileIconButton(
                            icon: Lucide.RefreshCw,
                            color: cs.primary,
                            semanticLabel:
                                l10n.mcpServerEditSheetSyncToolsTooltip,
                            onTap: () => mcp.refreshTools(widget.serverId!),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (isEdit) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _SegTabBar(
                    controller: _tab!,
                    tabs: [
                      l10n.mcpServerEditSheetTabBasic,
                      l10n.mcpServerEditSheetTabTools,
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ListView(
                    controller: controller,
                    children: [
                      if (!isEdit) _basicForm(),
                      if (isEdit) ...[
                        AnimatedBuilder(
                          animation: _tab!,
                          builder: (_, __) {
                            final idx = _tab!.index;
                            if (idx == 0) {
                              return _basicForm();
                            } else {
                              // Tools tab
                              final tools =
                                  server?.tools ?? const <McpToolConfig>[];
                              if (tools.isEmpty) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: Center(
                                    child: Text(
                                      l10n.mcpServerEditSheetNoToolsHint,
                                      style: TextStyle(
                                        color: cs.onSurface.withValues(
                                          alpha: 0.6,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return Column(
                                children: [
                                  for (final tool in tools) ...[
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: context.appColors.surfaceFill,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: cs.outlineVariant.withValues(
                                            alpha: 0.2,
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      tool.name,
                                                      style: TextStyle(
                                                        fontWeight:
                                                            AppFontWeights
                                                                .emphasis,
                                                      ),
                                                    ),
                                                    if ((tool.description ?? '')
                                                        .isNotEmpty) ...[
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        tool.description!,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: cs.onSurface
                                                              .withValues(
                                                                alpha: 0.7,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                    if (tool
                                                        .params
                                                        .isNotEmpty) ...[
                                                      const SizedBox(height: 8),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 6,
                                                        children: tool.params.map((
                                                          p,
                                                        ) {
                                                          final color =
                                                              p.required
                                                              ? cs.primary
                                                              : cs.onSurface
                                                                    .withValues(
                                                                      alpha:
                                                                          0.5,
                                                                    );
                                                          final bg = p.required
                                                              ? cs.primary
                                                                    .withValues(
                                                                      alpha:
                                                                          0.12,
                                                                    )
                                                              : cs.onSurface
                                                                    .withValues(
                                                                      alpha:
                                                                          0.06,
                                                                    );
                                                          return Container(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 2,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color: bg,
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    999,
                                                                  ),
                                                              border: Border.all(
                                                                color: color
                                                                    .withValues(
                                                                      alpha:
                                                                          0.5,
                                                                    ),
                                                              ),
                                                            ),
                                                            child: Text(
                                                              p.name,
                                                              style: TextStyle(
                                                                fontSize: 11,
                                                                color: color,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                          );
                                                        }).toList(),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              IosSwitch(
                                                value: tool.enabled,
                                                onChanged: (v) => context
                                                    .read<McpProvider>()
                                                    .setToolEnabled(
                                                      server!.id,
                                                      tool.name,
                                                      v,
                                                    ),
                                              ),
                                            ],
                                          ),
                                          // Approval toggle — compact row inside the card
                                          if (tool.enabled) ...[
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 8,
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Lucide.Shield,
                                                    size: 13,
                                                    color: tool.needsApproval
                                                        ? cs.primary
                                                        : cs.onSurface
                                                              .withValues(
                                                                alpha: 0.4,
                                                              ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      l10n.mcpToolNeedsApproval,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: cs.onSurface
                                                            .withValues(
                                                              alpha: 0.6,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                  IosSwitch(
                                                    value: tool.needsApproval,
                                                    onChanged: (v) => context
                                                        .read<McpProvider>()
                                                        .setToolNeedsApproval(
                                                          server!.id,
                                                          tool.name,
                                                          v,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                ],
                              );
                            }
                          },
                        ),
                      ],
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: IosTileButton(
                    icon: isEdit ? Lucide.Check : Lucide.Plus,
                    label: l10n.mcpServerEditSheetSave,
                    backgroundColor: cs.primary,
                    onTap: _onSave,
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

// --- iOS tactile helpers (no ripple) ---

class _TactileIconButton extends StatefulWidget {
  const _TactileIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.semanticLabel,
    this.size = 20,
  });
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? semanticLabel;
  final double size;
  @override
  State<_TactileIconButton> createState() => _TactileIconButtonState();
}

class _TactileIconButtonState extends State<_TactileIconButton> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final base = widget.color;
    final press = base.withValues(alpha: 0.7);
    return Semantics(
      button: true,
      label: widget.semanticLabel,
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
          padding: const EdgeInsets.all(6),
          child: Icon(
            widget.icon,
            size: widget.size,
            color: _pressed ? press : base,
          ),
        ),
      ),
    );
  }
}

class _TactileRow extends StatefulWidget {
  const _TactileRow({required this.builder, this.onTap});
  final Widget Function(bool pressed) builder;
  final VoidCallback? onTap;
  @override
  State<_TactileRow> createState() => _TactileRowState();
}

class _TactileRowState extends State<_TactileRow> {
  bool _pressed = false;
  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: widget.onTap == null
          ? null
          : (_) {
              /* keep pressed a bit for better feel */
            },
      onTapCancel: widget.onTap == null ? null : () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (context.read<SettingsProvider>().hapticsOnListItemTap) {
                Haptics.soft();
              }
              widget.onTap!.call();
              Future.delayed(const Duration(milliseconds: 120), () {
                if (mounted) _set(false);
              });
            },
      child: AnimatedScale(
        scale: 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.builder(_pressed),
      ),
    );
  }
}

// Generic segmented choice bar (visual style matches provider segmented tabs)
class _SegChoiceBar extends StatelessWidget {
  const _SegChoiceBar({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    const double outerHeight = 44;
    const double innerPadding = 4;
    const double gap = 6;
    const double minSegWidth = 88;
    final double pillRadius = 18;
    final double innerRadius = ((pillRadius - innerPadding).clamp(
      0.0,
      pillRadius,
    )).toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double availWidth = constraints.maxWidth;
        final double innerAvailWidth = availWidth - innerPadding * 2;
        final double segWidth = math.max(
          minSegWidth,
          (innerAvailWidth - gap * (labels.length - 1)) / labels.length,
        );
        final double rowWidth =
            segWidth * labels.length + gap * (labels.length - 1);

        final Color shellBg = isDark
            ? context.appColors.surfaceFill
            : context.appColors.surfaceCard;

        List<Widget> children = [];
        for (int index = 0; index < labels.length; index++) {
          final bool selected = selectedIndex == index;
          children.add(
            SizedBox(
              width: segWidth,
              height: double.infinity,
              child: _TactileRow(
                onTap: () => onSelected(index),
                builder: (pressed) {
                  final Color baseBg = selected
                      ? cs.primary.withValues(alpha: 0.14)
                      : Colors.transparent;
                  final Color bg = baseBg;
                  final Color baseTextColor = selected
                      ? cs.primary
                      : cs.onSurface.withValues(alpha: 0.82);
                  final Color targetTextColor = pressed
                      ? Color.lerp(baseTextColor, cs.surface, 0.22) ??
                            baseTextColor
                      : baseTextColor;

                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(innerRadius),
                    ),
                    alignment: Alignment.center,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: targetTextColor),
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        builder: (context, color, _) {
                          return Text(
                            labels[index],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color ?? baseTextColor,
                              fontWeight: AppFontWeights.medium,
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          );
          if (index != labels.length - 1) {
            children.add(const SizedBox(width: gap));
          }
        }

        return Container(
          height: outerHeight,
          decoration: BoxDecoration(
            color: shellBg,
            borderRadius: BorderRadius.circular(pillRadius),
          ),
          clipBehavior: Clip.hardEdge,
          child: Padding(
            padding: const EdgeInsets.all(innerPadding),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: innerAvailWidth),
                child: SizedBox(
                  width: rowWidth,
                  child: Row(children: children),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// Copy of provider segmented tab to match style
class _SegTabBar extends StatelessWidget {
  const _SegTabBar({required this.controller, required this.tabs});
  final TabController controller;
  final List<String> tabs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    const double outerHeight = 44;
    const double innerPadding = 4;
    const double gap = 6;
    const double minSegWidth = 88;
    final double pillRadius = 18;
    final double innerRadius = ((pillRadius - innerPadding).clamp(
      0.0,
      pillRadius,
    )).toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double availWidth = constraints.maxWidth;
        final double innerAvailWidth = availWidth - innerPadding * 2;
        final double segWidth = math.max(
          minSegWidth,
          (innerAvailWidth - gap * (tabs.length - 1)) / tabs.length,
        );
        final double rowWidth =
            segWidth * tabs.length + gap * (tabs.length - 1);

        final Color shellBg = isDark
            ? context.appColors.surfaceFill
            : context.appColors.surfaceCard;

        List<Widget> children = [];
        for (int index = 0; index < tabs.length; index++) {
          final bool selected = controller.index == index;
          children.add(
            SizedBox(
              width: segWidth,
              height: double.infinity,
              child: _TactileRow(
                onTap: () => controller.animateTo(index),
                builder: (pressed) {
                  // Background does not change on press; only selected shows subtle tint
                  final Color baseBg = selected
                      ? cs.primary.withValues(alpha: 0.14)
                      : Colors.transparent;
                  final Color bg = baseBg;

                  // Text color lightens slightly on press
                  final Color baseTextColor = selected
                      ? cs.primary
                      : cs.onSurface.withValues(alpha: 0.82);
                  final Color targetTextColor = pressed
                      ? Color.lerp(baseTextColor, cs.surface, 0.22) ??
                            baseTextColor
                      : baseTextColor;

                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(innerRadius),
                    ),
                    alignment: Alignment.center,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: targetTextColor),
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        builder: (context, color, _) {
                          return Text(
                            tabs[index],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color ?? baseTextColor,
                              fontWeight: AppFontWeights.medium,
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          );
          if (index != tabs.length - 1) {
            children.add(const SizedBox(width: gap));
          }
        }

        return Container(
          height: outerHeight,
          decoration: BoxDecoration(
            color: shellBg,
            borderRadius: BorderRadius.circular(pillRadius),
          ),
          clipBehavior: Clip.hardEdge,
          child: Padding(
            padding: const EdgeInsets.all(innerPadding),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: innerAvailWidth),
                child: SizedBox(
                  width: rowWidth,
                  child: Row(children: children),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
