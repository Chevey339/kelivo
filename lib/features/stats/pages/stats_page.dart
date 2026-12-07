import '../../../core/services/media/media_generation_cost.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/database/usage_ledger_repository.dart';
import '../../../core/models/usage_event.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/services/usage/usage_recorder.dart';
import '../../../core/utils/model_cost.dart';
import '../../../desktop/model_spec_edit_dialog.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../utils/platform_utils.dart';
import '../../model/pages/model_spec_edit_page.dart';
import '../models/stats_models.dart';
import '../services/stats_aggregation_service.dart';
import '../widgets/stats_currency_form.dart';
import '../widgets/stats_labels.dart';
import '../widgets/stats_overview.dart';
import '../widgets/stats_range_picker.dart';
import '../widgets/stats_requests_view.dart';
import '../widgets/stats_section_card.dart';
import '../widgets/stats_segmented.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, this.snapshotOverride, this.showAppBar = true});

  /// Draws this snapshot instead of reading the ledger.
  final StatsSnapshot? snapshotOverride;
  final bool showAppBar;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late StatsDateRange _range;
  StatsDimension _dimension = StatsDimension.provider;
  StatsMetric? _metric;
  StatsHeatMetric _heatMetric = StatsHeatMetric.messages;
  bool _showRequests = false;

  StatsSnapshot? _snapshot;
  bool _loading = false;
  int _loadId = 0;
  UsageCurrency? _currency;

  bool get _live => widget.snapshotOverride == null;

  @override
  void initState() {
    super.initState();
    _range =
        widget.snapshotOverride?.range ??
        StatsDateRange.of(StatsDateRangePreset.last7Days, DateTime.now());
    if (_live) UsageRecorder.instance.revision.addListener(_reload);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_live) return;
    // Costs are stored per currency, so a new display currency is a new read.
    final currency = context.watch<SettingsProvider>().usageCurrency;
    if (!identical(currency, _currency)) {
      _currency = currency;
      _reload();
    }
  }

  @override
  void dispose() {
    if (_live) UsageRecorder.instance.revision.removeListener(_reload);
    super.dispose();
  }

  UsagePriceLookup _priceLookup(SettingsProvider settings) =>
      (providerId, modelId) {
        final config = settings.providerConfigs[providerId];
        if (config == null || modelId.isEmpty) return null;
        return resolveUsagePrice(
          ModelSpecResolver.instance.spec(config, modelId).pricing,
          claude: config.kind == ProviderKind.claude,
          priceRate: config.priceRate,
          topUpRate: config.topUpRate,
          topUpCurrency: config.topUpCurrency,
          currency: settings.usageCurrency,
        );
      };

  Future<void> _reload() async {
    if (!mounted) return;
    final loadId = ++_loadId;
    final now = DateTime.now();
    final range = _range;
    final settings = context.read<SettingsProvider>();
    final currency = settings.usageCurrency;
    final chat = context.read<ChatService>();
    setState(() => _loading = true);
    try {
      final ledger = await chat.usageLedger();
      await ledger.priceBackfillOnce(_priceLookup(settings));
      final previous = range.previous;
      final stats = await ledger.queryStats(
        dayStart: range.start == null ? null : usageLocalDay(range.start!),
        dayEnd: range.end == null ? null : usageLocalDay(range.end!),
        previousDayStart: previous == null
            ? null
            : usageLocalDay(previous.start),
        previousDayEnd: previous == null ? null : usageLocalDay(previous.end),
        heatmapStart: StatsDateRange.addCalendarDays(
          StatsDateRange.normalizeDate(now),
          -364,
        ),
        currency: currency,
      );
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _snapshot = StatsAggregationService.buildSnapshot(
          now: now,
          range: range,
          currency: currency,
          stats: stats,
        );
        _loading = false;
      });
    } catch (_) {
      if (!mounted || loadId != _loadId) return;
      setState(() => _loading = false);
    }
  }

  void _setRange(StatsDateRange range) {
    setState(() => _range = range);
    if (_live) _reload();
  }

  void _setPreset(StatsDateRangePreset preset) {
    if (preset == StatsDateRangePreset.custom) {
      _pickCustomRange();
      return;
    }
    _setRange(StatsDateRange.of(preset, DateTime.now()));
  }

  Future<void> _pickCustomRange() async {
    final end = StatsDateRange.normalizeDate(DateTime.now());
    final selected = await showStatsRangePicker(
      context,
      initialRange: DateTimeRange(
        start: _range.start ?? StatsDateRange.addCalendarDays(end, -29),
        end: _range.end ?? end,
      ),
      firstDate: DateTime(2000),
      lastDate: end,
    );
    if (selected == null || !mounted) return;
    _setRange(StatsDateRange.custom(selected.start, selected.end));
  }

  /// Reprices the visible range, or with [missingOf] gives that model's
  /// unpriced requests of any date the price it has now.
  Future<void> _reprice({(String, String)? missingOf}) async {
    final settings = context.read<SettingsProvider>();
    final ledger = await context.read<ChatService>().usageLedger();
    final all = missingOf != null;
    await ledger.reprice(
      dayStart: all || _range.start == null
          ? null
          : usageLocalDay(_range.start!),
      dayEnd: all || _range.end == null ? null : usageLocalDay(_range.end!),
      priceOf: _priceLookup(settings),
      mediaCostOf: (provider, model, usage) {
        final config = settings.providerConfigs[provider];
        return config == null
            ? null
            : mediaGenerationCost(config, model, usage, settings.usageCurrency);
      },
      onlyMissing: all,
      model: missingOf,
    );
    await _reload();
  }

  Future<void> _confirmReprice() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showAdaptiveForm<bool>(
      context,
      desktop: PlatformUtils.isDesktopTarget,
      builder: (context) => AdaptiveForm(
        desktop: PlatformUtils.isDesktopTarget,
        title: l10n.statsPageReprice,
        actions: FormSheetActions(
          cancelLabel: l10n.statsPageCustomRangeCancel,
          confirmLabel: l10n.statsPageCustomRangeApply,
          onCancel: () => Navigator.of(context).pop(false),
          onConfirm: () => Navigator.of(context).pop(true),
        ),
        children: [
          Text(
            l10n.statsPageRepriceBody,
            style: statsSubStyle(context, size: 13),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _reprice();
  }

  Future<void> _setPrice(StatsModelRow model) async {
    // The platform decides, not the width: a narrow desktop window still
    // edits in a dialog.
    final saved = PlatformUtils.isDesktopTarget
        ? await showDesktopModelSpecEditDialog(
            context,
            providerKey: model.providerId,
            modelKey: model.modelId,
            openPricing: true,
          )
        : await showModelSpecEditPage(
            context,
            providerKey: model.providerId,
            modelKey: model.modelId,
            openPricing: true,
          );
    // Requests recorded before the model had a price take it now.
    if (saved == true && mounted) {
      await _reprice(missingOf: (model.providerId, model.modelId));
    }
  }

  StatsLabels _labels(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final providers = context.watch<SettingsProvider>().providerConfigs;
    final assistants = _live
        ? context.watch<AssistantProvider>().assistants
        : const [];
    return StatsLabels(
      l10n: l10n,
      providerNames: {
        for (final entry in providers.entries) entry.key: entry.value.name,
      },
      assistantNames: {
        for (final assistant in assistants)
          assistant.id: assistant.name.trim().isEmpty
              ? l10n.statsPageUnknownAssistant
              : assistant.name.trim(),
      },
      modelName: (providerId, modelId) {
        final config = providers[providerId];
        if (config == null) return null;
        return ModelSpecResolver.instance
            .resolve(config, modelId)
            .override
            .displayName;
      },
    );
  }

  String _presetLabel(AppLocalizations l10n, StatsDateRangePreset preset) =>
      switch (preset) {
        StatsDateRangePreset.today => l10n.statsPageRangeToday,
        StatsDateRangePreset.last7Days => l10n.statsPageRangeLast7Days,
        StatsDateRangePreset.last30Days => l10n.statsPageRangeLast30Days,
        StatsDateRangePreset.thisMonth => l10n.statsPageRangeThisMonth,
        StatsDateRangePreset.allTime => l10n.statsPageRangeAllTime,
        StatsDateRangePreset.custom => l10n.statsPageRangeCustom,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final snapshot = widget.snapshotOverride ?? _snapshot;
    final labels = _labels(context);
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 820;
        final tabs = StatsSegmented<bool>(
          values: const [false, true],
          selected: _showRequests,
          labelOf: (requests) =>
              requests ? l10n.statsPageTabRequests : l10n.statsPageTabOverview,
          onChanged: (requests) => setState(() => _showRequests = requests),
          expand: compact,
        );
        final ranges = StatsSegmented<StatsDateRangePreset>(
          // A narrow page picks a custom range from its app bar, if it has one.
          values: [
            for (final preset in StatsDateRangePreset.values)
              if (!compact ||
                  !widget.showAppBar ||
                  preset != StatsDateRangePreset.custom)
                preset,
          ],
          selected: _range.preset,
          allowReselect: _range.preset == StatsDateRangePreset.custom,
          labelOf: (preset) => _presetLabel(l10n, preset),
          iconOf: (preset) =>
              preset == StatsDateRangePreset.custom ? Lucide.Calendar : null,
          onChanged: _setPreset,
          fitLabels: compact,
        );
        final header = Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                ranges,
                const SizedBox(height: 8),
                tabs,
              ] else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [tabs, ranges],
                ),
              SizedBox(
                height: 2,
                child: _live && _loading && snapshot != null
                    ? LinearProgressIndicator(
                        minHeight: 2,
                        semanticsLabel: l10n.settingsPageCalculating,
                      )
                    : null,
              ),
            ],
          ),
        );
        if (snapshot == null) {
          return ListView(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 24,
              12,
              compact ? 16 : 24,
              24,
            ),
            children: [
              header,
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ],
          );
        }
        if (_showRequests && _live) {
          return StatsRequestsView(
            range: _range,
            revision: _loadId,
            labels: labels,
            // The table needs room for nine columns.
            compact: constraints.maxWidth < 960,
            header: header,
            load: (after, limit) async {
              final ledger = await context.read<ChatService>().usageLedger();
              return ledger.queryRequests(
                dayStart: _range.start == null
                    ? null
                    : usageLocalDay(_range.start!),
                dayEnd: _range.end == null ? null : usageLocalDay(_range.end!),
                after: after,
                limit: limit,
              );
            },
          );
        }
        final metric = _metric ?? snapshot.totals.defaultMetric;
        return StatsOverview(
          snapshot: snapshot,
          now: DateTime.now(),
          labels: labels,
          compact: compact,
          header: header,
          dimension: _dimension,
          onDimensionChanged: (value) => setState(() => _dimension = value),
          metric: metric,
          onMetricChanged: (value) => setState(() => _metric = value),
          heatMetric: _heatMetric,
          onHeatMetricChanged: (value) => setState(() => _heatMetric = value),
          selectedDay: _range.start == _range.end ? _range.start : null,
          onDaySelected: (day) => _setRange(StatsDateRange.custom(day, day)),
          showQuota: _live,
          assistants: _live
              ? {
                  for (final assistant
                      in context.watch<AssistantProvider>().assistants)
                    assistant.id: assistant,
                }
              : const {},
          onSetPrice: _setPrice,
          onReprice: _live ? _confirmReprice : null,
          onCurrency: _live ? () => showStatsCurrencyForm(context) : null,
        );
      },
    );

    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: IosIconButton(
            icon: Lucide.backArrow(context),
            minSize: 44,
            size: 22,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.statsPageTitle),
        actions: [
          IosIconButton(
            icon: Lucide.Calendar,
            minSize: 44,
            size: 20,
            tooltip: l10n.statsPageRangeCustom,
            onTap: _pickCustomRange,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body,
    );
  }
}
