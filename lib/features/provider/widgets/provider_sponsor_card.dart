import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';

class ProviderSponsorCard extends StatelessWidget {
  const ProviderSponsorCard({
    super.key,
    required this.providerKey,
    this.inline = false,
  });

  final String providerKey;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final info = switch (providerKey.toLowerCase()) {
      'sta1n api' => (
        description: '专注角色扮演（RP）与角色聊天的 API 服务。感谢 STA1N API 对 Kelivo 的赞助与支持！',
        website: 'https://sta1n.ai/',
        purchaseUrl: null,
      ),
      '10dian-api' => (
        description:
            '10dian-API 为广大开发者和玩家提供安全·快速·稳定的 API 服务，资费透明·价格低廉·体验至上，承诺 100% 不掺水。用一把钥匙，召唤全世界的 AI～',
        website: 'https://api.10dianai.com',
        purchaseUrl: null,
      ),
      'sean ai' => (
        description: l10n.providerSponsorSeanAiDescription,
        website: 'https://go.toter.me/?from=kelivo',
        purchaseUrl: 'https://go.toter.me/buy?from=kelivo',
      ),
      'x6.ai' => (
        description: l10n.providerSponsorX6AiDescription,
        website: 'https://console.x6.ai/register?code=gEu7fmAi',
        purchaseUrl: null,
      ),
      'mumu api' => (
        description: l10n.providerSponsorMumuApiDescription,
        website: 'https://api.mutoken.top',
        purchaseUrl: null,
      ),
      '芯云' => (
        description: l10n.providerSponsorXinyunDescription,
        website: 'https://xinyuntoken.com/',
        purchaseUrl: null,
      ),
      '砂糖酒馆' => (
        description:
            '主营角色聊天，按次收费，价格透明。提供 Gemini、Claude、DeepSeek、GLM 等主流文本模型，以及 NAI 生图、TTS 和视频模型。注重隐私，无数据倒卖，无模型掺水，充值额度 1:1。',
        website: 'https://ai.ota1245.top/',
        purchaseUrl: 'https://www.16688.com.cn/shop/S929990',
      ),
      'tensdaq' when inline => (
        description: '革命性竞价 AI MaaS 平台，价格由市场供需决定，告别高成本固定定价。',
        website: 'https://dashboard.x-aio.com',
        purchaseUrl: null,
      ),
      'siliconflow' when inline => (
        description: '',
        website: 'https://siliconflow.cn',
        purchaseUrl: null,
      ),
      '随想ai中转站' when inline => (
        description:
            '可靠高效的 API 中继服务，提供 Claude、Codex、Gemini 等中继服务。注重隐私·无数据倒卖·无模型掺水，充值额度 1:1，按量付费。多线路冗余、跨区域容灾、自动故障切换，长链路 SSE 不中断。',
        website: 'https://sui-xiang.com',
        purchaseUrl: null,
      ),
      'marucode' when inline => (
        description:
            '偶尔做做慈善的小破站 API，自营号池，主要提供 Codex、Claude Code、GPT Image 等主流模型。支持 Websocket 协议，明码标价(Codex 0.25x, CC 1.5x)，透明汇率(1:1)，新用户注册送 2 刀。',
        website: 'https://api.muteki.site/register?aff=kelivo&promo=kelivo',
        purchaseUrl: null,
      ),
      _ => null,
    };
    if (info == null) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    if (inline) {
      WidgetSpan link(String label, String url) {
        final host = Uri.parse(url).host.replaceFirst(RegExp(r'^www\.'), '');
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Semantics(
            link: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openLink(url),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: cs.onSurface,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        host,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      LucideIcons.arrowUpRight,
                      size: 12,
                      color: cs.onSurface.withValues(alpha: .42),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SectionCard(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: cs.onSurfaceVariant,
              ),
              children: [
                if (info.description.isNotEmpty)
                  TextSpan(text: '${info.description} '),
                link(l10n.providerDetailWebsite, info.website),
                if (info.purchaseUrl case final String purchase)
                  link(l10n.providerDetailBuy, purchase),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            info.description,
            style: TextStyle(color: cs.onSurface.withValues(alpha: 0.8)),
          ),
          const SizedBox(height: 6),
          _link(context, label: '官网：', url: info.website),
          if (info.purchaseUrl case final String purchaseUrl) ...[
            const SizedBox(height: 6),
            _link(context, label: '购买：', url: purchaseUrl),
          ],
        ],
      ),
    );
  }

  Widget _link(
    BuildContext context, {
    required String label,
    required String url,
  }) {
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Semantics(
        link: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openLink(url),
          child: Text.rich(
            TextSpan(
              text: label,
              style: TextStyle(color: cs.onSurface.withValues(alpha: 0.8)),
              children: [
                TextSpan(
                  text: url,
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: AppFontWeights.emphasis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.parse(url);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) await launchUrl(uri);
    } catch (_) {
      await launchUrl(uri);
    }
  }
}
