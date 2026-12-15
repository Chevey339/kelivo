import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../icons/lucide_adapter.dart' as lucide;
import '../../l10n/app_localizations.dart';
import '../../core/providers/tts_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/tts/network_tts.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../utils/brand_assets.dart';
import '../../features/settings/pages/tts_settings_page.dart';
import '../../features/settings/widgets/asr_services_section.dart';
import '../../features/settings/widgets/mimo_reference_audio_picker.dart';
import '../../features/settings/widgets/voice_service_widgets.dart';
import '../../features/settings/widgets/volcengine_tts_fields.dart';
import '../../shared/widgets/ios_switch.dart';
import '../../shared/widgets/snackbar.dart';
import '../../theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Desktop: TTS (语音服务) right-side pane
/// Adapts mobile TTS page to desktop with hoverable list card style
/// similar to DesktopSearchServicesPane.
class DesktopTtsServicesPane extends StatefulWidget {
  const DesktopTtsServicesPane({super.key});
  @override
  State<DesktopTtsServicesPane> createState() => _DesktopTtsServicesPaneState();
}

class _DesktopTtsServicesPaneState extends State<DesktopTtsServicesPane> {
  Future<void> _handleAddNetworkService() async {
    final settingsProvider = context.read<SettingsProvider>();
    final created = await _showAddNetworkDialog(context);
    if (created == null) {
      return;
    }
    final list = List<TtsServiceOptions>.from(settingsProvider.ttsServices)
      ..add(created);
    await settingsProvider.setTtsServices(list);
    if (settingsProvider.usingSystemTts) {
      await settingsProvider.setSelectedTtsServiceId(created.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Container(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: VoiceServiceSectionHeader(
                  title: l10n.ttsServicesSectionTitle,
                  addTooltip: l10n.ttsServicesPageAddTooltip,
                  onAdd: _handleAddNetworkService,
                  desktop: true,
                  leadingAction: Tooltip(
                    message: l10n.ttsServicesPageSettingsTooltip,
                    child: _SmallIconBtn(
                      icon: lucide.Lucide.Settings2,
                      onTap: () => _showTtsSettingsDialog(context),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),

              // On desktop we do not provide System TTS (flutter_tts disabled)
              // so we skip the System TTS card entirely.
              const SliverToBoxAdapter(child: SizedBox(height: 8)),

              const _NetworkTtsList(),
              const AsrServicesSection(desktop: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _NetworkTtsList extends StatefulWidget {
  const _NetworkTtsList();

  @override
  State<_NetworkTtsList> createState() => _NetworkTtsListState();
}

class _NetworkTtsListState extends State<_NetworkTtsList> {
  final Map<String, bool> _testing = <String, bool>{};
  final Map<String, String?> _errors = <String, String?>{};

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final settings = context.read<SettingsProvider>();
    final updated = reorderVoiceServiceList(
      settings.ttsServices,
      oldIndex,
      newIndex,
    );
    if (identical(updated, settings.ttsServices)) return;
    await settings.setTtsServices(updated);
  }

  Future<void> _test(TtsServiceOptions service) async {
    final id = service.id;
    setState(() {
      _testing[id] = true;
      _errors[id] = null;
    });
    final demo = AppLocalizations.of(context)!.ttsServicesPageTestSpeechText;
    final err = await context.read<TtsProvider>().testNetworkService(
      service,
      demo,
    );
    if (!mounted) return;
    setState(() {
      _testing[id] = false;
      _errors[id] = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final services = sp.ttsServices;
    if (services.isEmpty) {
      final cs = Theme.of(context).colorScheme;
      final l10n = AppLocalizations.of(context)!;
      return SliverToBoxAdapter(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 40),
          alignment: Alignment.center,
          child: Text(
            l10n.ttsServicesPageNoNetworkServices,
            style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6)),
          ),
        ),
      );
    }
    return SliverReorderableList(
      itemCount: services.length,
      onReorderItem: _reorder,
      onReorderStart: (_) => Tooltip.dismissAllToolTips(),
      proxyDecorator: voiceServiceDragProxy,
      itemBuilder: (context, index) {
        final service = services[index];
        return Padding(
          key: ValueKey('desktop-tts-service-${service.id}'),
          padding: const EdgeInsets.only(bottom: 12),
          child: ReorderableDragStartListener(
            index: index,
            child: _NetworkServiceCard(
              service: service,
              selected: sp.selectedTtsServiceId == service.id,
              testing: _testing[service.id] == true,
              error: _errors[service.id],
              onTap: () async => context
                  .read<SettingsProvider>()
                  .setSelectedTtsServiceId(service.id),
              onEdit: () async {
                final settingsProvider = context.read<SettingsProvider>();
                final updated = await _showEditNetworkDialog(context, service);
                if (updated != null) {
                  final list = List<TtsServiceOptions>.from(
                    settingsProvider.ttsServices,
                  );
                  final current = list.indexWhere(
                    (item) => item.id == service.id,
                  );
                  if (current < 0) return;
                  list[current] = updated;
                  await settingsProvider.setTtsServices(list);
                }
              },
              onDelete: () async {
                final settings = context.read<SettingsProvider>();
                final list = List<TtsServiceOptions>.from(settings.ttsServices)
                  ..removeWhere((item) => item.id == service.id);
                await settings.setTtsServices(list);
              },
              onTest: () => _test(service),
            ),
          ),
        );
      },
    );
  }
}

class _NetworkServiceCard extends StatefulWidget {
  const _NetworkServiceCard({
    required this.service,
    required this.selected,
    required this.testing,
    required this.error,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onTest,
  });
  final TtsServiceOptions service;
  final bool selected;
  final bool testing;
  final String? error;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onTest;
  @override
  State<_NetworkServiceCard> createState() => _NetworkServiceCardState();
}

class _NetworkServiceCardState extends State<_NetworkServiceCard> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseBg = context.appColors.surfaceCard;
    final displayName = widget.service.name.isNotEmpty
        ? widget.service.name
        : AppLocalizations.of(context)!.ttsProviderName(widget.service.kind);
    final borderColor = _hover || widget.selected
        ? cs.primary.withValues(alpha: isDark ? 0.35 : 0.45)
        : cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.08);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            color: baseBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor, width: 1.0),
          ),
          padding: const EdgeInsets.all(14),
          constraints: const BoxConstraints(minHeight: 64),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _BrandIconBadge(
                    nameHint: widget.service is VolcengineTtsOptions
                        ? 'Doubao'
                        : displayName,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _SmallIconBtn(
                    icon: lucide.Lucide.Settings2,
                    onTap: widget.onEdit,
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: AppLocalizations.of(
                      context,
                    )!.ttsServicesPageTestVoiceTooltip,
                    child: _SmallIconBtn(
                      icon: widget.testing
                          ? lucide.Lucide.Loader
                          : lucide.Lucide.Volume2,
                      onTap: widget.onTest,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _SmallIconBtn(
                    icon: lucide.Lucide.Trash2,
                    onTap: widget.onDelete,
                  ),
                  // no check icon on desktop
                ],
              ),
              if (widget.error != null && widget.error!.isNotEmpty) ...[
                const SizedBox(height: 8),
                _ErrorInline(message: widget.error!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorInline extends StatelessWidget {
  const _ErrorInline({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final oneLine = message.replaceAll('\n', ' ');
    return Container(
      decoration: BoxDecoration(
        color: cs.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.error.withValues(alpha: 0.3), width: 0.6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              oneLine,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: cs.error),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => _showErrorDialog(context, message),
            child: Text(l10n.ttsServicesViewDetailsButton),
          ),
        ],
      ),
    );
  }
}

void _showErrorDialog(BuildContext context, String message) {
  final cs = Theme.of(context).colorScheme;
  final l10n = AppLocalizations.of(context)!;
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: context.overlaySurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.ttsServicesDialogErrorTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                  _SmallIconBtn(
                    icon: lucide.Lucide.X,
                    onTap: () => Navigator.of(ctx).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _deskDivider(ctx),
              const SizedBox(height: 10),
              // Make error content scrollable to avoid overflow
              Flexible(
                child: SingleChildScrollView(
                  child: SelectableText(
                    message,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.9),
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).maybePop(),
                  child: Text(l10n.ttsServicesCloseButton),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void _showTtsSettingsDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: context.overlaySurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.ttsSettingsPageTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                  _SmallIconBtn(
                    icon: lucide.Lucide.X,
                    onTap: () => Navigator.of(ctx).maybePop(),
                  ),
                ],
              ),
            ),
            _deskDivider(ctx),
            const Expanded(
              child: TtsSettingsContent(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 18),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BrandIconBadge extends StatelessWidget {
  const _BrandIconBadge({required this.nameHint, this.size = 24});
  final String nameHint;
  final double size;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = cs.onSurface.withValues(alpha: isDark ? 0.12 : 0.06);
    final asset =
        BrandAssets.assetForName(nameHint) ??
        BrandAssets.assetForName(nameHint.split(' ').first);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: (asset == null)
          ? Text(
              nameHint.substring(0, 1).toUpperCase(),
              style: TextStyle(fontSize: size * 0.44, color: cs.onSurface),
            )
          : (asset.endsWith('.svg')
                ? SvgPicture.asset(
                    asset,
                    width: size * 0.62,
                    height: size * 0.62,
                    colorFilter:
                        isDark && BrandAssets.assetNeedsDarkInvert(asset)
                        ? ColorFilter.mode(cs.onSurface, BlendMode.srcIn)
                        : null,
                  )
                : Image.asset(
                    asset,
                    width: size * 0.62,
                    height: size * 0.62,
                    fit: BoxFit.contain,
                  )),
    );
  }
}

class _SystemTtsCard extends StatefulWidget {
  @override
  State<_SystemTtsCard> createState() => _SystemTtsCardState();
}

class _SystemTtsCardState extends State<_SystemTtsCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final tts = context.watch<TtsProvider>();

    final baseBg = context.appColors.surfaceCard;
    final borderColor = _hover
        ? cs.primary.withValues(alpha: isDark ? 0.35 : 0.45)
        : cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.08);

