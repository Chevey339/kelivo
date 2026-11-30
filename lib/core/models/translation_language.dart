import 'package:uuid/uuid.dart';

// Unicode Emoji (UTS #51) defines country flags as pairs of regional
// indicators and regional flags as black-flag tag sequences.
final _flagEmojiPattern = RegExp(
  r'^(?:[\u{1F1E6}-\u{1F1FF}]{2}|'
  r'\u{1F3F4}[\u{E0030}-\u{E0039}\u{E0061}-\u{E007A}]{3,30}\u{E007F})$',
  unicode: true,
);

class LanguageOption {
  const LanguageOption({
    required this.code,
    required this.displayName,
    required this.nativeName,
    required this.flag,
  });

  factory LanguageOption.custom(String name, {String flag = '', String? code}) {
    final label = name.trim();
    final symbol = flag.trim();
    return LanguageOption(
      code: code ?? 'custom:${const Uuid().v4()}',
      displayName: label,
      nativeName: label,
      flag: symbol.isNotEmpty && isValidCustomFlag(symbol) ? symbol : '🌐',
    );
  }

  final String code;
  final String displayName;
  final String nativeName;
  final String flag;

  bool get isCustom => code.startsWith('custom:');

  static bool isValidCustomFlag(String flag) {
    final symbol = flag.trim();
    return symbol.isEmpty || _flagEmojiPattern.hasMatch(symbol);
  }
}

const supportedLanguages = [
  LanguageOption(
    code: 'zh-CN',
    displayName: 'Simplified Chinese',
    nativeName: '简体中文',
    flag: '🇨🇳',
  ),
  LanguageOption(
    code: 'en',
    displayName: 'English',
    nativeName: 'English',
    flag: '🇺🇸',
  ),
  LanguageOption(
    code: 'zh-TW',
    displayName: 'Traditional Chinese',
    nativeName: '繁體中文',
    flag: '🇨🇳',
  ),
  LanguageOption(
    code: 'ja',
    displayName: 'Japanese',
    nativeName: '日本語',
    flag: '🇯🇵',
  ),
  LanguageOption(
    code: 'ko',
    displayName: 'Korean',
    nativeName: '한국어',
    flag: '🇰🇷',
  ),
  LanguageOption(
    code: 'fr',
    displayName: 'French',
    nativeName: 'Français',
    flag: '🇫🇷',
  ),
  LanguageOption(
    code: 'de',
    displayName: 'German',
    nativeName: 'Deutsch',
    flag: '🇩🇪',
  ),
  LanguageOption(
    code: 'it',
    displayName: 'Italian',
    nativeName: 'Italiano',
    flag: '🇮🇹',
  ),
  LanguageOption(
    code: 'es',
    displayName: 'Spanish',
    nativeName: 'Español',
    flag: '🇪🇸',
  ),
  LanguageOption(
    code: 'ru',
    displayName: 'Russian',
    nativeName: 'Русский',
    flag: '🇷🇺',
  ),
  LanguageOption(
    code: 'tr',
    displayName: 'Turkish',
    nativeName: 'Türkçe',
    flag: '🇹🇷',
  ),
  LanguageOption(
    code: 'bn',
    displayName: 'Bangla',
    nativeName: 'বাংলা',
    flag: '🇧🇩',
  ),
  LanguageOption(
    code: 'ar',
    displayName: 'Arabic',
    nativeName: 'العربية',
    flag: '🇸🇦',
  ),
];

LanguageOption standaloneTranslationLanguage(
  List<LanguageOption> languages, {
  required String? selectedCode,
  required String localeLanguageCode,
}) {
  final byCode = {for (final language in languages) language.code: language};
  final locale = localeLanguageCode.toLowerCase();
  final isChinese = locale.startsWith('zh');
  return byCode[selectedCode] ??
      byCode[isChinese ? 'zh-CN' : locale] ??
      (isChinese ? null : byCode['en']) ??
      languages.first;
}

LanguageOption selectionTranslationLanguage(
  List<LanguageOption> languages,
  String preferred,
) =>
    languages.where((language) => language.code == preferred).firstOrNull ??
    languages
        .where(
          (language) =>
              language.displayName == preferred ||
              language.nativeName == preferred,
        )
        .firstOrNull ??
    languages.first;

final _translationPromptVariables = RegExp(r'\{source_text\}|\{target_lang\}');

String formatTranslationPrompt(
  String template, {
  required String sourceText,
  required String targetLanguage,
}) => template.replaceAllMapped(
  _translationPromptVariables,
  (match) => match[0] == '{source_text}' ? sourceText : targetLanguage,
);
