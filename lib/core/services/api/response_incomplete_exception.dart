import 'dart:io';

/// A response that stopped before completion, not a transport
/// failure. Its final usage and partial output must be consumed before throwing.
class ResponseIncompleteException extends HttpException {
  ResponseIncompleteException({required this.reason, this.inputTokens})
    : super('Provider error: response incomplete ($reason)');

  final String reason;
  // From this response's usage, never the sum of a turn's tool requests.
  final int? inputTokens;
}

/// A local stop can follow real side effects. It shares the no-retry policy
/// of incomplete responses, and never includes raw tool input in the error.
final class ToolCallInterruption extends ResponseIncompleteException {
  ToolCallInterruption.invalidArguments()
    : super(reason: 'invalid or incomplete tool arguments');
  ToolCallInterruption.repeated()
    : super(reason: 'too many identical tool calls in a row');
}