    final available = tts.isAvailable && (tts.error == null);
    final titleText = l10n.ttsServicesPageSystemTtsTitle;
    final subText = available
        ? l10n.ttsServicesPageSystemTtsAvailableSubtitle
        : l10n.ttsServicesPageSystemTtsUnavailableSubtitle(
            tts.error ?? l10n.ttsServicesPageSystemTtsUnavailableNotInitialized,
          );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () async {
          try {
            await context.read<SettingsProvider>().setSelectedTtsServiceId(
              null,
            );
          } catch (_) {}
        },
        child: Container(
          decoration: BoxDecoration(
            color: baseBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor, width: 1.0),
          ),
          padding: const EdgeInsets.all(14),
          constraints: const BoxConstraints(minHeight: 64),
          child: Row(
            children: [
              // Brand-like circular badge with a speaker icon
              _CircleIconBadge(icon: lucide.Lucide.Volume2, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: l10n.ttsServicesPageTestVoiceTooltip,
                child: _SmallIconBtn(
                  icon: tts.isSpeaking
                      ? lucide.Lucide.CircleStop
                      : lucide.Lucide.Volume2,
                  onTap: available
                      ? () async {
                          if (!tts.isSpeaking) {
                            final demo = l10n.ttsServicesPageTestSpeechText;
                            await context.read<TtsProvider>().speakSystem(demo);
                          } else {
                            await context.read<TtsProvider>().stop();
                          }
                        }
                      : () {},
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: l10n.ttsServicesPageSystemTtsSettingsTitle,
                child: _SmallIconBtn(
                  icon: lucide.Lucide.Settings2,
                  onTap: () => _showSettingsDialog(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSettingsDialog(BuildContext context) async {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final tts = context.read<TtsProvider>();
    double rate = tts.speechRate;
    double pitch = tts.pitch;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return Dialog(
          backgroundColor: context.overlaySurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 18,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.ttsServicesPageSystemTtsSettingsTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: AppFontWeights.emphasis,
                          ),
                        ),
                      ),
                      _SmallIconBtn(
                        icon: lucide.Lucide.X,
                        onTap: () => Navigator.of(ctx).maybePop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _deskDivider(context),
                  const SizedBox(height: 10),
                  // Engine selection
                  FutureBuilder<List<String>>(
                    future: tts.listEngines(),
                    builder: (context, snap) {
                      final engines = snap.data ?? const <String>[];
                      final cur =
                          tts.engineId ??
                          (engines.isNotEmpty ? engines.first : '');
                      return _SelectRow(
                        label: l10n.ttsServicesPageEngineLabel,
                        value: cur.isEmpty
                            ? l10n.ttsServicesPageAutoLabel
                            : cur,
                        options: engines,
                        onSelected: (picked) async {
                          await tts.setEngineId(picked);
                          if (ctx.mounted) (ctx as Element).markNeedsBuild();
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  // Language selection
                  FutureBuilder<List<String>>(
                    future: tts.listLanguages(),
                    builder: (context, snap) {
                      final langs = snap.data ?? const <String>[];
                      final cur =
                          tts.languageTag ??
                          (langs.contains('zh-CN')
                              ? 'zh-CN'
                              : (langs.contains('en-US')
                                    ? 'en-US'
                                    : (langs.isNotEmpty ? langs.first : '')));
                      return _SelectRow(
                        label: l10n.ttsServicesPageLanguageLabel,
                        value: cur.isEmpty
                            ? l10n.ttsServicesPageAutoLabel
                            : cur,
                        options: langs,
                        onSelected: (picked) async {
                          await tts.setLanguageTag(picked);
                          if (ctx.mounted) (ctx as Element).markNeedsBuild();
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.ttsServicesPageSpeechRateLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  Slider(
                    value: rate,
                    min: 0.1,
                    max: 1.0,
                    onChanged: (v) {
                      rate = v;
                      if (ctx.mounted) (ctx as Element).markNeedsBuild();
                    },
                    onChangeEnd: (v) async => tts.setSpeechRate(v),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.ttsServicesPagePitchLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  Slider(
                    value: pitch,
                    min: 0.5,
                    max: 2.0,
                    onChanged: (v) {
                      pitch = v;
                      if (ctx.mounted) (ctx as Element).markNeedsBuild();
                    },
                    onChangeEnd: (v) async => tts.setPitch(v),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(ctx).maybePop(),
                      icon: const Icon(lucide.Lucide.Check, size: 16),
                      label: Text(l10n.ttsServicesPageDoneButton),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// --------- Small UI helpers (local to this file) ---------

class _CircleIconBadge extends StatelessWidget {
  const _CircleIconBadge({required this.icon, this.size = 24});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = cs.onSurface.withValues(alpha: isDark ? 0.12 : 0.06);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: size * 0.62,
        color: cs.onSurface.withValues(alpha: 0.9),
      ),
    );
  }
}

class _SmallIconBtn extends StatefulWidget {
  const _SmallIconBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  State<_SmallIconBtn> createState() => _SmallIconBtnState();
}

class _SmallIconBtnState extends State<_SmallIconBtn> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _hover
        ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05))
        : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(widget.icon, size: 18, color: cs.onSurface),
        ),
      ),
    );
  }
}

Widget _deskDivider(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return Divider(
    height: 6,
    thickness: 0.6,
    indent: 12,
    endIndent: 12,
    color: cs.outlineVariant.withValues(alpha: 0.18),
  );
}

class _SelectRow extends StatelessWidget {
  const _SelectRow({
    required this.label,
    required this.value,
    required this.options,
    required this.onSelected,
    this.labelFor,
  });
  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onSelected;
  final String Function(String option)? labelFor;
  @override
  Widget build(BuildContext context) {
    final values = <String>[if (!options.contains(value)) value, ...options];
    return VoiceServiceSelectRow<String>(
      label: label,
      value: value,
      options: values,
      labelFor: labelFor ?? (option) => option,
      onSelected: onSelected,
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return VoiceServiceTactileRow(
      onTap: () => onChanged(!value),
      builder: (pressed) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: AppFontWeights.medium,
                  color: cs.onSurface.withValues(alpha: pressed ? 0.68 : 0.9),
                ),
              ),
            ),
            IosSwitch(value: value, onChanged: onChanged, semanticLabel: label),
          ],
        ),
      ),
    );
  }
}

Future<TtsServiceOptions?> _showAddNetworkDialog(BuildContext context) =>
    _showNetworkDialog(context, null);

Future<TtsServiceOptions?> _showEditNetworkDialog(
  BuildContext context,
  TtsServiceOptions initial,
) => _showNetworkDialog(context, initial);

Future<TtsServiceOptions?> _showNetworkDialog(
  BuildContext context,
  TtsServiceOptions? initial,
) async {
  final l10n = AppLocalizations.of(context)!;
  NetworkTtsKind kind = initial?.kind ?? NetworkTtsKind.openaiRealtime;
  final nameCtl = TextEditingController(text: initial?.name ?? '');
  // Common fields
  final apiKeyCtl = TextEditingController(
    text: (initial is OpenAiRealtimeTtsOptions)
        ? initial.apiKey
        : (initial is OpenAiTtsOptions)
        ? initial.apiKey
        : (initial is DeepSeekTtsOptions)
        ? initial.apiKey
        : (initial is VolcengineTtsOptions)
        ? initial.apiKey
        : (initial is GeminiTtsOptions)
        ? initial.apiKey
        : (initial is AzureTtsOptions)
        ? initial.apiKey
        : (initial is MiniMaxTtsOptions)
        ? initial.apiKey
        : (initial is QwenTtsOptions)
        ? initial.apiKey
        : (initial is GroqTtsOptions)
        ? initial.apiKey
        : (initial is XaiTtsOptions)
        ? initial.apiKey
        : (initial is ElevenLabsTtsOptions)
        ? initial.apiKey
        : (initial is MimoTtsOptions)
        ? initial.apiKey
        : (initial is QwenAudioTtsOptions)
        ? initial.apiKey
        : (initial is StepTtsOptions)
        ? initial.apiKey
        : (initial is FishAudioTtsOptions)
        ? initial.apiKey
        : '',
  );
  final baseCtl = TextEditingController(
    text: (initial is OpenAiRealtimeTtsOptions)
        ? initial.websocketUrl
        : (initial is OpenAiTtsOptions)
        ? initial.baseUrl
        : (initial is DeepSeekTtsOptions)
        ? initial.baseUrl
        : (initial is VolcengineTtsOptions)
        ? initial.baseUrl
        : (initial is GeminiTtsOptions)
        ? initial.baseUrl
        : (initial is AzureTtsOptions)
        ? initial.baseUrl
        : (initial is MiniMaxTtsOptions)
        ? initial.baseUrl
        : (initial is QwenTtsOptions)
        ? initial.baseUrl
        : (initial is GroqTtsOptions)
        ? initial.baseUrl
        : (initial is XaiTtsOptions)
        ? initial.baseUrl
        : (initial is ElevenLabsTtsOptions)
        ? initial.baseUrl
        : (initial is MimoTtsOptions)
        ? initial.baseUrl
        : (initial is QwenAudioTtsOptions)
        ? initial.workspaceId
        : (initial is StepTtsOptions)
        ? initial.baseUrl
        : (initial is FishAudioTtsOptions)
        ? initial.baseUrl
        : '',
  );
  final modelCtl = TextEditingController(
    text: (initial is OpenAiRealtimeTtsOptions)
        ? initial.model
        : (initial is OpenAiTtsOptions)
        ? initial.model
        : (initial is VolcengineTtsOptions)
        ? initial.model.id
        : (initial is GeminiTtsOptions)
        ? initial.model
        : (initial is MiniMaxTtsOptions)
        ? initial.model
        : (initial is QwenTtsOptions)
        ? initial.model
        : (initial is GroqTtsOptions)
        ? initial.model
        : (initial is ElevenLabsTtsOptions)
        ? initial.modelId
        : (initial is MimoTtsOptions)
        ? initial.model
        : (initial is QwenAudioTtsOptions)
        ? initial.model
        : (initial is StepTtsOptions)
        ? initial.model
        : (initial is FishAudioTtsOptions)
        ? initial.model
        : '',
  );
  final voiceCtl = TextEditingController(
    text: (initial is OpenAiRealtimeTtsOptions)
        ? initial.voice
        : (initial is OpenAiTtsOptions)
        ? initial.voice
        : (initial is DeepSeekTtsOptions)
        ? initial.voiceId
        : (initial is VolcengineTtsOptions)
        ? initial.voiceId
        : (initial is GeminiTtsOptions)
        ? initial.voiceName
        : (initial is AzureTtsOptions)
        ? initial.voice
        : (initial is MiniMaxTtsOptions)
        ? initial.voiceId
        : (initial is QwenTtsOptions)
        ? initial.voice
        : (initial is GroqTtsOptions)
        ? initial.voice
        : (initial is XaiTtsOptions)
        ? initial.voiceId
        : (initial is ElevenLabsTtsOptions)
        ? initial.voiceId
        : (initial is MimoTtsOptions)
        ? initial.voice
        : (initial is QwenAudioTtsOptions)
        ? initial.voice
        : (initial is StepTtsOptions)
        ? initial.voice
        : (initial is FishAudioTtsOptions)
        ? initial.referenceId
        : '',
  );
  final emotionCtl = TextEditingController(
    text: (initial is MiniMaxTtsOptions) ? initial.emotion : '',
  );
  final speedCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions
        ? initial.speed.toString()
        : initial is StepTtsOptions
        ? initial.speed.toString()
        : initial is FishAudioTtsOptions
        ? initial.speed.toString()
        : '1.0',
  );
  final languageTypeCtl = TextEditingController(
    text: (initial is QwenTtsOptions) ? initial.languageType : 'Auto',
  );
  final languageCtl = TextEditingController(
    text: initial is XaiTtsOptions
        ? initial.language
        : initial is AzureTtsOptions
        ? initial.language
        : 'auto',
  );
  final volumeCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions
        ? initial.volume.toString()
        : initial is StepTtsOptions
        ? initial.volume.toString()
        : '1.0',
  );
  final pitchCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions ? initial.pitch.toString() : '0',
  );
  final languageBoostCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions ? initial.languageBoost : '',
  );
  final formatCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions
        ? initial.format
        : initial is QwenAudioTtsOptions
        ? initial.format
        : initial is FishAudioTtsOptions
        ? initial.format
        : 'mp3',
  );
  final sampleRateCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions
        ? initial.sampleRate.toString()
        : initial is QwenAudioTtsOptions
        ? initial.sampleRate.toString()
        : initial is StepTtsOptions
        ? initial.sampleRate.toString()
        : initial is FishAudioTtsOptions
        ? initial.sampleRate.toString()
        : '32000',
  );
  final bitrateCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions ? initial.bitrate.toString() : '128000',
  );
  final channelCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions ? initial.channel.toString() : '1',
  );
  final pronunciationCtl = TextEditingController(
    text: initial is MiniMaxTtsOptions
        ? initial.pronunciationDictionary.join('\n')
        : '',
  );
  final regionCtl = TextEditingController(
    text: initial is QwenAudioTtsOptions ? initial.region : 'cn-beijing',
  );
  final instructionCtl = TextEditingController(
    text: initial is OpenAiRealtimeTtsOptions
        ? initial.instruction
        : initial is MimoTtsOptions
        ? initial.instruction
        : initial is StepTtsOptions
        ? initial.instruction
        : '',
  );
  final outputFormatCtl = TextEditingController(
    text: initial is ElevenLabsTtsOptions
        ? initial.outputFormat
        : initial is StepTtsOptions
        ? initial.responseFormat
        : 'mp3_44100_128',
  );
  final temperatureCtl = TextEditingController(
    text: initial is FishAudioTtsOptions
        ? initial.temperature.toString()
        : '0.7',
  );
  final topPCtl = TextEditingController(
    text: initial is FishAudioTtsOptions ? initial.topP.toString() : '0.7',
  );
  final latencyCtl = TextEditingController(
    text: initial is FishAudioTtsOptions ? initial.latency : 'normal',
  );
  var subtitleEnable = initial is MiniMaxTtsOptions
      ? initial.subtitleEnable
      : false;
  var stream = initial is MimoTtsOptions ? initial.stream : true;
  var optimizeTextPreview = initial is MimoTtsOptions
      ? initial.optimizeTextPreview
      : false;

  TtsServiceOptions? result;
  Future<void>? dialogExit;
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      if (ModalRoute.of(ctx) case DialogRoute<void> route) {
        dialogExit = route.completed;
      }
      return Dialog(
        backgroundColor: context.overlaySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: StatefulBuilder(
              builder: (ctx2, setState) {
                final isMimoVoiceDesign =
                    kind == NetworkTtsKind.mimo &&
                    modelCtl.text.trim() == 'mimo-v2.5-tts-voicedesign';
                final isMimoVoiceClone =
                    kind == NetworkTtsKind.mimo &&
                    modelCtl.text.trim() == 'mimo-v2.5-tts-voiceclone';
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            initial == null
                                ? l10n.ttsServicesDialogAddTitle
                                : l10n.ttsServicesDialogEditTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: AppFontWeights.emphasis,
                            ),
                          ),
                        ),
                        _SmallIconBtn(
                          icon: lucide.Lucide.X,
                          onTap: () => Navigator.of(ctx).maybePop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _deskDivider(context),
                    const SizedBox(height: 10),
                    // Scrollable form area
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Provider kind
                            VoiceServiceSelectRow<NetworkTtsKind>(
                              label: l10n.ttsServicesDialogProviderType,
                              value: kind,
                              labelFor: l10n.ttsProviderName,
                              options: const [
                                NetworkTtsKind.openaiRealtime,
                                NetworkTtsKind.openai,
                                NetworkTtsKind.deepseek,
                                NetworkTtsKind.volcengine,
                                NetworkTtsKind.gemini,
                                NetworkTtsKind.azure,
                                NetworkTtsKind.minimax,
                                NetworkTtsKind.qwen,
                                NetworkTtsKind.groq,
                                NetworkTtsKind.xai,
                                NetworkTtsKind.elevenlabs,
                                NetworkTtsKind.mimo,
                                NetworkTtsKind.qwenAudio,
                                NetworkTtsKind.step,
                                NetworkTtsKind.fishAudio,
                              ],
                              onSelected: (picked) {
                                setState(() {
                                  if (kind != picked) {
                                    if (kind == NetworkTtsKind.volcengine ||
                                        picked == NetworkTtsKind.volcengine) {
                                      apiKeyCtl.clear();
                                    }
                                    kind = picked;
                                    baseCtl.text =
                                        kind == NetworkTtsKind.qwenAudio
                                        ? ''
                                        : _defaultBaseUrl(kind);
                                    modelCtl.text = _defaultModel(kind);
                                    voiceCtl.text = _defaultVoice(kind);
                                    languageCtl.text =
                                        kind == NetworkTtsKind.azure
                                        ? 'zh-CN'
                                        : 'auto';
                                    emotionCtl.text = '';
                                    speedCtl.text = '1.0';
                                    volumeCtl.text = '1.0';
                                    pitchCtl.text = '0';
                                    languageBoostCtl.clear();
                                    formatCtl.text = 'mp3';
                                    sampleRateCtl.text = switch (kind) {
                                      NetworkTtsKind.qwenAudio => '22050',
                                      NetworkTtsKind.step => '24000',
                                      _ => '32000',
                                    };
                                    bitrateCtl.text = '128000';
                                    channelCtl.text = '1';
                                    pronunciationCtl.clear();
                                    regionCtl.text = 'cn-beijing';
                                    instructionCtl.clear();
                                    outputFormatCtl.text = switch (kind) {
                                      NetworkTtsKind.elevenlabs =>
                                        'mp3_44100_128',
                                      _ => 'mp3',
                                    };
                                    temperatureCtl.text = '0.7';
                                    topPCtl.text = '0.7';
                                    latencyCtl.text = 'normal';
                                    subtitleEnable = false;
                                    stream = true;
                                    optimizeTextPreview = false;
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: 6),
                            _InputRow(
                              label: l10n.ttsServicesFieldNameLabel,
                              controller: nameCtl,
                              hint: l10n.ttsProviderName(kind),
                            ),
                            const SizedBox(height: 6),
                            _InputRow(
                              label: kind == NetworkTtsKind.volcengine
                                  ? l10n.ttsServicesVolcengineApiKeyLabel
                                  : l10n.ttsServicesFieldApiKeyLabel,
                              controller: apiKeyCtl,
                              hint: kind == NetworkTtsKind.volcengine
                                  ? l10n.ttsServicesVolcengineApiKeyHint
                                  : null,
                              obscure: true,
                            ),
                            const SizedBox(height: 6),
                            _InputRow(
                              label: kind == NetworkTtsKind.qwenAudio
                                  ? l10n.ttsServicesFieldWorkspaceIdLabel
                                  : kind == NetworkTtsKind.openaiRealtime
                                  ? l10n.asrServicesEndpointLabel
                                  : l10n.ttsServicesFieldBaseUrlLabel,
                              controller: baseCtl,
                              hint: kind == NetworkTtsKind.qwenAudio
                                  ? null
                                  : kind == NetworkTtsKind.azure
                                  ? 'https://<region>.tts.speech.microsoft.com'
                                  : kind == NetworkTtsKind.volcengine
                                  ? VolcengineTtsModel.byId(
                                      modelCtl.text,
                                    )!.baseUrl
                                  : _defaultBaseUrl(kind),
                            ),
                            const SizedBox(height: 6),
                            if (kind != NetworkTtsKind.volcengine &&
                                kind != NetworkTtsKind.deepseek &&
                                kind != NetworkTtsKind.xai &&
                                kind != NetworkTtsKind.azure) ...[
                              _InputRow(
                                label: l10n.ttsServicesFieldModelLabel,
                                controller: modelCtl,
                                hint: _defaultModel(kind),
                                onChanged: kind == NetworkTtsKind.mimo
                                    ? (_) => setState(() {})
                                    : null,
                              ),
                              const SizedBox(height: 6),
                            ],
                            if (kind == NetworkTtsKind.volcengine)
                              VolcengineTtsFields(
                                desktop: true,
                                model: modelCtl,
                                baseUrl: baseCtl,
                                voiceId: voiceCtl,
                                onChanged: () => setState(() {}),
                                customVoiceField: _InputRow(
                                  label: l10n.ttsServicesFieldVoiceIdLabel,
                                  controller: voiceCtl,
                                ),
                              )
                            else if (kind == NetworkTtsKind.deepseek)
                              _SelectRow(
                                label: l10n.ttsServicesFieldVoiceLabel,
                                value: voiceCtl.text,
                                options: DeepSeekTtsOptions.voiceIds,
                                labelFor: l10n.ttsServicesDeepSeekVoice,
                                onSelected: (value) =>
                                    setState(() => voiceCtl.text = value),
                              )
                            else if (!isMimoVoiceDesign)
                              _InputRow(
                                label: isMimoVoiceClone
                                    ? l10n.ttsServicesFieldReferenceAudioLabel
                                    : _voiceLabelFor(kind, l10n),
                                controller: voiceCtl,
                                hint: _defaultVoice(kind),
                              ),
                            if (isMimoVoiceClone) ...[
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () async {
                                    try {
                                      final dataUri =
                                          await pickMimoReferenceAudioDataUri();
                                      if (dataUri != null) {
                                        setState(() => voiceCtl.text = dataUri);
                                      }
                                    } catch (error) {
                                      if (!ctx2.mounted) return;
                                      showAppSnackBar(
                                        ctx2,
                                        message: error.toString(),
                                        type: NotificationType.error,
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    lucide.Lucide.FileText,
                                    size: 17,
                                  ),
                                  label: Text(
                                    l10n.ttsServicesFieldChooseReferenceAudioButton,
                                  ),
                                ),
                              ),
                            ],
                            if (kind == NetworkTtsKind.openaiRealtime) ...[
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldInstructionLabel,
                                controller: instructionCtl,
                                maxLines: 3,
                              ),
                            ],
                            if (kind == NetworkTtsKind.minimax) ...[
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldEmotionLabel,
                                value: emotionCtl.text,
                                options: miniMaxEmotionValues,
                                labelFor: (value) => value.isEmpty
                                    ? l10n.ttsServicesEmotionAutoLabel
                                    : value,
                                onSelected: (value) =>
                                    setState(() => emotionCtl.text = value),
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldSpeedLabel,
                                controller: speedCtl,
                                hint: '1.0',
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldVolumeLabel,
                                controller: volumeCtl,
                                hint: '1.0',
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldPitchLabel,
                                controller: pitchCtl,
                                hint: '0',
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldLanguageBoostLabel,
                                controller: languageBoostCtl,
                                hint: 'auto',
                              ),
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldFormatLabel,
                                value: formatCtl.text,
                                options: miniMaxAudioFormats,
                                onSelected: (value) =>
                                    setState(() => formatCtl.text = value),
                              ),
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldSampleRateLabel,
                                value: sampleRateCtl.text,
                                options: miniMaxSampleRates
                                    .map((value) => value.toString())
                                    .toList(growable: false),
                                onSelected: (value) =>
                                    setState(() => sampleRateCtl.text = value),
                              ),
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldBitrateLabel,
                                value: bitrateCtl.text,
                                options: miniMaxBitrates
                                    .map((value) => value.toString())
                                    .toList(growable: false),
                                onSelected: (value) =>
                                    setState(() => bitrateCtl.text = value),
                              ),
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldChannelLabel,
                                value: channelCtl.text,
                                options: const <String>['1', '2'],
                                onSelected: (value) =>
                                    setState(() => channelCtl.text = value),
                              ),
                              _InputRow(
                                label: l10n
                                    .ttsServicesFieldPronunciationDictionaryLabel,
                                controller: pronunciationCtl,
                                maxLines: 3,
                              ),
                            ],
                            if (kind == NetworkTtsKind.qwen) ...[
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldLanguageTypeLabel,
                                controller: languageTypeCtl,
                                hint: 'Auto',
                              ),
                            ],
                            if (kind == NetworkTtsKind.xai ||
                                kind == NetworkTtsKind.azure) ...[
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldLanguageLabel,
                                controller: languageCtl,
                                hint: kind == NetworkTtsKind.azure
                                    ? 'zh-CN'
                                    : 'auto',
                              ),
                            ],
                            if (kind == NetworkTtsKind.elevenlabs) ...[
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldOutputFormatLabel,
                                controller: outputFormatCtl,
                                hint: 'mp3_44100_128',
                              ),
                            ],
                            if (kind == NetworkTtsKind.mimo) ...[
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldInstructionLabel,
                                controller: instructionCtl,
                                maxLines: 3,
                              ),
                              _SwitchRow(
                                label: l10n.ttsServicesFieldStreamingLabel,
                                value: stream,
                                onChanged: (value) =>
                                    setState(() => stream = value),
                              ),
                              if (isMimoVoiceDesign)
                                _SwitchRow(
                                  label: l10n
                                      .ttsServicesFieldOptimizeTextPreviewLabel,
                                  value: optimizeTextPreview,
                                  onChanged: (value) => setState(
                                    () => optimizeTextPreview = value,
                                  ),
                                ),
                            ],
                            if (kind == NetworkTtsKind.qwenAudio) ...[
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldRegionLabel,
                                controller: regionCtl,
                                hint: 'cn-beijing',
                              ),
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldFormatLabel,
                                value: formatCtl.text,
                                options: const <String>['mp3', 'wav', 'pcm'],
                                onSelected: (value) =>
                                    setState(() => formatCtl.text = value),
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldSampleRateLabel,
                                controller: sampleRateCtl,
                              ),
                            ],
                            if (kind == NetworkTtsKind.step) ...[
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldOutputFormatLabel,
                                value: outputFormatCtl.text,
                                options: const <String>['mp3', 'wav', 'pcm'],
                                onSelected: (value) => setState(
                                  () => outputFormatCtl.text = value,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldSpeedLabel,
                                controller: speedCtl,
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldVolumeLabel,
                                controller: volumeCtl,
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldSampleRateLabel,
                                controller: sampleRateCtl,
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldInstructionLabel,
                                controller: instructionCtl,
                                maxLines: 3,
                              ),
                            ],
                            if (kind == NetworkTtsKind.fishAudio) ...[
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldFormatLabel,
                                value: formatCtl.text,
                                options: fishAudioSampleRates.keys.toList(
                                  growable: false,
                                ),
                                onSelected: (value) {
                                  final allowed = fishAudioSampleRates[value]!;
                                  setState(() {
                                    formatCtl.text = value;
                                    if (!allowed.contains(
                                      int.tryParse(sampleRateCtl.text),
                                    )) {
                                      sampleRateCtl.text = allowed.last
                                          .toString();
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldTemperatureLabel,
                                controller: temperatureCtl,
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldTopPLabel,
                                controller: topPCtl,
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldSpeedLabel,
                                controller: speedCtl,
                              ),
                              const SizedBox(height: 6),
                              _SelectRow(
                                label: l10n.ttsServicesFieldSampleRateLabel,
                                value: sampleRateCtl.text,
                                options:
                                    (fishAudioSampleRates[formatCtl.text] ??
                                            const <int>[44100])
                                        .map((value) => value.toString())
                                        .toList(growable: false),
                                onSelected: (value) =>
                                    setState(() => sampleRateCtl.text = value),
                              ),
                              const SizedBox(height: 6),
                              _InputRow(
                                label: l10n.ttsServicesFieldLatencyLabel,
                                controller: latencyCtl,
                                hint: 'normal',
                              ),
                            ],
                            const SizedBox(height: 14),
                          ],
                        ),
                      ),
                    ),
                    // Actions
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).maybePop(),
                            style: TextButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                            child: Text(l10n.ttsServicesDialogCancelButton),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () {
                              final name = (nameCtl.text.trim().isEmpty)
                                  ? l10n.ttsProviderName(kind)
                                  : nameCtl.text.trim();
                              final apiKey = apiKeyCtl.text.trim();
                              final base = baseCtl.text.trim().isEmpty
                                  ? _defaultBaseUrl(kind)
                                  : baseCtl.text.trim();
                              final model = modelCtl.text.trim().isEmpty
                                  ? _defaultModel(kind)
                                  : modelCtl.text.trim();
                              final rawVoice = voiceCtl.text.trim();
                              final voice = rawVoice.isEmpty
                                  ? _defaultVoice(kind)
                                  : rawVoice;
                              if (apiKey.isEmpty ||
                                  (kind == NetworkTtsKind.azure &&
                                      !isValidAzureTtsEndpoint(base))) {
                                return;
                              }
                              if (kind == NetworkTtsKind.volcengine) {
                                final error =
                                    VolcengineTtsFields.validationError(
                                      l10n,
                                      model: model,
                                      baseUrl: baseCtl.text,
                                      voiceId: rawVoice,
                                    );
                                if (error != null) {
                                  showAppSnackBar(
                                    ctx2,
                                    message: error,
                                    type: NotificationType.error,
                                  );
                                  return;
                                }
                              }
                              if (kind == NetworkTtsKind.openaiRealtime &&
                                  !isValidOpenAiRealtimeTtsEndpoint(base)) {
                                showAppSnackBar(
                                  ctx2,
                                  message:
                                      l10n.asrServicesWebSocketEndpointInvalid,
                                  type: NotificationType.error,
                                );
                                return;
                              }
                              if ((kind == NetworkTtsKind.fishAudio ||
                                      isMimoVoiceClone) &&
                                  rawVoice.isEmpty) {
                                showAppSnackBar(
                                  ctx2,
                                  message: l10n
                                      .ttsServicesValidationReferenceIdRequired,
                                  type: NotificationType.error,
                                );
                                return;
                              }
                              if (isMimoVoiceDesign &&
                                  instructionCtl.text.trim().isEmpty) {
                                showAppSnackBar(
                                  ctx2,
                                  message: l10n
                                      .ttsServicesValidationInstructionRequired,
                                  type: NotificationType.error,
                                );
                                return;
                              }
                              if (kind == NetworkTtsKind.fishAudio) {
                                final allowed =
                                    fishAudioSampleRates[formatCtl.text] ??
                                    const <int>[];
                                if (!allowed.contains(
                                  int.tryParse(sampleRateCtl.text),
                                )) {
                                  showAppSnackBar(
                                    ctx2,
                                    message: l10n
                                        .ttsServicesValidationSampleRate(
                                          formatCtl.text,
                                          allowed.join(', '),
                                        ),
                                    type: NotificationType.error,
                                  );
                                  return;
                                }
                              }
                              if (kind == NetworkTtsKind.openaiRealtime) {
                                result = OpenAiRealtimeTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  websocketUrl: base,
                                  model: model,
                                  voice: voice,
                                  instruction: instructionCtl.text.trim(),
                                );
                              } else if (kind == NetworkTtsKind.openai) {
                                result = OpenAiTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voice: voice,
                                );
                              } else if (kind == NetworkTtsKind.deepseek) {
                                result = DeepSeekTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  voiceId: voice,
                                );
                              } else if (kind == NetworkTtsKind.volcengine) {
                                result = VolcengineTtsOptions(
                                  id: initial?.id,
                                  enabled: initial?.enabled ?? true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: baseCtl.text,
                                  model: VolcengineTtsModel.byId(model)!,
                                  voiceId: rawVoice,
                                );
                              } else if (kind == NetworkTtsKind.gemini) {
                                result = GeminiTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voiceName: voice,
                                );
                              } else if (kind == NetworkTtsKind.azure) {
                                result = AzureTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  language: languageCtl.text.trim().isEmpty
                                      ? 'zh-CN'
                                      : languageCtl.text.trim(),
                                  voice: voice,
                                );
                              } else if (kind == NetworkTtsKind.minimax) {
                                final spd =
                                    double.tryParse(speedCtl.text.trim()) ??
                                    1.0;
                                result = MiniMaxTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voiceId: voice,
                                  emotion: emotionCtl.text.trim(),
                                  speed: spd,
                                  volume:
                                      double.tryParse(volumeCtl.text.trim()) ??
                                      1.0,
                                  pitch:
                                      int.tryParse(pitchCtl.text.trim()) ?? 0,
                                  languageBoost: languageBoostCtl.text.trim(),
                                  format: formatCtl.text.trim(),
                                  sampleRate:
                                      int.tryParse(sampleRateCtl.text.trim()) ??
                                      32000,
                                  bitrate:
                                      int.tryParse(bitrateCtl.text.trim()) ??
                                      128000,
                                  channel:
                                      int.tryParse(channelCtl.text.trim()) ?? 1,
                                  subtitleEnable: subtitleEnable,
                                  pronunciationDictionary: pronunciationCtl.text
                                      .split('\n')
                                      .map((value) => value.trim())
                                      .where((value) => value.isNotEmpty)
                                      .toList(growable: false),
                                );
                              } else if (kind == NetworkTtsKind.qwen) {
                                result = QwenTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voice: voice,
                                  languageType:
                                      languageTypeCtl.text.trim().isEmpty
                                      ? 'Auto'
                                      : languageTypeCtl.text.trim(),
                                );
                              } else if (kind == NetworkTtsKind.groq) {
                                result = GroqTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voice: voice,
                                );
                              } else if (kind == NetworkTtsKind.xai) {
                                result = XaiTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  voiceId: voice,
                                  language: languageCtl.text.trim().isEmpty
                                      ? 'auto'
                                      : languageCtl.text.trim(),
                                );
                              } else if (kind == NetworkTtsKind.elevenlabs) {
                                result = ElevenLabsTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  modelId: model.isEmpty
                                      ? _defaultModel(kind)
                                      : model,
                                  voiceId: voice,
                                  outputFormat:
                                      outputFormatCtl.text.trim().isEmpty
                                      ? 'mp3_44100_128'
                                      : outputFormatCtl.text.trim(),
                                );
                              } else if (kind == NetworkTtsKind.mimo) {
                                result = MimoTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voice: isMimoVoiceDesign ? '' : voice,
                                  instruction: instructionCtl.text.trim(),
                                  stream: stream,
                                  optimizeTextPreview: optimizeTextPreview,
                                );
                              } else if (kind == NetworkTtsKind.qwenAudio) {
                                result = QwenAudioTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  workspaceId: base == _defaultBaseUrl(kind)
                                      ? ''
                                      : base,
                                  region: regionCtl.text.trim().isEmpty
                                      ? 'cn-beijing'
                                      : regionCtl.text.trim(),
                                  model: model,
                                  voice: voice,
                                  format: formatCtl.text.trim().isEmpty
                                      ? 'mp3'
                                      : formatCtl.text.trim(),
                                  sampleRate:
                                      int.tryParse(sampleRateCtl.text.trim()) ??
                                      22050,
                                );
                              } else if (kind == NetworkTtsKind.step) {
                                result = StepTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  voice: voice,
                                  responseFormat:
                                      outputFormatCtl.text.trim().isEmpty ||
                                          outputFormatCtl.text.contains('_')
                                      ? 'mp3'
                                      : outputFormatCtl.text.trim(),
                                  speed:
                                      double.tryParse(speedCtl.text.trim()) ??
                                      1.0,
                                  volume:
                                      double.tryParse(volumeCtl.text.trim()) ??
                                      1.0,
                                  sampleRate:
                                      int.tryParse(sampleRateCtl.text.trim()) ??
                                      24000,
                                  instruction: instructionCtl.text.trim(),
                                );
                              } else if (kind == NetworkTtsKind.fishAudio) {
                                result = FishAudioTtsOptions(
                                  id: initial?.id,
                                  enabled: true,
                                  name: name,
                                  apiKey: apiKey,
                                  baseUrl: base,
                                  model: model,
                                  referenceId: voice,
                                  format: formatCtl.text.trim().isEmpty
                                      ? 'mp3'
                                      : formatCtl.text.trim(),
                                  temperature:
                                      double.tryParse(
                                        temperatureCtl.text.trim(),
                                      ) ??
                                      0.7,
                                  topP:
                                      double.tryParse(topPCtl.text.trim()) ??
                                      0.7,
                                  speed:
                                      double.tryParse(speedCtl.text.trim()) ??
                                      1.0,
                                  sampleRate:
                                      int.tryParse(sampleRateCtl.text.trim()) ??
                                      44100,
                                  latency: latencyCtl.text.trim().isEmpty
                                      ? 'normal'
                                      : latencyCtl.text.trim(),
                                );
                              }
                              Navigator.of(ctx).pop();
                            },
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                            child: Text(
                              initial == null
                                  ? l10n.ttsServicesDialogAddButton
                                  : l10n.ttsServicesDialogSaveButton,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );
  // Text fields can still rebuild during the dialog's exit transition.
  await dialogExit;
  for (final controller in <TextEditingController>[
    nameCtl,
    apiKeyCtl,
    baseCtl,
    modelCtl,
    voiceCtl,
    emotionCtl,
    speedCtl,
    languageTypeCtl,
    languageCtl,
    volumeCtl,
    pitchCtl,
    languageBoostCtl,
    formatCtl,
    sampleRateCtl,
    bitrateCtl,
    channelCtl,
    pronunciationCtl,
    regionCtl,
    instructionCtl,
    outputFormatCtl,
    temperatureCtl,
    topPCtl,
    latencyCtl,
  ]) {
    controller.dispose();
  }
  return result;
}

