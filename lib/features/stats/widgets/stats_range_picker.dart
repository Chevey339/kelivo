import '../../../utils/platform_utils.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_date_picker.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import '../models/stats_models.dart';

Future<DateTimeRange?> showStatsRangePicker(
  BuildContext context, {
  required DateTimeRange initialRange,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  // A desktop window never gets a bottom sheet, however narrow it is.
  final isDesktopWidth =
      PlatformUtils.isDesktopTarget || MediaQuery.sizeOf(context).width >= 720;
  if (isDesktopWidth) {
    return showDialog<DateTimeRange>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        backgroundColor: Colors.transparent,
        child: _CustomRangeSheet(
          initialRange: initialRange,
          firstDate: firstDate,
          lastDate: lastDate,
          desktop: true,
        ),
      ),
    );
  }
  return showModalBottomSheet<DateTimeRange>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _CustomRangeSheet(
      initialRange: initialRange,
      firstDate: firstDate,
      lastDate: lastDate,
    ),
  );
}

class _CustomRangeSheet extends StatefulWidget {
  const _CustomRangeSheet({
    required this.initialRange,
    required this.firstDate,
    required this.lastDate,
    this.desktop = false,
  });

  final DateTimeRange initialRange;
  final DateTime firstDate;
  final DateTime lastDate;
  final bool desktop;

  @override
  State<_CustomRangeSheet> createState() => _CustomRangeSheetState();
}

class _CustomRangeSheetState extends State<_CustomRangeSheet> {
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    _start = StatsDateRange.normalizeDate(widget.initialRange.start);
    _end = StatsDateRange.normalizeDate(widget.initialRange.end);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final content = Container(
      width: widget.desktop ? 420 : double.infinity,
      margin: widget.desktop
          ? EdgeInsets.zero
          : EdgeInsets.only(left: 12, right: 12, bottom: 12 + bottomInset),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(widget.desktop ? 18 : 22),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.statsPageCustomRangeTitle,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.92),
                    fontSize: 15,
                    fontWeight: AppFontWeights.emphasis,
                  ),
                ),
              ),
              IosIconButton(
                icon: Lucide.X,
                size: 18,
                padding: const EdgeInsets.all(7),
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _DateField(
                  label: l10n.statsPageCustomRangeStart,
                  date: _start,
                  onTap: () => _pickDate(start: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DateField(
                  label: l10n.statsPageCustomRangeEnd,
                  date: _end,
                  onTap: () => _pickDate(start: false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: IosCardPress(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(13),
                  baseColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.08 : 0.09,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Center(
                    child: Text(
                      l10n.statsPageCustomRangeCancel,
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.74),
                        fontSize: 13,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: IosCardPress(
                  onTap: () => Navigator.of(
                    context,
                  ).pop(DateTimeRange(start: _start, end: _end)),
                  borderRadius: BorderRadius.circular(13),
                  baseColor: cs.onSurface.withValues(
                    alpha: isDark ? 0.16 : 0.14,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Center(
                    child: Text(
                      l10n.statsPageCustomRangeApply,
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: 0.9),
                        fontSize: 13,
                        fontWeight: AppFontWeights.heavy,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (widget.desktop) return content;
    return SafeArea(top: false, child: content);
  }

  Future<void> _pickDate({required bool start}) async {
    final initial = start ? _start : _end;
    final selected = await showIosDatePicker(
      context,
      firstDate: widget.firstDate,
      lastDate: widget.lastDate,
      initialDate: initial,
    );
    if (selected == null) return;
    final date = StatsDateRange.normalizeDate(selected);
    setState(() {
      if (start) {
        _start = date;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = date;
        if (_start.isAfter(_end)) _start = _end;
      }
    });
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IosCardPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      baseColor: cs.onSurface.withValues(alpha: isDark ? 0.07 : 0.06),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.52),
              fontSize: 11,
              fontWeight: AppFontWeights.semibold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            DateFormat('yyyy-MM-dd').format(date),
            style: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.9),
              fontSize: 13,
              fontWeight: AppFontWeights.emphasis,
            ),
          ),
        ],
      ),
    );
  }
}
