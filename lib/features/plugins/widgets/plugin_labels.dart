import 'package:flutter/material.dart';

abstract final class PluginsKeys {
  static const empty = ValueKey<String>('plugins-empty');
  static const list = ValueKey<String>('plugins-list');
  static const loading = ValueKey<String>('plugins-loading');
  static const search = ValueKey<String>('plugins-search');
  static const import = ValueKey<String>('plugins-import');
  static const importFile = ValueKey<String>('plugins-import-file');
  static const importSubmit = ValueKey<String>('plugins-import-submit');
  static const importError = ValueKey<String>('plugins-import-error');
  static const config = ValueKey<String>('plugins-config');
  static const configSave = ValueKey<String>('plugins-config-save');
  static const configError = ValueKey<String>('plugins-config-error');
  static const delete = ValueKey<String>('plugins-delete');
  static const deleteConfirm = ValueKey<String>('plugins-delete-confirm');

  static Key item(String id) => ValueKey<String>('plugins-item-$id');

  static Key enable(String id) => ValueKey<String>('plugins-enable-$id');

  static Key loadError(String id) => ValueKey<String>('plugins-load-error-$id');
}

String pluginErrorMessage(Object error) {
  if (error is FormatException && error.message.isNotEmpty) {
    return error.message;
  }
  return error.toString();
}