String _defaultBaseUrl(NetworkTtsKind k) {
  switch (k) {
    case NetworkTtsKind.openaiRealtime:
      return OpenAiRealtimeTtsOptions.defaultWebsocketUrl;
    case NetworkTtsKind.openai:
      return OpenAiTtsOptions.defaultBaseUrl;
    case NetworkTtsKind.deepseek:
      return DeepSeekTtsOptions.defaultBaseUrl;
    case NetworkTtsKind.volcengine:
      return VolcengineTtsModel.v3.baseUrl;
    case NetworkTtsKind.gemini:
      return GeminiTtsOptions.defaultBaseUrl;
    case NetworkTtsKind.azure:
      return '';
    case NetworkTtsKind.minimax:
      return 'https://api.minimaxi.com/v1';
    case NetworkTtsKind.qwen:
      return 'https://dashscope.aliyuncs.com/api/v1';
    case NetworkTtsKind.groq:
      return 'https://api.groq.com/openai/v1';
    case NetworkTtsKind.xai:
      return 'https://api.x.ai/v1';
    case NetworkTtsKind.elevenlabs:
      return 'https://api.elevenlabs.io';
    case NetworkTtsKind.mimo:
      return 'https://api.xiaomimimo.com/v1';
    case NetworkTtsKind.qwenAudio:
      return 'wss://dashscope.aliyuncs.com/api-ws/v1/inference';
    case NetworkTtsKind.step:
      return 'https://api.stepfun.com/v1';
    case NetworkTtsKind.fishAudio:
      return 'https://api.fish.audio';
  }
}

