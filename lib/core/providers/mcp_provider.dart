import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:collection/collection.dart';
import 'package:http/io_client.dart';
import 'package:mcp_client/mcp_client.dart' as mcp;
import '../database/business_preferences.dart';
import '../services/mcp/kelivo_fetch/kelivo_fetch_server.dart';
import '../services/mcp/mcp_oauth_service.dart';
import '../services/network/client_certificates.dart';
import '../services/mcp/stdio_command_resolver.dart';
import '../services/mcp/workspace_stdio_transport.dart';
import '../services/mcp/workspace_stdio_command.dart';
import '../services/workspace/workspace_runtime.dart';
import '../models/environment_state.dart';
import '../models/workspace.dart';
import '../models/conversation.dart';
import '../models/workspace_binding.dart';
import '../models/mcp_presentation.dart';
import 'environment_provider.dart';
import 'workspace_provider.dart';
import 'package:uuid/uuid.dart';

part 'mcp_workspace_pool.dart';

/// Transport type: SSE, Streamable HTTP, and STDIO (host desktop or mobile workspace environment).
enum McpTransportType { sse, http, stdio, inmemory }

/// Connection status for an MCP server.
enum McpStatus {
  idle,
  onDemand,
  connecting,
  connected,
  needsAuthorization,
  authorizing,
  error,
}

class _DetachedConnection {
  const _DetachedConnection({
    this.activeConnect,
    this.activeAuthorization,
    this.workspaceCleanup,
    this.client,
    this.initializingTransport,
  });

  final Future<bool>? activeConnect;
  final Future<bool>? activeAuthorization;
  final Future<void>? workspaceCleanup;
  final mcp.Client? client;
  final mcp.ClientTransport? initializingTransport;
}

class _ServerConnection {
  Workspace? workspace;
  mcp.ClientTransport? initializingTransport;
  mcp.Client? client;
  Future<bool>? connectFuture;
  Future<bool>? authorizationFuture;
  McpOAuthSession? authorizationSession;
  int generation = 0;
  McpStatus status = McpStatus.idle;
  String? error;
  int connectionFailures = 0;
  DateTime? connectRetryAt;
  bool automaticConnectStopped = false;
  bool manuallyDisconnected = false;
  Future<bool>? reconnectFuture;
  Future<bool>? refreshFuture;
  Future<McpOAuthState?>? oauthRefreshFuture;
  Future<mcp.Client?>? oauthRecoveryFuture;
  List<String> oauthChallenges = const [];
  final Set<String> additionalOAuthScopes = <String>{};
  final Map<String, int> scopeEscalationAttempts = <String, int>{};
  bool reRegisterDynamicClient = false;
  bool refreshDirty = false;
  DateTime? lastBackgroundSessionRecoveryAt;
  Future<mcp.Client?>? sessionRecoveryFuture;
}

enum _ToolRefreshOutcome { success, sessionExpired, oauthRecovered, failed }

class McpParamSpec {
  final String name;
  final bool required;
  final String? type;
  final dynamic defaultValue;

  McpParamSpec({
    required this.name,
    required this.required,
    this.type,
    this.defaultValue,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'required': required,
    'type': type,
    'default': defaultValue,
  };

  factory McpParamSpec.fromJson(Map<String, dynamic> json) => McpParamSpec(
    name: json['name'] as String? ?? '',
    required: json['required'] as bool? ?? false,
    type: json['type'] as String?,
    defaultValue: json['default'],
  );
}

class McpToolConfig {
  final bool enabled;
  final String name;
  final String? description;
  final List<McpParamSpec> params;
  // Raw JSON schema for parameters, if provided by the server
  final Map<String, dynamic>? schema;

  /// Whether this tool requires user approval before execution.
  final bool needsApproval;

  McpToolConfig({
    required this.enabled,
    required this.name,
    this.description,
    this.params = const [],
    this.schema,
    this.needsApproval = false,
  });

  McpToolConfig copyWith({
    bool? enabled,
    String? name,
    String? description,
    List<McpParamSpec>? params,
    Map<String, dynamic>? schema,
    bool? needsApproval,
  }) => McpToolConfig(
    enabled: enabled ?? this.enabled,
    name: name ?? this.name,
    description: description ?? this.description,
    params: params ?? this.params,
    schema: schema ?? this.schema,
    needsApproval: needsApproval ?? this.needsApproval,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'name': name,
    'description': description,
    'params': params.map((e) => e.toJson()).toList(),
    if (schema != null) 'schema': schema,
    if (needsApproval) 'needsApproval': true,
  };

  factory McpToolConfig.fromJson(Map<String, dynamic> json) => McpToolConfig(
    enabled: json['enabled'] as bool? ?? true,
    name: json['name'] as String? ?? '',
    description: json['description'] as String?,
    params:
        (json['params'] as List?)
            ?.map(
              (e) => McpParamSpec.fromJson((e as Map).cast<String, dynamic>()),
            )
            .toList() ??
        const [],
    schema: (json['schema'] is Map)
        ? (json['schema'] as Map).cast<String, dynamic>()
        : null,
    needsApproval: json['needsApproval'] as bool? ?? false,
  );
}

class McpServerConfig {
  final String id; // stable id
  final bool enabled;
  final String name;
  final McpTransportType transport;
  // For SSE/HTTP
  final String url; // SSE endpoint or HTTP base URL
  final List<McpToolConfig> tools;
  final Map<String, String> headers; // custom HTTP headers
  final String? clientCertificateId;
  final McpOAuthState? oauth;
  final McpOAuthClientRegistration? oauthClient;
  final String? oauthRedirectUri;
  // For STDIO (host desktop or mobile workspace environment)
  final String? command;
  final List<String> args;
  final Map<String, String> env;
  final String? workingDirectory;
  final String? workspaceId;
  final bool followConversationWorkspace;
  final bool toolPreferencesOnly;
  List<McpToolConfig> get declaredTools =>
      toolPreferencesOnly ? const [] : tools;

  McpWorkspaceScope? scopeFor(Conversation? conversation) {
    if (!followConversationWorkspace || conversation == null) return null;
    final binding = WorkspaceBinding.fromExtras(conversation.extras);
    return (
      serverId: id,
      workspaceId: binding.isBound ? binding.workspaceId : null,
    );
  }

  McpServerConfig({
    required this.id,
    required this.enabled,
    required this.name,
    required this.transport,
    this.url = '',
    this.tools = const [],
    this.headers = const {},
    String? clientCertificateId,
    this.oauth,
    this.oauthClient,
    this.oauthRedirectUri,
    this.command,
    this.args = const [],
    this.env = const {},
    this.workingDirectory,
    String? workspaceId,
    bool followConversationWorkspace = false,
    bool toolPreferencesOnly = false,
  }) : toolPreferencesOnly =
           toolPreferencesOnly ||
           (transport == McpTransportType.stdio && followConversationWorkspace),
       clientCertificateId =
           transport == McpTransportType.sse ||
               transport == McpTransportType.http
           ? clientCertificateId
           : null,
       followConversationWorkspace =
           transport == McpTransportType.stdio && followConversationWorkspace,
       workspaceId =
           transport == McpTransportType.stdio && !followConversationWorkspace
           ? workspaceId
           : null;

  McpServerConfig copyWith({
    String? id,
    bool? enabled,
    String? name,
    McpTransportType? transport,
    String? url,
    List<McpToolConfig>? tools,
    Map<String, String>? headers,
    String? clientCertificateId,
    bool clearClientCertificate = false,
    McpOAuthState? oauth,
    McpOAuthClientRegistration? oauthClient,
    String? oauthRedirectUri,
    bool clearOAuthRedirectUri = false,
    String? command,
    List<String>? args,
    Map<String, String>? env,
    String? workingDirectory,
    bool clearWorkingDirectory = false,
    String? workspaceId,
    bool clearWorkspace = false,
    bool? followConversationWorkspace,
    bool? toolPreferencesOnly,
    bool clearOAuth = false,
    bool clearOAuthClient = false,
  }) => McpServerConfig(
    id: id ?? this.id,
    enabled: enabled ?? this.enabled,
    name: name ?? this.name,
    transport: transport ?? this.transport,
    url: url ?? this.url,
    tools: tools ?? this.tools,
    toolPreferencesOnly: toolPreferencesOnly ?? this.toolPreferencesOnly,
    headers: headers ?? this.headers,
    clientCertificateId: clearClientCertificate
        ? null
        : (clientCertificateId ?? this.clientCertificateId),
    oauth: clearOAuth ? null : (oauth ?? this.oauth),
    oauthClient: clearOAuthClient ? null : (oauthClient ?? this.oauthClient),
    oauthRedirectUri: clearOAuthRedirectUri
        ? null
        : (oauthRedirectUri ?? this.oauthRedirectUri),
    command: command ?? this.command,
    args: args ?? this.args,
    env: env ?? this.env,
    workingDirectory: clearWorkingDirectory
        ? null
        : (workingDirectory ?? this.workingDirectory),
    followConversationWorkspace:
        followConversationWorkspace ?? this.followConversationWorkspace,
    workspaceId: clearWorkspace ? null : (workspaceId ?? this.workspaceId),
  );

  /// Tool names share switches across workspaces, while each instance owns its schemas.
  List<McpToolConfig> withToolPreferences(List<McpToolConfig> catalog) {
    final preferences = {for (final tool in tools) tool.name: tool};
    return [
      for (final tool in catalog)
        tool.copyWith(
          enabled: preferences[tool.name]?.enabled ?? true,
          needsApproval: preferences[tool.name]?.needsApproval ?? false,
        ),
    ];
  }

  Map<String, dynamic> toJson({bool includeRuntime = true}) => {
    'id': id,
    'enabled': enabled,
    'name': name,
    'transport': transport.name,
    if (transport != McpTransportType.stdio &&
        transport != McpTransportType.inmemory)
      'url': url,
    if (includeRuntime) 'tools': tools.map((e) => e.toJson()).toList(),
    if (toolPreferencesOnly && !followConversationWorkspace)
      'toolPreferencesOnly': true,
    if (transport != McpTransportType.stdio &&
        transport != McpTransportType.inmemory)
      'headers': headers,
    if (clientCertificateId != null) 'clientCertificateId': clientCertificateId,
    if (transport != McpTransportType.stdio &&
        transport != McpTransportType.inmemory &&
        includeRuntime &&
        oauth != null)
      'oauth': oauth!.toJson(),
    if (transport != McpTransportType.stdio &&
        transport != McpTransportType.inmemory &&
        oauthClient != null)
      'oauthClient': oauthClient!.toJson(),
    if (oauthRedirectUri != null) 'oauthRedirectUri': oauthRedirectUri,
    if (transport == McpTransportType.stdio) 'command': command,
    if (transport == McpTransportType.stdio) 'args': args,
    if (transport == McpTransportType.stdio) 'env': env,
    if (transport == McpTransportType.stdio && workingDirectory != null)
      'workingDirectory': workingDirectory,
    if (followConversationWorkspace) 'workspaceBinding': 'followConversation',
    if (transport == McpTransportType.stdio && workspaceId != null)
      'workspaceId': workspaceId,
  };

  factory McpServerConfig.fromJson(Map<String, dynamic> json) {
    final tRaw = (json['transport'] as String?) ?? '';
    final t = tRaw == 'http'
        ? McpTransportType.http
        : (tRaw == 'stdio'
              ? McpTransportType.stdio
              : (tRaw == 'inmemory'
                    ? McpTransportType.inmemory
                    : McpTransportType.sse));
    final tools =
        (json['tools'] as List?)
            ?.map(
              (e) => McpToolConfig.fromJson((e as Map).cast<String, dynamic>()),
            )
            .toList() ??
        const <McpToolConfig>[];
    if (t == McpTransportType.stdio) {
      final argsAny = json['args'];
      final envAny = json['env'];
      return McpServerConfig(
        id: json['id'] as String? ?? const Uuid().v4(),
        enabled: json['enabled'] as bool? ?? true,
        name: json['name'] as String? ?? '',
        transport: McpTransportType.stdio,
        tools: tools,
        toolPreferencesOnly: json['toolPreferencesOnly'] == true,
        command: (json['command'] as String?)?.trim(),
        args: argsAny is List
            ? argsAny.map((e) => e.toString()).toList()
            : const <String>[],
        env: envAny is Map
            ? envAny.map((k, v) => MapEntry(k.toString(), v.toString()))
            : const <String, String>{},
        workingDirectory: (json['workingDirectory'] as String?)?.trim(),
        followConversationWorkspace:
            json['workspaceBinding'] == 'followConversation',
        workspaceId: (json['workspaceId'] as String?)?.trim(),
      );
    } else if (t == McpTransportType.inmemory) {
      return McpServerConfig(
        id: json['id'] as String? ?? const Uuid().v4(),
        enabled: json['enabled'] as bool? ?? true,
        name: json['name'] as String? ?? '',
        transport: McpTransportType.inmemory,
        tools: tools,
        toolPreferencesOnly: json['toolPreferencesOnly'] == true,
      );
    } else {
      final url = json['url'] as String? ?? '';
      final oauthClient = McpOAuthClientRegistration.tryFromJson(
        json['oauthClient'],
      );
      final oauth = McpOAuthState.tryFromJson(
        json['oauth'],
        registrationSourceFallback: oauthClient?.registrationSource,
      );
      return McpServerConfig(
        id: json['id'] as String? ?? const Uuid().v4(),
        enabled: json['enabled'] as bool? ?? true,
        name: json['name'] as String? ?? '',
        transport: t,
        url: url,
        tools: tools,
        toolPreferencesOnly: json['toolPreferencesOnly'] == true,
        headers:
            ((json['headers'] as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            )) ??
            const {},
        clientCertificateId: json['clientCertificateId'] as String?,
        oauth: _oauthMatchesServer(oauth, url) ? oauth : null,
        oauthClient: oauthClient,
        oauthRedirectUri: json['oauthRedirectUri'] as String?,
      );
    }
  }

  static bool _oauthMatchesServer(McpOAuthState? oauth, String serverUrl) {
    if (oauth == null) return false;
    final uri = Uri.tryParse(serverUrl);
    if (uri == null || uri.host.isEmpty || uri.hasFragment) return false;
    final canonical = McpOAuthService.canonicalResource(uri).toString();
    final boundServer = oauth.serverUrl;
    return boundServer != null
        ? canonical == boundServer
        : oauth.resource == uri.toString() || oauth.resource == canonical;
  }
}

class McpServerEditConflict implements Exception {
  const McpServerEditConflict();
}

class McpProvider extends ChangeNotifier {
  static const workspaceProcessLimit = 3;
  final Duration workspaceIdleTimeout;
  late final _workspacePool = _WorkspaceMcpPool(this);

