String formatTokenCount(int tokens, {bool round = false}) {
  if (tokens < 1000) return '$tokens';
  if (tokens < 1000000) return '${_oneDecimal(tokens / 1000, round)}k';
  return '${_oneDecimal(tokens / 1000000, round)}M';
}

String _oneDecimal(double value, bool round) {
  final scaled = value * 10;
  final result = (round ? scaled.round() : scaled.truncate()) / 10;
  if (result == result.truncateToDouble()) {
    return '${result.toInt()}';
  }
  return result.toStringAsFixed(1);
}
