import 'package:flutter/material.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/section_card.dart';
import '../utils/provider_url_editor.dart';
import 'provider_base_url_field.dart';
import 'provider_input_row.dart';

/// Kept by the add dialog so switching tabs never shares another API's key.
class LlamaCppDraft {
  final name = TextEditingController(text: 'llama.cpp');
  final key = TextEditingController();
  final url = TextEditingController(text: 'http://127.0.0.1:8080');
  late final editor = ProviderUrlEditor(url, llamaCpp: true);
  final field = GlobalKey<ProviderBaseUrlFieldState>();
  bool enabled = true;

  String get display =>
      name.text.trim().isEmpty ? 'llama.cpp' : name.text.trim();

  ProviderConfig config(String id) => ProviderConfig(
    id: id,
    name: display,
    enabled: enabled,
    apiKey: key.text.trim(),
    baseUrl: url.text,
    llamaCpp: true,
    providerType: ProviderKind.openai,
  );

  void dispose() {
    editor.dispose();
    name.dispose();
    key.dispose();
    url.dispose();
  }
}

class LlamaCppForm extends StatefulWidget {
  const LlamaCppForm({super.key, required this.draft, required this.desktop});
  final LlamaCppDraft draft;
  final bool desktop;

  @override
  State<LlamaCppForm> createState() => _LlamaCppFormState();
}

class _LlamaCppFormState extends State<LlamaCppForm> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final draft = widget.draft;
    return Column(
      children: [
        SectionCard(
          children: [
            IosNavRow(
              label: l.addProviderSheetEnabledLabel,
              trailing: IosSwitch(
                value: draft.enabled,
                onChanged: (value) => setState(() => draft.enabled = value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ProviderInputRow(
          label: l.addProviderSheetNameLabel,
          controller: draft.name,
          desktop: widget.desktop,
        ),
        const SizedBox(height: 10),
        ProviderBaseUrlField(
          key: draft.field,
          editor: draft.editor,
          config: draft.config('llama.cpp'),
          defaultBaseUrl: 'http://127.0.0.1:8080',
          desktop: widget.desktop,
          onCommit: (_) {},
        ),
        Text(
          l.llamaCppServerHint('http://192.168.1.10:8080'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        ProviderInputRow(
          label: l.searchServicesDialogApiKeyOptional,
          controller: draft.key,
          enableSuggestions: false,
          desktop: widget.desktop,
          obscure: !_visible,
          trailing: TrailingKind.eye,
          onTrailingTap: () => setState(() => _visible = !_visible),
        ),
      ],
    );
  }
}
