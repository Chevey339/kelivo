import 'model_brand.dart';

// A known family without artwork uses initials. Only an unknown family
// (no match) should fall through to a publisher or gateway icon.
typedef _ModelIcon = ({String? asset});

/// Centralized brand icon resolver.
/// Returns an asset path like `assets/icons/openai.svg` for a given name/model.
class BrandAssets {
  BrandAssets._();

  /// Resolve an icon asset path for a provider/model name.
  /// Returns null if no known mapping matches.
  static String? assetForName(String name) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return null;
    // Recompute if previously cached as null so newly added mappings take effect without restart.
    if (_cache.containsKey(key) && _cache[key] != null) return _cache[key];
    final icon = _modelIcon(key);
    if (icon != null) return icon.asset;
    String? result = ModelBrand.match(key)?.asset;
    if (result == null) {
      for (final e in _mapping) {
        if (e.key.hasMatch(key)) {
          result = 'assets/icons/${e.value}';
          break;
        }
      }
    }
    _cache[key] = result;
    return result;
  }

  /// Match model families independently from platform and search-service names.
  /// A gateway's namespace must not take precedence over a model's display name.
  static String? assetForModel(String upstreamId, {String? displayName}) =>
      _modelIcon(upstreamId, displayName)?.asset;

  static _ModelIcon? _modelIcon(String upstreamId, [String? displayName]) {
    final family =
        _familyIcon(upstreamId) ??
        (displayName == null ? null : _familyIcon(displayName));
    if (family != null) return family;
    final slash = upstreamId.indexOf('/');
    if (slash < 1) return null;
    final publisher = upstreamId.substring(0, slash).trim().toLowerCase();
    // Infer a publisher only from an exact organization name. An arbitrary
    // gateway prefix (or a search service with a similar name) is not a model.
    if (ModelBrand.isGroupName(publisher)) return _familyIcon(publisher);
    final file = _publisherIcons[publisher];
    return file == null ? null : (asset: 'assets/icons/$file');
  }

  static _ModelIcon? _familyIcon(String name) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return null;
    // Catalog searches can expose thousands of ephemeral model names.
    if (_modelCache.length >= 512 && !_modelCache.containsKey(key)) {
      _modelCache.remove(_modelCache.keys.first);
    }
    return _modelCache.putIfAbsent(key, () {
      final parts = key.split('/');
      // e.g. fal-ai/nano-banana/edit: "edit" is not a brand, but the
      // preceding model family is. Only the first segment is the host.
      for (var i = parts.length - 1; i >= (parts.length > 1 ? 1 : 0); i--) {
        final part = parts[i];
        final brand = ModelBrand.match(part);
        if (brand != null) return (asset: brand.asset);
        for (final entry in _mediaModelAssets.entries) {
          if (entry.key.hasMatch(part)) {
            return (asset: 'assets/icons/${entry.value}');
          }
        }
      }
      return null;
    });
  }

  static const _publisherIcons = {
    'openai': 'openai.svg',
    'anthropic': 'anthropic.svg',
    'google': 'google-color.svg',
    'google-deepmind': 'google-color.svg',
    'meta': 'meta-color.svg',
    'meta-llama': 'meta-color.svg',
    'deepseek-ai': 'deepseek-color.svg',
    'mistralai': 'mistral-color.svg',
    'x-ai': 'xai.svg',
    'moonshotai': 'kimi-color.svg',
    'z-ai': 'zhipu-color.svg',
    'liquid': 'liquid.svg',
    'antdigital': 'antgroup-color.svg',
    'particle-ai': 'particle.svg',
  };

  static final _mediaModelAssets = {
    RegExp(r'(?:^|[ ._-])flux(?=$|[ ._-]|[0-9])'): 'flux.svg',
    RegExp(r'(?:^|[ ._-])dall[-· .]?e(?=$|[ ._-]|[0-9])'): 'openai.svg',
    RegExp(r'(?:^|[ ._-])(?:imagen|veo)(?=$|[ ._-]|[0-9])'): 'google-color.svg',
    RegExp(r'(?:^|[ ._-])happyhorse(?=$|[ ._-]|[0-9])'):
        'alibabacloud-color.svg',
    RegExp(r'(?:^|[ ._-])wanx?(?=$|[ ._-]|[0-9])'): 'alibabacloud-color.svg',
    RegExp(r'(?:^|[ ._-])nano[ -]banana(?=$|[ ._-]|[0-9])'): 'gemini-color.svg',
  };

  /// Clear the in-memory caches after changing mappings at runtime.
  static void clearCache() {
    _cache.clear();
    _modelCache.clear();
  }

  static final Map<String, String?> _cache = {};
  static final Map<String, _ModelIcon?> _modelCache = {};

  // Keep order-specific matching using a list of entries.
  static final List<MapEntry<RegExp, String>> _mapping =
      <MapEntry<RegExp, String>>[
        MapEntry(RegExp(r'openai'), 'openai.svg'),
        MapEntry(
          RegExp(r'^azure(?: (?:tts|speech(?: services?)?))?$'),
          'azure-speech.svg',
        ),
        MapEntry(RegExp(r'google'), 'google-color.svg'),
        MapEntry(RegExp(r'anthropic'), 'anthropic.svg'),
        MapEntry(RegExp(r'firecrawl'), 'firecrawl-color.svg'),
        MapEntry(RegExp(r'tinyfish'), 'tinyfish-color.svg'),
        MapEntry(RegExp(r'fish.?audio|fishaudio'), 'fish-audio.svg'),
        MapEntry(RegExp(r'opencode'), 'opencode.svg'),
        MapEntry(RegExp(r'openrouter'), 'openrouter.svg'),
        MapEntry(RegExp(r'vercel'), 'vercel.svg'),
        MapEntry(RegExp(r'^xindu$'), 'xindu.svg'),
        MapEntry(RegExp(r'metaso|秘塔'), 'metaso-color.svg'),
        MapEntry(RegExp(r'meta'), 'meta-color.svg'),
        MapEntry(RegExp(r'tencent'), 'hunyuan-color.svg'),
        MapEntry(RegExp(r'aliyun|阿里云|百炼'), 'alibabacloud-color.svg'),
        MapEntry(RegExp(r'bytedance|火山'), 'bytedance-color.svg'),
        MapEntry(RegExp(r'^fal$|queue\.fal\.run'), 'fal-color.svg'),
        MapEntry(RegExp(r'silicon|硅基'), 'siliconflow-color.svg'),
        MapEntry(RegExp(r'aihubmix'), 'aihubmix-color.svg'),
        MapEntry(RegExp(r'ollama'), 'ollama.svg'),
        MapEntry(RegExp(r'github'), 'github.svg'),
        MapEntry(RegExp(r'cloudflare'), 'cloudflare-color.svg'),
        MapEntry(RegExp(r'xai'), 'xai.svg'),
        MapEntry(RegExp(r'juhenext'), 'juhenext.png'),
        MapEntry(RegExp(r'302'), '302ai-color.svg'),
        MapEntry(RegExp(r'kelivo'), 'kelivo.png'),
        MapEntry(RegExp(r'marucode|muteki'), 'marucode.png'),
        MapEntry(RegExp(r'sta1n'), 'sta1n.png'),
        MapEntry(RegExp(r'10dian'), '10dian.png'),
        MapEntry(RegExp(r'^sean ai$'), 'sean-ai.png'),
        MapEntry(RegExp(r'^layso ai$'), 'layso-ai.png'),
        MapEntry(RegExp(r'^x6\.ai$'), 'x6-ai.png'),
        MapEntry(RegExp(r'^mumu api$'), 'mumu-api.png'),
        MapEntry(RegExp(r'^芯云$'), 'xinyun.png'),
        MapEntry(RegExp(r'iflow|心流'), 'iflow-color.svg'),
        MapEntry(RegExp(r'bing|必应'), 'bing-color.svg'),
        MapEntry(RegExp(r'tavily'), 'tavily-color.svg'),
        MapEntry(RegExp(r'anysearch'), 'anysearch.svg'),
        MapEntry(RegExp(r'kagi'), 'kagi-color.svg'),
        MapEntry(RegExp(r'parallel'), 'parallel.svg'),
        MapEntry(RegExp(r'^you(?:\.com)?(?:\s+search)?$'), 'you.svg'),
        MapEntry(RegExp(r'exa'), 'exa-color.svg'),
        MapEntry(RegExp(r'linkup'), 'linkup.svg'),
        MapEntry(RegExp(r'brave'), 'brave-color.svg'),
        MapEntry(RegExp(r'jina'), 'jina-color.svg'),
        MapEntry(RegExp(r'searxng'), 'searxng-color.svg'),
        MapEntry(RegExp(r'^4get$'), '4get-color.svg'),
        MapEntry(RegExp(r'serper'), 'serper.svg'),
        MapEntry(RegExp(r'querit'), 'querit-color.svg'),
        MapEntry(RegExp(r'bocha|博查'), 'bocha-color.svg'),
        MapEntry(RegExp(r'duckduckgo'), 'duckduckgo-color.svg'),
      ];

  static const List<BrandIconOption> selectableIcons = <BrandIconOption>[
    BrandIconOption(
      id: 'openai',
      label: 'OpenAI',
      asset: 'assets/icons/openai.svg',
    ),
    BrandIconOption(
      id: 'gemini',
      label: 'Gemini',
      asset: 'assets/icons/gemini-color.svg',
    ),
    BrandIconOption(
      id: 'google',
      label: 'Google',
      asset: 'assets/icons/google-color.svg',
    ),
    BrandIconOption(
      id: 'claude',
      label: 'Claude',
      asset: 'assets/icons/claude-color.svg',
    ),
    BrandIconOption(
      id: 'anthropic',
      label: 'Anthropic',
      asset: 'assets/icons/anthropic.svg',
    ),
    BrandIconOption(
      id: 'deepseek',
      label: 'DeepSeek',
      asset: 'assets/icons/deepseek-color.svg',
    ),
    BrandIconOption(id: 'grok', label: 'Grok', asset: 'assets/icons/grok.svg'),
    BrandIconOption(
      id: 'qwen',
      label: 'Qwen',
      asset: 'assets/icons/qwen-color.svg',
    ),
    BrandIconOption(
      id: 'doubao',
      label: 'Doubao',
      asset: 'assets/icons/doubao-color.svg',
    ),
    BrandIconOption(
      id: 'openrouter',
      label: 'OpenRouter',
      asset: 'assets/icons/openrouter.svg',
    ),
    BrandIconOption(
      id: 'xindu',
      label: 'Xindu',
      asset: 'assets/icons/xindu.svg',
    ),
    BrandIconOption(
      id: 'vercel',
      label: 'Vercel AI Gateway',
      asset: 'assets/icons/vercel.svg',
    ),
    BrandIconOption(
      id: 'zhipu',
      label: 'Zhipu',
      asset: 'assets/icons/zhipu-color.svg',
    ),
    BrandIconOption(
      id: 'mistral',
      label: 'Mistral',
      asset: 'assets/icons/mistral-color.svg',
    ),
    BrandIconOption(
      id: 'metaso',
      label: 'Metaso',
      asset: 'assets/icons/metaso-color.svg',
    ),
    BrandIconOption(
      id: 'meta',
      label: 'Meta',
      asset: 'assets/icons/meta-color.svg',
    ),
    BrandIconOption(
      id: 'hunyuan',
      label: 'Hunyuan',
      asset: 'assets/icons/hunyuan-color.svg',
    ),
    BrandIconOption(
      id: 'gemma',
      label: 'Gemma',
      asset: 'assets/icons/gemma-color.svg',
    ),
    BrandIconOption(
      id: 'perplexity',
      label: 'Perplexity',
      asset: 'assets/icons/perplexity-color.svg',
    ),
    BrandIconOption(
      id: 'alibabacloud',
      label: 'Alibaba Cloud',
      asset: 'assets/icons/alibabacloud-color.svg',
    ),
    BrandIconOption(
      id: 'bytedance',
      label: 'ByteDance',
      asset: 'assets/icons/bytedance-color.svg',
    ),
    BrandIconOption(
      id: 'fal',
      label: 'fal',
      asset: 'assets/icons/fal-color.svg',
    ),
    BrandIconOption(
      id: 'opencode',
      label: 'OpenCode',
      asset: 'assets/icons/opencode.svg',
    ),
    BrandIconOption(
      id: 'siliconflow',
      label: 'SiliconFlow',
      asset: 'assets/icons/siliconflow-color.svg',
    ),
    BrandIconOption(
      id: 'sensenova',
      label: 'SenseNova',
      asset: 'assets/icons/sensenova-color.svg',
    ),
    BrandIconOption(
      id: 'aihubmix',
      label: 'AiHubMix',
      asset: 'assets/icons/aihubmix-color.svg',
    ),
    BrandIconOption(
      id: 'ollama',
      label: 'Ollama',
      asset: 'assets/icons/ollama.svg',
    ),
    BrandIconOption(
      id: 'github',
      label: 'GitHub',
      asset: 'assets/icons/github.svg',
    ),
    BrandIconOption(
      id: 'cloudflare',
      label: 'Cloudflare',
      asset: 'assets/icons/cloudflare-color.svg',
    ),
    BrandIconOption(
      id: 'minimax',
      label: 'MiniMax',
      asset: 'assets/icons/minimax-color.svg',
    ),
    BrandIconOption(
      id: 'kling',
      label: 'Kling',
      asset: 'assets/icons/kling-color.svg',
    ),
    BrandIconOption(id: 'flux', label: 'FLUX', asset: 'assets/icons/flux.svg'),
    BrandIconOption(id: 'krea', label: 'Krea', asset: 'assets/icons/krea.svg'),
    BrandIconOption(id: 'xai', label: 'xAI', asset: 'assets/icons/xai.svg'),
    BrandIconOption(
      id: 'juhenext',
      label: 'JuheNext',
      asset: 'assets/icons/juhenext.png',
    ),
    BrandIconOption(
      id: 'kimi',
      label: 'Kimi',
      asset: 'assets/icons/kimi-color.svg',
    ),
    BrandIconOption(
      id: '302ai',
      label: '302.AI',
      asset: 'assets/icons/302ai-color.svg',
    ),
    BrandIconOption(
      id: 'stepfun',
      label: 'StepFun',
      asset: 'assets/icons/stepfun.svg',
    ),
    BrandIconOption(
      id: 'firecrawl',
      label: 'Firecrawl',
      asset: 'assets/icons/firecrawl-color.svg',
    ),
    BrandIconOption(
      id: 'tinyfish',
      label: 'TinyFish',
      asset: 'assets/icons/tinyfish-color.svg',
    ),
    BrandIconOption(
      id: 'internlm',
      label: 'InternLM',
      asset: 'assets/icons/internlm-color.svg',
    ),
    BrandIconOption(
      id: 'cohere',
      label: 'Cohere',
      asset: 'assets/icons/cohere-color.svg',
    ),
    BrandIconOption(
      id: 'kelivo',
      label: 'Kelivo',
      asset: 'assets/icons/kelivo.png',
    ),
    BrandIconOption(
      id: 'marucode',
      label: 'MaruCode',
      asset: 'assets/icons/marucode.png',
    ),
    BrandIconOption(
      id: 'sta1n',
      label: 'STA1N API',
      asset: 'assets/icons/sta1n.png',
    ),
    BrandIconOption(
      id: '10dian',
      label: '10dian-API',
      asset: 'assets/icons/10dian.png',
    ),
    BrandIconOption(
      id: 'sean-ai',
      label: 'Sean AI',
      asset: 'assets/icons/sean-ai.png',
    ),
    BrandIconOption(
      id: 'layso-ai',
      label: 'LAYSO AI',
      asset: 'assets/icons/layso-ai.png',
    ),
    BrandIconOption(
      id: 'x6-ai',
      label: 'x6.ai',
      asset: 'assets/icons/x6-ai.png',
    ),
    BrandIconOption(
      id: 'mumu-api',
      label: 'Mumu API',
      asset: 'assets/icons/mumu-api.png',
    ),
    BrandIconOption(
      id: 'xinyun',
      label: '芯云',
      asset: 'assets/icons/xinyun.png',
    ),
    BrandIconOption(
      id: 'longcat',
      label: 'LongCat',
      asset: 'assets/icons/longcat.png',
    ),
    BrandIconOption(
      id: 'iflow',
      label: 'iFlow',
      asset: 'assets/icons/iflow-color.svg',
    ),
    BrandIconOption(
      id: 'sora',
      label: 'Sora',
      asset: 'assets/icons/sora-color.svg',
    ),
    BrandIconOption(
      id: 'bing',
      label: 'Bing',
      asset: 'assets/icons/bing-color.svg',
    ),
    BrandIconOption(
      id: 'tavily',
      label: 'Tavily',
      asset: 'assets/icons/tavily-color.svg',
    ),
    BrandIconOption(
      id: 'anysearch',
      label: 'AnySearch',
      asset: 'assets/icons/anysearch.svg',
    ),
    BrandIconOption(
      id: 'kagi',
      label: 'Kagi',
      asset: 'assets/icons/kagi-color.svg',
    ),
    BrandIconOption(
      id: 'parallel',
      label: 'Parallel',
      asset: 'assets/icons/parallel.svg',
    ),
    BrandIconOption(id: 'you', label: 'You.com', asset: 'assets/icons/you.svg'),
    BrandIconOption(
      id: 'exa',
      label: 'Exa',
      asset: 'assets/icons/exa-color.svg',
    ),
    BrandIconOption(
      id: 'linkup',
      label: 'Linkup',
      asset: 'assets/icons/linkup.svg',
    ),
    BrandIconOption(
      id: 'brave',
      label: 'Brave',
      asset: 'assets/icons/brave-color.svg',
    ),
    BrandIconOption(
      id: 'jina',
      label: 'Jina',
      asset: 'assets/icons/jina-color.svg',
    ),
    BrandIconOption(
      id: 'searxng',
      label: 'SearXNG',
      asset: 'assets/icons/searxng-color.svg',
    ),
    BrandIconOption(
      id: '4get',
      label: '4get',
      asset: 'assets/icons/4get-color.svg',
    ),
    BrandIconOption(
      id: 'serper',
      label: 'Serper',
      asset: 'assets/icons/serper.svg',
    ),
    BrandIconOption(
      id: 'querit',
      label: 'Querit',
      asset: 'assets/icons/querit-color.svg',
    ),
    BrandIconOption(
      id: 'bocha',
      label: 'Bocha',
      asset: 'assets/icons/bocha-color.svg',
    ),
    BrandIconOption(
      id: 'kat',
      label: 'KAT',
      asset: 'assets/icons/katkwaipilot-color.svg',
    ),
    BrandIconOption(
      id: 'duckduckgo',
      label: 'DuckDuckGo',
      asset: 'assets/icons/duckduckgo-color.svg',
    ),
    BrandIconOption(id: 'ling', label: 'Ling', asset: 'assets/icons/ling.png'),
    BrandIconOption(id: 'mimo', label: 'MiMo', asset: 'assets/icons/mimo.svg'),
    BrandIconOption(
      id: 'codex',
      label: 'Codex',
      asset: 'assets/icons/codex.svg',
    ),
    BrandIconOption(
      id: 'devin',
      label: 'Devin',
      asset: 'assets/icons/devin-color.svg',
    ),
    BrandIconOption(
      id: 'pangu',
      label: 'Pangu',
      asset: 'assets/icons/huawei-color.svg',
    ),
    BrandIconOption(
      id: 'nvidia',
      label: 'NVIDIA',
      asset: 'assets/icons/nvidia-color.svg',
    ),
    BrandIconOption(
      id: 'liquid',
      label: 'LiquidAI',
      asset: 'assets/icons/liquid.svg',
    ),
    BrandIconOption(
      id: 'recursive',
      label: 'Recursive',
      asset: 'assets/icons/recursive.svg',
    ),
    BrandIconOption(
      id: 'antdigital',
      label: 'Ant Digital',
      asset: 'assets/icons/antgroup-color.svg',
    ),
    BrandIconOption(
      id: 'particle-ai',
      label: 'Particle AI',
      asset: 'assets/icons/particle.svg',
    ),
    BrandIconOption(
      id: 'respan',
      label: 'Respan',
      asset: 'assets/icons/respan.svg',
    ),
  ];

  static String? selectableAssetOrNull(String asset) {
    if (asset.isEmpty) return null;
    final normalized = asset.trim();
    for (final opt in selectableIcons) {
      if (opt.asset == normalized) return normalized;
    }
    return null;
  }

  static bool assetNeedsDarkInvert(String asset) {
    final fileName = asset.trim().toLowerCase().split('/').last;
    return _darkAdaptiveAssets.contains(fileName);
  }

  static const Set<String> _darkAdaptiveAssets = <String>{
    'openai.svg',
    'opencode.svg',
    'krea.svg',
    'flux.svg',
    'anthropic.svg',
    'grok.svg',
    'xai.svg',
    'kimi-color.svg',
    'openrouter.svg',
    'layso-ai.png',
    'vercel.svg',
    'xindu.svg',
    'ollama.svg',
    'github.svg',
    'linkup.svg',
    'mimo.svg',
    'codex.svg',
    'firecrawl.svg',
    'stepfun.svg',
    'fish-audio.svg',
    'anysearch.svg',
    'parallel.svg',
    'liquid.svg',
    'recursive.svg',
    'particle.svg',
  };

  // Build the LobeHub static SVG CDN URL from an icon name (e.g. 'openai').
  static List<String> lobehubIconUrls(String name, {bool monochrome = false}) {
    var n = name.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(n)) return const [];
    if (monochrome) {
      if (n.endsWith('-color')) n = n.substring(0, n.length - 6);
      return [lobehubIconUrl(n)];
    }
    return [
      if (!n.endsWith('-color') && !n.endsWith('-text'))
        lobehubIconUrl('$n-color'),
      lobehubIconUrl(n),
    ];
  }

  static String lobehubIconUrl(String name) {
    final n = name.trim().toLowerCase();
    return 'https://unpkg.com/@lobehub/icons-static-svg@latest/icons/$n.svg';
  }
}

class BrandIconOption {
  const BrandIconOption({
    required this.id,
    required this.label,
    required this.asset,
  });
  final String id;
  final String label;
  final String asset; // e.g. 'assets/icons/openai.svg'
}