String _defaultModel(NetworkTtsKind k) {
  switch (k) {
    case NetworkTtsKind.openaiRealtime:
      return OpenAiRealtimeTtsOptions.defaultModel;
    case NetworkTtsKind.openai:
      return OpenAiTtsOptions.defaultModel;
    case NetworkTtsKind.gemini:
      return GeminiTtsOptions.defaultModel;
    case NetworkTtsKind.volcengine:
      return VolcengineTtsModel.v3.id;
    case NetworkTtsKind.deepseek:
    case NetworkTtsKind.azure:
      return '';
    case NetworkTtsKind.minimax:
      return 'speech-2.8-turbo';
    case NetworkTtsKind.qwen:
      return 'qwen3-tts-flash';
    case NetworkTtsKind.groq:
      return 'canopylabs/orpheus-v1-english';
    case NetworkTtsKind.xai:
      return '';
    case NetworkTtsKind.elevenlabs:
      return 'eleven_multilingual_v2';
    case NetworkTtsKind.mimo:
      return 'mimo-v2.5-tts';
    case NetworkTtsKind.qwenAudio:
      return 'qwen-audio-3.0-tts-flash';
    case NetworkTtsKind.step:
      return 'stepaudio-2.5-tts';
    case NetworkTtsKind.fishAudio:
      return 's2.1-pro';
  }
}

