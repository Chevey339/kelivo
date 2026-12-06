import 'dart:isolate';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'compression_checkpoint.dart';

import '../../models/compress_context_options.dart';
import '../../models/context_compression_task.dart';
import '../../models/token_usage.dart';
import '../../utils/token_estimator.dart';
import '../api/generation/model_request_attempts.dart';
import 'compression_planner.dart';

/// A chronological fold. Only the final, complete summary can be installed.
/// Every API attempt (including overflow retries) is recorded.
class CompressionEngine {
  const CompressionEngine();

  Future<({String summary, bool referenceUsed})> run({
    required ContextCompressionTask task,
    required CompressionRequest request,
    required List<String> materials,
    required String background,
    required void Function() check,
    required Future<void> Function() publish,
    int? summaryTokens,
  }) async {
    final planner = CompressionPlanner(
      request: request,
      summaryTokens: summaryTokens,
      materials: materials,
      background: background,
    );
    check();
    final identity = [
      request.model,
      request.modelRoute,
      request.resolvedTemplate.toJson(),
      request.locale,
      request.options.focus,
      request.options.includeAttachmentsAndTools,
      request.config.includeReference,
      request.config.includeInstructionInjections,
      background,
    ];
    late final signature = Isolate.run(_CompressionIdentity(identity).call);
    var prefix = const CompressionPrefix();
    var referenceUsed = false;
    var withoutThinking = false;
    final saved = task.checkpoint;
    if (saved != null) {
      final index = saved['index'];
      final offset = saved['offset'];
      var resumed = false;
      if (saved['config'] == await signature &&
          task.summary.isNotEmpty &&
          index is int &&
          offset is int &&
          index >= 0 &&
          index <= materials.length &&
          offset >= 0 &&
          (index == materials.length
              ? offset == 0
              : offset < materials[index].length || offset == 0)) {
        final seen = await prefix.through(materials, index, offset);
        if (seen.signature == saved['prefix']) {
          prefix = seen.prefix;
          planner.index = index;
          planner.offset = offset;
          planner.previousSummary = task.summary;
          referenceUsed = saved['referenceUsed'] == true;
          withoutThinking = saved['withoutThinking'] == true;
          if (saved['dropReference'] == true) planner.background = '';
          resumed = true;
        }
      }
      if (!resumed) task.resetProgress();
    }
    check();
    task.phase = CompressionPhase.summarizing;
    await publish();
    var adjustments = 0;
    Object? originalProbeError;
    while (planner.index < materials.length) {
      check();
      final segment = await Isolate.run(planner.next);
      check();
      task.requestAttempts++;
      TokenUsage? reported;
      try {
        final result = await ModelRequestAttempts.run(
          action: () =>
              (withoutThinking
              ? request.generateWithoutThinking ?? request.generate!
              : request.generate!)(
                segment.prompt,
                task.id,
                planner.outputTokens,
                (usage) =>
                    reported = (reported ?? const TokenUsage()).merge(usage),
              ),
          onAdditionalAttempt: () async {
            check();
            task.requestAttempts++;
            task.finishReasons.add(null);
            if (!(reported?.hasReportedTokens ?? false)) {
              task.unknownUsageAttempts++;
            }
            await publish();
            check();
          },
        );
        reported = result.totalUsage ?? result.usage ?? reported;
        task.finishReasons.add(result.finishReason);
        check();
        final reason = result.finishReason?.toLowerCase();
        if (const {
          'length',
          'max_tokens',
          'max_output_tokens',
          'max_token',
        }.contains(reason)) {
          if (adjustments < 2) {
            adjustments++;
            if (adjustments == 1 && planner.increaseOutput()) continue;
            if (!withoutThinking && request.generateWithoutThinking != null) {
              withoutThinking = true;
              continue;
            }
            planner.shortenSummary();
            continue;
          }
          if (segment.historyLength > 1 && planner.backOff(segment)) continue;
          throw StateError('compression_incomplete:$reason');
        }
        if (const {
          'content_filter',
          'refusal',
          'safety',
          'recitation',
          'cancelled',
          'incomplete',
          'blocked',
          'failed',
          'tool_use',
          'tool_calls',
          'function_call',
          'pause_turn',
          'malformed_response',
          'malformed_function_call',
          'unexpected_tool_call',
          'other',
        }.contains(reason)) {
          throw StateError('compression_incomplete:$reason');
        }
        final summary = result.text.trim();
        if (summary.isEmpty) throw StateError('empty_summary');
        adjustments = 0;
        originalProbeError = null;
        planner.accept(segment, summary);
        referenceUsed = referenceUsed || planner.hasReference;
        if (planner.index < materials.length || task.checkpoint != null) {
          final seen = await prefix.through(
            materials,
            planner.index,
            planner.offset,
          );
          final configSignature = await signature;
          check();
          prefix = seen.prefix;
          task.checkpoint = {
            'config': configSignature,
            'prefix': seen.signature,
            'index': planner.index,
            'offset': planner.offset,
            'referenceUsed': referenceUsed,
            'dropReference': !planner.hasReference,
            'withoutThinking': withoutThinking,
          };
        }
        task.summary = summary;
        task.completedParts++;
      } catch (error) {
        check();
        final limit = reportedContextLimit(error);
        if (limit != null) {
          // A bogus limit in a proxy error must not permanently change the model.
          if (plausibleReportedWindow(
            limit,
            estimateTokens(segment.prompt) + planner.outputTokens,
          )) {
            await request.onWindowReported?.call(limit);
          }
          if (planner.useWindow(limit)) continue;
        }
        final rejectedOutput = rejectedCompressionOutput(error);
        if (rejectedOutput != null &&
            planner.reduceOutput(rejectedOutput.limit)) {
          continue;
        }
        if (isCompressionCapacityError(error) && planner.backOff(segment)) {
          continue;
        }
        if (canProbeCompressionSize(error)) {
          originalProbeError ??= error;
          if (planner.probeSmaller(segment)) continue;
          throw originalProbeError;
        }
        rethrow;
      } finally {
        if (task.finishReasons.length < task.requestAttempts) {
          task.finishReasons.add(null);
        }
        if (reported?.hasReportedTokens ?? false) {
          task.usage = task.usage == null ? reported : task.usage! + reported!;
        } else {
          task.unknownUsageAttempts++;
        }
        await publish();
      }
    }
    task.totalParts = task.completedParts;
    return (summary: planner.previousSummary, referenceUsed: referenceUsed);
  }
}

class _CompressionIdentity {
  const _CompressionIdentity(this.values);
  final List<Object?> values;
  String call() => sha256.convert(utf8.encode(jsonEncode(values))).toString();
}
