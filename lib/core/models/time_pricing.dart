import 'package:flutter/foundation.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// An overnight period belongs to the weekdays on which it starts.
/// Minutes are local wall time, inclusive at the start, exclusive at the end.
@immutable
final class PricePeriod {
  PricePeriod({
    required this.start,
    required this.end,
    required Set<int> weekdays,
    required this.factor,
  }) : weekdays = Set.unmodifiable(weekdays);

  final int start, end;
  final Set<int> weekdays;
  final double factor;

  bool get overnight => end < start;

  String get factorText => factor.toString().replaceFirst(RegExp(r'\.0$'), '');
  String get multiplier => '×$factorText';
  String get label => '${formatTime(start)}–${formatTime(end)} $multiplier';

  static String formatTime(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

  bool contains(int day, int minute) {
    if (!overnight) {
      return minute >= start && minute < end && weekdays.contains(day);
    }
    return (minute >= start && weekdays.contains(day)) ||
        (minute < end && weekdays.contains(day == 1 ? 7 : day - 1));
  }

  // Two weekly intervals overlap iff one contains the start of the other.
  bool overlaps(PricePeriod other) =>
      weekdays.any((d) => other.contains(d, start)) ||
      other.weekdays.any((d) => contains(d, other.start));

  Map<String, dynamic> toJson() => {
    'start': start,
    'end': end,
    'weekdays': weekdays.toList()..sort(),
    'factor': factor,
  };

  static PricePeriod? parse(Object? raw) {
    if (raw
        case {
          'start': int start,
          'end': int end,
          'weekdays': List days,
          'factor': num factor,
        }
        when start >= 0 &&
            start < 1440 &&
            end >= 0 &&
            end < 1440 &&
            start != end &&
            days.isNotEmpty &&
            days.every((d) => d is int && d >= 1 && d <= 7) &&
            factor.isFinite &&
            factor >= 0) {
      return PricePeriod(
        start: start,
        end: end,
        weekdays: days.cast<int>().toSet(),
        factor: factor.toDouble(),
      );
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is PricePeriod &&
      other.start == start &&
      other.end == end &&
      other.factor == factor &&
      setEquals(other.weekdays, weekdays);

  @override
  int get hashCode =>
      Object.hash(start, end, factor, Object.hashAllUnordered(weekdays));
}

@immutable
final class TimePricing {
  TimePricing({
    this.enabled = false,
    this.zone = '',
    List<PricePeriod> periods = const [],
    Set<int> excluded = const {},
  }) : periods = List.unmodifiable(periods),
       excluded = Set.unmodifiable(excluded);

  final bool enabled;

  /// Empty follows the device. Other values are IANA names, not UTC offsets.
  final String zone;
  final List<PricePeriod> periods;

  /// Calendar dates (yyyymmdd) in the billing zone.
  final Set<int> excluded;

  bool get active => enabled && periods.isNotEmpty;

  TimePricing copyWith({
    bool? enabled,
    String? zone,
    List<PricePeriod>? periods,
    Set<int>? excluded,
  }) => TimePricing(
    enabled: enabled ?? this.enabled,
    zone: zone ?? this.zone,
    periods: periods ?? this.periods,
    excluded: excluded ?? this.excluded,
  );

  // Do not load the IANA database on startup for the default, untimed case.
  static Map<String, tz.Location> get locations {
    if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
    return tz.timeZoneDatabase.locations;
  }

  static int dateKey(DateTime date) =>
      date.year * 10000 + date.month * 100 + date.day;

  DateTime localTime(DateTime instant) => zone.isEmpty
      ? DateTime.fromMicrosecondsSinceEpoch(instant.microsecondsSinceEpoch)
      : tz.TZDateTime.from(instant, locations[zone]!);

  DateTime at(DateTime day, int minute) => zone.isEmpty
      ? DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60)
      : tz.TZDateTime(
          locations[zone]!,
          day.year,
          day.month,
          day.day,
          minute ~/ 60,
          minute % 60,
        );

  PricePeriod? match(DateTime instant) {
    if (!active) return null;
    final t = localTime(instant);
    if (excluded.contains(dateKey(t))) return null;
    final minute = t.hour * 60 + t.minute;
    for (final p in periods) {
      if (p.contains(t.weekday, minute)) return p;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    if (zone.isNotEmpty) 'zone': zone,
    'periods': [for (final p in periods) p.toJson()],
    if (excluded.isNotEmpty) 'excluded': excluded.toList()..sort(),
  };

  static TimePricing? parse(Object? raw) {
    if (raw is! Map || raw['periods'] is! List) return null;
    final zone = raw['zone'] ?? '';
    if (zone is! String || (zone.isNotEmpty && !locations.containsKey(zone))) {
      return null;
    }
    final periods = <PricePeriod>[];
    for (final item in raw['periods'] as List) {
      final period = PricePeriod.parse(item);
      if (period == null || periods.any(period.overlaps)) return null;
      periods.add(period);
    }
    final excluded = raw['excluded'];
    return TimePricing(
      enabled: raw['enabled'] == true && periods.isNotEmpty,
      zone: zone,
      periods: periods,
      excluded: excluded is List
          ? excluded
                .whereType<int>()
                .where((d) => d >= 10101 && d <= 99991231)
                .toSet()
          : const {},
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TimePricing &&
      enabled == other.enabled &&
      zone == other.zone &&
      listEquals(periods, other.periods) &&
      setEquals(excluded, other.excluded);

  @override
  int get hashCode => Object.hash(
    enabled,
    zone,
    Object.hashAll(periods),
    Object.hashAllUnordered(excluded),
  );
}
