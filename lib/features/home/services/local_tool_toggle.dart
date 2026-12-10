import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

import '../../../core/models/media_creation.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/media/media_models.dart';
import '../../../desktop/desktop_settings_navigation_bus.dart';
import '../../../utils/platform_utils.dart';
import '../../model/widgets/creation_default_models.dart';
import '../../provider/pages/providers_page.dart';
import 'health_data_selection.dart';
import 'local_tools_service.dart';
import 'app_control_ui.dart';
import '../../settings/pages/phone_control_settings_page.dart';

bool watchHasDefaultImageModel(BuildContext context) =>
    context.select<SettingsProvider, bool>(
      (settings) => resolveDefaultImageModel(settings) != null,
    );

Future<bool> configureChatImageModel(BuildContext context) async {
  final settings = context.read<SettingsProvider>();
  bool hasChoices() => settings.providerConfigs.values.any(
    (provider) => provider.enabledModels.any(
      (id) => resolveMediaModel(provider, id, MediaMode.image) != null,
    ),
  );
  if (!hasChoices()) {
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.creationConfigureImageProvider,
      type: NotificationType.info,
    );
    if (PlatformUtils.isDesktopTarget) {
      DesktopSettingsNavigationBus.instance.openProviders();
      return false;
    }
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const ProvidersPage()));
    if (!context.mounted || !hasChoices()) return false;
  }
  return pickCreationDefaultModel(context, CreationModelSlot.image);
}

/// Flips one entry of [Assistant.localToolIds], asking for the OS permission
/// the tool needs first.
///
/// Turning a tool off never prompts. Turning one on writes the id only after
/// its permission is granted, except for screen time, where Usage Access opens
/// in Settings and the tool is enabled regardless so the switch matches what
/// the user just asked for.
Future<void> setLocalToolEnabled(
  BuildContext context, {
  required Assistant assistant,
  required String toolId,
  required bool value,
  VoidCallback? beforeAppControlIntro,
}) async {
  Future<void> write(bool enabled) {
    if (!context.mounted) return Future.value();
    final provider = context.read<AssistantProvider>();
    final current = provider.getById(assistant.id);
    if (current == null) return Future.value();
    final ids = current.localToolIds.toSet();
    if (enabled) {
      ids.add(toolId);
    } else {
      ids.remove(toolId);
    }
    return provider.updateAssistant(
      current.copyWith(localToolIds: ids.toList(growable: false)),
    );
  }

  if (!value) {
    await write(false);
    return;
  }

  if (toolId == LocalToolNames.appControl) {
    if (await explainAppControl(
      context,
      assistant,
      beforeDialog: beforeAppControlIntro,
    )) {
      await write(true);
    }
    return;
  }

  if (toolId == LocalToolNames.generateImage) {
    final settings = context.read<SettingsProvider>();
    if (resolveDefaultImageModel(settings) == null) {
      final selected = await configureChatImageModel(context);
      if (!selected ||
          !context.mounted ||
          resolveDefaultImageModel(settings) == null) {
        return;
      }
    }
  }

  if (toolId == LocalToolNames.phoneControl) {
    if (!DeviceLocalTools.phoneControlSupported) return;
    final allowed = await PhoneControlSettingsPage.open(
      context,
      requestEnable: true,
    );
    if (allowed != true || !context.mounted) return;
    // The settings route can remain open while the assistant is edited elsewhere.
    final provider = context.read<AssistantProvider>();
    final current = provider.getById(assistant.id);
    if (current == null) return;
    await provider.updateAssistant(
      current.copyWith(
        localToolIds: {...current.localToolIds, toolId}.toList(),
      ),
    );
    return;
  }

  if (toolId == LocalToolNames.screenTime &&
      DeviceLocalTools.screenTimeSupported) {
    final granted = await DeviceLocalTools.hasUsageStatsPermission();
    if (!granted) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(
            context,
          )!.chatMessageWidgetScreenTimePermissionRequired,
          type: NotificationType.warning,
        );
      }
      await DeviceLocalTools.openUsageAccessSettings();
    }
    // Still enable even if Usage Access is not granted yet.
    await write(true);
    return;
  }

  if ((toolId == LocalToolNames.calendarQuery ||
          toolId == LocalToolNames.calendarCreate) &&
      DeviceLocalTools.calendarSupported) {
    final granted = await DeviceLocalTools.hasCalendarPermission();
    if (!granted) {
      final requested = await DeviceLocalTools.requestCalendarPermission();
      // Do not enable until the user grants calendar access.
      if (!requested) return;
    }
    await write(true);
    return;
  }

  if (toolId == LocalToolNames.currentLocation &&
      DeviceLocalTools.locationSupported) {
    final granted = await DeviceLocalTools.hasLocationPermission();
    if (!granted) {
      try {
        final requested = await DeviceLocalTools.requestLocationPermission();
        if (!requested) return;
      } on PlatformException catch (error) {
        if (error.code !=
            DeviceLocalTools.locationPermissionPermanentlyDenied) {
          rethrow;
        }
        if (context.mounted) {
          final l10n = AppLocalizations.of(context)!;
          showAppSnackBar(
            context,
            message: l10n.assistantEditLocationPermissionSettingsMessage,
            type: NotificationType.warning,
            duration: const Duration(seconds: 8),
            actionLabel: l10n.hotkeyOpenSettings,
            onAction: () => unawaited(DeviceLocalTools.openAppSettings()),
          );
        }
        return;
      }
    }
    await write(true);
    return;
  }

  if ((toolId == LocalToolNames.remindersQuery ||
          toolId == LocalToolNames.remindersCreate ||
          toolId == LocalToolNames.remindersComplete) &&
      DeviceLocalTools.remindersSupported) {
    final granted = await DeviceLocalTools.hasRemindersPermission();
    if (!granted) {
      final requested = await DeviceLocalTools.requestRemindersPermission();
      if (!requested) return;
    }
    await write(true);
    return;
  }

  if (toolId == LocalToolNames.healthSummary &&
      DeviceLocalTools.healthSupported) {
    final next = HealthDataSelection.setMasterEnabled(
      assistant,
      enabled: true,
      availableIds: DeviceLocalTools.availableHealthTypeIds,
    );
    final types = HealthDataSelection.queryTypes(
      next,
      availableIds: DeviceLocalTools.availableHealthTypeIds,
    );
    final requested = await DeviceLocalTools.requestHealthPermission(
      types: types,
    );
    if (!requested) return;
    if (!context.mounted) return;
    await context.read<AssistantProvider>().updateAssistant(next);
    return;
  }

  await write(true);
}
