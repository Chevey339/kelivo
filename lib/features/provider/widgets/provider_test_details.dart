import 'package:flutter/material.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../l10n/app_localizations.dart';
import '../utils/provider_test_failure.dart';

/// The provider-scoped picker and connection tests support chat and embeddings.
Iterable<String> connectionTestModels(ProviderConfig config) {
  if (!config.enabled) return const [];
  return config.enabledModels.where((id) {
    final type = ModelSpecResolver.instance.spec(config, id).type;
    return type == ModelType.chat || type == ModelType.embedding;
  });
}

class ProviderTestDetails extends StatelessWidget {
  const ProviderTestDetails({
    super.key,
    required this.requestUrl,
    required this.baseUrl,
    this.failure,
    this.inline = false,
  });
  final bool inline;
  final String requestUrl;
  final String baseUrl;
  final ProviderTestFailure? failure;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(baseUrl);
    final requestUri = Uri.tryParse(requestUrl);
    final suggestVersion =
        failure?.statusCode == 404 &&
        uri != null &&
        requestUri != null &&
        !RegExp(r'/v\d').hasMatch(requestUri.path);
    final suggestion = uri
        ?.replace(path: '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/v1')
        .toString();
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final label = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: cs.onSurface,
    );
    final text = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Menlo', 'Consolas'],
      fontSize: 11,
      height: 17 / 11,
      color: cs.onSurfaceVariant,
    );
    return Padding(
      padding: EdgeInsets.only(top: inline ? 0 : 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (inline) ...[
            Text(l10n.providerDetailPageRequestUrlLabel, style: label),
            const SizedBox(height: 2),
            Text('POST $requestUrl', style: text),
          ] else
            Text(
              requestUrl,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          if (suggestVersion)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                AppLocalizations.of(
                  context,
                )!.providerDetailPageTestHintMissingVersion(suggestion!),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          if (inline && failure != null) ...[
            const SizedBox(height: 8),
            Text(l10n.providerDetailResponse, style: label),
            const SizedBox(height: 2),
            SelectableText(failure!.detail ?? failure!.summary, style: text),
          ] else if (failure?.detail != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 100),
                child: SingleChildScrollView(
                  child: Text(
                    failure!.detail!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
