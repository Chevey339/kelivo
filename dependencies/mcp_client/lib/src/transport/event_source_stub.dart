import 'sse_parser.dart';

/// Abstract EventSource interface for cross-platform SSE support
abstract class EventSource {
  /// Whether the connection is active
  bool get isConnected;

  /// Get the HTTP response (if available)
  dynamic get response;

  /// Connect to an SSE endpoint
  Future<void> connect(
    String url, {
    Map<String, String>? headers,
    Function(String?)? onOpen,
    Function(dynamic)? onMessage,
    Function(dynamic)? onError,
    Function(String?)? onEndpoint,
    Function(SseEvent)? onEvent,
    Function()? onDone,
  });

  /// Close the connection
  void close();

  /// Factory constructor that throws an error
  factory EventSource({Object? securityContext}) =>
      throw UnsupportedError('EventSource is not supported on this platform');
}
