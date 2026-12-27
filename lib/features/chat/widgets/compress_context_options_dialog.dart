import '../../../desktop/widgets/desktop_select_dropdown.dart';
import '../../../core/services/api/native_compaction_context.dart';
import '../../../core/models/carried_original.dart';
import '../../../core/models/provider_oauth.dart';
import 'carried_options_section.dart';
import '../../../core/models/native_compaction.dart';
import 'dart:convert';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'context_compression_status.dart';
import 'compression_error_notice.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/models/compress_context_options.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/models/context_operation.dart';
import '../../../core/models/context_compression_task.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/chat/compression_templates.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../l10n/app_localizations.dart';
import 'context_dialog.dart';
import 'compression_controls.dart';
import 'compression_template_library.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../home/utils/model_display_helper.dart' show resolveChatModel;

Future<CompressContextOptions?> showCompressContextOptions({
  required BuildContext context,
  required CompressContextOptionsDialog Function(bool sheet) builder,
}) => showCompressionSheetOrDialog<CompressContextOptions>(
  context,
  builder: builder,
);

class CompressContextOptionsDialog extends StatefulWidget {
  const CompressContextOptionsDialog({
    super.key,
    required this.loadHistory,
    this.historyRevision,
    this.messageWindow,
    this.initialOptions,
    this.conversationId,
    this.sheet = false,
    this.previewRequest,
    this.previewCarried,
    this.initialError,
  });
  final Future<CompressionHistory> Function() loadHistory;
  final ValueListenable<int>? historyRevision;
  final int? messageWindow;
  final CompressContextOptions? initialOptions;
  final String? conversationId;
  final bool sheet;
  final String? initialError;
  final Future<CompressionRequestPreview> Function(
    CompressContextOptions,
    CompressionConfig,
  )?
  previewRequest;
  final Future<CarrySelection> Function(
    CompressContextOptions,
    CompressionConfig,
  )?
  previewCarried;
  @override
  State<CompressContextOptionsDialog> createState() =>
      _CompressContextOptionsDialogState();
}

class _CarryChoices {
  bool fromSummaries = false;
  final excluded = <String>{};
  final replies = <String>{};
}

