import '../../chat/widgets/compression_settings_page.dart';
import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../widgets/provider_pricing_form.dart';
import '../widgets/request_budget_settings.dart';
import 'provider_custom_request_page.dart';
import 'provider_network_page.dart';

class ProviderMorePage extends StatelessWidget {
  const ProviderMorePage({
    super.key,
    required this.providerKey,
    required this.providerDisplayName,
  });

  final String providerKey;
  final String providerDisplayName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    void openPage(Widget page) {
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
    }

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 52,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IosIconButton(
            icon: Lucide.backArrow(context),
            size: 22,
            minSize: 44,
            semanticLabel: l10n.settingsPageBackButton,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(
          l10n.providerDetailPageMore,
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: SectionCard(
            children: [
              ProviderCompressionWindowRow(providerId: providerKey),
              ProviderRequestBudgetRow(providerId: providerKey),
              IosNavRow(
                label: l10n.providerDetailPageNetworkTab,
                onTap: () => openPage(
                  ProviderNetworkPage(
                    providerKey: providerKey,
                    providerDisplayName: providerDisplayName,
                  ),
                ),
              ),
              IosNavRow(
                label: l10n.providerDetailPageCustomRequestTitle,
                onTap: () => openPage(
                  ProviderCustomRequestPage(
                    providerKey: providerKey,
                    providerDisplayName: providerDisplayName,
                  ),
                ),
              ),
              ProviderPricingRow(providerKey: providerKey),
            ],
          ),
        ),
      ),
    );
  }
}