String _defaultVoice(NetworkTtsKind k) {
  switch (k) {
    case NetworkTtsKind.openaiRealtime:
      return OpenAiRealtimeTtsOptions.defaultVoice;
    case NetworkTtsKind.openai:
      return 'alloy';
    case NetworkTtsKind.deepseek:
      return DeepSeekTtsOptions.defaultVoiceId;
    case NetworkTtsKind.volcengine:
      return VolcengineTtsModel.v3.defaultVoiceId;
    case NetworkTtsKind.gemini:
      return 'Kore';
    case NetworkTtsKind.azure:
      return 'zh-CN-XiaoxiaoNeural';
    case NetworkTtsKind.minimax:
      return 'female-shaonv';
    case NetworkTtsKind.qwen:
      return 'Cherry';
    case NetworkTtsKind.groq:
      return 'austin';
    case NetworkTtsKind.xai:
      return 'eve';
    case NetworkTtsKind.elevenlabs:
      return '';
    case NetworkTtsKind.mimo:
      return 'mimo_default';
    case NetworkTtsKind.qwenAudio:
      return 'longanhuan_v3.6';
    case NetworkTtsKind.step:
      return 'cixingnansheng';
    case NetworkTtsKind.fishAudio:
      return '';
  }
}

String _voiceLabelFor(NetworkTtsKind k, AppLocalizations l10n) {
  switch (k) {
    case NetworkTtsKind.deepseek:
    case NetworkTtsKind.openaiRealtime:
    case NetworkTtsKind.openai:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.gemini:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.azure:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.minimax:
      return l10n.ttsServicesFieldVoiceIdLabel;
    case NetworkTtsKind.qwen:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.groq:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.volcengine:
    case NetworkTtsKind.xai:
      return l10n.ttsServicesFieldVoiceIdLabel;
    case NetworkTtsKind.elevenlabs:
      return l10n.ttsServicesFieldVoiceIdLabel;
    case NetworkTtsKind.mimo:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.qwenAudio:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.step:
      return l10n.ttsServicesFieldVoiceLabel;
    case NetworkTtsKind.fishAudio:
      return l10n.ttsServicesFieldVoiceIdLabel;
  }
}

class _InputRow extends StatelessWidget {
  const _InputRow({
    required this.label,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.maxLines = 1,
    this.onChanged,
  });
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            obscureText: obscure,
            autocorrect: !obscure,
            enableSuggestions: !obscure,
            maxLines: obscure ? 1 : maxLines,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: hint,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
