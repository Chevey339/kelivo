import '../../models/media_creation.dart';
import '../../models/model_spec.dart';
import '../../providers/settings_provider.dart';
import '../model_spec/model_spec_resolver.dart';
import '../model_spec/model_list_metadata_cache.dart';
import '../api/chat_api_helpers.dart' show customBody;
import '../custom_request_merger.dart';
import 'adapters/gemini_images.dart';
import 'adapters/openai_images.dart';
import 'media_adapter_resolver.dart';
import 'media_request.dart';

class MediaModelChoice {
  const MediaModelChoice(this.provider, this.spec, this.capabilities);

  final ProviderConfig provider;
  final ModelSpec spec;
  final MediaCapabilities capabilities;

  String get key => '${provider.id}::${spec.id}';
}

typedef ImageFormats = ({
  List<String> choices,
  String? selected,
  String? output,
});

ImageFormats resolveImageFormats(
  MediaModelChoice choice,
  Map<String, dynamic> draft, {
  required bool hasReferences,
  Map<String, dynamic>? extra,
}) {
  final caps = choice.capabilities;
  // Match the precedence of the outgoing request, including nested Gemini overrides.
  final body = customBody(choice.provider, choice.spec.id);
  final overrides = MediaAdapterResolver.overrides(
    choice.provider,
    choice.spec.id,
  );
  final settings = {
    if (caps.supportsTransparent) 'background': draft['background'],
    ...body,
    ...overrides.extra,
    ...?extra,
  };
  if (caps.formats.isNotEmpty &&
      settings.containsKey('generationConfig') &&
      const MediaAdapterResolver().resolve(
            choice.provider,
            MediaMode.image,
            modelId: choice.spec.id,
          )
          is GeminiImagesAdapter) {
    final merged = <String, dynamic>{
      if (caps.supportsTransparent)
        'generationConfig': {
          'imageConfig': {'background': draft['background']},
        },
    };
    CustomRequestMerger.applyBody(merged, body);
    CustomRequestMerger.applyBody(
      merged,
      overrides.requestExtra(extra ?? const {}),
    );
    settings['background'] = GeminiImagesAdapter.imageBackground(
      merged['generationConfig'],
    );
  }
  final choices = caps.formatsFor(
    editing: caps.usesReferenceImages && hasReferences,
    transparent: settings['background'] == 'transparent',
  );
  final format = draft['format'];
  final selected = format is String && choices.contains(format) ? format : null;
  settings.putIfAbsent('output_format', () => selected);
  return (
    choices: choices,
    selected: selected,
    output: OpenAiImagesAdapter.outputFormat(settings),
  );
}

MediaModelChoice? resolveMediaModel(
  ProviderConfig provider,
  String id,
  MediaMode mode, {
  MediaAdapterResolver resolver = const MediaAdapterResolver(),
  ModelSpec? resolvedSpec,
}) {
  if (!provider.enabled ||
      !provider.enabledModels.contains(id) ||
      provider.isOAuth && provider.oauthCredentials?.requiresLogin != false) {
    return null;
  }
  final spec = resolvedSpec ?? ModelSpecResolver.instance.spec(provider, id);
  final eligible = switch (mode) {
    MediaMode.video =>
      spec.type == ModelType.video ||
          spec.type == ModelType.chat &&
              _hasSeparateVideoEndpoint(provider, spec),
    MediaMode.image =>
      spec.type == ModelType.image ||
          spec.type == ModelType.chat && spec.output.contains(Modality.image),
  };
  if (!eligible) return null;
  final capabilities = resolver.capabilities(provider, mode, id);
  return capabilities == null
      ? null
      : MediaModelChoice(provider, spec, capabilities);
}

bool _hasSeparateVideoEndpoint(ProviderConfig provider, ModelSpec spec) {
  final metadata = ModelListMetadataCache.instance.lookup(
    provider,
    spec.upstreamId,
  );
  // A video returned by a language API does not imply a video jobs endpoint.
  return metadata?.openRouterMedia?.mode == MediaMode.video ||
      metadata?.catalogOutputs?.video == true &&
          MediaAdapterResolver.overrides(provider, spec.id).protocol.mode ==
              MediaMode.video;
}

MediaModelChoice? resolveDefaultImageModel(SettingsProvider settings) {
  final selection = settings.creationModel(CreationModelSlot.image);
  if (selection == null) return null;
  final provider = settings.providerConfigs[selection.providerKey];
  if (provider == null) return null;
  return resolveMediaModel(provider, selection.modelId, MediaMode.image);
}

({ProviderConfig provider, ModelSpec spec})? resolvePromptEnhancementModel(
  SettingsProvider settings,
) {
  final selected = settings.creationModel(CreationModelSlot.promptEnhance);
  if (selected == null) return null;
  final provider = settings.providerConfigs[selected.providerKey];
  if (provider == null ||
      !provider.enabled ||
      !provider.enabledModels.contains(selected.modelId) ||
      provider.isOAuth && provider.oauthCredentials?.requiresLogin != false) {
    return null;
  }
  final spec = ModelSpecResolver.instance.spec(provider, selected.modelId);
  return spec.type == ModelType.chat ? (provider: provider, spec: spec) : null;
}
