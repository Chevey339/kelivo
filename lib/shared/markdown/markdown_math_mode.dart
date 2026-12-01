import 'package:markstream/markstream_core.dart' show ParserOptions;

enum MarkdownMathMode {
  enabled(ParserOptions()),
  withoutInlineDollars(ParserOptions(dollarInlineMath: false)),
  disabled(ParserOptions(inlineMath: false, mathBlocks: false));

  const MarkdownMathMode(this.options);
  final ParserOptions options;
}
