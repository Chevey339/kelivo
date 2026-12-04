import 'dart:convert';
import 'dart:math' as math;

import '../providers/settings_provider.dart' show ProviderKind;

/// Extra tokens charged per tool beyond [jsonEncode] of the tools list.
/// Covers provider envelope fields (`type` / `function` wrappers) that the
/// serialized maps often omit or under-count.
const int kToolDefinitionOverheadTokens = 8;

const int _unknownImageTokens = 1000;

/// Four UTF-8 bytes per token, rounded up, as in the Codex text estimator.
/// Count scalars in place so a large attachment needs no encoded byte buffer.
int estimateTokens(String text) =>
    estimateTokensFromBytes(utf8ByteLength(text));

int estimateTokensFromBytes(int bytes) => (bytes + 3) ~/ 4;

int utf8ByteLength(String text) {
  var bytes = 0;
  for (final rune in text.runes) {
    bytes += switch (rune) {
      <= 0x7F => 1,
      <= 0x7FF => 2,
      <= 0xFFFF => 3,
      _ => 4,
    };
  }
  return bytes;
}

/// Count a streamed text as a single string, including surrogate pairs split
/// across two deltas. Rounding is applied once, at the point of use.
class TokenTextSize {
  int _bytes = 0;
  bool _endsWithHighSurrogate = false;

  int get bytes => _bytes;
  int get tokens => estimateTokensFromBytes(_bytes);

  void add(String text) {
    if (text.isEmpty) return;
    _bytes += utf8ByteLength(text);
    final first = text.codeUnitAt(0);
    if (_endsWithHighSurrogate && first >= 0xdc00 && first <= 0xdfff) {
      // The two unmatched halves were priced at three bytes each, the pair at four.
      _bytes -= 2;
    }
    final last = text.codeUnitAt(text.length - 1);
    _endsWithHighSurrogate = last >= 0xd800 && last <= 0xdbff;
  }
}

int estimateImageTokens(ProviderKind kind, {int? width, int? height}) {
  if (width == null || height == null || width <= 0 || height <= 0) {
    return _unknownImageTokens;
  }
  return switch (kind) {
    // OpenAI high-detail: fit 2048×2048, shortest side → 768, 170/512px tile + 85.
    // https://platform.openai.com/docs/guides/images-vision
    ProviderKind.openai => _openaiHighDetailImageTokens(width, height),
    // Claude: (w×h)/750 after long-edge ≤ 1568, cap ~1600 visual tokens.
    // https://docs.anthropic.com/en/docs/build-with-claude/vision
    ProviderKind.claude => _claudeImageTokens(width, height),
    // Gemini: 258 if both sides ≤ 384px; else 258 per 768×768 tile after crop.
    // https://ai.google.dev/gemini-api/docs/image-understanding
    ProviderKind.google => _geminiImageTokens(width, height),
  };
}

int estimateToolsTokens(List<Map<String, dynamic>> tools) {
  if (tools.isEmpty) return 0;
  return estimateTokens(jsonEncode(tools)) +
      tools.length * kToolDefinitionOverheadTokens;
}

int _openaiHighDetailImageTokens(int width, int height) {
  var w = width;
  var h = height;
  final longSide = math.max(w, h);
  if (longSide > 2048) {
    final scale = 2048 / longSide;
    w = (w * scale).round();
    h = (h * scale).round();
  }
  final shortSide = math.min(w, h);
  if (shortSide > 768) {
    final scale = 768 / shortSide;
    w = (w * scale).round();
    h = (h * scale).round();
  }
  final tiles = (w / 512).ceil() * (h / 512).ceil();
  return 170 * tiles + 85;
}

int _claudeImageTokens(int width, int height) {
  var w = width;
  var h = height;
  final longSide = math.max(w, h);
  if (longSide > 1568) {
    final scale = 1568 / longSide;
    w = (w * scale).round();
    h = (h * scale).round();
  }
  final tokens = ((w * h) / 750).round();
  return tokens > 1600 ? 1600 : tokens;
}

int _geminiImageTokens(int width, int height) {
  if (width <= 384 && height <= 384) return 258;
  var crop = (math.min(width, height) / 1.5).floor();
  if (crop < 256) crop = 256;
  if (crop > 768) crop = 768;
  final tiles = (width / crop).ceil() * (height / crop).ceil();
  return tiles * 258;
}
