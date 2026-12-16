import 'package:flutter/widgets.dart';

/// Applies the message scale to the whole chat subtree. A fixed code size
/// cancels only this scale, leaving system accessibility scaling intact.
class ChatTextScale extends InheritedWidget {
  ChatTextScale({
    super.key,
    required MediaQueryData media,
    required double chatFontScale,
    required double? codeFontSize,
    required Widget child,
  }) : codeFontSize = codeFontSize == null
           ? null
           : codeFontSize / chatFontScale,
       super(
         child: MediaQuery(
           data: media.copyWith(
             textScaler: TextScaler.linear(
               media.textScaler.scale(1) * chatFontScale,
             ),
           ),
           child: child,
         ),
       );

  final double? codeFontSize;

  static double? codeFontSizeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChatTextScale>()?.codeFontSize;

  @override
  bool updateShouldNotify(ChatTextScale oldWidget) =>
      codeFontSize != oldWidget.codeFontSize;
}