  static const String _prefsKey = 'mcp_servers_v1';
  static const String _prefsTimeoutKey = 'mcp_request_timeout_ms_v1';
  static const Duration _backgroundSessionRecoveryWindow = Duration(
    seconds: 30,
  );

  static const String presentationKey = 'mcp_presentation_v1';
  McpPresentation _presentation = McpPresentation();
  final Map<String, List<Map<String, dynamic>>> _declaredIcons = {};

  final BusinessPreferences preferences;
  final DateTime Function() _now;
  late final Future<void> loaded;
  final McpOAuthService _oauthService;
  final bool _ownsOAuthService;
  final Map<String, _ServerConnection> _connections = {};
  List<McpServerConfig> _servers = [];
  Future<void> _serverMutationTail = Future<void>.value();
  Duration _requestTimeout = const Duration(seconds: 30);
  bool _disposed = false;
  final McpStdioCommandResolver _stdioCommandResolver =
      McpStdioCommandResolver();

  final WorkspaceRuntimeProvider? workspaceRuntime;
  final EnvironmentProvider? environment;
  final WorkspaceProvider? workspaces;
  bool _stdioWasAvailable = false;

  bool get supportsStdioWorkspaceBinding =>
      !kIsWeb && !_isDesktopPlatform() && workspaces != null;

  void _onWorkspacesChanged() {
    if (_disposed || !supportsStdioWorkspaceBinding) return;
    for (final entry in _workspacePool.entries.values.toList()) {
      final previous = entry.workspace;
      if (previous == null || entry.closing != null) continue;
      final current = workspaces!.byId(previous.id);
      if (current?.kind != previous.kind ||
          current?.hostPath != previous.hostPath) {
        unawaited(_workspacePool.close(entry));
      }
    }
    for (final server in _servers) {
      if (server.transport != McpTransportType.stdio ||
          server.workspaceId == null) {
        continue;
      }
      final state = _connections[server.id];
      if (state == null) continue;
      final workspace = workspaces!.byId(server.workspaceId!);
      final previous = state.workspace;
      if (workspace?.id == previous?.id &&
          workspace?.kind == previous?.kind &&
          workspace?.hostPath == previous?.hostPath) {
        continue;
      }
      state.workspace = workspace;
      if (server.enabled && supportsStdio && !state.manuallyDisconnected) {
        unawaited(reconnect(server.id));
      }
    }
  }

  bool get supportsStdio =>
      _isDesktopPlatform() ||
      (!kIsWeb &&
          workspaceRuntime?.runtime is WorkspaceStdioRuntime &&
          workspaceRuntime?.lastStatus?.ready == true &&
          environment?.state.phase == EnvironmentPhase.ready);

  void _onEnvironmentChanged() {
    if (_disposed) return;
    final available = supportsStdio;
    if (available != _stdioWasAvailable) {
      _stdioWasAvailable = available;
      for (final server in _servers.where(
        (s) => s.transport == McpTransportType.stdio,
      )) {
        if (_connections[server.id]?.manuallyDisconnected == true) continue;
        if (available && server.enabled) {
          // A previous initialization may still be settling after disconnect.
          // Wait for it before starting a connection in the new environment.
          unawaited(reconnect(server.id));
        } else if (!available) {
          final detached = _detachConnection(server.id);
          unawaited(_finishDisconnect(detached, terminateSession: true));
        }
      }
    }
    _notify();
  }

  McpProvider({
    required this.preferences,
    DateTime Function()? now,
    this.workspaceIdleTimeout = const Duration(minutes: 5),
    McpOAuthService? oauthService,
    this.workspaceRuntime,
    this.environment,
    this.workspaces,
  }) : _now = now ?? DateTime.now,
       _oauthService = oauthService ?? McpOAuthService(),
       _ownsOAuthService = oauthService == null {
    _stdioWasAvailable = supportsStdio;
    workspaceRuntime?.addListener(_onEnvironmentChanged);
    environment?.addListener(_onEnvironmentChanged);
    workspaces?.addListener(_onWorkspacesChanged);
    loaded = _serializeServerMutation(_load);
    unawaited(loaded);
  }

  List<McpServerConfig> get servers => List.unmodifiable(
    _servers.where(
      (s) => s.transport != McpTransportType.stdio || supportsStdio,
    ),
  );

  /// Invalidates published routes when the server or the directory behind a
  /// linked workspace changes. Renaming the workspace preserves its identity.
  Object? workspaceConfigurationFor(McpWorkspaceScope scope) {
    final state = _connections[scope.serverId];
    final id = scope.workspaceId;
    final workspace = id == null ? null : workspaces?.byId(id);
    return state == null
        ? null
        : (state, state.generation, workspace?.kind, workspace?.hostPath);
  }

  McpStatus statusFor(String id) {
    final server = getById(id);
    if (server?.followConversationWorkspace == true &&
        server!.enabled &&
        supportsStdioWorkspaceBinding &&
        supportsStdio &&
        _connections[id]?.manuallyDisconnected != true) {
      final states = _workspacePool.forServer(id).map((entry) => entry.status);
      for (final status in [
        McpStatus.error,
        McpStatus.connecting,
        McpStatus.connected,
      ]) {
        if (states.contains(status)) return status;
      }
      return McpStatus.onDemand;
    }
    return _connections[id]?.status ?? McpStatus.idle;
  }

  McpStatus statusForScope(McpWorkspaceScope scope) {
    if (!supportsStdioWorkspaceBinding ||
        !supportsStdio ||
        getById(scope.serverId)?.enabled != true ||
        _connections[scope.serverId]?.manuallyDisconnected == true) {
      return statusFor(scope.serverId);
    }
    final entry = _workspacePool.entries[scope];
    return entry == null || entry.closing != null
        ? McpStatus.onDemand
        : entry.status;
  }

  String? errorForScope(McpWorkspaceScope scope) =>
      supportsStdioWorkspaceBinding
      ? _workspacePool.entries[scope]?.error
      : errorFor(scope.serverId);

  Future<bool> retryScope(McpWorkspaceScope scope) async {
    final server = _connections[scope.serverId];
    if (server == null) return false;
    _resetConnectionRetry(server);
    final entry = _workspacePool.entries[scope];
    if (entry != null) _resetConnectionRetry(entry);
    try {
      await discoverWorkspaceTools(scope, refresh: true);
      return true;
    } on StateError {
      return false;
    }
  }

  bool canSelectServer(McpServerConfig server) =>
      statusFor(server.id) == McpStatus.connected ||
      (server.enabled &&
          server.followConversationWorkspace &&
          supportsStdioWorkspaceBinding &&
          supportsStdio);

  String? errorFor(String id) =>
      _workspacePool
          .forServer(id)
          .map((state) => state.error)
          .whereType<String>()
          .firstOrNull ??
      _connections[id]?.error;
  McpOAuthStage? oauthStageFor(String id) =>
      _connections[id]?.authorizationSession?.stage;
  bool get hasAnyEnabled => _servers.any((s) => s.enabled);
  bool isConnected(String id) {
    if (getById(id)?.followConversationWorkspace == true) {
      return _workspacePool
          .forServer(id)
          .any(
            (state) =>
                state.client?.isConnected == true &&
                state.status == McpStatus.connected,
          );
    }
    final state = _connections[id];
    return state?.client?.isConnected == true &&
        state?.status == McpStatus.connected;
  }

  List<McpServerConfig> get connectedServers => _servers
      .where((s) => statusFor(s.id) == McpStatus.connected)
      .toList(growable: false);
  Duration get requestTimeout => _requestTimeout;
  int get requestTimeoutSeconds => _requestTimeout.inSeconds;
  bool isOAuthAuthorized(String id) =>
      getById(id)?.oauth?.accessToken.isNotEmpty == true;

  Future<void> _load() async {
    await preferences.load();
    final timeoutMs = preferences.getInt(_prefsTimeoutKey);
    if (timeoutMs != null && timeoutMs > 0) {
      _requestTimeout = Duration(milliseconds: timeoutMs);
    }
    final presentation = preferences.getString(presentationKey);
    if (presentation != null) {
      try {
        _presentation = McpPresentation.fromJson(
          (jsonDecode(presentation) as Map).cast<String, dynamic>(),
        );
      } catch (_) {
        // A damaged appearance preference must not prevent MCP configuration
        // from loading. Keep the original value untouched for recovery.
        debugPrint('Invalid MCP presentation metadata');
      }
    }
    final raw = preferences.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = (jsonDecode(raw) as List)
            .map(
              (e) =>
                  McpServerConfig.fromJson((e as Map).cast<String, dynamic>()),
            )
            .toList();
        _servers = list;
      } catch (_) {}
    }
    // Ensure built-in @kelivo/fetch is present by default
    final builtin = _builtinFetchServerIfMissing();
    if (builtin != null) {
      final next = <McpServerConfig>[..._servers, builtin];
      await _persistServers(next);
      _servers = next;
    }
    // initialize statuses
    for (final s in _servers) {
      _connections.putIfAbsent(s.id, _ServerConnection.new);
    }
    _notify();

