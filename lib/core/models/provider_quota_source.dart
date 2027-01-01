enum BalanceMode {
  automatic,
  custom,
  sub2api,
  newApi,
  openAiBilling;

  bool get relay => this == sub2api || this == newApi || this == openAiBilling;
}

/// Compare the origin shown in the confirmation with the actual HTTP target.
/// HttpClient treats port zero as the default port, unlike Uri.origin.
String? balanceOrigin(Uri? uri) {
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  try {
    final port = uri.port;
    return port > 0 && port <= 65535 ? uri.origin : null;
  } on FormatException {
    // Uri.tryParse can defer parsing an overlong port until the first read.
    return null;
  }
}

enum QuotaVendor {
  openCode(
    'OpenCode Go',
    '/inference/go/v1/usage',
    'https://opencode.ai/console',
    subscription: true,
  ),
  deepSeek('DeepSeek', '/user/balance', 'https://platform.deepseek.com/usage'),
  moonshot(
    'Moonshot',
    '/v1/users/me/balance',
    'https://platform.moonshot.cn/console/account',
  ),
  openRouter(
    'OpenRouter',
    '/api/v1/credits',
    'https://openrouter.ai/settings/credits',
  ),
  siliconFlow(
    'SiliconFlow',
    '/v1/user/info',
    'https://cloud.siliconflow.cn/account/balance',
  ),
  kimi(
    'Kimi Code',
    '/coding/v1/usages',
    'https://www.kimi.com/code/console',
    subscription: true,
  ),
  zhipu(
    'GLM Coding Plan',
    '/api/monitor/usage/quota/limit',
    'https://bigmodel.cn/usercenter/glm-coding/usage',
    subscription: true,
  ),
  miniMax(
    'MiniMax',
    '/v1/token_plan/remains',
    'https://platform.minimaxi.com/console/usage',
    subscription: true,
  );

  const QuotaVendor(
    this.title,
    this.path,
    this.dashboard, {
    this.subscription = false,
  });
  final String title;
  final String path;
  final String dashboard;
  final bool subscription;

  static QuotaVendor? match(String baseUrl) {
    final uri = Uri.tryParse(baseUrl.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return switch ((uri.host, path)) {
      (
        'opencode.ai',
        '/inference/go' || '/inference/go/v1' || '/zen/go' || '/zen/go/v1',
      ) =>
        openCode,
      (
        'api.deepseek.com',
        '' || '/v1' || '/anthropic' || '/anthropic/v1' || '/beta',
      ) =>
        deepSeek,
      ('api.moonshot.cn' || 'api.moonshot.ai', '' || '/v1' || '/anthropic') =>
        moonshot,
      ('openrouter.ai', '/api/v1' || '/api' || '') => openRouter,
      ('api.siliconflow.cn' || 'api.siliconflow.com', '' || '/v1') =>
        siliconFlow,
      ('api.kimi.com' || 'api.kimi.ai', '/coding' || '/coding/v1') => kimi,
      (
        'open.bigmodel.cn' || 'api.z.ai',
        '/api/coding/paas/v4' || '/api/coding/paas/v4/v1',
      ) =>
        zhipu,
      (
        'api.minimaxi.com' || 'api.minimax.io' || 'api.minimax.cn',
        '' || '/v1' || '/anthropic' || '/anthropic/v1',
      ) =>
        miniMax,
      _ => null,
    };
  }

  Uri endpoint(Uri base) {
    // MiniMax has separate domestic and international account hosts.
    final host = this == miniMax
        ? (base.host == 'api.minimax.io'
              ? 'www.minimax.io'
              : 'www.minimaxi.com')
        : base.host;
    return Uri.https(host, path);
  }

  String dashboardFor(String host) => switch (host) {
    'api.moonshot.ai' => 'https://platform.moonshot.ai/console/account',
    'api.siliconflow.com' => 'https://cloud.siliconflow.com/account/balance',
    'api.z.ai' => 'https://z.ai/manage-apikey/subscription',
    'api.minimax.io' => 'https://platform.minimax.io/console/usage',
    _ => dashboard,
  };
}
