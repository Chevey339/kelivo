import '../models/stats_models.dart';
import 'package:intl/intl.dart';

String statsCurrencySymbol(String currency) => switch (currency) {
  'USD' => r'$',
  'CNY' => '¥',
  _ => '$currency ',
};

/// A cost in millionths of [currency], to the cent. An amount too small to
/// show still reads as spent.
String formatStatsCost(int micros, String currency) {
  final symbol = statsCurrencySymbol(currency);
  if (micros > 0 && micros < 5000) return '<${symbol}0.01';
  return '$symbol${NumberFormat('#,##0.00').format(micros / 1000000)}';
}

String formatStatsTokens(num value) {
  if (value >= 1000000000) return '${(value / 1000000000).toStringAsFixed(2)}B';
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 10000) return '${(value / 1000).round()}K';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
  return value.round().toString();
}

String formatStatsCount(num value) =>
    NumberFormat.decimalPattern().format(value.round());

String formatStatsPercent(double ratio) {
  if (ratio <= 0) return '0%';
  if (ratio < 0.01) return '<1%';
  return '${(ratio * 100).toStringAsFixed(ratio < 0.1 ? 1 : 0)}%';
}

/// An axis tick: the same units as the values, without trailing zeros.
String formatStatsAxis(num value, String Function(num value) format) =>
    format(value).replaceFirstMapped(RegExp(r'\.0+(?=\D*$)'), (_) => '');

/// A breakdown value in its own unit.
String formatStatsMetric(num value, StatsMetric metric, String currency) =>
    switch (metric) {
      StatsMetric.cost => formatStatsCost(value.round(), currency),
      StatsMetric.tokens => formatStatsTokens(value),
      StatsMetric.requests => formatStatsCount(value),
    };

String formatMediaSeconds(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(1);
