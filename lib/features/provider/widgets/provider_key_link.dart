import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../utils/url_launcher_ext.dart';

Widget? providerKeyLink(BuildContext context, ProviderConfig config) {
  final url = switch (config.id) {
    'OpenAI' => 'https://platform.openai.com/api-keys',
    'OpenRouter' => 'https://openrouter.ai/keys',
    'xindu' => 'https://xindu.xyz',
    _ => null,
  };
  if (url == null ||
      config.baseUrl != ProviderConfig.defaultsFor(config.id).baseUrl) {
    return null;
  }
  return Align(
    alignment: AlignmentDirectional.centerStart,
    child: IosTextButton(
      icon: LucideIcons.externalLink,
      label: url,
      fontSize: 13,
      mainAxisAlignment: MainAxisAlignment.start,
      onPressed: () => context.openUrl(url),
    ),
  );
}