    // Auto-connect enabled servers
    for (final s in _servers.where((e) => e.enabled)) {
      // fire and forget
      unawaited(connect(s.id));
    }
  }

  McpServerConfig? _builtinFetchServerIfMissing() {
    final exists = _servers.any(
      (s) =>
          s.transport == McpTransportType.inmemory ||
          s.name == '@kelivo/fetch' ||
          s.id == 'kelivo_fetch',
    );
    if (exists) return null;
    return McpServerConfig(
      id: 'kelivo_fetch',
      enabled: true,
      name: '@kelivo/fetch',
      transport: McpTransportType.inmemory,
      tools: const <McpToolConfig>[], // will refresh on connect
    );
  }

  Future<void> _persistServers(List<McpServerConfig> servers) async {
    await preferences.setString(
      _prefsKey,
      jsonEncode(servers.map((e) => e.toJson()).toList()),
    );
  }

  Future<T> _serializeServerMutation<T>(Future<T> Function() operation) {
    final result = _serverMutationTail.then((_) => operation());
    _serverMutationTail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  Future<void> _persistTimeout(Duration timeout) async {
    await preferences.setInt(_prefsTimeoutKey, timeout.inMilliseconds);
  }

  /// Export current MCP servers as a user-friendly JSON structure.
  ///
  /// Shape:
  /// {
  ///   "mcpServers": {
  ///     "serverId": {
  ///       "name": "...",
  ///       "type": "streamableHttp" | "sse",
  ///       "description": "",
  ///       "isActive": true/false,
  ///       "baseUrl": "...",
  ///       "headers": { ... }
  ///     },
  ///     ...
  ///   }
  /// }
  String exportServersAsUiJson() {
    final map = <String, dynamic>{
      'mcpServers': {
        for (final s in _servers)
          s.id: {
            'name': s.name,
            if (s.transport == McpTransportType.http) 'type': 'streamableHttp',
            if (s.transport == McpTransportType.sse) 'type': 'sse',
            if (s.transport == McpTransportType.inmemory) 'type': 'inmemory',
            'description': '',
            'isActive': s.enabled,
            if (s.transport != McpTransportType.stdio &&
                s.transport != McpTransportType.inmemory)
              'baseUrl': s.url,
            if (s.oauthRedirectUri != null)
              'oauthRedirectUri': s.oauthRedirectUri,
            if (s.transport != McpTransportType.stdio &&
                s.transport != McpTransportType.inmemory &&
                s.headers.isNotEmpty)
              'headers': s.headers,
            if (s.clientCertificateId != null)
              'clientCertificateId': s.clientCertificateId,
            if (s.transport != McpTransportType.stdio &&
                s.transport != McpTransportType.inmemory &&
                s.oauthClient != null)
              'oauthClient': {
                'clientId': s.oauthClient!.clientId,
                'tokenEndpointAuthMethod':
                    s.oauthClient!.tokenEndpointAuthMethod,
                'registrationSource': s.oauthClient!.registrationSource.name,
                if (s.oauthClient!.authorizationServer != null)
                  'authorizationServer': s.oauthClient!.authorizationServer,
              },
            // For stdio, include an optional type for compatibility
            if (s.transport == McpTransportType.stdio) 'type': 'stdio',
            // Include command/args/env
            if (s.transport == McpTransportType.stdio &&
                (s.command ?? '').isNotEmpty)
              'command': s.command,
            if (s.transport == McpTransportType.stdio && s.args.isNotEmpty)
              'args': s.args,
            if (s.transport == McpTransportType.stdio && s.env.isNotEmpty)
              'env': s.env,
            if (s.transport == McpTransportType.stdio)
              ...() {
                final reg =
                    s.env['NPM_CONFIG_REGISTRY'] ??
                    s.env['npm_config_registry'];
                return reg != null && reg.isNotEmpty
                    ? {'registryUrl': reg}
                    : <String, dynamic>{};
              }(),
            if (s.transport == McpTransportType.stdio &&
                (s.workingDirectory ?? '').isNotEmpty)
              'workingDirectory': s.workingDirectory,
            if (s.followConversationWorkspace)
              'workspaceBinding': 'followConversation',
            if (s.transport == McpTransportType.stdio && s.workspaceId != null)
              'workspaceId': s.workspaceId,
          },
      },
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Replace all MCP servers from a JSON string.
  /// Accepts either the UI JSON (with top-level `mcpServers`) or the internal list format.
  Future<void> replaceAllFromJson(String rawJson) async {
    final existingById = {for (final server in _servers) server.id: server};
    dynamic data;
    try {
      data = jsonDecode(rawJson);
    } catch (e) {
      throw FormatException('Invalid JSON: ${e.toString()}');
    }

    List<McpServerConfig> next = [];
    try {
      Map<String, dynamic>? serversFromMap;
      if (data is Map && data.containsKey('mcpServers')) {
        serversFromMap = (data['mcpServers'] as Map).cast<String, dynamic>();
      } else if (data is Map && data.isNotEmpty) {
        // Allow raw map format: { id: { ... } }
        // Heuristically treat it as mcpServers format when values are maps.
        final ok = data.values.every((v) => v is Map);
        if (ok) serversFromMap = data.cast<String, dynamic>();
      }

      if (serversFromMap != null) {
        bool builtinSeen = false;
        bool builtinEnabled = true;
        serversFromMap.forEach((id, cfgAny) {
          if (cfgAny is! Map) return;
          final cfg = cfgAny.cast<String, dynamic>();
          final typeLower = (cfg['type'] ?? '').toString().toLowerCase();
          if (typeLower == 'inmemory') {
            // Built-in @kelivo/fetch control via isActive; ignore name mismatches silently
            builtinSeen = true;
            builtinEnabled = (cfg['isActive'] as bool?) ?? true;
            return;
          }
          final hasStdioShape =
              cfg.containsKey('command') ||
              cfg.containsKey('args') ||
              cfg.containsKey('env') ||
              (cfg['type']?.toString().toLowerCase() == 'stdio');
          if (hasStdioShape) {
            final enabled = (cfg['isActive'] as bool?) ?? true;
            final name = (cfg['name'] as String?)?.trim();
            final cmd = (cfg['command'] as String?)?.trim();
            if (cmd == null || cmd.isEmpty) {
              // invalid stdio entry without command
              return;
            }
            final argsAny = cfg['args'];
            final envAny = cfg['env'];
            final wd = (cfg['workingDirectory'] as String?)?.trim();
            final registryUrl = (cfg['registryUrl'] as String?)?.trim();
            Map<String, String> env = envAny is Map
                ? envAny.map((k, v) => MapEntry(k.toString(), v.toString()))
                : const <String, String>{};
            if ((registryUrl != null) && registryUrl.isNotEmpty) {
              if (!env.containsKey('NPM_CONFIG_REGISTRY') &&
                  !env.containsKey('npm_config_registry')) {
                env = {...env, 'NPM_CONFIG_REGISTRY': registryUrl};
              }
            }
            next.add(
              McpServerConfig(
                id: id,
                enabled: enabled,
                name: (name == null || name.isEmpty) ? id : name,
                transport: McpTransportType.stdio,
                command: cmd,
                args: argsAny is List
                    ? argsAny.map((e) => e.toString()).toList()
                    : const <String>[],
                env: env,
                workingDirectory: (wd != null && wd.isNotEmpty) ? wd : null,
                followConversationWorkspace:
                    cfg['workspaceBinding'] == 'followConversation',
                workspaceId: (cfg['workspaceId'] as String?)?.trim(),
              ),
            );
            return;
          }

          // SSE/HTTP branch using legacy fields
          final typeRaw = (cfg['type'] ?? '').toString().toLowerCase();
          final transport = (typeRaw.contains('http'))
              ? McpTransportType.http
              : McpTransportType.sse;
          final enabled = (cfg['isActive'] as bool?) ?? true;
          final name = (cfg['name'] as String?)?.trim();
          final url = (cfg['baseUrl'] as String?)?.trim();
          final headersAny = cfg['headers'];
          Map<String, String> headers = const {};
          if (headersAny is Map) {
            headers = headersAny.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            );
          }
          if ((url ?? '').isEmpty) {
            // Skip invalid entries with empty URL
            return;
          }
          final serverUrl = url!;
          final existing = existingById[id];
          final parsedOAuthClient = McpOAuthClientRegistration.tryFromJson(
            cfg['oauthClient'],
          );
          final parsedOAuth = McpOAuthState.tryFromJson(
            cfg['oauth'],
            registrationSourceFallback:
                parsedOAuthClient?.registrationSource ??
                existing?.oauthClient?.registrationSource,
          );
          final oauth =
              McpServerConfig._oauthMatchesServer(parsedOAuth, serverUrl)
              ? parsedOAuth
              : McpServerConfig._oauthMatchesServer(existing?.oauth, serverUrl)
              ? existing!.oauth
              : null;
          final oauthClient = _mergeOAuthClient(
            parsedOAuthClient,
            existing?.oauthClient,
          );
          next.add(
            McpServerConfig(
              id: id,
              enabled: enabled,
              name: (name == null || name.isEmpty) ? id : name,
              transport: transport,
              url: serverUrl,
              headers: headers,
              clientCertificateId: cfg['clientCertificateId'] as String?,
              oauth: oauth,
              oauthClient: oauthClient,
              oauthRedirectUri: cfg['oauthRedirectUri'] as String?,
            ),
          );
        });
        if (builtinSeen) {
          // Append single built-in server with fixed id/name
          next.add(
            McpServerConfig(
              id: 'kelivo_fetch',
              enabled: builtinEnabled,
              name: '@kelivo/fetch',
              transport: McpTransportType.inmemory,
            ),
          );
        }
      } else if (data is List) {
        // Attempt to parse internal list format. Be tolerant to transport string variants.
        for (final item in data) {
          if (item is! Map) continue;
          final m = item.cast<String, dynamic>();
          final t = (m['transport'] ?? '').toString().toLowerCase();
          if (t == 'streamablehttp' || t.contains('http')) {
            m['transport'] = 'http';
          } else if (t == 'sse') {
            m['transport'] = 'sse';
          } else if (t == 'stdio') {
            m['transport'] = 'stdio';
          }
          try {
            final s = McpServerConfig.fromJson(m);
            if (s.transport != McpTransportType.stdio &&
                s.transport != McpTransportType.inmemory &&
                s.url.trim().isEmpty) {
              continue;
            }
            next.add(s);
          } catch (_) {}
        }
      } else if (data is Map && data.containsKey('servers')) {
        final list = data['servers'];
        if (list is List) {
          for (final item in list) {
            if (item is! Map) continue;
            final m = item.cast<String, dynamic>();
            final t = (m['transport'] ?? '').toString().toLowerCase();
            if (t == 'streamablehttp' || t.contains('http')) {
              m['transport'] = 'http';
            } else if (t == 'sse') {
              m['transport'] = 'sse';
            } else if (t == 'stdio') {
              m['transport'] = 'stdio';
            }
            try {
              final s = McpServerConfig.fromJson(m);
              if (s.transport != McpTransportType.stdio &&
                  s.transport != McpTransportType.inmemory &&
                  s.url.trim().isEmpty) {
                continue;
              }
              next.add(s);
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      throw FormatException('Unrecognized or invalid MCP JSON');
    }

    next = [
      for (final server in next)
        if (_isRemoteTransport(server.transport))
          server.copyWith(
            oauth:
                server.oauth ??
                (McpServerConfig._oauthMatchesServer(
                      existingById[server.id]?.oauth,
                      server.url,
                    )
                    ? existingById[server.id]!.oauth
                    : null),
            oauthClient: _mergeOAuthClient(
              server.oauthClient,
              existingById[server.id]?.oauthClient,
            ),
          )
        else
          server,
    ];

    if (next.isEmpty) {
      throw FormatException('No valid MCP servers found in JSON');
    }

    var detached = <_DetachedConnection>[];
    await _serializeServerMutation(() async {
      final latestById = {for (final server in _servers) server.id: server};
      final committed = [
        for (final server in next)
          if (_isRemoteTransport(server.transport) &&
              identical(server.oauth, existingById[server.id]?.oauth) &&
              McpServerConfig._oauthMatchesServer(
                latestById[server.id]?.oauth,
                server.url,
              ))
            server.copyWith(
              oauth: latestById[server.id]!.oauth,
              clearOAuth: !_sameOAuthSettings(server, latestById[server.id]!),
            )
          else
            server,
      ];
      await _persistServers(committed);
      detached = [for (final server in _servers) _detachConnection(server.id)];
      _servers = committed;
      _connections.clear();
      _declaredIcons.clear();
      for (final server in _servers) {
        _connections[server.id] = _ServerConnection();
      }
      _notify();
    });
    await Future.wait<void>([
      for (final connection in detached)
        _finishDisconnect(connection, terminateSession: true),
    ]);
    for (final server in _servers.where((server) => server.enabled)) {
      unawaited(connect(server.id));
    }
  }

  /// Adds a validated import in one write, preserving existing connections.
  Future<void> importServers(List<McpServerConfig> imported) async {
    if (imported.isEmpty) return;
    await _serializeServerMutation(() async {
      final ids = _servers.map((server) => server.id).toSet();
      for (final server in imported) {
        if (!ids.add(server.id)) {
          throw const FormatException('Duplicate MCP server ID');
        }
      }
      await _persistServers([..._servers, ...imported]);
      _servers = [..._servers, ...imported];
      for (final server in imported) {
        _connections[server.id] = _ServerConnection();
      }
      _notify();
    });
    for (final server in imported.where((server) => server.enabled)) {
      unawaited(connect(server.id));
    }
  }

  McpServerConfig? getById(String id) {
    for (final s in _servers) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Tool discovery and token refresh may run while an editor is open.
  void checkEditedServer(McpServerConfig original) {
    final current = getById(original.id);
    if (current == null ||
        !const DeepCollectionEquality().equals(
          original.toJson(includeRuntime: false),
          current.toJson(includeRuntime: false),
        )) {
      throw const McpServerEditConflict();
    }
  }

  Future<String> addServer({
    void Function()? beforeCommit,
    required bool enabled,
    required String name,
    required McpTransportType transport,
    String url = '',
    Map<String, String> headers = const {},
    String? clientCertificateId,
    McpOAuthState? oauth,
    McpOAuthClientRegistration? oauthClient,
    String? oauthRedirectUri,
    String? command,
    List<String> args = const <String>[],
    Map<String, String> env = const <String, String>{},
    String? workingDirectory,
    String? workspaceId,
    bool followConversationWorkspace = false,
  }) async {
    final id = const Uuid().v4();
    final cfg = McpServerConfig(
      id: id,
      enabled: enabled,
      name: name.trim().isEmpty ? 'MCP' : name.trim(),
      transport: transport,
      url: url.trim(),
      headers: headers,
      clientCertificateId: clientCertificateId,
      oauth: oauth,
      oauthClient: oauthClient,
      oauthRedirectUri: oauthRedirectUri,
      command: command?.trim(),
      args: args,
      env: env,
      workingDirectory: (workingDirectory?.trim().isNotEmpty ?? false)
          ? workingDirectory!.trim()
          : null,
      workspaceId: workspaceId,
      followConversationWorkspace: followConversationWorkspace,
    );
    await _serializeServerMutation(() async {
      beforeCommit?.call();
      final next = <McpServerConfig>[..._servers, cfg];
      await _persistServers(next);
      _servers = next;
      _connections[id] = _ServerConnection();
      _notify();
      if (enabled) {
        unawaited(connect(id));
      }
    });
    return id;
  }

  Future<void> updateServer(McpServerConfig updated) =>
      _updateServer(updated, preserveLatestTools: false);

  Future<void> updateServerMetadata(
    McpServerConfig updated, {
    bool replaceOAuthSettings = false,
    void Function()? beforeCommit,
    bool waitForDisconnect = true,
  }) => _updateServer(
    updated,
    preserveLatestTools: true,
    replaceOAuthSettings: replaceOAuthSettings,
    beforeCommit: beforeCommit,
    waitForDisconnect: waitForDisconnect,
  );

  Future<void> _updateServer(
    McpServerConfig updated, {
    required bool preserveLatestTools,
    bool replaceOAuthSettings = false,
    void Function()? beforeCommit,
    bool waitForDisconnect = true,
  }) async {
    _DetachedConnection? detached;
    var reconnect = false;
    int? connectionGeneration;
    await _serializeServerMutation(() async {
      beforeCommit?.call();
      final idx = _servers.indexWhere((e) => e.id == updated.id);
      if (idx < 0) return;
      final previous = _servers[idx];
      final resourceChanged =
          !_isRemoteTransport(updated.transport) ||
          updated.url.trim() != previous.url.trim();
      if (resourceChanged) _declaredIcons.remove(updated.id);
      final oauthSettingsChanged =
          replaceOAuthSettings && !_sameOAuthSettings(updated, previous);
      final effectiveUpdated = resourceChanged
          ? updated.copyWith(
              clearOAuth: true,
              clearOAuthClient:
                  !replaceOAuthSettings ||
                  updated.oauthClient?.registrationSource ==
                      McpOAuthClientRegistrationSource.dcr,
            )
          : updated.copyWith(
              oauth: previous.oauth,
              clearOAuth: oauthSettingsChanged,
              clearOAuthClient:
                  replaceOAuthSettings && updated.oauthClient == null,
              oauthClient: replaceOAuthSettings
                  ? updated.oauthClient
                  : _mergeOAuthClient(
                      updated.oauthClient,
                      previous.oauthClient,
                    ),
            );
      final next = List<McpServerConfig>.of(_servers)
        ..[idx] = preserveLatestTools
            ? effectiveUpdated.copyWith(
                tools: previous.tools,
                toolPreferencesOnly: previous.toolPreferencesOnly,
              )
            : effectiveUpdated;
      await _persistServers(next);
      _servers = next;
      detached = _detachConnection(updated.id);
      _resetOAuthFlowState(
        _connections.putIfAbsent(updated.id, _ServerConnection.new),
      );
      _notify();
      reconnect = effectiveUpdated.enabled;
      connectionGeneration = _connections[updated.id]?.generation;
    });
    final committedConnection = detached;
    if (committedConnection == null) return;
    final cleanup = _finishDisconnect(
      committedConnection,
      terminateSession: true,
    );
    Future<void> settle() async {
      await cleanup;
      if (reconnect &&
          _connections[updated.id]?.generation == connectionGeneration) {
        unawaited(connect(updated.id));
      }
    }

    if (reconnect && waitForDisconnect) {
      await settle();
    } else {
      unawaited(settle().catchError((_) {}));
    }
  }

  Future<void> removeServer(
    String id, {
    void Function()? beforeCommit,
    bool waitForDisconnect = true,
  }) async {
    _DetachedConnection? detached;
    await _serializeServerMutation(() async {
      beforeCommit?.call();
      final next = _servers.where((e) => e.id != id).toList(growable: false);
      await _persistServers(next);
      detached = _detachConnection(id);
      _servers = next;
      _connections.remove(id);
      _declaredIcons.remove(id);
      _notify();
    });
    final committedConnection = detached;
    if (committedConnection != null) {
      final cleanup = _finishDisconnect(
        committedConnection,
        terminateSession: true,
      );
      if (waitForDisconnect) {
        await cleanup;
      } else {
        unawaited(cleanup.catchError((_) {}));
      }
    }
  }

  List<McpGroup> get groups => _presentation.groups;
  McpServerPresentation presentationFor(String id) =>
      _presentation.servers[id] ?? const McpServerPresentation();
  bool groupCollapsed(String id) => _presentation.collapsed.contains(id);
  List<Map<String, dynamic>> declaredIconsFor(String id) =>
      List.unmodifiable(_declaredIcons[id] ?? const []);

  Future<void> _updatePresentation(
    McpPresentation Function(McpPresentation current) update,
  ) => _serializeServerMutation(() async {
    final next = update(_presentation);
    await preferences.setString(presentationKey, jsonEncode(next.toJson()));
    _presentation = next;
    _notify();
  });

  Future<String> createGroup(String name) async {
    final id = const Uuid().v4();
    await _updatePresentation((current) {
      final trimmed = name.trim();
      if (trimmed.isEmpty ||
          current.groups.any(
            (g) => g.name.toLowerCase() == trimmed.toLowerCase(),
          )) {
        throw ArgumentError('Group name must be nonempty and unique');
      }
      return current.copyWith(
        groups: [
          ...current.groups,
          McpGroup(id: id, name: trimmed),
        ],
      );
    });
    return id;
  }

  Future<void> renameGroup(String id, String name) =>
      _updatePresentation((current) {
        final trimmed = name.trim();
        if (trimmed.isEmpty ||
            current.groups.any(
              (g) =>
                  g.id != id && g.name.toLowerCase() == trimmed.toLowerCase(),
            )) {
          throw ArgumentError('Group name must be nonempty and unique');
        }
        return current.copyWith(
          groups: [
            for (final group in current.groups)
              group.id == id ? McpGroup(id: id, name: trimmed) : group,
          ],
        );
      });

  Future<void> deleteGroup(String id) => _updatePresentation(
    (current) => current.copyWith(
      groups: current.groups.where((group) => group.id != id).toList(),
      servers: current.servers.map(
        (key, value) => MapEntry(
          key,
          value.groupId == id ? McpServerPresentation(icon: value.icon) : value,
        ),
      ),
      collapsed: {...current.collapsed}..remove(id),
    ),
  );

  Future<void> reorderGroup(String id, int newIndex) =>
      _updatePresentation((current) {
        final groups = [...current.groups];
        final oldIndex = groups.indexWhere((group) => group.id == id);
        if (oldIndex < 0) return current;
        final group = groups.removeAt(oldIndex);
        groups.insert(newIndex.clamp(0, groups.length), group);
        return current.copyWith(groups: groups);
      });

  Future<void> setGroupCollapsed(String id, bool collapsed) =>
      _updatePresentation((current) {
        final next = {...current.collapsed};
        if (collapsed) {
          next.add(id);
        } else {
          next.remove(id);
        }
        return current.copyWith(collapsed: next);
      });

  Future<void> moveServersToGroup(Set<String> ids, String? groupId) =>
      _updatePresentation((current) {
        if (groupId != null &&
            !current.groups.any((group) => group.id == groupId)) {
          throw ArgumentError.value(groupId);
        }
        final entries = {...current.servers};
        for (final id in ids) {
          if (getById(id) == null) continue;
          entries[id] = McpServerPresentation(
            groupId: groupId,
            icon: entries[id]?.icon,
          );
        }
        return current.copyWith(servers: entries);
      });

  Future<void> setServerIcon(String id, McpServerIcon? icon) =>
      _updatePresentation((current) {
        if (getById(id) == null) return current;
        return current.copyWith(
          servers: {
            ...current.servers,
            id: McpServerPresentation(
              groupId: current.servers[id]?.groupId,
              icon: icon,
            ),
          },
        );
      });

  Future<void> setServersEnabled(Set<String> ids, bool enabled) async {
    for (final id in ids) {
      final server = getById(id);
      if (server != null && server.enabled != enabled) {
        await updateServerMetadata(server.copyWith(enabled: enabled));
      }
    }
  }

  Future<void> removeServers(
    Set<String> ids, {
    void Function()? beforeCommit,
    bool waitForDisconnect = true,
  }) async {
    for (final id in ids) {
      await removeServer(
        id,
        beforeCommit: beforeCommit,
        waitForDisconnect: waitForDisconnect,
      );
    }
    await _updatePresentation(
      (current) => current.copyWith(
        servers: {...current.servers}..removeWhere((id, _) => ids.contains(id)),
      ),
    );
  }

  Future<void> clearClientCertificate(String certificateId) async {
    for (final server in servers) {
      if (server.clientCertificateId != certificateId) continue;
      await updateServerMetadata(
        server.copyWith(clearClientCertificate: true),
        waitForDisconnect: false,
      );
    }
  }

  Future<void> restoreServer(
    McpServerConfig server,
    McpServerPresentation presentation,
  ) async {
    var restored = false;
    await _serializeServerMutation(() async {
      if (getById(server.id) != null) return;
      final next = [..._servers, server];
      await _persistServers(next);
      _servers = next;
      restored = true;
      _connections[server.id] = _ServerConnection();
      _notify();
    });
    if (!restored) return;
    await _updatePresentation(
      (current) => current.copyWith(
        servers: {
          ...current.servers,
          server.id: McpServerPresentation(
            icon: presentation.icon,
            groupId:
                current.groups.any((group) => group.id == presentation.groupId)
                ? presentation.groupId
                : null,
          ),
        },
      ),
    );
    if (server.enabled) unawaited(connect(server.id));
  }

  Future<void> moveServerBefore(
    String id,
    String? groupId,
    String? beforeId,
  ) async {
    if (presentationFor(id).groupId != groupId) {
      await moveServersToGroup({id}, groupId);
    }
    final current = _servers;
    final oldIndex = current.indexWhere((server) => server.id == id);
    if (oldIndex < 0) return;
    final remaining = current.where((server) => server.id != id).toList();
    final newIndex = beforeId == null
        ? remaining.length
        : remaining.indexWhere((server) => server.id == beforeId);
    if (newIndex >= 0) await reorderServers(oldIndex, newIndex);
  }

  Future<void> reorderServers(int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return;
    if (oldIndex < 0 || oldIndex >= _servers.length) return;
    if (newIndex < 0 || newIndex >= _servers.length) return;
    final intended = List<McpServerConfig>.of(_servers);
    final moved = intended.removeAt(oldIndex);
    intended.insert(newIndex, moved);
    final predecessorId = newIndex > 0 ? intended[newIndex - 1].id : null;
    final successorId = newIndex + 1 < intended.length
        ? intended[newIndex + 1].id
        : null;
    await _serializeServerMutation(() async {
      final currentOldIndex = _servers.indexWhere(
        (server) => server.id == moved.id,
      );
      if (currentOldIndex < 0) return;
      final next = List<McpServerConfig>.of(_servers);
      final current = next.removeAt(currentOldIndex);
      var insertionIndex = successorId == null
          ? -1
          : next.indexWhere((server) => server.id == successorId);
      if (insertionIndex < 0 && predecessorId != null) {
        final predecessorIndex = next.indexWhere(
          (server) => server.id == predecessorId,
        );
        if (predecessorIndex >= 0) insertionIndex = predecessorIndex + 1;
      }
      if (insertionIndex < 0) {
        insertionIndex = newIndex.clamp(0, next.length);
      }
      next.insert(insertionIndex, current);
      await _persistServers(next);
      _servers = next;
      _notify();
    });
  }

  Future<void> setToolEnabled(
    String serverId,
    String toolName,
    bool enabled,
  ) async {
    await _serializeServerMutation(() async {
      final idx = _servers.indexWhere((e) => e.id == serverId);
      if (idx < 0) return;
      final server = _servers[idx];
      final tools = server.tools
          .map((t) => t.name == toolName ? t.copyWith(enabled: enabled) : t)
          .toList();
      final next = List<McpServerConfig>.of(_servers)
        ..[idx] = server.copyWith(tools: tools);
      await _persistServers(next);
      _servers = next;
      _notify();
    });
  }

  /// Set whether a tool requires user approval before execution.
  Future<void> setToolNeedsApproval(
    String serverId,
    String toolName,
    bool needsApproval,
  ) async {
    await _serializeServerMutation(() async {
      final idx = _servers.indexWhere((e) => e.id == serverId);
      if (idx < 0) return;
      final server = _servers[idx];
      final tools = server.tools
          .map(
            (t) => t.name == toolName
                ? t.copyWith(needsApproval: needsApproval)
                : t,
          )
          .toList();
      final next = List<McpServerConfig>.of(_servers)
        ..[idx] = server.copyWith(tools: tools);
      await _persistServers(next);
      _servers = next;
      _notify();
    });
  }

  /// Conservative: require approval if any enabled cached tool requires it.
  bool toolNeedsApproval(String toolName) {
    for (final s in _servers) {
      if (!s.enabled) continue;
      for (final t in s.tools) {
        if (t.name == toolName && t.enabled && t.needsApproval) return true;
      }
    }
    return false;
  }

  Future<bool> authorize(String id) {
    final server = getById(id);
    if (server == null ||
        !server.enabled ||
        !_isRemoteTransport(server.transport) ||
        _disposed) {
      return Future<bool>.value(false);
    }
    final state = _connections.putIfAbsent(id, _ServerConnection.new);
    final active = state.authorizationFuture;
    if (active != null) return active;

    final detached = _detachConnection(id);
    final generation = state.generation;
    final session = McpOAuthSession(
      onStageChanged: (_) {
        if (_authorizationIsCurrent(server, state, generation)) _notify();
      },
    );
    state.authorizationSession = session;
    state.status = McpStatus.authorizing;
    state.error = null;
    _notify();
    late final Future<bool> future;
    future = _performAuthorization(server, state, generation, detached, session)
        .whenComplete(() {
          if (identical(state.authorizationFuture, future)) {
            state.authorizationFuture = null;
          }
          if (identical(state.authorizationSession, session)) {
            state.authorizationSession = null;
            _notify();
          }
        });
    state.authorizationFuture = future;
    return future;
  }

  Future<bool> _performAuthorization(
    McpServerConfig server,
    _ServerConnection state,
    int generation,
    _DetachedConnection detached,
    McpOAuthSession session,
  ) async {
    await _finishDisconnect(detached, terminateSession: true);
    if (!_authorizationIsCurrent(server, state, generation)) return false;
    try {
      final oauth = await _oauthService.authorize(
        serverUrl: server.url,
        serverName: server.name,
        headers: server.headers,
        wwwAuthenticate: state.oauthChallenges,
        additionalScopes: state.additionalOAuthScopes.toList(),
        clientRegistration: _authorizationRegistration(server, state),
        loopbackRedirect: server.oauthRedirectUri == null
            ? null
            : Uri.parse(server.oauthRedirectUri!),
        session: session,
        serverClient: _oauthServerClient(server),
        onClientRegistered: (registration) => _persistOAuthRegistration(
          server,
          state,
          generation,
          session,
          registration,
        ),
      );
      if (!_authorizationIsCurrent(server, state, generation)) return false;
      final persisted = await _persistOAuthState(
        server.id,
        oauth,
        expectedConnection: state,
        expectedGeneration: generation,
      );
      if (!persisted) return false;
      state.reRegisterDynamicClient = false;
      session.moveTo(McpOAuthStage.reconnect);
      final connected = await session.wait(
        _connect(server.id, retryUnauthorized: false),
      );
      if (connected ||
          !_isDesktopPlatform() ||
          state.status != McpStatus.error ||
          !_authorizationIsCurrent(server, state, generation)) {
        return connected;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (state.status != McpStatus.error ||
          !_authorizationIsCurrent(server, state, generation)) {
        return false;
      }
      _resetConnectionRetry(state);
      return await session.wait(_connect(server.id, retryUnauthorized: false));
    } on McpOAuthCancelled {
      if (_authorizationIsCurrent(server, state, generation)) {
        state.status = McpStatus.needsAuthorization;
        state.error = null;
        _notify();
      }
      return false;
    } catch (error) {
      if (!_authorizationIsCurrent(server, state, generation)) return false;
      // Keep Sign in available after an authorization failure. The user can
      // correct client settings or retry without a separate MCP reconnect.
      state.status = McpStatus.needsAuthorization;
      if (error is McpOAuthException && error.oauthError == 'invalid_client') {
        state.reRegisterDynamicClient = true;
      }
      state.error = error.toString();
      _notify();
      return false;
    }
  }

  Future<void> cancelAuthorization(String id) async {
    final state = _connections[id];
    if (state?.authorizationSession == null) return;
    final detached = _detachConnection(id);
    state!.status = McpStatus.needsAuthorization;
    _notify();
    await _finishDisconnect(detached, terminateSession: true);
  }

  Future<void> _persistOAuthRegistration(
    McpServerConfig server,
    _ServerConnection state,
    int generation,
    McpOAuthSession session,
    McpOAuthClientRegistration registration,
  ) => _serializeServerMutation(() async {
    session.check();
    if (!_authorizationIsCurrent(server, state, generation)) {
      throw const McpOAuthCancelled();
    }
    final index = _servers.indexWhere((entry) => entry.id == server.id);
    final current = _servers[index];
    final credentialChanged =
        current.oauth != null &&
        (current.oauth!.authorizationServer !=
                registration.authorizationServer ||
            current.oauth!.clientId != registration.clientId);
    final next = List<McpServerConfig>.of(_servers)
      ..[index] = current.copyWith(
        oauthClient: registration,
        clearOAuth: credentialChanged,
      );
    await _persistServers(next);
    _servers = next;
    if (_authorizationIsCurrent(server, state, generation)) {
      state.reRegisterDynamicClient = false;
    }
  });

  bool _authorizationIsCurrent(
    McpServerConfig server,
    _ServerConnection state,
    int generation,
  ) {
    final latest = getById(server.id);
    return !_disposed &&
        identical(_connections[server.id], state) &&
        state.generation == generation &&
        latest?.enabled == true &&
        latest?.url == server.url;
  }

  McpOAuthClientRegistration? _authorizationRegistration(
    McpServerConfig server,
    _ServerConnection state,
  ) {
    final configured = server.oauthClient;
    if (configured != null) {
      if (state.reRegisterDynamicClient &&
          configured.registrationSource ==
              McpOAuthClientRegistrationSource.dcr) {
        return null;
      }
      return configured;
    }
    final oauth = server.oauth;
    if (oauth == null ||
        (state.reRegisterDynamicClient &&
            oauth.registrationSource == McpOAuthClientRegistrationSource.dcr)) {
      return null;
    }
    return McpOAuthClientRegistration(
      clientId: oauth.clientId,
      clientSecret: oauth.clientSecret,
      tokenEndpointAuthMethod: oauth.tokenEndpointAuthMethod,
      authorizationServer: oauth.authorizationServer,
      redirectUri: oauth.redirectUri,
      registrationSource: oauth.registrationSource,
    );
  }

  Future<bool> _persistOAuthState(
    String id,
    McpOAuthState oauth, {
    _ServerConnection? expectedConnection,
    int? expectedGeneration,
    String? expectedResource,
    String? expectedAccessToken,
  }) => _serializeServerMutation(() async {
    if (expectedConnection != null &&
        !identical(_connections[id], expectedConnection)) {
      return false;
    }
    if (expectedGeneration != null &&
        _connections[id]?.generation != expectedGeneration) {
      return false;
    }
    final index = _servers.indexWhere((server) => server.id == id);
    if (index < 0) return false;
    final server = _servers[index];
    if (!McpServerConfig._oauthMatchesServer(oauth, server.url)) {
      return false;
    }
    if (expectedResource != null) {
      final current = server.oauth;
      if (current == null ||
          current.resource != expectedResource ||
          (expectedAccessToken != null &&
              current.accessToken != expectedAccessToken)) {
        return false;
      }
    }
    final configuredClient = server.oauthClient;
    final McpOAuthClientRegistration? boundClient;
    if (configuredClient?.registrationSource ==
        McpOAuthClientRegistrationSource.dcr) {
      boundClient = McpOAuthClientRegistration(
        clientId: oauth.clientId,
        clientSecret: oauth.clientSecret,
        tokenEndpointAuthMethod: oauth.tokenEndpointAuthMethod,
        authorizationServer: oauth.authorizationServer,
        redirectUri: oauth.redirectUri,
        registrationSource: oauth.registrationSource,
      );
    } else if (configuredClient != null &&
        configuredClient.authorizationServer == null &&
        configuredClient.registrationSource ==
            McpOAuthClientRegistrationSource.preRegistered) {
      boundClient = McpOAuthClientRegistration(
        clientId: configuredClient.clientId,
        clientSecret: configuredClient.clientSecret,
        tokenEndpointAuthMethod: configuredClient.tokenEndpointAuthMethod,
        authorizationServer: oauth.authorizationServer,
        redirectUri: configuredClient.redirectUri,
        registrationSource: configuredClient.registrationSource,
      );
    } else {
      boundClient = configuredClient;
    }
    final next = List<McpServerConfig>.of(_servers)
      ..[index] = server.copyWith(oauth: oauth, oauthClient: boundClient);
    await _persistServers(next);
    _servers = next;
    _notify();
    return true;
  });

  Future<McpServerConfig> _withFreshOAuth(
    McpServerConfig server,
    _ServerConnection state,
  ) async {
    final oauth = server.oauth;
    if (oauth == null || !oauth.shouldRefresh()) return server;
    final active = state.oauthRefreshFuture;
    if (active != null) {
      await active;
      return getById(server.id) ?? server;
    }

    late final Future<McpOAuthState?> future;
    future =
        (() async {
          final latest = getById(server.id);
          final latestOAuth = latest?.oauth;
          if (latestOAuth == null || !latestOAuth.shouldRefresh()) {
            return latestOAuth;
          }
          final generation = state.generation;
          final refreshed = await _oauthService.refresh(
            latestOAuth,
            serverClient: _oauthServerClient(server),
          );
          final persisted = await _persistOAuthState(
            server.id,
            refreshed,
            expectedConnection: state,
            expectedGeneration: generation,
            expectedResource: latestOAuth.resource,
            expectedAccessToken: latestOAuth.accessToken,
          );
          return persisted ? refreshed : getById(server.id)?.oauth;
        })().whenComplete(() {
          if (identical(state.oauthRefreshFuture, future)) {
            state.oauthRefreshFuture = null;
          }
        });
    state.oauthRefreshFuture = future;
    await future;
    return getById(server.id) ?? server;
  }

  Future<void> connect(String id) async {
    final state = _connections[id];
    if (state != null) _resetConnectionRetry(state);
    await _connect(id);
  }

  Future<bool> _connect(String id, {bool retryUnauthorized = true}) {
    final server = getById(id);
    if (server == null || !server.enabled || _disposed) {
      return Future<bool>.value(false);
    }
    if (server.followConversationWorkspace) {
      if (!supportsStdioWorkspaceBinding) {
        final state = _connections[id];
        state?.status = McpStatus.error;
        state?.error =
            'Following a conversation workspace requires the mobile Linux environment.';
        _notify();
      }
      return Future<bool>.value(false);
    }
    if (server.transport == McpTransportType.stdio && !supportsStdio) {
      return Future<bool>.value(false);
    }
    final state = _connections.putIfAbsent(id, _ServerConnection.new);
    final active = state.connectFuture;
    if (active != null) return active;
    if (state.client?.isConnected == true) {
      state.status = McpStatus.connected;
      state.error = null;
      _notify();
      unawaited(refreshTools(id));
      return Future<bool>.value(true);
    }

    if (state.manuallyDisconnected ||
        state.automaticConnectStopped ||
        (state.connectRetryAt?.isAfter(_now()) ?? false)) {
      return Future<bool>.value(false);
    }
    return _beginConnect(
      id,
      server,
      state,
      retryUnauthorized: retryUnauthorized,
    );
  }

  Future<bool> _beginConnect(
    String id,
    McpServerConfig server,
    _ServerConnection state, {
    Future<bool>? waitFor,
    bool retryUnauthorized = true,
  }) {
    state.status = McpStatus.connecting;
    state.error = null;
    final generation = state.generation;
    _notify();
    late final Future<bool> future;
    future =
        (() async {
          if (waitFor != null) {
            try {
              await waitFor;
            } catch (_) {}
          }
          if (_disposed ||
              state.generation != generation ||
              getById(id)?.enabled != true) {
            return false;
          }
          return _performConnect(
            id,
            server,
            state,
            generation,
            retryUnauthorized: retryUnauthorized,
          );
        })().whenComplete(() {
          if (identical(state.connectFuture, future)) {
            state.connectFuture = null;
          }
        });
    state.connectFuture = future;
    return future.then((connected) {
      if (connected && !_disposed && state is! _WorkspaceConnection) {
        unawaited(refreshTools(id));
      }
      return connected;
    });
  }

  Future<bool> _performConnect(
    String id,
    McpServerConfig server,
    _ServerConnection state,
    int generation, {
    bool retryUnauthorized = true,
  }) async {
    mcp.Client? client;
    mcp.ClientTransport? initializingTransport;
    WorkspaceStdioTransport? workspaceTransport;
    try {
      server = await _withFreshOAuth(server, state);
      if (_disposed ||
          state.generation != generation ||
          getById(id)?.enabled != true) {
        return false;
      }
      final clientConfig = mcp.McpClient.simpleConfig(
        name: 'Kelivo MCP',
        version: '1.0.0',
        enableDebugLogging: false,
        requestTimeout: _requestTimeout,
      ).copyWith(maxRetries: 1);

      if (server.transport == McpTransportType.stdio &&
          server.workspaceId != null &&
          !supportsStdioWorkspaceBinding) {
        throw StateError(
          'Workspace binding requires the mobile Linux environment. '
          'Unbind the workspace to run this server on desktop.',
        );
      }

      if (server.transport == McpTransportType.inmemory) {
        client = mcp.McpClient.createClient(clientConfig);
        await client.connect(
          KelivoInMemoryClientTransport(KelivoFetchMcpServerEngine()),
        );
      } else if (server.transport == McpTransportType.stdio &&
          !_isDesktopPlatform()) {
        final runtime = workspaceRuntime?.runtime;
        if (!supportsStdio || runtime is! WorkspaceStdioRuntime) {
          throw StateError('Workspace environment is not ready');
        }
        final config = await environment!.loadExecutionConfig(
          overrides: server.env,
        );
        final workspaceId = state is _WorkspaceConnection
            ? state.scope.workspaceId
            : server.workspaceId;
        final mounts = await _stdioWorkspaceMounts(workspaceId, state);
        final cwd =
            server.workingDirectory ??
            (workspaceId == null ? '/root' : '/workspace');
        await requireWorkspaceStdioCommand(
          runtime: runtime,
          command: server.command ?? '',
          cwd: cwd,
          mounts: mounts,
          environment: config.variables,
          timeout: _requestTimeout,
          isCancelled: () =>
              _disposed || state.generation != generation || !supportsStdio,
        );
        final transport = await WorkspaceStdioTransport.start(
          runtime: runtime,
          command: server.command ?? '',
          arguments: server.args,
          cwd: cwd,
          mounts: mounts,
          environment: config.variables,
          startupTimeout: _requestTimeout,
          isCancelled: () => _disposed || state.generation != generation,
        );
        workspaceTransport = transport;
        if (state is _WorkspaceConnection) state.transport = transport;
        if (_disposed || state.generation != generation) {
          transport.close();
          await transport.onClose;
          return false;
        }
        // Keep the process cancellable while initialize installs dependencies
        // or waits for the server; state.client is assigned only on success.
        state.initializingTransport = transport;
        initializingTransport = transport;
        client = mcp.McpClient.createClient(clientConfig);
        // Package launchers can install dependencies before initialize is
        // answered. Keep this separate from the user's tool-call timeout.
        const installTimeout = Duration(minutes: 2);
        client.setRequestTimeout(
          _requestTimeout > installTimeout ? _requestTimeout : installTimeout,
        );
        try {
          await client.connect(transport);
        } finally {
          client.setRequestTimeout(_requestTimeout);
        }
      } else {
        final transportConfig = await _transportConfig(server);
        final authorizationSession = state.authorizationSession;
        authorizationSession?.check();
        final opening = mcp.McpClient.createTransport(transportConfig).then((
          transport,
        ) {
          if (_disposed || state.generation != generation) transport.close();
          return transport;
        });
        final transport =
            await (authorizationSession?.wait(opening) ?? opening);
        if (_disposed || state.generation != generation) return false;
        // An OAuth attempt can be cancelled during initialize. Ordinary manual
        // reconnects still finish the old initialize and terminate its session.
        if (authorizationSession != null) {
          state.initializingTransport = initializingTransport = transport;
        }
        client = mcp.McpClient.createClient(clientConfig);
        await client.connect(transport);
      }
      final connectedClient = client;

      if (_disposed ||
          state.generation != generation ||
          getById(id)?.enabled != true) {
        await connectedClient.terminateSession();
        connectedClient.dispose();
        return false;
      }

      state.client = connectedClient;
      final icons = connectedClient.serverInfo?['icons'];
      _declaredIcons[id] = icons is List
          ? [
              for (final icon in icons.take(16))
                if (icon is Map && icon['src'] is String)
                  Map<String, dynamic>.from(icon),
            ]
          : const [];
      state.status = McpStatus.connected;
      state.error = null;
      _finishScopeUpgrade(state, 'connect');
      _resetConnectionRetry(state);
      _attachClient(
        id,
        state,
        connectedClient,
        generation,
        workspaceTransport: workspaceTransport,
      );
      _notify();
      return true;
    } catch (error) {
      client?.dispose();
      if (_disposed || state.generation != generation) return false;
      Object effectiveError = error;
      _rememberOAuthChallenge(state, error);
      if (retryUnauthorized && _isHttpUnauthorized(error)) {
        try {
          if (await _refreshOAuthAfterUnauthorized(server, state)) {
            final latest = getById(id);
            if (latest == null || state.generation != generation) return false;
            return await _performConnect(
              id,
              latest,
              state,
              generation,
              retryUnauthorized: false,
            );
          }
        } catch (refreshError) {
          effectiveError = refreshError;
        }
      }
      final requiresAuthorization = await _requiresOAuthAuthorization(
        server,
        state,
        effectiveError,
        operation: 'connect',
      );
      if (_disposed || state.generation != generation) return false;
      if (requiresAuthorization) {
        state.automaticConnectStopped = true;
        state.status = McpStatus.needsAuthorization;
        state.error = effectiveError.toString();
        _notify();
        return false;
      }
      _recordConnectionFailure(state, effectiveError);
      state.status = McpStatus.error;
      state.error =
          workspaceTransport?.describeError(effectiveError) ??
          effectiveError.toString();
      _notify();
      return false;
    } finally {
      if (initializingTransport != null &&
          identical(state.initializingTransport, initializingTransport)) {
        state.initializingTransport = null;
      }
    }
  }

  McpOAuthServerClient? _oauthServerClient(McpServerConfig server) {
    final id = server.clientCertificateId;
    final uri = Uri.tryParse(server.url);
    if (id == null || uri == null) return null;
    return McpOAuthServerClient(
      uri,
      () => IOClient(HttpClient(context: ClientCertificates.contextFor(id))),
    );
  }

  Future<mcp.TransportConfig> _transportConfig(McpServerConfig server) async {
    final effectiveHeaders = Map<String, String>.of(server.headers);
    if (server.oauth != null &&
        !_containsHeader(effectiveHeaders, 'authorization')) {
      effectiveHeaders['Authorization'] = server.oauth!.authorizationHeader;
    }
    final headers = effectiveHeaders.isEmpty ? null : effectiveHeaders;
    final securityContext = ClientCertificates.contextFor(
      server.clientCertificateId,
    );
    if (server.transport == McpTransportType.sse) {
      return mcp.TransportConfig.sse(
        serverUrl: server.url,
        headers: headers,
        securityContext: securityContext,
      );
    }
    if (server.transport == McpTransportType.http) {
      return mcp.TransportConfig.streamableHttp(
        baseUrl: server.url,
        headers: headers,
        timeout: _requestTimeout,
        terminateOnClose: false,
        securityContext: securityContext,
      );
    }
    if (!_isDesktopPlatform()) {
      throw StateError('STDIO transport not supported on this platform');
    }
    final command = server.command;
    if (command == null || command.isEmpty) {
      throw StateError('STDIO command is empty');
    }
    final environment = await _stdioCommandResolver.resolveEnvironmentWithPath(
      server.env,
    );
    if (!await _stdioCommandResolver.commandExists(command, environment)) {
      throw StateError(
        'Command "$command" not found in PATH. '
        'Ensure the command is installed and accessible.',
      );
    }
    return mcp.TransportConfig.stdio(
      command: command,
      arguments: server.args,
      workingDirectory: server.workingDirectory,
      environment: environment.isEmpty ? null : environment,
    );
  }

  Future<bool> _requiresOAuthAuthorization(
    McpServerConfig server,
    _ServerConnection state,
    Object error, {
    required String operation,
  }) async {
    if (!_isRemoteTransport(server.transport) ||
        _containsHeader(server.headers, 'authorization')) {
      return false;
    }
    if (error is McpOAuthException) {
      final registrationSource =
          server.oauthClient?.registrationSource ??
          server.oauth?.registrationSource;
      if (error.oauthError == 'invalid_client' &&
          registrationSource == McpOAuthClientRegistrationSource.dcr) {
        state.reRegisterDynamicClient = true;
        return true;
      }
      return error.requiresAuthorization;
    }
    final challenges = _wwwAuthenticate(error);
    if (challenges.isNotEmpty) state.oauthChallenges = challenges;
    if (error is mcp.McpHttpError && error.statusCode == 403) {
      return _prepareScopeStepUp(server, state, error, operation);
    }
    final looksUnauthorized = _looksUnauthorized(error);
    if (!looksUnauthorized) return false;
    if (server.oauth == null) {
      unawaited(
        _oauthService.prefetchAuthorization(
          server.url,
          headers: server.headers,
          wwwAuthenticate: challenges,
          serverClient: _oauthServerClient(server),
        ),
      );
    }
    return true;
  }

  bool _looksUnauthorized(Object error) {
    if (error is mcp.McpHttpError) {
      return error.statusCode == 401 ||
          (error.statusCode == 403 && _isInsufficientScope(error));
    }
    final message = error.toString().toLowerCase();
    return message.contains('401') ||
        message.contains('unauthorized') ||
        message.contains('invalid_token') ||
        message.contains('authentication failed');
  }

  bool _isHttpUnauthorized(Object error) =>
      error is mcp.McpHttpError && error.statusCode == 401;

  List<String> _wwwAuthenticate(Object error) =>
      error is mcp.McpHttpError ? error.wwwAuthenticate : const [];

  void _rememberOAuthChallenge(_ServerConnection state, Object error) {
    final challenges = _wwwAuthenticate(error);
    if (challenges.isNotEmpty) state.oauthChallenges = challenges;
  }

  bool _isInsufficientScope(mcp.McpHttpError error) =>
      McpOAuthService.bearerChallengeHasError(
        error.wwwAuthenticate,
        'insufficient_scope',
      );

  bool _prepareScopeStepUp(
    McpServerConfig server,
    _ServerConnection state,
    mcp.McpHttpError error,
    String operation,
  ) {
    if (!_isInsufficientScope(error)) {
      return false;
    }
    final attempts = state.scopeEscalationAttempts[operation] ?? 0;
    if (attempts >= 2) {
      _finishScopeUpgrade(state, operation);
      return false;
    }
    final challenged = McpOAuthService.bearerChallengeParameterForError(
      error.wwwAuthenticate,
      'insufficient_scope',
      'scope',
    );
    if (challenged == null || challenged.trim().isEmpty) return false;
    state.scopeEscalationAttempts[operation] = attempts + 1;
    state.oauthChallenges = error.wwwAuthenticate;
    state.additionalOAuthScopes.addAll(
      (server.oauth?.scope ?? '')
          .split(RegExp(r'\s+'))
          .where((scope) => scope.isNotEmpty),
    );
    state.additionalOAuthScopes.addAll(
      challenged.split(RegExp(r'\s+')).where((scope) => scope.isNotEmpty),
    );
    return true;
  }

  void _finishScopeUpgrade(_ServerConnection state, String operation) {
    state.scopeEscalationAttempts.remove(operation);
    if (state.scopeEscalationAttempts.isEmpty) {
      state.oauthChallenges = const [];
      state.additionalOAuthScopes.clear();
    }
  }

  void _resetOAuthFlowState(_ServerConnection state) {
    state.oauthChallenges = const [];
    state.additionalOAuthScopes.clear();
    state.scopeEscalationAttempts.clear();
    state.reRegisterDynamicClient = false;
  }

  String _scopeOperationForTool(String toolName) => 'tools/call:$toolName';

  Future<bool> _refreshOAuthAfterUnauthorized(
    McpServerConfig server,
    _ServerConnection state,
  ) async {
    if (_containsHeader(server.headers, 'authorization')) return false;
    final before = server.oauth;
    if (before?.refreshToken?.isNotEmpty != true) return false;
    final active = state.oauthRefreshFuture;
    if (active != null) {
      await active;
      return getById(server.id)?.oauth?.accessToken != before!.accessToken;
    }

    late final Future<McpOAuthState?> future;
    future =
        (() async {
          final latest = getById(server.id);
          final latestOAuth = latest?.oauth;
          if (latestOAuth?.refreshToken?.isNotEmpty != true) return latestOAuth;
          final generation = state.generation;
          final refreshed = await _oauthService.refresh(
            latestOAuth!,
            serverClient: _oauthServerClient(server),
          );
          final persisted = await _persistOAuthState(
            server.id,
            refreshed,
            expectedConnection: state,
            expectedGeneration: generation,
            expectedResource: latestOAuth.resource,
            expectedAccessToken: latestOAuth.accessToken,
          );
          return persisted ? refreshed : getById(server.id)?.oauth;
        })().whenComplete(() {
          if (identical(state.oauthRefreshFuture, future)) {
            state.oauthRefreshFuture = null;
          }
        });
    state.oauthRefreshFuture = future;
    await future;
    return getById(server.id)?.oauth?.accessToken != before!.accessToken;
  }

  Future<mcp.Client?> _recoverOAuthClientAfterUnauthorized(
    String id,
    _ServerConnection state,
    mcp.Client failedClient,
  ) {
    final active = state.oauthRecoveryFuture;
    if (active != null) return active;
    late final Future<mcp.Client?> future;
    future =
        (() async {
          final server = getById(id);
          if (server == null ||
              !await _refreshOAuthAfterUnauthorized(server, state)) {
            return null;
          }
          if (!identical(state.client, failedClient)) {
            final current = state.client;
            return current?.isConnected == true ? current : null;
          }
          final detached = _detachConnection(id);
          await _finishDisconnect(detached, terminateSession: false);
          if (_disposed || getById(id)?.enabled != true) return null;
          return await _connect(id) ? state.client : null;
        })().whenComplete(() {
          if (identical(state.oauthRecoveryFuture, future)) {
            state.oauthRecoveryFuture = null;
          }
        });
    state.oauthRecoveryFuture = future;
    return future;
  }

  bool _containsHeader(Map<String, String> headers, String name) =>
      headers.keys.any((header) => header.toLowerCase() == name.toLowerCase());

  static McpOAuthClientRegistration? _mergeOAuthClient(
    McpOAuthClientRegistration? incoming,
    McpOAuthClientRegistration? existing,
  ) {
    if (incoming == null) return existing;
    if (incoming.clientSecret != null ||
        existing == null ||
        incoming.clientId != existing.clientId ||
        incoming.authorizationServer != existing.authorizationServer ||
        incoming.registrationSource != existing.registrationSource) {
      return incoming;
    }
    return McpOAuthClientRegistration(
      clientId: incoming.clientId,
      clientSecret: existing.clientSecret,
      tokenEndpointAuthMethod: incoming.tokenEndpointAuthMethod,
      authorizationServer: incoming.authorizationServer,
      redirectUri: incoming.redirectUri ?? existing.redirectUri,
      registrationSource: incoming.registrationSource,
    );
  }

  static bool _sameOAuthSettings(McpServerConfig left, McpServerConfig right) =>
      left.oauthRedirectUri == right.oauthRedirectUri &&
      mapEquals(left.oauthClient?.toJson(), right.oauthClient?.toJson());

  bool _isRemoteTransport(McpTransportType transport) =>
      transport == McpTransportType.http || transport == McpTransportType.sse;

  void _attachClient(
    String id,
    _ServerConnection state,
    mcp.Client client,
    int generation, {
    WorkspaceStdioTransport? workspaceTransport,
  }) {
    client.onDisconnect.listen((_) {
      if (_disposed ||
          state.generation != generation ||
          !identical(state.client, client)) {
        return;
      }
      state.client = null;
      if (state is _WorkspaceConnection) state.tools = null;
      state.refreshDirty = false;
      final failed = workspaceTransport?.failed == true;
      state.status = McpStatus.error;
      state.error = failed
          ? workspaceTransport!.describeError('STDIO transport disconnected')
          : 'MCP connection closed. It will reconnect when next used.';
      client.dispose();
      _notify();
    });
    client.onError.listen((error) {
      if (_disposed ||
          state.generation != generation ||
          !identical(state.client, client)) {
        return;
      }
      if (error is mcp.McpHttpError &&
          error.isBackgroundRequest &&
          error.statusCode == 404 &&
          error.sessionIdPresent) {
        if (_isRapidBackgroundSessionExpiry(state)) {
          _stopBackgroundSessionRecovery(state, client, error);
        } else {
          state.lastBackgroundSessionRecoveryAt = DateTime.now();
          _startBackgroundSessionRecovery(id, state, client);
        }
      } else if (_looksUnauthorized(error)) {
        unawaited(_handleClientAuthorizationError(id, state, client, error));
      }
    });
    client.onToolsListChanged(() {
      if (_disposed ||
          state.generation != generation ||
          !identical(state.client, client)) {
        return;
      }
      if (state is _WorkspaceConnection) {
        // A server notification refreshes its catalog, but does not extend
        // the lifetime of a process that no conversation is using.
        unawaited(
          _refreshConnectedTools(id, state).whenComplete(_workspacePool.signal),
        );
      } else {
        unawaited(refreshTools(id));
      }
    });
  }

  Future<void> _handleClientAuthorizationError(
    String id,
    _ServerConnection state,
    mcp.Client client,
    Object error,
  ) async {
    final server = getById(id);
    if (server == null) return;
    Object effectiveError = error;
    _rememberOAuthChallenge(state, error);
    if (_isHttpUnauthorized(error)) {
      try {
        if (await _recoverOAuthClientAfterUnauthorized(id, state, client) !=
            null) {
          return;
        }
      } catch (refreshError) {
        effectiveError = refreshError;
      }
    }
    final requiresAuthorization = await _requiresOAuthAuthorization(
      server,
      state,
      effectiveError,
      operation: 'background',
    );
    if (_disposed || !identical(state.client, client)) {
      return;
    }
    if (!requiresAuthorization) {
      if (effectiveError is McpOAuthException ||
          (effectiveError is mcp.McpHttpError &&
              effectiveError.statusCode == 403)) {
        state.client = null;
        state.status = McpStatus.error;
        state.error = effectiveError.toString();
        client.dispose();
        _notify();
      }
      return;
    }
    state.client = null;
    state.status = McpStatus.needsAuthorization;
    state.error = effectiveError.toString();
    client.dispose();
    _notify();
  }

  Future<void> updateRequestTimeout(
    Duration duration, {
    bool reconnectActive = true,
  }) async {
    if (duration.inMilliseconds <= 0) return;
    if (duration == _requestTimeout) return;
    await _persistTimeout(duration);
    _requestTimeout = duration;
    _notify();
    if (reconnectActive) {
      for (final state in [
        ..._connections.values,
        ..._workspacePool.entries.values,
      ]) {
        state.client?.setRequestTimeout(duration);
      }
    }
  }

  Future<void> disconnect(String id, {bool terminateSession = true}) async {
    final detached = _detachConnection(id);
    _connections[id]?.manuallyDisconnected = true;
    await _finishDisconnect(detached, terminateSession: terminateSession);
  }

  _DetachedConnection _detachConnection(String id) {
    return _detachState(
      _connections.putIfAbsent(id, _ServerConnection.new),
      workspaceCleanup: _workspacePool.closeServer(id),
    );
  }

  _DetachedConnection _detachState(
    _ServerConnection state, {
    Future<void>? workspaceCleanup,
  }) {
    state.generation++;
    state.reconnectFuture = null;
    final active = state.connectFuture;
    final activeAuthorization = state.authorizationFuture;
    final authorizationSession = state.authorizationSession;
    state.authorizationSession = null;
    if (authorizationSession != null) {
      unawaited(authorizationSession.cancel().catchError((_) {}));
    }
    final client = state.client;
    final initializingTransport = state.initializingTransport;
    state.initializingTransport = null;
    initializingTransport?.close();
    state.authorizationFuture = null;
    state.client = null;
    state.status = McpStatus.idle;
    state.error = null;
    _resetConnectionRetry(state);
    state.refreshDirty = false;
    state.lastBackgroundSessionRecoveryAt = null;
    state.sessionRecoveryFuture = null;
    _notify();

    return _DetachedConnection(
      workspaceCleanup: workspaceCleanup,
      activeConnect: active,
      activeAuthorization: activeAuthorization,
      client: client,
      initializingTransport: initializingTransport,
    );
  }

  Future<void> _finishDisconnect(
    _DetachedConnection detached, {
    required bool terminateSession,
  }) async {
    try {
      await detached.initializingTransport?.onClose;
    } catch (_) {
      // The connecting attempt already owns the transport error. Cleanup must
      // still finish when that transport failed before cancellation.
    }
    await detached.workspaceCleanup;
    await detached.activeAuthorization;
    final active = detached.activeConnect;
    if (active != null) {
      try {
        await active;
      } catch (_) {}
    }
    final client = detached.client;
    if (client != null) {
      try {
        if (terminateSession) await client.terminateSession();
      } finally {
        client.dispose();
      }
    }
  }

  Future<bool> reconnect(String id) {
    final state = _connections[id];
    if (_disposed || state == null || getById(id)?.enabled != true) {
      return Future<bool>.value(false);
    }
    final active = state.reconnectFuture;
    if (active != null) return active;
    final detached = _detachConnection(id);
    final generation = state.generation;
    late final Future<bool> future;
    future =
        (() async {
          await _finishDisconnect(detached, terminateSession: true);
          if (_disposed || state.generation != generation) return false;
          if (getById(id)?.followConversationWorkspace == true &&
              supportsStdioWorkspaceBinding) {
            _notify();
            return true;
          }
          if (!await _connect(id)) return false;
          await _awaitHttpSessionSettlement(id);
          return isConnected(id);
        })().whenComplete(() {
          if (identical(state.reconnectFuture, future)) {
            state.reconnectFuture = null;
          }
        });
    state.reconnectFuture = future;
    return future;
  }

  Future<void> _awaitHttpSessionSettlement(String id) async {
    for (var attempt = 0; attempt < 4; attempt++) {
      if (_disposed) return;
      final state = _connections[id];
      if (state == null) return;

      final connecting = state.connectFuture;
      if (connecting != null) {
        try {
          await connecting;
        } catch (_) {}
        continue;
      }

      final client = state.client;
      if (client != null) {
        try {
          await client.waitForBackgroundStream().timeout(_requestTimeout);
        } catch (_) {}
        await _yieldBackgroundSessionHandlers(state);
      }

      final recovery = state.sessionRecoveryFuture ?? state.connectFuture;
      if (recovery != null) {
        try {
          await recovery;
        } catch (_) {}
        continue;
      }
      if (state.status == McpStatus.connecting) continue;
      return;
    }
  }

  Future<void> _yieldBackgroundSessionHandlers(_ServerConnection state) async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(Duration.zero);
      if (state.sessionRecoveryFuture != null ||
          state.connectFuture != null ||
          state.status == McpStatus.connecting ||
          state.status == McpStatus.error) {
        return;
      }
    }
  }

  void _startBackgroundSessionRecovery(
    String id,
    _ServerConnection state,
    mcp.Client client,
  ) {
    final recovery = _recoverExpiredSession(id, state, client);
    state.sessionRecoveryFuture = recovery;
    unawaited(
      recovery.whenComplete(() {
        if (identical(state.sessionRecoveryFuture, recovery)) {
          state.sessionRecoveryFuture = null;
        }
      }),
    );
  }

  Map<String, dynamic> _normalizeArgsForTool(
    McpToolConfig? tool,
    String toolName,
    Map<String, dynamic> args,
  ) {
    try {
      final schema = tool?.schema;
      if (schema == null || schema.isEmpty) return args;
      final cloned = jsonDecode(jsonEncode(args)) as Map<String, dynamic>;
      var normalized = _normalizeBySchema(cloned, schema, propertyName: null);
      if (normalized is! Map<String, dynamic>) return args;
      normalized = _normalizeSpecialCases(toolName, normalized);
      return normalized;
    } catch (_) {
      return args;
    }
  }

  Map<String, dynamic> _normalizeSpecialCases(
    String toolName,
    Map<String, dynamic> args,
  ) {
    try {
      if (toolName == 'firecrawl_search') {
        // sources: ["web"] -> [{"type":"web"}]
        final rawSources = args['sources'];
        if (rawSources is List &&
            rawSources.isNotEmpty &&
            rawSources.every((e) => e is String)) {
          args['sources'] = rawSources.map((e) => {'type': e}).toList();
        }
        // Provide pragmatic defaults for commonly required fields if absent
        args.putIfAbsent('tbs', () => '0');
        args.putIfAbsent('filter', () => '0');
        args.putIfAbsent('location', () => 'us');
        // If tbs/filter are present but empty, coerce to '0'
        if ((args['tbs'] is String) && (args['tbs'] as String).isEmpty) {
          args['tbs'] = '0';
        }
        if ((args['filter'] is String) && (args['filter'] as String).isEmpty) {
          args['filter'] = '0';
        }
        if ((args['location'] is String) &&
            (args['location'] as String).toLowerCase() == 'global') {
          args['location'] = 'us';
        }
        final so = (args['scrapeOptions'] is Map)
            ? (args['scrapeOptions'] as Map).cast<String, dynamic>()
            : <String, dynamic>{};
        so.putIfAbsent('waitFor', () => 0);
        // formats normalization: server expects union of simple literals ["markdown"|"html"|"rawHtml"] OR an object only when type=="json"
        final fm = so['formats'];
        if (fm is List) {
          final norm = <dynamic>[];
          for (final f in fm) {
            if (f is Map) {
              final t = (f['type'] ?? '').toString();
              if (t == 'markdown' || t == 'html' || t == 'rawHtml') {
                norm.add(t);
              } else if (t == 'json') {
                norm.add(f); // keep object form for json
              } else if (t.isNotEmpty) {
                norm.add(t);
              }
            } else if (f is String) {
              if (f == 'json') {
                norm.add({'type': 'json'});
              } else {
                norm.add(f);
              }
            } else {
              norm.add(f);
            }
          }
          so['formats'] = norm;
        }
        args['scrapeOptions'] = so;
      }
    } catch (_) {}
    return args;
  }

  dynamic _normalizeBySchema(
    dynamic value,
    Map<String, dynamic> schema, {
    String? propertyName,
  }) {
    try {
      // Handle anyOf/oneOf by choosing first matching branch; if value is null, attempt defaults
      final List<Map<String, dynamic>> unions = _schemaUnions(schema);
      if (unions.isNotEmpty) {
        // Heuristic only for certain fields (e.g., sources) — DO NOT apply globally.
        if (value is String && propertyName == 'sources') {
          final objBranch = unions.firstWhere(
            (m) =>
                _schemaTypes(m).contains('object') &&
                ((m['properties'] as Map?)?.containsKey('type') ?? false),
            orElse: () => const {},
          );
          if (objBranch.isNotEmpty) {
            return _normalizeBySchema(
              {'type': value},
              objBranch,
              propertyName: propertyName,
            );
          }
        }
        for (final branch in unions) {
          try {
            return _normalizeBySchema(
              value,
              branch,
              propertyName: propertyName,
            );
          } catch (_) {
            // try next branch
          }
        }
        // fallthrough to first branch
        return _normalizeBySchema(
          value,
          unions.first,
          propertyName: propertyName,
        );
      }

      final declaredTypes = _schemaTypes(schema);
      if (declaredTypes.contains('object')) {
        final props =
            (schema['properties'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};
        final req =
            (schema['required'] as List?)?.map((e) => e.toString()).toSet() ??
            const <String>{};
        final out = <String, dynamic>{};
        final input = (value is Map)
            ? value.cast<String, dynamic>()
            : const <String, dynamic>{};
        // copy passthrough unknowns
        input.forEach((k, v) {
          if (!props.containsKey(k)) out[k] = v;
        });
        for (final entry in props.entries) {
          final key = entry.key;
          final propSchema = (entry.value is Map)
              ? (entry.value as Map).cast<String, dynamic>()
              : const <String, dynamic>{};
          dynamic v = input.containsKey(key) ? input[key] : null;
          if (v == null) {
            if (propSchema.containsKey('default')) {
              v = propSchema['default'];
            } else if (req.contains(key)) {
              // Only synthesize enum / waitFor defaults for required fields; optional
              // omitted keys should stay absent (do not pick enum.first).
              final enumVals = _schemaEnum(propSchema);
              if (enumVals.isNotEmpty) {
                v = enumVals.first;
              } else if (key == 'waitFor' &&
                  _schemaTypes(
                    propSchema,
                  ).any((t) => t == 'number' || t == 'integer')) {
                v = 0; // pragmatic default often acceptable for waitFor
              }
            }
          }
          if (v != null) {
            out[key] = _normalizeBySchema(v, propSchema, propertyName: key);
          } else if (!req.contains(key)) {
            // omit optional nulls
          } else {
            // keep as null for required to let server validate if still missing
          }
        }
        return out;
      }

      if (declaredTypes.contains('array')) {
        final items =
            (schema['items'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};
        final list = (value is List) ? value : [value];
        final out = [];
        for (final item in list) {
          dynamic iv = item;
          // Heuristic only for sources array, not for other arrays like formats
          final itemTypes = _schemaTypes(items);
          if (propertyName == 'sources' &&
              item is String &&
              itemTypes.contains('object')) {
            final itemProps =
                (items['properties'] as Map?)?.cast<String, dynamic>() ??
                const <String, dynamic>{};
            if (itemProps.containsKey('type')) {
              iv = {'type': item};
            }
          }
          out.add(_normalizeBySchema(iv, items, propertyName: propertyName));
        }
        return out;
      }

      if (declaredTypes.contains('boolean')) {
        if (value is bool) return value;
        if (value is String) {
          final s = value.toLowerCase();
          if (s == 'true' || s == '1' || s == 'yes') return true;
          if (s == 'false' || s == '0' || s == 'no') return false;
        }
        return value;
      }

      if (declaredTypes.contains('integer')) {
        if (value is int) return value;
        if (value is num) return value.toInt();
        if (value is String) {
          final p = int.tryParse(value);
          if (p != null) return p;
        }
        return value;
      }

      if (declaredTypes.contains('number')) {
        if (value is num) return value;
        if (value is String) {
          final p = double.tryParse(value);
          if (p != null) return p;
        }
        return value;
      }

      if (declaredTypes.contains('string')) {
        if (value == null) return value;
        if (value is String) {
          final enums = _schemaEnum(schema);
          if (enums.isNotEmpty && !enums.contains(value)) {
            // keep original; server will validate
          }
          return value;
        }
        return value.toString();
      }

      // no declared type: return as-is
      return value;
    } catch (_) {
      return value;
    }
  }

  List<Map<String, dynamic>> _schemaUnions(Map<String, dynamic> schema) {
    final out = <Map<String, dynamic>>[];
    final anyOf = schema['anyOf'];
    final oneOf = schema['oneOf'];
    if (anyOf is List) {
      out.addAll(anyOf.whereType<Map>().map((e) => e.cast<String, dynamic>()));
    }
    if (oneOf is List) {
      out.addAll(oneOf.whereType<Map>().map((e) => e.cast<String, dynamic>()));
    }
    return out;
  }

  List<String> _schemaTypes(Map<String, dynamic> schema) {
    final t = schema['type'];
    if (t is String) return [t];
    if (t is List) return t.map((e) => e.toString()).toList();
    return const [];
  }

  List<dynamic> _schemaEnum(Map<String, dynamic> schema) {
    final e = schema['enum'];
    if (e is List) return e;
    return const [];
  }

  /// Returns whether discovery completed successfully and updated the cache.
  /// A successful discovery may return an empty tool list.
  Future<bool> refreshTools(String id) async {
    if (getById(id)?.followConversationWorkspace == true) {
      final scopes = _workspacePool.forServer(id).map((s) => s.scope).toList();
      try {
        await Future.wait(
          scopes.map((s) => discoverWorkspaceTools(s, refresh: true)),
        );
        return scopes.isNotEmpty;
      } catch (_) {
        return false;
      }
    }
    final state = _connections[id];
    if (state == null || _disposed) return Future<bool>.value(false);
    if (state.client == null) {
      return _connect(
        id,
      ).then((connected) => connected ? refreshTools(id) : false);
    }
    return _refreshConnectedTools(id, state);
  }

  Future<bool> _refreshConnectedTools(String id, _ServerConnection state) {
    state.refreshDirty = true;
    final active = state.refreshFuture;
    if (active != null) return active;

    final future = _drainToolRefresh(id, state);
    state.refreshFuture = future;
    return future.whenComplete(() {
      if (!identical(state.refreshFuture, future)) return;
      state.refreshFuture = null;
      if (state.refreshDirty && !_disposed && state.client != null) {
        unawaited(_refreshConnectedTools(id, state));
      }
    });
  }

  Future<bool> _drainToolRefresh(String id, _ServerConnection state) async {
    var sessionRecoveries = 0;
    while (state.refreshDirty && !_disposed) {
      state.refreshDirty = false;
      final failedClient = state.client;
      final outcome = await _refreshToolsOnce(id, state);
      if (outcome == _ToolRefreshOutcome.sessionExpired &&
          sessionRecoveries++ == 0 &&
          failedClient != null &&
          await _recoverExpiredSession(id, state, failedClient) != null) {
        state.refreshDirty = true;
        continue;
      }
      if (outcome == _ToolRefreshOutcome.oauthRecovered) {
        state.refreshDirty = true;
        continue;
      }
      if (outcome != _ToolRefreshOutcome.success) {
        if (state is _WorkspaceConnection &&
            identical(state.client, failedClient)) {
          state.tools = null;
          _notify();
        }
        return false;
      }
    }
    return !_disposed &&
        state.client?.isConnected == true &&
        state.status == McpStatus.connected;
  }

  Future<_ToolRefreshOutcome> _refreshToolsOnce(
    String id,
    _ServerConnection state,
  ) async {
    final client = state.client;
    if (client == null) return _ToolRefreshOutcome.failed;
    final generation = state.generation;

    if (client.serverCapabilities?.tools != true) {
      await _persistToolList(id, state, client, const <mcp.Tool>[]);
      if (_disposed ||
          state.generation != generation ||
          !identical(state.client, client)) {
        return _ToolRefreshOutcome.failed;
      }
      state.status = McpStatus.connected;
      state.error = null;
      _finishScopeUpgrade(state, 'tools/list');
      _notify();
      return _ToolRefreshOutcome.success;
    }

    for (var attempt = 0; attempt < 3; attempt++) {
      if (_disposed ||
          state.generation != generation ||
          !identical(state.client, client)) {
        return _ToolRefreshOutcome.failed;
      }

      try {
        final tools = await client.listTools();
        if (_disposed ||
            state.generation != generation ||
            !identical(state.client, client)) {
          return _ToolRefreshOutcome.failed;
        }
        await _persistToolList(id, state, client, tools);
        if (_disposed ||
            state.generation != generation ||
            !identical(state.client, client)) {
          return _ToolRefreshOutcome.failed;
        }
        state.status = McpStatus.connected;
        state.error = null;
        _finishScopeUpgrade(state, 'tools/list');
        _resetConnectionRetry(state);
        _notify();
        return _ToolRefreshOutcome.success;
      } catch (error) {
        if (_disposed ||
            state.generation != generation ||
            !identical(state.client, client)) {
          return _ToolRefreshOutcome.failed;
        }
        if (_isRejectedSession(error)) {
          return _ToolRefreshOutcome.sessionExpired;
        }
        Object effectiveError = error;
        _rememberOAuthChallenge(state, error);
        if (_isHttpUnauthorized(error)) {
          try {
            if (await _recoverOAuthClientAfterUnauthorized(id, state, client) !=
                null) {
              return _ToolRefreshOutcome.oauthRecovered;
            }
          } catch (refreshError) {
            effectiveError = refreshError;
          }
        }
        final server = getById(id);
        if (server != null &&
            await _requiresOAuthAuthorization(
              server,
              state,
              effectiveError,
              operation: 'tools/list',
            )) {
          if (identical(state.client, client)) state.client = null;
          client.dispose();
          state.status = McpStatus.needsAuthorization;
          state.error = effectiveError.toString();
          _notify();
          return _ToolRefreshOutcome.failed;
        }
        if (_isSafeTransient(effectiveError) && attempt < 2) {
          await Future<void>.delayed(
            Duration(milliseconds: attempt == 0 ? 250 : 1000),
          );
          continue;
        }
        if (effectiveError is McpOAuthException &&
            identical(state.client, client)) {
          state.client = null;
          client.dispose();
        }
        state.status = McpStatus.error;
        state.error = effectiveError.toString();
        _notify();
        return _ToolRefreshOutcome.failed;
      }
    }
    return _ToolRefreshOutcome.failed;
  }

  Future<void> _persistToolList(
    String id,
    _ServerConnection state,
    mcp.Client client,
    List<mcp.Tool> tools,
  ) async {
    await _serializeServerMutation(() async {
      if (!identical(state.client, client)) return;
      final index = _servers.indexWhere((server) => server.id == id);
      if (index < 0) return;
      final existing = {
        for (final tool in _servers[index].tools) tool.name: tool,
      };
      final merged = <McpToolConfig>[];
      for (final tool in tools) {
        final prior = existing[tool.name];
        final params = <McpParamSpec>[];
        final schema = tool.inputSchema;
        final properties =
            (schema['properties'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};
        final required =
            (schema['required'] as List?)?.map((e) => e.toString()).toSet() ??
            const <String>{};
        for (final entry in properties.entries) {
          final value = entry.value is Map
              ? (entry.value as Map).cast<String, dynamic>()
              : const <String, dynamic>{};
          final type = value['type'];
          params.add(
            McpParamSpec(
              name: entry.key,
              required: required.contains(entry.key),
              type: type is List
                  ? type.map((e) => e.toString()).join('|')
                  : type?.toString(),
              defaultValue: value['default'],
            ),
          );
        }
        merged.add(
          McpToolConfig(
            enabled: prior?.enabled ?? true,
            name: tool.name,
            description: tool.description,
            params: params,
            schema: schema,
            needsApproval: prior?.needsApproval ?? false,
          ),
        );
      }
      var savedTools = merged;
      if (state is _WorkspaceConnection) {
        state.tools = List.unmodifiable(merged);
        // Settings own the switches for each known name. Schemas belong to the instance.
        final added = [
          for (final tool in merged)
            if (!existing.containsKey(tool.name))
              McpToolConfig(name: tool.name, enabled: true),
        ];
        if (added.isEmpty) return;
        savedTools = [...existing.values, ...added];
      }
      final next = List<McpServerConfig>.of(_servers)
        ..[index] = _servers[index].copyWith(
          tools: savedTools,
          toolPreferencesOnly: state is _WorkspaceConnection,
        );
      await _persistServers(next);
      _servers = next;
    });
  }

  List<McpToolConfig> _workspaceTools(_WorkspaceConnection state) =>
      getById(
        state.scope.serverId,
      )?.withToolPreferences(state.tools ?? const []) ??
      const [];

  List<McpToolConfig> cachedWorkspaceTools(McpWorkspaceScope scope) {
    final state = _workspacePool.entries[scope];
    if (state == null || state.closing != null) return const [];
    return _workspaceTools(state);
  }

  Future<void> _prepareWorkspaceConnection(
    _WorkspaceConnection state, {
    bool refresh = false,
  }) async {
    final id = state.scope.serverId;
    final server = getById(id)!;
    if (state.client?.isConnected != true) {
      state.tools = null;
      final active = state.connectFuture;
      if (active == null &&
          (state.automaticConnectStopped ||
              (state.connectRetryAt?.isAfter(_now()) ?? false))) {
        throw StateError(state.error ?? 'Workspace MCP server is unavailable.');
      }
      if (!await (active ?? _beginConnect(id, server, state))) {
        throw StateError(state.error ?? 'Workspace MCP connection closed.');
      }
    }
    if (state.closing != null || state.client == null) {
      throw StateError('Workspace MCP connection closed.');
    }
    final active = state.refreshFuture;
    if (refresh || active != null || state.tools == null) {
      if (!await (active ?? _refreshConnectedTools(id, state))) {
        state.tools = null;
        throw StateError(state.error ?? 'Workspace MCP tool discovery failed.');
      }
    }
    if (state.closing != null || state.client == null || state.tools == null) {
      throw StateError('Workspace MCP connection closed.');
    }
  }

  Future<List<McpToolConfig>> discoverWorkspaceTools(
    McpWorkspaceScope scope, {
    bool refresh = false,
  }) => _workspacePool.use(scope, (state) async {
    await _prepareWorkspaceConnection(state, refresh: refresh);
    return _workspaceTools(state);
  });

  Future<mcp.CallToolResult?> callWorkspaceTool(
    McpWorkspaceScope scope,
    McpToolConfig published,
    Map<String, dynamic> args, {
    required bool Function() isAllowed,
  }) async {
    try {
      return await _workspacePool.use(scope, (state) async {
        if (!isAllowed()) return _toolError('Workspace MCP selection changed.');
        await _prepareWorkspaceConnection(state);
        final current = _workspaceTools(
          state,
        ).where((t) => t.name == published.name).firstOrNull;
        if (!isAllowed() ||
            state.closing != null ||
            current == null ||
            !current.enabled ||
            (current.needsApproval && !published.needsApproval) ||
            !const DeepCollectionEquality().equals(
              current.schema,
              published.schema,
            )) {
          return _toolError('Workspace MCP tool changed. Start a new request.');
        }
        final normalized = _normalizeArgsForTool(current, current.name, args);
        // A transport failure may follow successful execution. Never replay this call.
        try {
          return await state.client!.callTool(current.name, normalized);
        } on mcp.McpError catch (error) {
          if (error.code != null) return _toolError(error.toString());
          return _toolError('Workspace MCP tool result is unknown: $error');
        } catch (error) {
          return _toolError('Workspace MCP tool result is unknown: $error');
        }
      });
    } on StateError catch (error) {
      return _toolError(error.toString());
    }
  }

  Future<void> ensureConnected(String id) async {
    // Do not attempt to connect if the server is disabled
    final cfg = getById(id);
    if (cfg == null || !cfg.enabled) return;
    if (isConnected(id) && cfg.oauth?.shouldRefresh() != true) return;
    if (isConnected(id)) {
      final detached = _detachConnection(id);
      await _finishDisconnect(detached, terminateSession: false);
    }
    await _connect(id);
  }

  Future<mcp.CallToolResult?> callTool(
    String serverId,
    String toolName,
    Map<String, dynamic> args,
  ) async {
    if (getById(serverId)?.followConversationWorkspace == true) {
      return _toolError(
        'This MCP server requires a conversation workspace context.',
      );
    }
    await ensureConnected(serverId);
    final state = _connections[serverId];
    if (state == null) return null;
    final client = state.client;
    if (client == null) {
      return _toolError(
        state.manuallyDisconnected
            ? 'MCP server is disconnected. Reconnect it to use its tools.'
            : state.automaticConnectStopped
            ? 'MCP connection failed. Reconnect the server manually. ${state.error ?? ''}'
            : 'MCP connection is unavailable. Try again shortly. ${state.error ?? ''}',
      );
    }
    final scopeOperation = _scopeOperationForTool(toolName);
    final tool = getById(
      serverId,
    )?.tools.where((tool) => tool.name == toolName).firstOrNull;
    final normalized = _normalizeArgsForTool(tool, toolName, args);
    try {
      final result = await client.callTool(toolName, normalized);
      _finishScopeUpgrade(state, scopeOperation);
      return result;
    } catch (error) {
      if (error is mcp.McpError && error.code == -32602) {
        return _toolError(error.toString());
      }
      Object effectiveError = error;
      _rememberOAuthChallenge(state, error);
      if (_isHttpUnauthorized(error)) {
        try {
          final replacement = await _recoverOAuthClientAfterUnauthorized(
            serverId,
            state,
            client,
          );
          if (replacement != null &&
              (error as mcp.McpHttpError).canRetryRequest) {
            try {
              final result = await replacement.callTool(toolName, normalized);
              _finishScopeUpgrade(state, scopeOperation);
              return result;
            } catch (retryError) {
              effectiveError = retryError;
            }
          }
        } catch (refreshError) {
          effectiveError = refreshError;
        }
      }
      final server = getById(serverId);
      if (server != null &&
          await _requiresOAuthAuthorization(
            server,
            state,
            effectiveError,
            operation: scopeOperation,
          )) {
        final activeClient = state.client;
        state.client = null;
        activeClient?.dispose();
        state.status = McpStatus.needsAuthorization;
        state.error = effectiveError.toString();
        _notify();
        return _toolError('MCP OAuth authorization is required.');
      }
      if (effectiveError is McpOAuthException && effectiveError.isTransient) {
        final activeClient = state.client;
        state.client = null;
        activeClient?.dispose();
        state.status = McpStatus.error;
        state.error = effectiveError.toString();
        _notify();
        return _toolError(
          'MCP OAuth token refresh failed temporarily. Please retry.',
        );
      }
      if (effectiveError is mcp.McpHttpError &&
          effectiveError.statusCode == 429) {
        return _toolError('MCP server rate limited this request.');
      }
      if (_isRejectedSession(effectiveError)) {
        final replacement = await _recoverExpiredSession(
          serverId,
          state,
          client,
        );
        if (replacement != null) {
          try {
            final result = await replacement.callTool(toolName, normalized);
            _finishScopeUpgrade(state, scopeOperation);
            return result;
          } catch (retryError) {
            if (retryError is mcp.McpHttpError &&
                retryError.statusCode == 429) {
              return _toolError('MCP server rate limited this request.');
            }
            if (retryError is mcp.McpError && retryError.code != null) {
              return _toolError(retryError.toString());
            }
            return _toolError(
              'The MCP tool request may have been executed, but its result is '
              'unknown. It was not retried. $retryError',
            );
          }
        }
      }
      if (effectiveError is mcp.McpHttpError &&
          effectiveError.statusCode == 403) {
        return _toolError('MCP permission denied: $effectiveError');
      }
      if (effectiveError is mcp.McpError && effectiveError.code != null) {
        return _toolError(effectiveError.toString());
      }
      return _toolError(
        'The MCP tool request may have been executed, but its result is '
        'unknown. It was not retried. $effectiveError',
      );
    }
  }

  Future<mcp.Client?> _recoverExpiredSession(
    String id,
    _ServerConnection state,
    mcp.Client failedClient,
  ) async {
    if (_disposed || getById(id)?.enabled != true) return null;
    if (!identical(state.client, failedClient)) {
      final active = state.connectFuture;
      if (active != null) {
        try {
          await active;
        } catch (_) {}
      }
      final current = state.client;
      return current?.isConnected == true ? current : null;
    }

    final previousConnect = state.connectFuture;
    state.generation++;
    state.client = null;
    state.status = McpStatus.connecting;
    state.error = null;
    _resetConnectionRetry(state);

    final server = getById(id);
    if (server == null || !server.enabled || _disposed) {
      failedClient.dispose();
      return null;
    }
    try {
      final connected = await _beginConnect(
        id,
        server,
        state,
        waitFor: previousConnect,
      );
      await failedClient.waitForPendingRequests();
      return connected ? state.client : null;
    } finally {
      failedClient.dispose();
    }
  }

  void _resetConnectionRetry(_ServerConnection state) {
    state.connectionFailures = 0;
    state.connectRetryAt = null;
    state.automaticConnectStopped = false;
    state.manuallyDisconnected = false;
  }

  // Retry on the next use, never from a background timer. A manual reconnect
  // or configuration change starts a fresh series of attempts.
  void _recordConnectionFailure(_ServerConnection state, Object error) {
    state.connectionFailures++;
    state.automaticConnectStopped =
        state.connectionFailures >= 5 ||
        (error is mcp.McpHttpError &&
            error.statusCode >= 400 &&
            error.statusCode < 500 &&
            error.statusCode != 408 &&
            error.statusCode != 429);
    state.connectRetryAt = state.automaticConnectStopped
        ? null
        : _now().add(
            Duration(seconds: 10 * (1 << (state.connectionFailures - 1))),
          );
  }

  bool _isRapidBackgroundSessionExpiry(_ServerConnection state) {
    final last = state.lastBackgroundSessionRecoveryAt;
    return last != null &&
        DateTime.now().difference(last) < _backgroundSessionRecoveryWindow;
  }

  void _stopBackgroundSessionRecovery(
    _ServerConnection state,
    mcp.Client client,
    Object error,
  ) {
    if (_disposed || !identical(state.client, client)) return;
    state.generation++;
    state.client = null;
    state.status = McpStatus.error;
    state.automaticConnectStopped = true;
    state.error =
        'MCP session stream failed again immediately after reconnect '
        '($error). Reconnect manually.';
    _notify();
    client.dispose();
  }

  bool _isRejectedSession(Object error) =>
      error is mcp.McpHttpError &&
      error.statusCode == 404 &&
      error.sessionIdPresent &&
      error.canRetryRequest;

  bool _isSafeTransient(Object error) {
    if (error is mcp.McpHttpError) {
      return error.statusCode == 408 ||
          error.statusCode == 429 ||
          error.statusCode >= 500;
    }
    if (error is! mcp.McpError || error.code != null) return false;
    final message = error.message.toLowerCase();
    return message.contains('timed out') ||
        message.contains('transport') ||
        message.contains('socket') ||
        message.contains('connection') ||
        message.contains('handshake');
  }

  mcp.CallToolResult _toolError(String message) =>
      mcp.CallToolResult([mcp.TextContent(text: message)], isError: true);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  List<McpToolConfig> getEnabledToolsForServers(Set<String> serverIds) {
    final tools = <McpToolConfig>[];
    for (final s in servers.where((s) => serverIds.contains(s.id))) {
      if (!s.enabled) continue;
      tools.addAll(s.declaredTools.where((t) => t.enabled));
    }
    return tools;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    workspaceRuntime?.removeListener(_onEnvironmentChanged);
    environment?.removeListener(_onEnvironmentChanged);
    workspaces?.removeListener(_onWorkspacesChanged);
    for (final entry in _workspacePool.entries.values.toList()) {
      unawaited(_workspacePool.close(entry));
    }
    for (final state in _connections.values) {
      state.generation++;
      state.initializingTransport?.close();
      state.initializingTransport = null;
      state.client?.dispose();
      state.client = null;
      final session = state.authorizationSession;
      if (session != null) unawaited(session.cancel().catchError((_) {}));
    }
    _connections.clear();
    if (_ownsOAuthService) _oauthService.dispose();
    super.dispose();
  }

  Future<List<Mount>> _stdioWorkspaceMounts(
    String? workspaceId,
    _ServerConnection state,
  ) async {
    if (workspaceId == null) return const [];
    final provider = workspaces!;
    await provider.loaded;
    final workspace = provider.byId(workspaceId);
    state.workspace = workspace;
    if (workspace == null) {
      throw StateError(
        'Bound workspace not found. Select another workspace or unbind it '
        'in the MCP server settings.',
      );
    }
    final root = await provider.hostRootFor(workspace);
    if (!await Directory(root).exists()) {
      throw StateError('Bound workspace folder is unavailable: $root');
    }
    return [Mount(host: root, guest: '/workspace')];
  }

  bool _isDesktopPlatform() {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }
}