class _CompressContextOptionsDialogState
    extends State<CompressContextOptionsDialog> {
  Object? _carryError;
  CarrySelection? _carryPreview;
  ({String key, String scope, CarrySelection value})? _lastCarryPreview;
  int _carryGeneration = 0;
  (String?, String?)? _carryModel;
  bool _carryLoading = false;
  bool _carryCountValid = true;
  String? _carryKey;
  final _textCarryChoices = _CarryChoices();
  var _nativeCarryChoices = _CarryChoices();
  _CarryChoices get _carryChoices =>
      _native ? _nativeCarryChoices : _textCarryChoices;
  late CompressionConfig _config;
  Map<String, dynamic> _overrides = {};
  final _changedOverrides = <String, dynamic>{};
  List<CompressionTemplate> _templates = builtInCompressionTemplates;
  late CompressContextLimitMode _mode;
  late ContextHistorySource _source;
  late bool _newConversation;
  bool _sourcesOpen = false;
  bool _referencesOpen = false;
  bool _previewing = false;
  bool _native = false;
  late NativeCompressionPreferences _nativePreferences;
  late CompressContextLimitMode _textMode;
  late String _textKeep;
  late bool _textNewConversation;
  bool _saving = false;
  String? _error;
  final _focus = TextEditingController();
  final _keep = TextEditingController();
  final _maxChars = TextEditingController();
  Future<CompressionHistory>? _history;
  CompressionHistory? _loadedHistory;
  CompressionRangeSelection? _selection;
  Object? _rangeKey;
  int _rangeGeneration = 0;
  String? _rangeError;
  bool _includeManual = true;
  bool _includeAttachments = true;
  String? _locale;
  bool _configLoaded = false;
  late final CompressionRecoveryTarget? _recoveryTarget;
  final _recoveryKey = GlobalKey();
  bool _recoveryLocated = false;

  @override
  void initState() {
    super.initState();
    widget.historyRevision?.addListener(_historyChanged);
    final settings = context.read<SettingsProvider>();
    final initial = widget.initialOptions?.native == true
        ? null
        : widget.initialOptions;
    _nativePreferences = settings.nativeCompression;
    _mode = initial?.mode ?? settings.compressLimitMode;
    _source = initial?.historySource ?? ContextHistorySource.effective;
    _newConversation =
        initial?.newConversation ?? settings.compressNewConversation;
    _focus.text = initial?.focus ?? '';
    _maxChars.text = '${initial?.maxChars ?? settings.compressMaxChars}';
    _includeManual = initial?.includeEditedSummaries ?? true;
    _includeAttachments = initial?.includeAttachmentsAndTools ?? true;
    _restoreConfig(settings.compressionDefaults);
    if (initial?.keepUserMessages case final int keep) _keep.text = '$keep';
    _textMode = _mode;
    _textKeep = _keep.text;
    _textNewConversation = _newConversation;
    final nativeInitial = widget.initialOptions?.native == true
        ? widget.initialOptions
        : null;
    if (nativeInitial != null) {
      _nativePreferences = NativeCompressionPreferences(
        enabled: true,
        allHistory: nativeInitial.mode == CompressContextLimitMode.unlimited,
        keepUserTurns:
            nativeInitial.keepUserMessages ?? _nativePreferences.keepUserTurns,
        newConversation: nativeInitial.newConversation,
      );
    }
    if (nativeInitial != null || (initial == null && _config.nativeEnabled)) {
      _native = true;
      _restoreNativeFields();
    }
    _recoveryTarget = compressionRecoveryTarget(
      widget.initialError,
      native: _native,
    );
  }

  @override
  void didUpdateWidget(covariant CompressContextOptionsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.historyRevision != widget.historyRevision ||
        oldWidget.conversationId != widget.conversationId) {
      oldWidget.historyRevision?.removeListener(_historyChanged);
      widget.historyRevision?.addListener(_historyChanged);
      _historyChanged();
    }
  }

  void _historyChanged() {
    setState(() {
      _carryGeneration++;
      _carryKey = null;
      _carryPreview = null;
      _lastCarryPreview = null;
      _history = null;
      _loadedHistory = null;
      _rangeKey = null;
      _selection = null;
      _rangeGeneration++;
    });
  }

  void _ensureSelection() {
    final options = _options();
    final key = (
      options.mode,
      options.maxChars,
      options.keepUserMessages,
      options.historySource,
      options.includeEditedSummaries,
      options.native,
      options.regenerateExisting,
    );
    if (_rangeKey == key) return;
    _rangeKey = key;
    _carryKey = null;
    _carryGeneration++;
    _selection = null;
    _rangeError = null;
    final generation = ++_rangeGeneration;
    Future<void> load() async {
      try {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || generation != _rangeGeneration) return;
        final history = await (_history ??= widget.loadHistory());
        if (!mounted || generation != _rangeGeneration) return;
        final selection = await _selectCompressionRange(history, options);
        if (!mounted || generation != _rangeGeneration) return;
        setState(() {
          _loadedHistory = history;
          _selection = selection;
        });
      } catch (error) {
        if (mounted && generation == _rangeGeneration) {
          setState(() => _rangeError = error.toString());
        }
      }
    }

    unawaited(load());
  }

  void _restoreNativeFields() {
    _mode = _nativePreferences.allHistory
        ? CompressContextLimitMode.unlimited
        : CompressContextLimitMode.keepRecent;
    _keep.text = '${_nativePreferences.keepUserTurns}';
    _newConversation = _nativePreferences.newConversation;
  }

  NativeCompressionPreferences _nativeValues({
    required bool enabled,
    bool validate = true,
  }) {
    var keep = int.tryParse(_keep.text);
    if (keep == null || keep < 0 || keep > 10000) {
      if (validate) throw const FormatException('Invalid retained turn count');
      keep = _nativePreferences.keepUserTurns;
    }
    return NativeCompressionPreferences(
      enabled: enabled,
      allHistory: _mode == CompressContextLimitMode.unlimited,
      keepUserTurns: keep,
      newConversation: _newConversation,
    );
  }

  void _setNative(bool value, {bool userChoice = true}) => setState(() {
    if (value == _native) return;
    if (userChoice) {
      _overrides['nativeEnabled'] = value;
      _changedOverrides['nativeEnabled'] = value;
      _config = _config.withOverrides({'nativeEnabled': value});
    }
    _carryCountValid = true;
    _carryPreview = null;
    _carryKey = null;
    _carryGeneration++;
    if (value) {
      _textMode = _mode;
      _textKeep = _keep.text;
      _textNewConversation = _newConversation;
      _restoreNativeFields();
    } else {
      _nativePreferences = _nativeValues(enabled: false, validate: false);
      _mode = _textMode;
      _keep.text = _textKeep;
      _newConversation = _textNewConversation;
    }
    _native = value;
    _error = null;
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toLanguageTag();
    if (_locale == locale) return;
    if (_locale == null) {
      _templates = builtInCompressionTemplatesForLocale(locale);
    }
    _locale = locale;
    unawaited(_load());
  }

  void _restoreConfig(CompressionConfig config) {
    _config = config;
    if (config.nativeCarryOriginals.mode == CarryMode.unset) {
      _nativeCarryChoices = _CarryChoices();
    }
    _keep.text = '${_config.keepRecentUserTurns}';
  }

  Future<void> _load() async {
    final locale = _locale!;
    try {
      final chat = context.read<ChatService?>();
      final settings = context.read<SettingsProvider>();
      final library = chat?.chatRepositoryOrNull?.compression;
      if (library != null &&
          settings.compressPrompt != SettingsProvider.defaultCompressPrompt) {
        await library.importOriginalPrompt(settings.compressPrompt);
      }
      final templates =
          await library?.templates(locale: locale) ??
          builtInCompressionTemplatesForLocale(locale);
      final overrides = widget.conversationId == null
          ? <String, dynamic>{}
          : await chat?.compressionOverrides(widget.conversationId!) ?? {};
      if (!mounted || locale != _locale) return;
      setState(() {
        _templates = templates;
        if (!_configLoaded) {
          _error = null;
          _configLoaded = true;
          _overrides = {
            ...CompressionConfig.conversationValues(overrides),
            ...CompressionConfig.conversationValues(
              widget.initialOptions?.settingsOverrides ?? {},
            ),
          };
          final nativeKeep = _keep.text;
          final model = resolveChatModel(
            settings,
            conversation: chat?.getConversation(widget.conversationId ?? ''),
            assistant: context
                .read<AssistantProvider?>()
                ?.resolveConversationAssistant(
                  chat
                      ?.getConversation(widget.conversationId ?? '')
                      ?.assistantId,
                ),
          );
          final provider = model.providerKey == null || model.modelId == null
              ? null
              : settings
                    .getProviderConfig(model.providerKey!)
                    .forModelProtocol(model.modelId!);
          _restoreConfig(
            settings.compressionDefaults.forConversation(
              _overrides,
              allowInheritedNative:
                  provider != null && inheritsNativeCompression(provider),
            ),
          );
          if (widget.initialOptions?.native != true &&
              widget.initialOptions?.keepUserMessages != null) {
            _keep.text = '${widget.initialOptions!.keepUserMessages}';
          }
          if (_native) {
            _textKeep = _keep.text;
            _keep.text = nativeKeep;
          }
          if (widget.initialOptions == null && widget.conversationId != null) {
            _nativePreferences = NativeCompressionPreferences(
              enabled: _config.nativeEnabled,
              allHistory: _nativePreferences.allHistory,
              keepUserTurns: _config.keepRecentUserTurns,
              newConversation: _nativePreferences.newConversation,
            );
            if (_native != _config.nativeEnabled) {
              _setNative(_config.nativeEnabled, userChoice: false);
            }
            if (_native) _keep.text = '${_config.keepRecentUserTurns}';
          }
        }
      });
    } catch (error) {
      if (mounted && locale == _locale) {
        setState(() => _error = error.toString());
      }
    }
  }

  @override
  void dispose() {
    widget.historyRevision?.removeListener(_historyChanged);
    _rangeGeneration++;
    for (final controller in [_focus, _keep, _maxChars]) {
      controller.dispose();
    }
    super.dispose();
  }

  CompressContextOptions _options({
    bool trial = false,
    bool regenerate = false,
  }) => CompressContextOptions(
    mode: _mode,
    native: _native,
    carry: _native ? _config.nativeCarryOriginals : _config.carryOriginals,
    carryFromSummaries:
        _carryChoices.fromSummaries &&
        (_selection?.dependencies.isNotEmpty ?? false),
    carryExcluded: _carryChoices.excluded.toList(),
    carryReplies: _carryChoices.replies.toList(),
    maxChars:
        _mode == CompressContextLimitMode.start ||
            _mode == CompressContextLimitMode.recent
        ? int.tryParse(_maxChars.text)
        : null,
    keepUserMessages: _mode == CompressContextLimitMode.keepRecent
        ? int.tryParse(_keep.text)
        : null,
    historySource: _native ? ContextHistorySource.effective : _source,
    includeEditedSummaries: _includeManual,
    includeAttachmentsAndTools: _native || _includeAttachments,
    newConversation: _newConversation,
    focus: _native ? '' : _focus.text,
    settingsOverrides: {..._overrides, 'nativeEnabled': _native}
      ..remove('mode'),
    regenerateExisting:
        regenerate || (!_native && _source != ContextHistorySource.effective),
    previewOnly: trial,
  );
  void _ensureCarryPreview(bool codex, String? provider, String? model) {
    if (_carryModel != (provider, model)) {
      _carryModel = (provider, model);
      _carryPreview = null;
      _lastCarryPreview = null;
      _carryKey = null;
      _carryGeneration++;
    }
    final setting = _native
        ? _config.nativeCarryOriginals
        : _config.carryOriginals;
    final enabled =
        setting.mode == CarryMode.count ||
        setting.mode == CarryMode.all ||
        (_native && codex && setting.mode == CarryMode.unset);
    if (!enabled || (_native && !codex)) {
      if (_carryKey != null) _carryGeneration++;
      _carryPreview = null;
      _carryLoading = false;
      _carryKey = null;
      _carryError = null;
      _carryCountValid = true;
      return;
    }
    final callback = widget.previewCarried;
    if (callback == null || _selection == null) {
      if (_carryKey != null) _carryGeneration++;
      _carryKey = null;
      _carryPreview = null;
      _carryError = null;
      _carryLoading = callback != null && _rangeError == null;
      return;
    }
    final options = _options();
    final config = _config;
    final rangeOptions = options.toJson()
      ..remove('carryExcluded')
      ..remove('carryReplies');
    final scope = jsonEncode([
      rangeOptions,
      config.toJson(),
      _rangeGeneration,
      provider,
      model,
    ]);
    final key = jsonEncode([
      scope,
      options.carryExcluded,
      options.carryReplies,
    ]);
    if (_carryKey == key) return;
    _carryKey = key;
    final cached = _lastCarryPreview;
    _carryPreview = cached != null && cached.scope == scope
        ? cached.value
        : null;
    _carryError = null;
    final generation = ++_carryGeneration;
    if (cached?.key == key) {
      _carryLoading = false;
      return;
    }
    _carryLoading = true;
    Future(() => callback(options, config)).then(
      (preview) {
        if (mounted && _carryGeneration == generation) {
          setState(() {
            _carryPreview = preview;
            _lastCarryPreview = (key: key, scope: scope, value: preview);
            _carryLoading = false;
          });
        }
      },
      onError: (Object error) {
        if (mounted && _carryGeneration == generation) {
          setState(() {
            _carryLoading = false;
            _carryError = error;
            _carryPreview = null;
          });
        }
      },
    );
  }

  Widget _carrySection(bool codex) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CarriedOptionsSection(
          key: ValueKey(_native),
          setting: _native
              ? _config.nativeCarryOriginals
              : _config.carryOriginals,
          codex: _native && codex,
          serverKeeps: _native && !codex,
          preview: _carryPreview,
          loading: _carryLoading,
          excluded: _carryChoices.excluded,
          hasSummaries: _selection?.dependencies.isNotEmpty ?? false,
          earlier: _carryChoices.fromSummaries,
          newConversation: _newConversation,
          automatic: _config.mode == AutoCompressionMode.auto,
          replies: _carryChoices.replies,
          onValidity: (valid) => setState(() => _carryCountValid = valid),
          onSetting: (value) {
            _carryCountValid = true;
            _change({
              (_native ? 'nativeCarryOriginals' : 'carryOriginals'): value
                  .toJson(),
            });
          },
          onEarlier: (value) {
            _explicitCarry(codex);
            setState(() => _carryChoices.fromSummaries = value);
          },
          onExcluded: (id, excluded) {
            _explicitCarry(codex);
            setState(() {
              if (excluded) {
                _carryChoices.excluded.add(id);
                _carryChoices.replies.remove(id);
              } else {
                _carryChoices.excluded.remove(id);
              }
            });
          },
          onReplies: (ids, included) {
            _explicitCarry(codex);
            setState(() {
              if (included) {
                _carryChoices.replies.addAll(ids);
              } else {
                _carryChoices.replies.removeAll(ids);
              }
            });
          },
        ),
        if (_carryError != null) ...[
          CompressionErrorNotice(
            error: _carryError.toString(),
            localOperation: true,
          ),
          IosTextButton(
            label: AppLocalizations.of(context)!.retry,
            onPressed: () => setState(() => _carryKey = null),
          ),
        ],
      ],
    ),
  );

  void _explicitCarry(bool codex) {
    if (_native &&
        codex &&
        _config.nativeCarryOriginals.mode == CarryMode.unset) {
      _change({
        'nativeCarryOriginals': const CarrySetting(
          mode: CarryMode.all,
        ).toJson(),
      });
    }
  }

  void _change(Map<String, dynamic> changes) => setState(() {
    _config = _config.withOverrides(changes);
    _overrides.addAll(changes);
    _changedOverrides.addAll(changes);
  });

  Future<void> _saveSettings() async {
    final chat = context.read<ChatService?>();
    final id = widget.conversationId;
    final settings = context.read<SettingsProvider>();
    if (chat != null && id != null && _changedOverrides.isNotEmpty) {
      final previous = await chat.compressionOverrides(id);
      await chat.setCompressionOverrides(id, {
        ...CompressionConfig.conversationValues(previous),
        ..._changedOverrides,
      });
    }
    if (_native) {
      await settings.setNativeCompression(_nativeValues(enabled: true));
    } else {
      await settings.setCompressLimitMode(_mode);
      final chars = _options().maxChars;
      if (chars != null && chars > 0) await settings.setCompressMaxChars(chars);
      await settings.setCompressNewConversation(_newConversation);
    }
  }

  bool get _carryReady =>
      !_sourcesOpen ||
      (_carryCountValid && !_carryLoading && _carryError == null);

  Future<void> _submit({bool trial = false, bool regenerate = false}) async {
    if (_saving || !_carryReady) return;
    final route = ModalRoute.of(context);
    final options = _options(trial: trial, regenerate: regenerate);
    setState(() => _saving = true);
    try {
      if (!trial) await _saveSettings();
      if (mounted && route?.isCurrent != false) {
        Navigator.pop(context, options);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _library() async {
    final result = await showCompressionTemplateLibrary(
      context,
      selectionEnabled: true,
      selectedTemplateId: _config.templateId,
      onTemplateReplaced: (replacement) {
        if (!mounted) return;
        setState(() {
          _config = _config.withOverrides({'templateId': replacement});
          if (_overrides.containsKey('templateId')) {
            _overrides['templateId'] = replacement;
            if (_changedOverrides.containsKey('templateId')) {
              _changedOverrides['templateId'] = replacement;
            }
          }
        });
      },
    );
    if (!mounted) return;
    final repository = context
        .read<ChatService?>()
        ?.chatRepositoryOrNull
        ?.compression;
    if (result is CompressionTemplate) {
      _change({'templateId': result.id});
    }
    final locale = _locale!;
    final templates =
        await repository?.templates(locale: locale) ??
        builtInCompressionTemplatesForLocale(locale);
    if (mounted && locale == _locale) {
      setState(() {
        _templates = templates;
        if (!_overrides.containsKey('templateId')) {
          _config = _config.withOverrides({
            'templateId': context
                .read<SettingsProvider>()
                .compressionDefaults
                .templateId,
          });
        }
        if (!_templates.any((t) => t.id == _config.templateId)) {
          _config = _config.withOverrides({'templateId': 'general'});
          _overrides['templateId'] = 'general';
        }
      });
    }
  }

  Future<void> _preview() async {
    final generatePreview = widget.previewRequest;
    if (generatePreview == null ||
        _previewing ||
        _saving ||
        _selection == null) {
      return;
    }
    final options = _options(regenerate: true);
    final route = ModalRoute.of(context);
    final signature = jsonEncode(options.toJson());
    final revision = _rangeGeneration;
    final config = _config;
    bool current() =>
        mounted &&
        route?.isCurrent != false &&
        revision == _rangeGeneration &&
        identical(config, _config) &&
        signature == jsonEncode(_options(regenerate: true).toJson());
    setState(() {
      _previewing = true;
      _error = null;
    });
    try {
      final plan = await generatePreview(options, config);
      if (!mounted || !current()) return;
      final trial = await showCompressionPromptPreview(
        context,
        plan.prompt,
        requests: plan.estimatedRequests,
        trialLabel: AppLocalizations.of(context)!.compressionTry,
      );
      if (trial == true && current()) {
        await _submit(trial: true, regenerate: true);
      }
    } catch (error) {
      if (current()) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  Widget _recoverySetting(CompressionRecoveryTarget target, Widget child) {
    if (target != _recoveryTarget) return child;
    if (_configLoaded && !_recoveryLocated) {
      _recoveryLocated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final targetContext = _recoveryKey.currentContext;
        if (targetContext != null) {
          Scrollable.ensureVisible(targetContext, alignment: .2);
        }
      });
    }
    return Container(
      key: _recoveryKey,
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.primary),
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }

  Widget _number(
    String label,
    TextEditingController controller, {
    String? hint,
    String? unit,
    bool allowDecimal = false,
  }) {
    final row = CompressionNumberRow(
      label: label,
      controller: controller,
      hint: hint,
      unit: unit,
      allowDecimal: allowDecimal,
      onChanged: (_) => setState(() {}),
    );
    return row;
  }

  Widget _switch(
    String label,
    bool value,
    ValueChanged<bool> change, {
    String? hint,
  }) => CompressionSettingRow(
    label: label,
    subtitle: hint,
    onTap: () => change(!value),
    trailing: IosSwitch(value: value, semanticLabel: label, onChanged: change),
  );

  void _selectRange(CompressContextLimitMode mode) => setState(() {
    if (mode != CompressContextLimitMode.keepRecent) {
      // An abandoned, invalid value must not block a scope that does not use it.
      if (_native) {
        _keep.text =
            '${_nativeValues(enabled: true, validate: false).keepUserTurns}';
      } else {
        try {
          _config.withOverrides({'keepRecentUserTurns': int.parse(_keep.text)});
        } on FormatException {
          _keep.text = '${_config.keepRecentUserTurns}';
        }
      }
    }
    _mode = mode;
  });

  String _rangeLabel(AppLocalizations l10n, CompressContextLimitMode mode) =>
      switch (mode) {
        CompressContextLimitMode.keepRecent =>
          l10n.compressContextKeepRecentMessages,
        CompressContextLimitMode.unlimited => l10n.compressContextUnlimited,
        CompressContextLimitMode.start => l10n.compressContextKeepStart,
        CompressContextLimitMode.recent => l10n.compressContextKeepRecent,
      };

  Widget _rangeRow(AppLocalizations l) =>
      CompressionSelectRow<CompressContextLimitMode>(
        key: const ValueKey('compression-range'),
        label: l.compressionManualRange,
        value: _mode,
        options: [
          for (final mode in [
            CompressContextLimitMode.keepRecent,
            CompressContextLimitMode.unlimited,
            if (!_native) CompressContextLimitMode.start,
            if (!_native) CompressContextLimitMode.recent,
          ])
            DesktopSelectOption(value: mode, label: _rangeLabel(l, mode)),
        ],
        onSelected: _configLoaded && !_previewing && !_saving
            ? _selectRange
            : null,
      );

  Future<void> _selectModel(
    ({String? providerKey, String? modelId}) resolved,
  ) async {
    final choice = await pickCompressionModel(
      context,
      provider: resolved.providerKey,
      model: resolved.modelId,
    );
    if (choice == null || !mounted) return;
    _change({
      'providerId': choice.isInherit ? null : choice.providerKey,
      'modelId': choice.isInherit ? null : choice.modelId,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    _ensureSelection();
    final selection =
        _selection ??
        (
          effective: <ContextMessageMetadata>[],
          retained: <ContextMessageMetadata>[],
          covered: <ContextMessageMetadata>[],
          input: <ContextMessageMetadata>[],
          dependencies: <String>[],
          needsRegeneration: false,
          missingOriginals: false,
        );
    final settings = context.watch<SettingsProvider>();
    final chat = context.read<ChatService?>();
    final conversation = chat?.getConversation(widget.conversationId ?? '');
    final assistant = context
        .watch<AssistantProvider?>()
        ?.resolveConversationAssistant(conversation?.assistantId);
    final chatModel = resolveChatModel(
      settings,
      conversation: conversation,
      assistant: assistant,
    );
    final resolved = resolveCompressContextModel(
      compressProvider: _native ? null : _config.providerId,
      compressModelId: _native ? null : _config.modelId,
      currentProvider: chatModel.providerKey,
      currentModelId: chatModel.modelId,
    );
    final provider = resolved.providerKey == null
        ? null
        : settings.getProviderConfig(resolved.providerKey!);
    final modelId = resolved.modelId;
    late final modelSpec = provider != null && modelId != null
        ? ModelSpecResolver.instance.resolve(provider, modelId)
        : null;
    late final modelLabel =
        modelSpec?.spec.displayName ??
        modelId ??
        l10n.compressContextModelUnset;
    final llamaCpp =
        chatModel.providerKey != null &&
        settings.getProviderConfig(chatModel.providerKey!).isLlamaCpp;
    final codex = provider?.oauthProvider == OAuthProvider.chatgpt;
    if (_sourcesOpen) {
      _ensureCarryPreview(codex, chatModel.providerKey, chatModel.modelId);
    }
    final selectedTemplate = _templates
        .where((t) => t.id == _config.templateId)
        .firstOrNull;
    final hintStyle = TextStyle(
      fontSize: 12,
      height: 1.45,
      color: cs.onSurface.withValues(alpha: .55),
    );

    final canRun =
        !(llamaCpp && _native) &&
        _configLoaded &&
        !_saving &&
        _carryReady &&
        !selection.missingOriginals &&
        selection.covered.isNotEmpty;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.sheet) ...[
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 8, bottom: 12),
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
        CompressionPanelHeader(
          title: l10n.compressionCustomAction,
          onClose: () => Navigator.pop(context),
        ),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _recoverySetting(
                      CompressionRecoveryTarget.range,
                      _rangeRow(l10n),
                    ),
                    if (_mode == CompressContextLimitMode.keepRecent)
                      _number(
                        l10n.compressionKeepTurns,
                        _keep,
                        unit: l10n.compressionTurnUnit,
                      ),
                    if (_mode == CompressContextLimitMode.start ||
                        _mode == CompressContextLimitMode.recent)
                      _number(l10n.compressContextMaxCharsLabel, _maxChars),
                    _recoverySetting(
                      CompressionRecoveryTarget.nativeMode,
                      CompressionMethodRow(
                        native: _native,
                        onChanged:
                            (!llamaCpp || _native) &&
                                _configLoaded &&
                                !_previewing &&
                                !_saving
                            ? _setNative
                            : null,
                      ),
                    ),
                    if (llamaCpp && _native)
                      Text(l10n.llamaCppNativeCompression, style: hintStyle),
                    if (!_native)
                      _recoverySetting(
                        CompressionRecoveryTarget.template,
                        CompressionSettingRow(
                          label: l10n.compressionTemplate,
                          value: selectedTemplate == null
                              ? _config.templateId
                              : compressionTemplateName(l10n, selectedTemplate),
                          onTap: _library,
                        ),
                      ),
                    _recoverySetting(
                      CompressionRecoveryTarget.model,
                      CompressionSettingRow(
                        label: l10n.compressContextModelLabel,
                        value: !_native && _config.providerId == null
                            ? l10n.compressionFollowChat
                            : modelLabel,
                        onTap: _native || !_configLoaded
                            ? null
                            : () => _selectModel(resolved),
                      ),
                    ),
                    _switch(
                      l10n.compressionContinueInNewChat,
                      _newConversation,
                      (v) => setState(() => _newConversation = v),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                  child: _rangeError != null
                      ? CompressionErrorNotice(
                          error: _rangeError!,
                          localOperation: true,
                        )
                      : Text(
                          _selection == null
                              ? l10n.contextLogLoading
                              : selection.covered.isEmpty
                              ? l10n.compressContextKeepAllMessages
                              : l10n.compressionRange(
                                  selection.covered.length,
                                  selection.retained
                                      .where((m) => m.isUserMessage)
                                      .length,
                                ),
                          style: hintStyle,
                        ),
                ),
                if (_rangeError != null)
                  IosTextButton(
                    label: l10n.compressTaskRetry,
                    onPressed: _historyChanged,
                  ),
                if (_native && _newConversation)
                  Text(
                    chat?.isTemporaryConversation(widget.conversationId) == true
                        ? l10n.compressionNativeTemporaryCopyHint
                        : l10n.compressionNativeCopyHint,
                    style: hintStyle,
                  ),
                if (!_native)
                  IosFormTextField(
                    label: '',
                    controller: _focus,
                    textCapitalization: TextCapitalization.sentences,
                    hintText: l10n.compressionFocus,
                    inlineLabel: false,
                    minLines: 1,
                    maxLines: 3,
                    outerPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                if (!_native || codex) ...[
                  Semantics(
                    expanded: _sourcesOpen,
                    child: CompressionSettingRow(
                      label: l10n.compressionSources,
                      trailing: Icon(
                        _sourcesOpen
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                      onTap: () => setState(() {
                        _sourcesOpen = !_sourcesOpen;
                        if (!_sourcesOpen) _carryCountValid = true;
                      }),
                    ),
                  ),
                  if (_sourcesOpen) ...[
                    if (!_native) ...[
                      _switch(
                        l10n.compressIncludeAttachments,
                        _includeAttachments,
                        (v) => setState(() => _includeAttachments = v),
                      ),
                      if (_source != ContextHistorySource.effective ||
                          (_loadedHistory?.operations.any(
                                (op) => op.isCompression && !op.revoked,
                              ) ??
                              false))
                        _switch(
                          l10n.compressReread,
                          _source == ContextHistorySource.original,
                          (v) => setState(
                            () => _source = v
                                ? ContextHistorySource.original
                                : ContextHistorySource.effective,
                          ),
                        ),
                      if (_source != ContextHistorySource.effective)
                        _switch(
                          l10n.compressIncludeManual(0),
                          _includeManual,
                          (v) => setState(() => _includeManual = v),
                        ),
                    ],
                    _carrySection(codex),
                  ],
                ],
                CompressionDisclosure(
                  title: l10n.compressionBackgroundAndTools,
                  description: null,
                  expanded: _referencesOpen,
                  onToggle: () =>
                      setState(() => _referencesOpen = !_referencesOpen),
                  child: CompressionReferenceSettings(
                    config: _config,
                    native: _native,
                    onChanged: _configLoaded ? _change : null,
                  ),
                ),
                if (selection.missingOriginals)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      l10n.compressionNativeOriginalsUnavailable,
                      style: TextStyle(fontSize: 13, color: cs.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        CompressionPanelFooter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error ?? widget.initialError case final error?)
                CompressionErrorNotice(
                  error: error,
                  localOperation: _error != null,
                  maxLines: 3,
                ),
              if (!_configLoaded && _error != null)
                IosTextButton(label: l10n.retry, onPressed: _load),
              Row(
                children: [
                  if (!_native && widget.previewRequest != null) ...[
                    IosTextButton(
                      label: l10n.compressionPreviewAction,
                      icon: LucideIcons.eye,
                      onPressed: canRun && !_previewing ? _preview : null,
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: ContextDialogActionButton(
                      key: const ValueKey('compression-submit'),
                      primary: true,
                      maxLines: 2,
                      label: selection.needsRegeneration
                          ? l10n.compressRegenerate
                          : _newConversation
                          ? l10n.compressNewConversation
                          : l10n.compressContextStartButton,
                      onTap: canRun && !_previewing
                          ? () =>
                                _submit(regenerate: selection.needsRegeneration)
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    if (widget.sheet) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: body,
      );
    }
    return ContextDialog(maxWidth: 520, child: body);
  }
}

Future<CompressionRangeSelection> _selectCompressionRange(
  CompressionHistory history,
  CompressContextOptions options,
) => Isolate.run(
  () => selectCompressionRange(history.messages, history.operations, options),
);
