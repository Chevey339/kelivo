// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get avatarInputInvalid =>
      'أدخل اسم أيقونة صالحًا أو رابط صورة HTTP(S).';

  @override
  String get modelAvatarTitle => 'أيقونة النموذج';

  @override
  String get avatarColor => 'ملوّن';

  @override
  String get avatarMonochrome => 'أحادي اللون';

  @override
  String get settingsSearchHint => 'ابحث في الإعدادات';

  @override
  String get settingsSearchCancel => 'إلغاء';

  @override
  String get settingsSearchClear => 'مسح البحث';

  @override
  String get settingsSearchSuggestions => 'وصول سريع';

  @override
  String get settingsSearchNoResults => 'لم يتم العثور على إعدادات';

  @override
  String get settingsSearchNoResultsHint =>
      'جرّب اسمًا مختلفًا أو كلمة مفتاحية أقصر.';

  @override
  String settingsSearchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتان',
      one: 'نتيجة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get helloWorld => 'مرحبًا بالعالم!';

  @override
  String get settingsPageBackButton => 'رجوع';

  @override
  String get settingsPageTitle => 'الإعدادات';

  @override
  String get settingsPageDarkMode => 'داكن';

  @override
  String get settingsPageLightMode => 'فاتح';

  @override
  String get settingsPageSystemMode => 'النظام';

  @override
  String get settingsPageWarningMessage =>
      'بعض الخدمات غير مُعدّة؛ قد تكون الميزات محدودة.';

  @override
  String get settingsPageGeneralSection => 'عام';

  @override
  String get settingsPageColorMode => 'وضع الألوان';

  @override
  String get settingsPageDisplay => 'التفضيلات';

  @override
  String get settingsPageDisplaySubtitle => 'تفضيلات المظهر والسلوك والتفاعل';

  @override
  String get settingsPageAssistant => 'المساعد';

  @override
  String get settingsPageAssistantSubtitle => 'المساعد الافتراضي والأسلوب';

  @override
  String get settingsPageModelsServicesSection => 'النماذج والخدمات';

  @override
  String get settingsPageDefaultModel => 'النموذج الافتراضي';

  @override
  String get settingsPageProviders => 'المزوّدون';

  @override
  String get settingsPageHotkeys => 'اختصارات لوحة المفاتيح';

  @override
  String get settingsPageSearch => 'البحث';

  @override
  String get settingsPageTts => 'تحويل النص إلى كلام';

  @override
  String get settingsPageMcp => 'MCP';

  @override
  String get settingsPageQuickPhrase => 'العبارات السريعة';

  @override
  String get settingsPageInstructionInjection => 'حقن التعليمات';

  @override
  String get settingsPageDataSection => 'البيانات';

  @override
  String get settingsPageBackup => 'النسخ الاحتياطي';

  @override
  String get settingsPageChatStorage => 'تخزين المحادثات';

  @override
  String get settingsPageCalculating => 'جارٍ الحساب…';

  @override
  String get storageSpacePageTitle => 'مساحة التخزين';

  @override
  String get storageSpaceRefreshTooltip => 'تحديث';

  @override
  String get storageSpaceLoadFailed =>
      'تعذّر تحميل الملفات أو التحقق من الصور المستخدمة. يُرجى التحديث والمحاولة مرة أخرى.';

  @override
  String get storageSpaceCopyErrorDetails => 'نسخ تفاصيل الخطأ';

  @override
  String get storageAttachmentChecking => 'جارٍ التحقق من استخدام المرفقات…';

  @override
  String get storageAttachmentCheckFailed =>
      'تعذّر التحقق من استخدام المرفقات. حدّث للمحاولة مرة أخرى.';

  @override
  String get storageSpaceCopyErrorFailed =>
      'تعذّر نسخ تفاصيل الخطأ. يُرجى المحاولة مرة أخرى.';

  @override
  String get storageSpaceTotalLabel => 'المستخدَم';

  @override
  String storageSpaceClearableLabel(String size) {
    return 'قابل للمسح: $size';
  }

  @override
  String storageSpaceClearableHint(String size) {
    return 'آمن للمسح: $size';
  }

  @override
  String get storageSpaceCategoryImages => 'الصور';

  @override
  String get storageSpaceCategoryFiles => 'الملفات';

  @override
  String get storageSpaceCategoryFonts => 'الخطوط';

  @override
  String get storageSpaceCategoryLocalModels => 'النماذج المحلية';

  @override
  String get storageSpaceOtherHint =>
      'الخطوط والنماذج المحلية المُنزّلة وملفات التطبيق الأخرى.';

  @override
  String get storageSpaceSubOtherApp => 'ملفات التطبيق';

  @override
  String get storageSpaceCategoryChatData => 'سجلات المحادثات';

  @override
  String get storageSpaceCategoryLegacyChatData => 'سجلات المحادثات (القديمة)';

  @override
  String get storageSpaceCategoryRestoreTraces => 'آثار الاستعادة';

  @override
  String get storageSpaceCategoryDisplacedDatabases =>
      'قواعد البيانات المُنحّاة';

  @override
  String get storageSpaceSubDisplacedDatabases =>
      'محفوظة قبل إعادة بناء تلقائية';

  @override
  String get storageSpaceClearDisplacedDatabasesConfirmMessage =>
      'هل تريد حذف قواعد البيانات المُنحّاة هذه؟ احتفظ بها Kelivo عند إعادة بناء قاعدة بياناته، وقد تكون النسخة الوحيدة المتبقية من تلك المحادثات والإعدادات. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get storageSpaceRestoreTracesHint =>
      'لقطات بيانات سابقة محفوظة بعد اكتمال عمليات الاستعادة. مسحها لا يؤثر على بيانات التطبيق الحالية.';

  @override
  String get storageSpaceClearRestoreTracesButton => 'مسح آثار الاستعادة';

  @override
  String get storageSpaceClearDisplacedDatabasesButton =>
      'حذف قواعد البيانات المُنحّاة';

  @override
  String get storageSpaceClearRestoreTracesConfirmMessage =>
      'هل تريد مسح لقطات الاستعادة المكتملة؟ لن تتأثر قاعدة بياناتك الحالية وإعداداتك وملفاتك.';

  @override
  String get storageSpaceSubCompletedRestoreRuns => 'لقطات الاستعادة المكتملة';

  @override
  String get storageSpaceCategoryCache => 'ذاكرة التخزين المؤقت';

  @override
  String get storageSpaceCategoryLogs => 'السجلات';

  @override
  String get storageSpaceCategoryOther => 'أخرى';

  @override
  String get storageSpaceSafeToClearHint =>
      'آمن للمسح. لن يؤثر هذا على سجل محادثاتك.';

  @override
  String get storageSpaceLegacyChatDataHint =>
      'هذه ملفات Hive محفوظة من قبل الترحيل إلى SQLite. مسحها لا يحذف سجلات محادثاتك الحالية.';

  @override
  String get storageSpaceNotSafeToClearHint =>
      'قد يؤثر على سجل محادثاتك. احذف بحذر.';

  @override
  String get storageSpaceBreakdownTitle => 'التفاصيل';

  @override
  String get storageSpaceSubChatMessages => 'الرسائل';

  @override
  String get storageSpaceSubChatConversations => 'المحادثات';

  @override
  String get storageSpaceSubChatToolEvents => 'أحداث الأدوات';

  @override
  String get storageSpaceSubChatDatabase => 'قاعدة بيانات المحادثات';

  @override
  String get storageSpaceSubChatWriteAheadLog => 'سجل الكتابة المسبقة';

  @override
  String get storageSpaceSubChatSharedMemory => 'فهرس الذاكرة المشتركة';

  @override
  String get storageSpaceSubCacheAvatars => 'ذاكرة مؤقتة للصور الرمزية';

  @override
  String get storageSpaceSubCacheOther => 'ذاكرة مؤقتة أخرى';

  @override
  String get storageSpaceSubCacheSystem => 'ذاكرة النظام المؤقتة';

  @override
  String get storageSpaceSubLogsContext => 'سجلات السياق';

  @override
  String get storageSpaceSubLogsFlutter => 'سجلات Flutter';

  @override
  String get storageSpaceSubLogsRequests => 'سجلات الشبكة';

  @override
  String get storageSpaceSubLogsOther => 'سجلات أخرى';

  @override
  String get storageSpaceClearConfirmTitle => 'تأكيد المسح';

  @override
  String storageSpaceClearConfirmMessage(String targetName) {
    return 'هل تريد مسح $targetName؟';
  }

  @override
  String get storageSpaceClearButton => 'مسح';

  @override
  String storageSpaceClearDone(String targetName) {
    return 'تم مسح $targetName';
  }

  @override
  String storageSpaceClearFailed(String error) {
    return 'فشل المسح: $error';
  }

  @override
  String get storageSpaceClearAvatarCacheButton =>
      'مسح ذاكرة الصور الرمزية المؤقتة';

  @override
  String get storageSpaceClearCacheButton => 'مسح ذاكرة التخزين المؤقت';

  @override
  String get storageSpaceClearLogsButton => 'مسح السجلات';

  @override
  String get storageSpaceClearLegacyChatDataButton =>
      'مسح سجلات المحادثات القديمة';

  @override
  String get storageSpaceExportLegacyChatFileButton => 'تصدير';

  @override
  String storageSpaceExportDone(Object fileName) {
    return 'تم تصدير $fileName';
  }

  @override
  String storageSpaceExportFailed(Object error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get storageSpaceClearLegacyChatDataConfirmMessage =>
      'هل تريد مسح ملفات المحادثات القديمة المحفوظة؟ ستبقى سجلات محادثاتك الحالية في SQLite متاحة.';

  @override
  String get storageSpaceViewLogsButton => 'عرض السجلات';

  @override
  String get storageSpaceDeleteConfirmTitle => 'تأكيد الحذف';

  @override
  String storageSpaceDeleteUploadsConfirmMessage(int count) {
    return 'هل تريد حذف $count عنصر ونسخ مرفقات المحادثات المرتبطة بها؟ لن تكون هذه المرفقات متاحة بعد الآن في سجل المحادثات.';
  }

  @override
  String storageSpaceDeletedUploadsDone(int count) {
    return 'تم حذف $count عنصر';
  }

  @override
  String get storageSpaceNoUploads => 'لا توجد عناصر';

  @override
  String get storageSpaceSelectAll => 'تحديد الكل';

  @override
  String get storageSpaceClearSelection => 'إلغاء التحديد';

  @override
  String storageSpaceSelectedCount(int count) {
    return 'تم تحديد $count';
  }

  @override
  String storageSpaceUploadsCount(int count) {
    return '$count عنصر';
  }

  @override
  String get storageSpaceSortLabel => 'ترتيب';

  @override
  String get storageSpaceSortNewest => 'الأحدث';

  @override
  String get storageSpaceSortOldest => 'الأقدم';

  @override
  String get storageSpaceSortLargest => 'الأكبر';

  @override
  String get storageSpaceSortSmallest => 'الأصغر';

  @override
  String get settingsPageAboutSection => 'حول';

  @override
  String get settingsPageAbout => 'حول';

  @override
  String get settingsPageStatistics => 'الإحصائيات';

  @override
  String get settingsPageDocs => 'المستندات';

  @override
  String get settingsPageLogs => 'السجلات';

  @override
  String get settingsPageSponsor => 'الرعاية';

  @override
  String get settingsPageShare => 'مشاركة';

  @override
  String get statsPageTitle => 'الإحصائيات';

  @override
  String get statsPageRangeAllTime => 'كل الوقت';

  @override
  String get statsPageRangeLast30Days => '30 يومًا';

  @override
  String get statsPageRangeCustom => 'مخصص';

  @override
  String get statsPageHeatmapTitle => 'خريطة نشاط المحادثات';

  @override
  String get statsPageHeatmapLess => 'أقل';

  @override
  String get statsPageHeatmapMore => 'أكثر';

  @override
  String get statsPageModelColumn => 'النموذج';

  @override
  String get statsPageAssistantColumn => 'المساعد';

  @override
  String get statsPageEmptyTitle => 'لا يوجد استخدام مسجّل';

  @override
  String get statsPageUnknownProvider => 'مزوّد غير معروف';

  @override
  String get statsPageUnknownAssistant => 'المساعد الافتراضي';

  @override
  String get statsPageUnknownModel => 'نموذج غير معروف';

  @override
  String get statsPageUnknownTopic => 'موضوع بلا عنوان';

  @override
  String get statsPageCustomRangeTitle => 'نطاق مخصص';

  @override
  String get statsPageCustomRangeStart => 'البداية';

  @override
  String get statsPageCustomRangeEnd => 'النهاية';

  @override
  String get statsPageCustomRangeCancel => 'إلغاء';

  @override
  String get statsPageCustomRangeApply => 'تطبيق';

  @override
  String get sponsorPageMethodsSectionTitle => 'طرق الرعاية';

  @override
  String get sponsorPageSponsorsSectionTitle => 'الرعاة';

  @override
  String get sponsorPageEmpty => 'لا يوجد رعاة بعد';

  @override
  String get sponsorPageAfdianTitle => 'Afdian';

  @override
  String get sponsorPageAfdianSubtitle => 'afdian.com/a/kelivo';

  @override
  String get sponsorPageWeChatTitle => 'الرعاية عبر WeChat';

  @override
  String get sponsorPageWeChatSubtitle => 'رمز الرعاية عبر WeChat';

  @override
  String get sponsorPageScanQrHint => 'امسح رمز QR للرعاية';

  @override
  String get languageDisplaySimplifiedChinese => 'الصينية المبسّطة';

  @override
  String get languageDisplayEnglish => 'الإنجليزية';

  @override
  String get languageDisplayTraditionalChinese => 'الصينية التقليدية';

  @override
  String get languageDisplayJapanese => 'اليابانية';

  @override
  String get languageDisplayKorean => 'الكورية';

  @override
  String get languageDisplayFrench => 'الفرنسية';

  @override
  String get languageDisplayGerman => 'الألمانية';

  @override
  String get languageDisplayItalian => 'الإيطالية';

  @override
  String get languageDisplaySpanish => 'الإسبانية';

  @override
  String get languageSelectSheetTitle => 'اختر لغة الترجمة';

  @override
  String get languageSelectSheetClearButton => 'مسح الترجمة';

  @override
  String get homePageClearContext => 'مسح السياق';

  @override
  String contextMessageCount(int count) {
    return '$count رسالة';
  }

  @override
  String contextMessageCountLimited(int actual, int configured) {
    return '$actual/$configured رسالة';
  }

  @override
  String get homePageDefaultAssistant => 'المساعد الافتراضي';

  @override
  String get mermaidExportPng => 'تصدير PNG';

  @override
  String get mermaidExportFailed => 'فشل التصدير';

  @override
  String get mermaidImageTab => 'صورة';

  @override
  String get mermaidCodeTab => 'الكود';

  @override
  String get mermaidFullScreen => 'ملء الشاشة';

  @override
  String get mermaidGeneratingImage => 'جارٍ إنشاء الصورة';

  @override
  String get mermaidGenerationFailedHint =>
      'فشل الإنشاء. جرّب صياغة الطلب بطريقة أخرى.';

  @override
  String get mermaidPreviewOpen => 'فتح المعاينة';

  @override
  String get mermaidPreviewOpenFailed => 'تعذّر فتح المعاينة';

  @override
  String get assistantProviderDefaultAssistantName => 'المساعد الافتراضي';

  @override
  String get assistantProviderSampleAssistantName => 'مساعد تجريبي';

  @override
  String get assistantProviderNewAssistantName => 'مساعد جديد';

  @override
  String assistantProviderSampleAssistantSystemPrompt(String model_name) {
    return 'أنت $model_name، مساعد ذكاء اصطناعي مفيد. أجب بدقة وإيجاز، وصرّح عندما لا تكون متأكدًا. فضّل البنية الواضحة (فقرات قصيرة أو قوائم) عندما يكون ذلك مفيدًا. أجب بلغة المستخدم افتراضيًا.';
  }

  @override
  String get displaySettingsPageLanguageTitle => 'لغة التطبيق';

  @override
  String get displaySettingsPageLanguageSubtitle => 'اختر لغة الواجهة';

  @override
  String get assistantTagsManageTitle => 'إدارة الوسوم';

  @override
  String get assistantTagsCreateButton => 'إنشاء';

  @override
  String get assistantTagsCreateDialogTitle => 'إنشاء وسم';

  @override
  String get assistantTagsCreateDialogOk => 'إنشاء';

  @override
  String get assistantTagsCreateDialogCancel => 'إلغاء';

  @override
  String get assistantTagsNameHint => 'اسم الوسم';

  @override
  String get assistantTagsRenameButton => 'إعادة التسمية';

  @override
  String get assistantTagsRenameDialogTitle => 'إعادة تسمية الوسم';

  @override
  String get assistantTagsRenameDialogOk => 'إعادة التسمية';

  @override
  String get assistantTagsDeleteButton => 'حذف';

  @override
  String get assistantTagsDeleteConfirmTitle => 'حذف الوسم';

  @override
  String get assistantTagsDeleteConfirmContent =>
      'هل أنت متأكد من حذف هذا الوسم؟';

  @override
  String get assistantTagsDeleteConfirmOk => 'حذف';

  @override
  String get assistantTagsDeleteConfirmCancel => 'إلغاء';

  @override
  String get assistantTagsContextMenuEditAssistant => 'تعديل المساعد';

  @override
  String get assistantTagsContextMenuManageTags => 'إدارة الوسوم';

  @override
  String get mcpTransportOptionStdio => 'STDIO';

  @override
  String get mcpTransportTagStdio => 'STDIO';

  @override
  String get mcpTransportTagInmemory => 'مدمج';

  @override
  String get mcpTransportTagSse => 'SSE';

  @override
  String get mcpTransportTagHttp => 'HTTP';

  @override
  String get mcpServerEditSheetStdioCommandLabel => 'الأمر';

  @override
  String get mcpServerEditSheetStdioArgumentsLabel => 'الوسائط';

  @override
  String get mcpServerEditSheetStdioWorkingDirectoryLabel =>
      'مجلد العمل (اختياري)';

  @override
  String get mcpWorkspaceBindingLabel => 'ربط مساحة العمل (اختياري)';

  @override
  String get mcpFollowConversationWorkspace => 'اتباع مساحة عمل المحادثة';

  @override
  String mcpFollowConversationWorkspaceHint(int limit) {
    return 'يتم تركيب مساحة عمل هذه المحادثة في ‎/workspace. المحادثة غير المرتبطة تبدأ بدون مساحة عمل مُركّبة. في هذا الوضع تتشارك الخوادم حتى $limit عملية. تُغلق العمليات الخاملة تلقائيًا.';
  }

  @override
  String get mcpStatusOnDemand => 'يبدأ عند الطلب';

  @override
  String get mcpWorkspaceBindingHint =>
      'يمكن للخادم الوصول إلى مساحة العمل هذه في ‎/workspace. اترك مجلد العمل فارغًا ليبدأ من هناك. يبقى الربط ثابتًا عند التبديل بين المحادثات.';

  @override
  String get mcpWorkspaceBindingMobileOnly =>
      'ربط مساحة العمل متاح في بيئة Linux على الجوال. ألغِ الربط لتشغيل هذا الخادم على سطح المكتب.';

  @override
  String get mcpServerEditSheetStdioEnvironmentTitle => 'متغيرات البيئة';

  @override
  String get mcpServerEditSheetStdioEnvNameLabel => 'الاسم';

  @override
  String get mcpServerEditSheetStdioEnvValueLabel => 'القيمة';

  @override
  String get mcpServerEditSheetStdioAddEnv => 'إضافة متغير';

  @override
  String get mcpServerEditSheetStdioCommandRequired => 'الأمر مطلوب لـ STDIO';

  @override
  String get assistantTagsContextMenuDeleteAssistant => 'حذف المساعد';

  @override
  String get assistantTagsClearTag => 'إزالة الوسم';

  @override
  String get displaySettingsPageLanguageChineseLabel => 'الصينية المبسّطة';

  @override
  String get displaySettingsPageLanguageEnglishLabel => 'الإنجليزية';

  @override
  String get homePagePleaseSelectModel => 'يُرجى اختيار نموذج أولًا';

  @override
  String get homePagePleaseSetupTranslateModel =>
      'يُرجى تعيين نموذج للترجمة أولًا';

  @override
  String get homePageTranslating => 'جارٍ الترجمة...';

  @override
  String homePageTranslateFailed(String error) {
    return 'فشلت الترجمة: $error';
  }

  @override
  String get chatServiceDefaultConversationTitle => 'محادثة جديدة';

  @override
  String get userProviderDefaultUserName => 'المستخدم';

  @override
  String get homePageDeleteMessage => 'حذف هذه النسخة';

  @override
  String get homePageDeleteMessageConfirm =>
      'هل أنت متأكد من حذف هذه النسخة؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get homePageDeleteOtherVersions => 'حذف النسخ الأخرى';

  @override
  String homePageDeleteOtherVersionsConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيتم حذف $count من النسخ الأخرى.',
      one: 'سيتم حذف نسخة أخرى واحدة.',
    );
    return 'هل تريد الإبقاء على هذه النسخة من الرسالة؟ $_temp0 لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get homePageDeleteAllVersions => 'حذف كل النسخ';

  @override
  String get homePageDeleteAllVersionsConfirm =>
      'هل أنت متأكد من حذف كل نسخ هذه الرسالة؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get homePageCancel => 'إلغاء';

  @override
  String get homePageDelete => 'حذف';

  @override
  String get homePageSelectMessagesToShare => 'يُرجى تحديد الرسائل للمشاركة';

  @override
  String get homePageDone => 'تم';

  @override
  String get homePageDropToUpload => 'أفلت الملفات لرفعها';

  @override
  String get assistantEditPageTitle => 'المساعد';

  @override
  String get assistantEditPageNotFound => 'المساعد غير موجود';

  @override
  String get assistantEditPageBasicTab => 'أساسي';

  @override
  String get assistantEditPagePromptsTab => 'الموجّهات';

  @override
  String get assistantEditPageMcpTab => 'MCP';

  @override
  String get assistantEditPageQuickPhraseTab => 'العبارات السريعة';

  @override
  String get assistantEditPageCustomTab => 'مخصص';

  @override
  String get assistantEditPageRegexTab => 'استبدال Regex';

  @override
  String get assistantEditPageLocalToolsTab => 'الأدوات المحلية';

  @override
  String get assistantEditTabLayoutTooltip => 'تخصيص التبويبات';

  @override
  String get assistantEditTabLayoutTitle => 'تخصيص التبويبات';

  @override
  String get assistantEditTabLayoutSubtitle =>
      'اسحب التبويبات لإعادة ترتيبها. أوقف التبويبات التي لا تحتاجها.';

  @override
  String get assistantEditOutlineModeTitle => 'نمط قائمة الأقسام';

  @override
  String get assistantEditOutlineModeSubtitle =>
      'اعرض نظرة عامة على المساعد أولًا، ثم افتح كل قسم من الإعدادات من قائمة.';

  @override
  String get assistantEditTabLayoutResetTooltip =>
      'إعادة تعيين ترتيب التبويبات';

  @override
  String get assistantEditTabLayoutAtLeastOneVisible =>
      'أبقِ تبويبًا واحدًا على الأقل ظاهرًا';

  @override
  String assistantEditTabLayoutDragHandle(String tab) {
    return 'اسحب لإعادة ترتيب $tab';
  }

  @override
  String get assistantEditRegexDescription =>
      'أنشئ قواعد Regex لإعادة كتابة رسائل المستخدم/المساعد أو تعديل مظهرها.';

  @override
  String get assistantEditAddRegexButton => 'إضافة قاعدة Regex';

  @override
  String get assistantRegexAddTitle => 'إضافة قاعدة Regex';

  @override
  String get assistantRegexEditTitle => 'تعديل قاعدة Regex';

  @override
  String get assistantRegexNameLabel => 'اسم القاعدة';

  @override
  String get assistantRegexPatternLabel => 'التعبير النمطي';

  @override
  String get assistantRegexReplacementLabel => 'نص الاستبدال';

  @override
  String get assistantRegexScopeLabel => 'نطاق التأثير';

  @override
  String get assistantRegexScopeUser => 'المستخدم';

  @override
  String get assistantRegexScopeAssistant => 'المساعد';

  @override
  String get assistantRegexScopeVisualOnly => 'عرض فقط';

  @override
  String get assistantRegexScopeReplaceOnly => 'استبدال فقط';

  @override
  String get assistantRegexAddAction => 'إضافة';

  @override
  String get assistantRegexSaveAction => 'حفظ';

  @override
  String get assistantRegexDeleteButton => 'حذف';

  @override
  String get assistantRegexValidationError =>
      'يُرجى إدخال الاسم والتعبير النمطي، واختيار نطاق واحد على الأقل.';

  @override
  String get assistantRegexInvalidPattern => 'تعبير نمطي غير صالح';

  @override
  String get assistantRegexCancelButton => 'إلغاء';

  @override
  String get assistantRegexUntitled => 'قاعدة بلا عنوان';

  @override
  String get assistantEditCustomHeadersTitle => 'ترويسات مخصصة';

  @override
  String get assistantEditCustomHeadersAdd => 'إضافة ترويسة';

  @override
  String get assistantEditCustomHeadersEmpty => 'لم تُضف أي ترويسات';

  @override
  String get assistantEditCustomBodyTitle => 'محتوى طلب مخصص';

  @override
  String get assistantEditCustomBodyAdd => 'إضافة عنصر';

  @override
  String get assistantEditCustomBodyEmpty => 'لم تُضف أي عناصر للمحتوى';

  @override
  String get assistantEditHeaderNameLabel => 'اسم الترويسة';

  @override
  String get assistantEditHeaderValueLabel => 'قيمة الترويسة';

  @override
  String get assistantEditBodyKeyLabel => 'مفتاح المحتوى';

  @override
  String get assistantEditBodyValueLabel => 'قيمة المحتوى (JSON)';

  @override
  String get assistantEditDeleteTooltip => 'حذف';

  @override
  String get assistantEditAssistantNameLabel => 'اسم المساعد';

  @override
  String get assistantEditUseAssistantAvatarTitle => 'استخدام صورة المساعد';

  @override
  String get assistantEditUseAssistantAvatarSubtitle =>
      'استخدام صورة المساعد بدلًا من صورة النموذج';

  @override
  String get assistantEditUseAssistantNameTitle => 'استخدام اسم المساعد';

  @override
  String get assistantEditChatModelTitle => 'نموذج المحادثة';

  @override
  String get assistantEditChatModelSubtitle =>
      'نموذج المحادثة الافتراضي لهذا المساعد (يرجع إلى الإعداد العام)';

  @override
  String get assistantEditTemperatureDescription =>
      'يتحكم في العشوائية، النطاق 0–2';

  @override
  String get assistantEditTopPDescription =>
      'لا تغيّره ما لم تكن تعرف ما تفعله';

  @override
  String get assistantEditParameterDisabled => 'معطّل (يستخدم افتراضي المزوّد)';

  @override
  String get assistantEditParameterDisabled2 => 'معطّل (بلا قيود)';

  @override
  String get assistantEditContextMessagesTitle => 'رسائل السياق';

  @override
  String get assistantEditContextMessagesDescription =>
      'عدد الرسائل الأخيرة التي تُحفظ في السياق';

  @override
  String get assistantEditStreamOutputTitle => 'الإخراج المتدفق';

  @override
  String get assistantEditStreamOutputDescription => 'تفعيل الردود المتدفقة';

  @override
  String get assistantEditThinkingBudgetTitle => 'التفكير';

  @override
  String get assistantEditReasoningFollowDefault => 'اتباع افتراضي النموذج';

  @override
  String get assistantEditReasoningClampedSubtitle =>
      'يُقيَّد المستوى الفعلي بما يدعمه كل نموذج';

  @override
  String get assistantEditConfigureButton => 'إعداد';

  @override
  String get assistantEditMaxTokensTitle => 'الحد الأقصى للرموز';

  @override
  String get assistantEditMaxTokensDescription => 'اتركه فارغًا لعدم التقييد';

  @override
  String get assistantEditMaxTokensHint => 'غير محدود';

  @override
  String get assistantEditChatBackgroundTitle => 'خلفية المحادثة';

  @override
  String get assistantEditChatBackgroundDescription =>
      'تعيين صورة خلفية لهذا المساعد';

  @override
  String get assistantEditChooseImageButton => 'اختيار صورة';

  @override
  String get assistantEditClearButton => 'مسح';

  @override
  String get desktopNavChatTooltip => 'المحادثة';

  @override
  String get desktopNavTranslateTooltip => 'الترجمة';

  @override
  String get desktopNavStorageTooltip => 'التخزين';

  @override
  String get desktopNavGlobalSearchTooltip => 'البحث الشامل';

  @override
  String get desktopNavThemeToggleTooltip => 'السمة';

  @override
  String get desktopNavSettingsTooltip => 'الإعدادات';

  @override
  String get desktopAvatarMenuUseEmoji => 'استخدام رمز تعبيري';

  @override
  String get cameraPermissionDeniedMessage =>
      'الكاميرا غير متاحة: لم يتم منح الإذن.';

  @override
  String get openSystemSettings => 'فتح الإعدادات';

  @override
  String get desktopAvatarMenuChangeFromImage => 'تغيير من صورة…';

  @override
  String get desktopAvatarMenuReset => 'إعادة تعيين الصورة الرمزية';

  @override
  String get assistantEditAvatarChooseImage => 'اختيار صورة';

  @override
  String get assistantEditAvatarChooseEmoji => 'اختيار رمز تعبيري';

  @override
  String get assistantEditAvatarEnterLink => 'إدخال رابط';

  @override
  String get assistantEditAvatarImportQQ => 'استيراد من QQ';

  @override
  String get assistantEditAvatarReset => 'إعادة تعيين';

  @override
  String get displaySettingsPageChatMessageBackgroundTitle =>
      'خلفية رسائل المحادثة';

  @override
  String get displaySettingsPageChatMessageBackgroundDefault => 'افتراضي';

  @override
  String get displaySettingsPageChatMessageBackgroundFrosted => 'زجاج مُعتّم';

  @override
  String get displaySettingsPageChatMessageBackgroundSolid => 'لون ثابت';

  @override
  String get displaySettingsPageAndroidBackgroundChatTitle =>
      'التوليد في الخلفية (Android)';

  @override
  String get displaySettingsPageIosBackgroundChatTitle =>
      'التوليد في الخلفية (iOS)';

  @override
  String get iosBackgroundStatusOn => 'مفعّل';

  @override
  String get iosBackgroundStatusOff => 'معطّل';

  @override
  String get iosLiveActivityTitle => 'النشاط المباشر';

  @override
  String get iosLiveActivitySubtitle =>
      'عرض الردود في الخلفية على شاشة القفل والجزيرة الديناميكية عند توفرها.';

  @override
  String get notificationChatCompletedTitle => 'اكتمل التوليد';

  @override
  String get notificationChatCompletedBody => 'تم توليد رد المساعد';

  @override
  String get assistantEditEmojiDialogTitle => 'اختيار رمز تعبيري';

  @override
  String get assistantEditEmojiDialogHint => 'اكتب أو الصق أي رمز تعبيري';

  @override
  String get assistantEditEmojiDialogCancel => 'إلغاء';

  @override
  String get assistantEditEmojiDialogSave => 'حفظ';

  @override
  String get assistantEditImageUrlDialogTitle => 'أدخل رابط الصورة';

  @override
  String get assistantEditImageUrlDialogHint =>
      'مثال: https://example.com/avatar.png';

  @override
  String get assistantEditImageUrlDialogCancel => 'إلغاء';

  @override
  String get assistantEditImageUrlDialogSave => 'حفظ';

  @override
  String get assistantEditQQAvatarDialogTitle => 'استيراد من QQ';

  @override
  String get assistantEditQQAvatarDialogHint =>
      'أدخل رقم QQ (من 5 إلى 12 رقمًا)';

  @override
  String get assistantEditQQAvatarRandomButton => 'عشوائي';

  @override
  String get assistantEditQQAvatarFailedMessage =>
      'تعذّر جلب صورة QQ عشوائية. يُرجى المحاولة مرة أخرى.';

  @override
  String get assistantEditQQAvatarDialogCancel => 'إلغاء';

  @override
  String get assistantEditQQAvatarDialogSave => 'حفظ';

  @override
  String get assistantEditGalleryErrorMessage =>
      'تعذّر فتح المعرض. جرّب إدخال رابط صورة.';

  @override
  String get assistantEditGeneralErrorMessage =>
      'حدث خطأ ما. جرّب إدخال رابط صورة.';

  @override
  String get providerDetailPageMultiKeyModeTitle => 'وضع المفاتيح المتعددة';

  @override
  String get providerDetailPageManageKeysButton => 'إدارة المفاتيح';

  @override
  String get multiKeyPageTitle => 'مدير المفاتيح المتعددة';

  @override
  String get multiKeyPageDetect => 'فحص';

  @override
  String get multiKeyPageAdd => 'إضافة';

  @override
  String get multiKeyPageAddHint => 'أدخل مفاتيح API مفصولة بفاصلة أو مسافة';

  @override
  String multiKeyPageImportedSnackbar(int n) {
    return 'تم استيراد $n مفتاح';
  }

  @override
  String get multiKeyPagePleaseAddModel => 'يُرجى إضافة نموذج أولًا';

  @override
  String get multiKeyPageTotal => 'الإجمالي';

  @override
  String get multiKeyPageNormal => 'سليم';

  @override
  String get multiKeyPageError => 'خطأ';

  @override
  String get multiKeyPageAccuracy => 'نسبة النجاح';

  @override
  String get multiKeyPageStrategyTitle => 'استراتيجية توزيع الحمل';

  @override
  String get multiKeyPageStrategyRoundRobin => 'بالتناوب';

  @override
  String get multiKeyPageStrategyPriority => 'الأولوية';

  @override
  String get multiKeyPageStrategyLeastUsed => 'الأقل استخدامًا';

  @override
  String get multiKeyPageStrategyRandom => 'عشوائي';

  @override
  String get multiKeyPageNoKeys => 'لا توجد مفاتيح API';

  @override
  String get multiKeyPageStatusActive => 'نشط';

  @override
  String get multiKeyPageStatusDisabled => 'معطّل';

  @override
  String get multiKeyPageStatusError => 'خطأ';

  @override
  String get multiKeyPageStatusRateLimited => 'تجاوز حد الطلبات';

  @override
  String get multiKeyPageEditAlias => 'تعديل الاسم المستعار';

  @override
  String get multiKeyPageEdit => 'تعديل';

  @override
  String get multiKeyPageKey => 'مفتاح API';

  @override
  String get multiKeyPagePriority => 'الأولوية (1–10)';

  @override
  String get multiKeyPageDuplicateKeyWarning => 'هذا المفتاح موجود مسبقًا';

  @override
  String get multiKeyPageAlias => 'الاسم المستعار';

  @override
  String get multiKeyPageCancel => 'إلغاء';

  @override
  String get multiKeyPageSave => 'حفظ';

  @override
  String get multiKeyPageDelete => 'حذف';

  @override
  String get assistantEditSystemPromptTitle => 'موجّه النظام';

  @override
  String get assistantEditSystemPromptHint => 'أدخل موجّه النظام…';

  @override
  String get assistantEditSystemPromptImportButton => 'استيراد ملف';

  @override
  String get assistantEditSystemPromptImportSuccess =>
      'تم تحديث موجّه النظام من الملف';

  @override
  String get assistantEditSystemPromptImportFailed => 'فشل استيراد الملف';

  @override
  String get assistantEditSystemPromptImportEmpty => 'الملف فارغ';

  @override
  String get assistantEditAvailableVariables => 'المتغيرات المتاحة:';

  @override
  String get assistantEditVariableDate => 'التاريخ';

  @override
  String get assistantEditVariableTime => 'الوقت';

  @override
  String get assistantEditVariableDatetime => 'التاريخ والوقت';

  @override
  String get assistantEditVariableModelId => 'معرّف النموذج';

  @override
  String get assistantEditVariableModelName => 'اسم النموذج';

  @override
  String get assistantEditVariableLocale => 'اللغة والمنطقة';

  @override
  String get assistantEditVariableTimezone => 'المنطقة الزمنية';

  @override
  String get assistantEditVariableSystemVersion => 'إصدار النظام';

  @override
  String get assistantEditVariableDeviceInfo => 'معلومات الجهاز';

  @override
  String get assistantEditVariableBatteryLevel => 'مستوى البطارية';

  @override
  String get assistantEditVariableNickname => 'الاسم المستعار';

  @override
  String get assistantEditVariableAssistantName => 'اسم المساعد';

  @override
  String get assistantEditMessageTemplateTitle => 'قالب الرسالة';

  @override
  String get assistantEditVariableRole => 'الدور';

  @override
  String get assistantEditVariableMessage => 'الرسالة';

  @override
  String get assistantEditPreviewTitle => 'معاينة';

  @override
  String get assistantEditPromptTimeVarWarning =>
      'استخدام متغيرات الوقت في موجّه النظام يجعل بداية كل طلب مختلفة، فلا يمكن الاستفادة من التخزين المؤقت للموجّه، وترتفع التكلفة وزمن ظهور أول رمز. إذا كان النموذج يحتاج معرفة الوقت الحالي، فاستخدم مفتاح «إلحاق الوقت الحالي» أدناه.';

  @override
  String get assistantEditPromptIso8601Title => 'استخدام تنسيق ISO 8601';

  @override
  String get assistantEditPromptIso8601Subtitle =>
      'تضمين فرق المنطقة الزمنية، مثال: 2026-08-08T14:30:05+08:00';

  @override
  String get assistantEditPromptAppendTimeTitle => 'إلحاق الوقت الحالي';

  @override
  String get assistantEditPromptAppendTimeSubtitle =>
      'إلحاق وقت الإرسال بنهاية كل رسالة مستخدم. يبقى الوقت في نهاية الطلب، فلا يتأثر التخزين المؤقت للموجّه.';

  @override
  String get assistantEditPromptAppendTimeInfoTitle => 'تنسيق الوقت المُلحق';

  @override
  String assistantEditPromptAppendTimeInfoBody(String example) {
    return 'عند التفعيل، يُضاف سطر فارغ ثم الوسم التالي في نهاية كل رسالة مستخدم:\n\n$example\n\nالطابع الزمني هو وقت إرسال الرسالة نفسها، لذا يبقى ثابتًا عند إعادة المحاولة.';
  }

  @override
  String get assistantEditPromptAppendTimeInfoClose => 'فهمت';

  @override
  String get assistantEditPromptTimeVarDialogTitle =>
      'موجّه النظام يحتوي على متغيرات وقت';

  @override
  String assistantEditPromptTimeVarDialogBody(String variables) {
    return 'موجّه النظام يستخدم $variables. يُعاد إنشاء موجّه النظام مع كل طلب، لذا تجعل متغيرات الوقت بداية كل طلب مختلفة ولا يمكن الاستفادة من التخزين المؤقت للموجّه. فكّر في إزالة هذه المتغيرات واستخدام «إلحاق الوقت الحالي» بدلًا منها — فهو يضع الوقت في نهاية الطلب ولا يؤثر على البداية.';
  }

  @override
  String get assistantEditPromptTimeVarDialogRemove => 'إزالتها';

  @override
  String get assistantEditPromptTimeVarDialogKeep => 'التفعيل على أي حال';

  @override
  String get codeBlockPreviewButton => 'معاينة';

  @override
  String get codeBlockSaveAsButton => 'حفظ كملف';

  @override
  String get codeBlockCollapseButton => 'طيّ';

  @override
  String get codeBlockExpandButton => 'توسيع';

  @override
  String get codeBlockDefaultFileNameStem => 'code';

  @override
  String get markdownTableLabel => 'جدول';

  @override
  String get markdownTableExportCsvTooltip => 'تصدير CSV';

  @override
  String get markdownTableSaveImageTooltip => 'حفظ في المعرض';

  @override
  String get markdownTableDefaultFileNameStem => 'table';

  @override
  String get markdownTableCopiedCsvSnackbar =>
      'تم نسخ CSV. اضغط مطولًا على «نسخ» للنسخ كصورة.';

  @override
  String get markdownTableCopiedMarkdownSnackbar => 'تم نسخ الجدول.';

  @override
  String codeBlockCollapsedLines(int n) {
    return '… $n سطر مطوي';
  }

  @override
  String get htmlPreviewNotSupportedOnLinux =>
      'معاينة HTML غير مدعومة على Linux';

  @override
  String get assistantEditSampleUser => 'المستخدم';

  @override
  String get assistantEditSampleMessage => 'مرحبًا';

  @override
  String get assistantEditSampleReply => 'مرحبًا، كيف يمكنني مساعدتك؟';

  @override
  String get assistantEditMcpNoServersMessage =>
      'لا توجد خوادم MCP قيد التشغيل';

  @override
  String get assistantEditMcpConnectedTag => 'متصل';

  @override
  String assistantEditMcpToolsCountTag(String enabled, String total) {
    return 'الأدوات: $enabled/$total';
  }

  @override
  String get assistantEditModelUseGlobalDefault => 'استخدام الافتراضي العام';

  @override
  String get assistantSettingsPageTitle => 'إعدادات المساعد';

  @override
  String get assistantSettingsCopyButton => 'نسخ';

  @override
  String get assistantSettingsCopySuccess => 'تم نسخ المساعد';

  @override
  String get assistantSettingsCopySuffix => 'نسخة';

  @override
  String get assistantCopyTitle => 'نسخ المساعد';

  @override
  String get assistantCopyDefaultHint => 'اختر ما تريد نسخه، أو انسخ كل شيء.';

  @override
  String get assistantCopyConfiguration => 'إعدادات المساعد';

  @override
  String get assistantCopyConfigurationHint =>
      'مُضمّن دائمًا: الاسم والصورة الرمزية والموجّهات والنموذج والمعاملات والرسائل المعدّة مسبقًا.';

  @override
  String get assistantCopyMemories => 'ذكريات المساعد';

  @override
  String get assistantCopyMemoriesHint =>
      'يشمل الذكريات الحالية والقديمة مع الحفاظ على حالة الأرشفة. تبقى الذكريات العامة مشتركة.';

  @override
  String get assistantCopyChooseMemories => 'اختيار الذكريات';

  @override
  String get assistantCopyChooseEntries => 'اختيار العناصر';

  @override
  String get assistantCopyPhrasesHint =>
      'نسخ عبارات هذا المساعد. تبقى العبارات العامة مشتركة.';

  @override
  String get assistantCopyBindingsHint =>
      'هذه الخيارات تعيد استخدام الموارد الموجودة؛ لا تُنسخ ملفات مساحة العمل. كتب العالم والحقن غير المحددة تستخدم الإعدادات العامة الافتراضية.';

  @override
  String get assistantCopyWorldBooks => 'روابط كتب العالم';

  @override
  String get assistantCopySkills => 'اختيار المهارات';

  @override
  String get assistantCopyTools => 'إعدادات الأدوات والبحث';

  @override
  String get assistantCopyWorkspace => 'ربط مساحة العمل الافتراضية';

  @override
  String get assistantCopyAll => 'نسخ كل شيء';

  @override
  String get assistantCopyInProgress => 'جارٍ النسخ…';

  @override
  String get assistantCopyFailed =>
      'تعذّر نسخ المساعد. بياناتك الأصلية لم تتغير. يُرجى المحاولة مرة أخرى.';

  @override
  String get assistantCopyMemoryLoadFailed =>
      'تعذّر تحميل الذكريات. يُرجى المحاولة مرة أخرى.';

  @override
  String get assistantCopyRetry => 'إعادة المحاولة';

  @override
  String get assistantCopyNoMemories =>
      'لا يملك هذا المساعد ذكريات شخصية لنسخها.';

  @override
  String get assistantCopySelectAll => 'تحديد كل الذكريات';

  @override
  String get assistantSettingsDeleteButton => 'حذف';

  @override
  String get assistantSettingsEditButton => 'تعديل';

  @override
  String get assistantSettingsAddSheetTitle => 'اسم المساعد';

  @override
  String get assistantSettingsAddSheetHint => 'أدخل اسمًا';

  @override
  String get assistantSettingsAddSheetCancel => 'إلغاء';

  @override
  String get assistantSettingsAddSheetSave => 'حفظ';

  @override
  String get desktopAssistantsListTitle => 'المساعدون';

  @override
  String get desktopSidebarTabAssistants => 'المساعدون';

  @override
  String get desktopSidebarTabTopics => 'المواضيع';

  @override
  String get desktopTrayMenuShowWindow => 'إظهار النافذة';

  @override
  String get desktopTrayMenuExit => 'خروج';

  @override
  String get hotkeyToggleAppVisibility => 'إظهار/إخفاء التطبيق';

  @override
  String get hotkeyCloseWindow => 'إغلاق النافذة';

  @override
  String get hotkeyOpenSettings => 'فتح الإعدادات';

  @override
  String get hotkeyNewTopic => 'موضوع جديد';

  @override
  String get hotkeySwitchModel => 'تبديل النموذج';

  @override
  String get hotkeyToggleAssistantPanel => 'إظهار/إخفاء المساعدين';

  @override
  String get hotkeyToggleTopicPanel => 'إظهار/إخفاء المواضيع';

  @override
  String get hotkeysPressShortcut => 'اضغط اختصارًا';

  @override
  String get hotkeysResetDefault => 'إعادة إلى الافتراضي';

  @override
  String get hotkeysClearShortcut => 'مسح الاختصار';

  @override
  String get hotkeysResetAll => 'إعادة الكل إلى الافتراضي';

  @override
  String hotkeysShortcutInUse(String action) {
    return 'هذا الاختصار مُعيّن مسبقًا لـ $action.';
  }

  @override
  String get hotkeysTextEditing => 'تحرير النص والتنقل بين عناصر التركيز';

  @override
  String get assistantEditTemperatureTitle => 'درجة الحرارة';

  @override
  String get assistantEditTopPTitle => 'Top-p';

  @override
  String get assistantSettingsDeleteDialogTitle => 'حذف المساعد';

  @override
  String get assistantSettingsDeleteDialogContent =>
      'هل أنت متأكد من حذف هذا المساعد؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get assistantSettingsDeleteDialogCancel => 'إلغاء';

  @override
  String get assistantSettingsDeleteDialogConfirm => 'حذف';

  @override
  String get assistantSettingsAtLeastOneAssistantRequired =>
      'يلزم وجود مساعد واحد على الأقل';

  @override
  String get assistantConversationMcpTitle => 'السماح بـ MCP لكل محادثة';

  @override
  String get assistantConversationMcpHint =>
      'دع المحادثات تختار خوادم MCP الخاصة بها. تستخدم المحادثات اختيار المساعد حتى يتم تخصيصها.';

  @override
  String get mcpSelectionInherited => 'يتبع المساعد';

  @override
  String get mcpSelectionCustom => 'مخصص لهذه المحادثة';

  @override
  String get mcpInheritAssistant => 'استخدام إعدادات المساعد';

  @override
  String get mcpAssistantSheetTitle => 'خوادم MCP';

  @override
  String get mcpAssistantSheetSubtitle => 'الخوادم المفعّلة لهذا المساعد';

  @override
  String get mcpAssistantSheetSelectAll => 'تحديد الكل';

  @override
  String get mcpAssistantSheetClearAll => 'مسح';

  @override
  String get backupPageTitle => 'النسخ الاحتياطي والاستعادة';

  @override
  String get backupPageWebDavTab => 'WebDAV';

  @override
  String get backupPageImportExportTab => 'استيراد/تصدير';

  @override
  String get backupPageWebDavServerUrl => 'رابط خادم WebDAV';

  @override
  String get backupPageUsername => 'اسم المستخدم';

  @override
  String get backupPagePassword => 'كلمة المرور';

  @override
  String get backupPagePath => 'المسار';

  @override
  String get backupPageChatsLabel => 'المحادثات';

  @override
  String get backupPageFilesDescription =>
      'مرفقات المحادثات والصور الرمزية والخلفيات والخطوط المخصصة. لاستعادة الصور الرمزية أو الخلفيات، حدّد أيضًا المساعدين أو المزوّدين أو الإعدادات المقابلة.';

  @override
  String get backupPageChooseBackupFolder => 'اختر مجلدًا للنسخ الاحتياطي';

  @override
  String get backupPageChooseExternalFolder =>
      'اختر iCloud Drive أو مجلدًا خارج «على الـ iPhone > Kelivo». الملفات داخل مجلد Kelivo تُحذف مع التطبيق. لم يتم حفظ النسخة الاحتياطية.';

  @override
  String get backupPageChooseNewFile =>
      'اختر اسم ملف جديدًا أو مجلدًا آخر لحفظ نسختك الاحتياطية.';

  @override
  String backupArchiveFileSizeLimit(String name, String limit) {
    return 'ملف النسخة الاحتياطية «$name» يتجاوز الحد المسموح لكل ملف وهو $limit.';
  }

  @override
  String backupArchiveTotalSizeLimit(String limit) {
    return 'حجم النسخة الاحتياطية غير المضغوطة يتجاوز الحد $limit.';
  }

  @override
  String get backupPageFilesLabel => 'الملفات والصور';

  @override
  String get backupPageSettingsSaveFailed =>
      'تعذّر حفظ إعدادات النسخ الاحتياطي. يُرجى المحاولة مرة أخرى.';

  @override
  String get backupPageScopeTitle => 'محتوى النسخ الاحتياطي والاستيراد';

  @override
  String backupPageScopeSelectedCount(int selected, int total) {
    return '$selected/$total';
  }

  @override
  String get backupPageBackupManagementDescription =>
      'اختر ما تريد نسخه احتياطيًا واستيراده. ينطبق على النسخ المحلية وWebDAV وS3. المحتوى غير المحدد يبقى دون تغيير عند الاستيراد. تتضمن المهارات ومساحات العمل ملفاتها الخاصة.';

  @override
  String get backupPageAssistantsLabel => 'المساعدون';

  @override
  String get backupPageProvidersLabel => 'المزوّدون';

  @override
  String get backupPageMcpLabel => 'خوادم MCP';

  @override
  String get backupPageEnvironmentVariablesLabel => 'متغيرات البيئة';

  @override
  String get backupPageSkillsLabel => 'المهارات';

  @override
  String get backupPageWorldBooksLabel => 'كتب العالم';

  @override
  String get backupPageMemoriesLabel => 'الذكريات';

  @override
  String get backupPageQuickPhrasesLabel => 'العبارات السريعة';

  @override
  String get backupPageInstructionsLabel => 'حقن الموجّهات';

  @override
  String get backupPageWorkspacesLabel => 'مساحات العمل';

  @override
  String get backupPageSearchServicesLabel => 'خدمات البحث';

  @override
  String get backupPageSpeechServicesLabel => 'خدمات الصوت';

  @override
  String get backupPageSettingsLabel => 'إعدادات أخرى';

  @override
  String get backupPageTestDone => 'اكتمل الاختبار';

  @override
  String get backupPageTestConnection => 'اختبار';

  @override
  String get backupPageRestartRequired => 'يلزم إعادة التشغيل';

  @override
  String get backupPageRestartContent =>
      'تم الاستيراد بنجاح. أعد تشغيل Kelivo لتطبيقه بأمان.';

  @override
  String backupPageRestartContentWithSkipped(int count) {
    return 'اكتمل الاستيراد، لكن تم تخطي $count محادثة بسبب ترتيب رسائل غير صالح. أعد تشغيل Kelivo لتطبيق البيانات المستوردة بأمان.';
  }

  @override
  String get restartAppFailedMessage =>
      'تعذّر على Kelivo إعادة التشغيل تلقائيًا. أغلقه بالكامل ثم افتحه مرة أخرى.';

  @override
  String get backupRestoreRolledBackTitle => 'تم التراجع عن الاستعادة';

  @override
  String get backupRestoreRolledBackContent =>
      'تعذّر إكمال الاستعادة. تحقق Kelivo من بياناتك السابقة واحتفظ بها.';

  @override
  String get backupRestoreDirectoryBlockedTitle => 'الاستعادة بانتظار مجلد';

  @override
  String get backupRestoreDirectoryBlockedContent =>
      'تعذّر على Windows نقل المجلد أدناه. أغلق الطرفيات أو المحررات أو البرامج الأخرى التي تستخدمه، ثم تابع الاستعادة. إذا بقي محظورًا، فتحقق من أن حسابك يملك صلاحية نقل المجلد. تم الاحتفاظ بتقدم الاستعادة.';

  @override
  String get backupRestoreContinueButton => 'متابعة الاستعادة';

  @override
  String get backupRestoreFailureTitle => 'الاستعادة تحتاج إلى انتباهك';

  @override
  String get backupRestoreFailureContent =>
      'تعذّر على Kelivo التحقق من مجموعة بيانات قديمة أو جديدة كاملة، لذا لم تُفتح بيانات المحادثات. أغلق Kelivo وحاول مرة أخرى. إذا تكرر ذلك، فاحتفظ برمز التشخيص لفريق الدعم.';

  @override
  String get backupRestoreBusinessLeaseUnavailableTitle =>
      'Kelivo قيد التشغيل بالفعل';

  @override
  String get backupRestoreBusinessLeaseUnavailableContent =>
      'بيانات Kelivo لا تزال قيد الاستخدام من عملية أخرى للتطبيق. أغلق أي نافذة Kelivo أخرى، ثم أعد التشغيل. لم تفتح هذه العملية بيانات محادثاتك.';

  @override
  String get databaseUpgradeTitle => 'جارٍ تحديث قاعدة بيانات المحادثات';

  @override
  String get databaseUpgradeStageBackup => 'جارٍ نسخ سجل محادثاتك احتياطيًا';

  @override
  String get databaseUpgradeStageUpdate =>
      'جارٍ تحديث جداول وفهارس قاعدة البيانات';

  @override
  String get databaseUpgradeStageCheck => 'جارٍ فحص قاعدة بيانات المحادثات';

  @override
  String get databaseUpgradeStageRestore =>
      'جارٍ استعادة النسخة الاحتياطية السابقة للترقية';

  @override
  String get databaseUpgradeStageOpen => 'جارٍ فتح Kelivo';

  @override
  String get databaseUpgradeKeepOpen =>
      'قد تستغرق سجلات المحادثات الكبيرة بعض الوقت. يُرجى إبقاء Kelivo مفتوحًا.';

  @override
  String get restoreProgressTitle => 'جارٍ استعادة نسختك الاحتياطية';

  @override
  String get restoreProgressWarning =>
      'أبقِ Kelivo مفتوحًا حتى تنتهي العملية. إذا أغلقته الآن، ستبدأ العملية من جديد عند التشغيل التالي.';

  @override
  String get restoreProgressStageCheckingBackup => 'جارٍ فحص النسخة الاحتياطية';

  @override
  String get restoreProgressStagePreservingCurrentData =>
      'جارٍ حفظ بياناتك الحالية';

  @override
  String get restoreProgressStageInstallingBackup =>
      'جارٍ تثبيت النسخة الاحتياطية';

  @override
  String get restoreProgressStageVerifying => 'جارٍ فحص البيانات المستعادة';

  @override
  String get restoreProgressStageRollingBack => 'جارٍ استعادة بياناتك السابقة';

  @override
  String get restoreProgressStageFinishing => 'جارٍ الإنهاء';

  @override
  String get backupRestoreFailureRestartButton => 'إعادة تشغيل Kelivo';

  @override
  String get backupRestoreFailureCopyButton => 'نسخ رمز التشخيص';

  @override
  String get backupRestoreFailureCopied => 'تم نسخ رمز التشخيص';

  @override
  String backupRestoreFailureDiagnostic(String code) {
    return 'رمز التشخيص: $code';
  }

  @override
  String get startupRecoveryMoreOptions => 'خيارات استرداد إضافية';

  @override
  String get startupRecoveryRepairButton => 'الإصلاح وإعادة التشغيل';

  @override
  String get safeLaunchTitle => 'التشغيل الآمن';

  @override
  String get safeLaunchHint =>
      'ابدأ محادثة جديدة أو أدِر بياناتك دون فتح المحادثات السابقة.';

  @override
  String get safeLaunchNewChat => 'بدء محادثة جديدة';

  @override
  String get safeLaunchChooseAssistant => 'البدء بمساعد آخر';

  @override
  String get safeLaunchDeleteChat => 'حذف محادثة';

  @override
  String get safeLaunchExport => 'تصدير نسخة احتياطية كاملة';

  @override
  String get safeLaunchNoAssistants =>
      'لا يوجد مساعدون بعد. يمكنك بدء محادثة جديدة من التشغيل الآمن.';

  @override
  String get safeLaunchMore => 'تحميل المزيد';

  @override
  String get startupRecoveryExportButton => 'تصدير نسخة من بياناتي';

  @override
  String get startupRecoveryResetButton => 'البدء بقائمة محادثات فارغة';

  @override
  String get startupRecoveryBusy => 'جارٍ العمل…';

  @override
  String get startupRecoveryExportSucceeded => 'تم حفظ نسخة من بياناتك.';

  @override
  String get startupRecoveryExportFailed => 'تعذّر تصدير نسخة من بياناتك.';

  @override
  String get startupRecoveryRepairFailed =>
      'تعذّر إكمال الإصلاح. بياناتك محفوظة؛ اختر نسخة تم التحقق منها أو صدّر بياناتك لمزيد من التشخيص.';

  @override
  String get startupRecoveryResetFailed =>
      'فشلت إعادة التعيين. أغلق Kelivo بالكامل ثم افتحه مرة أخرى.';

  @override
  String get startupRecoveryResetDialogTitle => 'البدء بقائمة محادثات فارغة؟';

  @override
  String get startupRecoveryResetDialogContent =>
      'لن يستعيد هذا محادثاتك السابقة. سيحتفظ Kelivo بقاعدة البيانات الحالية والنسخ الموجودة، ويبدأ قائمة محادثات جديدة فارغة. لاستعادة محادثاتك، ألغِ واختر نسخة محلية.';

  @override
  String get startupRecoveryResetDialogConfirm =>
      'الاحتفاظ بالنسخ والبدء من جديد';

  @override
  String get startupRecoveryResetDialogCancel => 'إلغاء';

  @override
  String get startupRecoveryWhatFailed => 'ما الذي فشل';

  @override
  String get startupRecoveryStageLabel => 'المرحلة';

  @override
  String get startupRecoveryStageRestore => 'بوابة الاستعادة';

  @override
  String get startupRecoveryStageDatabase => 'بدء قاعدة البيانات';

  @override
  String get startupRecoveryDiagnosticLabel => 'رمز التشخيص';

  @override
  String get startupRecoverySchemaLabel => 'إصدار قاعدة البيانات';

  @override
  String startupRecoverySchemaValue(String installed, int expected) {
    return '$installed على القرص · $expected متوقع من هذا الإصدار';
  }

  @override
  String get startupRecoveryAppVersionLabel => 'التطبيق';

  @override
  String get startupRecoveryUnknownValue => 'غير معروف';

  @override
  String get startupRecoveryCollecting => 'جارٍ جمع بيانات التشخيص…';

  @override
  String get startupRecoveryShowDetails => 'إظهار التفاصيل التقنية';

  @override
  String get startupRecoveryHideDetails => 'إخفاء التفاصيل التقنية';

  @override
  String get startupRecoveryCopyReport => 'نسخ التقرير الكامل';

  @override
  String get startupRecoveryReportCopied => 'تم نسخ التقرير الكامل';

  @override
  String get startupRecoveryShareReport => 'تصدير التقرير';

  @override
  String startupRecoveryReportStored(String path) {
    return 'تم حفظ نسخة من هذا التقرير في $path';
  }

  @override
  String startupRecoveryReportSaved(String path) {
    return 'تم حفظ التقرير في $path';
  }

  @override
  String get startupRecoveryReportShared => 'تم تصدير التقرير.';

  @override
  String get startupRecoveryReportSaveFailed => 'تعذّر تصدير التقرير.';

  @override
  String get startupRecoverySectionDataTitle => 'بياناتك';

  @override
  String get startupRecoverySectionDataBody =>
      'يمكنك أيضًا تصدير البيانات المتبقية والاحتفاظ بها في مكان آمن قبل المتابعة.';

  @override
  String startupRecoveryExportSavedTo(String path) {
    return 'تم حفظ نسخة من بياناتك في $path';
  }

  @override
  String get startupRecoverySectionRepairTitle => 'التشخيص والإصلاح';

  @override
  String get startupRecoverySectionRepairBody =>
      'فحص السلامة يقرأ قاعدة البيانات فقط. الإصلاح يمسح البيانات الوصفية المتبقية من تحديث مُنقطع ويعيد محاولة التشغيل؛ ولا يحذف المحادثات أبدًا.';

  @override
  String get startupRecoveryIntegrityButton => 'فحص سلامة قاعدة البيانات';

  @override
  String get startupRecoveryIntegrityHealthy =>
      'لم يجد SQLite أي تلف في ملف قاعدة البيانات.';

  @override
  String startupRecoveryIntegrityDamaged(String detail) {
    return 'أبلغ SQLite عن مشاكل — $detail';
  }

  @override
  String get startupRecoveryIntegrityMissing =>
      'لم يُعثر على ملف قاعدة بيانات في مجلد البيانات.';

  @override
  String get startupRecoveryIntegrityFailed => 'تعذّر تشغيل فحص السلامة.';

  @override
  String get startupRecoveryDangerZone => 'خيارات أخرى';

  @override
  String get startupRecoveryDangerBody =>
      'البدء من جديد يُخفي البيانات الحالية من العرض. سيحتفظ Kelivo بقاعدة البيانات القديمة والنسخ الموجودة للاسترداد. صدّر نسخة من البيانات أولًا إن أمكن.';

  @override
  String get startupRecoveryResetAcknowledge =>
      'أختار المتابعة بقائمة محادثات فارغة دون استعادة محادثاتي الآن.';

  @override
  String get startupDatabaseUpdateRequiredTitle => 'حدّث Kelivo للمتابعة';

  @override
  String get startupDatabaseUpdateRequiredContent =>
      'قاعدة بيانات المحادثات على هذا الجهاز أُنشئت بإصدار أحدث من Kelivo ولا يمكن لهذا الإصدار فتحها. لم تتغير بياناتك. ثبّت أحدث إصدار من Kelivo ثم افتحه مرة أخرى.';

  @override
  String get startupDatabaseUpdateRequiredDowngradeTitle =>
      'إذا كنت تحتاج إصدارًا أقدم';

  @override
  String get startupDatabaseUpdateRequiredDowngradeIntro =>
      'لا يمكن لهذا الإصدار فتح قاعدة البيانات على هذا الجهاز. إذا كان لا بد من الاستمرار في استخدام إصدار أقدم، فاتبع الخطوات أدناه. لا تحذف البيانات هنا أو تستبدلها حتى تأخذ نسخة احتياطية.';

  @override
  String get startupDatabaseUpdateRequiredDowngradeStep1 =>
      'ثبّت أحدث إصدار من Kelivo وافتحه، ثم صدّر نسخة احتياطية من الإعدادات ← النسخ الاحتياطي.';

  @override
  String startupDatabaseUpdateRequiredDowngradeStep2(String url) {
    return 'افتح $url وحوّل تلك النسخة الاحتياطية إلى الإصدار الأقدم الذي تريد استخدامه.';
  }

  @override
  String get startupDatabaseUpdateRequiredDowngradeStep3 =>
      'بعد التأكد من نسخ البيانات الموجودة على هذا الجهاز احتياطيًا، ثبّت الإصدار الأقدم واستورد النسخة المحوّلة.';

  @override
  String get startupDatabaseUpdateRequiredOpenTool => 'فتح أداة التحويل';

  @override
  String backupPageRestoreFailedMessage(String error) {
    return 'فشلت الاستعادة: $error';
  }

  @override
  String backupPageExportFailedMessage(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get backupPageOK => 'حسنًا';

  @override
  String get backupPageCancel => 'إلغاء';

  @override
  String get backupPageSelectImportMode => 'اختر وضع الاستيراد';

  @override
  String get backupPageSelectImportModeDescription =>
      'اختر وضع الاستعادة. تنطبق مفاتيح «إدارة النسخ الاحتياطي» على هذا الاستيراد.';

  @override
  String get backupPageOverwriteMode => 'استبدال كامل';

  @override
  String get backupPageOverwriteModeDescription =>
      'يستبدل المكونات المحددة؛ ويُبقي المكونات غير المحددة والإعدادات المحلية غير المرتبطة. استبدال المحادثات يمسح أيضًا المسودات المحلية غير المرسلة.';

  @override
  String get backupPageMergeMode => 'دمج';

  @override
  String get backupPageMergeModeDescription =>
      'يُبقي البيانات المحلية ويضيف بيانات النسخة الاحتياطية. تُتخطى المحادثات المتطابقة، وتحصل المحادثات المتعارضة على معرّفات جديدة.';

  @override
  String get backupPageRestore => 'استعادة';

  @override
  String get backupPageForwardCompatTitle => 'النسخة الاحتياطية من إصدار أحدث';

  @override
  String backupPageForwardCompatBody(int backupVersion, int currentVersion) {
    return 'أُنشئت هذه النسخة الاحتياطية بإصدار أحدث من Kelivo (تنسيق البيانات $backupVersion؛ وهذا الإصدار يدعم $currentVersion)، ولا تُحدد ما إذا كانت الإصدارات الأقدم تستطيع قراءتها.\n\nيمكنك المتابعة: سيتم تخطي أي شيء لا يتعرف عليه هذا الإصدار، ولن يُعدَّل ملف النسخة الاحتياطية نفسه. لكن إذا غيّر الإصدار الأحدث طريقة تخزين البيانات الموجودة، فقد يُستورد بعض المحتوى بشكل غير صحيح.\n\nتحديث Kelivo أولًا هو الخيار الأكثر أمانًا.';
  }

  @override
  String get backupPageForwardCompatContinue => 'الاستيراد على أي حال';

  @override
  String get backupPageForwardCompatCancel => 'إلغاء';

  @override
  String get backupPageSchemaTooNewMessage =>
      'أُنشئت هذه النسخة الاحتياطية بإصدار أحدث من Kelivo ولا يمكن لهذا الإصدار قراءتها. يُرجى تحديث Kelivo والمحاولة مرة أخرى.';

  @override
  String get backupPageBackupUploaded => 'تم رفع النسخة الاحتياطية';

  @override
  String get backupPageBackup => 'نسخ احتياطي';

  @override
  String get backupPageExporting => 'جارٍ التصدير...';

  @override
  String get backupProgressCancel => 'إلغاء';

  @override
  String get backupProgressCancelled => 'تم الإلغاء';

  @override
  String get backupProgressFailed => 'فشلت العملية';

  @override
  String backupProgressFailedAt(String phase) {
    return 'فشلت أثناء: $phase';
  }

  @override
  String get backupProgressCopyError => 'نسخ الخطأ';

  @override
  String get backupProgressErrorCopied => 'تم نسخ الخطأ';

  @override
  String get backupProgressSkippedTitle =>
      'اكتمل النسخ الاحتياطي مع تخطي بعض العناصر';

  @override
  String backupProgressSkippedMessage(int count) {
    return 'تم تخطي ملفات أو مجلدات غير قابلة للقراءة: $count. لم تُضمَّن في هذه النسخة الاحتياطية.';
  }

  @override
  String get backupProgressPreparing => 'جارٍ التحضير';

  @override
  String get backupProgressScanning => 'جارٍ فحص ملفات النسخة الاحتياطية';

  @override
  String backupProgressDiscoveredFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على $count ملف',
      one: 'تم العثور على ملف واحد',
    );
    return '$_temp0';
  }

  @override
  String get backupProgressCheckingDatabase => 'جارٍ فحص قاعدة البيانات';

  @override
  String get backupProgressChoosingDestination => 'جارٍ اختيار مكان الحفظ';

  @override
  String get backupProgressSavingFile => 'جارٍ حفظ ملف النسخة الاحتياطية';

  @override
  String backupProgressElapsed(String time) {
    return 'الوقت المنقضي $time';
  }

  @override
  String get backupProgressSnapshotting => 'جارٍ إنشاء لقطة لقاعدة البيانات';

  @override
  String get backupProgressPacking => 'جارٍ الحزم';

  @override
  String get backupProgressVerifying => 'جارٍ فحص أرشيف النسخة الاحتياطية';

  @override
  String get backupProgressUploading => 'جارٍ الرفع';

  @override
  String get backupProgressDownloading => 'جارٍ التنزيل';

  @override
  String get backupProgressExtracting => 'جارٍ فك الضغط';

  @override
  String get backupProgressValidating => 'جارٍ فحص ملفات الاستعادة';

  @override
  String get backupProgressReadingSettings => 'جارٍ قراءة الإعدادات';

  @override
  String get backupProgressStaging => 'جارٍ تحضير ملفات الاستعادة';

  @override
  String get backupProgressCommitting => 'جارٍ الاعتماد';

  @override
  String get backupProgressImportingSessions => 'جارٍ استيراد الجلسات';

  @override
  String get backupProgressImportingMessages => 'جارٍ استيراد الرسائل';

  @override
  String get backupProgressMaterializingFiles => 'جارٍ كتابة الملفات';

  @override
  String get backupProgressListingRemote => 'جارٍ عرض النسخ الاحتياطية البعيدة';

  @override
  String get backupProgressFinalizing => 'جارٍ الإنهاء';

  @override
  String backupProgressBytes(String done, String total) {
    return '$done / $total';
  }

  @override
  String backupProgressItems(String done, String total) {
    return '$done / $total';
  }

  @override
  String get backupPageExportToFile => 'نسخ احتياطي الآن';

  @override
  String get backupPageExportToFileSubtitle =>
      'حفظ المحتوى المحدد كملف نسخة احتياطية';

  @override
  String get backupPageImportBackupFile => 'استيراد ملف نسخة احتياطية';

  @override
  String get backupPageImportBackupFileSubtitle =>
      'استيراد ملف نسخة احتياطية محلي';

  @override
  String get backupPageImportFromOtherApps => 'الاستيراد من تطبيقات أخرى';

  @override
  String get backupPageImportFromOtherAppsSubtitle =>
      'نسخ Chatbox الأحدث وCherry Studio 2.x، بالإضافة إلى ChatGPT وClaude وDeepSeek وGemini وGrok وOpen WebUI وNextChat وLobeChat. يتم التحويل محليًا في متصفحك إلى نسخة احتياطية لـ Kelivo؛ ولا يُرفع الملف.';

  @override
  String get backupPageOpenImportToolbox => 'فتح صندوق الأدوات';

  @override
  String backupPageImportToolboxOpenFailed(String url) {
    return 'تعذّر فتح المتصفح. افتح هذا الرابط بنفسك: $url';
  }

  @override
  String get backupPageToolboxImportMergeOnlyHint =>
      'حُوّل هذا الملف بواسطة صندوق الأدوات الرسمي. سيُدمج مع بياناتك الحالية ولن يستبدل المحادثات أو المساعدين الموجودين على هذا الجهاز.';

  @override
  String get backupPageNotSupportedYet => 'غير مدعوم بعد';

  @override
  String get backupPageRemoteBackups => 'النسخ الاحتياطية البعيدة';

  @override
  String get backupPageNoBackups => 'لا توجد نسخ احتياطية';

  @override
  String get backupPageRestoreTooltip => 'استعادة';

  @override
  String get backupPageDeleteTooltip => 'حذف';

  @override
  String get backupPageDeleteConfirmTitle => 'تأكيد الحذف';

  @override
  String backupPageDeleteConfirmContent(Object name) {
    return 'هل أنت متأكد من حذف النسخة الاحتياطية البعيدة «$name»؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get backupPageBackupManagement => 'إدارة النسخ الاحتياطي';

  @override
  String get backupPageWebDavBackup => 'النسخ الاحتياطي عبر WebDAV';

  @override
  String get backupPageWebDavServerSettings => 'إعدادات خادم WebDAV';

  @override
  String get backupPageS3Backup => 'النسخ الاحتياطي عبر S3';

  @override
  String get backupPageS3ServerSettings => 'إعدادات S3';

  @override
  String get backupPageS3Endpoint => 'نقطة الوصول';

  @override
  String get backupPageS3Region => 'المنطقة';

  @override
  String get backupPageS3Bucket => 'الحاوية (Bucket)';

  @override
  String get backupPageS3AccessKeyId => 'معرّف مفتاح الوصول';

  @override
  String get backupPageS3SecretAccessKey => 'مفتاح الوصول السري';

  @override
  String get backupPageS3SessionToken => 'رمز الجلسة (اختياري)';

  @override
  String get backupPageS3Prefix => 'البادئة';

  @override
  String get backupPageS3PathStyle => 'عنونة بنمط المسار';

  @override
  String get backupPageUserAgent => 'User-Agent';

  @override
  String get backupPageUserAgentHint => 'اختياري';

  @override
  String get backupPageSave => 'حفظ';

  @override
  String get backupPageBackupNow => 'نسخ احتياطي الآن';

  @override
  String get backupPageLocalBackup => 'نسخ احتياطي محلي';

  @override
  String get backupPageIosSystemBackupNote =>
      'بيانات Kelivo المحلية مستثناة من نسخ iCloud الاحتياطية للجهاز. قبل تغيير الجهاز أو حذف التطبيق، انسخها احتياطيًا إلى iCloud Drive أو مجلد آخر خارج Kelivo. الملفات في «على الـ iPhone > Kelivo» تُحذف مع التطبيق.';

  @override
  String get backupPageImportFromCherryStudio => 'الاستيراد من Cherry Studio';

  @override
  String backupPageCherryStudioUnsupportedBackupVersion(String version) {
    return 'هذه نسخة احتياطية من Cherry Studio 2.x (إصدار التنسيق $version) ولا يمكن استيرادها مباشرة في التطبيق. حوّلها باستخدام صندوق الأدوات الرسمي إلى نسخة احتياطية لـ Kelivo، ثم استخدم «استيراد ملف نسخة احتياطية» واختر «دمج». يتم التحويل في متصفحك؛ ولا يُرفع الملف.';
  }

  @override
  String backupPageChatboxUnsupportedBackupVersion(String version) {
    return 'هذه نسخة احتياطية أحدث من Chatbox (إصدار التنسيق $version) ولا يمكن استيرادها مباشرة في التطبيق. حوّلها باستخدام صندوق الأدوات الرسمي إلى نسخة احتياطية لـ Kelivo، ثم استخدم «استيراد ملف نسخة احتياطية» واختر «دمج». يتم التحويل في متصفحك؛ ولا يُرفع الملف.';
  }

  @override
  String get backupPageImportFromChatbox => 'الاستيراد من Chatbox';

  @override
  String get backupReminderSectionTitle => 'تذكير النسخ الاحتياطي';

  @override
  String get backupReminderEnableTitle => 'ذكّرني بالنسخ الاحتياطي';

  @override
  String get backupReminderFrequencyTitle => 'التكرار';

  @override
  String get backupReminderTimeTitle => 'وقت التذكير';

  @override
  String get backupReminderTimeInputHint => 'HH:mm';

  @override
  String get backupReminderTimeInvalid => 'أدخل وقتًا من 00:00 إلى 23:59.';

  @override
  String get backupReminderLastBackupTitle => 'آخر نسخة احتياطية';

  @override
  String get backupReminderNextReminderTitle => 'التذكير التالي';

  @override
  String get backupReminderNever => 'أبدًا';

  @override
  String get backupReminderDisabled => 'معطّل';

  @override
  String get backupReminderDueNow => 'مستحق الآن';

  @override
  String get backupReminderEveryDay => 'كل يوم';

  @override
  String get backupReminderEveryThreeDays => 'كل 3 أيام';

  @override
  String get backupReminderEveryWeek => 'كل أسبوع';

  @override
  String get backupReminderEveryFourteenDays => 'كل 14 يومًا';

  @override
  String get backupReminderEveryMonth => 'كل شهر';

  @override
  String backupReminderCustomDays(int days) {
    return 'كل $days يوم';
  }

  @override
  String get backupReminderCustomOption => 'مخصص...';

  @override
  String get backupReminderCustomDialogTitle => 'تكرار مخصص';

  @override
  String get backupReminderCustomDialogDescription =>
      'أدخل عدد الأيام بين تذكيرات النسخ الاحتياطي.';

  @override
  String get backupReminderCustomDaysLabel => 'الأيام';

  @override
  String get backupReminderCustomDaysInvalid => 'أدخل رقمًا من 1 إلى 365.';

  @override
  String get backupReminderSidebarTitle => 'تذكير النسخ الاحتياطي';

  @override
  String get backupReminderSidebarSubtitle => 'حان موعد النسخ الاحتياطي.';

  @override
  String get backupReminderSidebarAction => 'الذهاب إلى النسخ الاحتياطي';

  @override
  String get backupReminderSnoozeTooltip => 'ذكّرني لاحقًا';

  @override
  String get chatHistoryPageTitle => 'سجل المحادثات';

  @override
  String get chatHistoryPageSearchTooltip => 'بحث';

  @override
  String get chatHistoryPageDeleteAllTooltip => 'حذف غير المثبّتة';

  @override
  String get chatHistoryPageDeleteAllDialogTitle =>
      'حذف المحادثات غير المثبّتة';

  @override
  String get chatHistoryPageDeleteAllDialogContent =>
      'هل تريد حذف كل المحادثات غير المثبّتة لهذا المساعد؟ تبقى المحادثات المثبّتة كما هي.';

  @override
  String get chatHistoryPageCancel => 'إلغاء';

  @override
  String get chatHistoryPageDelete => 'حذف';

  @override
  String get chatHistoryPageDeletedAllSnackbar =>
      'تم حذف المحادثات غير المثبّتة';

  @override
  String get chatHistoryPageSearchHint => 'البحث في المحادثات';

  @override
  String get chatHistoryPageNoConversations => 'لا توجد محادثات';

  @override
  String get chatHistoryPagePinnedSection => 'المثبّتة';

  @override
  String get chatHistoryPagePin => 'تثبيت';

  @override
  String get chatHistoryPagePinned => 'مثبّتة';

  @override
  String get messageEditPageTitle => 'تعديل الرسالة';

  @override
  String get messageEditPageSave => 'حفظ';

  @override
  String get messageEditPageSaveAndSend => 'حفظ وإرسال';

  @override
  String get messageEditPageHint => 'أدخل الرسالة…';

  @override
  String get userMessageEditSaveOnly => 'حفظ فقط';

  @override
  String get userMessageEditUnsupportedSnackbar =>
      'هذا المحتوى لا يدعم التعديل';

  @override
  String get userMessageEditOverwriteTitle => 'تنبيه';

  @override
  String get userMessageEditOverwriteContent =>
      'سيستبدل التعديل النص المُدخل حاليًا. هل تريد استبداله؟';

  @override
  String get selectCopyPageTitle => 'تحديد ونسخ';

  @override
  String get selectCopyPageCopyAll => 'نسخ الكل';

  @override
  String get selectCopyPageCopiedAll => 'تم نسخ الكل';

  @override
  String get bottomToolsSheetCamera => 'الكاميرا';

  @override
  String get bottomToolsSheetPhotos => 'الصور';

  @override
  String get bottomToolsSheetUpload => 'رفع';

  @override
  String get bottomToolsSheetClearContext => 'مسح السياق';

  @override
  String get compressContext => 'ضغط السياق';

  @override
  String get compressContextDesc =>
      'حوّل المحادثة السابقة إلى ملخص. تبقى الرسائل الأصلية في المحادثة ويمكنك التراجع في أي وقت.';

  @override
  String get clearContextDesc =>
      'ابدأ من جديد من هنا: تبقى الرسائل السابقة في المحادثة لكنها لن تُرسل إلى النموذج.';

  @override
  String get contextManagement => 'إدارة السياق';

  @override
  String get compressContextFailed => 'لم يكتمل الضغط';

  @override
  String get compressContextNoMessages => 'لا يوجد شيء في هذه المحادثة لضغطه.';

  @override
  String get compressContextNoConversation => 'لا توجد محادثة لضغطها.';

  @override
  String get compressContextNoModel =>
      'لم يُعيَّن نموذج للضغط. اختر نموذجًا سريعًا من الإعدادات.';

  @override
  String get compressContextEmptySummary =>
      'لم ينتج النموذج ملخصًا. جرّب نموذجًا مختلفًا، أو غيّر الخيارات وحاول مرة أخرى.';

  @override
  String get compressContextOptionsTitle => 'ضغط السياق';

  @override
  String get compressContextOptionsDesc =>
      'حوّل الرسائل السابقة إلى ملخص، وهو ما سيراه النموذج في المرة القادمة. تُحفظ المحادثة الأصلية؛ ويمكنك تعديل الملخص أو التراجع عنه.';

  @override
  String get compressContextKeepStart => 'السجل الأقدم';

  @override
  String get compressContextKeepRecent => 'السجل الأحدث';

  @override
  String get compressContextUnlimited => 'كل السجل النشط';

  @override
  String get compressContextMaxCharsLabel => 'الأحرف';

  @override
  String get compressContextInvalidLimit => 'أدخل عدد أحرف موجبًا';

  @override
  String get compressContextStartButton => 'ضغط';

  @override
  String get compressContextModelLabel => 'النموذج';

  @override
  String get compressContextModelUnset => 'اختر نموذجًا';

  @override
  String get compressContextKeepRecentMessages => 'الإبقاء على الأدوار الأخيرة';

  @override
  String get compressContextKeepCountLabel =>
      'عدد رسائل المستخدم الأخيرة المحفوظة';

  @override
  String get compressContextKeepAllMessages =>
      'هذا العدد من الرسائل الأخيرة يغطي المحادثة كاملة، فلا يتبقى شيء لضغطه.';

  @override
  String compressContextEstimatePreview(
    int summarized,
    int kept,
    int minTokens,
    int maxTokens,
    int totalTokens,
  ) {
    return 'سيتم تلخيص $summarized حرف وإبقاء $kept كما هي. حوالي $minTokens–$maxTokens رمز بعد الضغط (الأصل حوالي $totalTokens).';
  }

  @override
  String get bottomToolsSheetLearningMode => 'وضع التعلّم';

  @override
  String get bottomToolsSheetLearningModeDescription =>
      'يساعدك على التعلّم خطوة بخطوة';

  @override
  String get bottomToolsSheetConfigurePrompt => 'إعداد الموجّه';

  @override
  String get bottomToolsSheetPrompt => 'الموجّه';

  @override
  String get bottomToolsSheetPromptHint => 'أدخل نص الموجّه المراد حقنه';

  @override
  String get bottomToolsSheetResetDefault => 'إعادة إلى الافتراضي';

  @override
  String get bottomToolsSheetSave => 'حفظ';

  @override
  String get bottomToolsSheetOcr => 'التعرف على النص في الصور (OCR)';

  @override
  String get messageMoreSheetTitle => 'إجراءات إضافية';

  @override
  String get messageMoreSheetSelectCopy => 'تحديد ونسخ';

  @override
  String get messageMoreSheetRenderWebView => 'عرض كصفحة ويب';

  @override
  String get messageMoreSheetNotImplemented => 'غير مُنفّذ بعد';

  @override
  String get messageMoreSheetEdit => 'تعديل';

  @override
  String get messageMoreSheetShare => 'مشاركة';

  @override
  String get messageMoreSheetSelectMessages => 'تحديد الرسائل';

  @override
  String get messageMoreSheetCreateBranch => 'إنشاء فرع';

  @override
  String get messageMoreSheetDelete => 'حذف هذه النسخة';

  @override
  String get messageMoreSheetDeleteAllVersions => 'حذف كل النسخ';

  @override
  String get reasoningBudgetSheetTitle => 'قوة سلسلة الاستدلال';

  @override
  String get reasoningLevelSheetTitle => 'الاستدلال';

  @override
  String get reasoningLevelAuto => 'تلقائي';

  @override
  String get reasoningLevelAutoSubtitle =>
      'يستخدم الإعداد الافتراضي للنموذج أو المزوّد';

  @override
  String get reasoningLevelOff => 'إيقاف';

  @override
  String get reasoningLevelOn => 'تشغيل';

  @override
  String get reasoningLevelOnSubtitle => 'تفعيل الاستدلال';

  @override
  String get reasoningLevelOffSubtitle => 'إيقاف الاستدلال والإجابة مباشرة';

  @override
  String get reasoningLevelMinimal => 'أدنى';

  @override
  String get reasoningLevelMinimalSubtitle =>
      'استخدام أخف استدلال للإجابة عن الأسئلة';

  @override
  String get reasoningLevelLow => 'منخفض';

  @override
  String get reasoningLevelLowSubtitle =>
      'استخدام استدلال خفيف للإجابة عن الأسئلة';

  @override
  String get reasoningLevelMedium => 'متوسط';

  @override
  String get reasoningLevelMediumSubtitle =>
      'استخدام استدلال معتدل للإجابة عن الأسئلة';

  @override
  String get reasoningLevelHigh => 'عالٍ';

  @override
  String get reasoningLevelHighSubtitle =>
      'استخدام استدلال مكثف للأسئلة المعقدة';

  @override
  String get reasoningLevelXhigh => 'عالٍ جدًا';

  @override
  String get reasoningLevelXhighSubtitle =>
      'استخدام عمق استدلال عالٍ جدًا للمسائل الأصعب';

  @override
  String get reasoningLevelMax => 'أقصى';

  @override
  String get reasoningLevelMaxSubtitle =>
      'استخدام أقصى عمق استدلال لأصعب المسائل';

  @override
  String get reasoningLevelFollowModelDefaultSubtitle =>
      'استخدام افتراضي النموذج عندما لا يحدد المساعد قيمة';

  @override
  String get reasoningLevelNoReasoning => 'هذا النموذج لا يدعم الاستدلال';

  @override
  String get reasoningLevelCustomBudget => 'ميزانية استدلال مخصصة';

  @override
  String get reasoningLevelCustomBudgetHint => 'ميزانية الرموز، مثال: 2048';

  @override
  String get reasoningLevelCompactMin => 'أدنى';

  @override
  String get reasoningLevelCompactLow => 'منخفض';

  @override
  String get reasoningLevelCompactMid => 'متوسط';

  @override
  String get reasoningLevelCompactHigh => 'عالٍ';

  @override
  String get reasoningLevelCompactXhigh => 'عالٍ جدًا';

  @override
  String get reasoningLevelCompactMax => 'أقصى';

  @override
  String reasoningLevelBudgetTokens(String budget) {
    return '$budget رمز';
  }

  @override
  String chatMessageWidgetFileNotFound(String fileName) {
    return 'الملف غير موجود: $fileName';
  }

  @override
  String chatMessageWidgetCannotOpenFile(String message) {
    return 'تعذّر فتح الملف: $message';
  }

  @override
  String chatMessageWidgetOpenFileError(String error) {
    return 'فشل فتح الملف: $error';
  }

  @override
  String get chatMessageWidgetCopiedToClipboard => 'تم النسخ إلى الحافظة';

  @override
  String get chatMessageWidgetResendTooltip => 'إعادة الإرسال';

  @override
  String get chatMessageWidgetMoreTooltip => 'المزيد';

  @override
  String get chatMessageWidgetThinking => 'يفكّر...';

  @override
  String get chatMessageWidgetTranslation => 'الترجمة';

  @override
  String get chatMessageWidgetTranslating => 'جارٍ الترجمة...';

  @override
  String get chatMessageWidgetCitationNotFound => 'مصدر الاقتباس غير موجود';

  @override
  String chatMessageWidgetCannotOpenUrl(String url) {
    return 'تعذّر فتح الرابط: $url';
  }

  @override
  String get chatMessageWidgetOpenLinkError => 'فشل فتح الرابط';

  @override
  String get chatMessageWidgetAttachmentUnavailable => 'المرفق غير متاح';

  @override
  String chatMessageWidgetCitationsTitle(int count) {
    return 'الاقتباسات ($count)';
  }

  @override
  String get chatMessageWidgetSearchResultsTitle => 'نتائج البحث';

  @override
  String get chatMessageWidgetCitationSourcesTitle => 'مصادر الاقتباس';

  @override
  String get chatMessageWidgetRegenerateTooltip => 'إعادة التوليد';

  @override
  String get chatMessageWidgetRegenerateConfirmTitle => 'تأكيد إعادة التوليد';

  @override
  String get chatMessageWidgetRegenerateConfirmContent =>
      'إعادة التوليد تحدّث هذه الرسالة فقط وتُبقي الرسائل التي تحتها. هل تريد المتابعة؟';

  @override
  String get chatMessageWidgetRegenerateConfirmDeleteTrailingContent =>
      'إعادة التوليد ستحذف كل الرسائل التي تحت هذه الرسالة ولا يمكن التراجع عنها. هل تريد المتابعة؟';

  @override
  String get chatMessageWidgetRegenerateConfirmCancel => 'إلغاء';

  @override
  String get chatMessageWidgetRegenerateConfirmOk => 'إعادة التوليد';

  @override
  String get chatMessageWidgetStopTooltip => 'إيقاف';

  @override
  String get chatMessageWidgetSpeakTooltip => 'قراءة بصوت';

  @override
  String get chatMessageWidgetTranslateTooltip => 'ترجمة';

  @override
  String get chatMessageWidgetBuiltinSearchHideNote =>
      'إخفاء بطاقات أداة البحث المدمجة';

  @override
  String get chatMessageWidgetDeepThinking => 'تفكير عميق';

  @override
  String chatMessageWidgetWebSearch(String query) {
    return 'بحث في الويب: $query';
  }

  @override
  String chatMessageWidgetWebFetch(String target) {
    return 'قراءة الصفحة: $target';
  }

  @override
  String get chatMessageWidgetBuiltinSearch => 'البحث المدمج';

  @override
  String get chatMessageWidgetReadClipboard => 'قراءة الحافظة';

  @override
  String get chatMessageWidgetWriteClipboard => 'الكتابة في الحافظة';

  @override
  String get chatMessageWidgetSpeakingTitle => 'جارٍ النطق:';

  @override
  String chatMessageWidgetSpeakText(String text) {
    return 'جارٍ النطق: $text';
  }

  @override
  String get chatMessageWidgetMemoryRead => 'قراءة الذاكرة';

  @override
  String get chatMessageWidgetMemoryUpdate => 'تحديث الذاكرة';

  @override
  String get chatMessageWidgetMemorySearchProfile => 'البحث في الذاكرة';

  @override
  String get chatMessageWidgetMemoryEdit => 'تعديل الذاكرة';

  @override
  String get chatMessageWidgetMemoryDelete => 'حذف الذاكرة';

  @override
  String get chatMessageWidgetUpdateUserProfile => 'تحديث ملف المستخدم';

  @override
  String get chatMessageWidgetChatSearch => 'البحث في المحادثات السابقة';

  @override
  String get chatMessageWidgetCreateMemory => 'إنشاء ذاكرة';

  @override
  String chatMessageWidgetToolCall(String name) {
    return 'استدعاء أداة: $name';
  }

  @override
  String chatMessageWidgetToolResult(String name) {
    return 'نتيجة الأداة: $name';
  }

  @override
  String get chatMessageWidgetNoResultYet => '(لا توجد نتيجة بعد)';

  @override
  String get chatMessageWidgetArguments => 'الوسائط';

  @override
  String get chatMessageWidgetResult => 'النتيجة';

  @override
  String get chatMessageWidgetImages => 'الصور';

  @override
  String chatMessageWidgetCitationsCount(int count) {
    return '$count اقتباس';
  }

  @override
  String chatSelectionSelectedCountTitle(int count) {
    return 'تم تحديد $count رسالة';
  }

  @override
  String get chatSelectionExportTxt => 'TXT';

  @override
  String get chatSelectionExportMd => 'MD';

  @override
  String get chatSelectionExportImage => 'صورة';

  @override
  String get chatSelectionThinkingTools => 'أدوات التفكير';

  @override
  String get chatSelectionThinkingContent => 'محتوى التفكير';

  @override
  String get chatSelectionDeleteSelected => 'حذف المحدد';

  @override
  String get chatSelectionSelectMessagesToDelete =>
      'يُرجى تحديد الرسائل المراد حذفها';

  @override
  String chatSelectionDeleteSelectedConfirm(int count) {
    return 'هل تريد حذف $count من النسخ المحددة؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String chatSelectionDeleteSelectedAllVersionsConfirm(int count) {
    return 'هل تريد حذف كل نسخ $count من الرسائل المحددة؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get messageExportSheetAssistant => 'المساعد';

  @override
  String get messageExportSheetDefaultTitle => 'محادثة جديدة';

  @override
  String get messageExportSheetExporting => 'جارٍ التصدير…';

  @override
  String messageExportSheetExportFailed(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String messageExportSheetExportedAs(String filename) {
    return 'تم التصدير باسم $filename';
  }

  @override
  String get displaySettingsPageEnableDollarLatexTitle =>
      'عرض \$...\$ ضمن السطر';

  @override
  String get displaySettingsPageEnableDollarLatexSubtitle =>
      'عرض الرياضيات ضمن السطر داخل \$...\$';

  @override
  String get displaySettingsPageEnableMathTitle => 'عرض الصيغ الرياضية';

  @override
  String get displaySettingsPageEnableMathSubtitle =>
      'عرض رياضيات LaTeX (ضمن السطر وككتلة)';

  @override
  String get displaySettingsPageMathFontTitle => 'خط الرياضيات';

  @override
  String displaySettingsPageMathFontName(String font) {
    String _temp0 = intl.Intl.selectLogic(font, {
      'stixTwo': 'STIX Two Math',
      'other': 'افتراضي',
    });
    return '$_temp0';
  }

  @override
  String get displaySettingsPageUseLegacyInlineCodeStyleTitle =>
      'النمط القديم للكود ضمن السطر';

  @override
  String get displaySettingsPageUseLegacyInlineCodeStyleSubtitle =>
      'استخدام خلفية أفتح وحدّ رفيع ومسافة أسطر أكبر للكود ضمن السطر.';

  @override
  String get displaySettingsPageUseLegacyCodeBlockStyleTitle =>
      'النمط القديم لكتل الكود';

  @override
  String get displaySettingsPageUseLegacyCodeBlockStyleSubtitle =>
      'استعادة الألوان والزوايا المستديرة والمسافات السابقة لكتل الكود.';

  @override
  String get displaySettingsPageUseLegacyDetailsBlockStyleTitle =>
      'النمط القديم للكتل القابلة للطي';

  @override
  String get displaySettingsPageUseLegacyDetailsBlockStyleSubtitle =>
      'استخدام مسافات أضيق وحدّ أرفع وخلفية أنعم للكتل القابلة للطي في Markdown.';

  @override
  String get displaySettingsPageEnableUserMarkdownTitle =>
      'عرض رسائل المستخدم بتنسيق Markdown';

  @override
  String get displaySettingsPageEnableReasoningMarkdownTitle =>
      'عرض الاستدلال (التفكير) بتنسيق Markdown';

  @override
  String get displaySettingsPageEnableAssistantMarkdownTitle =>
      'عرض رسائل المساعد بتنسيق Markdown';

  @override
  String get displaySettingsPageMobileCodeBlockWrapTitle =>
      'التفاف الأسطر في كتل الكود على الجوال';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockTitle =>
      'طيّ كتل الكود تلقائيًا';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockLinesTitle =>
      'حد الطي التلقائي';

  @override
  String get displaySettingsPageAutoCollapseCodeBlockLinesUnit => 'سطر';

  @override
  String get displaySettingsPageCollapseLongUserMessagesTitle =>
      'طيّ الرسائل الطويلة';

  @override
  String get displaySettingsPageCollapseLongUserMessagesSubtitle =>
      'طيّ رسائل المستخدم التي تتجاوز الحد خلف زر توسيع';

  @override
  String get displaySettingsPageCollapseLongUserMessagesCharsTitle => 'حد الطي';

  @override
  String get displaySettingsPageCollapseLongUserMessagesCharsUnit => 'حرف';

  @override
  String get chatMessageExpandLongText => 'توسيع';

  @override
  String get chatMessageCollapseLongText => 'طيّ';

  @override
  String get messageExportSheetFormatTitle => 'تنسيق التصدير';

  @override
  String get messageExportSheetMarkdown => 'Markdown';

  @override
  String get messageExportSheetSingleMarkdownSubtitle =>
      'تصدير هذه الرسالة كملف Markdown';

  @override
  String get messageExportSheetBatchMarkdownSubtitle =>
      'تصدير الرسائل المحددة كملف Markdown';

  @override
  String get messageExportSheetPlainText => 'نص عادي';

  @override
  String get messageExportSheetSingleTxtSubtitle =>
      'تصدير هذه الرسالة كملف TXT';

  @override
  String get messageExportSheetBatchTxtSubtitle =>
      'تصدير الرسائل المحددة كملف TXT';

  @override
  String get messageExportSheetExportImage => 'تصدير كصورة';

  @override
  String get messageExportSheetSingleExportImageSubtitle =>
      'تحويل هذه الرسالة إلى صورة PNG';

  @override
  String get messageExportSheetBatchExportImageSubtitle =>
      'تحويل الرسائل المحددة إلى صورة PNG';

  @override
  String get messageExportSheetShowThinkingAndToolCards =>
      'إظهار التفكير العميق وبطاقات الأدوات';

  @override
  String get messageExportSheetExpandAllSteps => 'توسيع كل الخطوات';

  @override
  String get messageExportSheetShowThinkingContent => 'إظهار محتوى التفكير';

  @override
  String get messageExportThinkingContentLabel => 'محتوى التفكير';

  @override
  String get messageExportSheetDateTimeWithSecondsPattern =>
      'yyyy-MM-dd HH:mm:ss';

  @override
  String get exportDisclaimerAiGenerated =>
      'محتوى مُنشأ بالذكاء الاصطناعي. يُرجى التحقق منه بعناية.';

  @override
  String get imagePreviewSheetSaveImage => 'حفظ الصورة';

  @override
  String get imagePreviewSheetSaveSuccess => 'تم الحفظ في المعرض';

  @override
  String imagePreviewSheetSaveFailed(String error) {
    return 'فشل الحفظ: $error';
  }

  @override
  String get sideDrawerMenuRename => 'إعادة التسمية';

  @override
  String get sideDrawerMenuPin => 'تثبيت';

  @override
  String get sideDrawerMenuUnpin => 'إلغاء التثبيت';

  @override
  String get sideDrawerMenuRegenerateTitle => 'إعادة توليد العنوان';

  @override
  String get sideDrawerMenuCopy => 'نسخ';

  @override
  String get sideDrawerCopySucceeded => 'تم إنشاء نسخة من المحادثة';

  @override
  String get sideDrawerCopyFailed => 'تعذّر إنشاء نسخة من هذه المحادثة';

  @override
  String get sideDrawerMenuMoveTo => 'نقل إلى';

  @override
  String get sideDrawerMenuDelete => 'حذف';

  @override
  String get sideDrawerMenuSelect => 'تحديد';

  @override
  String sideDrawerSelectionTitle(int count) {
    return 'تم تحديد $count عنصر';
  }

  @override
  String get sideDrawerSelectionSelectAll => 'تحديد الكل';

  @override
  String get sideDrawerSelectionDeselectAll => 'إلغاء تحديد الكل';

  @override
  String get sideDrawerSelectionPin => 'تثبيت';

  @override
  String get sideDrawerSelectionUnpin => 'إلغاء التثبيت';

  @override
  String get sideDrawerSelectionMove => 'نقل';

  @override
  String get sideDrawerSelectionDelete => 'حذف';

  @override
  String get sideDrawerSelectionDeleteConfirmTitle => 'حذف المحادثات';

  @override
  String sideDrawerSelectionDeleteConfirmContent(int count) {
    return 'هل تريد حذف $count محادثة؟';
  }

  @override
  String sideDrawerDeleteSelectedSnackbar(int count) {
    return 'تم حذف $count محادثة';
  }

  @override
  String sideDrawerMoveSelectedSnackbar(int count) {
    return 'تم نقل $count محادثة';
  }

  @override
  String sideDrawerDeleteSnackbar(String title) {
    return 'تم حذف «$title»';
  }

  @override
  String get sideDrawerRenameHint => 'أدخل الاسم الجديد';

  @override
  String get sideDrawerCancel => 'إلغاء';

  @override
  String get sideDrawerOK => 'حسنًا';

  @override
  String get sideDrawerSave => 'حفظ';

  @override
  String get sideDrawerGreetingMorning => 'صباح الخير 👋';

  @override
  String get sideDrawerGreetingNoon => 'مساء الخير 👋';

  @override
  String get sideDrawerGreetingAfternoon => 'مساء الخير 👋';

  @override
  String get sideDrawerGreetingEvening => 'مساء الخير 👋';

  @override
  String get sideDrawerDateToday => 'اليوم';

  @override
  String get sideDrawerDateYesterday => 'أمس';

  @override
  String get sideDrawerDateShortPattern => 'd MMM';

  @override
  String get sideDrawerDateFullPattern => 'd MMM yyyy';

  @override
  String get sideDrawerSearchAssistantsHint => 'البحث في المساعدين';

  @override
  String get sideDrawerPinnedLabel => 'مثبّت';

  @override
  String get sideDrawerHistory => 'السجل';

  @override
  String get sideDrawerSettings => 'الإعدادات';

  @override
  String get sideDrawerChooseAssistantTitle => 'اختر مساعدًا';

  @override
  String get sideDrawerChooseImage => 'اختيار صورة';

  @override
  String get sideDrawerChooseEmoji => 'اختيار رمز تعبيري';

  @override
  String get sideDrawerEnterLink => 'إدخال رابط';

  @override
  String get sideDrawerImportFromQQ => 'استيراد من QQ';

  @override
  String get sideDrawerReset => 'إعادة تعيين';

  @override
  String get providerAvatarChooseBuiltInIcon => 'اختيار أيقونة مدمجة';

  @override
  String get providerAvatarIconDialogTitle => 'اختيار أيقونة مدمجة';

  @override
  String get providerAvatarIconSearchHint => 'البحث في الأيقونات';

  @override
  String get providerAvatarIconNoResults => 'لم يتم العثور على أيقونات';

  @override
  String get providerAvatarInputLobehubIcon => 'إدخال أيقونة LobeHub';

  @override
  String get providerAvatarChooseLobehubIcon => 'إدخال أيقونة LobeHub';

  @override
  String get providerAvatarLobehubDialogTitle => 'إدخال أيقونة LobeHub';

  @override
  String get providerAvatarLobehubDialogHint =>
      'أدخل اسم أيقونة LobeHub، مثال: openai';

  @override
  String get sideDrawerEmojiDialogTitle => 'اختيار رمز تعبيري';

  @override
  String get sideDrawerEmojiDialogHint => 'اكتب أو الصق أي رمز تعبيري';

  @override
  String get sideDrawerImageUrlDialogTitle => 'أدخل رابط الصورة';

  @override
  String get sideDrawerImageUrlDialogHint =>
      'مثال: https://example.com/avatar.png';

  @override
  String get sideDrawerQQAvatarDialogTitle => 'استيراد من QQ';

  @override
  String get sideDrawerQQAvatarInputHint => 'أدخل رقم QQ (من 5 إلى 12 رقمًا)';

  @override
  String get sideDrawerQQAvatarFetchFailed =>
      'تعذّر جلب صورة QQ عشوائية. يُرجى المحاولة مرة أخرى.';

  @override
  String get sideDrawerRandomQQ => 'QQ عشوائي';

  @override
  String get sideDrawerGalleryOpenError =>
      'تعذّر فتح المعرض. جرّب إدخال رابط صورة.';

  @override
  String get sideDrawerGeneralImageError => 'حدث خطأ ما. جرّب إدخال رابط صورة.';

  @override
  String get sideDrawerSetNicknameTitle => 'تعيين الاسم المستعار';

  @override
  String get sideDrawerProfileTitle => 'الملف الشخصي';

  @override
  String get sideDrawerChangeAvatarHint => 'اضغط لتغيير الصورة الرمزية';

  @override
  String get sideDrawerNicknameLabel => 'الاسم المستعار';

  @override
  String get sideDrawerNicknameHint => 'أدخل الاسم المستعار الجديد';

  @override
  String get sideDrawerRename => 'إعادة التسمية';

  @override
  String get chatInputBarHint => 'اكتب رسالة للذكاء الاصطناعي';

  @override
  String get chatInputBarSelectModelTooltip => 'اختيار النموذج';

  @override
  String get chatInputBarOnlineSearchTooltip => 'البحث عبر الإنترنت';

  @override
  String get chatInputBarReasoningStrengthTooltip => 'قوة الاستدلال';

  @override
  String get chatInputBarMcpServersTooltip => 'خوادم MCP';

  @override
  String get chatInputBarToolsTooltip => 'الأدوات';

  @override
  String get chatInputBarMoreTooltip => 'إضافة';

  @override
  String get chatInputBarVoiceInputTooltip => 'الإدخال الصوتي';

  @override
  String get chatInputBarVoiceCancelTooltip => 'تجاهل التسجيل';

  @override
  String get chatInputBarVoiceStopTooltip =>
      'إيقاف وتحويل إلى نص في حقل الإدخال';

  @override
  String get chatInputBarVoiceSendTooltip => 'تحويل إلى نص وإرسال';

  @override
  String get chatInputBarVoiceTranscribing => 'جارٍ التعرّف…';

  @override
  String get chatInputBarVoiceAttachAudioTooltip => 'إيقاف وإرفاق كملف صوتي';

  @override
  String get chatInputBarVoiceSendAudioTooltip => 'إرسال التسجيل';

  @override
  String get chatInputBarVoiceSavingAudio => 'جارٍ حفظ الصوت…';

  @override
  String get audioClipPlayTooltip => 'تشغيل الصوت';

  @override
  String get audioClipPauseTooltip => 'إيقاف مؤقت';

  @override
  String get audioClipPlaybackFailed => 'تعذّر تشغيل هذا الصوت';

  @override
  String get chatInputBarImageProcessing => 'جارٍ معالجة الصورة';

  @override
  String get chatInputBarQueuedPending => 'في قائمة انتظار الإرسال';

  @override
  String get chatInputBarQueuedCancel => 'إلغاء الانتظار';

  @override
  String get chatInputBarInsertNewline => 'سطر جديد';

  @override
  String get chatInputBarExpand => 'توسيع';

  @override
  String get chatInputBarCollapse => 'طيّ';

  @override
  String get contextUsageTitle => 'نافذة السياق';

  @override
  String get contextUsageStateExact => 'دقيق (من آخر رد)';

  @override
  String get contextUsageStateExactCalibrated =>
      'الإجمالي دقيق؛ والتفاصيل مقدّرة بالتناسب';

  @override
  String get contextUsageStateEstimated => 'تقديري';

  @override
  String get contextUsageStateStale => 'قديم، جارٍ التحديث…';

  @override
  String get contextUsageStateComputing => 'جارٍ الحساب…';

  @override
  String get contextUsageStateFailed =>
      'تعذّر حساب الاستخدام. يُرجى المحاولة مرة أخرى.';

  @override
  String get contextUsageStateFailedWithPrevious =>
      'تعذّر التحديث. يتم عرض النتيجة السابقة، وقد تكون قديمة.';

  @override
  String get contextUsageUnavailable => 'الاستخدام غير متاح حاليًا.';

  @override
  String contextUsagePartialSummary(String tokens) {
    return 'تقديريًا $tokens، بالإضافة إلى استخدام غير معروف على الخادم';
  }

  @override
  String get contextUsageBucketNativeCompaction => 'ضغط على الخادم';

  @override
  String get contextUsageUnknownTokens => 'غير معروف';

  @override
  String contextUsageLastRequestInput(String tokens) {
    return 'آخر كمية أُرسلت فعليًا إلى النموذج: $tokens';
  }

  @override
  String get contextUsageStateNone => 'لا توجد بيانات بعد';

  @override
  String get contextUsageBucketSystem => 'موجّه النظام';

  @override
  String get contextUsageBucketInjections => 'حقن التعليمات';

  @override
  String get contextUsageBucketHistory => 'الرسائل';

  @override
  String get contextUsageBucketTools => 'الأدوات المدمجة';

  @override
  String get contextUsageBucketMemory => 'الذاكرة';

  @override
  String get contextUsageBucketWorldBook => 'كتب العالم';

  @override
  String get contextUsageBucketSkills => 'المهارات';

  @override
  String get contextUsageBucketWorkspace => 'مساحة العمل';

  @override
  String get contextUsageBucketSearch => 'موجّه البحث';

  @override
  String get contextUsageBucketMcpTools => 'أدوات MCP';

  @override
  String get contextUsageBucketAttachments => 'المرفقات';

  @override
  String get contextUsageBucketDraft => 'المسودة';

  @override
  String get contextUsageBucketUsed => 'المستخدَم';

  @override
  String get contextUsageFreeSpace => 'المساحة الفارغة';

  @override
  String contextUsageUsedWindow(String used, String window, int percent) {
    return '$used / $window ($percent%)';
  }

  @override
  String get contextUsageNoWindow => 'لم يُعيَّن حد للسياق بعد.';

  @override
  String get contextUsageSetWindow => 'تعيين نافذة السياق';

  @override
  String get contextUsageRefresh => 'تحديث';

  @override
  String get mcpPageBackTooltip => 'رجوع';

  @override
  String get mcpPageAddMcpTooltip => 'إضافة MCP';

  @override
  String get mcpPageNoServers => 'لا توجد خوادم MCP';

  @override
  String get mcpPageErrorDialogTitle => 'خطأ في الاتصال';

  @override
  String get mcpPageErrorNoDetails => 'لا توجد تفاصيل';

  @override
  String get mcpPageClose => 'إغلاق';

  @override
  String get mcpPageReconnect => 'إعادة الاتصال';

  @override
  String get mcpPageStatusConnected => 'متصل';

  @override
  String get mcpPageStatusConnecting => 'جارٍ الاتصال…';

  @override
  String get mcpPageStatusDisconnected => 'غير متصل';

  @override
  String get mcpPageStatusAuthorizationRequired => 'يلزم التفويض';

  @override
  String get mcpPageStatusAuthorizing => 'جارٍ التفويض…';

  @override
  String get mcpPageStatusDisabled => 'معطّل';

  @override
  String get mcpPageOAuthRequired => 'يلزم تسجيل الدخول عبر OAuth';

  @override
  String get mcpPageOAuthSignIn => 'تسجيل الدخول عبر OAuth';

  @override
  String mcpPageToolsCount(int enabled, int total) {
    return 'الأدوات: $enabled/$total';
  }

  @override
  String get mcpPageConnectionFailed => 'فشل الاتصال';

  @override
  String get mcpPageDetails => 'التفاصيل';

  @override
  String get mcpPageDelete => 'حذف';

  @override
  String get mcpPageConfirmDeleteTitle => 'تأكيد الحذف';

  @override
  String get mcpPageConfirmDeleteContent =>
      'يمكن التراجع عن هذا عبر «تراجع». هل تريد الحذف؟';

  @override
  String get mcpPageServerDeleted => 'تم حذف الخادم';

  @override
  String get mcpPageUndo => 'تراجع';

  @override
  String get mcpPageCancel => 'إلغاء';

  @override
  String get mcpConversationSheetTitle => 'خوادم MCP';

  @override
  String get mcpConversationSheetSubtitle =>
      'اختر الخوادم المفعّلة لهذه المحادثة';

  @override
  String get mcpConversationSheetSelectAll => 'تحديد الكل';

  @override
  String get mcpConversationSheetClearAll => 'مسح';

  @override
  String get mcpConversationSheetNoRunning => 'لا توجد خوادم MCP قيد التشغيل';

  @override
  String get mcpConversationSheetConnected => 'متصل';

  @override
  String mcpConversationSheetToolsCount(int enabled, int total) {
    return 'الأدوات: $enabled/$total';
  }

  @override
  String get mcpServerEditSheetEnabledLabel => 'مفعّل';

  @override
  String get mcpServerEditSheetNameLabel => 'الاسم';

  @override
  String get mcpServerEditSheetTransportLabel => 'طريقة النقل';

  @override
  String get mcpServerEditSheetUrlLabel => 'رابط الخادم';

  @override
  String get mcpServerEditSheetCustomHeadersTitle => 'ترويسات مخصصة';

  @override
  String get mcpServerEditSheetHeaderNameLabel => 'اسم الترويسة';

  @override
  String get mcpServerEditSheetHeaderNameHint => 'مثال: Authorization';

  @override
  String get mcpServerEditSheetHeaderValueLabel => 'قيمة الترويسة';

  @override
  String get mcpServerEditSheetHeaderValueHint => 'مثال: Bearer xxxxxx';

  @override
  String get mcpServerEditSheetRemoveHeaderTooltip => 'إزالة';

  @override
  String get mcpServerEditSheetAddHeader => 'إضافة ترويسة';

  @override
  String get mcpServerEditSheetTitleEdit => 'تعديل MCP';

  @override
  String get mcpServerEditSheetTitleAdd => 'إضافة MCP';

  @override
  String get mcpServerEditSheetSyncToolsTooltip => 'مزامنة الأدوات';

  @override
  String get mcpServerEditSheetTabBasic => 'أساسي';

  @override
  String get mcpServerEditSheetTabTools => 'الأدوات';

  @override
  String get mcpServerEditSheetNoToolsHint =>
      'لا توجد أدوات، اضغط تحديث للمزامنة';

  @override
  String get mcpServerEditSheetCancel => 'إلغاء';

  @override
  String get mcpServerEditSheetSave => 'حفظ';

  @override
  String get mcpServerEditSheetUrlRequired => 'يُرجى إدخال رابط الخادم';

  @override
  String get defaultModelPageBackTooltip => 'رجوع';

  @override
  String get defaultModelPageTitle => 'النموذج الافتراضي';

  @override
  String get defaultModelPageChatModelTitle => 'نموذج المحادثة';

  @override
  String get defaultModelPageChatModelSubtitle =>
      'نموذج المحادثة الافتراضي العام';

  @override
  String get defaultModelPageTitleModelTitle => 'نموذج تلخيص العناوين';

  @override
  String get defaultModelPageTitleModelSubtitle =>
      'يلخّص عناوين المحادثات باستخدام نموذج المحادثة الحالي افتراضيًا، أو نموذج تختاره. ويستخدمه قسم «الإنشاء» أيضًا لتسمية المواضيع تلقائيًا.';

  @override
  String get titleModelThinkingTitle => 'تفعيل التفكير';

  @override
  String get defaultModelPageSummaryModelTitle => 'نموذج التلخيص';

  @override
  String get defaultModelPageSummaryModelSubtitle =>
      'يُستخدم لإنشاء ملخصات المحادثات؛ يُفضّل استخدام نماذج سريعة ورخيصة';

  @override
  String get defaultModelPageSuggestionModelTitle => 'نموذج اقتراحات المحادثة';

  @override
  String get defaultModelPageSuggestionModelSubtitle =>
      'يولّد فقاعات اقتراحات للمتابعة باستخدام نموذج المحادثة الحالي أو نموذج تختاره. معطّل افتراضيًا.';

  @override
  String get assistantEditRecentChatsSummaryFrequencyTitle =>
      'تكرار تحديث الملخص';

  @override
  String get assistantEditRecentChatsSummaryFrequencyDescription =>
      'تحديث ملخصات المحادثات الأخيرة بعد عدد الرسائل الجديدة المحدد.';

  @override
  String assistantEditRecentChatsSummaryFrequencyOption(int count) {
    return 'كل $count';
  }

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomButton => 'مخصص';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomTitle =>
      'تكرار تلخيص مخصص';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomDescription =>
      'أدخل عدد الرسائل الجديدة التي يجب أن تتراكم قبل تحديث ملخص المحادثات الأخيرة.';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomLabel =>
      'عدد الرسائل الجديدة';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomHint =>
      'أدخل رقمًا أكبر من 0';

  @override
  String get assistantEditRecentChatsSummaryFrequencyCustomInvalid =>
      'يُرجى إدخال عدد صحيح أكبر من 0';

  @override
  String get defaultModelPageTranslateModelTitle => 'نموذج الترجمة';

  @override
  String get defaultModelPageTranslateModelSubtitle =>
      'يُستخدم لترجمة محتوى الرسائل؛ يُفضّل استخدام نماذج سريعة ودقيقة';

  @override
  String get defaultModelPageOcrModelTitle => 'نموذج OCR';

  @override
  String backgroundTaskFailed(String task, String error) {
    return 'فشل $task: $error';
  }

  @override
  String get defaultModelPageOcrModelSubtitle =>
      'يُستخدم لاستخراج النصوص والأوصاف من الصور';

  @override
  String get defaultModelPageOcrModelRequiresImageInput =>
      'اختر نموذجًا يدعم إدخال الصور لاستخدامه في OCR';

  @override
  String get defaultModelPagePromptLabel => 'الموجّه';

  @override
  String get defaultModelPageTitlePromptHint =>
      'أدخل قالب الموجّه لتلخيص العناوين';

  @override
  String get defaultModelPageSummaryPromptHint =>
      'أدخل قالب الموجّه لإنشاء الملخصات';

  @override
  String get defaultModelPageSuggestionPromptHint =>
      'أدخل قالب الموجّه لاقتراحات المحادثة';

  @override
  String get defaultModelPageTranslatePromptHint => 'أدخل قالب الموجّه للترجمة';

  @override
  String get defaultModelPageOcrPromptHint =>
      'أدخل قالب الموجّه لفهم الصور عبر OCR';

  @override
  String get defaultModelPageResetDefault => 'إعادة إلى الافتراضي';

  @override
  String get defaultModelPageDisable => 'تعطيل';

  @override
  String get defaultModelPageSave => 'حفظ';

  @override
  String defaultModelPageTitleVars(String contentVar, String localeVar) {
    return 'المتغيرات: المحتوى: $contentVar، اللغة: $localeVar';
  }

  @override
  String defaultModelPageSummaryVars(
    String previousSummaryVar,
    String userMessagesVar,
  ) {
    return 'المتغيرات: الملخص السابق: $previousSummaryVar، الرسائل الجديدة: $userMessagesVar';
  }

  @override
  String defaultModelPageSuggestionVars(String contentVar, String localeVar) {
    return 'المتغيرات: المحادثة: $contentVar، اللغة: $localeVar';
  }

  @override
  String get defaultModelPageCompressModelTitle => 'نموذج الضغط';

  @override
  String get defaultModelPageCompressModelSubtitle =>
      'النموذج المستخدم لتلخيص المحادثات الطويلة. عادةً يكفي نموذج سريع.';

  @override
  String get defaultModelPageCompressPromptHint =>
      'أدخل الموجّه المستخدم عند الضغط.';

  @override
  String defaultModelPageCompressVars(String contentVar, String localeVar) {
    return 'المتغيرات: المحادثة $contentVar، اللغة $localeVar';
  }

  @override
  String defaultModelPageTranslateVars(String sourceVar, String targetVar) {
    return 'المتغيرات: النص المصدر: $sourceVar، اللغة الهدف: $targetVar';
  }

  @override
  String get defaultModelPageUseCurrentModel => 'استخدام نموذج المحادثة الحالي';

  @override
  String get defaultModelPageNotEnabled => 'غير مفعّل';

  @override
  String get translatePagePasteButton => 'لصق';

  @override
  String get translatePageCopyResult => 'نسخ النتيجة';

  @override
  String get translatePageClearAll => 'مسح الكل';

  @override
  String get translatePageInputHint => 'أدخل النص المراد ترجمته…';

  @override
  String get translatePageOutputHint => 'تظهر الترجمة هنا…';

  @override
  String get modelDetailSheetAddModel => 'إضافة نموذج';

  @override
  String get modelDetailSheetEditModel => 'تعديل النموذج';

  @override
  String get modelDetailSheetBasicTab => 'أساسي';

  @override
  String get modelDetailSheetAdvancedTab => 'متقدم';

  @override
  String get modelDetailSheetBuiltinToolsTab => 'الأدوات المدمجة';

  @override
  String get modelDetailSheetModelIdLabel => 'معرّف النموذج';

  @override
  String get modelDetailSheetModelIdHint =>
      'مطلوب، يُفضّل استخدام أحرف صغيرة/أرقام/شرطات';

  @override
  String get modelDetailSheetModelNameLabel => 'اسم النموذج';

  @override
  String get modelDetailSheetModelTypeLabel => 'نوع النموذج';

  @override
  String get modelDetailSheetChatType => 'محادثة';

  @override
  String get modelDetailSheetEmbeddingType => 'تضمين';

  @override
  String get modelDetailSheetInputModesLabel => 'أنماط الإدخال';

  @override
  String get modelDetailSheetOutputModesLabel => 'أنماط الإخراج';

  @override
  String get modelDetailSheetAbilitiesLabel => 'القدرات';

  @override
  String get modelDetailSheetTextMode => 'نص';

  @override
  String get modelDetailSheetImageMode => 'صورة';

  @override
  String get modelDetailSheetToolsAbility => 'الأدوات';

  @override
  String get modelDetailSheetReasoningAbility => 'الاستدلال';

  @override
  String get modelDetailSheetCustomHeadersTitle => 'ترويسات مخصصة';

  @override
  String get modelDetailSheetAddHeader => 'إضافة ترويسة';

  @override
  String get modelDetailSheetCustomBodyTitle => 'محتوى طلب مخصص';

  @override
  String get modelFetchTitle => 'جلب النماذج';

  @override
  String get modelFetchSearchHint => 'البحث في أسماء النماذج أو معرّفات API';

  @override
  String get modelFetchAdded => 'مضاف';

  @override
  String get modelTypeDecision => 'قرار';

  @override
  String get modelFetchNotAdded => 'غير مضاف';

  @override
  String get modelFetchRefresh => 'الجلب مرة أخرى';

  @override
  String get modelFetchFailed => 'تعذّر جلب النماذج';

  @override
  String get modelFetchFailureHint =>
      'تحقق من مفتاح API ورابط المزوّد واتصالك بالإنترنت.';

  @override
  String modelFetchSummary(int added, int total) {
    return 'أُضيف $added / $total';
  }

  @override
  String modelFetchDesktopSummary(int added, int total) {
    return 'أُضيف $added / $total نموذج · تُحفظ التغييرات فورًا';
  }

  @override
  String modelFetchFilteredSummary(int added, int total) {
    return '$total نتيجة · أُضيف $added';
  }

  @override
  String get modelFetchRemoveAll => 'إزالة الكل';

  @override
  String get modelFetchInvertTooltip => 'عكس التحديد';

  @override
  String get modelDetailSheetSaveFailedMessage =>
      'فشل الحفظ. يُرجى المحاولة مرة أخرى.';

  @override
  String get modelDetailSheetAddBody => 'إضافة عنصر';

  @override
  String get modelDetailSheetBuiltinToolsDescription =>
      'تعتمد الأدوات المدمجة على المزوّد ونمط الـ API.';

  @override
  String get modelDetailSheetUrlContextTool => 'سياق الروابط';

  @override
  String get modelDetailSheetUrlContextToolDescription =>
      'تفعيل قراءة محتوى الروابط';

  @override
  String get modelDetailSheetCodeExecutionTool => 'تنفيذ الكود';

  @override
  String get modelDetailSheetCodeExecutionToolDescription =>
      'تفعيل أداة تنفيذ الكود';

  @override
  String get modelDetailSheetYoutubeTool => 'YouTube';

  @override
  String get modelDetailSheetYoutubeToolDescription =>
      'تفعيل قراءة روابط YouTube (اكتشاف الروابط في الموجّهات تلقائيًا)';

  @override
  String get modelDetailSheetOpenaiBuiltinToolsResponsesOnlyHint =>
      'يتطلب OpenAI Responses API.';

  @override
  String get modelDetailSheetWebFetchTool => 'جلب صفحات الويب';

  @override
  String get modelDetailSheetOpenrouterWebFetchToolDescription =>
      'تفعيل أداة جلب صفحات الويب من خادم OpenRouter';

  @override
  String get modelDetailSheetClaudeWebFetchToolDescription =>
      'السماح لـ Claude بجلب الصفحات وملفات PDF من الروابط في المحادثة';

  @override
  String get modelDetailSheetClaudeCodeExecutionToolDescription =>
      'السماح لـ Claude بتشغيل Python وBash في بيئة Anthropic المعزولة';

  @override
  String get modelDetailSheetOpenrouterShellTool => 'Shell';

  @override
  String get modelDetailSheetOpenrouterShellToolDescription =>
      'تشغيل أوامر Shell في بيئة معزولة مستضافة';

  @override
  String get modelDetailSheetOpenaiCodeInterpreterTool => 'مفسّر الكود';

  @override
  String get modelDetailSheetOpenaiCodeInterpreterToolDescription =>
      'تفعيل أداة مفسّر الكود (حاوية تلقائية، حد الذاكرة 4g)';

  @override
  String get modelDetailSheetOpenaiImageGenerationTool => 'توليد الصور';

  @override
  String get modelDetailSheetOpenaiImageGenerationToolDescription =>
      'تفعيل أداة توليد الصور';

  @override
  String get modelDetailSheetCancelButton => 'إلغاء';

  @override
  String get modelDetailSheetAddButton => 'إضافة';

  @override
  String get modelDetailSheetConfirmButton => 'تأكيد';

  @override
  String get modelDetailSheetInvalidIdError =>
      'يُرجى إدخال معرّف نموذج صالح (حرفان على الأقل)';

  @override
  String get modelDetailSheetHeaderKeyHint => 'مفتاح الترويسة';

  @override
  String get modelDetailSheetHeaderValueHint => 'قيمة الترويسة';

  @override
  String get modelDetailSheetBodyKeyHint => 'مفتاح المحتوى';

  @override
  String get modelDetailSheetBodyJsonHint => 'JSON المحتوى';

  @override
  String get modelSpecFormSourceCustom => 'مخصص';

  @override
  String get modelSpecFormSourceCatalog => 'الكتالوج';

  @override
  String get modelSpecFormSourceInferred => 'مُستنتج';

  @override
  String get modelSpecFormSourceDefault => 'افتراضي';

  @override
  String get modelSpecFormReset => 'إعادة إلى الافتراضي';

  @override
  String get modelSpecFormModalitiesSection => 'الوسائط والقدرات';

  @override
  String get modelSpecFormImageType => 'صورة';

  @override
  String get modelSpecFormAudioMode => 'صوت';

  @override
  String get modelSpecFormVideoMode => 'فيديو';

  @override
  String get modelSpecFormPdfMode => 'PDF';

  @override
  String get modelSpecFormStructuredOutputAbility => 'إخراج منظّم';

  @override
  String get modelSpecFormReasoningSection => 'الاستدلال';

  @override
  String get modelSpecFormDialect => 'الصيغة';

  @override
  String get modelSpecFormDialectNone => 'بلا';

  @override
  String get modelSpecFormDialectNoneSubtitle => 'بدون حقول استدلال';

  @override
  String get modelSpecFormDialectOpenaiReasoningEffort =>
      'OpenAI reasoning effort';

  @override
  String get modelSpecFormDialectOpenaiReasoningEffortSubtitle =>
      'reasoning_effort';

  @override
  String get modelSpecFormDialectOpenaiResponsesReasoning =>
      'OpenAI Responses reasoning';

  @override
  String get modelSpecFormDialectOpenaiResponsesReasoningSubtitle =>
      'reasoning.effort';

  @override
  String get modelSpecFormDialectOpenrouterReasoning => 'OpenRouter reasoning';

  @override
  String get modelSpecFormDialectOpenrouterReasoningSubtitle => 'reasoning';

  @override
  String get modelSpecFormDialectAnthropicBudget => 'Anthropic budget';

  @override
  String get modelSpecFormDialectAnthropicBudgetSubtitle =>
      'thinking.budget_tokens';

  @override
  String get modelSpecFormDialectAnthropicAdaptiveEffort =>
      'Anthropic adaptive effort';

  @override
  String get modelSpecFormDialectAnthropicAdaptiveEffortSubtitle =>
      'thinking + output_config.effort';

  @override
  String get modelSpecFormDialectAnthropicBetweenTools =>
      'Anthropic adaptive / between_tools';

  @override
  String get modelSpecFormDialectAnthropicBetweenToolsSubtitle =>
      'تفكير تكيّفي؛ وضع الإيقاف يستخدم between_tools';

  @override
  String get modelSpecFormDialectAnthropicEffort => 'Anthropic effort';

  @override
  String get modelSpecFormDialectAnthropicEffortSubtitle =>
      'thinking + output_config.effort';

  @override
  String get modelSpecFormDialectGeminiThinkingBudget =>
      'Gemini thinking budget';

  @override
  String get modelSpecFormDialectGeminiThinkingBudgetSubtitle =>
      'thinkingConfig.thinkingBudget';

  @override
  String get modelSpecFormDialectGeminiThinkingLevel => 'Gemini thinking level';

  @override
  String get modelSpecFormDialectGeminiThinkingLevelSubtitle =>
      'thinkingConfig.thinkingLevel';

  @override
  String get modelSpecFormDialectQwenEnableThinking => 'Qwen enable thinking';

  @override
  String get modelSpecFormDialectQwenEnableThinkingSubtitle =>
      'enable_thinking';

  @override
  String get modelSpecFormDialectThinkingType => 'Thinking type';

  @override
  String get modelSpecFormDialectThinkingTypeSubtitle => 'thinking.type';

  @override
  String get modelSpecFormDialectSiliconflowEnableThinking =>
      'SiliconFlow enable thinking';

  @override
  String get modelSpecFormDialectSiliconflowEnableThinkingSubtitle =>
      'enable_thinking';

  @override
  String get modelSpecFormDialectInternThinkingMode => 'Intern thinking mode';

  @override
  String get modelSpecFormDialectInternThinkingModeSubtitle => 'thinking_mode';

  @override
  String get modelSpecFormDialectChatTemplateKwargs => 'Chat template kwargs';

  @override
  String get modelSpecFormDialectChatTemplateKwargsSubtitle =>
      'chat_template_kwargs.enable_thinking';

  @override
  String get modelSpecFormDialectKimiThinking => 'Kimi thinking';

  @override
  String get modelSpecFormDialectKimiThinkingSubtitle => 'thinking';

  @override
  String get modelSpecFormDialectCustom => 'JSON مخصص';

  @override
  String get modelSpecFormDialectCustomSubtitle => 'تعديل JSON لكل مستوى';

  @override
  String get modelSpecFormLevels => 'المستويات المدعومة';

  @override
  String get modelSpecFormCanDisable => 'السماح بالتعطيل';

  @override
  String get modelSpecFormDefaultLevel => 'المستوى الافتراضي';

  @override
  String get modelSpecFormBudgets => 'ميزانيات الرموز';

  @override
  String modelSpecFormBudgetPlaceholder(String tokens) {
    return '$tokens';
  }

  @override
  String modelSpecFormCustomPatch(String level) {
    return 'تعديل JSON ($level)';
  }

  @override
  String get modelSpecFormCustomPatchHint => 'مثال: reasoning_effort: high';

  @override
  String get modelSpecFormInvalidJson =>
      'يجب أن يكون تعديل الاستدلال المخصص كائن JSON صالحًا';

  @override
  String get modelSpecFormInvalidNumber => 'يُرجى إدخال رقم صالح';

  @override
  String get modelSpecFormStrategySection => 'الاستراتيجية';

  @override
  String get modelSpecFormSampling => 'معاملات العيّنات';

  @override
  String get modelSpecFormRequestQuirks => 'توافق الطلبات';

  @override
  String get modelSpecFormDynamicWebSearch => 'أدوات بحث بتصفية ديناميكية';

  @override
  String get modelSpecFormDynamicWebSearchSubtitle =>
      'عند تفعيل التصفية الديناميكية، تُرسل أدوات البحث والجلب من الويب بإصدار 2026-03-18';

  @override
  String get modelSpecFormRemoteImageUrls => 'روابط الصور البعيدة';

  @override
  String get modelSpecFormRemoteImageUrlsSubtitle =>
      'إرسال روابط الصور http(s) كما هي؛ عند الإيقاف تُحذف الروابط البعيدة وتُرسل الصور المحلية فقط';

  @override
  String get modelSpecFormResponseSpeedTiers => 'مستويات سرعة الاستجابة';

  @override
  String get modelSpecFormResponseSpeedTiersSubtitle =>
      'خصّص مستويات التسريع التي يعرضها هذا النموذج في المحادثات. امسح الاثنين لعرض «القياسي» فقط.';

  @override
  String get modelSpecFormPromptCacheControl => 'علامة التخزين المؤقت للموجّه';

  @override
  String get modelSpecFormPromptCacheControlSubtitle =>
      'عند تفعيل التخزين المؤقت للموجّه، يُضاف cache_control إلى طلبات OpenRouter';

  @override
  String get modelSpecFormSamplingAlways => 'دائمًا';

  @override
  String get modelSpecFormSamplingAlwaysSubtitle =>
      'الإبقاء على درجة الحرارة وحقول العيّنات الأخرى';

  @override
  String get modelSpecFormSamplingOnlyWhenReasoningOff =>
      'فقط عند إيقاف الاستدلال';

  @override
  String get modelSpecFormSamplingOnlyWhenReasoningOffSubtitle =>
      'إزالة حقول العيّنات أثناء تفكير النموذج';

  @override
  String get modelSpecFormSamplingNever => 'أبدًا';

  @override
  String get modelSpecFormSamplingNeverSubtitle => 'إزالة حقول العيّنات دائمًا';

  @override
  String get modelSpecFormReplay => 'إعادة إرسال الاستدلال';

  @override
  String get modelSpecFormReplayNone => 'بلا';

  @override
  String get modelSpecFormReplayNoneSubtitle =>
      'عدم إرسال الاستدلال السابق إلى النموذج';

  @override
  String get modelSpecFormReplayToolTurns => 'أدوار الأدوات';

  @override
  String get modelSpecFormReplayToolTurnsSubtitle =>
      'إعادة إرسال الاستدلال في أدوار استدعاء الأدوات';

  @override
  String get modelSpecFormReplayAll => 'الكل';

  @override
  String get modelSpecFormReplayAllSubtitle =>
      'إعادة إرسال الاستدلال في كل دور متابعة';

  @override
  String get modelSpecFormReplayField => 'حقل الإعادة';

  @override
  String get modelSpecFormReplayFieldReasoningContent => 'reasoning_content';

  @override
  String get modelSpecFormReplayFieldReasoning => 'reasoning';

  @override
  String get modelSpecFormReplayFieldReasoningDetails => 'reasoning_details';

  @override
  String get modelSpecFormLimitsSection => 'الحدود';

  @override
  String get modelSpecFormLimitsPricingSection => 'الحدود والتسعير';

  @override
  String get modelSpecFormContextWindow => 'نافذة السياق';

  @override
  String get modelSpecFormMaxOutput => 'الحد الأقصى للإخراج';

  @override
  String get modelSpecFormPricingSection => 'التسعير / مليون';

  @override
  String get modelSpecFormPricingInput => 'الإدخال';

  @override
  String get modelSpecFormPricingOutput => 'الإخراج';

  @override
  String get modelSpecFormPricingCacheRead => 'قراءة الذاكرة المؤقتة';

  @override
  String get modelSpecFormPricingCacheWrite => 'كتابة الذاكرة المؤقتة';

  @override
  String get modelSpecFormCurrency => 'العملة';

  @override
  String get modelSpecFormAdvancedSection => 'الطلب';

  @override
  String get modelSelectSheetDesktopSearchHint =>
      'البحث باسم النموذج أو المعرّف أو المزوّد…';

  @override
  String get modelSelectSheetCollapseAll => 'طيّ كل المجموعات';

  @override
  String get modelSelectSheetExpandAll => 'توسيع كل المجموعات';

  @override
  String get modelSelectSheetSort => 'ترتيب';

  @override
  String get modelSelectSheetDragToReorder => 'اسحب لإعادة الترتيب';

  @override
  String get modelSelectSheetNoMatches => 'لا توجد نماذج مطابقة';

  @override
  String get modelSelectSheetNoMatchesHint =>
      'جرّب مسح البحث أو تغيير فلتر القدرات.';

  @override
  String get modelSelectSheetResetFilters => 'مسح الفلاتر';

  @override
  String get modelSelectSheetKeyMove => 'تنقّل';

  @override
  String get modelSelectSheetKeyFold => 'طيّ المجموعة';

  @override
  String get modelSelectSheetRightClick => 'نقر يمين';

  @override
  String get modelSelectSheetEditParameters => 'تعديل المعاملات';

  @override
  String modelSelectSheetAssistantModel(String model) {
    return 'المساعد: $model';
  }

  @override
  String get modelSelectSheetSearchHint => 'البحث في النماذج أو المزوّدين';

  @override
  String get modelSelectSheetFavoritesSection => 'المفضلة';

  @override
  String get modelSelectSheetFollowAssistant =>
      'اتباع النموذج الافتراضي للمساعد';

  @override
  String get modelSelectSheetFavoriteTooltip => 'مفضّل';

  @override
  String get modelSelectSheetChatType => 'محادثة';

  @override
  String get modelSelectSheetEmbeddingType => 'تضمين';

  @override
  String get providerDetailPageShareTooltip => 'مشاركة';

  @override
  String get providerDetailPageDeleteProviderTooltip => 'حذف المزوّد';

  @override
  String get providerDetailPageDeleteProviderTitle => 'حذف المزوّد';

  @override
  String get providerDetailPageDeleteProviderContent =>
      'هل أنت متأكد من حذف هذا المزوّد؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get providerDetailPageCancelButton => 'إلغاء';

  @override
  String get providerDetailPageDeleteButton => 'حذف';

  @override
  String get providerDetailPageProviderDeletedSnackbar => 'تم حذف المزوّد';

  @override
  String get providerDetailPageConfigTab => 'الإعداد';

  @override
  String get providerDetailPageModelsTab => 'النماذج';

  @override
  String get providerDetailPageMore => 'المزيد';

  @override
  String get providerDetailPageCustomRequestTitle => 'طلب مخصص';

  @override
  String get providerDetailPageCustomRequestDescription =>
      'ينطبق على كل نماذج هذا المزوّد. إعدادات النموذج تتقدم على هذه القيم، وهذه القيم تتقدم على إعدادات المساعد.';

  @override
  String get providerDetailPageNetworkTab => 'الشبكة';

  @override
  String get providerDetailPageEnabledTitle => 'مفعّل';

  @override
  String get providerDetailPageManageSectionTitle => 'الإدارة';

  @override
  String get providerDetailPageNameLabel => 'الاسم';

  @override
  String get providerDetailPageApiKeyHint => 'اتركه فارغًا لاستخدام الافتراضي';

  @override
  String get providerSponsorSeanAiDescription =>
      'ابدأ المحادثة فورًا مع 20 تجربة مجانية، بدون تسجيل أو مفتاح API. الخطط الشهرية على الموقع الرسمي توفر محادثات غير محدودة دون احتساب رصيد. سجّل وسجّل حضورك يوميًا لتحصل على رصيد مجاني. تتوفر نماذج شائعة منها Rumeng (入梦) وDeepSeek وGemini وClaude للمؤانسة والكتابة الإبداعية والمحادثات اليومية.';

  @override
  String get providerSponsorX6AiDescription =>
      'مفتاح API واحد لـ Claude وGPT وGemini وDeepSeek وGrok وغيرها، ومتوافق تمامًا مع OpenAI. الاشتراكات تبدأ من 5\$ فقط شهريًا، أي نحو 1 يوان يوميًا. تطبيقات لـ Windows وMac وAndroid وiPhone وHarmonyOS، بلا إعداد ويعمل مباشرة ومناسب للمبتدئين. سجّل واحصل على خصم 20% على أول شحن.';

  @override
  String get providerSponsorMumuApiDescription =>
      'يوفر Mumu API وصولًا مباشرًا ومستقرًا إلى نماذج GPT وClaude وGemini الأصلية وغيرها من النماذج الرائدة، مع تحويل رصيد شفاف بنسبة 1:1 وبدون تخزين للمحادثات.\nأدخل kelivo للحصول على رصيد حصري لفترة محدودة!';

  @override
  String get providerSponsorXinyunDescription =>
      'يستضيف 芯云 نماذجه بنفسه للمؤانسة العاطفية بالذكاء الاصطناعي. نموذجه الأكثر تعاطفًا deepseek v3.2-wj يتفوق على Gemini في المؤانسة العاطفية.';

  @override
  String get providerDetailPageHideTooltip => 'إخفاء';

  @override
  String get providerDetailPageShowTooltip => 'إظهار';

  @override
  String get providerDetailPageApiPathLabel => 'مسار الـ API';

  @override
  String get providerDetailPageResponseApiTitle => 'Response API (/responses)';

  @override
  String get providerDetailPagePromptCacheKeyTitle =>
      'إرسال مفتاح التخزين المؤقت للمحادثة';

  @override
  String get providerDetailPagePromptCacheKeyHelp =>
      'يضيف prompt_cache_key ثابتًا لكل محادثة إلى الطلبات المتوافقة مع OpenAI. فعّله فقط إذا كان مزوّدك يدعمه. قيم «المحتوى المخصص» لها الأولوية؛ ولا يُضمن نجاح الاستفادة من الذاكرة المؤقتة.';

  @override
  String get providerDetailPageAihubmixAppCodeLabel => 'APP-Code (خصم 10%)';

  @override
  String get providerDetailPageAihubmixAppCodeHelp =>
      'يضيف ترويسة APP-Code إلى الطلبات للحصول على خصم 10%. يؤثر على AIhubmix فقط.';

  @override
  String get providerDetailPageClaudePromptCachingTitle =>
      'التخزين المؤقت لموجّهات Claude';

  @override
  String get providerDetailPageClaudePromptCachingHelp =>
      'يضيف cache_control إلى طلبات Claude عبر Anthropic أو OpenRouter.';

  @override
  String get providerDetailPageClaudePromptCachingTtlTitle =>
      'مدة بقاء الذاكرة المؤقتة';

  @override
  String get providerDetailPageClaudePromptCachingTtlHelp =>
      '5 دقائق هي القيمة الافتراضية. ساعة واحدة تكلفة كتابتها أعلى لكنها تقلل إعادة البناء في المحادثات الطويلة.';

  @override
  String get providerDetailPageClaudePromptCachingTtl5m => '5 دقائق';

  @override
  String get providerDetailPageClaudePromptCachingTtl1h => 'ساعة واحدة';

  @override
  String get providerBalanceAutoRefresh => 'تحديث الرصيد تلقائيًا';

  @override
  String get providerBalanceScopeProvider => 'هذا المزوّد';

  @override
  String get providerBalanceScopeGlobal => 'الإعدادات العامة';

  @override
  String get providerBalanceInterval => 'تحديث دوري';

  @override
  String get providerBalanceFalPermissionHint =>
      'استعلامات الرصيد تحتاج مفتاح fal بصلاحية billing:usage:read. لاستخدام مفتاح فوترة منفصل، أضف هنا ترويسة Authorization بالقيمة Key متبوعة بمسافة ثم المفتاح.';

  @override
  String get providerBalanceRefreshAfterGeneration => 'التحديث بعد التوليد';

  @override
  String get providerBalanceRefreshOnReply => 'التحديث بعد الردود';

  @override
  String providerBalanceFollowDefault(String value) {
    return 'افتراضي · $value';
  }

  @override
  String get providerBalanceRefreshOff => 'معطّل';

  @override
  String get providerBalanceRefreshOn => 'مفعّل';

  @override
  String providerBalanceRefreshMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get providerBalanceRefreshHour => 'ساعة واحدة';

  @override
  String get providerBalanceCustomInterval => 'فاصل مخصص…';

  @override
  String get providerBalanceIntervalMinutes => 'الفاصل بالدقائق';

  @override
  String get providerBalanceRefreshNow => 'تحديث الرصيد الآن';

  @override
  String providerBalanceLastUpdated(String date, String time) {
    return 'آخر تحديث $date الساعة $time';
  }

  @override
  String get providerDetailPageBalanceTitle => 'رصيد الحساب';

  @override
  String get providerDetailPageBalanceInfo => 'جلب رصيد الحساب';

  @override
  String get providerDetailPageBalanceApiPathLabel => 'مسار أو رابط API الرصيد';

  @override
  String get providerDetailPageBalanceMethodLabel => 'طريقة HTTP';

  @override
  String providerDetailPageBalanceRequestHint(String apiKeyPlaceholder) {
    return 'هذه الإعدادات تنطبق على استعلامات الرصيد فقط. استخدم $apiKeyPlaceholder في الترويسات أو المحتوى لإدراج مفتاح API الحالي. المصادقة الافتراضية هي Bearer؛ وقيمة الترويسة الفارغة تزيل تلك الترويسة.';
  }

  @override
  String get providerDetailPageBalanceBodyLabel => 'محتوى الطلب (اختياري)';

  @override
  String get providerDetailPageBalanceBodyHint =>
      'يُرسل مع POST فقط. اتركه فارغًا لعدم إرسال محتوى. Content-Type الافتراضي هو application/json؛ أضف ترويسة لاستخدام تنسيق آخر.';

  @override
  String get providerDetailPageBalanceResultPathLabel => 'قيمة الرصيد';

  @override
  String providerDetailPageBalanceResultPathHint(String example) {
    return 'لتحويل النقاط، استخدم $example.';
  }

  @override
  String get providerDetailPageBalanceQueryButton => 'فحص الرصيد';

  @override
  String get providerDetailPageBalanceQuerying => 'جارٍ الفحص...';

  @override
  String get providerDetailPageBalanceResetDefaultsButton =>
      'استعادة إعدادات الرصيد الافتراضية';

  @override
  String get providerDetailPageBalanceResetConfirmMessage =>
      'سيستبدل هذا إعدادات طلب الرصيد المخصصة لهذا المزوّد، ويعيد مفتاح الرصيد إلى حالته الافتراضية، ويجعل التحديث التلقائي يتبع الإعدادات العامة.';

  @override
  String get providerDetailPageBalanceResetConfirmButton => 'استعادة الافتراضي';

  @override
  String providerDetailPageBalanceResult(String value) {
    return 'الرصيد: $value';
  }

  @override
  String providerDetailPageBalanceError(String message) {
    return 'فشل استعلام الرصيد: $message';
  }

  @override
  String get providerDetailPageVertexAiTitle => 'Vertex AI';

  @override
  String get providerDetailPageLocationLabel => 'الموقع';

  @override
  String get providerDetailPageProjectIdLabel => 'معرّف المشروع';

  @override
  String get providerDetailPageServiceAccountJsonLabel =>
      'JSON حساب الخدمة (الصق أو استورد)';

  @override
  String get providerDetailPageImportJsonButton => 'استيراد JSON';

  @override
  String get providerDetailPageImportJsonReadFailedMessage =>
      'فشلت قراءة الملف';

  @override
  String get providerDetailPageTestButton => 'اختبار';

  @override
  String get providerDetailPageSaveButton => 'حفظ';

  @override
  String get providerDetailPageProviderRemovedMessage => 'تمت إزالة المزوّد';

  @override
  String get providerDetailPageNoModelsTitle => 'لا توجد نماذج';

  @override
  String get providerDetailPageNoModelsSubtitle =>
      'اضغط الأزرار أدناه لإضافة نماذج';

  @override
  String get providerDetailPageDeleteModelButton => 'حذف';

  @override
  String get providerDetailPageConfirmDeleteTitle => 'تأكيد الحذف';

  @override
  String get providerDetailPageConfirmDeleteContent =>
      'يمكن التراجع عن هذا عبر «تراجع». هل تريد الحذف؟';

  @override
  String get providerDetailPageModelDeletedSnackbar => 'تم حذف النموذج';

  @override
  String get providerDetailPageUndoButton => 'تراجع';

  @override
  String get providerDetailPageAddNewModelButton => 'إضافة نموذج';

  @override
  String get providerDetailPageFetchModelsButton => 'جلب';

  @override
  String get providerDetailPageEnableProxyTitle => 'تفعيل الوكيل (Proxy)';

  @override
  String get providerDetailPageHostLabel => 'المضيف';

  @override
  String get providerDetailPagePortLabel => 'المنفذ';

  @override
  String get providerDetailPageUsernameOptionalLabel =>
      'اسم المستخدم (اختياري)';

  @override
  String get providerDetailPagePasswordOptionalLabel => 'كلمة المرور (اختياري)';

  @override
  String get providerDetailPageSavedSnackbar => 'تم الحفظ';

  @override
  String get providerDetailPageEmbeddingsGroupTitle => 'التضمينات';

  @override
  String get providerDetailPageOtherModelsGroupTitle => 'أخرى';

  @override
  String get providerDetailPageRemoveGroupTooltip => 'إزالة المجموعة';

  @override
  String get providerDetailPageAddGroupTooltip => 'إضافة مجموعة';

  @override
  String get providerDetailPageFilterHint => 'اكتب اسم النموذج للتصفية';

  @override
  String get providerDetailPageDeleteText => 'حذف';

  @override
  String get providerDetailPageEditTooltip => 'تعديل';

  @override
  String get providerDetailPageTestConnectionTitle => 'اختبار الاتصال';

  @override
  String get providerDetailPageSelectModelButton => 'اختيار النموذج';

  @override
  String get providerDetailPageChangeButton => 'تغيير';

  @override
  String get providerDetailPageUseStreamingLabel => 'استخدام التدفق';

  @override
  String get providerDetailPageTestingMessage => 'جارٍ الاختبار…';

  @override
  String get providerDetailPageTestSuccessMessage => 'نجح الاختبار';

  @override
  String get providersPageTitle => 'المزوّدون';

  @override
  String get providersPageImportTooltip => 'استيراد';

  @override
  String get providersPageAddTooltip => 'إضافة';

  @override
  String get providersPageSearchHint => 'البحث في المزوّدين أو المجموعات';

  @override
  String get providersPageProviderAddedSnackbar => 'تمت إضافة المزوّد';

  @override
  String get modelCatalogTitle => 'كتالوج النماذج';

  @override
  String modelCatalogSourceBundled(String date) {
    return 'لقطة مضمّنة · $date';
  }

  @override
  String modelCatalogSourceRemote(String date) {
    return 'models.dev · حُدّث $date';
  }

  @override
  String get modelCatalogAutoUpdate => 'تحديث تلقائي كل 24 ساعة';

  @override
  String get modelCatalogRefresh => 'التحديث الآن';

  @override
  String get modelCatalogUpdated => 'تم تحديث كتالوج النماذج';

  @override
  String modelCatalogRefreshFailed(String error) {
    return 'فشل التحديث: $error';
  }

  @override
  String modelCatalogProviderCount(int count) {
    return '$count مزوّد';
  }

  @override
  String modelCatalogModelCount(int count) {
    return '$count نموذج';
  }

  @override
  String get providerGroupsGroupLabel => 'المجموعة';

  @override
  String get providerGroupsOther => 'أخرى';

  @override
  String get providerGroupsOtherUngroupedOption => 'أخرى (بدون مجموعة)';

  @override
  String get providerGroupsPickerTitle => 'اختر مجموعة';

  @override
  String get providerGroupsManageTitle => 'إدارة المجموعات';

  @override
  String get providerGroupsManageAction => 'إدارة المجموعات';

  @override
  String get providerGroupsCreateNewGroupAction => 'مجموعة جديدة…';

  @override
  String get providerGroupsCreateDialogTitle => 'مجموعة جديدة';

  @override
  String get providerGroupsNameHint => 'اسم المجموعة';

  @override
  String get providerGroupsCreateDialogCancel => 'إلغاء';

  @override
  String get providerGroupsCreateDialogOk => 'إنشاء';

  @override
  String get providerGroupsCreateFailedToast => 'فشل إنشاء المجموعة';

  @override
  String get providerGroupsDeleteConfirmTitle => 'حذف المجموعة؟';

  @override
  String get providerGroupsDeleteConfirmContent =>
      'سيتم نقل المزوّدين في هذه المجموعة إلى «أخرى».';

  @override
  String get providerGroupsDeleteConfirmCancel => 'إلغاء';

  @override
  String get providerGroupsDeleteConfirmOk => 'حذف';

  @override
  String get providerGroupsDeletedToast => 'تم حذف المجموعة';

  @override
  String get providerGroupsEmptyState => 'لا توجد مجموعات بعد.';

  @override
  String get providerGroupsExpandToMoveToast => 'يُرجى توسيع المجموعة أولًا.';

  @override
  String get providersPageSiliconFlowName => 'SiliconFlow';

  @override
  String get providersPageAliyunName => 'Aliyun';

  @override
  String get providersPageZhipuName => 'Zhipu AI';

  @override
  String get providersPageByteDanceName => 'ByteDance';

  @override
  String get providersPageEnabledStatus => 'مفعّل';

  @override
  String get providersPageDisabledStatus => 'معطّل';

  @override
  String get providersPageModelsCountSuffix => ' نموذج';

  @override
  String get providersPageModelsCountSingleSuffix => ' نموذج';

  @override
  String get addProviderSheetTitle => 'إضافة مزوّد';

  @override
  String get addProviderSheetEnabledLabel => 'مفعّل';

  @override
  String get addProviderSheetNameLabel => 'الاسم';

  @override
  String get addProviderSheetApiPathLabel => 'مسار الـ API';

  @override
  String get addProviderSheetVertexAiLocationLabel => 'الموقع';

  @override
  String get addProviderSheetVertexAiProjectIdLabel => 'معرّف المشروع';

  @override
  String get addProviderSheetVertexAiServiceAccountJsonLabel =>
      'JSON حساب الخدمة (الصق أو استورد)';

  @override
  String get addProviderSheetImportJsonButton => 'استيراد JSON';

  @override
  String get addProviderSheetCancelButton => 'إلغاء';

  @override
  String get addProviderSheetAddButton => 'إضافة';

  @override
  String get importProviderSheetTitle => 'استيراد مزوّد';

  @override
  String get importProviderSheetScanQrTooltip => 'مسح رمز QR';

  @override
  String get importProviderSheetFromGalleryTooltip => 'من المعرض';

  @override
  String importProviderSheetImportSuccessMessage(int count) {
    return 'تم استيراد $count مزوّد';
  }

  @override
  String importProviderSheetImportFailedMessage(String error) {
    return 'فشل الاستيراد: $error';
  }

  @override
  String get importProviderSheetDescription =>
      'الصق نصوص المشاركة (يدعم عدة أسطر) أو JSON من ChatBox';

  @override
  String get importProviderSheetInputHint => 'ai-provider:v1:... أو JSON';

  @override
  String get importProviderSheetCancelButton => 'إلغاء';

  @override
  String get importProviderSheetImportButton => 'استيراد';

  @override
  String get shareProviderSheetTitle => 'مشاركة المزوّد';

  @override
  String get shareProviderSheetDescription => 'انسخ أو شارك عبر رمز QR.';

  @override
  String get shareProviderSheetCopiedMessage => 'تم النسخ';

  @override
  String get shareProviderSheetCopyButton => 'نسخ';

  @override
  String get shareProviderSheetShareButton => 'مشاركة';

  @override
  String get desktopProviderContextMenuShare => 'مشاركة';

  @override
  String get desktopProviderShareCopyText => 'نسخ الرمز';

  @override
  String get desktopProviderShareCopyQr => 'نسخ رمز QR';

  @override
  String get providerDetailPageApiBaseUrlLabel => 'رابط الـ API الأساسي';

  @override
  String get providerDetailPageModelsTitle => 'النماذج';

  @override
  String get providerDetailPageReorderModels => 'إعادة ترتيب النماذج';

  @override
  String get providerModelsGetButton => 'جلب';

  @override
  String get providerDetailPageCapsVision => 'الرؤية';

  @override
  String get providerDetailPageCapsImage => 'صورة';

  @override
  String get providerDetailPageCapsTool => 'أدوات';

  @override
  String get providerDetailPageCapsReasoning => 'استدلال';

  @override
  String get qrScanPageTitle => 'مسح رمز QR';

  @override
  String get qrScanPageInstruction => 'ضع رمز QR داخل الإطار';

  @override
  String get searchServicesPageBackTooltip => 'رجوع';

  @override
  String get searchServicesPageTitle => 'خدمات البحث';

  @override
  String get searchServicesPageDone => 'تم';

  @override
  String get searchServicesPageEdit => 'تعديل';

  @override
  String get searchServicesPageAddProvider => 'إضافة مزوّد';

  @override
  String get searchServicesPageSearchProviders => 'مزوّدو البحث';

  @override
  String get searchServicesPageGeneralOptions => 'خيارات عامة';

  @override
  String get searchServicesPageAutoTestTitle =>
      'اختبار الاتصالات تلقائيًا عند التشغيل';

  @override
  String get searchServicesPageWebFetchSection => 'قراءة صفحات الويب';

  @override
  String get searchServicesPageWebFetchModeTitle => 'قراءة الصفحات باستخدام';

  @override
  String get searchServicesPageWebFetchFollow => 'اتباع خدمة البحث';

  @override
  String searchServicesPageWebFetchFollowValue(String name) {
    return 'اتباع البحث · $name';
  }

  @override
  String searchServicesPageWebFetchFollowSubtitle(String name) {
    return 'حاليًا $name';
  }

  @override
  String get searchServicesPageWebFetchLocal => 'محلي';

  @override
  String get searchServicesPageWebFetchLocalSubtitle =>
      'مجاني. يطلب هذا الجهاز الصفحة مباشرة.';

  @override
  String get searchServicesPageWebFetchProviderSubtitle =>
      'يستخدم مفتاح API وحصة هذه الخدمة';

  @override
  String get searchServicesPageWebFetchOff => 'معطّل';

  @override
  String get searchServicesPageWebFetchOffSubtitle =>
      'بحث فقط، دون قراءة الصفحات';

  @override
  String get searchServicesPageWebFetchFooter =>
      'عند تفعيل البحث في الويب، يمكن للنموذج أيضًا قراءة الصفحات كاملة. عندما لا تستطيع خدمة البحث قراءة الصفحات، تُستخدم القراءة المحلية، والتي لا تتعامل مع الصفحات التي تحتاج JavaScript أو تحظر الروبوتات.\n\nإذا كنت تستخدم قارئ الصفحات المُعدّ هنا، فعطّل ‎@kelivo/fetch المدمج من الإعدادات ← MCP لتجنب تداخل الأدوات. سيستمر قارئ الصفحات المُعدّ هنا في العمل.';

  @override
  String get searchServicesPageWebFetchSupported => 'يمكنه قراءة صفحات الويب';

  @override
  String get searchServicesPageMaxResults => 'الحد الأقصى للنتائج';

  @override
  String get searchServicesPageTimeoutSeconds => 'مهلة الانتظار (بالثواني)';

  @override
  String get searchServicesPageAtLeastOneServiceRequired =>
      'يلزم وجود خدمة بحث واحدة على الأقل';

  @override
  String get searchServicesPageTestingStatus => 'جارٍ الاختبار…';

  @override
  String get searchServicesPageConnectedStatus => 'متصل';

  @override
  String get searchServicesPageFailedStatus => 'فشل';

  @override
  String get searchServicesPageNotTestedStatus => 'لم يُختبر';

  @override
  String get searchServicesPageEditServiceTooltip => 'تعديل الخدمة';

  @override
  String get searchServicesPageTestConnectionTooltip => 'اختبار الاتصال';

  @override
  String get searchServicesPageDeleteServiceTooltip => 'حذف الخدمة';

  @override
  String get searchServicesPageConfiguredStatus => 'مُعدّ';

  @override
  String get miniMapTitle => 'الخريطة المصغّرة';

  @override
  String get miniMapTooltip => 'الخريطة المصغّرة';

  @override
  String get miniMapScrollToBottomTooltip => 'التمرير إلى الأسفل';

  @override
  String get miniMapSearchHint => 'البحث في الخريطة المصغّرة';

  @override
  String miniMapSearchMatchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تطابق',
      one: 'تطابق واحد',
    );
    return '$_temp0';
  }

  @override
  String get miniMapSearchNoResults => 'لا توجد رسائل مطابقة';

  @override
  String get miniMapSearchFailed => 'تعذّر البحث في الرسائل';

  @override
  String get conversationFindHint => 'بحث';

  @override
  String get conversationFindPrevious => 'التطابق السابق';

  @override
  String get conversationFindNext => 'التطابق التالي';

  @override
  String get conversationFindOptions => 'خيارات البحث';

  @override
  String conversationFindMatchPosition(int current, int total) {
    return '$current/$total';
  }

  @override
  String get conversationFindCaseSensitive => 'مطابقة حالة الأحرف';

  @override
  String get conversationFindWholeWord => 'الكلمة كاملة';

  @override
  String get conversationFindWholeWordTooltip =>
      'يطابق الكلمات الكاملة في اللغات التي تفصل بين الكلمات (مثل الإنجليزية). الاستعلامات التي تحتوي على أحرف صينية أو يابانية أو كورية تستخدم مطابقة جزئية.';

  @override
  String get conversationFindIncludeThinking => 'تضمين التفكير';

  @override
  String get conversationFindOpenTooltip => 'البحث في المحادثة';

  @override
  String get searchServicesPageApiKeyRequiredStatus => 'مفتاح API مطلوب';

  @override
  String get searchServicesPageUrlRequiredStatus => 'الرابط مطلوب';

  @override
  String get searchServicesAddDialogTitle => 'إضافة خدمة بحث';

  @override
  String get searchServicesAddDialogServiceType => 'نوع الخدمة';

  @override
  String get searchServicesAddDialogBingLocal => 'محلي';

  @override
  String get searchServicesAddDialogCancel => 'إلغاء';

  @override
  String get searchServicesAddDialogAdd => 'إضافة';

  @override
  String get searchServicesAddDialogApiKeyRequired => 'مفتاح API مطلوب';

  @override
  String get searchServicesFieldCustomUrlOptional => 'رابط مخصص (اختياري)';

  @override
  String get searchServicesDialogApiKey => 'مفتاح API';

  @override
  String get searchServicesDialogApiKeyOptional => 'مفتاح API (اختياري)';

  @override
  String get searchServicesDialogModel => 'النموذج';

  @override
  String get searchServicesDialogSystemPrompt => 'موجّه النظام';

  @override
  String get searchServicesAddDialogInstanceUrl => 'رابط الخادم';

  @override
  String get searchServicesAddDialogUrlRequired => 'الرابط مطلوب';

  @override
  String get searchServicesAddDialogEnginesOptional => 'المحركات (اختياري)';

  @override
  String get searchServicesAddDialogLanguageOptional => 'اللغة (اختياري)';

  @override
  String get searchServicesAddDialogUsernameOptional =>
      'اسم المستخدم (اختياري)';

  @override
  String get searchServicesAddDialogPasswordOptional => 'كلمة المرور (اختياري)';

  @override
  String get searchServicesAddDialogRegionOptional =>
      'المنطقة (اختياري، الافتراضي: us-en)';

  @override
  String get searchServicesEditDialogEdit => 'تعديل';

  @override
  String get searchServicesEditDialogCancel => 'إلغاء';

  @override
  String get searchServicesEditDialogSave => 'حفظ';

  @override
  String get searchServicesEditDialogBingLocalNoConfig =>
      'لا يلزم أي إعداد لبحث Bing المحلي.';

  @override
  String get searchServicesEditDialogApiKeyRequired => 'مفتاح API مطلوب';

  @override
  String get searchServicesEditDialogInstanceUrl => 'رابط الخادم';

  @override
  String get searchServicesEditDialogUrlRequired => 'الرابط مطلوب';

  @override
  String get searchServicesEditDialogEnginesOptional => 'المحركات (اختياري)';

  @override
  String get searchServicesEditDialogLanguageOptional => 'اللغة (اختياري)';

  @override
  String get searchServicesEditDialogUsernameOptional =>
      'اسم المستخدم (اختياري)';

  @override
  String get searchServicesEditDialogPasswordOptional =>
      'كلمة المرور (اختياري)';

  @override
  String get searchServicesEditDialogRegionOptional =>
      'المنطقة (اختياري، الافتراضي: us-en)';

  @override
  String get searchServicesFourGetUrlInvalid =>
      'أدخل رابطًا أساسيًا يبدأ بـ HTTP أو HTTPS.';

  @override
  String get searchServicesFourGetScraperOptional => 'المحرك المصدر (اختياري)';

  @override
  String get searchServicesFourGetPassOptional =>
      'ملف تعريف الارتباط pass (اختياري)';

  @override
  String get searchServicesFourGetPassHelp =>
      'إذا كان الخادم يتطلب CAPTCHA، فأكمله والصق قيمة ملف تعريف الارتباط pass.';

  @override
  String get searchServiceEditorProviderTypeTitle => 'مزوّد البحث';

  @override
  String get searchServiceEditorConfigurationTitle => 'الإعداد';

  @override
  String get searchServiceEditorChangeIcon => 'تغيير الأيقونة';

  @override
  String get searchServiceEditorIconFailed =>
      'تعذّر استخدام هذه الأيقونة. اختر صورة أو أيقونة أخرى.';

  @override
  String get searchServiceEditorNoConfiguration =>
      'هذا المزوّد لا يتطلب إعدادًا إضافيًا.';

  @override
  String get searchServiceEditorMultiKeyTitle => 'تدوير المفاتيح المتعددة';

  @override
  String get searchServiceEditorMultiKeyNone => 'غير مُعدّ';

  @override
  String get searchApiKeysPageDescription =>
      'تُدوَّر المفاتيح بالترتيب المعروض؛ والأول هو المفتاح الأساسي. لا يتم الاستعلام عن الاستخدام لتجنب تقييد المزوّد للطلبات.';

  @override
  String get searchApiKeysPagePrimaryBadge => 'أساسي';

  @override
  String get searchApiKeysPageBatchHint =>
      'الصق مفتاحًا أو أكثر — مفتاح في كل سطر أو مفصولة بفواصل';

  @override
  String searchApiKeysPageBatchResult(String added, String skipped) {
    return 'تمت إضافة $added، وتخطي $skipped مكرر';
  }

  @override
  String get searchApiKeysPageAdd => 'إضافة';

  @override
  String get searchApiKeysPageEmpty => 'لم تُعدّ أي مفاتيح بعد.';

  @override
  String searchServiceEditorMultiKeyCount(String count) {
    return '$count مفتاح';
  }

  @override
  String get searchServiceEditorUsageTitle => 'استخدام الحساب';

  @override
  String get searchServiceEditorUsageNotQueried =>
      'لم يتم الاستعلام عن الاستخدام بعد.';

  @override
  String get searchServiceEditorUsageQuery => 'فحص الاستخدام';

  @override
  String get searchServiceEditorUsageQuerying => 'جارٍ الفحص…';

  @override
  String searchServiceEditorUsageRemaining(String remaining) {
    return 'متبقٍ $remaining رصيد';
  }

  @override
  String searchServiceEditorUsageBalance(String balance) {
    return 'الرصيد: $balance';
  }

  @override
  String searchServiceEditorUsageUsed(String used, String limit) {
    return 'مستخدم $used من $limit رصيد';
  }

  @override
  String searchServiceEditorUsageFailed(String message) {
    return 'تعذّر الاستعلام عن الاستخدام: $message';
  }

  @override
  String get searchServiceEditorTestTitle => 'اختبار البحث';

  @override
  String get searchServiceEditorTestQueryHint => 'أدخل استعلامًا';

  @override
  String get searchServiceEditorTestRun => 'تشغيل بحث تجريبي';

  @override
  String get searchServiceEditorTestRunning => 'جارٍ البحث…';

  @override
  String get searchServiceEditorTestNoResults => 'لم يُرجع المزوّد أي نتائج.';

  @override
  String searchServiceEditorTestFailed(String message) {
    return 'فشل البحث: $message';
  }

  @override
  String get searchServiceEditorTestModeSearch => 'بحث';

  @override
  String get searchServiceEditorTestModeFetch => 'قراءة صفحة';

  @override
  String get searchServiceEditorTestUrlHint => 'أدخل رابطًا';

  @override
  String get searchServiceEditorTestFetchRun => 'تشغيل جلب تجريبي';

  @override
  String get searchServiceEditorTestFetchRunning => 'جارٍ القراءة…';

  @override
  String searchServiceEditorTestFetchFailed(String message) {
    return 'فشل الجلب: $message';
  }

  @override
  String searchServiceEditorTestFetchStats(String characters, String seconds) {
    return '$characters حرف · $seconds ث';
  }

  @override
  String get searchServiceEditorResultOpenTooltip => 'فتح النتيجة';

  @override
  String get searchServiceEditorDeleteTooltip => 'حذف خدمة البحث';

  @override
  String get searchServiceEditorDeleteTitle => 'حذف خدمة البحث؟';

  @override
  String searchServiceEditorDeleteMessage(String provider) {
    return 'هل تريد حذف $provider؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get searchServiceEditorDeleteConfirm => 'حذف';

  @override
  String get searchServiceEditorDiscardTitle => 'تجاهل التغييرات؟';

  @override
  String get searchServiceEditorDiscardMessage =>
      'ستفقد إعدادات خدمة البحث غير المحفوظة.';

  @override
  String get searchServiceEditorKeepEditing => 'متابعة التعديل';

  @override
  String get searchServiceEditorDiscard => 'تجاهل';

  @override
  String get searchSettingsSheetTitle => 'إعدادات البحث';

  @override
  String get searchSettingsSheetBuiltinSearchTitle => 'البحث المدمج';

  @override
  String get searchSettingsSheetBuiltinSearchDescription =>
      'تفعيل البحث المدمج في النموذج';

  @override
  String get searchSettingsSheetClaudeDynamicSearchTitle =>
      'التصفية الديناميكية';

  @override
  String get searchSettingsSheetClaudeDynamicSearchDescription =>
      'تصفية النتائج لتوفير الرموز';

  @override
  String get searchSettingsSheetWebSearchTitle => 'البحث في الويب';

  @override
  String get searchSettingsSheetWebSearchDescription =>
      'تفعيل البحث في الويب داخل المحادثة';

  @override
  String get searchSettingsSheetOpenSearchServicesTooltip => 'فتح خدمات البحث';

  @override
  String get searchSettingsSheetNoServicesMessage =>
      'لا توجد خدمات. أضف خدمة من «خدمات البحث».';

  @override
  String get aboutPageEasterEggMessage =>
      'شكرًا على الاستكشاف! \n (لا توجد مفاجأة بعد)';

  @override
  String get aboutPageEasterEggButton => 'رائع!';

  @override
  String get aboutPageKelivoSearchUnlocked =>
      'انفتح باب بلا اسم قليلًا. قد تجده في الإعدادات.';

  @override
  String get aboutPageKelivoSearchAlreadyUnlocked =>
      'لقد عبرت هذا الباب من قبل.';

  @override
  String get aboutPageAppName => 'Kelivo';

  @override
  String get aboutPageAppDescription => 'مساعد ذكاء اصطناعي مفتوح المصدر';

  @override
  String get aboutPageNoQQGroup => 'لا توجد مجموعة QQ بعد';

  @override
  String get aboutPageVersion => 'الإصدار';

  @override
  String aboutPageVersionDetail(String version, String buildNumber) {
    return '$version / $buildNumber';
  }

  @override
  String get aboutPageSystem => 'النظام';

  @override
  String get aboutPageLoadingPlaceholder => '...';

  @override
  String get aboutPageUnknownPlaceholder => '-';

  @override
  String get aboutPagePlatformMacos => 'macOS';

  @override
  String get aboutPagePlatformWindows => 'Windows';

  @override
  String get aboutPagePlatformLinux => 'Linux';

  @override
  String get aboutPagePlatformAndroid => 'Android';

  @override
  String get aboutPagePlatformIos => 'iOS';

  @override
  String aboutPagePlatformOther(String os) {
    return 'أخرى ($os)';
  }

  @override
  String get aboutPageWebsite => 'الموقع الإلكتروني';

  @override
  String get aboutPageGithub => 'GitHub';

  @override
  String get aboutPageLicense => 'الترخيص';

  @override
  String get aboutPageJoinQQGroup => 'انضم إلى مجموعة QQ';

  @override
  String get aboutPageQQGroupOne => 'مجموعة Kelivo الأولى';

  @override
  String get aboutPageQQGroupTwo => 'مجموعة Kelivo الثانية';

  @override
  String get aboutPageQQGroupThree => 'مجموعة Kelivo الثالثة';

  @override
  String get aboutPageJoinDiscord => 'انضم إلينا على Discord';

  @override
  String get displaySettingsPageShowUserAvatarTitle => 'إظهار صورة المستخدم';

  @override
  String get displaySettingsPageShowUserAvatarSubtitle =>
      'عرض صورة المستخدم في رسائل المحادثة';

  @override
  String get displaySettingsPageShowUserNameTimestampTitle =>
      'إظهار اسم المستخدم والوقت';

  @override
  String get displaySettingsPageShowUserNameTimestampSubtitle =>
      'إظهار اسم المستخدم والوقت أسفله في رسائل المحادثة';

  @override
  String get displaySettingsPageShowUserNameTitle => 'إظهار اسم المستخدم';

  @override
  String get displaySettingsPageShowUserTimestampTitle =>
      'إظهار وقت رسالة المستخدم';

  @override
  String get displaySettingsPageShowUserMessageActionsTitle =>
      'إظهار أزرار رسائل المستخدم';

  @override
  String get displaySettingsPageShowUserMessageActionsSubtitle =>
      'عرض أزرار النسخ وإعادة الإرسال وغيرها أسفل رسائلك';

  @override
  String get displaySettingsPageShowModelNameTimestampTitle =>
      'إظهار اسم النموذج والوقت';

  @override
  String get displaySettingsPageShowModelNameTimestampSubtitle =>
      'إظهار اسم النموذج والوقت أسفله في رسائل المحادثة';

  @override
  String get displaySettingsPageShowModelNameTitle => 'إظهار اسم النموذج';

  @override
  String get displaySettingsPageShowModelTimestampTitle =>
      'إظهار وقت رسالة النموذج';

  @override
  String get displaySettingsPageShowProviderInChatMessageTitle =>
      'إظهار المزوّد بعد اسم النموذج';

  @override
  String get displaySettingsPageShowProviderInChatMessageSubtitle =>
      'عرض اسم المزوّد بعد معرّف النموذج في رسائل المحادثة (مثال: model | provider)';

  @override
  String get displaySettingsPageChatModelIconTitle => 'أيقونة نموذج المحادثة';

  @override
  String get displaySettingsPageChatModelIconSubtitle =>
      'إظهار أيقونة النموذج في رسائل المحادثة';

  @override
  String get displaySettingsPageShowTokenStatsTitle =>
      'إظهار إحصائيات الرموز والسياق';

  @override
  String get displaySettingsPageShowTotalTokensTitle =>
      'إظهار إجمالي الدور كاملًا للطلبات المتعددة';

  @override
  String get displaySettingsPageShowTotalTokensSubtitle =>
      'جمع كل الطلبات عند استخدام الأدوات. أوقفه لعرض آخر طلب فقط.';

  @override
  String get displaySettingsPageShowTokenStatsSubtitle =>
      'إظهار استخدام الرموز وعدد الرسائل';

  @override
  String get displaySettingsPageShowThinkingCardsTitle =>
      'إظهار بطاقات التفكير';

  @override
  String get displaySettingsPageShowThinkingCardsSubtitle =>
      'عند الإيقاف، تُخفى بطاقات عملية التفكير في المحادثة.';

  @override
  String get displaySettingsPageShowToolCardsTitle => 'إظهار بطاقات الأدوات';

  @override
  String get displaySettingsPageShowToolCardsSubtitle =>
      'عند الإيقاف، تُخفى بطاقات استخدام الأدوات في المحادثة.';

  @override
  String get displaySettingsShowReasoningLevelBadge =>
      'إظهار مستوى الاستدلال على الزر';

  @override
  String get displaySettingsShowReasoningLevelBadgeSubtitle =>
      'إظهار المستوى الحالي بجانب أيقونة الاستدلال في شريط الإدخال';

  @override
  String get displaySettingsPageAutoCollapseThinkingTitle =>
      'طيّ التفكير تلقائيًا';

  @override
  String get displaySettingsPageAutoCollapseThinkingSubtitle =>
      'طيّ الاستدلال بعد الانتهاء';

  @override
  String get displaySettingsPageCollapseThinkingStepsTitle =>
      'طيّ خطوات التفكير';

  @override
  String get displaySettingsPageCollapseThinkingStepsSubtitle =>
      'إظهار آخر الخطوات فقط حتى التوسيع';

  @override
  String get displaySettingsPageShowToolResultSummaryTitle =>
      'إظهار ملخص نتيجة الأداة';

  @override
  String get displaySettingsPageInsertSuggestionOnlyTitle =>
      'إدراج الاقتراحات دون إرسالها';

  @override
  String get displaySettingsPageShowToolResultSummarySubtitle =>
      'عرض نص الملخص أسفل خطوات الأدوات';

  @override
  String get displaySettingsPageHideToolResultImagesTitle =>
      'إخفاء الصور في نتائج الأدوات';

  @override
  String get displaySettingsPageRegenerateDeleteTrailingMessagesTitle =>
      'حذف الرسائل التالية عند إعادة التوليد';

  @override
  String get displaySettingsPageShowRegenerateConfirmDialogTitle =>
      'التأكيد قبل إعادة التوليد';

  @override
  String get displaySettingsPageForkKeepMessageVersionsTitle =>
      'الإبقاء على نسخ الرسائل عند التفرع';

  @override
  String get displaySettingsPageEditAssistantKeepThinkingToolCardsTitle =>
      'الإبقاء على بطاقات التفكير والأدوات عند تعديل رد المساعد';

  @override
  String get displaySettingsPageEditAssistantKeepThinkingToolCardsSubtitle =>
      'عند الإيقاف، تحتفظ النسخة المعدّلة بنص المساعد فقط. التبديل إلى النسخة السابقة يُظهر بطاقات التفكير والأدوات السابقة.';

  @override
  String chainOfThoughtExpandSteps(Object count) {
    return 'إظهار $count خطوة إضافية';
  }

  @override
  String get chainOfThoughtCollapse => 'طيّ';

  @override
  String get displaySettingsPageShowChatListDateTitle =>
      'إظهار التواريخ في قائمة المحادثات';

  @override
  String get displaySettingsPageShowChatListDateSubtitle =>
      'عرض عناوين مجموعات التاريخ في قائمة المحادثات';

  @override
  String get displaySettingsPageEnableImageCropperTitle => 'تفعيل قص الصور';

  @override
  String get displaySettingsPageEnableImageCropperSubtitle =>
      'قص الصور بعد اختيارها من المعرض أو الكاميرا';

  @override
  String get displaySettingsPageKeepSidebarOpenOnAssistantTapTitle =>
      'إبقاء الشريط الجانبي مفتوحًا بعد اختيار مساعد';

  @override
  String get displaySettingsPageKeepSidebarOpenOnTopicTapTitle =>
      'إبقاء الشريط الجانبي مفتوحًا عند اختيار موضوع';

  @override
  String get displaySettingsPageKeepAssistantListExpandedOnSidebarCloseTitle =>
      'عدم طيّ قائمة المساعدين عند إغلاق الشريط الجانبي';

  @override
  String get displaySettingsPageShowUpdatesSubtitle =>
      'إظهار إشعارات تحديث التطبيق';

  @override
  String get displaySettingsPageKeepScreenOnDuringGenerationTitle =>
      'إبقاء الشاشة مضاءة أثناء التوليد';

  @override
  String get displaySettingsPageKeepScreenOnDuringGenerationSubtitle =>
      'يمنع قفل الشاشة من مقاطعة التوليد. يزيد استهلاك البطارية.';

  @override
  String get displaySettingsPageMessageNavButtonsTitle =>
      'أزرار التنقل بين الرسائل';

  @override
  String get displaySettingsPageMessageNavButtonsSubtitle =>
      'اختر متى تظهر أزرار الانتقال السريع';

  @override
  String get displaySettingsPageMessageNavButtonsModeAlways => 'إظهار دائمًا';

  @override
  String get displaySettingsPageMessageNavButtonsModeScroll =>
      'إظهار أثناء التمرير';

  @override
  String get displaySettingsPageMessageNavButtonsModeHover =>
      'إظهار عند مرور الفأرة';

  @override
  String get displaySettingsPageMessageNavButtonsModeScrollAndHover =>
      'إظهار أثناء التمرير أو مرور الفأرة';

  @override
  String get displaySettingsPageMessageNavButtonsModeNever =>
      'عدم الإظهار أبدًا';

  @override
  String get displaySettingsPageUseNewAssistantAvatarUxTitle =>
      'إظهار صورة المساعد في شريط عنوان المحادثة';

  @override
  String get displaySettingsPageHapticsOnSidebarTitle =>
      'الاهتزاز في الشريط الجانبي';

  @override
  String get displaySettingsPageHapticsOnSidebarSubtitle =>
      'تفعيل الاهتزاز عند فتح الشريط الجانبي أو إغلاقه';

  @override
  String get displaySettingsPageHapticsGlobalTitle => 'الاهتزاز العام';

  @override
  String get displaySettingsPageHapticsIosSwitchTitle =>
      'الاهتزاز عند المفاتيح';

  @override
  String get displaySettingsPageHapticsOnListItemTapTitle =>
      'الاهتزاز عند عناصر القوائم';

  @override
  String get displaySettingsPageHapticsOnCardTapTitle =>
      'الاهتزاز عند البطاقات';

  @override
  String get displaySettingsPageHapticsOnGenerateTitle =>
      'الاهتزاز أثناء التوليد';

  @override
  String get displaySettingsPageHapticsOnGenerateSubtitle =>
      'تفعيل الاهتزاز أثناء التوليد';

  @override
  String get displaySettingsPageNewChatAfterDeleteTitle =>
      'محادثة جديدة بعد حذف الموضوع';

  @override
  String get displaySettingsPageNewChatOnAssistantSwitchTitle =>
      'محادثة جديدة عند تبديل المساعد';

  @override
  String get displaySettingsPageNewChatOnLaunchTitle =>
      'محادثة جديدة عند التشغيل';

  @override
  String get displaySettingsPageEnterToSendTitle => 'الإرسال بمفتاح Enter';

  @override
  String get displaySettingsPageLongPasteAsFileTitle => 'لصق النص الطويل كملف';

  @override
  String get displaySettingsPageLongPasteAsFileThresholdTitle => 'حد التحويل';

  @override
  String get displaySettingsPageLongPasteAsFileThresholdUnit => 'حرف';

  @override
  String get textAttachmentReadLimitTitle => 'حد قراءة المرفقات النصية (MiB)';

  @override
  String get textAttachmentReadLimitHint =>
      'أدخل عددًا صحيحًا موجبًا. للملفات الأكبر، يُرسل الجزء الأول فقط.';

  @override
  String get displaySettingsPageSendShortcutTitle => 'اختصار الإرسال';

  @override
  String get displaySettingsPageSendShortcutEnter => 'Enter';

  @override
  String get displaySettingsPageSendShortcutCtrlEnter => 'Ctrl/Cmd + Enter';

  @override
  String get displaySettingsPageAutoSwitchTopicsTitle =>
      'التبديل تلقائيًا إلى المواضيع';

  @override
  String get desktopDisplaySettingsFullWidthChatTitle => 'محادثة بعرض كامل';

  @override
  String get desktopDisplaySettingsFullWidthChatSubtitle =>
      'توسيع الرسائل وحقل الإدخال لملء مساحة المحادثة.';

  @override
  String get desktopDisplaySettingsTopicPositionTitle => 'موضع المواضيع';

  @override
  String get desktopDisplaySettingsTopicPositionLeft => 'يسار';

  @override
  String get desktopDisplaySettingsTopicPositionRight => 'يمين';

  @override
  String get displaySettingsPageNewChatOnLaunchSubtitle =>
      'إنشاء محادثة جديدة تلقائيًا عند التشغيل';

  @override
  String get displaySettingsPageChatFontSizeTitle => 'حجم خط المحادثة';

  @override
  String get displaySettingsPageAutoScrollEnableTitle =>
      'متابعة الأسفل تلقائيًا';

  @override
  String get displaySettingsPageAutoScrollDisabledLabel => 'معطّل';

  @override
  String get displaySettingsPageChatFontSampleText => 'هذا نص محادثة تجريبي';

  @override
  String get displaySettingsPageChatBackgroundMaskTitle =>
      'شفافية طبقة خلفية المحادثة';

  @override
  String get displaySettingsPageChatInputBackgroundOpacityTitle =>
      'شفافية خلفية حقل الإدخال';

  @override
  String get displaySettingsPageThemeSettingsTitle => 'إعدادات السمة';

  @override
  String get displaySettingsPageThemeColorTitle => 'لون السمة';

  @override
  String get desktopSettingsFontsTitle => 'الخطوط';

  @override
  String get linuxHideTitleBarTitle => 'إخفاء شريط عنوان النظام';

  @override
  String get macosDockIconFollowsAppearance =>
      'مطابقة أيقونة Dock لمظهر النظام';

  @override
  String get macosDockIconFollowsAppearanceDescription =>
      'أثناء تشغيل Kelivo، تتبدّل أيقونته في Dock بين الفاتح والداكن مع macOS.';

  @override
  String get desktopShowWindowPinButton => 'إظهار زر تثبيت النافذة';

  @override
  String get desktopShowWindowPinButtonDescription =>
      'يستمر التثبيت حتى تلغيه أو تغلق Kelivo، حتى لو أخفيت الزر.';

  @override
  String get desktopPinWindow => 'إبقاء النافذة في المقدمة';

  @override
  String get desktopUnpinWindow => 'إلغاء تثبيت النافذة';

  @override
  String get desktopWindowPinError =>
      'تعذّر تغيير حالة إبقاء النافذة في المقدمة.';

  @override
  String get linuxHideTitleBarDescription =>
      'يُخفي أيضًا أزرار النافذة. استخدم مدير النوافذ لنقل النافذة وتغيير حجمها وإغلاقها.';

  @override
  String get linuxHideTitleBarError =>
      'تعذّر تغيير شريط العنوان. يُرجى المحاولة مرة أخرى.';

  @override
  String get displaySettingsPageTrayTitle => 'علبة النظام';

  @override
  String get displaySettingsPageTrayShowTrayTitle => 'إظهار أيقونة العلبة';

  @override
  String get displaySettingsPageTrayMinimizeOnCloseTitle =>
      'التصغير إلى العلبة عند الإغلاق';

  @override
  String get desktopFontAppLabel => 'خط التطبيق';

  @override
  String get desktopFontCodeLabel => 'خط الكود';

  @override
  String get desktopFontFamilySystemDefault => 'افتراضي النظام';

  @override
  String get desktopFontFamilyMonospaceDefault => 'خط ثابت العرض';

  @override
  String get desktopFontFilterHint => 'تصفية الخطوط...';

  @override
  String get displaySettingsPageAppFontTitle => 'خط التطبيق';

  @override
  String get displaySettingsPageCodeFontTitle => 'خط الكود';

  @override
  String get fontPickerChooseLocalFile => 'اختيار ملف محلي';

  @override
  String get desktopFontLoading => 'جارٍ تحميل الخطوط…';

  @override
  String get displaySettingsPageFontLocalFileLabel => 'ملف محلي';

  @override
  String get displaySettingsPageFontResetLabel => 'إعادة تعيين إعدادات الخط';

  @override
  String get displaySettingsPageOtherSettingsTitle => 'إعدادات أخرى';

  @override
  String get themeSettingsPageDynamicColorSection => 'الألوان الديناميكية';

  @override
  String get themeSettingsPageUseDynamicColorTitle =>
      'ألوان النظام الديناميكية';

  @override
  String get themeSettingsPageUseDynamicColorSubtitle =>
      'مطابقة لوحة ألوان النظام (Android 12+)';

  @override
  String get themeSettingsPageUsePureBackgroundTitle => 'خلفية سادة';

  @override
  String get themeSettingsPageUsePureBackgroundSubtitle =>
      'الفقاعات والعناصر المميزة تتبع السمة.';

  @override
  String get themeAdvancedSettingsPageTitle => 'إعدادات السمة المتقدمة';

  @override
  String get themeAdvancedSettingsPageUseLayeredSurfacesTitle =>
      'أسطح متدرجة (تجريبي)';

  @override
  String get themeAdvancedSettingsPageUseLayeredSurfacesSubtitle =>
      'صفحة أغمق وبطاقات أفتح؛ وكلاهما يحافظ على لون السمة. أوقفه لاستعادة المظهر السابق.';

  @override
  String get themeAdvancedSettingsPageUseLayeredSheetTilesTitle =>
      'عناصر متدرجة في النوافذ المنبثقة';

  @override
  String get themeAdvancedSettingsPageUseLayeredSheetTilesSubtitle =>
      'افتراضيًا، تطابق العناصر خلفية النافذة المنبثقة.';

  @override
  String get themeSettingsPageColorPalettesSection => 'لوحات الألوان';

  @override
  String get themeSettingsPageCustomPaletteName => 'مخصص';

  @override
  String get themeSettingsPageCustomColorReset => 'إعادة تعيين';

  @override
  String get themeSettingsPageCustomThemesSection => 'السمات المخصصة';

  @override
  String get customThemeNewTheme => 'سمة جديدة';

  @override
  String get customThemeEditTheme => 'تعديل السمة';

  @override
  String get customThemeImportTheme => 'استيراد سمة';

  @override
  String get customThemeNameLabel => 'اسم السمة';

  @override
  String get customThemePrimaryColor => 'أساسي';

  @override
  String get customThemeSecondaryColor => 'ثانوي';

  @override
  String get customThemeTertiaryColor => 'ثالثي';

  @override
  String get customThemeColorAuto => 'تلقائي';

  @override
  String get customThemeSave => 'حفظ';

  @override
  String get customThemeCancel => 'إلغاء';

  @override
  String get customThemeDelete => 'حذف';

  @override
  String get customThemeDeleteConfirm => 'حذف هذه السمة؟';

  @override
  String get customThemeCopied => 'تم نسخ JSON السمة إلى الحافظة';

  @override
  String get customThemeCopyAction => 'نسخ';

  @override
  String get customThemeImportHint => 'الصق JSON السمة هنا';

  @override
  String get customThemeImportInvalid => 'JSON سمة غير صالح';

  @override
  String get customThemeHexLabel => 'Hex';

  @override
  String get ttsServicesPageBackButton => 'رجوع';

  @override
  String get ttsServicesPageTitle => 'خدمات الصوت';

  @override
  String get ttsServicesSectionTitle => 'تحويل النص إلى كلام';

  @override
  String get ttsServicesPageSettingsTooltip => 'إعدادات تحويل النص إلى كلام';

  @override
  String get ttsServicesPageAddTooltip => 'إضافة';

  @override
  String get asrServicesSectionTitle => 'التعرّف على الكلام';

  @override
  String get asrServicesSectionDescription =>
      'حوّل الكلام إلى نص باستخدام خدمة على الجهاز أو من النظام أو سحابية.';

  @override
  String get asrServicesAddTooltip => 'إضافة خدمة تعرّف على الكلام';

  @override
  String get asrServicesEmptyTitle => 'لا توجد خدمة تعرّف على الكلام';

  @override
  String get asrServicesEmptySubtitle =>
      'أضف خدمة لإظهار الميكروفون في حقل إدخال المحادثة.';

  @override
  String get asrServicesOnDeviceGroup => 'على الجهاز';

  @override
  String get asrServicesCloudGroup => 'سحابية';

  @override
  String get asrServicesSystemTitle => 'النظام';

  @override
  String get asrServicesSystemSubtitle =>
      'يستخدم أداة التعرّف المدمجة في الجهاز';

  @override
  String get asrServicesLocalTitle => 'نموذج دون اتصال';

  @override
  String get asrServicesLocalSubtitle =>
      'يعمل دون اتصال على هذا الجهاز بعد التنزيل';

  @override
  String get asrServicesOpenAiTitle => 'OpenAI Realtime';

  @override
  String get asrServicesOpenAiSubtitle => 'تفريغ صوتي متدفق بزمن استجابة منخفض';

  @override
  String get asrServicesDeepSeekSubtitle =>
      'يفرّغ التسجيلات ويكتشف اللغة تلقائيًا';

  @override
  String get asrServicesGroqSubtitle => 'تفريغ صوتي مقسّم عبر Whisper';

  @override
  String get asrServicesMistralSubtitle => 'تفريغ صوتي مقسّم عبر Voxtral';

  @override
  String get asrServicesElevenLabsSubtitle => 'تفريغ صوتي مقسّم عبر Scribe';

  @override
  String get asrServicesDashScopeTitle => 'DashScope';

  @override
  String get asrServicesDashScopeSubtitle => 'تفريغ صوتي فوري عبر Qwen';

  @override
  String get asrServicesVolcengineTitle => 'Volcengine';

  @override
  String get asrServicesVolcengineSubtitle => 'تفريغ صوتي متدفق عبر Doubao';

  @override
  String get asrServicesMimoTitle => 'MiMo';

  @override
  String get asrServicesMimoSubtitle => 'تفريغ صوتي سحابي مقسّم';

  @override
  String get asrServicesStepTitle => 'Step';

  @override
  String get asrServicesStepSubtitle => 'تفريغ صوتي مقسّم عبر Step Audio';

  @override
  String get asrServicesAddTitle => 'إضافة خدمة تعرّف على الكلام';

  @override
  String get asrServicesEditTitle => 'تعديل خدمة التعرّف على الكلام';

  @override
  String get asrServicesSelectedLabel => 'مُختارة';

  @override
  String get asrServicesUnavailableLabel => 'غير متاحة';

  @override
  String get asrServicesEditAction => 'تعديل';

  @override
  String get asrServicesDeleteAction => 'حذف';

  @override
  String get asrServicesCancelAction => 'إلغاء';

  @override
  String get asrServicesAddAction => 'إضافة';

  @override
  String get asrServicesSaveAction => 'حفظ';

  @override
  String get asrServicesNameLabel => 'الاسم';

  @override
  String get asrServicesApiKeyLabel => 'مفتاح API';

  @override
  String get asrServicesEndpointLabel => 'نقطة الوصول';

  @override
  String get asrServicesRecognitionModeLabel => 'وضع التعرّف';

  @override
  String get asrServicesRealtimeMode => 'فوري';

  @override
  String get asrServicesRecordedMode => 'صوت مسجّل';

  @override
  String get asrServicesQwenAudioSubtitle => 'تفريغ صوتي فوري أو للصوت المسجّل';

  @override
  String get asrServicesQwenTokenPlanHint =>
      'لـ Token Plan، اختر «صوت مسجّل»، وأدخل token-plan كمعرّف مساحة العمل، واختر منطقة مفتاحك.';

  @override
  String get asrServicesWorkspaceIdHint => 'مثال: token-plan';

  @override
  String get asrServicesEndpointOverrideLabel => 'نقطة وصول مخصصة (اختياري)';

  @override
  String get asrServicesWorkspaceIdInvalid =>
      'أدخل معرّف مساحة عمل، وليس رابطًا.';

  @override
  String get asrServicesWebSocketEndpointInvalid =>
      'أدخل نقطة وصول ws:// أو wss:// كاملة بدون بيانات اعتماد أو جزء (#).';

  @override
  String get asrServicesHttpEndpointInvalid =>
      'أدخل نقطة وصول http:// أو https:// كاملة بدون بيانات اعتماد أو جزء (#).';

  @override
  String get asrServicesModelLabel => 'النموذج';

  @override
  String get asrServicesResourceIdLabel => 'معرّف المورد';

  @override
  String get asrServicesLanguageLabel => 'اللغة';

  @override
  String get asrServicesAutomaticLabel => 'تلقائي';

  @override
  String get asrServicesApiKeyRequired => 'أدخل مفتاح API لاستخدام هذه الخدمة.';

  @override
  String get asrServicesChooseModelTitle => 'النموذج';

  @override
  String get asrServicesModelDownloadAction => 'تنزيل';

  @override
  String get asrServicesModelUseAction => 'استخدام النموذج';

  @override
  String get asrServicesModelDeleteAction => 'إزالة التنزيل';

  @override
  String get asrServicesModelDownloadedLabel => 'تم التنزيل';

  @override
  String get asrServicesModelDownloadingLabel => 'جارٍ التنزيل…';

  @override
  String get asrServicesModelNotDownloadedLabel => 'غير مُنزّل';

  @override
  String asrServicesDownloadFailed(String error) {
    return 'فشل تنزيل النموذج: $error';
  }

  @override
  String get asrServicesSystemChecking => 'جارٍ الفحص…';

  @override
  String get asrServicesSystemAvailable => 'متاح';

  @override
  String get asrServicesSystemCheckFailed =>
      'التعرّف على الكلام من النظام غير متاح على هذا الجهاز.';

  @override
  String get asrServicesMicrophonePermissionDenied =>
      'لم يتم منح إذن الميكروفون.';

  @override
  String get asrServicesNoSpeechDetected => 'لم يتم اكتشاف أي كلام.';

  @override
  String asrServicesRecognitionFailed(String error) {
    return 'فشل التعرّف على الكلام: $error';
  }

  @override
  String get ttsServicesPageAddNotImplemented =>
      'إضافة خدمة تحويل النص إلى كلام غير مُنفّذة';

  @override
  String get ttsServicesPageSystemTtsTitle => 'صوت النظام';

  @override
  String get ttsServicesPageSystemTtsAvailableSubtitle =>
      'استخدام تحويل النص إلى كلام المدمج في النظام';

  @override
  String ttsServicesPageSystemTtsUnavailableSubtitle(String error) {
    return 'غير متاح: $error';
  }

  @override
  String get ttsServicesPageSystemTtsUnavailableNotInitialized =>
      'لم تتم التهيئة';

  @override
  String get ttsServicesPageTestSpeechText => 'مرحبًا، هذا اختبار للصوت.';

  @override
  String get ttsServicesPageConfigureTooltip => 'إعداد';

  @override
  String get ttsServicesPageTestVoiceTooltip => 'اختبار الصوت';

  @override
  String get ttsServicesPageStopTooltip => 'إيقاف';

  @override
  String get ttsServicesPageDeleteTooltip => 'حذف';

  @override
  String get ttsServicesPageSystemTtsSettingsTitle => 'إعدادات صوت النظام';

  @override
  String get ttsServicesPageEngineLabel => 'المحرك';

  @override
  String get ttsServicesPageAutoLabel => 'تلقائي';

  @override
  String get ttsServicesPageLanguageLabel => 'اللغة';

  @override
  String get ttsServicesPageSpeechRateLabel => 'سرعة الكلام';

  @override
  String get ttsServicesPagePitchLabel => 'طبقة الصوت';

  @override
  String get ttsServicesPageSettingsSavedMessage => 'تم حفظ الإعدادات.';

  @override
  String get ttsServicesPageDoneButton => 'تم';

  @override
  String get ttsServicesPageNetworkSectionTitle =>
      'تحويل النص إلى كلام عبر الشبكة';

  @override
  String get ttsServicesPageNoNetworkServices =>
      'لا توجد خدمات تحويل نص إلى كلام.';

  @override
  String get ttsServicesDialogAddTitle => 'إضافة خدمة تحويل نص إلى كلام';

  @override
  String get ttsServicesDialogEditTitle => 'تعديل خدمة تحويل النص إلى كلام';

  @override
  String get ttsServicesDialogProviderType => 'المزوّد';

  @override
  String get ttsServicesDialogCancelButton => 'إلغاء';

  @override
  String get ttsServicesDialogAddButton => 'إضافة';

  @override
  String get ttsServicesDialogSaveButton => 'حفظ';

  @override
  String get ttsServicesFieldNameLabel => 'الاسم';

  @override
  String get ttsServicesFieldApiKeyLabel => 'مفتاح API';

  @override
  String get ttsServicesFieldBaseUrlLabel => 'رابط الـ API الأساسي';

  @override
  String get ttsServicesFieldModelLabel => 'النموذج';

  @override
  String get ttsServicesFieldVoiceLabel => 'الصوت';

  @override
  String ttsServicesDeepSeekVoice(String voiceId) {
    String _temp0 = intl.Intl.selectLogic(voiceId, {
      'stella': 'Stella (أنثى)',
      'tide': 'Tide (ذكر)',
      'other': '$voiceId',
    });
    return '$_temp0';
  }

  @override
  String get ttsServicesFieldVoiceIdLabel => 'معرّف الصوت';

  @override
  String get ttsServicesFieldEmotionLabel => 'المشاعر';

  @override
  String get ttsServicesFieldSpeedLabel => 'السرعة';

  @override
  String get ttsServicesFieldLanguageTypeLabel => 'نوع اللغة';

  @override
  String get ttsServicesFieldLanguageLabel => 'اللغة';

  @override
  String get ttsServicesFieldWorkspaceIdLabel => 'معرّف مساحة العمل';

  @override
  String get ttsServicesFieldRegionLabel => 'المنطقة';

  @override
  String get ttsServicesFieldFormatLabel => 'تنسيق الصوت';

  @override
  String get ttsServicesFieldOutputFormatLabel => 'تنسيق الإخراج';

  @override
  String get ttsServicesFieldSampleRateLabel => 'معدل العيّنات';

  @override
  String get ttsServicesFieldVolumeLabel => 'مستوى الصوت';

  @override
  String get ttsServicesFieldPitchLabel => 'طبقة الصوت';

  @override
  String get ttsServicesFieldLanguageBoostLabel => 'تعزيز اللغة';

  @override
  String get ttsServicesFieldBitrateLabel => 'معدل البت';

  @override
  String get ttsServicesFieldChannelLabel => 'القنوات';

  @override
  String get ttsServicesFieldSubtitlesLabel => 'إنشاء ترجمة نصية';

  @override
  String get ttsServicesFieldPronunciationDictionaryLabel =>
      'قاموس النطق (عنصر واحد في كل سطر)';

  @override
  String get ttsServicesFieldInstructionLabel => 'الأسلوب / وصف الصوت';

  @override
  String get ttsServicesFieldStreamingLabel => 'التدفق';

  @override
  String get ttsServicesFieldOptimizeTextPreviewLabel => 'تحسين معاينة النص';

  @override
  String get ttsServicesFieldReferenceAudioLabel =>
      'صوت مرجعي (data URI بصيغة WAV/MP3)';

  @override
  String get ttsServicesFieldChooseReferenceAudioButton => 'اختيار صوت مرجعي';

  @override
  String get ttsServicesFieldTemperatureLabel => 'درجة الحرارة';

  @override
  String get ttsServicesFieldTopPLabel => 'Top P';

  @override
  String get ttsServicesFieldLatencyLabel => 'زمن الاستجابة';

  @override
  String get ttsServicesEmotionAutoLabel => 'مطابقة تلقائية';

  @override
  String get ttsServicesValidationApiKeyRequired => 'مفتاح API مطلوب';

  @override
  String get ttsServicesValidationReferenceIdRequired =>
      'معرّف الصوت/المرجع مطلوب';

  @override
  String get ttsServicesValidationInstructionRequired => 'وصف الصوت مطلوب';

  @override
  String ttsServicesValidationSampleRate(String format, String rates) {
    return '$format يتطلب $rates هرتز.';
  }

  @override
  String get ttsServicesViewDetailsButton => 'عرض التفاصيل';

  @override
  String get ttsServicesDialogErrorTitle => 'تفاصيل الخطأ';

  @override
  String get ttsServicesCloseButton => 'إغلاق';

  @override
  String get ttsSettingsPageTitle => 'إعدادات تحويل النص إلى كلام';

  @override
  String get ttsSettingsPlaybackSection => 'التشغيل';

  @override
  String get ttsSettingsAutoPlayTitle => 'تشغيل ردود المساعد تلقائيًا';

  @override
  String get ttsSettingsAutoPlayDescription =>
      'بدء القراءة الصوتية تلقائيًا بعد انتهاء رد المساعد.';

  @override
  String get ttsSettingsCacheReplayTitle => 'إعادة استخدام الصوت عند الإعادة';

  @override
  String get ttsSettingsCacheReplayDescription =>
      'إعادة تشغيل الصوت المُولّد عبر الشبكة دون طلب خدمة تحويل النص إلى كلام مرة أخرى.';

  @override
  String get ttsSettingsTextSelectionSection => 'اختيار النص';

  @override
  String get ttsSettingsTextSelectionFallbackDescription =>
      'إذا لم يُعثر على نص مطابق، يُقرأ الرد كاملًا.';

  @override
  String get ttsSettingsTextSelectionFullTextTitle => 'النص كاملًا';

  @override
  String get ttsSettingsTextSelectionFullTextDescription =>
      'قراءة رد المساعد كاملًا.';

  @override
  String get ttsSettingsTextSelectionQuotedOnlyTitle => 'النص المقتبس فقط';

  @override
  String get ttsSettingsTextSelectionQuotedOnlyDescription =>
      'قراءة النص داخل “” أو ‘’ أو \"\" أو \'\' أو 「」 أو 『』.';

  @override
  String get ttsSettingsTextSelectionOutsideParenthesesTitle => 'خارج الأقواس';

  @override
  String get ttsSettingsTextSelectionOutsideParenthesesDescription =>
      'تخطي النص داخل () و（）.';

  @override
  String get ttsSettingsTextSelectionItalicOnlyTitle => 'النص المائل فقط';

  @override
  String get ttsSettingsTextSelectionItalicOnlyDescription =>
      'قراءة النص المائل في Markdown أو HTML.';

  @override
  String get ttsSettingsTextSelectionNonItalicTitle => 'النص غير المائل فقط';

  @override
  String get ttsSettingsTextSelectionNonItalicDescription =>
      'تخطي النص المائل في Markdown أو HTML.';

  @override
  String get ttsFloatingPlayerLabel => 'مشغّل الصوت';

  @override
  String get ttsFloatingPauseTooltip => 'إيقاف مؤقت';

  @override
  String get ttsFloatingResumeTooltip => 'استئناف';

  @override
  String get ttsFloatingReplayTooltip => 'إعادة التشغيل';

  @override
  String get ttsFloatingRewind15Tooltip => 'رجوع 15 ثانية';

  @override
  String get ttsFloatingForward15Tooltip => 'تقديم 15 ثانية';

  @override
  String get ttsFloatingSpeedTooltip => 'سرعة التشغيل';

  @override
  String get ttsFloatingCloseTooltip => 'إغلاق المشغّل';

  @override
  String get ttsFloatingExpandTooltip => 'توسيع أدوات التشغيل';

  @override
  String get ttsFloatingCollapseTooltip => 'طيّ أدوات التشغيل';

  @override
  String get ttsFloatingSaveTooltip => 'حفظ الصوت';

  @override
  String get ttsSaveDialogTitle => 'حفظ الصوت';

  @override
  String get ttsSaveSuccess => 'تم حفظ الصوت بنجاح.';

  @override
  String get ttsSaveNothing => 'لا يوجد صوت متاح للحفظ.';

  @override
  String ttsSaveFailed(String message) {
    return 'فشل حفظ الصوت: $message';
  }

  @override
  String imageViewerPageShareFailedOpenFile(String message) {
    return 'تعذّرت المشاركة، تمت محاولة فتح الملف: $message';
  }

  @override
  String imageViewerPageShareFailed(String error) {
    return 'فشلت المشاركة: $error';
  }

  @override
  String get imageViewerPageShareButton => 'مشاركة الصورة';

  @override
  String get imageViewerPageCloseButton => 'إغلاق المعاينة';

  @override
  String get imageViewerPageSaveButton => 'حفظ الصورة';

  @override
  String get imageViewerPageCopyButton => 'نسخ الصورة';

  @override
  String get imageViewerPagePreviousButton => 'الصورة السابقة';

  @override
  String get imageViewerPageNextButton => 'الصورة التالية';

  @override
  String imageViewerPageCounter(int index, int total) {
    return '$index/$total';
  }

  @override
  String imageViewerPageImageLabel(int index, int total) {
    return 'الصورة $index من $total';
  }

  @override
  String get imageViewerPageImageLoadFailed => 'تعذّر تحميل الصورة';

  @override
  String get imageViewerPageSaveSuccess => 'تم الحفظ في المعرض';

  @override
  String imageViewerPageSaveFailed(String error) {
    return 'فشل الحفظ: $error';
  }

  @override
  String get settingsShare => 'Kelivo - مساعد ذكاء اصطناعي مفتوح المصدر';

  @override
  String get searchProviderBingLocalDescription =>
      'يستخدم استخراج بيانات الويب لجلب نتائج Bing. لا يتطلب مفتاح API؛ وقد يكون غير مستقر.';

  @override
  String get searchProviderDuckDuckGoDescription =>
      'بحث DuckDuckGo المهتم بالخصوصية عبر DDGS. لا يتطلب مفتاح API؛ ويدعم اختيار المنطقة.';

  @override
  String get searchProviderBraveDescription =>
      'محرك بحث مستقل من Brave. يهتم بالخصوصية دون تتبع أو تنميط.';

  @override
  String get searchProviderExaDescription =>
      'بحث عصبي بفهم دلالي. ممتاز للأبحاث والعثور على محتوى محدد.';

  @override
  String get searchProviderExaMcpDescription =>
      'بحث Exa عبر MCP. مفتاح API اختياري للاستخدام المجاني المحدود.';

  @override
  String get searchProviderLinkUpDescription =>
      'API بحث يقدّم إجابات مع مصادرها. يوفر النتائج وملخصات مُنشأة بالذكاء الاصطناعي.';

  @override
  String get searchProviderMetasoDescription =>
      'بحث صيني من Metaso. مُحسّن للمحتوى الصيني مع قدرات ذكاء اصطناعي.';

  @override
  String get searchProviderSearXNGDescription =>
      'محرك بحث وصفي يحترم الخصوصية. يتطلب خادمًا مستضافًا ذاتيًا؛ بدون تتبع.';

  @override
  String get searchProviderFourGetDescription =>
      'بحث في الويب عبر خادم 4get عام أو مستضاف ذاتيًا مع تفعيل الـ API.';

  @override
  String get searchProviderTavilyDescription =>
      'API بحث بالذكاء الاصطناعي مُحسّن للنماذج اللغوية. يقدّم نتائج عالية الجودة وذات صلة.';

  @override
  String get searchProviderZhipuDescription =>
      'بحث صيني بالذكاء الاصطناعي من Zhipu AI. مُحسّن للمحتوى والاستعلامات الصينية.';

  @override
  String get searchProviderOllamaDescription =>
      'API بحث الويب من Ollama. يزوّد النماذج بمعلومات محدّثة.';

  @override
  String get searchProviderDeepSeekDescription =>
      'واجهات DeepSeek الرسمية للبحث في الويب وجلب الصفحات. يستخدم مفتاح DeepSeek API.';

  @override
  String get searchProviderJinaDescription =>
      'منصة بحث بالذكاء الاصطناعي تضم التضمينات وإعادة الترتيب وقارئ الويب والبحث العميق ونماذج لغوية صغيرة. متعددة اللغات والوسائط.';

  @override
  String get searchServiceNameBingLocal => 'Bing (محلي)';

  @override
  String get searchServiceNameDuckDuckGo => 'DuckDuckGo';

  @override
  String get searchServiceNameTavily => 'Tavily';

  @override
  String get searchServiceNameExa => 'Exa';

  @override
  String get searchServiceNameExaMcp => 'Exa MCP';

  @override
  String get searchServiceNameZhipu => 'Zhipu AI';

  @override
  String get searchServiceNameSearXNG => 'SearXNG';

  @override
  String get searchServiceNameFourGet => '4get';

  @override
  String get searchServiceNameLinkUp => 'LinkUp';

  @override
  String get searchServiceNameBrave => 'Brave Search';

  @override
  String get searchServiceNameMetaso => 'Metaso';

  @override
  String get searchServiceNameOllama => 'Ollama';

  @override
  String get searchServiceNameDeepSeek => 'DeepSeek';

  @override
  String get searchServiceNameJina => 'Jina';

  @override
  String get searchServiceNamePerplexity => 'Perplexity';

  @override
  String get searchProviderPerplexityDescription =>
      'API بحث Perplexity. نتائج ويب مرتّبة مع تصفية حسب المنطقة والنطاق.';

  @override
  String get searchServiceNameBocha => 'Bocha';

  @override
  String get searchProviderBochaDescription =>
      'API بحث الويب من Bocha. نتائج ويب دقيقة مع ملخصات اختيارية.';

  @override
  String get searchServiceNameDoubao => 'Doubao';

  @override
  String get searchProviderDoubaoDescription =>
      'API بحث الويب Doubao من Volcano Engine.';

  @override
  String get searchServiceNameSerper => 'Serper';

  @override
  String get searchProviderSerperDescription =>
      'API بحث Google عبر Serper. نتائج ويب سريعة مع تصفية اختيارية حسب الدولة واللغة والوقت والصفحة.';

  @override
  String get searchServiceNameQuerit => 'Querit';

  @override
  String get searchProviderQueritDescription =>
      'API بحث Querit لتطبيقات النماذج اللغوية. يُرجع نتائج ويب فورية مع تصفية حسب الموقع والوقت والدولة واللغة.';

  @override
  String get searchServiceNameGrok => 'Grok';

  @override
  String get searchProviderGrokDescription =>
      'بحث Grok عبر xAI Responses API. يستخدم أدوات البحث في الويب وX ويُرجع المصادر المقتبسة.';

  @override
  String get searchServiceNameStepFun => 'StepFun';

  @override
  String get searchProviderStepFunDescription =>
      'بحث الويب من StepFun عبر POST /v1/search.';

  @override
  String get searchServiceNameFirecrawl => 'Firecrawl';

  @override
  String get searchProviderFirecrawlDescription =>
      'Firecrawl Search API v2. مفتاح API اختياري. الاستخراج (Scrape) غير مدعوم هنا.';

  @override
  String get searchServiceNameTinyFish => 'TinyFish';

  @override
  String get searchProviderTinyFishDescription =>
      'API بحث TinyFish مع تصفية حسب المنطقة/اللغة. يتطلب مفتاح API. الجلب/الاستخراج غير مدعوم هنا.';

  @override
  String get searchServiceNameAnySearch => 'AnySearch';

  @override
  String get searchProviderAnySearchDescription =>
      'بحث موحّد لوكلاء الذكاء الاصطناعي مع توجيه تلقائي بين الويب ومصادر البيانات المتخصصة. مفتاح API اختياري.';

  @override
  String get searchServiceNameKagi => 'Kagi';

  @override
  String get searchProviderKagiDescription =>
      'API بحث Kagi. يُرجع نتائج بحث ويب مميزة من Kagi.';

  @override
  String get searchServiceNameKimi => 'Kimi';

  @override
  String get searchProviderKimiDescription =>
      'API بحث Kimi. نسخة Pro تُرجع مقتطفات محتوى ويب ذات صلة؛ ونسخة Basic تُرجع العناوين والروابط والمقتطفات القصيرة.';

  @override
  String get searchServiceNameParallel => 'Parallel';

  @override
  String get searchProviderParallelDescription =>
      'API بحث Parallel. يُرجع مقتطفات ويب مُحسّنة للنماذج اللغوية بأوضاع turbo وfast وbasic وadvanced.';

  @override
  String get searchServicesDialogSearchMode => 'وضع البحث';

  @override
  String get searchServiceNameYou => 'You.com';

  @override
  String get searchProviderYouDescription =>
      'API بحث You.com. يُرجع نتائج الويب والأخبار مع أبرز المقاطع أو المقتطفات.';

  @override
  String get searchServiceNameKeenable => 'Keenable';

  @override
  String get searchProviderKeenableDescription =>
      'بحث Keenable. مفتاح API اختياري؛ وبدونه تستخدم الطلبات نقطة الوصول العامة.';

  @override
  String get searchServicesDialogContentMode => 'وضع المحتوى';

  @override
  String get searchServicesDialogHighlights => 'أبرز المقاطع';

  @override
  String get searchServicesDialogSnippets => 'المقتطفات';

  @override
  String get searchServicesDialogWebSearch => 'البحث في الويب';

  @override
  String get searchServicesDialogLlmContext => 'سياق النموذج اللغوي';

  @override
  String get searchServicesDialogMaximumTokens => 'الحد الأقصى للرموز';

  @override
  String get searchServicesDialogMaximumTokensInvalid =>
      'يجب أن يكون الحد الأقصى للرموز بين 1024 و32768.';

  @override
  String get searchServiceNameKelivo => 'Kelivo';

  @override
  String get searchServicesDialogCountryOptional => 'الدولة/المنطقة (اختياري)';

  @override
  String get searchServicesDialogLanguageOptional => 'اللغة (اختياري)';

  @override
  String get searchServicesDialogTimeFilterOptional => 'تصفية الوقت (اختياري)';

  @override
  String get searchServicesDialogPageOptional => 'الصفحة (اختياري)';

  @override
  String get searchServicesDialogPageInvalid =>
      'يجب أن تكون الصفحة عددًا صحيحًا موجبًا.';

  @override
  String get searchServicesDialogSitesIncludeOptional =>
      'تضمين مواقع (اختياري)';

  @override
  String get searchServicesDialogSitesExcludeOptional =>
      'استبعاد مواقع (اختياري)';

  @override
  String get searchServicesDialogTimeRangeOptional => 'النطاق الزمني (اختياري)';

  @override
  String get searchServicesDialogCountriesOptional => 'الدول (اختياري)';

  @override
  String get searchServicesDialogLanguagesOptional => 'اللغات (اختياري)';

  @override
  String get searchServicesDialogSitesHint => 'example.com, docs.example.com';

  @override
  String get searchServicesDialogTimeRangeHint => 'd7';

  @override
  String get searchServicesDialogCountriesHint => 'united states, japan';

  @override
  String get searchServicesDialogLanguagesHint => 'english, japanese';

  @override
  String get generationInterrupted => 'توقف التوليد';

  @override
  String get titleForLocale => 'محادثة جديدة';

  @override
  String get temporaryChatTitle => 'محادثة مؤقتة';

  @override
  String get temporaryChatEmptyMessage =>
      'المحادثات المؤقتة لا تظهر في السجل وتُحذف بالكامل بعد مغادرتها.';

  @override
  String get temporaryChatToggleTooltip => 'تبديل المحادثة المؤقتة';

  @override
  String get quickPhraseBackTooltip => 'رجوع';

  @override
  String get quickPhraseGlobalTitle => 'العبارات السريعة';

  @override
  String get quickPhraseAssistantTitle => 'عبارات المساعد السريعة';

  @override
  String get quickPhraseAddTooltip => 'إضافة عبارة سريعة';

  @override
  String get quickPhraseEmptyMessage => 'لا توجد عبارات سريعة بعد';

  @override
  String get quickPhraseAddTitle => 'إضافة عبارة سريعة';

  @override
  String get quickPhraseEditTitle => 'تعديل العبارة السريعة';

  @override
  String get quickPhraseTitleLabel => 'العنوان';

  @override
  String get quickPhraseContentLabel => 'المحتوى';

  @override
  String get quickPhraseCancelButton => 'إلغاء';

  @override
  String get quickPhraseSaveButton => 'حفظ';

  @override
  String get instructionInjectionTitle => 'حقن التعليمات';

  @override
  String get instructionInjectionBackTooltip => 'رجوع';

  @override
  String get instructionInjectionAddTooltip => 'إضافة تعليمات';

  @override
  String get instructionInjectionImportTooltip => 'استيراد من ملفات';

  @override
  String get instructionInjectionEmptyMessage =>
      'لا توجد بطاقات حقن تعليمات بعد';

  @override
  String get instructionInjectionDefaultTitle => 'وضع التعلّم';

  @override
  String get instructionInjectionAddTitle => 'إضافة حقن تعليمات';

  @override
  String get instructionInjectionEditTitle => 'تعديل حقن التعليمات';

  @override
  String get instructionInjectionNameLabel => 'الاسم';

  @override
  String get instructionInjectionPromptLabel => 'الموجّه';

  @override
  String get instructionInjectionUngroupedGroup => 'بدون مجموعة';

  @override
  String get instructionInjectionGroupLabel => 'المجموعة';

  @override
  String get instructionInjectionGroupHint => 'اختياري';

  @override
  String instructionInjectionImportSuccess(int count) {
    return 'تم استيراد $count من التعليمات';
  }

  @override
  String get instructionInjectionSheetSubtitle =>
      'اختر موجّهًا لتطبيقه قبل المحادثة';

  @override
  String get mcpJsonEditButtonTooltip => 'تعديل JSON';

  @override
  String get mcpJsonEditTitle => 'تعديل JSON';

  @override
  String get mcpJsonEditParseFailed => 'فشل تحليل JSON';

  @override
  String get mcpJsonEditSavedApplied => 'تم الحفظ والتطبيق';

  @override
  String get mcpTimeoutSettingsTooltip => 'تعيين مهلة استدعاء الأداة';

  @override
  String get mcpTimeoutDialogTitle => 'مهلة استدعاء الأداة';

  @override
  String get mcpTimeoutSecondsLabel => 'مهلة استدعاء الأداة (بالثواني)';

  @override
  String get mcpTimeoutInvalid => 'أدخل عددًا موجبًا من الثواني';

  @override
  String get quickPhraseEditButton => 'تعديل';

  @override
  String get quickPhraseDeleteButton => 'حذف';

  @override
  String get quickPhraseMenuTitle => 'العبارات السريعة';

  @override
  String get chatInputBarQuickPhraseTooltip => 'العبارات السريعة';

  @override
  String get assistantEditQuickPhraseDescription =>
      'إدارة العبارات السريعة لهذا المساعد. اضغط الزر أدناه لإضافة عبارات.';

  @override
  String get assistantEditManageQuickPhraseButton => 'إدارة العبارات السريعة';

  @override
  String get assistantEditPageMemoryTab => 'الذاكرة';

  @override
  String get assistantEditLocalToolTimeInfoTitle => 'معلومات الوقت';

  @override
  String get assistantEditLocalToolTimeInfoSubtitle =>
      'قراءة تاريخ الجهاز ويوم الأسبوع والوقت والمنطقة الزمنية وفرق UTC والطابع الزمني.';

  @override
  String get assistantEditLocalToolClipboardTitle => 'الحافظة';

  @override
  String get assistantEditLocalToolClipboardSubtitle =>
      'قراءة نص عادي من حافظة الجهاز أو كتابته فيها عند الحاجة الصريحة.';

  @override
  String get assistantEditLocalToolTextToSpeechTitle => 'تحويل النص إلى كلام';

  @override
  String get assistantEditLocalToolTextToSpeechSubtitle =>
      'السماح للمساعد بقراءة النص بصوت عالٍ باستخدام إعدادات تحويل النص إلى كلام.';

  @override
  String get assistantEditLocalToolAskUserTitle => 'سؤال المستخدم';

  @override
  String get assistantEditLocalToolAskUserSubtitle =>
      'السماح للمساعد بطرح أسئلة قصيرة والمتابعة بعد إجابتك.';

  @override
  String get assistantEditLocalToolCalculateTitle => 'الآلة الحاسبة';

  @override
  String get assistantEditLocalToolCalculateSubtitle =>
      'حساب التعابير الرياضية، يدعم + - * / والأُسس والجذر وsin وcos وغيرها.';

  @override
  String get assistantEditLocalToolScreenTimeTitle => 'مدة استخدام الشاشة';

  @override
  String get assistantEditLocalToolScreenTimeSubtitle =>
      'الاستعلام عن استخدام التطبيقات على هذا الجهاز، يتطلب إذن الوصول إلى بيانات الاستخدام.';

  @override
  String get chatMessageWidgetScreenTimeTotal => 'إجمالي مدة استخدام الشاشة';

  @override
  String get chatMessageWidgetScreenTimePermissionRequired =>
      'لم يتم منح إذن الوصول إلى بيانات الاستخدام. يُرجى تفعيله من إعدادات النظام والمحاولة مرة أخرى.';

  @override
  String get assistantEditLocalToolCalendarQueryTitle => 'الاستعلام عن التقويم';

  @override
  String get assistantEditLocalToolCalendarQuerySubtitle =>
      'قراءة أحداث التقويم على هذا الجهاز، يتطلب إذن التقويم.';

  @override
  String get assistantEditLocalToolCalendarCreateTitle => 'إنشاء حدث';

  @override
  String get assistantEditLocalToolCalendarCreateSubtitle =>
      'إنشاء أحداث في التقويم على هذا الجهاز بعد تأكيدك، يتطلب إذن التقويم.';

  @override
  String get assistantEditLocalToolLocationTitle => 'الموقع الحالي';

  @override
  String get assistantEditLocalToolLocationSubtitle =>
      'قراءة الموقع مرة واحدة من هذا الجهاز، يتطلب إذن الموقع.';

  @override
  String get assistantEditLocalToolWeatherTitle => 'الطقس';

  @override
  String get assistantEditLocalToolWeatherSubtitle =>
      'جلب طقس Apple للموقع الحالي أو موقع محدد. يظهر إسناد WeatherKit في النتيجة.';

  @override
  String get assistantEditLocalToolHealthTitle => 'ملخص الصحة';

  @override
  String get assistantEditLocalToolHealthSubtitle =>
      'قراءة ملخص نشاط يحافظ على الخصوصية من Apple Health، يتطلب إذن الوصول إلى الصحة.';

  @override
  String assistantEditLocalToolHealthSelectedCount(int selected, int total) {
    return 'تم تحديد $selected/$total';
  }

  @override
  String get healthDataSettingsTitle => 'البيانات الصحية';

  @override
  String get healthDataSettingsDescription =>
      'إشارات HealthKit المتاحة للمساعد الحالي في المحادثات اليومية. المفاتيح تتحكم فيما قد يحاول Kelivo قراءته؛ وما زال iOS يدير الوصول الفعلي إلى بيانات الصحة.';

  @override
  String healthDataSettingsBadge(int selected, int total) {
    return '$selected/$total مفعّل';
  }

  @override
  String get healthDataSettingsIosReadTitle => 'قراءة صحة iOS';

  @override
  String get healthDataSettingsIosReadSubtitle =>
      'الجهاز متاح، ونطاق القراءة يديره iOS';

  @override
  String get healthDataSettingsOpenSystemSettings => 'فتح إعدادات النظام';

  @override
  String get healthDataSettingsEnableAll => 'تفعيل الكل';

  @override
  String get healthDataSettingsDisableAll => 'تعطيل الكل';

  @override
  String get healthDataSettingsCategoryActivity => 'النشاط';

  @override
  String get healthDataSettingsCategoryRest => 'الراحة';

  @override
  String get healthDataSettingsCategoryHeart => 'القلب';

  @override
  String get healthDataSettingsCategoryBody => 'الجسم';

  @override
  String get healthDataSettingsTypeStepsTitle => 'الخطوات';

  @override
  String get healthDataSettingsTypeStepsSubtitle => 'ملخص خطوات المشي';

  @override
  String get healthDataSettingsTypeDaylightTitle => 'ضوء الشمس';

  @override
  String get healthDataSettingsTypeDaylightSubtitle =>
      'الوقت في ضوء النهار خارجًا';

  @override
  String get healthDataSettingsTypeActiveEnergyTitle => 'الطاقة';

  @override
  String get healthDataSettingsTypeActiveEnergySubtitle =>
      'الطاقة النشطة المحروقة';

  @override
  String get healthDataSettingsTypeExerciseMinutesTitle => 'التمرين';

  @override
  String get healthDataSettingsTypeExerciseMinutesSubtitle =>
      'دقائق التمرين في Apple';

  @override
  String get healthDataSettingsTypeStandTimeTitle => 'الوقوف';

  @override
  String get healthDataSettingsTypeStandTimeSubtitle => 'وقت الوقوف';

  @override
  String get healthDataSettingsTypeDistanceTitle => 'المسافة';

  @override
  String get healthDataSettingsTypeDistanceSubtitle => 'مسافة المشي والجري';

  @override
  String get healthDataSettingsTypeWorkoutsTitle => 'التمارين الرياضية';

  @override
  String get healthDataSettingsTypeWorkoutsSubtitle =>
      'سجلات التمارين: النوع والمدة والمسافة والطاقة';

  @override
  String get healthDataSettingsTypeSleepTitle => 'النوم';

  @override
  String get healthDataSettingsTypeSleepSubtitle =>
      'آخر 24 ساعة: النوم والوقت في السرير وفترات الاستيقاظ ومراحل النوم';

  @override
  String get healthDataSettingsTypeMindfulnessTitle => 'الاسترخاء';

  @override
  String get healthDataSettingsTypeMindfulnessSubtitle =>
      'فترات اليقظة الذهنية أو الاسترخاء';

  @override
  String get healthDataSettingsTypeHeartRateTitle => 'معدل ضربات القلب';

  @override
  String get healthDataSettingsTypeHeartRateSubtitle =>
      'آخر قراءة لمعدل ضربات القلب';

  @override
  String get healthDataSettingsTypeRestingHeartRateTitle =>
      'معدل ضربات القلب أثناء الراحة';

  @override
  String get healthDataSettingsTypeRestingHeartRateSubtitle =>
      'قراءة معدل ضربات القلب أثناء الراحة';

  @override
  String get healthDataSettingsTypeBloodOxygenTitle => 'أكسجين الدم';

  @override
  String get healthDataSettingsTypeBloodOxygenSubtitle =>
      'نسبة تشبع الدم بالأكسجين';

  @override
  String get healthDataSettingsTypeDietaryEnergyTitle => 'الطاقة الغذائية';

  @override
  String get healthDataSettingsTypeDietaryEnergySubtitle =>
      'سجل السعرات الحرارية الغذائية';

  @override
  String get healthDataSettingsTypeWaterTitle => 'الماء';

  @override
  String get healthDataSettingsTypeWaterSubtitle => 'سجل شرب الماء';

  @override
  String get healthDataSettingsTypeWeightTitle => 'الوزن';

  @override
  String get healthDataSettingsTypeWeightSubtitle => 'قراءة وزن الجسم';

  @override
  String get healthDataSettingsTypeBmiTitle => 'مؤشر كتلة الجسم';

  @override
  String get healthDataSettingsTypeBmiSubtitle => 'مؤشر كتلة الجسم (BMI)';

  @override
  String get healthDataSettingsTypeBloodGlucoseTitle => 'سكر الدم';

  @override
  String get healthDataSettingsTypeBloodGlucoseSubtitle => 'قراءة سكر الدم';

  @override
  String get assistantEditLocalToolRemindersQueryTitle =>
      'الاستعلام عن التذكيرات';

  @override
  String get assistantEditLocalToolRemindersQuerySubtitle =>
      'قراءة التذكيرات على هذا الجهاز، يتطلب وصولًا كاملًا إلى التذكيرات.';

  @override
  String get assistantEditLocalToolRemindersCreateTitle => 'إنشاء تذكير';

  @override
  String get assistantEditLocalToolRemindersCreateSubtitle =>
      'إنشاء تذكير على هذا الجهاز بعد تأكيدك، يتطلب وصولًا كاملًا إلى التذكيرات.';

  @override
  String get assistantEditLocalToolRemindersCompleteTitle => 'إكمال تذكير';

  @override
  String get assistantEditLocalToolRemindersCompleteSubtitle =>
      'تحديد تذكير كمكتمل بعد تأكيدك، يتطلب وصولًا كاملًا إلى التذكيرات.';

  @override
  String get assistantEditMemorySwitchDescription =>
      'السماح للمساعد بإنشاء الذكريات واستخدامها عبر المحادثات.';

  @override
  String get assistantEditRecentChatsSwitchTitle =>
      'الإشارة إلى المحادثات الأخيرة';

  @override
  String get assistantEditRecentChatsSwitchDescription =>
      'تضمين عناوين المحادثات الأخيرة للمساعدة في فهم السياق.';

  @override
  String get assistantEditAddMemoryButton => 'إضافة ذاكرة';

  @override
  String get assistantEditMemoryEmpty => 'لا توجد ذكريات بعد';

  @override
  String get assistantEditMemoryDialogTitle => 'الذاكرة';

  @override
  String get assistantEditMemoryDialogHint => 'أدخل محتوى الذاكرة';

  @override
  String get assistantEditAddQuickPhraseButton => 'إضافة عبارة سريعة';

  @override
  String get multiKeyPageDeleteSnackbarDeletedOne => 'تم حذف مفتاح واحد';

  @override
  String get multiKeyPageUndo => 'تراجع';

  @override
  String get multiKeyPageUndoRestored => 'تمت الاستعادة';

  @override
  String get multiKeyPageDeleteErrorsTooltip => 'حذف المفاتيح المعطوبة';

  @override
  String get multiKeyPageDeleteErrorsConfirmTitle =>
      'حذف كل المفاتيح المعطوبة؟';

  @override
  String get multiKeyPageDeleteErrorsConfirmContent =>
      'سيؤدي هذا إلى إزالة كل المفاتيح المعلَّمة كخطأ.';

  @override
  String multiKeyPageDeletedErrorsSnackbar(int n) {
    return 'تم حذف $n مفتاح معطوب';
  }

  @override
  String get providerDetailPageProviderTypeTitle => 'نوع المزوّد';

  @override
  String get displaySettingsPageChatItemDisplayTitle => 'عرض عناصر المحادثة';

  @override
  String get displaySettingsPageRenderingSettingsTitle => 'إعدادات العرض';

  @override
  String get displaySettingsPageBehaviorStartupTitle => 'السلوك وبدء التشغيل';

  @override
  String get displaySettingsPageHapticsSettingsTitle => 'الاهتزاز';

  @override
  String get assistantSettingsNoPromptPlaceholder => 'لا يوجد موجّه بعد';

  @override
  String get providersPageMultiSelectTooltip => 'تحديد متعدد';

  @override
  String get providersPageDeleteSelectedConfirmContent =>
      'حذف المزوّدين المحددين؟ لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get providersPageDeleteSelectedSnackbar => 'تم حذف المزوّدين المحددين';

  @override
  String providersPageExportSelectedTitle(int count) {
    return 'تصدير $count مزوّد';
  }

  @override
  String get providersPageExportCopyButton => 'نسخ';

  @override
  String get providersPageExportShareButton => 'مشاركة';

  @override
  String get providersPageExportCopiedSnackbar => 'تم نسخ رمز التصدير';

  @override
  String get providersPageDeleteAction => 'حذف';

  @override
  String get providersPageExportAction => 'تصدير';

  @override
  String get assistantEditPresetTitle => 'محادثة معدّة مسبقًا';

  @override
  String get assistantEditPresetAddUser => 'إضافة رسالة مستخدم معدّة';

  @override
  String get assistantEditPresetAddAssistant => 'إضافة رسالة مساعد معدّة';

  @override
  String get assistantEditPresetInputHintUser => 'أدخل رسالة المستخدم…';

  @override
  String get assistantEditPresetInputHintAssistant => 'أدخل رسالة المساعد…';

  @override
  String get assistantEditPresetEmpty => 'لا توجد رسائل معدّة مسبقًا بعد';

  @override
  String get assistantEditPresetEditDialogTitle => 'تعديل الرسالة المعدّة';

  @override
  String get assistantEditPresetRoleUser => 'المستخدم';

  @override
  String get assistantEditPresetRoleAssistant => 'المساعد';

  @override
  String get desktopTtsPleaseAddProvider =>
      'يُرجى إضافة مزوّد لتحويل النص إلى كلام أولًا';

  @override
  String get settingsPageNetworkProxy => 'وكيل الشبكة';

  @override
  String get networkProxyEnableLabel => 'تفعيل الوكيل';

  @override
  String get networkProxySettingsHeader => 'إعدادات الوكيل';

  @override
  String get networkProxyType => 'نوع الوكيل';

  @override
  String get networkProxyTypeHttp => 'HTTP';

  @override
  String get networkProxyTypeHttps => 'HTTPS';

  @override
  String get networkProxyTypeSocks5 => 'SOCKS5';

  @override
  String get networkProxyServerHost => 'الخادم';

  @override
  String get networkProxyPort => 'المنفذ';

  @override
  String get networkProxyUsername => 'اسم المستخدم';

  @override
  String get networkProxyPassword => 'كلمة المرور';

  @override
  String get networkProxyBypassLabel => 'تجاوز الوكيل';

  @override
  String get networkProxyBypassHint =>
      'مضيفات/CIDR مفصولة بفواصل، مثال: localhost,127.0.0.1,192.168.0.0/16,*.local';

  @override
  String get networkProxyOptionalHint => 'اختياري';

  @override
  String get networkProxyTestHeader => 'اختبار الاتصال';

  @override
  String get networkProxyTestUrlHint => 'رابط الاختبار';

  @override
  String get networkProxyTestButton => 'اختبار';

  @override
  String get networkProxyTesting => 'جارٍ الاختبار…';

  @override
  String get networkProxyTestSuccess => 'نجح الاتصال';

  @override
  String networkProxyTestFailed(String error) {
    return 'فشل الاختبار: $error';
  }

  @override
  String get networkProxyNoUrl => 'يُرجى إدخال رابط';

  @override
  String get networkProxyPriorityNote =>
      'عند تفعيل الوكيل العام ووكيل المزوّد معًا، تكون الأولوية لوكيل المزوّد.';

  @override
  String get settingsPageAutoRetry => 'إعادة المحاولة التلقائية';

  @override
  String get autoRetryEnableLabel => 'تفعيل إعادة المحاولة التلقائية';

  @override
  String get autoRetryMaxRetries => 'الحد الأقصى للمحاولات';

  @override
  String get autoRetryInitialDelay => 'التأخير الأولي (ملي ثانية)';

  @override
  String get autoRetryMultiplier => 'معامل التباطؤ';

  @override
  String get autoRetryMaxDelay => 'الحد الأقصى للتأخير (ملي ثانية)';

  @override
  String get autoRetryJitter => 'التذبذب العشوائي';

  @override
  String get autoRetryJitterSubtitle =>
      'تغيير كل مدة انتظار عشوائيًا بنسبة ±20%';

  @override
  String get autoRetryOnNetworkError => 'إعادة المحاولة عند أخطاء الشبكة';

  @override
  String get autoRetryStatusCodes => 'رموز الحالة لإعادة المحاولة';

  @override
  String get autoRetryKeywords => 'كلمات إعادة المحاولة';

  @override
  String get autoRetryStopKeywords => 'كلمات الإيقاف';

  @override
  String get autoRetryAddHint => 'إضافة';

  @override
  String get autoRetryRestoreDefaults => 'استعادة الافتراضي';

  @override
  String get autoRetryFooter =>
      'تعمل إعادة المحاولة التلقائية فقط إذا لم يُنتج رد النموذج الحالي أي مخرجات بعد.';

  @override
  String autoRetryCountdown(int seconds, int attempt, int maxRetries) {
    return '$seconds ث حتى إعادة المحاولة ($attempt/$maxRetries)';
  }

  @override
  String get desktopShowProviderInModelCapsule =>
      'إظهار المزوّد في كبسولة النموذج';

  @override
  String get messageWebViewOpenInBrowser => 'فتح في المتصفح';

  @override
  String get messageWebViewConsoleLogs => 'سجلات وحدة التحكم';

  @override
  String get messageWebViewNoConsoleMessages => 'لا توجد رسائل في وحدة التحكم';

  @override
  String get messageWebViewRefreshTooltip => 'تحديث';

  @override
  String get messageWebViewForwardTooltip => 'تقدّم';

  @override
  String get chatInputBarOcrTooltip => 'التعرف على النص في الصور (OCR)';

  @override
  String get providerDetailPageMultiSelectButton => 'تحديد متعدد';

  @override
  String get providerDetailPageBatchDetectButton => 'فحص';

  @override
  String get providerDetailPageBatchDetecting => 'جارٍ الفحص...';

  @override
  String get providerDetailPageBatchDetectStart => 'بدء الفحص';

  @override
  String get providerDetailPageDetectSuccess => 'نجح الفحص';

  @override
  String get providerDetailPageDetectFailed => 'فشل الفحص';

  @override
  String get providerDetailPageDeleteSelectedModelsButton => 'حذف';

  @override
  String get providerDetailPageDeleteSelectedModelsTooltip =>
      'حذف النماذج المحددة';

  @override
  String providerDetailPageDeleteSelectedModelsConfirm(int count) {
    return 'حذف $count من النماذج المحددة؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get providerDetailPageDeleteFailedDetectedModelsButton =>
      'حذف غير المتاحة';

  @override
  String get providerDetailPageDeleteFailedDetectedModelsTooltip =>
      'حذف النماذج التي فشل فحصها';

  @override
  String providerDetailPageDeleteFailedDetectedModelsConfirm(int count) {
    return 'حذف $count من النماذج التي فشل فحصها؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String providerDetailPageSelectedModelsDeletedSnackbar(int count) {
    return 'تم حذف $count نموذج';
  }

  @override
  String get providerDetailPageDeleteAllModelsTooltip => 'حذف كل النماذج';

  @override
  String get providerDetailPageDeleteAllModelsWarning =>
      'لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get requestLogSettingTitle => 'تسجيل الطلبات';

  @override
  String get requestLogSettingSubtitle =>
      'عند التفعيل، تُكتب تفاصيل الطلبات/الردود في logs/logs.txt (يُدوَّر يوميًا).';

  @override
  String get flutterLogSettingTitle => 'سجلات Flutter';

  @override
  String get flutterLogSettingSubtitle =>
      'عند التفعيل، تُكتب أخطاء Flutter ومخرجات print في logs/flutter_logs.txt (يُدوَّر يوميًا).';

  @override
  String get contextLogSettingTitle => 'تسجيل السياق';

  @override
  String get contextLogSettingSubtitle =>
      'عند التفعيل، تُكتب الرسائل المرسلة إلى النموذج كما هي في logs/context_logs.txt (يُدوَّر يوميًا).';

  @override
  String get contextLogViewerTitle => 'السياق';

  @override
  String contextLogSnapshotMessages(int count) {
    return '$count رسالة';
  }

  @override
  String contextLogSnapshotTokens(int count) {
    return '$count رمز';
  }

  @override
  String get contextLogSourceSystemPrompt => 'موجّه النظام';

  @override
  String get contextLogSourceMemoryRules => 'قواعد الذاكرة';

  @override
  String get contextLogSourceSearchPrompt => 'موجّه البحث';

  @override
  String get contextLogSourceInstructionInjection => 'التعليمات';

  @override
  String get contextLogSourceWorldBook => 'كتاب العالم';

  @override
  String get contextLogSourceMemorySnapshot => 'لقطة الذاكرة';

  @override
  String get contextLogSourceChatHistory => 'سجل المحادثة';

  @override
  String get contextLogSourceToolCall => 'استدعاء أداة';

  @override
  String get contextLogSourceToolResult => 'نتيجة أداة';

  @override
  String get contextLogTokensEstimateHint =>
      'أعداد الرموز تقديرية فقط؛ اعتمد على الاستخدام الفعلي للنموذج كمرجع.';

  @override
  String contextLogSnapshotsCount(int count) {
    return '$count لقطة';
  }

  @override
  String get contextLogSnapshotFallbackTitle => 'لقطة';

  @override
  String get contextLogKindFull => 'لقطة كاملة';

  @override
  String get contextLogKindUpdate => 'تحديث تدريجي';

  @override
  String get contextLogSectionComposition => 'التركيب';

  @override
  String get contextLogLoadOlder => 'تحميل السجلات الأقدم';

  @override
  String get contextLogLoading => 'جارٍ التحميل...';

  @override
  String get contextLogAllLoaded => 'تم تحميل كل السجلات';

  @override
  String get logViewerTitle => 'سجلات الطلبات';

  @override
  String get logViewerEmpty => 'لا توجد سجلات بعد';

  @override
  String get logViewerCurrentLog => 'السجل الحالي';

  @override
  String get logViewerExport => 'تصدير';

  @override
  String get logViewerOpenFolder => 'فتح مجلد السجلات';

  @override
  String logViewerRequestsCount(int count) {
    return '$count طلب محمّل';
  }

  @override
  String get logViewerFieldId => 'المعرّف';

  @override
  String get logViewerFieldMethod => 'الطريقة';

  @override
  String get logViewerFieldStatus => 'الحالة';

  @override
  String get logViewerFieldStarted => 'البداية';

  @override
  String get logViewerFieldEnded => 'النهاية';

  @override
  String get logViewerFieldDuration => 'المدة';

  @override
  String get logViewerSectionSummary => 'الملخص';

  @override
  String get logViewerSectionParameters => 'المعاملات';

  @override
  String get logViewerSectionRequestHeaders => 'ترويسات الطلب';

  @override
  String get logViewerSectionRequestBody => 'محتوى الطلب';

  @override
  String get logViewerSectionResponseHeaders => 'ترويسات الرد';

  @override
  String get logViewerSectionResponseBody => 'محتوى الرد';

  @override
  String get logViewerSectionWarnings => 'التحذيرات';

  @override
  String get logViewerErrorTitle => 'خطأ';

  @override
  String logViewerMoreCount(int count) {
    return '+$count أخرى';
  }

  @override
  String get logViewerSectionAttachments => 'المرفقات';

  @override
  String get logViewerPayloadOmitted => 'محذوف';

  @override
  String get logViewerShowMore => 'عرض المزيد';

  @override
  String get logSettingsTitle => 'إعدادات السجلات';

  @override
  String get logSettingsSaveOutput => 'حفظ مخرجات الرد';

  @override
  String get logSettingsSaveOutputSubtitle =>
      'تسجيل كل جزء متدفق (قد يبطئ التوليد). تُسجَّل محتويات أخطاء HTTP دائمًا.';

  @override
  String get logSettingsElidePayloads => 'حذف المحتويات الكبيرة';

  @override
  String get logSettingsElidePayloadsSubtitle =>
      'استبدال الصور والملفات المضمّنة بصيغة base64 بعنصر نائب. يُبقي السجلات صغيرة والعارض سريعًا.';

  @override
  String get logSettingsAutoDelete => 'الحذف التلقائي';

  @override
  String get logSettingsAutoDeleteSubtitle =>
      'حذف السجلات الأقدم من عدد الأيام المحدد';

  @override
  String get logSettingsAutoDeleteDisabled => 'معطّل';

  @override
  String logSettingsAutoDeleteDays(int count) {
    return '$count يوم';
  }

  @override
  String get logSettingsMaxSize => 'الحد الأقصى لحجم السجلات';

  @override
  String get logSettingsMaxSizeSubtitle => 'تُحذف أقدم السجلات عند تجاوز الحد';

  @override
  String get logSettingsMaxSizeUnlimited => 'غير محدود';

  @override
  String get assistantEditManageSummariesTitle => 'إدارة الملخصات';

  @override
  String get assistantEditSummaryEmpty => 'لا توجد ملخصات بعد';

  @override
  String get assistantEditSummaryDialogTitle => 'تعديل الملخص';

  @override
  String get assistantEditSummaryDialogHint => 'أدخل محتوى الملخص';

  @override
  String get assistantEditDeleteSummaryTitle => 'مسح الملخص';

  @override
  String get assistantEditDeleteSummaryContent =>
      'هل أنت متأكد من مسح هذا الملخص؟';

  @override
  String get homePageProcessingFiles => 'جارٍ معالجة الملفات...';

  @override
  String get settingsPageWorldBook => 'كتاب العالم';

  @override
  String get settingsPageMemory => 'الذاكرة';

  @override
  String get memorySettingsPageTitle => 'الذاكرة';

  @override
  String get memorySettingsGlobalSubtitle => 'وضع الذاكرة والنموذج والموجّهات';

  @override
  String get memorySettingsModeSection => 'وضع الذاكرة';

  @override
  String get memorySettingsModelSection => 'نموذج الذاكرة';

  @override
  String get memorySettingsModelTitle => 'نموذج المعالجة';

  @override
  String get memorySettingsModelUnset => 'غير مُختار';

  @override
  String get memorySettingsModelTip =>
      'بعد تفعيل «تنظيم الذاكرة تلقائيًا»، يُستدعى هذا النموذج كثيرًا في الخلفية. يُفضّل نموذج رخيص وسريع.';

  @override
  String get memorySettingsAboutTitle => 'حول الذاكرة';

  @override
  String get memorySettingsAboutSubtitle => 'كيف تعمل الذاكرة ومتى تعمل';

  @override
  String get memoryAboutQuickstartTitle => 'البدء';

  @override
  String get memoryAboutQuickstartBody =>
      '1. من الإعدادات ← الذاكرة، اختر نموذج معالجة.\n2. في تبويب «الذاكرة» للمساعد، فعّل الذاكرة طويلة المدى و«التنظيم التلقائي».\n3. تحدّث لبضعة أدوار أو اضغط «تنظيم»، ثم افتح «كل الذكريات» لترى ما تم حفظه.';

  @override
  String get memoryAboutTypesTitle => 'أنواع الذاكرة';

  @override
  String get memoryAboutTypesBody =>
      'الهوية: حقائق ثابتة عن المستخدم، مثل طريقة مخاطبته ودوره ولغته وتفضيلاته طويلة المدى. اكتب جملًا كاملة بصيغة الغائب.\n\nأسلوب العمل: كيف يفضّل إنجاز العمل — الأدوات والتنسيقات وعادات المراجعة.\n\nالنبرة: كيف يريد أن يبدو المساعد — النبرة والطول وأسلوب اللغة.\n\nالتعليمات: قواعد دائمة يجب أن يتبعها المساعد، وليست مهام لمرة واحدة من هذه المحادثة.';

  @override
  String get memoryAboutScopeTitle => 'عام أم خاص بالمساعد';

  @override
  String get memoryAboutScopeBody =>
      'الذكريات العامة تُحقن لكل المساعدين. ذكريات نطاق المساعد مرئية لذلك المساعد فقط. استخدم النطاق العام للحقائق التي يجب أن تتبع المستخدم في كل مكان؛ واستخدم نطاق المساعد للقواعد أو السياق الخاص بشخصية واحدة.';

  @override
  String get memoryAboutInjectionTitle => 'كيف تُحقن الذكريات';

  @override
  String get memoryAboutInjectionBody =>
      'في بداية المحادثة، تُوضع أحدث عناصر كل نوع في سياق النموذج. إذا تجاوز نوع ما حد الحقن، تُعلَّم الكتلة بـ mode=\"summary\" مع العدد الإجمالي والمعروض؛ ويمكن جلب الباقي عبر memory_search_profile. ارفع الحد من الإعدادات ← الذاكرة لاكتمال أكبر بتكلفة رموز أعلى. وفي إعدادات ذاكرة كل مساعد، اختر الأنواع التي تُحقن كاملة دائمًا.';

  @override
  String get memoryAboutPipelineTitle => 'المعالجة في الخلفية';

  @override
  String get memoryAboutPipelineBody =>
      'يعمل التنظيم التلقائي بعد المحادثات: يقرر إن كان هناك ما يستحق التذكر، ويستخرج المرشحات، ويزيل التكرار ويدمج، ثم يختصر عناصر الهوية في ملف المستخدم عند الحاجة. يمكنك أيضًا الضغط على «تنظيم» في تبويب ذاكرة المساعد. لهذا يُستدعى نموذج المعالجة كثيرًا.';

  @override
  String get memoryAboutCacheTitle => 'الحفاظ على كفاءة التخزين المؤقت';

  @override
  String get memoryAboutCacheBody =>
      'تُبقى بادئة الذاكرة المحقونة ثابتة حتى تستفيد المحادثات غير المتغيرة من التخزين المؤقت للموجّه، مما يقلل التكلفة وزمن الاستجابة. تجنّب التعديلات الجماعية أو إعادة الترتيب بلا داعٍ. التعديلات الفردية اليومية عادةً تأثيرها محدود.';

  @override
  String get memoryAboutFaqTitle => 'الأسئلة الشائعة';

  @override
  String get memoryAboutFaqWhyNotRememberedTitle => 'لماذا لم يتم تذكر هذا؟';

  @override
  String get memoryAboutFaqWhyNotRememberedBody =>
      'يُتخطى التنظيم عندما لا توجد رسائل جديدة كافية أو لا توجد رسائل جديدة أصلًا، أو عندما لا يكون هناك نموذج معالجة ذاكرة مُختار. المحادثات المؤقتة لا تُحفظ في الذاكرة. ويمكنك أيضًا إيقاف الذاكرة أو التنظيم التلقائي لكل مساعد.';

  @override
  String get memorySettingsThinkingTitle => 'تفعيل التفكير';

  @override
  String get memorySettingsThinkingSubtitle =>
      'السماح لنموذج الذاكرة باستخدام الاستدلال عند دعمه';

  @override
  String get memorySettingsInjectionSection => 'حقن الذاكرة';

  @override
  String get memorySettingsInjectionMaxItemsTitle =>
      'عدد العناصر المحقونة لكل نوع';

  @override
  String get memorySettingsInjectionMaxItemsSubtitle =>
      'ينطبق هذا الحد على الأنواع غير المختارة للحقن الكامل في إعدادات ذاكرة المساعد. عندما يتجاوز نوع هذا الحد، تُحقن أحدث العناصر فقط. ويمكن جلب الباقي عبر memory_search_profile. الرقم الأكبر أكثر اكتمالًا لكنه يستهلك رموزًا أكثر. إذا خصّصت موجّه القواعد، فحدّثه أو استعد الافتراضي.';

  @override
  String get assistantEditMemoryFullInjectionTypesTitle => 'أنواع الحقن الكامل';

  @override
  String get assistantEditMemoryFullInjectionTypesNone => 'بلا';

  @override
  String assistantEditMemoryFullInjectionTypesSelected(int count) {
    return 'تم تحديد $count';
  }

  @override
  String get assistantEditMemoryFullInjectionTypesSubtitle =>
      'ينطبق على هذا المساعد فقط. اختر الأنواع لحقن كل ذكرياتها النشطة العامة والخاصة بالمساعد، متجاهلًا حد العناصر. يستهلك سياقًا ورموزًا أكثر.';

  @override
  String memorySettingsInjectionMaxItemsOption(int n) {
    return '$n';
  }

  @override
  String get memorySettingsInjectionMaxItemsCustomButton => 'مخصص';

  @override
  String get memorySettingsInjectionMaxItemsCustomTitle => 'عدد حقن مخصص';

  @override
  String get memorySettingsInjectionMaxItemsCustomDescription =>
      'أدخل رقمًا بين 1 و100.';

  @override
  String get memorySettingsInjectionMaxItemsCustomLabel => 'العدد';

  @override
  String get memorySettingsInjectionMaxItemsCustomHint => '1–100';

  @override
  String get memorySettingsInjectionMaxItemsCustomInvalid =>
      'أدخل رقمًا بين 1 و100';

  @override
  String get memorySettingsPromptLangSection => 'لغة الموجّه';

  @override
  String get memorySettingsPromptLangAuto => 'تلقائي';

  @override
  String get memorySettingsPromptLangAutoSubtitle =>
      'اتباع لغة الواجهة (الصينية ← zh، وغير ذلك en)';

  @override
  String get memorySettingsPromptLangZh => 'الصينية';

  @override
  String get memorySettingsPromptLangZhSubtitle =>
      'استخدام موجّهات الذاكرة وأوصاف الأدوات بالصينية دائمًا';

  @override
  String get memorySettingsPromptLangEn => 'الإنجليزية';

  @override
  String get memorySettingsPromptLangEnSubtitle =>
      'استخدام موجّهات الذاكرة وأوصاف الأدوات بالإنجليزية دائمًا';

  @override
  String get memorySettingsPromptsSection => 'قوالب الموجّهات';

  @override
  String get memorySettingsLegacyPromptTitle => 'قواعد الذاكرة القديمة';

  @override
  String get memoryPromptEditRulesTitle => 'قواعد الذاكرة';

  @override
  String get memoryPromptEditRulesSubtitle =>
      'تُحقن في موجّه النظام للمحادثة الرئيسية';

  @override
  String get memoryPromptEditGateTitle => 'البوّاب';

  @override
  String get memoryPromptEditGateSubtitle => 'يقرر إن كان الدور يستحق التذكر';

  @override
  String get memoryPromptEditExtractTitle => 'الاستخراج';

  @override
  String get memoryPromptEditExtractSubtitle =>
      'يستخرج عناصر الذاكرة المرشحة من المحادثة';

  @override
  String get memoryPromptEditSmartAddTitle => 'الإضافة الذكية';

  @override
  String get memoryPromptEditSmartAddSubtitle =>
      'حَكَم إزالة التكرار: NEW / MERGE / CONFLICT / SKIP';

  @override
  String get memoryPromptEditDistillTitle => 'مُختصِر الملف الشخصي';

  @override
  String get memoryPromptEditDistillSubtitle =>
      'يختصر ذكريات الهوية في حقول الملف الشخصي';

  @override
  String get memoryPromptEditMigrateTitle => 'ترحيل القديم';

  @override
  String get memoryPromptEditMigrateSubtitle =>
      'يُستخدم عندما يعيد الترحيل صياغة الذكريات';

  @override
  String get memoryPromptEditReset => 'إعادة إلى الافتراضي';

  @override
  String get memoryPromptEditSave => 'حفظ';

  @override
  String get memoryPromptEditSectionPerItem => 'موجّه لكل عنصر';

  @override
  String get memoryPromptEditSectionBatch => 'موجّه للدفعات';

  @override
  String get memorySettingsEntriesSection => 'كل الذكريات';

  @override
  String get memorySettingsLegacySection => 'الذاكرة القديمة';

  @override
  String get memorySettingsEntriesTitle => 'قائمة الذكريات';

  @override
  String get memorySettingsEntriesSubtitle =>
      'تصفح الذكريات وتعديلها وأرشفتها وحذفها';

  @override
  String get memorySettingsProfileTitle => 'ملف المستخدم';

  @override
  String get memorySettingsProfileSubtitle => 'حقول هوية منظّمة للنموذج';

  @override
  String get memorySettingsLegacyTitle => 'الذكريات القديمة';

  @override
  String get memorySettingsLegacySubtitle => 'ذكريات قديمة من إصدارات سابقة';

  @override
  String get memoryEntryTypeIdentity => 'الهوية';

  @override
  String get memoryEntryTypeWorkflow => 'أسلوب العمل';

  @override
  String get memoryEntryTypeVoice => 'النبرة';

  @override
  String get memoryEntryTypeInstruction => 'التعليمات';

  @override
  String get memoryEntryScopeGlobal => 'عام';

  @override
  String get memoryEntryScopeAssistant => 'هذا المساعد';

  @override
  String memoryEntryScopeAssistantNamed(String name) {
    return '$name';
  }

  @override
  String get memoryEntrySourceManual => 'يدوي';

  @override
  String get memoryEntrySourceTool => 'أداة';

  @override
  String get memoryEntrySourceExtracted => 'مُستخرج';

  @override
  String get memoryEntrySourceDistilled => 'مُختصر';

  @override
  String get memoryEntryStatusActive => 'نشط';

  @override
  String get memoryEntryStatusArchived => 'مؤرشف';

  @override
  String memoryEntryUpdatedAt(String date) {
    return 'حُدّث $date';
  }

  @override
  String get memoryEntryActionEdit => 'تعديل';

  @override
  String get memoryEntryActionDelete => 'حذف';

  @override
  String get memoryEntryActionArchive => 'أرشفة';

  @override
  String get memoryEntryActionRestore => 'استعادة';

  @override
  String get memoryEntryActionSwitchScope => 'تغيير النطاق';

  @override
  String get memoryEntryActionBatchDelete => 'حذف المحدد';

  @override
  String get memoryEntryActionAdd => 'إضافة ذاكرة';

  @override
  String get memoryEntryDeleteConfirmTitle => 'حذف الذاكرة؟';

  @override
  String get memoryEntryDeleteConfirmContent =>
      'سيؤدي هذا إلى حذف الذاكرة نهائيًا. لا يمكن التراجع عن هذا الإجراء.';

  @override
  String memoryEntryBatchDeleteConfirmTitle(int count) {
    return 'حذف $count ذاكرة؟';
  }

  @override
  String get memoryEntryBatchDeleteConfirmContent =>
      'سيتم حذف الذكريات المحددة نهائيًا.';

  @override
  String get memoryEntrySwitchScopeConfirmTitle => 'تغيير نطاق الذاكرة؟';

  @override
  String get memoryEntrySwitchScopeToGlobal =>
      'جعل هذه الذاكرة عامة (مشتركة بين المساعدين)؟';

  @override
  String get memoryEntrySwitchScopeToAssistant =>
      'حصر هذه الذاكرة في المساعد الحالي؟';

  @override
  String get memoryEntryArchivedSection => 'المؤرشفة';

  @override
  String get memoryEntryEmpty => 'لا توجد ذكريات بعد';

  @override
  String get memoryEntryEmptyDisabled =>
      'الذاكرة طويلة المدى معطّلة لهذا المساعد';

  @override
  String get memoryEntryEditTitle => 'تعديل الذاكرة';

  @override
  String get memoryEntryCreateTitle => 'ذاكرة جديدة';

  @override
  String get memoryEntryContentHint => 'أدخل محتوى الذاكرة';

  @override
  String get memoryEntryTypeLabel => 'النوع';

  @override
  String get memoryEntryScopeLabel => 'النطاق';

  @override
  String get memoryFilterScopeAll => 'كل النطاقات';

  @override
  String get memoryFilterScopeGlobal => 'العام فقط';

  @override
  String get memoryFilterScopeAssistant => 'المساعد';

  @override
  String get memoryFilterTypeAll => 'كل الأنواع';

  @override
  String get memoryFilterStatusAll => 'كل الحالات';

  @override
  String get memoryFilterStatusActive => 'نشط';

  @override
  String get memoryFilterStatusArchived => 'مؤرشف';

  @override
  String get memorySearchHint => 'البحث في الذكريات';

  @override
  String get memorySearchEmpty => 'لا توجد ذكريات مطابقة';

  @override
  String memoryOrphanBanner(int count) {
    return '$count ذاكرة يتيمة لمساعدين (تم حذف المساعد)';
  }

  @override
  String get memoryOrphanCleanupButton => 'تنظيف';

  @override
  String get memoryOrphanConfirmTitle => 'تنظيف الذكريات اليتيمة؟';

  @override
  String memoryOrphanConfirmContent(int count) {
    return 'حذف $count ذاكرة نهائيًا لم يعد مساعدها موجودًا.';
  }

  @override
  String get memoryOrganizeButton => 'تنظيم';

  @override
  String get memoryOrganizeNeedsConversation =>
      'افتح محادثة مع هذا المساعد لتنظيم الذكريات';

  @override
  String get memoryOrganizeNeedsModel =>
      'اختر نموذج ذاكرة من الإعدادات ← الذاكرة أولًا';

  @override
  String get memoryOrganizeStatusNever => 'لم يُنظَّم بعد';

  @override
  String memoryOrganizeStatusLast(String when) {
    return 'آخر تنظيم: $when';
  }

  @override
  String memoryOrganizeStatusExtracted(int count) {
    return 'تم استخراج $count';
  }

  @override
  String get memoryOrganizeStatusSkipped => 'لا يوجد ما يُتذكر';

  @override
  String memoryOrganizeStatusFailed(String reason) {
    return 'فشل: $reason';
  }

  @override
  String memoryOrganizeStatusSkippedReason(String reason) {
    return 'تم التخطي: $reason';
  }

  @override
  String get memoryOutcomeTemporaryConversation =>
      'المحادثات المؤقتة لا تُحفظ في الذاكرة';

  @override
  String get memoryOutcomeMemoryDisabled => 'الذاكرة معطّلة لهذا المساعد';

  @override
  String get memoryOutcomeAutoOrganizeOff => 'التنظيم التلقائي معطّل';

  @override
  String get memoryOutcomeStreaming => 'تم التخطي لأن الرد ما زال يتدفق';

  @override
  String get memoryOutcomeBelowThreshold => 'لا توجد رسائل جديدة كافية للتنظيم';

  @override
  String get memoryOutcomeEmptyWindow => 'لا توجد رسائل جديدة للتنظيم';

  @override
  String get memoryOutcomeMemoryModelUnset => 'لم يُختر نموذج لمعالجة الذاكرة';

  @override
  String get memoryOutcomeMemoryModelMissing =>
      'نموذج الذاكرة المختار لم يعد متاحًا';

  @override
  String get memoryOutcomeAssistantMissing => 'المساعد غير موجود';

  @override
  String get memoryOutcomeConversationMissing => 'المحادثة غير موجودة';

  @override
  String get memoryOutcomeQueueOverflow =>
      'قائمة انتظار التنظيم ممتلئة، لذا تم إسقاط هذا التشغيل';

  @override
  String get memoryOutcomeGateRequestFailed =>
      'تعذّر الوصول إلى نموذج الذاكرة لفحص التذكر/التخطي';

  @override
  String get memoryOutcomeGateParseFailed =>
      'أرجع فحص التذكر/التخطي ردًا غير مقروء';

  @override
  String get memoryOutcomeExtractRequestFailed =>
      'تعذّر الوصول إلى نموذج الذاكرة لاستخراج الذكريات';

  @override
  String get memoryOutcomeExtractParseFailed =>
      'تعذّر تحليل رد استخراج الذاكرة';

  @override
  String get memoryOutcomeDistillFailed => 'تعذّر اختصار ملف المستخدم';

  @override
  String get memoryOutcomeMemoryExecutionError => 'فشل تشغيل أداة الذاكرة';

  @override
  String get memoryOutcomeUnsupportedTool => 'أداة ذاكرة غير مدعومة';

  @override
  String get memoryOutcomeInvalidMemoryType => 'نوع ذاكرة غير صالح';

  @override
  String get memoryOutcomeInvalidMemoryContent => 'محتوى ذاكرة غير صالح';

  @override
  String get memoryOutcomeInvalidQuery => 'استعلام بحث غير صالح';

  @override
  String get memoryOutcomeInvalidMemoryId => 'معرّف ذاكرة غير صالح';

  @override
  String get memoryOutcomeMemoryNotFound => 'الذاكرة غير موجودة';

  @override
  String get memoryOutcomeInvalidProfileFields => 'حقول ملف غير صالحة';

  @override
  String get memoryOutcomeChatSearchUnavailable =>
      'البحث في المحادثات غير متاح';

  @override
  String get memoryOrganizeJustNow => 'الآن';

  @override
  String memoryOrganizeMinutesAgo(int n) {
    return 'منذ $n دقيقة';
  }

  @override
  String memoryOrganizeHoursAgo(int n) {
    return 'منذ $n ساعة';
  }

  @override
  String memoryOrganizeDaysAgo(int n) {
    return 'منذ $n يوم';
  }

  @override
  String get memoryModelMissingNotice =>
      'اختر نموذجًا لمعالجة الذاكرة من الإعدادات ← الذاكرة أولًا.';

  @override
  String get memoryModelMissingGoSelect => 'اختيار النموذج';

  @override
  String get memoryEntriesPageTitle => 'كل الذكريات';

  @override
  String get userProfilePageTitle => 'ملف المستخدم';

  @override
  String get userProfilePreferredName => 'الاسم المفضّل';

  @override
  String get userProfilePreferredNameHint =>
      'كيف يخاطبك النموذج — لا علاقة له باسم العرض في الشريط الجانبي';

  @override
  String get userProfileGender => 'الجنس';

  @override
  String get userProfilePronouns => 'الضمائر';

  @override
  String get userProfilePreferredLanguage => 'اللغة المفضّلة';

  @override
  String get userProfileTimezone => 'المنطقة الزمنية';

  @override
  String get userProfileOccupation => 'المهنة';

  @override
  String get userProfileLocation => 'الموقع';

  @override
  String get userProfileCustomSection => 'حقول مخصصة';

  @override
  String get userProfileAddCustom => 'إضافة حقل مخصص';

  @override
  String get userProfileCustomKeyHint => 'المفتاح (custom.name)';

  @override
  String get userProfileCustomValueHint => 'القيمة';

  @override
  String get userProfileInvalidKey =>
      'يجب أن يبدأ المفتاح بـ custom. متبوعًا بـ 1–32 حرفًا أو رقمًا أو _ أو -';

  @override
  String get userProfileClear => 'مسح';

  @override
  String get userProfileSave => 'حفظ';

  @override
  String get userProfileEmptyValue => 'غير مُعيّن';

  @override
  String get legacyMemoryPageTitle => 'الذكريات القديمة';

  @override
  String get legacyMemoryBanner =>
      'يمكنك تصدير الذكريات من إصدار أقدم أو ترحيلها إلى نظام الذاكرة الحالي. وإذا حُذف مساعد، يمكنك أيضًا تنظيف ذكرياته من هنا.';

  @override
  String get legacyMemoryEmpty => 'لا توجد ذكريات قديمة';

  @override
  String get legacyMemoryCopy => 'نسخ';

  @override
  String get legacyMemoryCopied => 'تم النسخ';

  @override
  String get legacyMemoryExport => 'تصدير';

  @override
  String get legacyMemoryExportTitle => 'تصدير ذكريات Kelivo القديمة';

  @override
  String legacyMemoryAssistantHeader(String name) {
    return 'المساعد: $name';
  }

  @override
  String legacyMemoryDeletedAssistantHeader(String id) {
    return 'مساعد محذوف ($id)';
  }

  @override
  String legacyMemoryGroupCleanupConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيتم حذف كل الذكريات القديمة في هذه المجموعة ($count) نهائيًا.',
      one: 'سيتم حذف ذكرى قديمة واحدة في هذه المجموعة نهائيًا.',
    );
    return '$_temp0';
  }

  @override
  String get legacyMemoryGroupCleanupFailed =>
      'تعذّر حذف هذه المجموعة من الذكريات القديمة.';

  @override
  String get legacyMemorySearchHint => 'البحث في الذكريات القديمة';

  @override
  String get legacyMemoryMigrate => 'ترحيل';

  @override
  String get legacyMemoryMigrationTitle => 'ترحيل الذكريات القديمة';

  @override
  String legacyMemoryMigrationSubtitle(int count) {
    return 'استخدم نموذجًا لتصنيف $count ذاكرة قديمة وتنظيفها. تبقى الأصول دون تغيير.';
  }

  @override
  String get legacyMemoryMigrationModel => 'نموذج الترحيل';

  @override
  String get legacyMemoryMigrationChooseModel => 'اختر نموذجًا';

  @override
  String get legacyMemoryMigrationTarget => 'الحفظ في';

  @override
  String get legacyMemoryMigrationTargetGlobal => 'عام';

  @override
  String get legacyMemoryMigrationTargetAssistant => 'المساعد الحالي';

  @override
  String get legacyMemoryMigrationTargetOriginalAssistants =>
      'المساعدون الأصليون';

  @override
  String get legacyMemoryMigrationTargetGlobalDescription =>
      'متاحة لكل المساعدين';

  @override
  String get legacyMemoryMigrationTargetAssistantDescription =>
      'متاحة لهذا المساعد فقط';

  @override
  String get legacyMemoryMigrationTargetOriginalDescription =>
      'إبقاء كل ذاكرة مع مساعدها الأصلي';

  @override
  String get legacyMemoryMigrationStart => 'بدء الترحيل';

  @override
  String get legacyMemoryMigrationAnalyzing => 'جارٍ التحليل بالنموذج';

  @override
  String get legacyMemoryMigrationWriting => 'جارٍ حفظ الذكريات';

  @override
  String legacyMemoryMigrationProgress(int current, int total) {
    return '$current من $total';
  }

  @override
  String get legacyMemoryMigrationComplete => 'اكتمل الترحيل';

  @override
  String legacyMemoryMigrationResult(int created, int skipped) {
    return 'تم ترحيل $created · $skipped موجودة مسبقًا';
  }

  @override
  String get legacyMemoryMigrationFailed =>
      'توقف الترحيل. يمكنك إعادة المحاولة؛ وسيتم تخطي الذكريات المحفوظة مسبقًا.';

  @override
  String get legacyMemoryMigrationRetry => 'إعادة المحاولة';

  @override
  String get legacyMemoryMigrationClose => 'تم';

  @override
  String get legacyMemoryMigrationContentMode => 'المحتوى';

  @override
  String get legacyMemoryMigrationContentPreserve => 'إبقاء الأصل';

  @override
  String get legacyMemoryMigrationContentOrganize => 'إعادة الصياغة بالنموذج';

  @override
  String get legacyMemoryMigrationContentPreserveDescription =>
      'يحدد النموذج النوع فقط. تُحفظ الصياغة الأصلية كما هي.';

  @override
  String get legacyMemoryMigrationContentOrganizeDescription =>
      'يصنّف النموذج كل ذاكرة ويعيد صياغتها باستخدام موجّه الترحيل القابل للتعديل.';

  @override
  String get legacyMemoryMigrationBatchSize => 'حجم الدفعة';

  @override
  String legacyMemoryMigrationPartial(int created, int skipped, int failed) {
    return 'تم ترحيل $created · تخطي $skipped · فشل $failed';
  }

  @override
  String get legacyMemoryMigrationContinue => 'متابعة الترحيل';

  @override
  String get legacyMemoryMigrationErrorNetwork =>
      'خطأ في الشبكة. تحقق من الاتصال وحاول مرة أخرى.';

  @override
  String get legacyMemoryMigrationErrorFormat => 'أرجع النموذج ردًا غير صالح.';

  @override
  String get legacyMemoryMigrationErrorAuth =>
      'فشلت المصادقة. تحقق من مفتاح API.';

  @override
  String legacyMemoryMigrationErrorOther(String message) {
    return 'فشل الترحيل: $message';
  }

  @override
  String get legacyMemoryModeTitle => 'استخدام الذاكرة القديمة';

  @override
  String get legacyMemoryModeSubtitle => 'إعداد عام لكل المساعدين';

  @override
  String legacyMemoryModeCacheWarning(String token) {
    return 'إذا كان القالب ما زال يحتوي على $token، فسيُزال عند الحقن ولن يُملأ بالوقت الحالي بعد الآن. إذا كان النموذج يحتاج الوقت الحالي، ففعّل «إلحاق الوقت الحالي» في إعدادات المساعد.';
  }

  @override
  String get memoryUiContentLabel => 'المحتوى';

  @override
  String get memoryUiValueLabel => 'القيمة';

  @override
  String get memoryUiCustomKeyLabel => 'المفتاح';

  @override
  String get memoryUiStatusLabel => 'الحالة';

  @override
  String get memoryUiAssistantLabel => 'المساعد';

  @override
  String get memoryUiAssistantAll => 'كل المساعدين';

  @override
  String get memoryUiSearchClear => 'مسح البحث';

  @override
  String get memoryUiAssistantLegacyTitle => 'الذكريات القديمة (للقراءة فقط)';

  @override
  String get memoryUiAssistantLegacySubtitle =>
      'ذكريات قديمة لهذا المساعد من إصدارات سابقة';

  @override
  String get assistantEditMemorySwitchTitle => 'استخدام الذاكرة طويلة المدى';

  @override
  String get assistantEditMemorySwitchSubtitle =>
      'حقن الذكريات المحفوظة في المحادثات والسماح لهذا المساعد بكتابة ذكريات جديدة';

  @override
  String get assistantEditUseUserProfileTitle => 'استخدام ملف المستخدم';

  @override
  String get assistantEditUseUserProfileSubtitle =>
      'السماح لهذا المساعد بقراءة ملف المستخدم المشترك وتحديثه في المحادثات وعند تنظيم الذكريات.';

  @override
  String get assistantEditAutoOrganizeTitle => 'تنظيم الذاكرة تلقائيًا';

  @override
  String get assistantEditAutoOrganizeSubtitle =>
      'تشغيل معالجة الذاكرة بعد المحادثات';

  @override
  String get assistantEditAllowPastRecallTitle =>
      'السماح باسترجاع المحادثات السابقة';

  @override
  String get assistantEditAllowPastRecallSubtitle =>
      'تفعيل البحث في المحادثات السابقة';

  @override
  String get assistantEditGenerateSummaryTitle => 'إنشاء ملخصات المحادثات';

  @override
  String get assistantEditGenerateSummarySubtitle =>
      'الملخصات تُستخدم فقط في البحث في المحادثات';

  @override
  String get assistantEditManageMemoryTitle => 'الذكريات المرئية لهذا المساعد';

  @override
  String get assistantEditWriteScopeTitle => 'نطاق كتابة الذاكرة';

  @override
  String get assistantEditWriteScopeSubtitle =>
      'أين تُخزن الذكريات الجديدة افتراضيًا';

  @override
  String get assistantEditWriteScopeAlwaysGlobal => 'عام دائمًا';

  @override
  String get assistantEditWriteScopeAlwaysGlobalSubtitle =>
      'تُشارك الذكريات الجديدة مع كل المساعدين';

  @override
  String get assistantEditWriteScopeAlwaysAssistant => 'هذا المساعد دائمًا';

  @override
  String get assistantEditWriteScopeAlwaysAssistantSubtitle =>
      'تبقى الذكريات الجديدة خاصة بهذا المساعد';

  @override
  String get assistantEditWriteScopeToolDefaultGlobal =>
      'يختار النموذج (الافتراضي عام)';

  @override
  String get assistantEditWriteScopeToolDefaultGlobalSubtitle =>
      'يمكن للنموذج اختيار العام أو هذا المساعد؛ والافتراضي هو العام';

  @override
  String get assistantEditWriteScopeToolDefaultAssistant =>
      'يختار النموذج (الافتراضي المساعد)';

  @override
  String get assistantEditWriteScopeToolDefaultAssistantSubtitle =>
      'يمكن للنموذج اختيار العام أو هذا المساعد؛ والافتراضي هو هذا المساعد';

  @override
  String get assistantEditDedupeModeTitle => 'وضع إزالة التكرار';

  @override
  String get assistantEditDedupeModeSubtitle =>
      'كيف تُقارن المرشحات بالذكريات الموجودة';

  @override
  String get assistantEditDedupeModeBatched => 'دفعة واحدة';

  @override
  String get assistantEditDedupeModeBatchedSubtitle =>
      'تقييم كل المرشحات الجديدة في طلب واحد. أسرع وأرخص؛ وأقل دقة عند وصول عناصر كثيرة دفعة واحدة.';

  @override
  String get assistantEditDedupeModePerItem => 'لكل عنصر';

  @override
  String get assistantEditDedupeModePerItemSubtitle =>
      'تقييم كل مرشح في طلب مستقل. أدق؛ ويستهلك استدعاءات أكثر للنموذج.';

  @override
  String get assistantEditOrganizeFrequencyTitle => 'التنظيم كل N دور';

  @override
  String get assistantEditOrganizeFrequencySubtitle =>
      'تشغيل التنظيم التلقائي بعد هذا العدد من ردود المساعد';

  @override
  String assistantEditOrganizeFrequencyOption(int n) {
    return 'كل $n';
  }

  @override
  String get assistantEditOrganizeFrequencyCustomButton => 'مخصص';

  @override
  String get assistantEditOrganizeFrequencyCustomTitle => 'تكرار مخصص';

  @override
  String get assistantEditOrganizeFrequencyCustomDescription =>
      'أدخل رقمًا بين 1 و20.';

  @override
  String get assistantEditOrganizeFrequencyCustomLabel => 'الأدوار';

  @override
  String get assistantEditOrganizeFrequencyCustomHint => '1–20';

  @override
  String get assistantEditOrganizeFrequencyCustomInvalid =>
      'أدخل رقمًا بين 1 و20';

  @override
  String get worldBookTitle => 'كتاب العالم';

  @override
  String get worldBookAdd => 'إضافة كتاب عالم';

  @override
  String get worldBookEmptyMessage => 'لا توجد كتب عالم بعد';

  @override
  String get worldBookUnnamed => 'كتاب عالم بلا اسم';

  @override
  String get worldBookDisabledTag => 'معطّل';

  @override
  String get worldBookAlwaysOnTag => 'مفعّل دائمًا';

  @override
  String get worldBookAddEntry => 'إضافة عنصر';

  @override
  String get worldBookExport => 'مشاركة / تصدير';

  @override
  String get worldBookConfig => 'إعداد';

  @override
  String get worldBookDeleteTitle => 'حذف كتاب العالم';

  @override
  String worldBookDeleteMessage(String name) {
    return 'حذف «$name»؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get worldBookCancel => 'إلغاء';

  @override
  String get worldBookDelete => 'حذف';

  @override
  String worldBookExportFailed(String error) {
    return 'فشل التصدير: $error';
  }

  @override
  String get worldBookNoEntriesHint => 'لا توجد عناصر';

  @override
  String get worldBookUnnamedEntry => 'عنصر بلا اسم';

  @override
  String worldBookKeywordsLine(String keywords) {
    return 'الكلمات المفتاحية: $keywords';
  }

  @override
  String get worldBookEditEntry => 'تعديل العنصر';

  @override
  String get worldBookDeleteEntry => 'حذف العنصر';

  @override
  String get worldBookNameLabel => 'الاسم';

  @override
  String get worldBookDescriptionLabel => 'الوصف';

  @override
  String get worldBookEnabledLabel => 'مفعّل';

  @override
  String get worldBookSave => 'حفظ';

  @override
  String get worldBookEntryNameLabel => 'اسم العنصر';

  @override
  String get worldBookEntryEnabledLabel => 'العنصر مفعّل';

  @override
  String get worldBookEntryPriorityLabel => 'الأولوية';

  @override
  String get worldBookEntryKeywordsLabel => 'الكلمات المفتاحية';

  @override
  String get worldBookEntryKeywordsHint =>
      'اكتب كلمة مفتاحية واضغط + لإضافتها.';

  @override
  String get worldBookEntryKeywordInputHint => 'اكتب كلمة مفتاحية';

  @override
  String get worldBookEntryKeywordAddTooltip => 'إضافة كلمة مفتاحية';

  @override
  String get worldBookEntryUseRegexLabel => 'استخدام Regex';

  @override
  String get worldBookEntryCaseSensitiveLabel => 'حساس لحالة الأحرف';

  @override
  String get worldBookEntryAlwaysOnLabel => 'نشط دائمًا';

  @override
  String get worldBookEntryAlwaysOnHint =>
      'الحقن دائمًا دون مطابقة الكلمات المفتاحية';

  @override
  String get worldBookEntryScanDepthLabel => 'عمق الفحص';

  @override
  String get worldBookEntryContentLabel => 'المحتوى';

  @override
  String get worldBookEntryInjectionPositionLabel => 'موضع الحقن';

  @override
  String get worldBookEntryInjectionRoleLabel => 'دور الحقن';

  @override
  String get worldBookEntryInjectDepthLabel => 'عمق الحقن';

  @override
  String get worldBookInjectionPositionBeforeSystemPrompt => 'قبل موجّه النظام';

  @override
  String get worldBookInjectionPositionAfterSystemPrompt => 'بعد موجّه النظام';

  @override
  String get worldBookInjectionPositionTopOfChat => 'أعلى المحادثة';

  @override
  String get worldBookInjectionPositionBottomOfChat => 'أسفل المحادثة';

  @override
  String get worldBookInjectionPositionAtDepth => 'عند عمق محدد';

  @override
  String worldBookImportUnsupportedEntries(int count) {
    return 'تم الاستيراد. $count عنصر يستخدم ميزات SillyTavern غير مدعومة (مثل الماكرو أو Regex أو التوقيت أو المرشحات أو قواعد الإدراج). تم الإبقاء على محتواها وتعطيلها. راجعها قبل تفعيلها.';
  }

  @override
  String get worldBookInjectionRoleUser => 'المستخدم';

  @override
  String get worldBookInjectionRoleAssistant => 'المساعد';

  @override
  String get mcpToolNeedsApproval => 'يتطلب الموافقة';

  @override
  String get toolApprovalPending => 'بانتظار الموافقة';

  @override
  String get toolApprovalDeny => 'رفض';

  @override
  String get toolApprovalDenyTitle => 'رفض استدعاء الأداة';

  @override
  String get toolApprovalDenyHint => 'السبب (اختياري)';

  @override
  String toolApprovalDeniedMessage(Object reason, Object toolName) {
    return 'رفض المستخدم استدعاء الأداة «$toolName». السبب: $reason';
  }

  @override
  String get askUserCardSubmit => 'إرسال الإجابة';

  @override
  String get askUserCardCustomHint => 'اكتب إجابتك';

  @override
  String get askUserCardSomethingElse => 'شيء آخر';

  @override
  String get askUserCardSkip => 'تخطي';

  @override
  String get askUserCardSkipped => 'تم التخطي';

  @override
  String get askUserCardAnswered => 'تمت الإجابة';

  @override
  String get askUserCardInactive =>
      'هذا السؤال لم يعد نشطًا. أعد التوليد أو تابع المحادثة.';

  @override
  String get askUserCardCancelled => 'تم إلغاء السؤال';

  @override
  String askUserCardQuestionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'طرح $count سؤال',
      few: 'طرح $count أسئلة',
      two: 'طرح سؤالين',
      one: 'طرح سؤال واحد',
    );
    return '$_temp0';
  }

  @override
  String tokenDetailSpeed(String value) {
    return '$value رمز/ث';
  }

  @override
  String tokenDetailDuration(String value) {
    return '$value ث';
  }

  @override
  String tokenDetailTotalTokens(String count) {
    return '$count رمز';
  }

  @override
  String get debugPageTitle => 'التصحيح';

  @override
  String get debugPageConversationToolsTitle => 'أدوات المحادثة';

  @override
  String get debugPageCreateOversizedConversationButton =>
      'إنشاء محادثة ضخمة (30 MB)';

  @override
  String get debugPageCreateManyMessagesConversationButton =>
      'إنشاء محادثة من 1024 رسالة';

  @override
  String get debugPageCreateDailyMixedMarkdownConversationButton =>
      'إنشاء 3000 رسالة Markdown يومية متنوعة';

  @override
  String get debugPageCreateLongReasoningConversationButton =>
      'إنشاء محادثة استدلال طويل (128 رسالة)';

  @override
  String get debugPageCreatingButton => 'جارٍ الإنشاء...';

  @override
  String get debugPageCreatingOversizedConversation =>
      'جارٍ إنشاء محادثة ضخمة بحجم 30 MB...';

  @override
  String get debugPageCreatingManyMessagesConversation =>
      'جارٍ إنشاء محادثة من 1024 رسالة...';

  @override
  String get debugPageCreatingDailyMixedMarkdownConversation =>
      'جارٍ إنشاء محادثة Markdown يومية متنوعة من 3000 رسالة...';

  @override
  String get debugPageCreatingLongReasoningConversation =>
      'جارٍ إنشاء محادثة تصحيح باستدلال طويل...';

  @override
  String get debugPageNoCurrentAssistant =>
      'لا يوجد مساعد حالي. أنشئ مساعدًا أو اختره أولًا.';

  @override
  String debugPageConversationCreated(int count) {
    return 'تم إنشاء محادثة تصحيح من $count رسالة.';
  }

  @override
  String debugPageCreateConversationFailed(String error) {
    return 'فشل إنشاء محادثة التصحيح: $error';
  }

  @override
  String debugPageOversizedConversationTitle(int sizeMB) {
    return 'اختبار محادثة ضخمة ($sizeMB MB)';
  }

  @override
  String debugPageManyMessagesConversationTitle(int count) {
    return 'اختبار محادثة من $count رسالة';
  }

  @override
  String debugPageDailyMixedMarkdownConversationTitle(int count) {
    return 'اختبار Markdown يومي متنوع من $count رسالة';
  }

  @override
  String debugPageLongReasoningConversationTitle(int count) {
    return 'اختبار استدلال طويل من $count رسالة';
  }

  @override
  String get debugPageOversizedConversationSeedText =>
      'هذا نص تصحيح طويل لإعادة إنتاج بطء العرض في المحادثات الضخمة. يتضمن نصًا متكررًا شبيهًا بـ Markdown وعلامات ترقيم ومحتوى CJK وكلمات عادية لقياس أداء العرض والتخزين والتمرير في المحادثة.';

  @override
  String debugPageManyMessagesSeedText(String role, int index) {
    return 'رسالة $role رقم #$index: عيّنة تصحيح عشوائية سريعة لاختبار عرض القوائم وثبات التمرير وتجميع الرسائل وأداء سجل المحادثات.';
  }

  @override
  String get migrationIntroTitle => 'ترقية تخزين المحادثات';

  @override
  String get migrationIntroSubtitle =>
      'ينقل Kelivo سجل المحادثات إلى قاعدة بيانات SQLite أسرع. تعمل الترقية قبل فتح التطبيق لتبقى بياناتك متسقة.';

  @override
  String get migrationBackupNote =>
      'قبل بدء الترحيل، يصدّر Kelivo نسخة احتياطية ZIP تتضمن الإعدادات وسجل المحادثات والملفات المحلية.';

  @override
  String get migrationPerformanceNote =>
      'بعد الترحيل، يستخدم بدء التشغيل وتحميل السجل والبحث فهارس SQLite لأداء أسلس في المحادثات الطويلة.';

  @override
  String get migrationSourceDatabaseLabel => 'Hive';

  @override
  String get migrationTargetDatabaseLabel => 'SQLite';

  @override
  String get migrationChooseFolderButton => 'اختيار مجلد والنسخ الاحتياطي';

  @override
  String get migrationSaveBackupButton => 'حفظ النسخة الاحتياطية ZIP';

  @override
  String get migrationStartWithoutBackupButton => 'الترحيل دون نسخ احتياطي';

  @override
  String get migrationSkipChatsJsonOption => 'تخطي chats.json';

  @override
  String get migrationSkipChatsJsonDescription =>
      'يستمر في نسخ ملفات Hive الأصلية والإعدادات والملفات المحلية احتياطيًا. يُنصح به للسجلات الكبيرة جدًا.';

  @override
  String get migrationSkipBackupOption => 'تخطي هذا النسخ الاحتياطي';

  @override
  String get migrationSkipBackupDescription =>
      'اختره فقط إذا كانت لديك نسخة احتياطية تم التحقق منها. سيبدأ الترحيل فورًا.';

  @override
  String get migrationBackingUpTitle => 'جارٍ النسخ الاحتياطي';

  @override
  String get migrationBackingUpSubtitle =>
      'جارٍ تصدير الإعدادات وسجل المحادثات والملفات المرفوعة والصور والخطوط. أبقِ Kelivo مفتوحًا حتى ينتهي.';

  @override
  String get migrationMigratingTitle => 'جارٍ الترحيل إلى SQLite';

  @override
  String get migrationMigratingSubtitle =>
      'تُكتب المحادثات والرسائل على دفعات حتى لا تُثقل السجلات الكبيرة الذاكرة. أبقِ Kelivo في المقدمة حتى ينتهي الترحيل.';

  @override
  String migrationBackingUpDetail(String fileName) {
    return 'جارٍ نسخ $fileName احتياطيًا';
  }

  @override
  String migrationMigratingDetail(int count) {
    return 'تم ترحيل $count رسالة';
  }

  @override
  String get migrationMigratingPrepareDetail =>
      'جارٍ تحضير قاعدة بيانات SQLite';

  @override
  String get migrationMigratingToolEventsDetail => 'جارٍ ترحيل سجلات الأدوات';

  @override
  String get migrationMigratingValidateDetail =>
      'جارٍ التحقق من البيانات المرحّلة';

  @override
  String get migrationBackupReadyDetail => 'النسخة الاحتياطية ZIP جاهزة';

  @override
  String get migrationSavingBackupZipDetail => 'جارٍ حفظ النسخة الاحتياطية ZIP';

  @override
  String get migrationBackupFileSavedTitle => 'تم حفظ النسخة الاحتياطية ZIP';

  @override
  String get migrationChecklistBackupFiles => 'تصدير نسخة Hive الاحتياطية ZIP';

  @override
  String get migrationChecklistPrepareSqlite => 'تحضير قاعدة بيانات SQLite';

  @override
  String get migrationChecklistMigrateMessages => 'ترحيل المحادثات والرسائل';

  @override
  String get migrationChecklistMigrateToolEvents => 'ترحيل سجلات الأدوات';

  @override
  String get migrationChecklistValidate => 'التحقق من البيانات المرحّلة';

  @override
  String get migrationStepBackup => 'النسخ الاحتياطي';

  @override
  String get migrationStepMigrate => 'الترحيل';

  @override
  String get migrationStepComplete => 'تم';

  @override
  String get migrationCompleteTitle => 'اكتملت الترقية';

  @override
  String get migrationCompleteSubtitle =>
      'سجل محادثاتك مخزّن الآن في SQLite. أعد تشغيل Kelivo للدخول إلى التطبيق المُرقّى.';

  @override
  String get migrationConversationCount => 'المحادثات';

  @override
  String get migrationMessageCount => 'الرسائل';

  @override
  String get migrationConvertedCount => 'المحوّلة';

  @override
  String get migrationMalformedCount => 'التالفة';

  @override
  String get migrationMissingFilesCount => 'الملفات المفقودة';

  @override
  String get migrationRestartButton => 'إعادة تشغيل Kelivo';

  @override
  String get migrationFailedTitle => 'فشل الترحيل';

  @override
  String get migrationFailedSubtitle =>
      'بيانات Hive الأصلية ما زالت سليمة. وأي نسخة احتياطية اكتملت سابقًا لم تتغير. راجع السبب أدناه، ثم أعد المحاولة.';

  @override
  String get migrationUnknownError => 'خطأ ترحيل غير معروف.';

  @override
  String get migrationFailureLogTitle => 'سجل الفشل';

  @override
  String get migrationRetryButton => 'إعادة محاولة الترحيل';

  @override
  String get migrationSkipButton => 'تخطي الترحيل والبدء من جديد';

  @override
  String get migrationSkipDialogTitle => 'تخطي الترحيل؟';

  @override
  String get migrationSkipDialogMessage =>
      'سيبدأ Kelivo بقاعدة بيانات محادثات فارغة. يبقى سجل محادثاتك القديم على القرص (بإضافة اللاحقة ‎.retired إلى اسمه) لكنه لن يُرحَّل ولن يظهر في التطبيق. استخدم النسخة الاحتياطية ZIP إذا احتجت استعادته لاحقًا.';

  @override
  String get migrationSkipDialogCancel => 'إلغاء';

  @override
  String get migrationSkipDialogConfirm => 'التخطي والبدء من جديد';

  @override
  String get migrationChatsExportDegradedNote =>
      'تم تخطي تصدير chats.json بسبب خطأ. ما زالت النسخة الاحتياطية ZIP تحتوي على ملفات Hive الخام بسجل محادثاتك الكامل.';

  @override
  String get timelineJumpToLatest => 'الانتقال إلى الأحدث';

  @override
  String largeContentShowMore(int count) {
    return 'عرض $count إضافية';
  }

  @override
  String get largeContentCollapse => 'طيّ';

  @override
  String get imageSettingsPageTitle => 'معالجة الصور';

  @override
  String get imageSettingsPageEditSectionTitle => 'التحرير';

  @override
  String get imageSettingsPageQualitySectionTitle => 'جودة الصور المرفوعة';

  @override
  String get imageSettingsPageQualityOriginal => 'الأصلية';

  @override
  String get imageSettingsPageQualityOriginalSubtitle => 'بدون ضغط؛ رفع كما هي';

  @override
  String get imageSettingsPageQualityHigh => 'جودة عالية';

  @override
  String get imageSettingsPageQualityHighSubtitle =>
      'الضلع الأطول 2048 بكسل · الجودة 90';

  @override
  String get imageSettingsPageQualityBalanced => 'متوازنة';

  @override
  String get imageSettingsPageQualityBalancedSubtitle =>
      'الضلع الأطول 1568 بكسل · الجودة 85';

  @override
  String get imageSettingsPageQualitySaver => 'توفير البيانات';

  @override
  String get imageSettingsPageQualitySaverSubtitle =>
      'الضلع الأطول 1024 بكسل · الجودة 70';

  @override
  String get imageSettingsPageQualityCustom => 'مخصصة';

  @override
  String get imageSettingsPageQualityCustomSubtitle => 'اختر جودة الضغط';

  @override
  String get imageSettingsPageCustomQualityTitle => 'جودة الضغط';

  @override
  String get imageSettingsPageCompressTransparentTitle =>
      'ضغط الصور الشفافة والمتحركة';

  @override
  String get imageSettingsPageCompressTransparentSubtitle =>
      'عند التفعيل، تُضغط صور PNG الشفافة وGIF والتنسيقات المشابهة؛ تصبح المناطق الشفافة بيضاء وتحتفظ الصور المتحركة بالإطار الأول فقط.';

  @override
  String get imageSettingsPageFooter =>
      'يحدث الضغط عند إضافة الصور. الصور المحفوظة أو المرسلة سابقًا لا تتأثر. تُرسل الصور المضغوطة كملفات JPEG.';

  @override
  String get imageSettingsPageSendSectionTitle => 'الإرسال';

  @override
  String get imageSettingsPageMarkdownImageLinksTitle =>
      'إرسال روابط صور Markdown كصور';

  @override
  String get imageSettingsPageMarkdownImageLinksSubtitle =>
      'عند التفعيل، يُرسل رابط ![alt](url) في نص رسالتك إلى نماذج الرؤية كصورة. وعند الإيقاف يبقى نصًا عاديًا. الصور التي ترفقها بنفسك تُرسل كصور دائمًا.';

  @override
  String get memoryTraceSettingsTitle => 'تتبع المعالجة';

  @override
  String get memoryTraceSettingsSubtitle =>
      'فحص كل تشغيل لمعالجة الذاكرة في الخلفية خطوة بخطوة';

  @override
  String get memoryTracePageTitle => 'تتبع معالجة الذاكرة';

  @override
  String get memoryTraceRecordingSection => 'التسجيل';

  @override
  String get memoryTraceToggleTitle => 'تسجيل تتبع المعالجة';

  @override
  String get memoryTraceToggleSubtitle =>
      'يحتفظ بالموجّهات والردود والتغييرات لآخر عمليات الخلفية في الذاكرة فقط';

  @override
  String get memoryTraceRunsSection => 'العمليات الأخيرة';

  @override
  String get memoryTraceEmptyTitle => 'لا يوجد تتبع بعد';

  @override
  String get memoryTraceEmptySubtitle =>
      'يظهر التتبع هنا بعد تشغيل معالجة الذاكرة في الخلفية.';

  @override
  String get memoryTraceDisabledTitle => 'التسجيل معطّل';

  @override
  String get memoryTraceDisabledSubtitle =>
      'فعّل التسجيل لالتقاط العملية التالية لمعالجة الذاكرة في الخلفية.';

  @override
  String get memoryTraceClearAction => 'مسح';

  @override
  String get memoryTraceClearSheetTitle => 'مسح التتبع';

  @override
  String get memoryTraceClearSheetMessage =>
      'سيؤدي هذا إلى إزالة كل التتبعات المسجلة. لا يُكتب التتبع على القرص أبدًا، لذا لا يتأثر شيء آخر.';

  @override
  String get memoryTraceClearConfirm => 'مسح التتبع';

  @override
  String get memoryTraceCancel => 'إلغاء';

  @override
  String get memoryTraceClearedToast => 'تم مسح التتبع';

  @override
  String get memoryTraceCopyAction => 'نسخ';

  @override
  String get memoryTraceCopiedToast => 'تم النسخ إلى الحافظة';

  @override
  String get memoryTraceTriggerAuto => 'تلقائي';

  @override
  String get memoryTraceTriggerManual => 'يدوي';

  @override
  String get memoryTraceTriggerTool => 'استدعاء أداة';

  @override
  String get memoryTraceTriggerSummary => 'ملخص';

  @override
  String get memoryTraceScopeAssistant => 'المساعد';

  @override
  String get memoryTraceScopeGlobal => 'عام';

  @override
  String get memoryTraceStepGatekeeper => 'البوّاب';

  @override
  String get memoryTraceStepExtract => 'الاستخراج';

  @override
  String get memoryTraceStepSmartAdd => 'الإضافة الذكية';

  @override
  String get memoryTraceStepDistiller => 'مُختصِر الملف الشخصي';

  @override
  String get memoryTraceStepSummary => 'ملخص المحادثة';

  @override
  String get memoryTraceStepChatSearch => 'استرجاع المحادثات السابقة';

  @override
  String get memoryTraceStepTool => 'أداة الذاكرة';

  @override
  String get memoryTraceStatusSuccess => 'نجاح';

  @override
  String get memoryTraceStatusFailed => 'فشل';

  @override
  String get memoryTraceStatusSkipped => 'تم التخطي';

  @override
  String get memoryTraceStatusRunning => 'قيد التشغيل';

  @override
  String get memoryTraceOutcomeAdvanced => 'تقدّمت العلامة المائية';

  @override
  String get memoryTraceOutcomeHeld => 'ثُبّتت العلامة المائية';

  @override
  String get memoryTraceOutcomeForced => 'تقدّم إجباري';

  @override
  String get memoryTraceDetailTitle => 'تفاصيل التتبع';

  @override
  String get memoryTraceSectionOverview => 'نظرة عامة';

  @override
  String get memoryTraceSectionPrompt => 'الموجّه';

  @override
  String get memoryTraceSectionResponse => 'الرد الخام';

  @override
  String get memoryTraceSectionParsed => 'النتيجة المحللة';

  @override
  String get memoryTraceSectionMutations => 'التغييرات المطبقة';

  @override
  String get memoryTraceFieldTime => 'البداية';

  @override
  String get memoryTraceFieldDuration => 'المدة';

  @override
  String get memoryTraceFieldTrigger => 'المُحفّز';

  @override
  String get memoryTraceFieldScope => 'النطاق';

  @override
  String get memoryTraceFieldConversation => 'المحادثة';

  @override
  String get memoryTraceFieldAssistant => 'المساعد';

  @override
  String get memoryTraceFieldWindow => 'النافذة';

  @override
  String get memoryTraceFieldWatermark => 'العلامة المائية';

  @override
  String get memoryTraceFieldOutcome => 'النتيجة';

  @override
  String get memoryTraceFieldError => 'الخطأ';

  @override
  String get memoryTraceMutationCreated => 'أُنشئ';

  @override
  String get memoryTraceMutationMerged => 'دُمج';

  @override
  String get memoryTraceMutationEdited => 'عُدّل';

  @override
  String get memoryTraceMutationArchived => 'أُرشف';

  @override
  String get memoryTraceMutationLinked => 'رُبط';

  @override
  String get memoryTraceMutationProfileWritten => 'كُتب حقل الملف الشخصي';

  @override
  String get memoryTraceMutationProfileCleared => 'مُسح حقل الملف الشخصي';

  @override
  String get memoryTraceMutationSummary => 'كُتب ملخص المحادثة';

  @override
  String get memoryTraceBefore => 'قبل';

  @override
  String get memoryTraceAfter => 'بعد';

  @override
  String get memoryTraceEmptyValue => '(فارغ)';

  @override
  String memoryTraceStepsCount(int count) {
    return '$count خطوة';
  }

  @override
  String memoryTraceMutationsCount(int count) {
    return '$count تغيير';
  }

  @override
  String memoryTraceRepeatCount(int count) {
    return 'تكرر $count×';
  }

  @override
  String memoryTraceWindowValue(int size, int start, int end) {
    return '$size رسالة · #$start–#$end';
  }

  @override
  String get memoryTraceShowMore => 'عرض النص كاملًا';

  @override
  String get memoryTraceShowLess => 'طيّ';

  @override
  String get messageStyleSettingsPageTitle => 'نمط الرسائل';

  @override
  String get messageStyleSettingsPageReset => 'إعادة تعيين';

  @override
  String get messageStyleSettingsPageResetConfirm =>
      'إعادة تعيين كل تخصيصات نمط الرسائل؟';

  @override
  String get messageStyleSettingsPageCancel => 'إلغاء';

  @override
  String get messageStyleSettingsPageLight => 'فاتح';

  @override
  String get messageStyleSettingsPageDark => 'داكن';

  @override
  String get messageStyleSettingsPageDefaultHint =>
      'النمط الافتراضي يتبع السمة الحالية وليس له أدوات تحكم إضافية.';

  @override
  String get messageStyleSettingsPageStyleDefaultSubtitle =>
      'يتبع السمة؛ غير قابل للتخصيص';

  @override
  String get messageStyleSettingsPageShowAssistantBodyBubble =>
      'إظهار فقاعات ردود المساعد';

  @override
  String get messageStyleSettingsPageShowAssistantBodyBubbleSubtitle =>
      'أوقفه لعرض نص الرد مباشرة على خلفية المحادثة';

  @override
  String get messageStyleSettingsPageAssistantFitContent =>
      'ملاءمة فقاعة المساعد للمحتوى';

  @override
  String get messageStyleSettingsPageAssistantFitContentSubtitle =>
      'تحيط فقاعات المساعد بنصها بدلًا من ملء السطر';

  @override
  String get messageStyleSettingsPageAssistantSplitParagraphs =>
      'تقسيم الفقرات إلى فقاعات';

  @override
  String get messageStyleSettingsPageAssistantSplitParagraphsSubtitle =>
      'الأسطر الفارغة تقسم رد المساعد إلى فقاعة لكل فقرة';

  @override
  String get messageStyleSettingsPageCustomizeThinkingToolCards =>
      'تخصيص بطاقات التفكير والأدوات';

  @override
  String get messageStyleSettingsPageCustomizeThinkingToolCardsSubtitle =>
      'منح التفكير واستدعاءات الأدوات مظهرًا خاصًا بها';

  @override
  String get messageStyleSettingsPageStyleFrostedSubtitle =>
      'زجاج مُعتّم شبه شفاف';

  @override
  String get messageStyleSettingsPageStyleSolidSubtitle =>
      'تعبئة لون ثابت معتم';

  @override
  String get messageStyleSettingsPageBlur => 'التمويه';

  @override
  String get messageStyleSettingsPageBlurHint =>
      'يُطبق التمويه على المحتوى خلف الفقاعة. بالكاد يظهر بدون خلفية للمحادثة.';

  @override
  String get messageStyleSettingsPageBackgroundColor => 'الخلفية';

  @override
  String get messageStyleSettingsPageBackgroundOpacity => 'شفافية الخلفية';

  @override
  String get messageStyleSettingsPageBorderColor => 'الحدود';

  @override
  String get messageStyleSettingsPageBorderOpacity => 'شفافية الحدود';

  @override
  String get messageStyleSettingsPageBorderWidth => 'عرض الحدود';

  @override
  String get messageStyleSettingsPageTextColor => 'النص';

  @override
  String get messageStyleSettingsPageCornerRadius => 'استدارة الزوايا';

  @override
  String get messageStyleSettingsPagePreviewUser => 'هذه رسالة مستخدم';

  @override
  String get messageStyleSettingsPagePreviewAssistant => 'هذا رد من المساعد.';

  @override
  String get messageStyleSettingsPagePreviewThinking => 'التفكير';

  @override
  String get messageStyleSettingsPageRoleUser => 'المستخدم';

  @override
  String get messageStyleSettingsPageRoleAssistant => 'المساعد';

  @override
  String get messageStyleSettingsPageRoleThinkingTool => 'البطاقات';

  @override
  String get messageStyleSettingsPageRoleAssistantHint =>
      'بطاقات الترجمة تتبع نمط المساعد. وبطاقات التفكير والأدوات تتبعه افتراضيًا.';

  @override
  String get localSnapshotSectionTitle => 'النسخ المحلية';

  @override
  String get localSnapshotEnabledTitle => 'الاحتفاظ بنسخ محلية';

  @override
  String get localSnapshotEnabledSubtitle =>
      'يحفظ Kelivo دوريًا نسخة من قاعدة بياناته على هذا الجهاز، حتى لا تكون النسخة الوحيدة.';

  @override
  String get localSnapshotIntervalTitle => 'كم مرة';

  @override
  String get localSnapshotIntervalAutomatic => 'تلقائي';

  @override
  String get localSnapshotIntervalAutomaticDetail =>
      'يوميًا، وأقل تكرارًا كلما كبرت قاعدة البيانات';

  @override
  String localSnapshotIntervalDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'كل $days يومًا',
      few: 'كل $days أيام',
      two: 'كل يومين',
      one: 'كل يوم',
    );
    return '$_temp0';
  }

  @override
  String get localSnapshotKeepTitle => 'عدد النسخ المحفوظة';

  @override
  String localSnapshotKeepValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخة',
      few: '$count نسخ',
      two: 'نسختان',
      one: 'نسخة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get localSnapshotKeepSubtitle =>
      'بالإضافة إلى نسخة من الأسبوع الماضي وأخرى من الشهر الماضي، حتى تبقى المشكلة التي لم تُلاحظ قابلة للاسترداد.';

  @override
  String get localSnapshotKeepWeekly => 'الاحتفاظ بنسخة من الأسبوع الماضي';

  @override
  String get localSnapshotKeepMonthly => 'الاحتفاظ بنسخة من الشهر الماضي';

  @override
  String get localSnapshotKeepProtectedNote =>
      'أحدث نسخة ما زالت تحتوي على بيانات لا تُحذف تلقائيًا أبدًا، مهما كان هذا الإعداد.';

  @override
  String get localSnapshotMaximumTitle => 'حد المساحة';

  @override
  String get localSnapshotMaximumUnlimited => 'بلا حد';

  @override
  String get localSnapshotAnnounceTitle => 'الإشعار عند حفظ نسخة';

  @override
  String get localSnapshotAnnounceSubtitle =>
      'يُبلَّغ عن حالات الفشل دائمًا. هذا يضيف فقط رسالة قصيرة عند النجاح.';

  @override
  String get localSnapshotTakeNow => 'حفظ نسخة الآن';

  @override
  String get localSnapshotManageCopies => 'إدارة النسخ';

  @override
  String localSnapshotUsage(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخة',
      few: '$count نسخ',
      two: 'نسختان',
      one: 'نسخة واحدة',
      zero: 'لا توجد نسخ',
    );
    return '$_temp0 · $size';
  }

  @override
  String get localSnapshotStatusNever => 'لم تُحفظ أي نسخة بعد';

  @override
  String localSnapshotStatusSuccess(String when) {
    return 'آخر نسخة $when';
  }

  @override
  String localSnapshotStatusFailure(String when, String reason) {
    return 'فشلت آخر محاولة $when: $reason';
  }

  @override
  String get localSnapshotStatusSkippedSpace =>
      'تم التخطي: لا توجد مساحة كافية على هذا الجهاز';

  @override
  String get localSnapshotStatusUnchanged => 'لم يتغير شيء منذ آخر نسخة';

  @override
  String get localSnapshotCopiesTitle => 'النسخ المحلية';

  @override
  String get localSnapshotCopiesEmpty => 'لا توجد نسخ محلية بعد';

  @override
  String get localSnapshotCopiesEmptyHint =>
      'تُحفظ نسخة تلقائيًا عند تغيّر بياناتك، وتُحفظ نسخة دائمًا قبل أي استعادة.';

  @override
  String get localSnapshotCopiesScopeNote =>
      'النسخ المحلية موجودة على هذا الجهاز فقط. تحمي من تلف بياناتك داخل التطبيق، لكنها لا تحمي من فقدان الجهاز أو إلغاء تثبيت Kelivo — استخدم النسخ الاحتياطي عبر WebDAV أو S3 لذلك.';

  @override
  String get localSnapshotOriginAutomatic => 'تلقائية';

  @override
  String get localSnapshotOriginManual => 'حفظتها أنت';

  @override
  String get localSnapshotOriginBeforeRestore => 'قبل استعادة';

  @override
  String get localSnapshotKindRecovered => 'نُحّيت بواسطة الاسترداد';

  @override
  String localSnapshotCopyContents(int conversations, int messages) {
    String _temp0 = intl.Intl.pluralLogic(
      conversations,
      locale: localeName,
      other: '$conversations محادثة',
      one: 'محادثة واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages رسالة',
      one: 'رسالة واحدة',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get localSnapshotViewChats => 'عرض المحادثات';

  @override
  String get localSnapshotSearchTitles => 'البحث في عناوين المحادثات';

  @override
  String get localSnapshotChooseChat => 'اختر محادثة لقراءة رسائلها';

  @override
  String get localSnapshotEmptyChat => 'هذه المحادثة لا تحتوي على رسائل';

  @override
  String get localSnapshotNoText => 'لا يوجد نص للمعاينة';

  @override
  String get localSnapshotPreviewTooNew => 'حدّث Kelivo لعرض هذه النسخة.';

  @override
  String get localSnapshotPreviewInvalid => 'تعذّر التحقق من هذه النسخة.';

  @override
  String get localSnapshotCopyPinned => 'محفوظة';

  @override
  String get localSnapshotActionRestore => 'استعادة';

  @override
  String get localSnapshotRestoreAll => 'استعادة الكل';

  @override
  String get localSnapshotActionExport => 'تصدير';

  @override
  String get localSnapshotActionDelete => 'حذف';

  @override
  String get localSnapshotActionPin => 'الاحتفاظ بهذه النسخة';

  @override
  String get localSnapshotActionUnpin => 'إيقاف الاحتفاظ';

  @override
  String get localSnapshotRestoreTitle => 'استعادة هذه النسخة؟';

  @override
  String localSnapshotRestoreMessage(String when) {
    return 'سيتم استبدال محادثاتك وإعداداتك الحالية بهذه النسخة من $when. تُحفظ نسخة من المحادثات والإعدادات الحالية أولًا. المسودات غير المرسلة غير مشمولة في النسخ وسيتم مسحها.';
  }

  @override
  String get localSnapshotRestorePreparing => 'جارٍ تحضير النسخة';

  @override
  String get localSnapshotDeleteTitle => 'حذف هذه النسخة؟';

  @override
  String get localSnapshotDeleteMessage =>
      'ستُحذف هذه النسخة من الجهاز نهائيًا. أي بيانات فيها غير موجودة في قاعدة بياناتك الحالية ستضيع.';

  @override
  String get localSnapshotDeleteLastWarning =>
      'هذه هي النسخة الوحيدة التي ما زالت تحتوي على بيانات.';

  @override
  String get localSnapshotExportPreparing => 'جارٍ تحضير التصدير';

  @override
  String get localSnapshotExportDone => 'تم تصدير النسخة';

  @override
  String localSnapshotExportFailed(String reason) {
    return 'تعذّر تصدير النسخة: $reason';
  }

  @override
  String get localSnapshotTakeDone => 'تم حفظ النسخة';

  @override
  String localSnapshotTakeFailed(String reason) {
    return 'تعذّر حفظ نسخة: $reason';
  }

  @override
  String get localSnapshotDeleteDone => 'تم حذف النسخة';

  @override
  String get localSnapshotBusyMessage =>
      'هناك مهمة نسخ احتياطي أخرى قيد التشغيل';

  @override
  String get localSnapshotRunInBackground => 'المتابعة في الخلفية';

  @override
  String get localSnapshotRunningInBackground => 'جارٍ حفظ نسخة في الخلفية';

  @override
  String startupRecoveryLocalCopiesAvailable(int count, String when) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخة محلية',
      one: 'نسخة محلية واحدة',
    );
    return 'ما زال هذا الجهاز يحتفظ بـ $_temp0، أحدثها من $when. إعادة التعيين لا تحذفها — بعد إعادة التشغيل يمكنك استعادة إحداها من الإعدادات › النسخ الاحتياطي › النسخ المحلية.';
  }

  @override
  String startupRecoveryRecoveredCopiesDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نسخة قاعدة بيانات',
      one: 'نسخة قاعدة بيانات واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'هذه النسخ',
      one: 'هذه النسخة',
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بها',
      one: 'بها',
    );
    return 'ويحتفظ أيضًا بـ $_temp0 نُحّيت بواسطة إصلاح سابق، وإعادة التعيين ستحذف $_temp1 نهائيًا. صدّر بياناتك أولًا إذا أردت الاحتفاظ $_temp2.';
  }

  @override
  String get toolSchemaSettingsPageTitle => 'أوصاف الأدوات';

  @override
  String get toolSchemaSettingsGroupSearch => 'البحث';

  @override
  String get toolSchemaSettingsGroupImages => 'الصور';

  @override
  String get toolSchemaSettingsGroupMemory => 'الذاكرة';

  @override
  String get toolSchemaSettingsGroupLocal => 'أدوات الجهاز';

  @override
  String get toolSchemaSettingsModified => 'معدّل';

  @override
  String get toolSchemaSettingsResetDefault => 'استعادة الافتراضي';

  @override
  String get toolSchemaSettingsResetAll => 'استعادة كل الافتراضيات';

  @override
  String get toolSchemaSettingsResetAllTitle => 'استعادة كل الافتراضيات؟';

  @override
  String get toolSchemaSettingsResetAllMessage =>
      'سيعيد هذا كل أوصاف الأدوات المدمجة إلى افتراضي التطبيق. ستفقد صياغتك المخصصة.';

  @override
  String get toolSchemaSettingsResetAllConfirm => 'استعادة';

  @override
  String toolSchemaSettingsParamDescriptions(int count) {
    return 'أوصاف المعاملات ($count)';
  }

  @override
  String get toolSchemaSettingsMemoryLangNote =>
      'افتراضيات أدوات الذاكرة تتبع لغة موجّه الذاكرة. الوصف المخصص يُحفظ مرة واحدة لكل أداة ولن يتغير عند تغيير تلك اللغة.';

  @override
  String get toolSchemaSettingsDescriptionLabel => 'الوصف';

  @override
  String get toolSchemaSettingsToolName => 'اسم الأداة';

  @override
  String get toolSchemaEditorPageTitle => 'تعديل الوصف';

  @override
  String get toolSchemaSettingsCancel => 'إلغاء';

  @override
  String get workspaceFileNotAvailable => 'الملف غير متاح';

  @override
  String get workspaceTerminalNotAvailable => 'الطرفية غير متاحة';

  @override
  String get workspacePreviewCopyPath => 'نسخ المسار';

  @override
  String get workspacePreviewShare => 'مشاركة';

  @override
  String get workspacePreviewOpenExternally => 'فتح خارجيًا';

  @override
  String get workspacePreviewOpenWith => 'فتح باستخدام…';

  @override
  String get workspacePreviewFileTooLarge =>
      'هذا الملف كبير جدًا للمعاينة. افتحه خارجيًا بدلًا من ذلك.';

  @override
  String get workspacePreviewEdit => 'تعديل';

  @override
  String get workspaceEditorUnsaved => 'تغييرات غير محفوظة';

  @override
  String workspaceEditorLeavePrompt(String name) {
    return 'حفظ التغييرات على $name قبل المغادرة؟';
  }

  @override
  String get workspaceEditorKeepEditing => 'متابعة التعديل';

  @override
  String get workspaceEditorDiscard => 'تجاهل التغييرات';

  @override
  String get workspaceEditorConflict => 'تغيّر الملف على القرص';

  @override
  String get workspaceEditorConflictMessage =>
      'مسودتك آمنة. احفظ نسخة منفصلة، أو حمّل الملف الحالي وتجاهل تغييراتك.';

  @override
  String get workspaceEditorSaveCopy => 'حفظ نسخة';

  @override
  String get workspaceEditorReload => 'تحميل أحدث إصدار';

  @override
  String get workspaceEditorLargePreview =>
      'الملفات الكبيرة والنصوص الطويلة متاحة للمعاينة فقط.';

  @override
  String get workspaceEditorEncoding => 'ترميز النص هذا متاح للمعاينة فقط.';

  @override
  String get workspaceEditorReadOnly => 'موقع للقراءة فقط';

  @override
  String get workspacePreviewSource => 'المصدر';

  @override
  String get workspacePreviewRendered => 'المعروض';

  @override
  String get workspacePreviewFileName => 'الاسم';

  @override
  String get workspacePreviewFileSize => 'الحجم';

  @override
  String get workspacePreviewFileModified => 'تاريخ التعديل';

  @override
  String get workspacePreviewPathCopied => 'تم نسخ المسار';

  @override
  String workspacePreviewLineCount(int count) {
    return '$count سطر';
  }

  @override
  String get workspaceFilesSort => 'ترتيب';

  @override
  String get workspaceFilesSortName => 'الاسم';

  @override
  String get workspaceFilesSortModified => 'تاريخ التعديل';

  @override
  String get workspaceFilesSortSize => 'الحجم';

  @override
  String get workspaceFilesSortAscending => 'تصاعدي';

  @override
  String get workspaceFilesSortDescending => 'تنازلي';

  @override
  String get workspaceFilesShowHidden => 'إظهار الملفات المخفية';

  @override
  String get workspaceFilesHideHidden => 'إخفاء الملفات المخفية';

  @override
  String get workspaceFilesRefresh => 'تحديث';

  @override
  String get workspaceFilesNewFolder => 'مجلد جديد';

  @override
  String get workspaceFilesNewFile => 'ملف جديد';

  @override
  String get workspaceFilesImport => 'استيراد';

  @override
  String get workspaceFilesExport => 'تصدير';

  @override
  String get workspaceFilesExportFolder => 'تصدير المجلد';

  @override
  String get workspaceFilesEmpty => 'هذا المجلد فارغ';

  @override
  String get workspaceFilesError => 'تعذّر تحميل هذه الملفات';

  @override
  String get workspaceFilesRetry => 'إعادة المحاولة';

  @override
  String get workspaceFilesPreview => 'معاينة';

  @override
  String get workspaceFilesRename => 'إعادة التسمية';

  @override
  String get workspaceFilesMove => 'نقل';

  @override
  String get workspaceFilesDelete => 'حذف';

  @override
  String get workspaceFilesShare => 'مشاركة';

  @override
  String get workspaceFilesCopyPath => 'نسخ المسار';

  @override
  String get workspaceFilesExportItem => 'تصدير';

  @override
  String get workspaceFilesNameLabel => 'الاسم';

  @override
  String get workspaceFilesNameHint => 'أدخل اسمًا';

  @override
  String get workspaceFilesCreate => 'إنشاء';

  @override
  String get workspaceFilesCancel => 'إلغاء';

  @override
  String get workspaceFilesConfirm => 'تأكيد';

  @override
  String get workspaceFilesSave => 'حفظ';

  @override
  String get workspaceFilesDeleteTitle => 'حذف هذا العنصر؟';

  @override
  String workspaceFilesDeleteMessage(String name) {
    return 'حذف $name؟';
  }

  @override
  String workspaceFilesDeleteFolderMessage(String name) {
    return 'حذف المجلد $name وكل ما بداخله؟';
  }

  @override
  String get workspaceFilesMoveTitle => 'نقل إلى مجلد';

  @override
  String get workspaceFilesMoveHere => 'النقل هنا';

  @override
  String get workspaceFilesPathCopied => 'تم نسخ المسار';

  @override
  String get workspaceFilesInvalidName => 'هذا الاسم غير صالح';

  @override
  String get workspaceFilesInvalidPath => 'هذا المسار خارج هذا المجلد';

  @override
  String workspaceFilesOperationFailed(String error) {
    return 'تعذّر إكمال هذا الإجراء: $error';
  }

  @override
  String get workspaceFilesActions => 'الإجراءات';

  @override
  String get workspaceFilesMore => 'المزيد';

  @override
  String get workspaceFilesJustNow => 'الآن';

  @override
  String workspaceFilesMinutesAgo(int count) {
    return 'منذ $count د';
  }

  @override
  String workspaceFilesHoursAgo(int count) {
    return 'منذ $count س';
  }

  @override
  String workspaceFilesDaysAgo(int count) {
    return 'منذ $count ي';
  }

  @override
  String get workspaceFilesPanelTitle => 'ملفات المحادثة';

  @override
  String get workspaceFilesTabAttachments => 'المرفقات';

  @override
  String get workspaceFilesTabOutputs => 'المخرجات';

  @override
  String get workspaceFilesTabWorkspace => 'مساحة العمل';

  @override
  String get workspaceFilesNoWorkspaceBound => 'لا توجد مساحة عمل مرتبطة';

  @override
  String get workspaceFilesKindManaged => 'مُدارة';

  @override
  String get workspaceFilesKindLinked => 'مرتبطة';

  @override
  String get workspaceFilesMissingWorkspace => 'مساحة العمل غير موجودة';

  @override
  String get workspaceFilesClose => 'إغلاق';

  @override
  String get workspacesTitle => 'مساحات العمل';

  @override
  String get workspacesCreate => 'إنشاء';

  @override
  String get workspacesCreateTitle => 'مساحة عمل جديدة';

  @override
  String get workspacesNameLabel => 'الاسم';

  @override
  String get workspacesNameHint => 'اسم مساحة العمل';

  @override
  String get workspacesLinkFolder => 'ربط مجلد';

  @override
  String get workspacesEmpty => 'لا توجد مساحات عمل بعد';

  @override
  String get workspacesEmptyCta => 'إنشاء مساحة عمل';

  @override
  String get workspacesSettings => 'الإعدادات';

  @override
  String get workspacesOpenFiles => 'فتح الملفات';

  @override
  String get workspacesLastUsedNever => 'لم تُستخدم أبدًا';

  @override
  String workspacesLastUsed(String when) {
    return 'آخر استخدام $when';
  }

  @override
  String get workspacesDeleteTitle => 'حذف مساحة العمل هذه؟';

  @override
  String workspacesDeleteMessage(String name) {
    return 'حذف مساحة العمل $name؟';
  }

  @override
  String get workspacesDeleteAlsoFiles => 'حذف الملفات أيضًا';

  @override
  String get workspacesUnlinkTitle => 'إلغاء ربط مساحة العمل هذه؟';

  @override
  String workspacesUnlinkMessage(String name) {
    return 'إلغاء ربط $name؟ ستبقى الملفات على القرص.';
  }

  @override
  String get workspacesSettingsTitle => 'إعدادات مساحة العمل';

  @override
  String get workspacesShellNeedsApproval => 'السؤال قبل تشغيل أوامر shell';

  @override
  String get workspacesDefaultCwd => 'مجلد العمل الافتراضي';

  @override
  String get workspacesDefaultCwdHint => 'مسار نسبي، مثال: src';

  @override
  String get workspacesDefaultCwdInvalid => 'استخدم مسارًا نسبيًا بدون ..';

  @override
  String get workspacesCreateManaged => 'إنشاء مساحة عمل';

  @override
  String get workspacesLinkExisting => 'ربط مجلد موجود';

  @override
  String get workspacesUnlink => 'إلغاء الربط';

  @override
  String get workspacesItemMore => 'إجراءات مساحة العمل';

  @override
  String get workspaceToolDenied => 'مرفوض';

  @override
  String get workspaceToolTimeout => 'انتهت المهلة';

  @override
  String get workspaceToolCancelled => 'أُوقف';

  @override
  String get workspaceToolInterrupted => 'توقف';

  @override
  String get workspaceToolEnvironmentNotReady => 'بيئة العزل غير مثبّتة';

  @override
  String get workspaceToolInstall => 'تثبيت';

  @override
  String get workspaceToolFuzzy => 'تقريبي';

  @override
  String get workspaceToolCreated => 'أُنشئ';

  @override
  String get workspaceToolUpdated => 'حُدّث';

  @override
  String get workspaceToolTruncated => 'مقتطع';

  @override
  String get workspaceToolImageTag => 'صورة';

  @override
  String get workspaceToolStdout => 'stdout';

  @override
  String get workspaceToolStderr => 'stderr';

  @override
  String get workspaceToolOpenFullOutput => 'فتح المخرجات كاملة';

  @override
  String get workspaceToolChangedFiles => 'الملفات المتغيرة';

  @override
  String get workspaceToolCancel => 'إلغاء';

  @override
  String get workspaceToolCopyCommand => 'نسخ الأمر';

  @override
  String get workspaceToolCopyOutput => 'نسخ المخرجات';

  @override
  String get workspaceToolCopyDiff => 'نسخ الفروقات';

  @override
  String get workspaceToolCopied => 'تم النسخ';

  @override
  String get workspaceToolDiffTruncated => 'الفروقات مقتطعة';

  @override
  String get workspaceToolOpenPreview => 'فتح المعاينة';

  @override
  String get workspaceToolNoOutput => 'لا توجد مخرجات';

  @override
  String get workspaceToolNotAvailable => 'غير متاح';

  @override
  String get workspaceToolClose => 'إغلاق';

  @override
  String get workspaceToolTitleShell => 'تشغيل أمر';

  @override
  String get workspaceToolTitleReadFile => 'قراءة ملف';

  @override
  String get workspaceToolTitleViewImage => 'عرض صورة';

  @override
  String get workspaceToolTitleWriteFile => 'كتابة ملف';

  @override
  String get workspaceToolTitleEditFile => 'تعديل ملف';

  @override
  String get workspaceToolTitleListDir => 'عرض محتويات مجلد';

  @override
  String get workspaceToolTitleGlob => 'البحث عن ملفات';

  @override
  String get workspaceToolTitleGrep => 'البحث داخل الملفات';

  @override
  String workspaceToolStepRead(String name) {
    return 'قراءة $name';
  }

  @override
  String workspaceToolStepView(String name) {
    return 'عرض $name';
  }

  @override
  String workspaceToolStepWrite(String name) {
    return 'كتابة $name';
  }

  @override
  String workspaceToolStepEdit(String name) {
    return 'تعديل $name';
  }

  @override
  String workspaceToolStepList(String path) {
    return 'عرض محتويات $path';
  }

  @override
  String workspaceToolStepGlob(String pattern) {
    return 'البحث عن $pattern';
  }

  @override
  String workspaceToolStepGrep(String pattern) {
    return 'البحث عن «$pattern»';
  }

  @override
  String get workspaceToolGroupTitle => 'استعراض الملفات';

  @override
  String workspaceToolGroupSteps(int count) {
    return '$count خطوات';
  }

  @override
  String get workspaceToolStop => 'إيقاف هذا الأمر';

  @override
  String get workspaceToolWaitingOutput => 'بانتظار المخرجات…';

  @override
  String workspaceToolShowHiddenLines(int count) {
    return 'إظهار $count سطر مخفي';
  }

  @override
  String get workspaceToolApprovalMore => 'خيارات أخرى';

  @override
  String workspaceToolDurationMin(int minutes) {
    return '$minutes د';
  }

  @override
  String workspaceToolDurationMinSec(int minutes, int seconds) {
    return '$minutes د $seconds ث';
  }

  @override
  String workspaceToolCount(int count) {
    return '$count';
  }

  @override
  String workspaceToolMoreFiles(int count) {
    return '+$count';
  }

  @override
  String workspaceToolDurationMs(int ms) {
    return '$ms م.ث';
  }

  @override
  String workspaceToolDurationSec(String sec) {
    return '$sec ث';
  }

  @override
  String get workspaceEnvTitle => 'البيئة';

  @override
  String workspaceEnvEngineUbuntu(String version) {
    return 'Ubuntu $version (PRoot)';
  }

  @override
  String workspaceEnvEngineAlpine(String version) {
    return 'Alpine $version (iSH)';
  }

  @override
  String get workspaceEnvEngineNative => 'Shell النظام';

  @override
  String get workspaceEnvPhaseNotInstalled => 'غير مثبّتة';

  @override
  String get workspaceEnvPhaseDownloading => 'جارٍ التنزيل';

  @override
  String get workspaceEnvPhaseVerifying => 'جارٍ التحقق';

  @override
  String get workspaceEnvPhaseExtracting => 'جارٍ فك الضغط';

  @override
  String get workspaceEnvPhasePatching => 'جارٍ التهيئة';

  @override
  String get workspaceEnvPhaseReady => 'جاهزة';

  @override
  String get workspaceEnvPhaseError => 'خطأ';

  @override
  String get workspaceEnvPhaseNeedsRestart => 'يلزم إعادة التشغيل';

  @override
  String workspaceEnvMetaLine(String version, String arch) {
    return '$version · $arch';
  }

  @override
  String workspaceEnvInstalledAt(String date) {
    return 'ثُبّتت $date';
  }

  @override
  String workspaceEnvDiskUsage(String size) {
    return 'استخدام القرص $size';
  }

  @override
  String workspaceEnvRuntimeReason(String reason) {
    return '$reason';
  }

  @override
  String get workspaceEnvInstall => 'تثبيت';

  @override
  String get workspaceEnvInstallSubtitleAndroid =>
      'اختر Ubuntu أو Alpine أو Debian، أو استورد صورة rootfs محلية.';

  @override
  String get workspaceEnvInstallSubtitleIos => 'مضمّنة، بدون تنزيل';

  @override
  String get workspaceEnvCancel => 'إلغاء';

  @override
  String get workspaceEnvRetry => 'إعادة المحاولة';

  @override
  String get workspaceEnvRepair => 'إصلاح';

  @override
  String get workspaceEnvReset => 'إعادة تعيين';

  @override
  String get workspaceEnvResetConfirmTitle => 'إعادة تعيين البيئة؟';

  @override
  String get workspaceEnvResetConfirmBody =>
      'سيؤدي هذا إلى حذف الحزم المثبّتة ونظام ملفات بيئة العزل.';

  @override
  String get workspaceEnvCheckForUpdate => 'التحقق من وجود تحديث';

  @override
  String get workspaceEnvUpdate => 'تحديث';

  @override
  String workspaceEnvAvailableVersion(String version) {
    return 'الإصدار $version متاح';
  }

  @override
  String get workspaceEnvUpToDate => 'لديك أحدث إصدار';

  @override
  String get workspaceEnvRestartBanner => 'أعد تشغيل Kelivo للإنهاء';

  @override
  String get workspaceEnvDetectingMirrors =>
      'جارٍ البحث عن أسرع المستودعات البديلة…';

  @override
  String workspaceEnvApplyingMirror(String category) {
    return 'جارٍ تطبيق مستودع $category البديل…';
  }

  @override
  String get workspaceEnvMirrorsSection => 'المستودعات البديلة';

  @override
  String get workspaceEnvUseMirror => 'استخدام مستودع بديل';

  @override
  String get workspaceEnvDetect => 'اكتشاف';

  @override
  String get workspaceEnvOfficial => 'الرسمي';

  @override
  String get workspaceEnvMirrorsDisabled =>
      'تُطبّق تغييرات المستودعات البديلة داخل بيئة العزل، ولا تتاح حتى تصبح جاهزة.';

  @override
  String workspaceEnvMirrorsDisabledReason(String reason) {
    return 'تُطبّق تغييرات المستودعات البديلة داخل بيئة العزل، ولا تتاح: $reason';
  }

  @override
  String get workspaceEnvMirrorDetectTitle => 'سرعة المستودعات البديلة';

  @override
  String workspaceEnvMirrorLatency(int ms) {
    return '$ms م.ث';
  }

  @override
  String workspaceEnvMirrorFailed(String reason) {
    return '$reason';
  }

  @override
  String get workspaceEnvErrorUnsupportedAbi =>
      'معمارية هذا الجهاز غير مدعومة.';

  @override
  String get workspaceEnvErrorArchitectureMismatch =>
      'معمارية بيئة العزل المثبّتة لا تطابق هذا التطبيق. أعد تثبيت بيئة العزل للمتابعة. تم الاحتفاظ بملفات بيئة العزل الموجودة.';

  @override
  String get workspaceEnvErrorProotMissing => 'ملف PRoot التنفيذي مفقود.';

  @override
  String get workspaceEnvErrorInsufficientDisk =>
      'لا توجد مساحة تخزين كافية لتثبيت بيئة العزل.';

  @override
  String get workspaceEnvErrorInsufficientDiskHint =>
      'حرّر مساحة أكبر للصورة المختارة وحاول مرة أخرى.';

  @override
  String get workspaceEnvErrorNetwork =>
      'فشل التنزيل. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get workspaceEnvErrorChecksumMismatch =>
      'التنزيل تالف. حاول مرة أخرى.';

  @override
  String get workspaceEnvErrorExtractFailed => 'تعذّر فك ضغط صورة بيئة العزل.';

  @override
  String get workspaceEnvErrorCleanupFailed =>
      'تعذّر إزالة ملفات بيئة العزل القديمة. يُرجى المحاولة مرة أخرى.';

  @override
  String get workspaceEnvCleanupIncomplete =>
      'بيئة العزل جاهزة، لكن تعذّر إزالة بعض الملفات القديمة. ما زالت تشغل مساحة تخزين.';

  @override
  String get workspaceEnvErrorResetFailed =>
      'تعذّر إكمال إعادة تعيين بيئة العزل. يُرجى المحاولة مرة أخرى.';

  @override
  String get workspaceEnvErrorPatchFailed => 'تعذّر إكمال إعداد بيئة العزل.';

  @override
  String get workspaceEnvErrorRepairInterrupted =>
      'توقف إصلاح بيئة العزل. تم الاحتفاظ ببيئة العزل الموجودة. أعد المحاولة لإكمال الإصلاح.';

  @override
  String get workspaceEnvErrorRepairTimeout =>
      'انتهت مهلة إصلاح بيئة العزل. تحقق من اتصال الشبكة وأعد المحاولة. تم الاحتفاظ ببيئة العزل الموجودة.';

  @override
  String get workspaceEnvRepairRestartBanner =>
      'تعذّر التأكد من توقف إصلاح بيئة العزل خلال المهلة. أغلق Kelivo بالكامل وأعد فتحه قبل إعادة المحاولة. تم الاحتفاظ ببيئة العزل الموجودة.';

  @override
  String get workspaceEnvErrorCancelled => 'تم إلغاء التثبيت.';

  @override
  String get workspaceEnvErrorGeneric => 'حدث خطأ أثناء تثبيت بيئة العزل.';

  @override
  String get workspaceEnvChipInstall => 'تثبيت بيئة العزل';

  @override
  String workspaceEnvChipInstalling(int percent) {
    return 'جارٍ التثبيت… $percent %';
  }

  @override
  String get workspaceEnvChipInstallingIndeterminate => 'جارٍ التثبيت…';

  @override
  String get workspaceEnvChipError => 'خطأ في بيئة العزل';

  @override
  String get workspaceEnvChipRestart => 'يلزم إعادة التشغيل';

  @override
  String get workspaceEnvNativeExplanation =>
      'على سطح المكتب، يستخدم Kelivo الـ shell الخاص بنظامك بدلًا من بيئة Linux معزولة.';

  @override
  String workspaceEnvNativeShellPath(String path) {
    return 'Shell: $path';
  }

  @override
  String get workspaceEnvNativeShellApproval =>
      'أداة shell تحتاج موافقة في وضع «طلب الموافقة».';

  @override
  String workspaceEnvDownloadProgress(
    String downloaded,
    String total,
    int percent,
  ) {
    return '$downloaded / $total MB ($percent%)';
  }

  @override
  String get workspaceEnvMirrorsFailed => 'تعذّر العثور على المستودعات البديلة';

  @override
  String get workspaceEnvCategoryApt => 'APT';

  @override
  String get workspaceEnvCategoryApk => 'APK';

  @override
  String get workspaceEnvCategoryPip => 'pip';

  @override
  String get workspaceEnvCategoryNpm => 'npm';

  @override
  String get skillsTitle => 'المهارات';

  @override
  String get skillsTab => 'المهارات';

  @override
  String get skillsSearchHint => 'البحث في المهارات';

  @override
  String get skillsEmptyTitle => 'لا توجد مهارات بعد';

  @override
  String get skillsEmptyBody =>
      'المهارة مجلد يحتوي على ملف SKILL.md. استورد Markdown أو ملف ‎.md أو ‎.zip أو رابط GitHub.';

  @override
  String get skillsEmptyFormat =>
      '---\nname: my-skill\ndescription: What this skill does\n---\n\n# Instructions';

  @override
  String get skillsImport => 'استيراد';

  @override
  String get skillsImportPaste => 'لصق Markdown';

  @override
  String get skillsImportFile => 'من ملف';

  @override
  String get skillsImportGitHub => 'من GitHub';

  @override
  String get skillsImportPasteLabel => 'SKILL.md';

  @override
  String get skillsImportPasteHint => 'الصق SKILL.md مع ترويسة YAML';

  @override
  String get skillsImportGitHubLabel => 'رابط GitHub';

  @override
  String get skillsImportGitHubHint =>
      'github.com/owner/repo أو github.com/owner/repo/tree/ref/path';

  @override
  String get skillsImportConfirm => 'استيراد';

  @override
  String get skillsCancel => 'إلغاء';

  @override
  String get skillsSave => 'حفظ';

  @override
  String skillsUsedCount(int count) {
    return 'استُخدمت $count مرة';
  }

  @override
  String get skillsEnabled => 'مفعّلة';

  @override
  String get skillsBrowseFiles => 'تصفح الملفات';

  @override
  String get skillsEdit => 'تعديل';

  @override
  String get skillsExport => 'تصدير';

  @override
  String get skillsDelete => 'حذف';

  @override
  String get skillsDeleteTitle => 'حذف هذه المهارة؟';

  @override
  String skillsDeleteMessage(String name) {
    return 'حذف $name؟ لا يمكن التراجع عن هذا الإجراء.';
  }

  @override
  String get skillsUseAll => 'استخدام كل المهارات';

  @override
  String get skillsUseAllSubtitle => 'كل مهارة مفعّلة متاحة لهذا المساعد.';

  @override
  String get skillsDisabledHint =>
      'فعّل هذه المهارة من «المهارات» لاستخدامها هنا.';

  @override
  String get skillsOpenPage => 'إدارة المهارات';

  @override
  String get skillsInheritAssistant => 'الوراثة من المساعد';

  @override
  String get skillsInheritAssistantSubtitle =>
      'استخدام نفس مهارات مساعد هذه المحادثة.';

  @override
  String get skillsActiveLabel => 'نشطة';

  @override
  String get skillsSessionTitle => 'مهارات هذه المحادثة';

  @override
  String get skillsEditTitle => 'تعديل المهارة';

  @override
  String get skillsDetailKindLabel => 'مهارة';

  @override
  String get skillsNoEnabled => 'لا توجد مهارات مفعّلة';

  @override
  String get terminalTitle => 'الطرفية';

  @override
  String get terminalOpenInSystem => 'فتح في طرفية النظام';

  @override
  String get terminalHostDirectory => 'مجلد المضيف';

  @override
  String get terminalBindWorkspaceFirst => 'اربط مساحة عمل أولًا';

  @override
  String get terminalNotAvailable => 'غير متاحة';

  @override
  String get terminalRuntimeUnavailable => 'بيئة الطرفية غير جاهزة';

  @override
  String get terminalRename => 'إعادة التسمية';

  @override
  String get terminalClose => 'إغلاق';

  @override
  String get terminalClear => 'مسح';

  @override
  String get terminalCloseSession => 'إغلاق الجلسة';

  @override
  String get terminalCopy => 'نسخ';

  @override
  String get terminalPaste => 'لصق';

  @override
  String get terminalNewSession => 'جلسة جديدة';

  @override
  String get terminalMore => 'المزيد';

  @override
  String get terminalNameLabel => 'الاسم';

  @override
  String get terminalCancel => 'إلغاء';

  @override
  String get terminalSave => 'حفظ';

  @override
  String get workspaceDeskMenuWorkspace => 'مساحة العمل';

  @override
  String get workspaceDeskMenuSkills => 'المهارات';

  @override
  String get workspaceDeskBarTitle => 'مساحة العمل';

  @override
  String get workspaceDeskBarNoWorkspace => 'لا توجد مساحة عمل';

  @override
  String get workspaceDeskBarEmptyHint =>
      'اربط مساحة عمل من شريط الأدوات لتصفح الملفات هنا';

  @override
  String get workspaceDeskBarToggle => 'ملفات مساحة العمل';

  @override
  String get workspaceDeskOpenSystemTerminal => 'فتح في طرفية النظام';

  @override
  String get workspaceDeskReveal => 'إظهار في مدير الملفات';

  @override
  String get workspaceDeskBarClose => 'إغلاق شريط مساحة العمل';

  @override
  String get workspaceEntryBind => 'ربط مساحة عمل';

  @override
  String get workspaceEntryUnbind => 'إلغاء الربط';

  @override
  String get workspaceEntryChange => 'تغيير';

  @override
  String get workspaceEntrySetAssistantDefault => 'تعيين كافتراضي للمساعد';

  @override
  String get workspaceEntryLocked => 'مقفلة';

  @override
  String get workspaceEntryChangeConfirmTitle => 'تغيير مساحة العمل؟';

  @override
  String get workspaceEntryUnbindConfirmTitle => 'إلغاء الربط؟';

  @override
  String get workspaceEntryChangeConfirmBody =>
      'استخدمت هذه المحادثة أدوات مساحة العمل مسبقًا. قد لا تعمل روابط الملفات في الرسائل السابقة بعد الآن.';

  @override
  String get workspaceEntryCwd => 'مجلد العمل';

  @override
  String get workspaceEntryCwdHint => 'نسبةً إلى جذر مساحة العمل';

  @override
  String get workspaceEntryCwdInvalid =>
      'هذا المسار غير صالح أو يخرج من مساحة العمل';

  @override
  String get workspaceEntryCwdMissing => 'هذا المجلد غير موجود';

  @override
  String get workspaceEntryCwdCreate => 'إنشاؤه';

  @override
  String get workspaceEntryFiles => 'الملفات';

  @override
  String get workspaceEntryTerminal => 'الطرفية';

  @override
  String get workspaceEntryOpenSystemTerminal => 'فتح في طرفية النظام';

  @override
  String get workspaceEntryReveal => 'إظهار في مدير الملفات';

  @override
  String get workspaceEntrySessionSkills => 'المهارات';

  @override
  String get workspaceEntryEnvironment => 'البيئة';

  @override
  String get workspaceEntryManage => 'إدارة مساحات العمل';

  @override
  String get workspaceEntryCreate => 'إنشاء مساحة عمل جديدة…';

  @override
  String get workspaceEntryDefaultWorkspace => 'مساحة العمل الافتراضية';

  @override
  String get workspaceEntryDefaultWorkspaceSubtitle =>
      'تستخدم المحادثات الجديدة مساحة العمل هذه. المحادثات الحالية لا تتغير.';

  @override
  String get workspaceEntryDefaultWorkspaceUnset => 'غير مُعيّنة';

  @override
  String get workspaceEntryDefaultWorkspaceAutomaticSubtitle =>
      'أول مساحة عمل تربطها بمحادثة ستُحفظ للمحادثات الجديدة.';

  @override
  String workspaceBindingRememberedDefault(String assistant) {
    return 'تم حفظها كمساحة العمل الافتراضية لـ «$assistant». ستستخدمها المحادثات الجديدة.';
  }

  @override
  String workspaceBindingSuggestDefault(String assistant) {
    return 'استخدام مساحة العمل هذه في المحادثات القادمة مع «$assistant» أيضًا؟';
  }

  @override
  String get workspaceBindingUndoDefault => 'تراجع';

  @override
  String get workspaceBindingUseAsDefault => 'تعيين كافتراضي';

  @override
  String get workspaceEntryNone => 'بلا';

  @override
  String get workspaceEntryStartConversationFirst => 'ابدأ محادثة أولًا';

  @override
  String get workspaceEntryTooltip => 'مساحة العمل';

  @override
  String get workspaceEntryPickerTitle => 'اختر مساحة عمل';

  @override
  String get settingsPageWorkspace => 'مساحة العمل والبيئة';

  @override
  String get settingsPageSkills => 'المهارات';

  @override
  String get commonClose => 'إغلاق';

  @override
  String get terminalCopyAllOutput => 'نسخ كل المخرجات';

  @override
  String get terminalFontDecrease => 'حجم الخط −';

  @override
  String get terminalFontIncrease => 'حجم الخط +';

  @override
  String get terminalCloseSessionConfirmMessage =>
      'هذه الجلسة ما زالت قيد التشغيل. إغلاقها سينهي العملية.';

  @override
  String get terminalCopiedAll => 'تم نسخ كل المخرجات';

  @override
  String get terminalConfirm => 'تأكيد';

  @override
  String terminalExitCode(int code) {
    return 'خروج $code';
  }

  @override
  String get workspaceMgmtNewWorkspace => 'مساحة عمل جديدة';

  @override
  String get workspaceMgmtEmptyHint =>
      'أنشئ مساحة عمل لتجميع ملفات المشروع معًا.';

  @override
  String get workspaceMgmtKindManagedTitle => 'مساحة عمل مُدارة';

  @override
  String get workspaceMgmtKindManagedSubtitle =>
      'مجلد يديره التطبيق، قراءة/كتابة داخل بيئة العزل';

  @override
  String get workspaceMgmtKindLinkedTitle => 'مجلد مرتبط';

  @override
  String get workspaceMgmtKindLinkedSubtitle =>
      'استخدام مجلد على هذا الكمبيوتر';

  @override
  String get workspaceMgmtImportFromFolder => 'استيراد من مجلد';

  @override
  String get workspaceMgmtImportFromFolderSubtitle =>
      'نسخ مجلد إلى مساحة عمل مُدارة جديدة';

  @override
  String get workspaceMgmtKindSection => 'النوع';

  @override
  String get workspaceMgmtCreate => 'إنشاء';

  @override
  String get workspaceMgmtShellApprovalSubtitle => 'السؤال قبل كل أمر';

  @override
  String get workspaceMgmtDefaultCwdRoot => '/';

  @override
  String get workspaceMgmtPickCwdTitle => 'مجلد العمل الافتراضي';

  @override
  String get workspaceMgmtFolderPickerUnavailable =>
      'أداة اختيار المجلدات غير متاحة.';

  @override
  String get workspaceMgmtImportProgressTitle => 'جارٍ استيراد المجلد';

  @override
  String get workspaceMgmtImportProgressPhase => 'جارٍ نسخ الملفات…';

  @override
  String get workspaceMgmtImportFailed => 'تعذّر استيراد هذا المجلد.';

  @override
  String workspaceMgmtImportDone(String name) {
    return 'تم استيراد $name';
  }

  @override
  String get workspaceMgmtLastUsedJustNow => 'الآن';

  @override
  String workspaceMgmtLastUsedMinutesAgo(int n) {
    return 'منذ $n دقيقة';
  }

  @override
  String workspaceMgmtLastUsedHoursAgo(int n) {
    return 'منذ $n ساعة';
  }

  @override
  String workspaceMgmtLastUsedDaysAgo(int n) {
    return 'منذ $n يوم';
  }

  @override
  String workspaceMgmtRowDetail(String kind, String when) {
    return '$kind · آخر استخدام $when';
  }

  @override
  String workspaceMgmtRowDetailNever(String kind) {
    return '$kind · لم تُستخدم أبدًا';
  }

  @override
  String get workspacePreviewBack => 'رجوع';

  @override
  String get workspacePreviewWrap => 'التفاف الأسطر';

  @override
  String get workspacePreviewFontDecrease => 'نص أصغر';

  @override
  String get workspacePreviewFontIncrease => 'نص أكبر';

  @override
  String get workspacePreviewCopy => 'نسخ';

  @override
  String get workspacePreviewRetry => 'إعادة المحاولة';

  @override
  String get workspacePreviewLoadError => 'تعذّر تحميل هذا الملف.';

  @override
  String get workspacePreviewRevealInFinder => 'إظهار في Finder';

  @override
  String get workspacePreviewOpenInSystemApp => 'فتح بتطبيق النظام';

  @override
  String get workspacePreviewOpenInBrowser => 'فتح في المتصفح';

  @override
  String get workspacePreviewTable => 'جدول';

  @override
  String get workspacePreviewPlainLanguage => 'كود';

  @override
  String get workspacePreviewOpen => 'فتح';

  @override
  String get workspacePreviewRevealFailed =>
      'تعذّر إظهار هذا الملف في مدير الملفات.';

  @override
  String get workspacePreviewEmptyTable => 'هذا الجدول فارغ.';

  @override
  String get workspaceFilesNew => 'جديد';

  @override
  String get workspaceFilesFoldersFirst => 'المجلدات أولًا';

  @override
  String get workspaceFilesSelectDirectory => 'اختيار هذا المجلد';

  @override
  String get workspaceFilesEmptyHint =>
      'استخدم «جديد» أو «استيراد» لإضافة ملفات';

  @override
  String get workspaceFilesEmptyAttachments => 'لا توجد مرفقات بعد';

  @override
  String get workspaceFilesEmptyOutputs => 'لم يُنتج المساعد أي ملفات بعد';

  @override
  String get workspaceFilesMoveTo => 'نقل إلى…';

  @override
  String workspaceFilesItemCount(int count) {
    return '$count عنصر';
  }

  @override
  String get skillsImportTooltip => 'استيراد مهارة';

  @override
  String get skillsImportPasteSubtitle => 'الصق SKILL.md مع ترويسة YAML';

  @override
  String get skillsImportFileSubtitle => 'اختر ملف ‎.md أو ‎.zip';

  @override
  String get skillsImportGitHubSubtitle => 'استيراد SKILL.md من مستودع';

  @override
  String get skillsImportResolving => 'جارٍ تحديد المستودع…';

  @override
  String get skillsImportDownloading => 'جارٍ التنزيل…';

  @override
  String get skillsImportExtracting => 'جارٍ فك الضغط…';

  @override
  String get skillsImportInstalling => 'جارٍ التثبيت…';

  @override
  String get skillsImportGitHubRepoLabel => 'رابط المستودع';

  @override
  String get skillsImportGitHubUrlHint =>
      'https://github.com/owner/repo أو owner/repo[/path]';

  @override
  String get skillsImportGitHubHelp =>
      'يُدعم وجود SKILL.md في جذر المستودع أو في مجلد فرعي.';

  @override
  String get skillsEmptyHint =>
      'المهارة هي ملف SKILL.md مع ترويسة. بعد الاستيراد، يمكن للمساعد استخدامها عند الحاجة.';

  @override
  String get skillsMoreActions => 'المزيد';

  @override
  String get skillsSearchClear => 'مسح';

  @override
  String get skillsSessionEmpty =>
      'لا توجد مهارات مفعّلة بعد. فعّل المهارات من المكتبة أولًا.';

  @override
  String get workspaceToolRunning => 'قيد التشغيل';

  @override
  String workspaceToolExitCode(int code) {
    return 'رمز الخروج $code';
  }

  @override
  String get workspaceToolAwaitingApproval => 'بانتظار الموافقة';

  @override
  String get workspaceToolCompleted => 'تم';

  @override
  String workspaceToolLines(int count) {
    return '$count سطر';
  }

  @override
  String workspaceToolItems(int count) {
    return '$count عنصر';
  }

  @override
  String workspaceToolFileMatches(int count) {
    return '$count تطابق';
  }

  @override
  String workspaceToolContentMatches(int count) {
    return '$count تطابق';
  }

  @override
  String get workspaceToolExpand => 'توسيع';

  @override
  String get workspaceToolSectionCommand => 'الأمر';

  @override
  String get workspaceToolSectionPath => 'المسار';

  @override
  String get workspaceToolSectionPattern => 'النمط';

  @override
  String get workspaceToolSectionOutput => 'المخرجات';

  @override
  String get workspaceToolSectionDiff => 'الفروقات';

  @override
  String get workspaceToolSectionError => 'الخطأ';

  @override
  String get workspaceToolSavedOutput => 'تم حفظ المخرجات كاملة';

  @override
  String get workspaceToolApprove => 'سماح';

  @override
  String get workspaceToolDeny => 'رفض';

  @override
  String get workspaceToolCopy => 'نسخ';

  @override
  String get workspaceEnvEngineLocalShell => 'Shell محلي';

  @override
  String get workspaceEnvInstallEnvironment => 'تثبيت البيئة';

  @override
  String get workspaceEnvInstallDescription =>
      'ثبّت بيئة Linux لتشغيل الأدوات داخل بيئة معزولة.';

  @override
  String get workspaceEnvStatusLabel => 'الحالة';

  @override
  String get workspaceEnvStatusInstalled => 'مثبّتة';

  @override
  String get workspaceEnvSizeLabel => 'الحجم';

  @override
  String get workspaceEnvPathLabel => 'المسار';

  @override
  String get workspaceEnvInstalledAtLabel => 'تاريخ التثبيت';

  @override
  String get workspaceEnvArchLabel => 'المعمارية';

  @override
  String workspaceEnvArchVersion(String arch, String version) {
    return '$arch · $version';
  }

  @override
  String get workspaceEnvBrowseSection => 'تصفح';

  @override
  String get workspaceEnvBrowseFiles => 'تصفح نظام الملفات';

  @override
  String get workspaceEnvBrowseFilesDetail =>
      'عرض شجرة المجلدات كاملة داخل بيئة العزل';

  @override
  String get workspaceEnvDetectFastMirrors =>
      'البحث عن أسرع المستودعات البديلة';

  @override
  String get workspaceEnvActionsSection => 'الإجراءات';

  @override
  String get workspaceEnvInfoSection => 'المعلومات';

  @override
  String get workspaceEnvInfoBody =>
      'البيئة هي نظام ملفات جذر Linux تستخدمه بيئة العزل. مساحات العمل مخزّنة بشكل منفصل ولا تُحذف عند إعادة التعيين. الملفات موجودة في rootfs المفكوك على هذا الجهاز.';

  @override
  String get workspaceEnvRepairDetail => 'إعادة التحقق من الملفات وتصحيحها';

  @override
  String get workspaceEnvUpdateCurrent => 'لديك أحدث إصدار';

  @override
  String workspaceEnvUpdateAvailableShort(String version) {
    return 'تحديث متاح: $version';
  }

  @override
  String get workspaceEnvResetConfirmMessage =>
      'سيؤدي هذا إلى حذف بيئة Linux كاملة وأي حزم مثبّتة فيها. ملفات مساحات العمل لا تتأثر.';

  @override
  String get workspaceEnvRestartDoneBanner =>
      'اكتملت إعادة التعيين. أعد تشغيل التطبيق لإكمال التثبيت.';

  @override
  String get workspaceEnvPathCopied => 'تم نسخ المسار';

  @override
  String get workspaceEnvUseMirrorSubtitle =>
      'كتابة المستودع البديل المحدد في بيئة العزل';

  @override
  String get workspaceEnvRegionGlobal => 'عالمي';

  @override
  String get workspaceEnvRegionChina => 'الصين';

  @override
  String get workspaceEnvRegionEurope => 'أوروبا';

  @override
  String get workspaceEnvRegionAsia => 'آسيا';

  @override
  String get workspaceEnvMirrorTimeout => 'انتهت المهلة';

  @override
  String get workspaceEnvSpeedTest => 'اختبار السرعة';

  @override
  String get workspaceEnvApplySuccess => 'تم تطبيق المستودع البديل';

  @override
  String get workspaceEnvApplyFailed => 'تعذّر تطبيق المستودع البديل';

  @override
  String get workspaceEnvRestoreSuccess => 'تمت استعادة المصدر الرسمي';

  @override
  String get workspaceEnvMirrorsTested => 'تم تطبيق أسرع المستودعات البديلة';

  @override
  String get workspaceEnvRelativeJustNow => 'الآن';

  @override
  String workspaceEnvRelativeMinutesAgo(int count) {
    return 'منذ $count د';
  }

  @override
  String workspaceEnvRelativeHoursAgo(int count) {
    return 'منذ $count س';
  }

  @override
  String workspaceEnvRelativeDaysAgo(int count) {
    return 'منذ $count ي';
  }

  @override
  String workspaceEnvDownloadLine(
    String downloaded,
    String total,
    String phase,
  ) {
    return '$downloaded / $total · $phase';
  }

  @override
  String get workspaceEnvNativeUnsandboxed =>
      'تعمل الأوامر على هذا الكمبيوتر بدون بيئة معزولة وتحتاج موافقة ما لم يكن لهذه المحادثة وصول كامل.';

  @override
  String get workspaceEnvRootfsTitle => '/';

  @override
  String get workspaceEnvBrowserUnavailable =>
      'نظام ملفات بيئة العزل غير متاح.';

  @override
  String get workspaceEnvMirrorNameOfficial => 'الرسمي';

  @override
  String get workspaceEnvMirrorNameOfficialCdn => 'CDN الرسمي';

  @override
  String get workspaceEnvMirrorNameOfficialPypi => 'PyPI الرسمي';

  @override
  String get workspaceEnvMirrorNameOfficialNpm => 'npm الرسمي';

  @override
  String get workspaceEnvMirrorNameTuna => 'Tsinghua TUNA';

  @override
  String get workspaceEnvMirrorNameAlibaba => 'Alibaba';

  @override
  String get workspaceEnvMirrorNameUstc => 'USTC';

  @override
  String get workspaceEnvMirrorNameHuawei => 'Huawei';

  @override
  String get workspaceEnvMirrorNameTencent => 'Tencent';

  @override
  String get workspaceEnvMirrorNameNetease => 'NetEase';

  @override
  String get workspaceEnvMirrorNameLeaseweb => 'LEASEWEB UK';

  @override
  String get workspaceEnvMirrorNameRwth => 'RWTH Germany';

  @override
  String get workspaceEnvMirrorNameJaist => 'JAIST Japan';

  @override
  String get workspaceEnvMirrorNameKakao => 'Kakao Korea';

  @override
  String get workspaceEnvMirrorNameNpmmirror => 'npmmirror';

  @override
  String workspaceEnvSelectionNamed(String name, String region) {
    return '$name · $region';
  }

  @override
  String get workspaceFilesEmptyPickerHint =>
      'استخدم «مجلد جديد» لإضافة مجلد فرعي';

  @override
  String get skillsDetailBodyEmpty => 'لا يوجد محتوى للمهارة بعد';

  @override
  String skillsDetailBodyTooLarge(String size) {
    return 'هذا الملف كبير جدًا للمعاينة ($size).';
  }

  @override
  String get workspaceEnvSizeTimeout => 'انتهت المهلة';

  @override
  String get workspaceEnvInfoCopied => 'تم نسخ معلومات البيئة';

  @override
  String get workspacePreviewEmptyFile => 'هذا الملف فارغ';

  @override
  String get workspacePreviewEmptyHint => 'لا يوجد شيء للمعاينة.';

  @override
  String get workspacePreviewRevealInExplorer => 'إظهار في مستكشف الملفات';

  @override
  String get workspacePreviewRevealInFileManager => 'إظهار في الملفات';

  @override
  String workspaceBindingSetAssistantDefault(String assistant) {
    return 'تعيين كمساحة العمل الافتراضية لـ «$assistant»';
  }

  @override
  String get storageSpaceCategoryWorkspaceFiles => 'ملفات مساحات العمل';

  @override
  String get storageSpaceCategoryWorkspaceFilesHint =>
      'الملفات المخزّنة في مساحات العمل المُدارة.';

  @override
  String get storageSpaceCategorySandboxEnvironment => 'بيئة العزل';

  @override
  String get storageSpaceCategorySandboxEnvironmentHint =>
      'تثبيت بيئة العزل ونظام الملفات الجذر.';

  @override
  String get storageSpaceCategorySkills => 'المهارات';

  @override
  String get storageSpaceCategorySkillsHint => 'ملفات المهارات المثبّتة.';

  @override
  String get storageSpaceCategorySessionFiles => 'ملفات المحادثات';

  @override
  String get storageSpaceCategorySessionFilesHint =>
      'مرفقات ومخرجات محادثات مساحات العمل. مرفوعات المحادثات العادية مدرجة في «الصور» و«الملفات».';

  @override
  String get storageSpaceManageSkills => 'إدارة المهارات';

  @override
  String get storageSessionFilesCleanOrphans =>
      'تنظيف المجلدات الفارغة واليتيمة';

  @override
  String storageSessionFilesCleanOrphansHint(String size) {
    return 'إزالة مجلدات المحادثات الفارغة والمجلدات التي ليس لها محادثة أو مراجع متبقية. الملفات اليتيمة تشغل $size.';
  }

  @override
  String get workspaceDesktopFolderPath => 'مسار المجلد';

  @override
  String get workspaceDesktopFolderMissing =>
      'اختر مجلدًا موجودًا أو أدخل مساره المطلق.';

  @override
  String get workspaceDesktopManagedHint =>
      'ينشئ Kelivo مجلدًا لهذا المشروع ويديره.';

  @override
  String get workspaceDesktopHostHint =>
      'الملفات والأوامر تستخدم هذا الكمبيوتر.';

  @override
  String get workspaceDesktopSearch => 'البحث في مساحات العمل';

  @override
  String get workspaceDesktopNoResults => 'لا توجد مساحات عمل مطابقة';

  @override
  String get workspaceEnvDependencies => 'إعدادات البيئة الجاهزة';

  @override
  String get workspaceEnvDependenciesDetail =>
      'ثبّت الأدوات في بيئة العزل المشتركة. يمكن لكل مساحات العمل استخدامها.';

  @override
  String get workspaceEnvDependencyPython => 'Python وpip والبيئات الافتراضية';

  @override
  String get workspaceEnvDependencyNode => 'Node.js وnpm';

  @override
  String get workspaceEnvDependencyGit => 'استنساخ المستودعات وإدارة الإصدارات';

  @override
  String get workspaceEnvDependencySsh => 'SSH وSCP وSFTP وإنشاء المفاتيح';

  @override
  String get workspaceEnvDependencyNetwork => 'أدوات الشبكة';

  @override
  String get workspaceEnvDependencyArchive => 'أدوات الأرشفة';

  @override
  String get workspaceEnvDependencyInstalled => 'مثبّتة';

  @override
  String get workspaceEnvDependencyUnknown => 'لم يتم الفحص';

  @override
  String get workspaceEnvDependencyChecking => 'جارٍ فحص الأدوات…';

  @override
  String get workspaceEnvDependencyInstalling => 'جارٍ التثبيت…';

  @override
  String get workspaceEnvDependencyCheckFailed =>
      'تعذّر فحص الأدوات. اضغط تحديث للمحاولة مرة أخرى.';

  @override
  String get workspaceEnvDependencyInstallFailed =>
      'لم يكتمل التثبيت. راجع السجل أو غيّر مصدر الحزم، ثم أعد المحاولة.';

  @override
  String get workspaceEnvDependencyLog => 'سجل التثبيت';

  @override
  String get workspaceEnvDependencyRefresh => 'تحديث حالة الأدوات';

  @override
  String get workspaceEnvDependencyReadyFirst =>
      'ثبّت بيئة العزل أولًا لإضافة هذه الأدوات.';

  @override
  String get workspaceEnvDependencySources => 'مصادر الحزم';

  @override
  String get workspaceEnvDependencySourcesDetail =>
      'يستخدم التثبيت مصدر apt/apk المختار. مصادر pip وnpm تنطبق على الحزم التي تثبّتها لاحقًا.';

  @override
  String get workspaceEnvDownloadSource => 'مصدر تنزيل بيئة العزل';

  @override
  String get workspaceEnvDownloadAutomatic => 'اختيار الأسرع تلقائيًا';

  @override
  String get workspaceEnvDownloadAutomaticDetail =>
      'اختبار المصدر الرسمي والمستودعات البديلة المضمّنة قبل التنزيل.';

  @override
  String get workspaceEnvDownloadCustom => 'رابط مخصص';

  @override
  String get workspaceEnvDownloadCustomHint =>
      'https://example.com/ubuntu-base/releases/24.04/release/';

  @override
  String get workspaceEnvDownloadCustomDetail =>
      'أدخل مجلد الإصدار أو رابط الأرشيف الكامل. يجب أن يطابق الأرشيف النظام والإصدار ومعمارية الجهاز المختارة.';

  @override
  String get workspaceEnvDownloadInvalidUrl =>
      'أدخل رابط HTTP أو HTTPS صالحًا.';

  @override
  String get workspaceEnvDownloadVerified =>
      'يتم التحقق من التنزيلات مقابل SHA-256 الرسمي للصورة المختارة. مصادر الحزم تُعدّ بشكل منفصل.';

  @override
  String get workspaceEnvDownloadStart => 'التنزيل والتثبيت';

  @override
  String get workspaceEnvDownloadSave => 'حفظ المصدر';

  @override
  String get workspaceToolsTitle => 'الأدوات';

  @override
  String get workspaceToolsDescription =>
      'اختر الأدوات التي يمكن للمحادثات استخدامها في مساحة العمل هذه. تُحفظ التغييرات تلقائيًا.';

  @override
  String get workspaceToolHelpShell => 'تشغيل الأوامر في بيئة مساحة العمل.';

  @override
  String get workspaceToolHelpRead => 'قراءة الملفات مع أرقام الأسطر والتصفح.';

  @override
  String get workspaceToolHelpViewImage =>
      'السماح للنموذج بفحص صور مساحة العمل أو الصور في روابط عامة.';

  @override
  String get workspaceToolHelpWrite => 'إنشاء ملفات أو استبدال محتواها.';

  @override
  String get workspaceToolHelpEdit => 'استبدال نص محدد في ملف موجود.';

  @override
  String get workspaceToolHelpList => 'تصفح المجلدات ومحتوياتها.';

  @override
  String get workspaceToolHelpGlob =>
      'البحث عن الملفات حسب نمط الاسم أو المسار.';

  @override
  String get workspaceToolHelpGrep => 'البحث عن نص داخل الملفات.';

  @override
  String get workspaceEnvVariablesTitle => 'متغيرات البيئة';

  @override
  String get workspaceEnvVariablesEntryDetail =>
      'متغيرات للأوامر، مع التحكم في خصوصية المخرجات';

  @override
  String get workspaceEnvVariablesEmpty =>
      'لا توجد متغيرات بعد. أضف مفاتيح API أو إعدادات أخرى لأدواتك.';

  @override
  String get workspaceEnvVariablesScope =>
      'مشتركة بين كل مساحات العمل. تنطبق التغييرات على أوامر الوكيل الجديدة وجلسات الطرفية الجديدة داخل التطبيق؛ أعد فتح الجلسات الحالية لتطبيقها. طرفيات النظام الخارجية تحتفظ ببيئتها الخاصة.';

  @override
  String get workspaceEnvPrivacyMode => 'وضع الخصوصية';

  @override
  String get workspaceEnvPrivacyDetail =>
      'يمكن للأوامر استخدام القيم الحقيقية. قبل إرسال مخرجات أدوات مساحة العمل إلى النموذج، تُستبدل القيم المطابقة التي لا يقل طولها عن 5 أحرف بـ [REDACTED]. تبقى السجلات المحلية دون تغيير. القيم الأقصر لا تُخفى، لتجنب استبدال الخيارات والأرقام الشائعة.';

  @override
  String get workspaceEnvVariableAdd => 'إضافة متغير';

  @override
  String get workspaceEnvVariableEdit => 'تعديل المتغير';

  @override
  String get workspaceEnvVariableName => 'الاسم';

  @override
  String get workspaceEnvVariableValue => 'القيمة';

  @override
  String get workspaceEnvVariableNote => 'ملاحظة (اختياري)';

  @override
  String get workspaceEnvVariableNameHint =>
      'استخدم الأحرف والأرقام والشرطة السفلية؛ ولا تبدأ برقم. الأسماء حساسة لحالة الأحرف. أشر إلى المتغيرات في الأوامر بـ \$NAME.';

  @override
  String get workspaceEnvVariableInvalidName => 'أدخل اسم متغير صالحًا.';

  @override
  String get workspaceEnvVariableInvalidValue =>
      'أدخل قيمة غير فارغة بدون أحرف NUL.';

  @override
  String get workspaceEnvVariableDuplicate => 'يوجد متغير بهذا الاسم مسبقًا.';

  @override
  String get workspaceEnvVariablesSaveFailed =>
      'تعذّر حفظ إعدادات البيئة. يُرجى المحاولة مرة أخرى.';

  @override
  String get incomingShareTitle => 'محتوى مُشارَك';

  @override
  String get incomingShareReplaceDraft =>
      'يوجد محتوى غير مرسل في حقل الإدخال. هل تريد استبداله بالمحتوى المُشارَك في محادثة جديدة؟';

  @override
  String get incomingShareFailed =>
      'تعذّر استيراد بعض المحتوى المُشارَك. تحقق من صلاحية الوصول إلى الملفات والمساحة المتاحة. يمكن مشاركة حتى 32 ملفًا دفعة واحدة.';

  @override
  String get incomingShareImporting => 'جارٍ الاستيراد';

  @override
  String get incomingShareMoveTo => 'نقل إلى…';

  @override
  String get incomingShareNewChat => 'محادثة جديدة';

  @override
  String get incomingShareMoveHint =>
      'انقل هذه المسودة ومرفقاتها إلى محادثة أخرى. لن يُرسل شيء تلقائيًا.';

  @override
  String get incomingShareNoConversations => 'لا توجد محادثات مطابقة';

  @override
  String get chatInputBarRemoveAttachment => 'إزالة المرفق';

  @override
  String get incomingShareMoveFailed =>
      'تعذّر التبديل بين المحادثات. تم الاحتفاظ بمسودتك.';

  @override
  String attachmentEncodingUnrecognized(String name) {
    return 'تعذّر التعرف على ترميز نص «$name». احفظه بترميز UTF-8 وأرسله مرة أخرى.';
  }

  @override
  String get attachmentEncodingUnrecognizedShort => 'ترميز غير معروف';

  @override
  String attachmentNotText(String name) {
    return '«$name» ليس ملفًا نصيًا، لذا لا يمكن استخدامه هنا.';
  }

  @override
  String get attachmentNotTextShort => 'ليس ملفًا نصيًا';

  @override
  String attachmentTruncatedNotice(int count) {
    return 'هذا الملف كبير جدًا، لذا قُرئ أول $count حرف فقط. قسّمه وأرسله مرة أخرى إذا احتجت الباقي.';
  }

  @override
  String get attachmentTruncatedCard => 'سيُرسل الجزء الأول فقط';

  @override
  String attachmentDocumentTooLarge(String name) {
    return '«$name» كبير جدًا لقراءته في محادثة عادية.';
  }

  @override
  String get attachmentDocumentTooLargeShort => 'الملف كبير جدًا';

  @override
  String attachmentRequiresWorkspace(String name) {
    return 'لاستخدام «$name»، اربط مساحة عمل وفعّل أدوات الملفات، أو انقل هذه المسودة إلى محادثة لها مساحة عمل. لا يمكن قراءة هذا الملف مباشرة في محادثة عادية.';
  }

  @override
  String get storageSessionFilesUnlinked => 'محادثة غير مرتبطة';

  @override
  String get workspaceExternalMount => 'تركيب مجلد خارجي';

  @override
  String get workspaceExternalMountSubtitle =>
      'تُركّب المجلدات المختارة في ‎/mounts/<name> وتُشارك بين مساحات العمل. يمكن لأدوات الذكاء الاصطناعي وShell ومتصفح الملفات الوصول إليها. حتى 10 مجلدات.';

  @override
  String get workspaceExternalStorageTitle => 'السماح بالوصول إلى الملفات';

  @override
  String get workspaceExternalStorageMessage =>
      'لقراءة المجلدات الخارجية والكتابة فيها من مساحة العمل وShell، اسمح لـ Kelivo بإدارة الملفات من إعدادات Android. على Android 11 أو أحدث، فعّل «الوصول إلى كل الملفات». ثم اختر مجلدًا على الجهاز لتركيبه.';

  @override
  String get workspaceExternalGrantAccess => 'منح الوصول';

  @override
  String get workspaceExternalLocalOnly =>
      'يمكن لـ Android تركيب المجلدات الموجودة على الجهاز فقط. مزوّد المستندات هذا لا يتيح مجلدًا محليًا لـ Shell.';

  @override
  String get workspaceExternalUnavailable =>
      'المجلد الخارجي غير متاح. تحقق من اتصال وحدة التخزين والأذونات، ثم اختر المجلد مرة أخرى لاستعادة الوصول.';

  @override
  String get workspaceExternalReconnect => 'اختيار المجلد مرة أخرى';

  @override
  String get workspaceMountAdd => 'إضافة مجلد';

  @override
  String get workspaceMountEdit => 'تعديل التركيب';

  @override
  String get workspaceMountEmpty => 'لا توجد مجلدات مركّبة';

  @override
  String get workspaceMountReadOnly => 'للقراءة فقط';

  @override
  String get workspaceMountReadWrite => 'قراءة وكتابة';

  @override
  String get workspaceMountAllowWrite => 'السماح بالكتابة';

  @override
  String get workspaceMountPermissionsHint =>
      'أدوات الملفات للذكاء الاصطناعي ومتصفح الملفات تلتزم بهذا الإعداد. حماية Shell تغطي أوامر الملفات الشائعة؛ وقد تتجاوزها السكربتات العشوائية. حفظ تغييرات التركيب يوقف الأوامر وجلسات الطرفية قيد التشغيل.';

  @override
  String get workspaceMountBrowse => 'تصفح الملفات';

  @override
  String get workspaceMountUnmount => 'إلغاء التركيب';

  @override
  String get workspaceMountUnmountMessage =>
      'إزالة هذا التركيب؟ سيتم الاحتفاظ بالمجلد الأصلي وملفاته.';

  @override
  String get workspaceMountInactive => 'غير متاح — اختر المجلد مرة أخرى';

  @override
  String get workspaceMountInvalidName =>
      'استخدم اسمًا لا يتجاوز 64 حرفًا بدون شرطات مائلة أو نقطتين أو أحرف تحكم. لا تستخدم . أو ..';

  @override
  String get workspaceMountDuplicate => 'يوجد تركيب بهذا الاسم مسبقًا.';

  @override
  String get workspaceMountLimit =>
      'يمكن تركيب 10 مجلدات كحد أقصى. أزل تركيبًا قبل إضافة آخر.';

  @override
  String get workspaceMountOverlap =>
      'هذا المجلد يتداخل مع تركيب موجود. اختر مجلدًا مختلفًا لتبقى الأذونات واضحة.';

  @override
  String get workspaceMountTargetOccupied =>
      'يحتوي هدف تركيب تحت ‎/mounts على ملفات محلية مسبقًا. اختر اسم تركيب مختلفًا أو انقل تلك الملفات أولًا. لم تُحذف أي ملفات.';

  @override
  String get workspaceEnvSystemImage => 'صورة النظام';

  @override
  String get workspaceEnvDistribution => 'التوزيعة';

  @override
  String get workspaceEnvSystemVersion => 'الإصدار';

  @override
  String get workspaceEnvLocalImage => 'صورة محلية';

  @override
  String get workspaceEnvChooseImage => 'اختيار أرشيف rootfs';

  @override
  String get workspaceEnvLocalImageHint =>
      'استورد أرشيف نظام ملفات جذر (‎.tar.gz أو ‎.tar.xz أو ‎.tar)، وليس ملف ISO أو صورة قرص. يجب أن يطابق معمارية معالج هذا الجهاز ويحتوي على ‎/bin/sh. يُكتشف النظام والإصدار بعد فك الضغط.';

  @override
  String get workspaceEnvImportImage => 'استيراد صورة';

  @override
  String get workspaceEnvInvalidImage =>
      'اختر أرشيف rootfs صالحًا لهذا الجهاز. يجب أن يحتوي على ‎/bin/sh قابل للتنفيذ بمعمارية المعالج المطابقة.';

  @override
  String get workspaceEnvReplaceSystem => 'استبدال النظام';

  @override
  String get workspaceEnvReplaceSystemHint =>
      'سيستبدل هذا الحزم والملفات المثبّتة داخل البيئة الحالية ويوقف أوامرها وجلسات الطرفية. تُحفظ مساحات العمل وملفات المحادثات والمجلدات الخارجية. إذا فشل تحضير الصورة الجديدة، تُحفظ البيئة الحالية.';

  @override
  String get workspaceEnvProotOptions => 'خيارات PRoot';

  @override
  String get workspaceEnvShellPath => 'مسار Shell';

  @override
  String get workspaceEnvShellAutomatic => 'تلقائي';

  @override
  String get workspaceEnvShellHint =>
      'اتركه فارغًا لاستخدام ‎/bin/bash إن توفر، وإلا ‎/bin/sh. يجب أن يستخدم الـ shell المخصص مسارًا مطلقًا داخل البيئة.';

  @override
  String get workspaceEnvProotArguments => 'وسائط PRoot إضافية';

  @override
  String get workspaceEnvProotArgumentsHint =>
      'وسيط واحد في كل سطر، بدون علامات اقتباس shell. مثلًا، ضع ‎-k و5.10.0 في سطرين منفصلين، أو استخدم ‎--kernel-release=5.10.0. تنطبق التغييرات على الأوامر وجلسات الطرفية الجديدة.';

  @override
  String get workspaceEnvProotInvalid =>
      'أدخل مسار shell مطلقًا صالحًا ووسيط PRoot واحدًا في كل سطر.';

  @override
  String get workspaceFileMissing => 'الملف لم يعد موجودًا';

  @override
  String get workspaceFilePreviewUnavailable => 'المعاينة غير متاحة';

  @override
  String get workspaceToolRelatedFiles => 'الملفات ذات الصلة';

  @override
  String get workspaceToolFilesTruncated => 'بعض الملفات فقط معروضة.';

  @override
  String get displaySettingsPageShowProducedFilesTitle =>
      'إظهار الملفات أسفل الردود';

  @override
  String get displaySettingsPageShowProducedFilesSubtitle =>
      'إظهار الملفات التي أنشأتها الأدوات أو عدّلتها أسفل الردود.';

  @override
  String get defaultModelPagePerChatModelTitle => 'نموذج لكل محادثة';

  @override
  String get defaultModelPagePerChatModelSubtitle =>
      'مفعّل: اختيار نموذج في محادثة ينطبق على تلك المحادثة فقط. معطّل: يصبح نموذج المساعد الحالي، فتتبعه كل المحادثات التي تستخدم ذلك المساعد.';

  @override
  String get googleFontsTitle => 'خطوط Google';

  @override
  String get googleFontsRefresh => 'تحديث قائمة الخطوط';

  @override
  String get googleFontsSearchHint => 'البحث في الخطوط أو اللغات';

  @override
  String get googleFontsHint =>
      'نزّل خطًا عاديًا لمعاينته وتطبيقه. الخطوط المثبّتة تعمل دون اتصال. الكتالوج: Expo Google Fonts؛ التنزيلات: Google Fonts.';

  @override
  String get googleFontsNoResults => 'لا توجد خطوط مطابقة';

  @override
  String get googleFontsFailed =>
      'تعذّر تحميل الخط أو تنزيله أو تطبيقه. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get googleFontsDownloading => 'جارٍ تنزيل الخط…';

  @override
  String get googleFontsPreview =>
      'نص تجريبي للخط أبجد هوز 0123456789 · The quick brown fox';

  @override
  String get googleFontsLicense => 'ترخيص الخط';

  @override
  String get assistantEditLocationPermissionSettingsMessage =>
      'إذن الموقع محظور. اسمح بالوصول إلى الموقع من إعدادات النظام، ثم فعّل هذه الأداة مرة أخرى.';

  @override
  String get healthDataSettingsCategoryReproductive => 'الصحة الإنجابية';

  @override
  String get healthDataSettingsTypeMenstrualFlowTitle => 'الدورة الشهرية';

  @override
  String get healthDataSettingsTypeMenstrualFlowSubtitle =>
      'تدفق الدورة المسجّل وبدايات الدورات خلال آخر 90 يومًا';

  @override
  String get assistantEditGradientBackgroundTitle => 'خلفية متدرجة';

  @override
  String get assistantEditGradientStaticTitle => 'الوضع الثابت';

  @override
  String get assistantEditGradientStaticDescription =>
      'يوفر الطاقة أثناء المحادثات الطويلة والتدفق.';

  @override
  String get assistantEditGradientHorizontal => 'الموضع الأفقي';

  @override
  String get assistantEditGradientVertical => 'الموضع العمودي';

  @override
  String get assistantEditGradientPreview => 'معاينة';

  @override
  String get assistantEditGradientNextFrame => 'إطار آخر';

  @override
  String get backgroundSettingsTitle => 'مهام الخلفية';

  @override
  String get backgroundTaskTitle => 'مهمة Kelivo';

  @override
  String get backgroundCompleted => 'اكتمل التوليد';

  @override
  String get backgroundFailed => 'فشل التوليد. افتح المحادثة للتفاصيل.';

  @override
  String get backgroundCancelled => 'تم إلغاء التوليد';

  @override
  String get backgroundInterrupted =>
      'توقف التوليد في الخلفية. افتح المحادثة للمتابعة.';

  @override
  String get backgroundRequesting => 'جارٍ الاتصال';

  @override
  String get backgroundGenerating => 'جارٍ توليد الرد';

  @override
  String get backgroundThinking => 'يفكّر';

  @override
  String get backgroundToolRunning => 'جارٍ تشغيل أداة';

  @override
  String get backgroundRetrying => 'بانتظار إعادة المحاولة';

  @override
  String get backgroundWorking => 'جارٍ العمل';

  @override
  String get backgroundTasks => 'المهام';

  @override
  String get backgroundStopTasks => 'إيقاف المهام';

  @override
  String get backgroundOpenChat => 'فتح المحادثة';

  @override
  String get backgroundAndroidEnabled => 'التوليد في الخلفية';

  @override
  String get backgroundAndroidEnabledDetail =>
      'إبقاء المهام الحالية قيد التشغيل عند القفل أو في الخلفية أو عند إزالتها من التطبيقات الأخيرة. يلزم إشعار نظام أثناء تشغيل المهام.';

  @override
  String get backgroundIosEnabled => 'التشغيل المعزّز في الخلفية';

  @override
  String get backgroundIosEnabledDetail =>
      'طلب وقت لإنهاء المهام الحالية. فعّل الموقع أو الصوت الصامت بشكل منفصل لدعم إضافي في الخلفية.';

  @override
  String get backgroundNotifications => 'إشعارات المهام';

  @override
  String get backgroundNotificationsDetail =>
      'الإشعار عند اكتمال مهمة أو فشلها خارج المحادثة التي تعرضها. لا يتحكم في الإشعار الدائم الذي يتطلبه Android.';

  @override
  String get backgroundPrivacy => 'خصوصية حالة المهام';

  @override
  String get backgroundPrivacyDetail =>
      'إخفاء عناوين المحادثات وتفاصيل الأدوات في الإشعارات والحالة المباشرة. تُعرض فقط حالة عامة وعدد المهام والوقت المنقضي.';

  @override
  String get backgroundLiveActivities => 'الأنشطة المباشرة';

  @override
  String get backgroundLiveActivitiesDetail =>
      'عرض المهام الحالية على شاشة القفل والجزيرة الديناميكية. التوفر والظهور يعتمدان على النظام.';

  @override
  String get backgroundOverlay => 'حالة المهام العائمة';

  @override
  String get backgroundOverlayDetail =>
      'عرض كبسولة مهام قابلة للسحب فوق التطبيقات الأخرى. اضغطها لفتح المحادثة؛ وإغلاقها يُخفي الكبسولة فقط.';

  @override
  String get backgroundLiveUpdates => 'التحديثات المباشرة';

  @override
  String get backgroundLiveUpdatesDetail =>
      'استخدام التحديثات المباشرة في Android 16 على الأجهزة المدعومة. الإشعار المُرقّى له أولوية على الكبسولة العائمة.';

  @override
  String get backgroundLocation => 'التشغيل بمساعدة الموقع';

  @override
  String get backgroundLocationDetail =>
      'استخدام تحديثات موقع تقريبية أثناء مهام الخلفية. لا تُخزن الإحداثيات ولا تُرسل إلى خدمات الذكاء الاصطناعي. يتطلب التشغيل المعزّز في الخلفية وإذن الموقع.';

  @override
  String get backgroundSilentAudio => 'إبقاء التشغيل بصوت صامت';

  @override
  String get backgroundSilentAudioDetail =>
      'تشغيل صوت صامت أثناء تشغيل مهام الخلفية. يتوقف عند التسجيل وتشغيل الكلام. يتطلب التشغيل المعزّز في الخلفية؛ ولا يلزم إذن الميكروفون.';

  @override
  String get backgroundSpeech => 'القراءة الصوتية في الخلفية';

  @override
  String get backgroundSpeechDetail =>
      'متابعة القراءة الصوتية من النظام والشبكة عند القفل أو في الخلفية. عند التعطيل، يتوقف الكلام عند الانتقال إلى الخلفية.';

  @override
  String get backgroundFinishVisibility => 'مدة عرض حالة الاكتمال';

  @override
  String get backgroundFinishImmediately => 'إخفاء فوري';

  @override
  String get backgroundFinishOneMinute => 'دقيقة واحدة';

  @override
  String get backgroundFinishFiveMinutes => '5 دقائق';

  @override
  String get backgroundFinishUntilForeground => 'حتى العودة إلى التطبيق';

  @override
  String get backgroundFinishVisibilityDetail =>
      'ينطبق على كبسولة Android وبطاقة الاكتمال على شاشة قفل iOS. العودة إلى التطبيق تمسح حالة الاكتمال؛ والحد الأقصى 15 دقيقة. الإلغاء يُخفيها فورًا.';

  @override
  String get backgroundOverlayIcon => 'الأيقونة العائمة';

  @override
  String get backgroundIconDefault => 'أيقونة Kelivo';

  @override
  String get backgroundIconImage => 'اختيار صورة';

  @override
  String get backgroundIconEmoji => 'اختيار رمز تعبيري';

  @override
  String get backgroundPermissionsTitle => 'الأذونات وإعدادات النظام';

  @override
  String get backgroundNotificationsPermission => 'إذن الإشعارات';

  @override
  String get backgroundBatteryOptimization => 'تحسين البطارية';

  @override
  String get backgroundBatteryOptimizationDetail =>
      'السماح باستخدام غير مقيد للبطارية لعمل أكثر موثوقية في الخلفية.';

  @override
  String get backgroundAutostart => 'التشغيل التلقائي والاستخدام في الخلفية';

  @override
  String get backgroundAutostartDetail =>
      'تحقق يدويًا من قيود التشغيل التلقائي والخلفية في جهازك. لا يوفر Android طريقة موثوقة للاستعلام عن أذونات إعدادات الشركات المصنّعة هذه.';

  @override
  String get backgroundLocationPermission => 'إذن الموقع';

  @override
  String get backgroundLocationAlways => 'السماح بالموقع في الخلفية';

  @override
  String get backgroundLocationAlwaysDetail =>
      'يمكنك منح الوصول «دائمًا» للموقع في الخلفية. يُطلب الإذن فقط عند اختيارك هذا الإجراء.';

  @override
  String get backgroundSystemSettings => 'إعدادات التطبيق في النظام';

  @override
  String get backgroundPermissionGranted => 'مسموح';

  @override
  String get backgroundPermissionDenied => 'غير مسموح';

  @override
  String get backgroundPermissionLimited => 'أثناء استخدام التطبيق';

  @override
  String get backgroundPermissionUnknown => 'تحقق يدويًا';

  @override
  String get backgroundPermissionNotDetermined => 'لم يُطلب';

  @override
  String get backgroundRuntimeTitle => 'الحالة الحالية';

  @override
  String get backgroundRuntimeActive => 'قيد التشغيل';

  @override
  String get backgroundRuntimeIdle => 'غير نشط';

  @override
  String get backgroundLocationActive => 'الموقع في الخلفية';

  @override
  String get backgroundAudioActive => 'صوت صامت';

  @override
  String get backgroundActivityActive => 'نشاط مباشر';

  @override
  String get backgroundOverlayActive => 'نافذة عائمة';

  @override
  String get backgroundLastError => 'آخر انقطاع أو خطأ';

  @override
  String get backgroundNoError => 'لم يُسجّل شيء';

  @override
  String get backgroundUnsupported =>
      'غير متاح على هذا الجهاز أو معطّل في إعدادات النظام';

  @override
  String get backgroundIosLimit =>
      'يتحكم iOS في التشغيل في الخلفية. الأنشطة المباشرة وحدها لا تُبقي التطبيق يعمل. الإغلاق الإجباري قد يوقف التوليد ويؤخر إزالة الحالة المباشرة حتى يُفتح التطبيق مرة أخرى.';

  @override
  String get backgroundAndroidLimit =>
      'تحقق من إعدادات الإشعارات والبطارية وإعدادات الخلفية الخاصة بالشركة المصنّعة إذا توقفت المهام. الإيقاف الإجباري وإنهاء النظام للعملية ما زالا قادرين على مقاطعة التوليد.';

  @override
  String get backgroundStale => 'لم تتحدث الحالة. افتح التطبيق للتحقق.';

  @override
  String get backgroundIconError =>
      'تعذّر استيراد هذه الصورة. يُرجى اختيار صورة أخرى.';

  @override
  String get backgroundNotificationChannels => 'قنوات الإشعارات';

  @override
  String get backgroundCompletionChannel => 'قناة إشعارات الاكتمال';

  @override
  String get backgroundOngoingChannel => 'قناة إشعارات المهام الجارية';

  @override
  String get backgroundOverlayAppearance => 'مظهر النافذة العائمة';

  @override
  String get backgroundOverlayAppearanceDetail =>
      'الحجم والصورة وحلقة التقدم والمحتوى الظاهر';

  @override
  String get backgroundOverlayPreviewHint =>
      'اسحب للتحريك · اضغط لفتح المحادثة · اضغط مطولًا للإخفاء';

  @override
  String get backgroundOverlayCard => 'بطاقة';

  @override
  String get backgroundOverlayCircle => 'أيقونة دائرية';

  @override
  String get backgroundOverlaySize => 'الحجم والشكل';

  @override
  String get backgroundOverlayWidth => 'العرض';

  @override
  String get backgroundOverlayHeight => 'الارتفاع';

  @override
  String get backgroundOverlayCornerRadius => 'استدارة الزوايا';

  @override
  String get backgroundOverlayIconSize => 'حجم الأيقونة';

  @override
  String get backgroundOverlayProgressSize => 'قطر حلقة التقدم';

  @override
  String get backgroundOverlayProgressStroke => 'سُمك حلقة التقدم';

  @override
  String get backgroundOverlayContent => 'المحتوى الظاهر';

  @override
  String get backgroundOverlayShowProgress => 'إظهار حلقة التقدم';

  @override
  String get backgroundOverlayShowTitle => 'إظهار العنوان';

  @override
  String get backgroundOverlayShowSubtitle => 'إظهار العنوان الفرعي';

  @override
  String get backgroundOverlayShowTime => 'إظهار الوقت المنقضي';

  @override
  String get backgroundOverlayShowClose => 'إظهار زر الإغلاق';

  @override
  String get backgroundOverlayShowBackground => 'إظهار الخلفية';

  @override
  String get backgroundOverlayShowBorder => 'إظهار الحدود';

  @override
  String get backgroundOverlayReset => 'استعادة المظهر الافتراضي';

  @override
  String get mcpStdioEnvironmentRequired =>
      'ثبّت بيئة مساحة العمل لاستخدام STDIO على الجوال.';

  @override
  String get mcpArgumentsHint =>
      'افصل الوسائط بمسافات؛ وضع القيم التي تحتوي مسافات بين علامتي اقتباس. استخدم \'\' لوسيط فارغ.';

  @override
  String get mcpArgumentsInvalid =>
      'تحقق من وجود علامة اقتباس غير مغلقة أو رمز هروب في نهاية الوسائط.';

  @override
  String get mcpImportEnvironment => 'استيراد من البيئة';

  @override
  String get mcpEnvironmentEmpty =>
      'لا توجد متغيرات بيئة. أضفها من إعدادات البيئة.';

  @override
  String get mcpEnvironmentHint =>
      'يرث متغيرات البيئة. استورد متغيرًا لتخصيص قيمته لهذا الخادم.';

  @override
  String get mcpImportJson => 'استيراد JSON';

  @override
  String get mcpImportJsonHint =>
      'الصق إعداد MCP من Claude Desktop أو Cursor. عاين الخوادم وأضفها دون استبدال الموجودة.';

  @override
  String get mcpImportPaste => 'لصق من الحافظة';

  @override
  String get mcpImportPreview => 'معاينة';

  @override
  String get mcpImportConfirm => 'استيراد';

  @override
  String get startupRecoverySnapshotTitle => 'الاسترداد من نسخة محلية';

  @override
  String get startupRecoverySnapshotBody =>
      'اختر لقطة على هذا الجهاز لاسترداد محادثاتك وإعداداتك، حتى عندما يتعذّر فتح قاعدة البيانات. لا تُلغِ تثبيت Kelivo: إلغاء التثبيت يحذف هذه اللقطات أيضًا.';

  @override
  String get startupRecoverySnapshotEmpty =>
      'لم يُعثر على لقطات لقاعدة البيانات على هذا الجهاز. صدّر بياناتك قبل تجربة إجراءات استرداد أخرى.';

  @override
  String get startupRecoverySnapshotButton => 'اختيار نسخة للاسترداد';

  @override
  String startupRecoverySnapshotConfirm(String when) {
    return 'استعادة المحادثات والإعدادات من $when؟ التغييرات التي حدثت بعد هذه اللقطة لن تُضمّن. ستُحفظ ملفات المرفقات الموجودة واللقطة. سيُعاد تشغيل Kelivo لإكمال الاستعادة.';
  }

  @override
  String startupRecoverySnapshotFailed(String reason) {
    return 'تعذّر تحضير استعادة اللقطة: $reason';
  }

  @override
  String get startupRecoverySnapshotReady =>
      'اللقطة جاهزة. أعد تشغيل Kelivo لإكمال الاستعادة.';

  @override
  String get scheduledTasksTitle => 'المهام المجدولة';

  @override
  String get scheduledTasksDescription =>
      'شغّل المهام تلقائيًا في الوقت الذي تختاره: ابدأ محادثة جديدة، أو تابع محادثة، أو أعد تشغيل سؤال.';

  @override
  String get scheduledTasksEmpty => 'يومك، وفق جدول';

  @override
  String get scheduledTasksEmptyDetail =>
      'أضف مهمة لملخص صباحي، أو مراجعة يومية، أو أي شيء تريد تشغيله بانتظام.';

  @override
  String get scheduledTasksAdd => 'إضافة مهمة';

  @override
  String get scheduledTasksEdit => 'تعديل المهمة';

  @override
  String get scheduledTasksName => 'الاسم';

  @override
  String get scheduledTasksNameHint => 'الملخص الصباحي';

  @override
  String get scheduledTasksPrompt => 'الموجّه';

  @override
  String get scheduledTasksPromptHint => 'ماذا تريد أن يفعل مساعدك؟';

  @override
  String get scheduledTasksAssistant => 'المساعد';

  @override
  String get scheduledTasksChooseAssistant => 'اختر مساعدًا';

  @override
  String get scheduledTasksAssistantMissing => 'المساعد غير متاح';

  @override
  String get scheduledTasksTime => 'الوقت';

  @override
  String get scheduledTasksTimeHint => 'بنظام 24 ساعة، مثال: 08:00';

  @override
  String get scheduledTasksRepeat => 'التكرار';

  @override
  String get scheduledTasksEveryDay => 'كل يوم';

  @override
  String get scheduledTasksWeekdays => 'أيام العمل';

  @override
  String get scheduledTasksEnabled => 'مفعّلة';

  @override
  String get scheduledTasksPermission => 'المنبّهات والتذكيرات';

  @override
  String get scheduledTasksPermissionDetail =>
      'اسمح بالمنبّهات الدقيقة لتشغيل المهام في الوقت الذي تختاره. المهام المفعّلة ستنتظر حتى يُمنح الإذن.';

  @override
  String get scheduledTasksPermissionAction => 'سماح';

  @override
  String get scheduledTasksReliability =>
      'أبقِ Kelivo غير مقيد في إعدادات البطارية لتشغيل أكثر موثوقية. الإيقاف الإجباري للتطبيق يلغي المنبّهات حتى تعيد فتحه. يتم تخطي التشغيلات الفائتة؛ وتتبع المهام المنطقة الزمنية للجهاز.';

  @override
  String get scheduledTasksExecutionDetail =>
      'تُحفظ النتائج في المحادثات. يعرض إشعار الاكتمال معاينة للرد ويفتح المحادثة عند الضغط عليه. يتوقف التشغيل بعد 10 دقائق أو عند الحاجة إلى إدخال من المستخدم أو موافقة على أداة.';

  @override
  String get scheduledTasksRunNow => 'التشغيل الآن';

  @override
  String get scheduledTasksHistory => 'سجل التشغيل';

  @override
  String get scheduledTasksNoRuns => 'لا توجد تشغيلات بعد';

  @override
  String get scheduledTasksRunning => 'قيد التشغيل';

  @override
  String get scheduledTasksCompleted => 'مكتملة';

  @override
  String get scheduledTasksFailed => 'فشلت';

  @override
  String get scheduledTasksInterrupted => 'توقفت';

  @override
  String get scheduledTasksPaused => 'متوقفة مؤقتًا';

  @override
  String get scheduledTasksWaitingPermission => 'بانتظار الإذن';

  @override
  String scheduledTasksNextRun(String time) {
    return 'التالي: $time';
  }

  @override
  String get scheduledTasksDelete => 'حذف المهمة';

  @override
  String get scheduledTasksDeleteDetail =>
      'حذف هذا الجدول وسجل تشغيله؟ سيتم الاحتفاظ بالمحادثات التي أُنشئت مسبقًا.';

  @override
  String get scheduledTasksSave => 'حفظ';

  @override
  String get scheduledTasksCancel => 'إلغاء';

  @override
  String get scheduledTasksInvalid =>
      'أدخل اسمًا وموجّهًا ومساعدًا، واختر يومًا واحدًا على الأقل للجدول المخصص.';

  @override
  String get scheduledTasksLoading => 'جارٍ التحميل…';

  @override
  String get scheduledTasksOpenChat => 'عرض المحادثة';

  @override
  String get scheduledTasksNeedsInput =>
      'توقف لأنه احتاج إدخالًا من المستخدم أو موافقة على أداة. افتح المحادثة للمتابعة.';

  @override
  String get scheduledTasksTimeout => 'تم الوصول إلى الحد الزمني للتشغيل.';

  @override
  String get scheduledTasksProcessTerminated => 'أوقف Android التشغيل السابق.';

  @override
  String get scheduledTasksOnce => 'مرة واحدة';

  @override
  String get scheduledTasksCustom => 'مخصص';

  @override
  String get scheduledTasksExecution => 'المهمة';

  @override
  String get scheduledTasksMode => 'الإجراء';

  @override
  String get scheduledTasksNewChat => 'محادثة جديدة';

  @override
  String get scheduledTasksFollowUp => 'متابعة';

  @override
  String get scheduledTasksRegenerate => 'إعادة التشغيل';

  @override
  String get scheduledTasksChat => 'المحادثة';

  @override
  String get scheduledTasksChooseChat => 'اختر محادثة';

  @override
  String get scheduledTasksMessage => 'السؤال المراد إعادة تشغيله';

  @override
  String get scheduledTasksChooseMessage => 'اختر سؤالًا';

  @override
  String get scheduledTasksAttachmentMessage => 'رسالة مع مرفقات';

  @override
  String get scheduledTasksModel => 'النموذج';

  @override
  String get scheduledTasksChooseModel => 'اختر نموذجًا';

  @override
  String get scheduledTasksModelDefault => 'استخدام نموذج المحادثة أو المساعد';

  @override
  String get scheduledTasksSchedule => 'الجدول';

  @override
  String get scheduledTasksActiveWindow => 'التواريخ النشطة';

  @override
  String get scheduledTasksStartDate => 'تاريخ البداية';

  @override
  String get scheduledTasksEndDate => 'تاريخ النهاية';

  @override
  String get scheduledTasksActiveWindowDetail =>
      'يعمل فقط ضمن هذه التواريخ، بما فيها تاريخ النهاية. اترك التاريخ غير مُعيّن لعدم التقييد.';

  @override
  String get scheduledTasksDate => 'التاريخ';

  @override
  String get scheduledTasksDateUnrestricted => 'بلا حد';

  @override
  String get scheduledTasksClear => 'مسح';

  @override
  String get scheduledTasksSearch => 'بحث';

  @override
  String get scheduledTasksNoTargets => 'لا توجد عناصر مطابقة لهذا المساعد';

  @override
  String get scheduledTasksFutureDate =>
      'اختر تاريخًا ووقتًا مستقبليًا للتشغيل.';

  @override
  String get scheduledTasksDateRangeInvalid =>
      'يجب أن يكون تاريخ النهاية في تاريخ البداية أو بعده.';

  @override
  String get scheduledTasksRegenerateDetail =>
      'يولّد إجابة أخرى للسؤال المحدد باستخدام سياقه الأصلي. تُحفظ الإجابات الموجودة والرسائل اللاحقة.';

  @override
  String get scheduledTasksSaving => 'جارٍ الحفظ…';

  @override
  String get scheduledTasksFinished => 'انتهى الجدول';

  @override
  String get scheduledTasksModelMissing =>
      'النموذج المحدد غير متاح. عدّل هذه المهمة لاختيار نموذج آخر.';

  @override
  String get scheduledTasksChatMissing =>
      'المحادثة غير متاحة أو تتبع مساعدًا آخر.';

  @override
  String get scheduledTasksMessageMissing => 'السؤال المحدد لم يعد متاحًا.';

  @override
  String get scheduledTasksChatBusy =>
      'هذه المحادثة تولّد ردًا حاليًا. تم تخطي التشغيل المجدول.';

  @override
  String get scheduledTasksDesktopEmpty => 'لا توجد مهام مجدولة';

  @override
  String get scheduledTasksDesktopReliability =>
      'تعمل المهام فقط أثناء تشغيل Kelivo، بما في ذلك عند تصغيره أو وجوده في علبة النظام. يتم تخطي الأوقات الفائتة بعد الإغلاق أو سكون الكمبيوتر. لن يبدأ Kelivo تلقائيًا.';

  @override
  String get scheduledTasksDesktopExecutionDetail =>
      'تُحفظ النتائج في المحادثات. افتحها من سجل تشغيل المهمة. يتوقف التشغيل بعد 10 دقائق أو عند الحاجة إلى إدخال من المستخدم أو موافقة على أداة.';

  @override
  String get worldBookStickyLabel => 'ثابت (عدد الرسائل)';

  @override
  String get worldBookStickyHint =>
      'إبقاء هذا العنصر نشطًا لعدد N من الرسائل بعد تفعيله. التطابقات المتكررة لا تمدده. القيمة 0 تعطّل هذا التأثير.';

  @override
  String get worldBookCooldownLabel => 'فترة التهدئة (عدد الرسائل)';

  @override
  String get worldBookCooldownHint =>
      'منع إعادة التفعيل لعدد N من الرسائل بعد التفعيل أو بعد انتهاء الثبات. القيمة 0 تعطّل هذا التأثير.';

  @override
  String get worldBookDelayLabel => 'التأخير (عدد الرسائل)';

  @override
  String get worldBookDelayHint =>
      'السماح بالتفعيل فقط بعد أن تحتوي المحادثة على N رسالة على الأقل. تُحسب الرسائل منفردة وليس كأدوار. القيمة 0 تعطّل هذا التأثير.';

  @override
  String get worldBookDragToReorder => 'اسحب لإعادة الترتيب';

  @override
  String worldBookEnabledCount(int enabled, int total) {
    return '$enabled/$total مفعّل';
  }

  @override
  String get assistantConversationSystemPromptTitle => 'موجّه نظام لكل محادثة';

  @override
  String get assistantConversationSystemPromptHint =>
      'السماح لكل محادثة باستخدام موجّه نظام خاص بها.';

  @override
  String get assistantConversationInjectionTitle => 'حقن تعليمات لكل محادثة';

  @override
  String get assistantConversationInjectionHint =>
      'اختيار حقن التعليمات وكتب العالم لكل محادثة. لا شيء محدد افتراضيًا.';

  @override
  String get conversationSystemPromptTitle => 'موجّه نظام المحادثة';

  @override
  String get conversationSystemPromptHint =>
      'ينطبق على هذه المحادثة فقط. اتركه فارغًا لاستخدام موجّه نظام المساعد.';

  @override
  String get conversationSystemPromptClear => 'استخدام موجّه المساعد';

  @override
  String get conversationSystemPromptPlaceholder =>
      'اكتب موجّه نظام لهذه المحادثة…';

  @override
  String get conversationPromptScope => 'هذه المحادثة';

  @override
  String get oauthAccountsTab => 'الحسابات';

  @override
  String get oauthLogin => 'تسجيل الدخول';

  @override
  String oauthLoginTo(String provider) {
    return 'تسجيل الدخول إلى $provider';
  }

  @override
  String get oauthConnected => 'متصل';

  @override
  String get oauthNotConnected => 'غير متصل';

  @override
  String oauthWaiting(String provider) {
    return 'بانتظار تفويض $provider';
  }

  @override
  String get oauthCancel => 'إلغاء التفويض';

  @override
  String get oauthOpenBrowser => 'فتح صفحة التفويض';

  @override
  String get oauthCopyCode => 'نسخ الرمز';

  @override
  String get oauthCodeHint => 'أدخل هذا الرمز في صفحة التفويض';

  @override
  String get oauthDeviceHint =>
      'فعّل تسجيل الدخول برمز الجهاز من إعدادات الأمان في ChatGPT أو أذونات مساحة العمل أولًا.';

  @override
  String get oauthDeviceLogin => 'استخدام رمز الجهاز';

  @override
  String get oauthDetails => 'عرض تفاصيل الحساب';

  @override
  String get oauthConnectAnother => 'ربط حساب آخر';

  @override
  String get oauthRelogin => 'تسجيل الدخول مرة أخرى';

  @override
  String get oauthNeedsLogin => 'يلزم تسجيل الدخول';

  @override
  String oauthExpired(String provider) {
    return 'انتهت صلاحية تسجيل الدخول إلى $provider';
  }

  @override
  String get oauthLoginRestored =>
      'تم تسجيل الدخول. استخدم زر إعادة المحاولة في الرسالة لإرسالها مرة أخرى.';

  @override
  String get oauthLogout => 'تسجيل الخروج';

  @override
  String get oauthLogoutDescription =>
      'إزالة بيانات اعتماد هذا الحساب المحفوظة من هذا الجهاز';

  @override
  String get oauthRefreshing => 'جارٍ تحديث التفويض…';

  @override
  String get oauthRefreshUsage => 'تحديث الاستخدام';

  @override
  String get oauthUsageDetails => 'تفاصيل الاستخدام';

  @override
  String get oauthUsageUnavailable => 'الاستخدام غير متاح حاليًا';

  @override
  String oauthLastUpdated(String time) {
    return 'حُدّث $time';
  }

  @override
  String get oauthSyncModels => 'مزامنة';

  @override
  String get oauthSyncing => 'جارٍ مزامنة النماذج…';

  @override
  String get oauthModelsHint =>
      'تُزامن النماذج المتاحة من حسابك. اختر النماذج التي تظهر في أداة اختيار النماذج. تُحفظ اختياراتك عند المزامنة أو تسجيل الدخول مرة أخرى.';

  @override
  String get oauthNoModels => 'زامن النماذج لبدء المحادثة';

  @override
  String get oauthConnection => 'الاتصال';

  @override
  String get oauthConnectionInfo => 'تفاصيل الاتصال';

  @override
  String get oauthEndpoint => 'نقطة الوصول';

  @override
  String get oauthScope => 'نطاق التفويض';

  @override
  String get oauthAccountId => 'معرّف الحساب';

  @override
  String get oauthTokenExpiry => 'انتهاء صلاحية الرمز';

  @override
  String get oauthName => 'اسم المزوّد';

  @override
  String get oauthEnabledHint => 'إظهار هذه النماذج في أداة اختيار النماذج';

  @override
  String get oauthNetwork => 'وكيل الشبكة';

  @override
  String get oauthFollowGlobal => 'اتباع الإعدادات العامة';

  @override
  String get oauthCustomRequest => 'طلب مخصص';

  @override
  String get oauthWeekly => 'النافذة الأسبوعية';

  @override
  String get oauthMonthly => 'النافذة الشهرية';

  @override
  String get oauthTotal => 'الحصة الإجمالية';

  @override
  String oauthHours(String count) {
    return 'نافذة $count ساعة';
  }

  @override
  String oauthMinutes(String count) {
    return 'نافذة $count دقيقة';
  }

  @override
  String oauthDays(String count) {
    return 'نافذة $count يوم';
  }

  @override
  String get oauthWindow => 'نافذة الاستخدام';

  @override
  String oauthResetsAt(String time) {
    return 'يُعاد التعيين $time';
  }

  @override
  String oauthUsedValue(String value) {
    return 'المستخدَم $value';
  }

  @override
  String get oauthNetworkError =>
      'تعذّر الاتصال. تحقق من الشبكة وحاول مرة أخرى.';

  @override
  String get oauthDnsError =>
      'فشل استعلام DNS. تحقق من إعدادات DNS للشبكة أو الوكيل.';

  @override
  String get oauthTlsError =>
      'فشل اتصال TLS. تحقق من الشهادات التي تستخدمها شبكتك أو الوكيل.';

  @override
  String get oauthProxyError =>
      'فشل الاتصال بالوكيل. تحقق من عنوان الوكيل وإعدادات المصادقة.';

  @override
  String get oauthConnectionError =>
      'فشل الاتصال أو انقطع. تحقق من إعدادات الشبكة أو الوكيل.';

  @override
  String get oauthConnectionTimeout =>
      'انتهت مهلة الاتصال بالخادم. تحقق من إعدادات الشبكة أو الوكيل.';

  @override
  String get oauthSendTimeout =>
      'انتهت مهلة إرسال الطلب. تحقق من الشبكة وحاول مرة أخرى.';

  @override
  String get oauthReceiveTimeout =>
      'انتهت مهلة انتظار رد الخادم. يُرجى المحاولة مرة أخرى.';

  @override
  String get oauthRequestTimeout =>
      'انتهت مهلة الطلب. تحقق من إعدادات الشبكة أو الوكيل وحاول مرة أخرى.';

  @override
  String oauthFailureStage(String stage) {
    return 'فشل عند: $stage';
  }

  @override
  String get oauthStageRequestDeviceCode => 'طلب رمز الجهاز';

  @override
  String get oauthStageWaitDeviceAuthorization => 'انتظار تفويض الجهاز';

  @override
  String get oauthStagePrepareBrowser => 'تحضير تسجيل الدخول عبر المتصفح';

  @override
  String get oauthStageBrowserAuthorization => 'التفويض عبر المتصفح والعودة';

  @override
  String get oauthStageExchangeToken => 'استبدال رمز التفويض';

  @override
  String get oauthStageRefreshToken => 'تحديث رمز تسجيل الدخول';

  @override
  String get oauthInvalidResponse =>
      'لم يكتمل التفويض. يُرجى المحاولة مرة أخرى.';

  @override
  String get oauthTimeout => 'انتهت مهلة التفويض. يُرجى المحاولة مرة أخرى.';

  @override
  String get oauthDenied => 'لم يُمنح التفويض. يُرجى المحاولة مرة أخرى.';

  @override
  String get oauthSaving => 'جارٍ ربط الحساب…';

  @override
  String get oauthQuotaExceeded => 'لا توجد حصة متاحة لهذا الحساب.';

  @override
  String get oauthRateLimited => 'طلبات كثيرة جدًا. يُرجى المحاولة لاحقًا.';

  @override
  String get oauthPermissionDenied =>
      'لا يمكن لهذا الحساب الوصول إلى هذا المورد.';

  @override
  String get oauthRequestFailed => 'تعذّر على المزوّد إكمال الطلب.';

  @override
  String get oauthQuotaAvailable => 'الحصة متاحة';

  @override
  String oauthSavedResets(String count) {
    return 'مرات إعادة تعيين الاستخدام المتاحة: $count';
  }

  @override
  String get oauthPrimaryWindow => 'النافذة الأساسية';

  @override
  String get oauthSecondaryWindow => 'النافذة الثانوية';

  @override
  String get oauthAuthorizationCode => 'رمز التفويض أو رابط العودة';

  @override
  String get oauthAuthorizationCodeHint =>
      'إذا لم يعد المتصفح تلقائيًا، الصق رابط العودة النهائي أو رمز التفويض هنا.';

  @override
  String get oauthInvalidAuthorizationCode =>
      'أدخل الرمز أو رابط العودة من محاولة تسجيل الدخول هذه.';

  @override
  String get oauthSubmitAuthorizationCode => 'إكمال تسجيل الدخول';

  @override
  String get oauthExtraUsage => 'استخدام إضافي';

  @override
  String get oauthMonthlyTotal => 'الإجمالي الشهري';

  @override
  String get oauthMonthlyCode => 'الكود الشهري';

  @override
  String get oauthSpendCap => 'حد إنفاق الرصيد';

  @override
  String get oauthOnDemand => 'حصة عند الطلب';

  @override
  String get oauthQuotaAdvisory =>
      'للاسترشاد فقط: الرصيد الأسبوعي النشط يجعل هذا الحد الشهري غير مؤكد.';

  @override
  String oauthCreditsValue(String value) {
    return '$value رصيد';
  }

  @override
  String oauthRemainingValue(String value) {
    return 'المتبقي $value';
  }

  @override
  String get oauthPromptCachingHelp =>
      'إعادة استخدام السياق بين الرسائل واختيار مدة الاحتفاظ بالذاكرة المؤقتة.';

  @override
  String get scheduledTasksPreparation => 'التشغيل والإشعارات';

  @override
  String get scheduledTasksAllowPreparation => 'السماح بالتحضير المسبق';

  @override
  String get scheduledTasksPreparationDetail =>
      'التحضير المسبق مخصص للمهام النصية التي لا تحتاج معلومات حالية. لا يمكنه استخدام الأدوات أو المرفقات، أو تنفيذ إجراءات خارجية.';

  @override
  String get scheduledTasksIOSDetail =>
      'قيود الخلفية في iOS تمنع Kelivo من الاستيقاظ في وقت محدد لتشغيل نموذج. بدلًا من ذلك، يُحضّر المحتوى أثناء قدرة التطبيق على العمل، ويعرض النظام إشعارًا في الوقت المجدول. يُحضّر الموعد التالي فقط. قد لا يكتمل التحضير بعد مغادرة التطبيق؛ أعد فتح Kelivo لتحضير المواعيد اللاحقة.';

  @override
  String get scheduledTasksContextPolicy => 'سياق المحادثة';

  @override
  String get scheduledTasksContextLatest => 'اتباع أحدث حالة للمحادثة';

  @override
  String get scheduledTasksContextSnapshot => 'استخدام اللقطة المُحضّرة';

  @override
  String get scheduledTasksUnavailable => 'عند تعذّر التشغيل';

  @override
  String get scheduledTasksRemind => 'إرسال تذكير فقط';

  @override
  String get scheduledTasksSkip => 'تخطي هذا الموعد';

  @override
  String get scheduledTasksNotify => 'إشعارات النتائج';

  @override
  String get scheduledTasksShowPreview => 'إظهار نص النتيجة في الإشعارات';

  @override
  String get scheduledTasksPreparationWindow =>
      'التحضير قبل الموعد بمدة تصل إلى';

  @override
  String get scheduledTasksPreparationAttempts => 'حد المحاولات التلقائية';

  @override
  String get scheduledTasksPreparationCooldown =>
      'الحد الأدنى للفاصل (بالدقائق)';

  @override
  String get scheduledTasksPreparationBudget =>
      'تحضير واحد على الأكثر في المرة الواحدة لكل المهام. يتوقف التحضير التلقائي بعد ست محاولات إجمالية في الساعة، بما فيها الطلبات الملغاة. «التحضير الآن» غير مقيد بعدد المحاولات.';

  @override
  String get scheduledTasksPreparing => 'جارٍ تحضير النتيجة';

  @override
  String get scheduledTasksPrepared => 'النتيجة مُحضّرة';

  @override
  String get scheduledTasksPendingPreparation => 'النتيجة لم تُحضّر بعد';

  @override
  String get scheduledTasksNotificationRegistered => 'تمت جدولة الإشعار';

  @override
  String get scheduledTasksNotificationUnavailable => 'لم تتم جدولة الإشعار';

  @override
  String get scheduledTasksReminded => 'مستحق · تذكير فقط';

  @override
  String get scheduledTasksSkipped => 'تم التخطي';

  @override
  String get scheduledTasksCancelled => 'أُلغيت';

  @override
  String get scheduledTasksReminderBody =>
      'حان موعد مهمتك المجدولة. افتح Kelivo للمتابعة.';

  @override
  String get scheduledTasksResultBody => 'نتيجة مهمتك المجدولة جاهزة.';

  @override
  String get scheduledTasksNotificationPermission => 'السماح بإشعارات المهام';

  @override
  String get scheduledTasksPreparationCost =>
      'التحضير يستدعي النموذج وقد يكلّف مبلغًا إضافيًا. مع «اتباع أحدث حالة للمحادثة»، قد تُبطل الرسائل الجديدة قبل الموعد النتيجة المُحضّرة. المخرجات غير المستخدمة أو الملغاة قد تُحتسب، وإعادة التحضير تُرسل طلبًا آخر إلى النموذج.';

  @override
  String get scheduledTasksAllowPreparationTip =>
      'توليد النتيجة التالية قبل موعدها المجدول، أثناء قدرة Kelivo على العمل. تبقى النتيجة خارج المحادثة حتى يحين موعدها. التحضير يستخدم النص فقط، بدون أدوات أو مرفقات أو محتوى طلب مخصص. قد يترتب عليه تكاليف للنموذج.';

  @override
  String get scheduledTasksContextPolicyTip =>
      'اتباع أحدث حالة للمحادثة: قبل موعد المهمة، تُبطل الرسائل الجديدة أو التعديلات أو تبديل نسخ الرسائل النتيجة المُحضّرة؛ وإعادة التحضير تستهلك محاولة أخرى وقد تكلّف مبلغًا إضافيًا. عند حلول الموعد، تُضاف نتيجة الإشعار المحفوظة إلى المحادثة دون تغيير.\n\nاستخدام لقطة التحضير: الاحتفاظ بالنتيجة المُحضّرة حتى لو تغيرت المحادثة. لن تعكس الرسائل اللاحقة.';

  @override
  String get scheduledTasksPreparationWindowTip =>
      'إلى أي مدى قبل الوقت المجدول يمكن أن يبدأ التحضير، حتى 24 ساعة. مثلًا، فتح Kelivo ظهرًا يمكن أن يُحضّر تذكير صباح اليوم التالي. النافذة الأكبر تعطي فرصًا أكثر للتحضير، لكن النتيجة قد تكون أقل حداثة. لا تغيّر الوقت المجدول ولا تضمن التشغيل في الخلفية. «التحضير الآن» يتجاوز فترة الانتظار التلقائية وكل حدود المحاولات.';

  @override
  String get scheduledTasksPreparationAttemptsTip =>
      'يتوقف التحضير التلقائي عندما يصل هذا الموعد إلى الحد الإجمالي للمحاولات. المحاولات الأولى والفاشلة والملغاة والتحضير اليدوي كلها تُحتسب في السجل. «التحضير الآن» يمكن تشغيله حتى بعد بلوغ هذا الحد. المحاولات الأكثر قد تعني تكاليف أكثر للنموذج؛ وهذا ليس حدًا للإنفاق.';

  @override
  String get scheduledTasksPreparationCooldownTip =>
      'الحد الأدنى للوقت بين بدء محاولات التحضير لنفس الموعد. الانتظار الأطول يقلل الطلبات المتكررة. إعادة المحاولة ما زالت تحتاج قدرة التطبيق على العمل؛ فهي ليست مؤقتًا في الخلفية. «التحضير الآن» يتجاوز فترة الانتظار التلقائية وكل حدود المحاولات.';

  @override
  String get scheduledTasksUnavailableTip =>
      'إذا لم تتوفر نتيجة مُحضّرة وتعذّر تشغيل المهمة عند موعدها، أرسل تذكيرًا أو تخطَّ الموعد. التذكير لا يحتوي على إجابة مُولّدة ويتطلب تفعيل الإشعارات. إذا كان Kelivo مفتوحًا عند موعد المهمة، يمكنه تشغيلها حينها.';

  @override
  String get scheduledTasksNotifyTip =>
      'السماح بإشعارات النتائج والتذكيرات البديلة. إيقافه لا يوقف المهمة أو استدعاءات النموذج، ولا يمنع تكاليف التحضير. يلزم أيضًا إذن الإشعارات من النظام.';

  @override
  String get scheduledTasksShowPreviewTip =>
      'إظهار نص النتيجة المُحضّرة في الإشعار، بما في ذلك على شاشة القفل إذا سمحت إعدادات النظام. أوقفه لإظهار إشعار عام؛ وتبقى النتيجة كاملة متاحة في المحادثة. إعدادات خصوصية الإشعارات العامة تنطبق أيضًا.';

  @override
  String scheduledTasksHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ساعة',
      few: '$count ساعات',
      two: 'ساعتان',
      one: 'ساعة واحدة',
    );
    return '$_temp0';
  }

  @override
  String scheduledTasksMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get scheduledTasksPreparationOff => 'التحضير معطّل';

  @override
  String get scheduledTasksPreparationQueued => 'في قائمة الانتظار';

  @override
  String get scheduledTasksPreparationQueuedDetail =>
      'يتم تحضير مهمة أخرى. تستمر المهام المؤهلة حسب ترتيب مواعيدها.';

  @override
  String get scheduledTasksPreparationIdle => 'بانتظار المحادثة';

  @override
  String get scheduledTasksPreparationIdleDetail =>
      'يُستأنف التحضير بعد انتهاء الردود النشطة واستقرار سياق هذه المهمة.';

  @override
  String get scheduledTasksPreparationWindowWaiting => 'خارج نافذة التحضير';

  @override
  String get scheduledTasksPreparationCooldownWaiting =>
      'بانتظار إعادة المحاولة';

  @override
  String scheduledTasksPreparationRetryAt(String time) {
    return 'يمكن إعادة المحاولة بعد $time';
  }

  @override
  String get scheduledTasksPreparationLimitReached =>
      'تم بلوغ حد المحاولات التلقائية';

  @override
  String scheduledTasksPreparationAttemptsUsed(int count, int limit) {
    return 'استخدم هذا الموعد $count محاولة؛ والحد التلقائي $limit. استخدم «التحضير الآن» للمتابعة يدويًا.';
  }

  @override
  String get scheduledTasksPreparationHourlyLimit =>
      'تم بلوغ الحد التلقائي في الساعة';

  @override
  String get scheduledTasksPreparationHourlyLimitDetail =>
      'التحضير التلقائي متوقف حتى تتوفر سعة في الساعة. ما زال بإمكانك استخدام «التحضير الآن».';

  @override
  String get scheduledTasksPreparationUnavailable => 'التحضير غير متاح';

  @override
  String get scheduledTasksPreparationReadFailed =>
      'تعذّر قراءة سياق المهمة. سيتم فحصه مرة أخرى قريبًا؛ راجع سجل التشغيل للتفاصيل.';

  @override
  String get scheduledTasksPreparationResultRetained =>
      'تعذّر فحص السياق. تم الاحتفاظ بالنتيجة المُحضّرة وسيتم فحصها مرة أخرى.';

  @override
  String get scheduledTasksPreparationContextChanged =>
      'تغيّر سياق المحادثة أو المهمة، لذا تم تجاهل النتيجة السابقة.';

  @override
  String get scheduledTasksPreparationPublishing =>
      'بانتظار الإضافة إلى المحادثة';

  @override
  String get scheduledTasksPreparationPublishingDetail =>
      'ستُضاف النتيجة المحفوظة إلى المحادثة عند انتهاء الرد الحالي.';

  @override
  String get scheduledTasksPreparationPrompt => 'موجّه التحضير';

  @override
  String get scheduledTasksPreparationPromptTip =>
      'تعليمات نظام إضافية تُستخدم فقط عند تحضير هذه المهمة مسبقًا، منفصلة عن تعليمات المهمة. يمكنك تغيير الأسلوب أو إزالة هذه التعليمات بالكامل. تبقى الأدوات والمعلومات المباشرة غير متاحة. تعديل هذا الموجّه يُبطل أي نتيجة حُضّرت قبل الموعد؛ وإعادة التحضير قد تكلّف مبلغًا آخر للنموذج.';

  @override
  String get scheduledTasksPreparationPromptEmpty =>
      'اتركه فارغًا لعدم إضافة تعليمات تحضير';

  @override
  String scheduledTasksPreparationPromptVariables(
    String timeVariable,
    String offsetVariable,
  ) {
    return 'العناصر النائبة: $timeVariable هو وقت التسليم المحلي المخطط؛ و$offsetVariable هو فرق UTC الخاص به. تُستبدل عند تحضير النتيجة.';
  }

  @override
  String get scheduledTasksPrepareNow => 'التحضير الآن';

  @override
  String get scheduledTasksPrepareNowDetail =>
      'تحضير النتيجة التالية الآن وتسليمها في الوقت المجدول. لا تنطبق فترات الانتظار التلقائية وحدود المحاولات. قد يترتب على ذلك تكاليف للنموذج. يُعاد استخدام أي نتيجة مُحضّرة موجودة.';

  @override
  String get scheduledTasksPrepareNowReady =>
      'النتيجة التالية مُحضّرة مسبقًا. لم يُرسل أي طلب إضافي للنموذج.';

  @override
  String get scheduledTasksPrepareNowStarted =>
      'جارٍ تحضير النتيجة التالية لوقتها المجدول.';

  @override
  String get scheduledTasksPrepareNowBusy =>
      'يتم تحضير مهمة أخرى. يُرجى المحاولة مرة أخرى عند انتهائها.';

  @override
  String get scheduledTasksPrepareNowChatBusy =>
      'يُرجى انتظار انتهاء الرد الحالي، ثم المحاولة مرة أخرى.';

  @override
  String get scheduledTasksPrepareNowDisabled =>
      'فعّل هذه المهمة والتحضير المسبق أولًا. مهام إعادة التوليد لا يمكن تحضيرها مسبقًا.';

  @override
  String get scheduledTasksPrepareNowUnavailable =>
      'التحضير غير متاح بعد. يُرجى المحاولة مرة أخرى قريبًا.';

  @override
  String get scheduledTasksPrepareNowNoUpcoming =>
      'لا يوجد موعد قادم لتحضيره. تحقق من وقت المهمة وحالة تفعيلها.';

  @override
  String get phoneControlTitle => 'التحكم في الهاتف';

  @override
  String get phoneControlSubtitle =>
      'قراءة الشاشة وتنفيذ الإجراءات عبر إمكانية الوصول';

  @override
  String get phoneControlAccessibilityService => 'خدمة إمكانية الوصول';

  @override
  String get phoneControlOpenSettings => 'فتح إعدادات إمكانية الوصول';

  @override
  String get phoneControlRefresh => 'تحديث الحالة';

  @override
  String get phoneControlChecking => 'جارٍ فحص حالة الخدمة…';

  @override
  String get phoneControlReady => 'مفعّلة ومتصلة';

  @override
  String get phoneControlDisabled => 'غير مفعّلة';

  @override
  String get phoneControlDisconnected =>
      'مفعّلة لكنها غير متصلة. جرّب إيقاف الخدمة وتشغيلها من إعدادات النظام، ثم حدّث.';

  @override
  String get phoneControlStatusUnavailable =>
      'تعذّر قراءة حالة الخدمة. حدّث للمحاولة مرة أخرى.';

  @override
  String get phoneControlSettingsUnavailable =>
      'تعذّر فتح الإعدادات. افتح إعدادات Android ← إمكانية الوصول يدويًا.';

  @override
  String get phoneControlUsageTitle => 'كيف يعمل';

  @override
  String get phoneControlDisclosure =>
      'لمهام التحكم في الهاتف التي تطلبها في المحادثة، يمكن للمساعد قراءة الشاشة الحالية والضغط وإدخال النص والتمرير والتنقل وفتح التطبيقات. يُرسل محتوى الشاشة إلى مزوّد النموذج المُعدّ لتلك المحادثة ويُحفظ في نتائج أدواتها. حقول كلمات المرور مخفية. هذه الخدمة لا تسجّل محتوى الشاشة بشكل مستمر. يمكنك إيقاف هذه الأداة للمساعد، أو تعطيل الخدمة من إعدادات النظام في أي وقت.';

  @override
  String get phoneControlAssistantTitle => 'تفعيل الأداة لمساعدك';

  @override
  String get phoneControlAssistantHint =>
      'يلزم الإذنان معًا: فعّل التحكم في الهاتف لـ Kelivo من إعدادات إمكانية الوصول في النظام، ثم فعّل «التحكم في الهاتف» ضمن الأدوات المحلية لمساعدك (متاح أيضًا في قائمة أدوات المحادثة). كل مساعد يُعدّ بشكل منفصل. أبقِ الهاتف غير مقفل أثناء تشغيل المهمة.';

  @override
  String get phoneControlRestrictedTitle => 'مفتاح إمكانية الوصول غير متاح؟';

  @override
  String get phoneControlRestrictedHint =>
      'لبعض ملفات APK المُنزّلة، يتطلب Android تفعيل «السماح بالإعدادات المقيدة» من قائمة معلومات التطبيق أولًا. اضغط لفتح معلومات تطبيق Kelivo، ثم عُد إلى إعدادات إمكانية الوصول.';

  @override
  String get phoneControlEnableAssistant =>
      'السماح لهذا المساعد باستخدام التحكم في الهاتف';

  @override
  String get composerDraftLabel => 'مسودة';

  @override
  String get composerDraftRecovered => 'تم استرداد رسالة غير مرسلة.';

  @override
  String get composerDraftRestore => 'متابعة التعديل';

  @override
  String get composerDraftDiscard => 'تجاهل';

  @override
  String get composerDraftSaveFailed =>
      'تعذّر حفظ آخر مسودة. ما زالت في هذه النافذة.';

  @override
  String get composerDraftRetry => 'إعادة محاولة الحفظ';

  @override
  String get composerDraftConflictTitle => 'هذه المحادثة لديها مسودة مسبقًا';

  @override
  String get composerDraftConflictBody =>
      '«إلحاق» يحتفظ بالنصين والمرفقات معًا. «استبدال» يتجاهل المسودة الموجودة. لن يُرسل شيء تلقائيًا.';

  @override
  String get composerDraftAppend => 'إلحاق';

  @override
  String get composerDraftReplace => 'استبدال المسودة';

  @override
  String get composerDraftMissingFile =>
      'أحد المرفقات غير متاح. أزله أو اختر الملف مرة أخرى.';

  @override
  String get composerDraftMessageMissing =>
      'الرسالة التي يتم تعديلها لم تعد موجودة. انسخ النص إلى رسالة جديدة أو تجاهل هذا التعديل.';

  @override
  String get composerDraftDeleteNotice =>
      'ستُحذف أيضًا المسودات غير المرسلة في هذه المحادثات.';

  @override
  String get mcpOAuthSettings => 'إعدادات OAuth';

  @override
  String get mcpOAuthAutomatic => 'تلقائي';

  @override
  String get mcpOAuthMetadataUrl => 'رابط مستند البيانات الوصفية للعميل';

  @override
  String get mcpOAuthClientAuthentication => 'مصادقة العميل';

  @override
  String get mcpOAuthPublicClient => 'عميل عام';

  @override
  String get mcpOAuthRedirectUri => 'رابط العودة المحلي (اختياري)';

  @override
  String get mcpOAuthFillRedirectExample => 'تعبئة مثال';

  @override
  String get mcpOAuthRedirectHint =>
      'اتركه فارغًا لاستخدام الافتراضي للمنصة. استخدم رابط HTTP محليًا إذا كانت الخدمة تسمح فقط بالعودة إلى localhost. المنفذ 0 يختار منفذًا متاحًا؛ وقد يتطلب العميل المسجّل مسبقًا منفذًا ثابتًا.';

  @override
  String get mcpOAuthClientIdRequired =>
      'أدخل معرّف العميل أو اختر التسجيل التلقائي.';

  @override
  String get mcpOAuthMetadataUrlInvalid =>
      'أدخل رابط HTTPS لمستند البيانات الوصفية يحتوي على مسار.';

  @override
  String get mcpOAuthSecretRequired =>
      'طريقة مصادقة العميل هذه تتطلب سرّ العميل.';

  @override
  String get mcpOAuthRedirectInvalid =>
      'استخدم رابط عودة HTTP على localhost أو 127.0.0.1 أو [::1]، بدون بيانات اعتماد أو معاملات استعلام أو جزء (#).';

  @override
  String get mcpOAuthDiscovering => 'جارٍ اكتشاف خادم التفويض…';

  @override
  String get mcpOAuthRegistering => 'جارٍ تحضير التفويض…';

  @override
  String get mcpOAuthWaitingBrowser => 'بانتظار التفويض في المتصفح…';

  @override
  String get mcpOAuthExchangingToken => 'جارٍ إكمال تسجيل الدخول…';

  @override
  String get markdownPlaygroundTitle => 'ملعب Markdown';

  @override
  String get markdownPlaygroundSource => 'مصدر Markdown';

  @override
  String get markdownPlaygroundPreview => 'معاينة';

  @override
  String get markdownPlaygroundAst => 'AST';

  @override
  String get markdownPlaygroundPlay => 'تدفق الأحرف';

  @override
  String get markdownPlaygroundPause => 'إيقاف مؤقت';

  @override
  String get markdownPlaygroundResume => 'استئناف';

  @override
  String get markdownPlaygroundShowAll => 'عرض كامل';

  @override
  String get markdownPlaygroundWidth => 'عرض المعاينة';

  @override
  String get markdownPlaygroundTheme => 'سمة المعاينة';

  @override
  String get markdownPlaygroundPlain => 'النص العادي المحدد';

  @override
  String get markdownPlaygroundMarkdown => 'Markdown المحدد';

  @override
  String get markdownPlaygroundSelectionHint =>
      'حدّد نصًا في المعاينة لفحص المحتوى المنسوخ.';

  @override
  String get markdownPlaygroundEmpty => 'أدخل Markdown لمعاينته.';

  @override
  String markdownPlaygroundProgress(int shown, int total) {
    return 'الإدخال $shown / $total';
  }

  @override
  String get markdownCopyMarkdownAction => 'نسخ Markdown';

  @override
  String get markdownCopyCsvAction => 'نسخ CSV';

  @override
  String get markdownCopyImageAction => 'نسخ الصورة';

  @override
  String get markdownCodeLabel => 'كود';

  @override
  String get markdownDetailsLabel => 'التفاصيل';

  @override
  String markdownMoreRows(int count) {
    return 'عرض $count صف إضافي';
  }

  @override
  String get markdownNoteLabel => 'ملاحظة';

  @override
  String get markdownTipLabel => 'نصيحة';

  @override
  String get markdownImportantLabel => 'مهم';

  @override
  String get markdownWarningLabel => 'تحذير';

  @override
  String get markdownCautionLabel => 'تنبيه';

  @override
  String get markdownDangerLabel => 'خطر';

  @override
  String get markdownCopyRichTextAction => 'نسخ كنص منسّق';

  @override
  String get markdownCopySelectionFailed => 'تعذّر نسخ النص المحدد.';

  @override
  String get recoveryMissingDataTitle => 'تم اكتشاف بيانات سابقة';

  @override
  String get recoveryMissingDataBody =>
      'تعذّر على Kelivo العثور على قاعدة بيانات المحادثات الحالية. أوقف التحميل مؤقتًا ولم يُنشئ قاعدة بيانات فارغة. سنبحث عن نسخ سابقة أدناه؛ وستُحفظ الملفات الموجودة.';

  @override
  String get recoveryEmptyDataTitle => 'سجل المحادثات الحالي فارغ';

  @override
  String get recoveryEmptyDataBody =>
      'قائمة المحادثات الحالية فارغة، وتم العثور على نسخ سابقة. اختر نسخة أدناه لاسترداد محادثاتك. ستُحفظ الملفات الموجودة.';

  @override
  String get recoveryKeepCurrent => 'المتابعة بقائمة محادثات فارغة';

  @override
  String get recoveryKeepCurrentConfirm =>
      'سيتابع هذا دون استرداد محادثاتك السابقة. ستبقى قائمة المحادثات الحالية فارغة؛ وستُحفظ النسخ القديمة. إذا أردت استعادة محادثاتك، ألغِ واختر نسخة محلية.';

  @override
  String get recoverySearchingCopies =>
      'جارٍ البحث عن نسخ البيانات المحلية والتحقق منها…';

  @override
  String recoveryFoundCopies(int count) {
    return 'تم العثور على $count نسخة تم التحقق منها. اختر واحدة لاسترداد محادثاتك وإعداداتك. ستُحفظ الملفات الأصلية.';
  }

  @override
  String recoveryInvalidCopy(String name) {
    return '$name: فشل التحقق. تم الاحتفاظ بالملف الأصلي.';
  }

  @override
  String get recoverySearchFailed =>
      'تعذّر قراءة بعض مواقع البيانات. تم الاحتفاظ بملفاتك؛ صدّر نسخة من البيانات قبل تجربة إجراءات استرداد أخرى.';

  @override
  String get recoveryDiscoveredCopyBody =>
      'عُثر عليها خارج مجلد النسخ المُدار. هذا الأصل محفوظ وسيتم التحقق منه بالكامل قبل الاسترداد.';

  @override
  String get recoveryStorageFailureTitle => 'تخزين البيانات يحتاج إلى انتباهك';

  @override
  String get recoveryStorageFailureBody =>
      'تعذّر إكمال تحديث البيانات. تم الاحتفاظ بالبيانات الأصلية. جرّب إعادة فتح Kelivo، أو اختر نسخة محلية أدناه للاسترداد.';

  @override
  String get recoveryProtectingTitle => 'جارٍ حماية قاعدة بيانات المحادثات';

  @override
  String get recoveryProtectingData =>
      'جارٍ نسخ قاعدة البيانات والتحقق منها. الصور والمرفقات واللقطات تبقى في Documents ولا تُنسخ مرة أخرى. ستُحفظ قاعدة البيانات الأصلية.';

  @override
  String get recoveryStorageReadyTitle =>
      'نُقلت قاعدة بيانات المحادثات إلى التخزين الداخلي';

  @override
  String get recoveryStorageReadyBody =>
      'قاعدة البيانات التي تحتوي على المحادثات والمساعدين والإعدادات تستخدم الآن التخزين الداخلي للتطبيق. اللقطات والصور والمرفقات تبقى متاحة في تطبيق الملفات تحت Documents. تم الاحتفاظ بقاعدة البيانات الأصلية. إذا كانت محادثات قديمة مفقودة، افتح الإعدادات ← النسخ الاحتياطي ← النسخ المحلية.';

  @override
  String get recoveryRetainedData => 'البيانات الأصلية المحفوظة';

  @override
  String get recoveryNoValidCopies =>
      'تم العثور على نسخ، لكن لم يجتز أي منها التحقق. تم الاحتفاظ بالأصول. يمكنك تصدير بياناتك لمزيد من التشخيص.';

  @override
  String get recoveryStorageInsufficientSpaceBody =>
      'لا توجد مساحة تخزين كافية لتحضير بياناتك بأمان. حرّر مساحة من إعدادات النظام، ثم أعد فتح Kelivo أو أعد فحص النسخ أدناه. أبقِ Kelivo مثبّتًا واترك بياناته ونسخه المحلية في مكانها.';

  @override
  String get migrationFreshStartTitle => 'البداية الجديدة جاهزة';

  @override
  String get migrationFreshStartSubtitle =>
      'قاعدة بيانات جديدة فارغة جاهزة، وتم الاحتفاظ ببياناتك السابقة. أعد تشغيل التطبيق للمتابعة.';

  @override
  String get migrationFreshStartFailedTitle => 'تعذّر إكمال البداية الجديدة';

  @override
  String get migrationFreshStartFailedSubtitle =>
      'تم الاحتفاظ ببياناتك السابقة. أعد محاولة البدء من جديد، أو أغلق التطبيق وأعد فتحه.';

  @override
  String get imageExportPreparing => 'جارٍ تحضير الصورة…';

  @override
  String imageExportDiagrams(int completed, int total) {
    return 'جارٍ تحضير المخططات $completed/$total…';
  }

  @override
  String imageExportCapturing(int completed, int total) {
    return 'جارٍ التقاط الصورة $completed/$total…';
  }

  @override
  String get imageExportProcessing => 'جارٍ دمج الصورة وتحضير المعاينة…';

  @override
  String get imageExportSaving => 'جارٍ حفظ الصورة…';

  @override
  String get backupEncryptionTitle => 'تشفير النسخ الاحتياطية';

  @override
  String get backupEncryptionOffHint =>
      'النسخ الاحتياطية غير المشفّرة يمكن لأي شخص يملك الملف قراءتها.';

  @override
  String get backupEncryptionOnHint =>
      'النسخ الاحتياطية مشفّرة. أدخل كلمة المرور مرة أخرى بعد إعادة تشغيل التطبيق.';

  @override
  String get backupEncryptionPasswordHint =>
      'احفظ كلمة المرور هذه في مكان آمن. ستحتاجها لاستعادة النسخ الاحتياطية على جهاز آخر.';

  @override
  String get backupEncryptionPassword => 'كلمة المرور';

  @override
  String get backupEncryptionConfirmPassword => 'تأكيد كلمة المرور';

  @override
  String get backupEncryptionMismatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get backupEncryptionShowPassword => 'إظهار كلمة المرور';

  @override
  String get backupEncryptionHidePassword => 'إخفاء كلمة المرور';

  @override
  String get backupEncryptionUnlockTitle => 'نسخة احتياطية مشفّرة';

  @override
  String get backupEncryptionUnlockHint =>
      'أدخل كلمة المرور المستخدمة لإنشاء هذه النسخة الاحتياطية.';

  @override
  String get backupEncryptionUnlock => 'فتح القفل';

  @override
  String get backupEncryptionFailed =>
      'كلمة المرور غير صحيحة، أو النسخة الاحتياطية تالفة. حاول مرة أخرى أو ألغِ.';

  @override
  String get backupEncryptionInvalid =>
      'النسخة الاحتياطية المشفّرة غير مكتملة أو غير صالحة.';

  @override
  String get backupEncryptionUnsupported =>
      'هذه النسخة الاحتياطية المشفّرة تتطلب إصدارًا أحدث من Kelivo.';

  @override
  String get backupProgressEncrypting => 'جارٍ تشفير النسخة الاحتياطية';

  @override
  String get backupProgressDecrypting => 'جارٍ فك تشفير النسخة الاحتياطية';

  @override
  String get mcpPageStatusFailed => 'فشل الاتصال';

  @override
  String mcpPageCardToolsShort(int enabled, int total) {
    return 'الأدوات $enabled/$total';
  }

  @override
  String mcpPageSelectServer(String name) {
    return 'تحديد $name';
  }

  @override
  String get mcpIconTitle => 'أيقونة الخادم';

  @override
  String get mcpIconInvalid =>
      'تعذّر استخدام هذه الصورة. اختر صورة صالحة لا يتجاوز حجمها 10 MB.';

  @override
  String get mcpSelectServers => 'تحديد الخوادم';

  @override
  String get mcpMoveToGroup => 'نقل إلى مجموعة';

  @override
  String get mcpRenameGroup => 'إعادة تسمية المجموعة';

  @override
  String get mcpDeleteGroupConfirm =>
      'سيتم نقل الخوادم في هذه المجموعة إلى «أخرى». لن تُحذف الخوادم.';

  @override
  String get mcpGroupNameInvalid => 'استخدم اسم مجموعة غير فارغ وفريدًا.';

  @override
  String get mcpEnableSelected => 'تفعيل';

  @override
  String get mcpDisableSelected => 'تعطيل';

  @override
  String mcpDeleteSelectedConfirm(int count) {
    return 'حذف $count من الخوادم المحددة؟';
  }

  @override
  String get browserTitle => 'المتصفح';

  @override
  String get browserSearchHint => 'ابحث أو أدخل عنوان موقع';

  @override
  String get browserStartTitle => 'إلى أين بعد ذلك؟';

  @override
  String get browserStartSubtitle =>
      'تصفّح بحرية. ودع وكيلك يساعدك عند الحاجة.';

  @override
  String get browserNewTab => 'تبويب جديد';

  @override
  String get browserTabs => 'التبويبات';

  @override
  String get browserCloseTab => 'إغلاق التبويب';

  @override
  String get browserClose => 'إغلاق المتصفح';

  @override
  String get browserBack => 'رجوع';

  @override
  String get browserForward => 'تقدّم';

  @override
  String get browserReload => 'إعادة التحميل';

  @override
  String get browserStop => 'إيقاف التحميل';

  @override
  String get browserMore => 'المزيد';

  @override
  String get browserBookmarks => 'الإشارات المرجعية';

  @override
  String get browserHistory => 'السجل';

  @override
  String get browserSettings => 'إعدادات المتصفح';

  @override
  String get browserAddBookmark => 'إضافة إشارة مرجعية';

  @override
  String get browserRemoveBookmark => 'إزالة الإشارة المرجعية';

  @override
  String get browserNoBookmarks => 'أماكنك المفضلة، كلها في مكان واحد.';

  @override
  String get browserNoHistory => 'يظهر سجل تصفحك هنا.';

  @override
  String get browserSearchLibrary => 'البحث في الصفحات المحفوظة';

  @override
  String get browserClearHistory => 'مسح السجل';

  @override
  String get browserClearHistoryConfirm =>
      'حذف كل سجل التصفح؟ سيتم الاحتفاظ بالإشارات المرجعية.';

  @override
  String get browserToday => 'اليوم';

  @override
  String get browserYesterday => 'أمس';

  @override
  String get browserDelete => 'حذف';

  @override
  String get browserCancel => 'إلغاء';

  @override
  String get browserDone => 'تم';

  @override
  String get browserFind => 'البحث في الصفحة';

  @override
  String get browserFindPreviousMatch => 'التطابق السابق';

  @override
  String get browserFindNextMatch => 'التطابق التالي';

  @override
  String get browserFindHint => 'البحث عن نص';

  @override
  String get browserSearchEngine => 'محرك البحث';

  @override
  String get browserDesktopMode => 'موقع سطح المكتب';

  @override
  String get browserDesktopModeDescription =>
      'إعادة تحميل الصفحات المفتوحة بوكيل مستخدم لسطح المكتب.';

  @override
  String get browserRestoreTabs => 'استعادة التبويبات';

  @override
  String get browserRestoreTabsDescription =>
      'إعادة فتح تبويباتك عند بدء Kelivo.';

  @override
  String get browserSaveHistory => 'حفظ السجل';

  @override
  String get browserSaveHistoryDescription =>
      'الاحتفاظ بسجل محلي للصفحات التي تزورها.';

  @override
  String get browserClearData => 'مسح بيانات المواقع';

  @override
  String get browserClearDataConfirm =>
      'مسح ملفات تعريف الارتباط والتخزين والذاكرة المؤقتة وإغلاق كل التبويبات؟ سيتم تسجيل خروجك من المواقع.';

  @override
  String get browserDataCleared => 'تم مسح بيانات المواقع';

  @override
  String get browserAgentControl => 'تحكم الوكيل';

  @override
  String get browserAgentWorking => 'الذكاء الاصطناعي يعمل';

  @override
  String get browserTakeOver => 'تولّي التحكم';

  @override
  String get browserAgentPaused => 'إجراءات الذكاء الاصطناعي متوقفة مؤقتًا';

  @override
  String get browserAllowAgent => 'السماح بالمتابعة';

  @override
  String get browserAgentDescription =>
      'أرسل مهمة في المحادثة ليستخدم الذكاء الاصطناعي المتصفح. السماح بالمتابعة يزيل الإيقاف المؤقت فقط؛ ولا يرسل رسالة أو يبدأ مهمة.';

  @override
  String get browserOpenExternal => 'فتح في المتصفح الافتراضي';

  @override
  String get browserCopyLink => 'نسخ الرابط';

  @override
  String get browserLinkCopied => 'تم نسخ الرابط';

  @override
  String get browserUnsupported => 'المتصفح المدمج غير متاح على هذه المنصة.';

  @override
  String get browserStorageUnsupported =>
      'يتطلب تطبيق مساحة العمل هذا Android System WebView أو Microsoft Edge WebView2 Runtime بالإصدار 152 أو أحدث. حدّث محرك المتصفح وحاول مرة أخرى.';

  @override
  String get browserLoadFailed => 'تعذّر تحميل هذه الصفحة';

  @override
  String get browserRetry => 'حاول مرة أخرى';

  @override
  String get browserFavorites => 'المفضلة';

  @override
  String get browserEditBookmark => 'تعديل الإشارة المرجعية';

  @override
  String get browserBookmarkTitle => 'العنوان';

  @override
  String get browserBookmarkUrl => 'الموقع';

  @override
  String get browserSave => 'حفظ';

  @override
  String get browserDownloads => 'التنزيلات';

  @override
  String get browserNoDownloads => 'تظهر الملفات المُنزّلة هنا.';

  @override
  String get browserDownloadCancel => 'إلغاء التنزيل';

  @override
  String get browserOpenDownload => 'فتح الملف';

  @override
  String get browserDownloadFailed => 'فشل التنزيل';

  @override
  String get browserAgentEnableHint =>
      'فعّل أداة المتصفح من أدوات المحادثة، ثم اسمح بالتحكم هنا.';

  @override
  String get browserSessionRequired =>
      'افتح المتصفح من محادثة للسماح بتحكم الوكيل.';

  @override
  String get browserDownloadCancelled => 'أُلغي';

  @override
  String get browserAgentEnabled => 'السماح للمساعد بالوصول إلى المتصفح';

  @override
  String get browserAgentEnabledDescription =>
      'يمكن للمساعدين المفعّلين التصفح والتفاعل مع الصفحات في هذا المتصفح.';

  @override
  String get browserToolTitle => 'التحكم في المتصفح';

  @override
  String get browserToolSubtitle =>
      'التصفح والتفاعل مع الصفحات المسجّل الدخول إليها. فعّل «تحكم الوكيل» في إعدادات المتصفح أولًا.';

  @override
  String get browserOpen => 'فتح المتصفح';

  @override
  String get browserInvalidUrl => 'أدخل عنوان موقع HTTP أو HTTPS صالحًا.';

  @override
  String get browserClearDataUnavailable =>
      'مسح كل بيانات المواقع غير مدعوم في محرك متصفح Windows.';

  @override
  String get browserSurfaceStyle => 'نمط السطح';

  @override
  String get browserSurfaceLiquid => 'زجاج سائل';

  @override
  String get browserSurfaceFrosted => 'مُعتّم';

  @override
  String get browserSurfaceSolid => 'ثابت';

  @override
  String get browserPageOptions => 'خيارات الصفحة';

  @override
  String get browserAskAi => 'دع الذكاء الاصطناعي يعمل على هذه الصفحة';

  @override
  String get browserAskAiHint => 'عُد إلى المحادثة، وأضف طلبك، ثم أرسله.';

  @override
  String get browserAskAiCurrentPage => 'صفحة المتصفح الحالية';

  @override
  String get browserAskAiUnavailable =>
      'هذه المحادثة غير متاحة. افتح المتصفح من محادثة أولًا.';

  @override
  String get browserAskAiEditing =>
      'أنهِ تعديل الرسالة الحالية أو ألغِه قبل إضافة مهمة للصفحة.';

  @override
  String get browserAskAiAssistantDisabled =>
      'فعّل «التحكم في المتصفح» في أدوات هذا المساعد أولًا.';

  @override
  String get browserAskAiBrowserDisabled =>
      'اسمح للمساعدين باستخدام المتصفح من إعدادات المتصفح أولًا.';

  @override
  String browserAskAiDraft(String page) {
    return 'يُرجى استخدام المتصفح للعمل على هذه الصفحة:\n$page\n\nطلبي: ';
  }

  @override
  String get browserOpenFullPage => 'فتح في صفحة كاملة';

  @override
  String get browserClosePanel => 'إغلاق لوحة المتصفح';

  @override
  String get browserSearchTabs => 'البحث في التبويبات';

  @override
  String browserTabsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تبويبًا',
      few: '$count تبويبات',
      two: 'تبويبان',
      one: 'تبويب واحد',
    );
    return '$_temp0';
  }

  @override
  String get browserOpenInSidebar => 'فتح في الشريط الجانبي';

  @override
  String get browserUserAgent => 'وكيل المستخدم';

  @override
  String get browserUserAgentMobile => 'جوال';

  @override
  String get browserUserAgentDesktop => 'سطح المكتب';

  @override
  String get browserUserAgentCustom => 'مخصص';

  @override
  String get browserUserAgentHint => 'أدخل User-Agent مخصصًا';

  @override
  String get browserUserAgentInvalid =>
      'استخدم سطرًا واحدًا لا يتجاوز 2048 حرف ASCII قابلًا للطباعة.';

  @override
  String get browserUserAgentDescription =>
      'التغييرات تعيد تحميل صفحة الويب الحالية.';

  @override
  String browserStepsShowEarlier(int count) {
    return '$count خطوة سابقة';
  }

  @override
  String get browserOpenThisPage => 'فتح في المتصفح';

  @override
  String get browserGroupToggleSemantics => 'إظهار خطوات المتصفح أو إخفاؤها';

  @override
  String get browserStepGroupTitle => 'التصفح';

  @override
  String browserStepCount(int count) {
    return '$count خطوة';
  }

  @override
  String browserStepCurrent(int count) {
    return 'الخطوة $count';
  }

  @override
  String browserActionFailedCount(int count) {
    return '· فشل $count';
  }

  @override
  String browserActionFailed(String action) {
    return 'فشل $action';
  }

  @override
  String get browserCardOpen => 'فتح';

  @override
  String get browserCardEnable => 'تفعيل';

  @override
  String browserCardRunning(String action) {
    return '$action…';
  }

  @override
  String get browserCardLive => 'مباشر';

  @override
  String get browserCardOpenFailed => 'تعذّر فتح الصفحة';

  @override
  String get browserCardBlankPage => 'صفحة فارغة';

  @override
  String browserCardTabCount(int count) {
    return '$count تبويب';
  }

  @override
  String get browserActionOpen => 'فتح صفحة';

  @override
  String get browserActionNewTab => 'تبويب جديد';

  @override
  String get browserActionRender => 'عرض الصفحة';

  @override
  String get browserActionExtract => 'استخراج النص';

  @override
  String get browserActionSnapshot => 'قراءة بنية الصفحة';

  @override
  String get browserActionClick => 'نقر';

  @override
  String get browserActionType => 'كتابة';

  @override
  String get browserActionPress => 'ضغط مفتاح';

  @override
  String get browserActionScroll => 'تمرير';

  @override
  String get browserActionWait => 'انتظار';

  @override
  String get browserActionBack => 'رجوع';

  @override
  String get browserActionForward => 'تقدّم';

  @override
  String get browserActionReload => 'إعادة التحميل';

  @override
  String get browserActionEvaluate => 'تشغيل سكربت';

  @override
  String get browserActionSwitchTab => 'تبديل التبويب';

  @override
  String get browserActionCloseTab => 'إغلاق التبويب';

  @override
  String get browserActionListTabs => 'عرض التبويبات';

  @override
  String get browserActionUnknown => 'إجراء متصفح';

  @override
  String browserMetaChars(String count) {
    return '$count حرف';
  }

  @override
  String browserMetaElements(int count) {
    return '$count عنصر';
  }

  @override
  String get browserErrAgentDisabled => 'التحكم في المتصفح معطّل';

  @override
  String get browserErrStaleRef => 'العنصر قديم؛ يجب إعادة قراءة الصفحة';

  @override
  String get browserErrNotVisible => 'العنصر مخفي أو مغطى';

  @override
  String get browserErrNotFound => 'العنصر غير موجود';

  @override
  String get browserErrTimeout => 'انتهت مهلة تحميل الصفحة';

  @override
  String get browserErrHumanControl => 'أنت تتحكم في المتصفح';

  @override
  String get browserErrTabClosed => 'تم إغلاق التبويب';

  @override
  String get browserErrGeneric => 'فشل الإجراء';

  @override
  String get browserDirectionUp => 'أعلى';

  @override
  String get browserDirectionDown => 'أسفل';

  @override
  String get browserDirectionLeft => 'يسار';

  @override
  String get browserDirectionRight => 'يمين';

  @override
  String browserMetaTabs(int count) {
    return '$count تبويب';
  }

  @override
  String get browserTabsCurrentConversation => 'هذه المحادثة';

  @override
  String get browserTabsAll => 'كل التبويبات';

  @override
  String get browserTabsUnassigned => 'التبويبات الشخصية';

  @override
  String get browserTabsUnknownConversation => 'محادثة أخرى';

  @override
  String get browserTabsEmptyConversation =>
      'لا توجد تبويبات هنا بعد. افتح صفحة أو اختر تبويبًا من «كل التبويبات».';

  @override
  String get browserTabsNoResults => 'لا توجد تبويبات مطابقة';

  @override
  String get browserMoveToConversation => 'نقل إلى هذه المحادثة';

  @override
  String get browserReopenInConversation => 'إعادة الفتح في هذه المحادثة';

  @override
  String get browserTabBusy =>
      'ما زال أحد المساعدين يستخدم هذه الصفحة. انتظر حتى ينتهي أو أوقف المهمة قبل نقلها.';

  @override
  String get browserLiveViewLimit =>
      'كل موارد المتصفح قيد الاستخدام. حاول مرة أخرى عند انتهاء مهمة، أو أغلق صفحة غير مستخدمة.';

  @override
  String get browserAskAiInOwnerConversation =>
      'اسأل الذكاء الاصطناعي في المحادثة المالكة';

  @override
  String get displaySettingsPageShowBrowserPageCardsTitle =>
      'إظهار بطاقات صفحات الويب';

  @override
  String get browserObserverHint =>
      'الذكاء الاصطناعي يستخدم هذه الصفحة. اختر «تولّي التحكم» للتفاعل.';

  @override
  String get genuiSurfaceTitle => 'واجهة تفاعلية';

  @override
  String get genuiStatusStreaming => 'جارٍ التوليد';

  @override
  String get genuiStatusInterrupted => 'توقف';

  @override
  String get genuiStatusUnsaved => 'غير محفوظ';

  @override
  String get genuiStatusUnsavedRetry => 'اضغط لإعادة محاولة الحفظ';

  @override
  String get genuiReadOnlyUntilComplete => 'متاح عند انتهاء التوليد';

  @override
  String get genuiReadOnlySnapshot => 'لقطة للقراءة فقط';

  @override
  String genuiPendingNode(String id) {
    return 'بانتظار $id';
  }

  @override
  String get genuiViewSource => 'عرض المصدر';

  @override
  String get genuiCopySource => 'نسخ المصدر';

  @override
  String get genuiExpand => 'توسيع';

  @override
  String get genuiExpandedStub => 'قيد التعديل في العرض الموسّع';

  @override
  String get genuiMore => 'المزيد';

  @override
  String get genuiReset => 'إعادة إلى الافتراضي';

  @override
  String get genuiRepair => 'إصلاح الواجهة';

  @override
  String get genuiInvalidTitle => 'لا يمكن عرض هذه الواجهة';

  @override
  String genuiNodesFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لا يمكن عرض $count عنصر',
      one: 'لا يمكن عرض عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String genuiErrorLine(int line) {
    return 'السطر $line';
  }

  @override
  String get genuiValueUnavailable => 'لا توجد قيمة';

  @override
  String get genuiFormulaInvalid => 'لا يمكن عرض هذه الصيغة';

  @override
  String get genuiNodeUnavailable => 'هذا المكوّن غير متاح';

  @override
  String get genuiErrorHeader => 'ترويسة واجهة غير صالحة';

  @override
  String get genuiErrorVersion => 'إصدار لغة واجهة غير مدعوم';

  @override
  String get genuiErrorCatalog => 'كتالوج مكوّنات غير مدعوم';

  @override
  String get genuiErrorRoot => 'المكوّن الجذر مفقود أو غير صالح';

  @override
  String get genuiErrorSyntax => 'صياغة تعريف غير صالحة';

  @override
  String get genuiErrorDuplicateSymbol => 'اسم معرّف أكثر من مرة';

  @override
  String get genuiErrorDuplicateProperty => 'خاصية معرّفة أكثر من مرة';

  @override
  String get genuiErrorReservedName => 'هذا الاسم محجوز';

  @override
  String genuiErrorUnknownComponent(String detail) {
    return 'مكوّن غير معروف $detail';
  }

  @override
  String genuiErrorUnknownProperty(String detail) {
    return 'خاصية غير معروفة $detail';
  }

  @override
  String genuiErrorMissingProperty(String detail) {
    return 'الخاصية المطلوبة $detail مفقودة';
  }

  @override
  String get genuiErrorBinding => 'ربط إدخال قابل للكتابة غير صالح';

  @override
  String get genuiErrorReference => 'مرجع مكوّن غير صالح';

  @override
  String get genuiErrorMissingReference => 'المحتوى المُشار إليه لم يُعرّف';

  @override
  String get genuiErrorDependency => 'لا يمكن عرض المحتوى المطلوب';

  @override
  String get genuiErrorCycle => 'المراجع الدائرية غير مدعومة';

  @override
  String get genuiErrorDuplicateParent => 'لا يمكن أن يكون للمكوّن أبوان';

  @override
  String get genuiErrorUnreachableNode => 'هذا المكوّن خارج شجرة الجذر';

  @override
  String get genuiErrorType => 'نوع القيمة غير متوافق';

  @override
  String get genuiErrorValue => 'القيمة خارج الخيارات أو النطاق المدعوم';

  @override
  String get genuiErrorSourceBudget => 'مصدر الواجهة يتجاوز حد الحجم';

  @override
  String get genuiErrorDeclarationBudget => 'تعريف يتجاوز حد الحجم';

  @override
  String get genuiErrorDeclarationCount => 'تعريفات كثيرة جدًا';

  @override
  String get genuiErrorComponentCount => 'مكوّنات كثيرة جدًا';

  @override
  String get genuiErrorInputCount => 'مدخلات كثيرة جدًا';

  @override
  String get genuiErrorComponentDepth => 'المكوّنات متداخلة بعمق كبير جدًا';

  @override
  String get genuiErrorExpressionDepth => 'الحساب متداخل بعمق كبير جدًا';

  @override
  String get genuiErrorFunction => 'دالة حساب غير معروفة';

  @override
  String get genuiErrorAction => 'إجراء غير مدعوم';

  @override
  String get genuiErrorNestedSample => 'أخذ العيّنات المتداخل غير مدعوم';

  @override
  String get genuiErrorSample => 'نطاق أو عدد عيّنات غير صالح';

  @override
  String get genuiErrorDataBudget => 'البيانات تتجاوز الحجم المدعوم';

  @override
  String get genuiErrorRowKey => 'تحتاج الصفوف إلى مفاتيح فريدة غير فارغة';

  @override
  String get genuiErrorDomain => 'القيمة خارج مجال الدالة';

  @override
  String get genuiErrorDivisionByZero => 'القسمة على صفر غير معرّفة';

  @override
  String get genuiErrorNonFinite => 'نتج عن الحساب رقم غير منتهٍ';

  @override
  String get genuiErrorOperationsBudget => 'تجاوز الحساب حد العمليات';

  @override
  String genuiMetricTrend(String value) {
    return 'التغيّر $value';
  }

  @override
  String genuiFormErrorsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حقل تحتاج انتباهك',
      one: 'حقل واحد يحتاج انتباهك',
    );
    return '$_temp0';
  }

  @override
  String get genuiFieldRequired => 'مطلوب';

  @override
  String genuiNumberRange(String min, String max) {
    return 'النطاق $min–$max';
  }

  @override
  String genuiNumberMinimum(String min) {
    return 'الحد الأدنى $min';
  }

  @override
  String genuiNumberMaximum(String max) {
    return 'الحد الأقصى $max';
  }

  @override
  String genuiFieldTooShort(int min) {
    return '$min أحرف على الأقل';
  }

  @override
  String genuiFieldTooLong(int max) {
    return '$max حرف على الأكثر';
  }

  @override
  String get genuiInvalidNumber => 'أدخل رقمًا كاملًا ومنتهيًا';

  @override
  String get genuiChooseOption => 'اختر خيارًا';

  @override
  String get genuiFinishComposing => 'أكمل الكتابة قبل المتابعة';

  @override
  String genuiActionDisabledDep(String id) {
    return 'معطّل: يعتمد على $id الذي لا يمكن عرضه';
  }

  @override
  String get genuiActionUnavailable => 'هذا الإجراء غير متاح في هذا العرض';

  @override
  String get genuiActionDisabled => 'معطّل بواسطة هذه الواجهة';

  @override
  String get genuiFormUnavailable => 'هذا النموذج يحتوي على محتوى لا يمكن عرضه';

  @override
  String genuiDecrease(String label) {
    return 'تقليل $label';
  }

  @override
  String genuiIncrease(String label) {
    return 'زيادة $label';
  }

  @override
  String genuiCharacterCount(int used, int max) {
    return '$used / $max حرف';
  }

  @override
  String get genuiBlockLimit =>
      'حتى 3 كتل واجهة لكل رسالة؛ ويُعرض الباقي كمصدر';

  @override
  String get genuiChartLine => 'مخطط خطي';

  @override
  String get genuiChartArea => 'مخطط مساحي';

  @override
  String get genuiChartBar => 'مخطط أعمدة';

  @override
  String get genuiChartScatter => 'مخطط انتشار';

  @override
  String get genuiChartPie => 'مخطط دائري';

  @override
  String get genuiChartDonut => 'مخطط حلقي';

  @override
  String get genuiChartEmpty => 'لا توجد بيانات في هذا النطاق';

  @override
  String get genuiChartAllHidden =>
      'كل السلاسل مخفية. استخدم وسيلة الإيضاح لإظهار إحداها.';

  @override
  String genuiChartSummary(String kind, int series, int points, int missing) {
    String _temp0 = intl.Intl.pluralLogic(
      series,
      locale: localeName,
      other: '$series سلسلة',
      one: 'سلسلة واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      points,
      locale: localeName,
      other: '$points صف بيانات',
      one: 'صف بيانات واحد',
    );
    String _temp2 = intl.Intl.pluralLogic(
      missing,
      locale: localeName,
      other: '$missing قيمة مفقودة',
      one: 'قيمة مفقودة واحدة',
    );
    return '$kind، $_temp0، $_temp1، $_temp2 (غير موصولة ولا مستبدلة بصفر).';
  }

  @override
  String genuiChartPieSummary(String kind, int count, String total) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصر',
      one: 'عنصر واحد',
    );
    return '$kind، $_temp0، الإجمالي $total.';
  }

  @override
  String get genuiChartDomainGap => 'غير معرّف';

  @override
  String genuiChartDomainSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نقطة عيّنة غير معرّفة',
      one: 'نقطة عيّنة واحدة غير معرّفة',
    );
    return '$_temp0؛ الفجوات المظللة غير موصولة.';
  }

  @override
  String genuiChartShowSeries(String name) {
    return 'إظهار $name';
  }

  @override
  String genuiChartHideSeries(String name) {
    return 'إخفاء $name';
  }

  @override
  String get genuiChartKeyboardHint =>
      'اليسار واليمين لاختيار صف بيانات. الأعلى والأسفل لاختيار سلسلة. Escape لمسح التحديد.';

  @override
  String get genuiChartTotal => 'الإجمالي';

  @override
  String get genuiChartFieldsError =>
      'اختر حقلًا للمحور X ومن حقل إلى أربعة حقول مختلفة للمحور Y.';

  @override
  String get genuiChartRecordsError => 'يجب أن تكون بيانات المخطط قائمة سجلات.';

  @override
  String get genuiChartXError =>
      'يجب أن تكون قيم X كلها أرقامًا أو كلها نصوصًا. مخططات الانتشار تتطلب أرقامًا.';

  @override
  String get genuiChartYError =>
      'يجب أن تكون حقول Y موجودة وتحتوي أرقامًا أو قيمًا مفقودة.';

  @override
  String get genuiChartPieError =>
      'يجب أن تكون قيم المخطط الدائري غير سالبة وأن يكون مجموعها منتهيًا وأكبر من صفر.';

  @override
  String genuiChartMissingValues(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count قيمة مفقودة؛ ولا تُستبدل بصفر.',
      one: 'قيمة واحدة مفقودة؛ ولا تُستبدل بصفر.',
    );
    return '$_temp0';
  }

  @override
  String get genuiChartNoVisibleValues =>
      'السلاسل المحددة لا تحتوي قيمًا للرسم.';

  @override
  String genuiChartUnit(String unit) {
    return 'الوحدة: $unit';
  }

  @override
  String get genuiSomeValuesUnavailable => 'بعض القيم غير متاحة';

  @override
  String get genuiViewChart => 'المخطط';

  @override
  String get genuiViewData => 'البيانات';

  @override
  String get genuiTableFilterHint => 'تصفية النص الظاهر';

  @override
  String genuiTableRows(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صفًا',
      few: '$count صفوف',
      two: 'صفان',
      one: 'صف واحد',
    );
    return '$_temp0';
  }

  @override
  String genuiTablePageInfo(int from, int to, int total) {
    return 'الصفوف $from–$to من $total';
  }

  @override
  String genuiTablePerPage(int n) {
    return '$n/صفحة';
  }

  @override
  String get genuiTableEmpty => 'لا توجد صفوف مطابقة';

  @override
  String get genuiSortAsc => 'مرتّب تصاعديًا';

  @override
  String get genuiSortDesc => 'مرتّب تنازليًا';

  @override
  String get genuiSortNone => 'غير مرتّب';

  @override
  String get genuiValueTrue => 'صحيح';

  @override
  String get genuiValueFalse => 'خطأ';

  @override
  String get genuiTablePreviousPage => 'الصفحة السابقة';

  @override
  String get genuiTableNextPage => 'الصفحة التالية';

  @override
  String get genuiTableCellsError =>
      'يجب أن تحتوي بيانات الجدول على سجلات بقيم بسيطة منتهية أو قيم مفقودة.';

  @override
  String get genuiTableColumnsError =>
      'اختر من حقل إلى ثمانية حقول مختلفة مع تسميات وعدد خانات عشرية اختياري من 0 إلى 10.';

  @override
  String get genuiTableRowKeyError => 'يحتاج كل صف إلى مفتاح بسيط غير فارغ.';

  @override
  String get genuiViewStateFailed =>
      'تغيير العرض هذا يتجاوز حد الحالة المحفوظة. اختصر حقلًا أو أعد تعيين الواجهة وحاول مرة أخرى.';

  @override
  String get genuiAttachState => 'إرفاق الحالة الحالية';

  @override
  String get genuiChipExactText => 'النص الدقيق الذي سيُرسل (مُجمّد)';

  @override
  String get genuiChipStale => 'المصدر غير متاح — أزله أو أرفقه مرة أخرى';

  @override
  String get genuiChipRemove => 'إزالة الواجهة المرفقة';

  @override
  String get genuiReplaceTitle => 'استبدال الواجهة المرفقة؟';

  @override
  String get genuiReplaceBody => 'يمكن للمسودة أن تحمل حالة واجهة واحدة.';

  @override
  String get genuiReplaceCurrent => 'الحالية';

  @override
  String get genuiReplaceNew => 'الاستبدال بـ';

  @override
  String get genuiReplaceConfirm => 'استبدال';

  @override
  String get genuiMergeTitle => 'إضافة إلى مسودتك؟';

  @override
  String get genuiMergeConfirm => 'إضافة';

  @override
  String get genuiContextEmpty => 'لم تُرفق أي حقول معاملات أو نتائج.';

  @override
  String get genuiContextOmitted => '[تم حذف بعض الحقول أو صفوف البيانات.]';

  @override
  String get genuiChipOmitted =>
      'حالة الواجهة المرفقة سابقًا غير متاحة ولم تُضمَّن.';

  @override
  String get genuiDraftChanged => 'تغيّرت مسودتك. حاول الإرفاق مرة أخرى.';

  @override
  String get genuiRepairDraft =>
      'يُرجى إصلاح هذه الواجهة باستخدام بيانات التشخيص ومقتطفات المصدر أدناه.';

  @override
  String get genuiCopySourceMarkdown => 'نسخ المصدر / Markdown';

  @override
  String get genuiTextFailed => 'تعذّر قراءة حالة الواجهة. حاول مرة أخرى.';

  @override
  String get genuiCopyLimit => 'النص يتجاوز حد النسخ 64 KiB. حدّد جزءًا أصغر.';

  @override
  String get genuiExportSnapshot => 'تصدير لقطة للقراءة فقط';

  @override
  String get genuiExpandedSharedState => 'يشارك نفس الحالة مع الرسالة';

  @override
  String get genuiExportTooLarge =>
      'هذه الصورة تتجاوز 16 ميغابكسل. حدّد رسائل أقل أو صدّر واجهة أصغر.';

  @override
  String get genuiWebTitle => 'معاينة ويب';

  @override
  String get genuiWebOpen => 'فتح';

  @override
  String get genuiWebNotReady => 'يمكن فتحها بعد انتهاء التوليد';

  @override
  String get genuiWebInvalidMeta => 'ترويسة غير صالحة؛ لم يتم التحميل';

  @override
  String get genuiWebSandboxNote => 'معاينة معزولة · تُحذف عند الإغلاق';

  @override
  String get genuiWebUnsupported =>
      'معاينات الويب غير مدعومة على هذه المنصة. صدّرها لفتحها في متصفح.';

  @override
  String get genuiWebExportHtml => 'تصدير HTML';

  @override
  String get genuiWebInfo => 'معلومات المعاينة';

  @override
  String get genuiWebCspNote =>
      'CSP: default-src \'none\' · وصول مقيد للشبكة · حالة صفحة معزولة';

  @override
  String get genuiWebFailed =>
      'فشلت تهيئة المعاينة أو تحميلها. اعرض مصدرها أو انسخه.';

  @override
  String get genuiWebEmpty => 'لا يوجد مستند HTML بعد الترويسة';

  @override
  String get genuiWebBlockLimit =>
      'حتى 3 معاينات ويب لكل رسالة؛ ويُعرض الباقي كمصدر';

  @override
  String get genuiWebCloseFailed =>
      'تعذّر التأكد من إغلاق المعاينة السابقة. أعد تشغيل التطبيق قبل فتح أخرى.';

  @override
  String get displaySettingsShowGenUiHeader =>
      'إظهار شريط عنوان الواجهة التفاعلية';

  @override
  String get displaySettingsShowGenUiHeaderSubtitle =>
      'أخفِه لرسالة أنظف. يبقى المصدر والإجراءات في القائمة أسفل الواجهة.';

  @override
  String get genuiClearFilter => 'مسح التصفية';

  @override
  String get genuiClearSelection => 'مسح التحديد';

  @override
  String get chatInputBarQueuedPausedReason =>
      'الضغط ما زال قيد التشغيل، لذا لن تُرسل هذه تلقائيًا.';

  @override
  String get contextChanged =>
      'تغيّرت المحادثة. افتح هذا مرة أخرى وأكّد النطاق قبل المتابعة.';

  @override
  String get contextOperationSuperseded => 'استُبدل بملخص لاحق';

  @override
  String get compressIncludeAttachments => 'نص المرفقات ونتائج الأدوات';

  @override
  String contextEditCharacters(int count) {
    return '$count حرف';
  }

  @override
  String get compressOverSnack =>
      'قد تتجاوز النتيجة نافذة نموذج المحادثة. يمكنك مراجعة الملخص وتطبيقه.';

  @override
  String get contextSummaryHint =>
      'هذا هو الملخص الذي سيراه النموذج بعد ذلك. الحفظ يغيّر الملخص فقط، وليس الردود الموجودة. المرفقات تساهم فقط بالنص المستخرج مسبقًا؛ ولا تُعاد قراءة الصور.';

  @override
  String get compressAdvanced => 'متقدم';

  @override
  String get compressTaskWaiting => 'بانتظار الرد الحالي';

  @override
  String get contextBudgetExceeded =>
      'مع هذا الملخص، ستتجاوز الرسالة التالية حد النموذج. اختصر الملخص، أو اضغط مرة أخرى، أو انتقل إلى نموذج بسياق أكبر.';

  @override
  String get contextManualSupplement =>
      'تضمين الملخصات المعدّلة يدويًا كإضافات';

  @override
  String get contextDetailEdited => 'معدّل يدويًا';

  @override
  String get contextSourceLabel => 'مُدخل الملخص';

  @override
  String get contextImpactSourceTitle => 'تغيير نص أصلي موجود مسبقًا في ملخص؟';

  @override
  String get chatInputBarQueuedCompressionFailed =>
      'فشل الضغط، لذا لن تُرسل هذه الرسالة تلقائيًا.';

  @override
  String contextTokenInfo(int before, int after) {
    return 'مُدخل الملخص ≈ $before رمز ← الملخص ≈ $after رمز';
  }

  @override
  String get worldBookTransferFailed =>
      'تعذّر حفظ العناصر. يُرجى المحاولة مرة أخرى.';

  @override
  String contextDetailKeptCount(int count) {
    return 'آخر $count رسالة مستخدم مع الردود والأدوات';
  }

  @override
  String get toolPermissionRequestApproval => 'طلب الموافقة';

  @override
  String get compressNothingNew => 'لا يوجد جديد للضغط منذ المرة السابقة.';

  @override
  String get browserActionScreenshot => 'التقاط لقطة شاشة';

  @override
  String get displaySettingsPageIosNativeSelectionMenuSubtitle =>
      'ينطبق على الإدخال والرسائل. أوقفه إذا كانت القوائم بطيئة.';

  @override
  String contextUndoneSnack(String from, String to) {
    return 'تم التراجع · $from ← $to';
  }

  @override
  String get toolApprovalByFullAccess => 'شُغّل تلقائيًا';

  @override
  String get displaySettingsPageAutoScrollSubtitle =>
      'أثناء التدفق، يتبع المحتوى الجديد عندما تكون في الأسفل. التمرير لأعلى يوقف المتابعة حتى تعود للأسفل. عند الإيقاف، لا يتم التمرير تلقائيًا للمحتوى الجديد.';

  @override
  String get toolApprovalRealTarget => 'الهدف الفعلي';

  @override
  String get compressTaskRetry => 'إعادة المحاولة';

  @override
  String get wsDeniedPathOutside => 'الهدف خارج المنطقة المصرّح بها. مرفوض.';

  @override
  String contextImpactSaveConfirm(int count) {
    return 'حفظ، والتراجع عن $count من العمليات المرتبطة التالية';
  }

  @override
  String get contextRestore => 'استعادة';

  @override
  String compressUsageOriginal(String value) {
    return 'كان $value';
  }

  @override
  String toolApprovalPendingKind(String kind) {
    return 'بانتظار الموافقة · $kind';
  }

  @override
  String get contextTaskApplying => 'جارٍ استخدام هذا الملخص';

  @override
  String get storageSpaceImagesHint =>
      'حذف الصور يؤثر على سجل المحادثات ونتائج الأدوات. الصور الرمزية والخلفيات المستخدمة محمية.';

  @override
  String get displaySettingsPageIosNativeSelectionMenuTitle =>
      'قائمة التحديد الأصلية في iOS 26+';

  @override
  String get worldBookMoveEntries => 'نقل إلى…';

  @override
  String get compressReread => 'الرجوع إلى الأصول المضغوطة';

  @override
  String get chatInputBarQueuedPausedHold =>
      'الإرسال متوقف مؤقتًا. ألغِ الانتظار للتعديل أو الإرسال الآن.';

  @override
  String get contextSummaryTitle => 'ملخص السياق';

  @override
  String get contextKeepInvalid => 'أدخل عددًا موجبًا من رسائل المستخدم.';

  @override
  String get compressTaskAbandon => 'تجاهل';

  @override
  String get compressCancelledSnack => 'تم الإلغاء. السياق لم يتغير.';

  @override
  String get contextImpactClearTitle => 'التراجع عن المسح السابق؟';

  @override
  String get compressTaskWaitingApproval => 'بانتظار موافقتك على أداة';

  @override
  String get contextTaskFailed => 'لم يكتمل الضغط';

  @override
  String get wsDeniedSkillsReadonly => 'مجلد المهارات للقراءة فقط.';

  @override
  String get compressTaskMerging => 'جارٍ دمج الملخصات';

  @override
  String get toolPermissionFullAccessDesc =>
      'يسمح لهذه المحادثة بالوصول إلى الملفات على هذا الجهاز وتشغيل الأوامر واستخدام الأدوات المتصلة المفعّلة دون السؤال في كل مرة.';

  @override
  String get compressStaleSnack =>
      'تغيّرت المحادثة قبل انتهاء الضغط، لذا لم تُستخدم هذه النتيجة. اضغط مرة أخرى إذا كنت ما زلت تريد ذلك.';

  @override
  String get worldBookCopyEntries => 'نسخ إلى…';

  @override
  String get contextEditEmpty =>
      'لا يمكن أن يكون الملخص فارغًا. لاستبعاد المحادثة السابقة، استخدم «مسح السياق».';

  @override
  String get toolApprovalDenyWithReason => 'رفض مع ذكر السبب…';

  @override
  String get toolApprovalRequestedPath => 'المسار المطلوب';

  @override
  String get toolApprovalScopeOnce => 'ينطبق على هذا الاستدعاء فقط';

  @override
  String get storageSpaceImageTypeLabel => 'النوع';

  @override
  String get contextImpactUndoTitle => 'التراجع عن الضغط السابق؟';

  @override
  String get contextOriginalMessages => 'عرض الرسائل الأصلية';

  @override
  String storageSpaceDeleteImagesConfirmMessage(int count) {
    return 'حذف $count صورة؟ لن تكون صور المحادثات المرتبطة ولقطات شاشة الأدوات ونسخ المحادثات متاحة بعد الآن. سيتم الاحتفاظ بالصور الرمزية والخلفيات المستخدمة.';
  }

  @override
  String get chatInputBarQueuedAfterCompress => 'يُرسل بعد الضغط';

  @override
  String get toolPermissionFullAccessDescMobile =>
      'يسمح لهذه المحادثة بتشغيل الأدوات تلقائيًا داخل بيئة العزل والمجلدات المصرّح بها، دون السؤال في كل مرة.';

  @override
  String get compressTaskAdjustRetry => 'تعديل الخيارات وإعادة المحاولة';

  @override
  String get contextDetailLegacy => 'منقول من مسح قديم';

  @override
  String get contextDetailCurrent => 'السياق الحالي';

  @override
  String get toolPermissionUndo => 'تراجع';

  @override
  String get contextDetailViewOriginals => 'عرض الأصول';

  @override
  String get contextTaskCompleted => 'اكتمل الضغط';

  @override
  String get chatInputBarQueuedPaused => 'متوقف مؤقتًا';

  @override
  String get contextCompressMarker => 'تم ضغط السياق';

  @override
  String contextDetailParts(int count) {
    return 'قُسّم تلقائيًا إلى $count جزء';
  }

  @override
  String get contextEditPending => 'تم الحفظ. سيُستخدم بعد انتهاء الرد الحالي.';

  @override
  String get contextTaskRetry => 'إعادة محاولة الضغط';

  @override
  String get contextUndoCompressTooltip => 'التراجع عن هذا الضغط';

  @override
  String get contextDividerCompressed => 'تم ضغط السياق';

  @override
  String compressSuccessSnack(String from, String to) {
    return 'تم ضغط السياق · $from ← $to';
  }

  @override
  String get contextEffectiveHistory => 'الملخص الحالي والرسائل اللاحقة';

  @override
  String get compressRereadAll => 'كل الأصول في المقطع';

  @override
  String get contextDone => 'تم';

  @override
  String get contextMore => 'المزيد';

  @override
  String compressFailedSnack(String reason) {
    return 'فشل الضغط: $reason';
  }

  @override
  String get branchInheritNote =>
      'يحمل الفرع الجديد فقط الملخصات والأصول التي كانت سارية قبل هذه النقطة.';

  @override
  String get contextTaskInterrupted => 'توقف الضغط. ما كتبته ما زال موجودًا.';

  @override
  String get storageSpaceImageTypeAll => 'الكل';

  @override
  String contextRangeInfo(int count, int keep) {
    return 'يستبدل $count رسالة؛ ويُبقي $keep من رسائل المستخدم الأخيرة وردودها.';
  }

  @override
  String contextInputModeInfo(String mode, String source) {
    return 'الإدخال: $mode · $source';
  }

  @override
  String get contextDetailKept => 'محفوظ';

  @override
  String worldBookEntriesCopied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم نسخ $count عنصر',
      one: 'تم نسخ عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String get toolPermissionSaveFailed => 'تعذّر الحفظ. الإذن لم يتغير.';

  @override
  String get compressDiscardedSnack =>
      'تم مسح السياق. أُلغي الضغط الجاري ولم يُستخدم.';

  @override
  String get browserActionSelect => 'اختيار خيار';

  @override
  String get toolPermissionTitle => 'الأذونات';

  @override
  String get contextDetailNext => 'الإرسال التالي';

  @override
  String get contextTaskCancel => 'إلغاء الضغط';

  @override
  String get toolPermissionFullAccess => 'وصول كامل';

  @override
  String get chatInputBarQueuedCompressionCancelled =>
      'أُلغي الضغط، لذا لن تُرسل هذه الرسالة تلقائيًا.';

  @override
  String get toolPermissionResetSnack =>
      'تغيّرت مساحة العمل · أُعيد الإذن إلى «طلب الموافقة»';

  @override
  String get contextImpactUndoOne => 'تراجع';

  @override
  String get contextDetailContinueNewChat => 'المتابعة في محادثة جديدة';

  @override
  String get contextTaskPaused =>
      'الإرسال متوقف مؤقتًا. ألغِ الانتظار لمتابعة التعديل.';

  @override
  String get contextTaskReview => 'يُرجى مراجعة الملخص قبل استخدامه.';

  @override
  String compressApproxTokens(String value) {
    return 'حوالي $value رمز';
  }

  @override
  String get storageSpaceImageInUseHint =>
      'غيّر هذه الصورة الرمزية أو الخلفية أو الأيقونة أو أزلها من إعداداتها قبل حذفها.';

  @override
  String get compressRereadLastLayer => 'عرض الأصول من قبل آخر ضغط';

  @override
  String get contextRestoreOperation => 'استعادة العملية';

  @override
  String get contextOriginalHistory =>
      'إعادة قراءة كل الرسائل الأصلية في هذا المقطع';

  @override
  String get contextImpactEditTitle => 'حفظ هذا الملخص السابق؟';

  @override
  String get contextOpenNewChat => 'فتح محادثة جديدة';

  @override
  String get wsPathChanged => 'تغيّر الهدف أثناء انتظار الموافقة.';

  @override
  String get contextEditUnknownPreview =>
      'لا يمكن تقدير الاستخدام حاليًا. سيتم فحصه مرة أخرى قبل الحفظ.';

  @override
  String get contextTaskWait => 'بانتظار انتهاء الرد الحالي والأدوات';

  @override
  String compressTaskElapsed(int i, int n, int seconds) {
    return 'الجزء $i/$n · مضى $seconds ث';
  }

  @override
  String get wsContextChanged => 'تغيّرت المحادثة، لذا أُلغي هذا الطلب.';

  @override
  String contextChangeImpact(int count) {
    return 'سيؤدي هذا أيضًا إلى التراجع عن $count من عمليات الضغط أو المسح المرتبطة التالية. تُحفظ المحادثة الأصلية. هل تريد المتابعة؟';
  }

  @override
  String get contextImpactSave => 'حفظ';

  @override
  String contextTaskProgress(int done, int total) {
    return 'جارٍ ضغط $done/$total مقطع';
  }

  @override
  String get contextSummaryNotSmaller =>
      'الملخص ليس أقصر من الأصل. راجعه قبل أن تقرر استخدامه.';

  @override
  String get storageSpaceImageTypeTool => 'صور الأدوات';

  @override
  String get contextPreviousHistory => 'إعادة قراءة الأصول من قبل آخر ضغط';

  @override
  String get contextDetailRead => 'ما سيُقرأ فعليًا';

  @override
  String get contextViewGenerated => 'عرض الملخص المُولّد';

  @override
  String get contextImpactDeleteDescription =>
      'حذف هذه الأصول سيتراجع أيضًا عن الملخصات المرتبطة وعمليات الضغط اللاحقة المعتمدة عليها، حتى لا يُرسل المحتوى المحذوف مرة أخرى. الرسائل الأخرى لا تتأثر.';

  @override
  String get storageSpaceImageTypeAvatar => 'الصور الرمزية والخلفيات';

  @override
  String get contextDetailAfterUndo => 'بعد التراجع';

  @override
  String get contextOperationUndo => 'التراجع عن هذه العملية';

  @override
  String contextHistoryWindowNote(int count) {
    return 'السجل الأخير ما زال مقيدًا بنافذة الإرسال للمحادثة البالغة $count رسالة.';
  }

  @override
  String get contextOverLimitWarning =>
      'بعد التراجع، قد يتجاوز المحتوى حد النموذج. ما زال بإمكانك التراجع — سنتحقق مرة أخرى قبل الإرسال. اضغط مرة أخرى عند الحاجة.';

  @override
  String get storageSpaceImageTypeChat => 'صور المحادثات';

  @override
  String get worldBookSelectEntries => 'تحديد العناصر';

  @override
  String get compressUsageSummary => 'الملخص المقدّر';

  @override
  String contextDetailRange(String from, String to, int count) {
    return 'الرسائل $from–$to · $count رسالة مستخدم';
  }

  @override
  String get contextOperationHidden =>
      'مسح لاحق أصبح ساريًا مسبقًا، لذا لم يعد هذا ينطبق.';

  @override
  String get contextUndoClearTooltip => 'التراجع عن هذا المسح';

  @override
  String compressKeepDescription(int count) {
    return 'الإبقاء على آخر $count رسالة مستخدم مع ردودها ونشاط الأدوات. يُستبدل السجل الأقدم بملخص. الرسائل التي تحتوي مرفقات فقط تُحسب كل منها رسالة واحدة.';
  }

  @override
  String get contextOperationUndone => 'تم التراجع';

  @override
  String contextEditPreview(String value) {
    return 'حوالي $value رمز بعد الحفظ. التعديل لا يغيّر فورًا ما هو مستخدم حاليًا.';
  }

  @override
  String get contextDetailExcluded => 'السجل المستبعد';

  @override
  String get worldBookNoMoveTargets => 'أنشئ كتاب عالم آخر لنقل العناصر إليه.';

  @override
  String worldBookSelectedEntries(int count) {
    return 'تم تحديد $count';
  }

  @override
  String get contextDetailReplaced => 'استُبدل بالملخص';

  @override
  String get displaySettingsPageAutoScrollEnabledLabel => 'مفعّل';

  @override
  String get contextChangeTitle => 'أكّد ما سيتأثر بهذا التغيير';

  @override
  String get contextDetailTitle => 'الملخص';

  @override
  String get compressModelGlobal =>
      'يستخدم النموذج من الإعدادات، ولن يغيّره أثناء الجلسة.';

  @override
  String get wsDeniedMountReadonly => 'تركيب للقراءة فقط. لا يمكن الكتابة.';

  @override
  String get compressRereadDesc =>
      'إذا ضُغطت المحادثة أكثر من مرة، يرجع هذا إلى الأصول لتقليل فقدان التفاصيل. يستهلك رموزًا أكثر هذه المرة.';

  @override
  String get toolApprovalSwitchToFullAccess => 'التبديل إلى الوصول الكامل';

  @override
  String get compressUsageInput => 'مُدخل الملخص';

  @override
  String get contextDetailSummaryLabel => 'الملخص الذي سيراه النموذج بعد ذلك';

  @override
  String get contextImpactDeleteTitle => 'حذف أصول ضُغطت مسبقًا؟';

  @override
  String get compressAdvancedOff => 'الرجوع إلى الأصول: معطّل';

  @override
  String get contextOperationActive => 'مستخدم حاليًا';

  @override
  String get compressAdvancedOn => 'الرجوع إلى الأصول: مفعّل';

  @override
  String get contextTaskMerging => 'جارٍ دمج الملخصات';

  @override
  String contextSampledInfo(int count) {
    return 'قُرئ فقط $count حرف المحددة؛ والملخص يستبدل نطاق السجل المحدد بالكامل.';
  }

  @override
  String get contextDividerRunning => 'جارٍ ضغط السياق';

  @override
  String get contextClearDetails =>
      'لن تُرسل المحادثة السابقة إلى النموذج من هنا فصاعدًا. تعليمات نظام المساعد والذاكرة والأدوات ما زالت سارية.';

  @override
  String get compressCopyResult => 'نسخ النتيجة';

  @override
  String get contextDetailInUse => 'مستخدم حاليًا';

  @override
  String get contextImpactDescription =>
      'سيتم التراجع عن الملخصات المرتبطة معًا. تُحفظ المحادثة الأصلية، ولن يُستدعى النموذج. الملخصات الأخرى غير المرتبطة تبقى كما هي.';

  @override
  String get compressIncludeAttachmentsDesc =>
      'يتضمن نص المرفقات المستخرج مسبقًا وسجلات الأدوات الكاملة، بترتيبها الأصلي. لا تُعاد قراءة الصور.';

  @override
  String worldBookEntriesMoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم نقل $count عنصر',
      one: 'تم نقل عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String get contextImpactSourceDescription =>
      'سيغيّر هذا النص الأصلي، ويتراجع عن الملخصات التي استخدمته، مع عمليات الضغط اللاحقة المعتمدة على تلك الملخصات. الرسائل الأخرى لا تتأثر، ولن يُستدعى النموذج.';

  @override
  String get contextEditTitle => 'تعديل الملخص';

  @override
  String get compressUsageNext => 'بعد التطبيق، الإرسال التالي';

  @override
  String get contextSummaryEmpty =>
      'لا يمكن أن يكون الملخص فارغًا. لاستبعاد المحادثة السابقة، استخدم «مسح السياق».';

  @override
  String get toolApprovalDenied => 'مرفوض';

  @override
  String get contextDetailModel => 'النموذج · الوقت';

  @override
  String compressIncludeManual(int count) {
    return 'يتضمن $count من إضافاتك اليدوية';
  }

  @override
  String contextBudgetInfo(int used, String limit) {
    return 'الإرسال التالي حوالي $used / $limit رمز، بما في ذلك مساحة للرد.';
  }

  @override
  String get contextTaskDismiss => 'تجاهل';

  @override
  String contextUndoBudgetInfo(int used) {
    return 'بعد التراجع: حوالي $used رمز، بما في ذلك مساحة للرد';
  }

  @override
  String get storageSpaceImageInUse => 'مستخدمة';

  @override
  String get worldBookSelectionDone => 'تم';

  @override
  String get contextDividerFailed => 'لم يكتمل الضغط';

  @override
  String get toolPermissionUnboundHint =>
      'لا توجد مساحة عمل مرتبطة: هذا لا يفعّل أدوات الملفات أو shell.';

  @override
  String get contextChangeWaiting =>
      'سيسري هذا التغيير بعد انتهاء الرد الحالي والأدوات.';

  @override
  String storageSpaceDeletedUploadsPartial(int deleted, int kept) {
    return 'تم حذف $deleted عنصر؛ والإبقاء على $kept عنصر مستخدم أو تعذّر حذفه.';
  }

  @override
  String get contextSourceScopeHint =>
      'يُضمَّن فقط السجل بعد آخر مسح. قد يتضمن هذا رسائل أقدم خارج نافذة الإرسال العادية.';

  @override
  String get contextTaskPreparing => 'جارٍ تحضير الضغط';

  @override
  String contextImpactUsage(String from, String to) {
    return 'حوالي $from ← $to رمز';
  }

  @override
  String contextImpactConfirm(int count) {
    return 'التراجع أيضًا عن $count من العمليات المرتبطة التالية';
  }

  @override
  String get contextDividerEdited => 'معدّل';

  @override
  String get compressAdjust => 'تعديل';

  @override
  String get compressRegenerate => 'إعادة الضغط';

  @override
  String get toolPermissionEnabledSnack =>
      'تم تفعيل الوصول الكامل لهذه المحادثة';

  @override
  String get contextDetailSuperseded => 'استُبدل بملخص لاحق';

  @override
  String get contextTaskQueued => 'في الانتظار — بانتظار الضغط';

  @override
  String get contextNewConversation => 'إنشاء محادثة جديدة بالملخص';

  @override
  String get contextUnknownLimit => 'حد غير معروف';

  @override
  String get browserErrActionTimeout =>
      'انتهت مهلة العملية؛ النتيجة غير معروفة. يمكن للذكاء الاصطناعي فحص الصفحة قبل المتابعة.';

  @override
  String get toolPermissionRequestApprovalDesc =>
      'سيسأل Kelivo قبل الوصول إلى ملفات خارج مساحة العمل، أو تشغيل أوامر سطح المكتب، أو استخدام أدوات أخرى تحتاج موافقة.';

  @override
  String get contextLimitedInputHint =>
      'تُقرأ فقط نافذة الأحرف المحددة. باقي السجل المستبدل غير مُضمَّن في الملخص؛ وتبقى الرسائل الأصلية متاحة.';

  @override
  String get contextTaskCancelled => 'أُلغي الضغط';

  @override
  String get contextDetailClearTitle => 'تم مسح السياق';

  @override
  String get contextImpactKeep => 'دون تغيير';

  @override
  String get contextImpactUndoAlso => 'يُتراجع عنه أيضًا';

  @override
  String get contextClearMarker => 'تم مسح السياق';

  @override
  String get toolPermissionScopeThisChat => 'هذه المحادثة فقط';

  @override
  String get dataDirectoryTitle => 'مجلد البيانات';

  @override
  String get dataDirectoryChange => 'تغيير المجلد';

  @override
  String get dataDirectoryChoose => 'اختر مجلدًا محليًا فارغًا';

  @override
  String get dataDirectoryHint =>
      'اختر مجلدًا فارغًا على قرص محلي. يُنقل سجل المحادثات والمرفقات والملفات التي يديرها التطبيق بعد إعادة التشغيل. تبقى إعدادات الجهاز الصغيرة وذاكرة النظام المؤقتة في مواقعها في النظام.';

  @override
  String get dataDirectoryPendingHint =>
      'النقل مجدول لإعادة التشغيل التالية. تبقى بياناتك الحالية في مكانها حتى ينتهي النسخ والتحقق. الوجهة:';

  @override
  String get dataDirectoryRestart => 'إعادة التشغيل ونقل البيانات';

  @override
  String get dataDirectoryCancelMove =>
      'إلغاء النقل والإبقاء على المجلد الأصلي';

  @override
  String get dataDirectoryPreviousHint =>
      'تم الاحتفاظ بالنسخة الأصلية. بعد أن يبدأ المجلد الجديد بنجاح، يمكنك إزالة النسخة القديمة لتحرير مساحة القرص. نظّفها قبل تغيير المجلد مرة أخرى.';

  @override
  String get dataDirectoryCleanPrevious => 'تنظيف النسخة الأصلية';

  @override
  String get dataDirectoryCleanConfirm =>
      'إزالة النسخة المحفوظة من المجلد أدناه؟ ستُحفظ البيانات في المجلد الحالي. الملفات التي تغيّرت منذ النقل لن تُحذف.';

  @override
  String get dataDirectoryMoving =>
      'جارٍ نقل البيانات والتحقق منها… يُرجى إبقاء Kelivo مفتوحًا.';

  @override
  String get dataDirectoryStartupFailed => 'تعذّر فتح مجلد البيانات';

  @override
  String get dataDirectoryRetry => 'إعادة المحاولة';

  @override
  String get dataDirectoryUnavailable =>
      'مجلد البيانات غير متاح. أعد توصيل القرص أو أعد المجلد إلى موقعه الأصلي، ثم أعد المحاولة. لن تُنشأ قاعدة بيانات فارغة.';

  @override
  String get dataDirectoryIdentityMismatch =>
      'هذا المجلد لا يطابق مجلد البيانات المُعدّ. أعد المجلد الأصلي وأعد المحاولة.';

  @override
  String get dataDirectoryNotEmpty =>
      'اختر مجلدًا فارغًا. لن تُستبدل الملفات الموجودة.';

  @override
  String get dataDirectoryOverlap =>
      'اختر مجلدًا منفصلًا خارج مجلد البيانات الحالي. لا يمكن استخدام المجلدات الأب ولا جذر القرص.';

  @override
  String get dataDirectoryLocalOnly =>
      'اختر قرصًا محليًا وليس مجلد مشاركة عبر الشبكة.';

  @override
  String get dataDirectoryFinishPrevious =>
      'أكمل النقل المعلّق أو ألغِه، ونظّف النسخة المحفوظة قبل اختيار مجلد آخر.';

  @override
  String get dataDirectoryPendingRestore =>
      'توجد استعادة نسخة احتياطية معلّقة. ألغِ نقل المجلد وأعد التشغيل لإكمال الاستعادة، ثم جرّب النقل مرة أخرى.';

  @override
  String get dataDirectorySourceChanged =>
      'تغيّرت البيانات الأصلية منذ إنشاء النسخة. تم الاحتفاظ بها. ألغِ النقل المعلّق قبل بدء نقل جديد؛ ويمكن فحص النسخ المحفوظة يدويًا.';

  @override
  String get dataDirectoryCopyChanged =>
      'الوجهة تحتوي على ملفات غير متوقعة أو متغيرة. تم الاحتفاظ بالبيانات الأصلية. افحص الوجهة قبل إعادة المحاولة.';

  @override
  String get dataDirectoryGenericError =>
      'تعذّر إكمال العملية. تحقق من مساحة القرص المتاحة وأذونات المجلد ومن عدم تشغيل عملية Kelivo أخرى، ثم أعد المحاولة. تم الاحتفاظ بالبيانات الموجودة.';

  @override
  String get dataDirectoryCancelHint =>
      'الإلغاء يُبقي أي ملفات نُسخت مسبقًا إلى الوجهة. يمكنك فحص تلك النسخة الجزئية وإزالتها بنفسك.';

  @override
  String providerDetailPageBaseUrlExample(String url) {
    return 'مثال: $url';
  }

  @override
  String get providerDetailPageApiKeyExample => 'مثال: sk-…';

  @override
  String get providerDetailPageRequestUrlLabel => 'رابط الطلب';

  @override
  String providerDetailPageUrlWillAppendVersion(String v) {
    return 'لا يوجد إصدار في الرابط؛ سيُضاف $v عند مغادرة الحقل';
  }

  @override
  String providerDetailPageUrlAppendedVersion(String v) {
    return 'أُضيف $v تلقائيًا';
  }

  @override
  String get providerDetailPageUrlTrimmedSlash => 'أُزيلت / من النهاية';

  @override
  String providerDetailPageUrlMovedPath(String path) {
    return 'تم اكتشاف نقطة وصول كاملة؛ نُقل $path إلى مسار الـ API';
  }

  @override
  String get providerDetailPageUrlEmptyError => 'مطلوب لإرسال الطلبات';

  @override
  String get providerDetailPageUrlInvalidError =>
      'رابط غير صالح؛ يجب أن يبدأ بـ http:// أو https://';

  @override
  String get providerDetailPageRestoreDefaultTooltip => 'استعادة الافتراضي';

  @override
  String get providerDetailPageClearTooltip => 'مسح';

  @override
  String providerDetailPageTestSuccessWithLatency(String ms) {
    return 'نجح · $ms م.ث';
  }

  @override
  String providerDetailPageTestFailedWithCode(String code) {
    return 'فشل · $code';
  }

  @override
  String providerDetailPageTestHintMissingVersion(String url) {
    return 'قد يكون الرابط ينقصه الإصدار؛ جرّب $url';
  }

  @override
  String providerAutoVersionAdded(String v) {
    return 'أُضيف $v تلقائيًا';
  }

  @override
  String get providerUndo => 'تراجع';

  @override
  String get sidePanelToggle => 'إظهار/إخفاء اللوحة الجانبية';

  @override
  String get sidePanelFiles => 'الملفات';

  @override
  String get sidePanelTopics => 'المواضيع';

  @override
  String get sidePanelExpand => 'توسيع اللوحة';

  @override
  String get sidePanelCollapse => 'الخروج من التوسيع';

  @override
  String get sidePanelAllTabs => 'كل التبويبات';

  @override
  String sidePanelMoreTabs(int count) {
    return '$count أخرى';
  }

  @override
  String get sidePanelSearchTabs => 'البحث في التبويبات';

  @override
  String get sidePanelOpenFile => 'فتح ملف…';

  @override
  String get sidePanelCloseOthers => 'إغلاق التبويبات الأخرى';

  @override
  String get sidePanelCloseRight => 'إغلاق التبويبات على اليمين';

  @override
  String get sidePanelReopenTab => 'إعادة فتح التبويب المغلق';

  @override
  String get sidePanelPinned => 'مثبّت · لا يمكن إغلاقه';

  @override
  String get sidePanelMoveTopicsLeft => 'إعادة المواضيع إلى اليسار…';

  @override
  String get sidePanelPinnedHint =>
      'تبقى المواضيع مثبّتة أثناء وجودها على اليمين. غيّر ذلك من الإعدادات › العرض › موضع المواضيع.';

  @override
  String get sidePanelEvictedTitle => 'تم إلغاء تحميل الصفحة';

  @override
  String sidePanelEvictedBody(int count) {
    return 'أُلغي تحميلها في الخلفية لتوفير الذاكرة (يُحتفظ بحتى $count صفحة في الخلفية). أعد التحميل لمتابعة التصفح.';
  }

  @override
  String get sidePanelEvictedTooltip => 'أُلغي تحميلها · أعد التحميل للمتابعة';

  @override
  String get sidePanelFileMissing => 'الملف غير متاح';

  @override
  String sidePanelFileMissingBody(String path) {
    return 'تم حذف $path أو نقله.';
  }

  @override
  String get sidePanelRelocate => 'البحث مرة أخرى';

  @override
  String sidePanelBackgroundIn(String topic) {
    return 'قيد التشغيل في «$topic»';
  }

  @override
  String sidePanelWidth(int px) {
    return '$px بكسل';
  }

  @override
  String get sidePanelWidthMax => 'أقصى';

  @override
  String get sidePanelWidthMin => 'أدنى';

  @override
  String get sidePanelRecentFiles => 'المخرجات والمرفقات الأخيرة';

  @override
  String get sidePanelOpenExternalUrl => 'فتح الرابط في متصفح النظام…';

  @override
  String get sidePanelWebPages => 'صفحات الويب';

  @override
  String get hotkeyToggleSidePanel => 'إظهار/إخفاء اللوحة الجانبية';

  @override
  String get hotkeySidePanelNewWeb => 'تبويب ويب جديد';

  @override
  String get hotkeySidePanelFiles => 'إظهار الملفات';

  @override
  String get hotkeySidePanelExpand => 'توسيع اللوحة الجانبية';

  @override
  String get hotkeySidePanelReopenTab => 'إعادة فتح التبويب المغلق';

  @override
  String get hotkeySidePanelNextTab => 'تبويب اللوحة التالي';

  @override
  String get hotkeySidePanelPreviousTab => 'تبويب اللوحة السابق';

  @override
  String get hotkeySidePanelAddress => 'التركيز على عنوان الويب';

  @override
  String get hotkeySidePanelFocus => 'التنقل بين تركيز المحادثة واللوحة';

  @override
  String get selectionQuote => 'اقتباس';

  @override
  String selectionQuoteMarker(int index) {
    return '[اقتباس $index]';
  }

  @override
  String get selectionTranslate => 'ترجمة';

  @override
  String get selectionAiTranslateIos => 'ترجمة بالذكاء الاصطناعي';

  @override
  String get selectionCopyMarkdown => 'نسخ بتنسيق Markdown';

  @override
  String get selectionCopyRich => 'نسخ كنص منسّق';

  @override
  String get quoteJumpToSource => 'الانتقال إلى المصدر';

  @override
  String get quoteRemove => 'إزالة الاقتباس';

  @override
  String get quoteDuplicate => 'مقتبس مسبقًا';

  @override
  String get quoteLimit => 'حتى 10 اقتباسات لكل رسالة';

  @override
  String get quoteLocated => 'تم الانتقال إلى النص المقتبس';

  @override
  String get quoteSourceMissing => 'المصدر لم يعد موجودًا';

  @override
  String get selectionRegenerate => 'إعادة التوليد';

  @override
  String get translating => 'جارٍ الترجمة…';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get recoveryGuideTitle => 'لنسترد محادثاتك';

  @override
  String get recoveryGuideBody =>
      'أوقف Kelivo تحميل بياناتك مؤقتًا. سنبحث عن نسخ محلية لتختار ما تريد استرداده. ستُحفظ الملفات الموجودة.';

  @override
  String get recoverySpaceTitle => 'تلزم بعض المساحة الفارغة';

  @override
  String get recoveryChecksNeedSpace =>
      'تم العثور على نسخ محلية، لكن لا توجد مساحة كافية لفحصها. هذا لا يعني أنها تالفة. حرّر بعض المساحة، ثم افحص مرة أخرى.';

  @override
  String get recoveryChecksUnavailable =>
      'تعذّر فحص بعض النسخ المحلية بعد. ملفاتها ما زالت متاحة. افحص مرة أخرى، أو صدّر بياناتك لطلب المساعدة.';

  @override
  String get recoveryRecheckCopies => 'فحص النسخ المحلية مرة أخرى';

  @override
  String get recoveryCopyPreview => 'معاينة النسخة';

  @override
  String get recoveryRestoreRetryBody =>
      'تعذّر إكمال الاستعادة. تم الاحتفاظ بالنسخة المحددة. افحص النسخ المحلية مرة أخرى أو أعد فتح Kelivo للمتابعة.';

  @override
  String recoverySpaceAmount(String required, String available) {
    return 'آخر فحص: $available متاحة؛ تلزم $required على الأقل من المساحة الفارغة لتحضير بياناتك بأمان.';
  }

  @override
  String get recoveryCopiesNeedUpdate =>
      'بعض النسخ أُنشئت بإصدار أحدث من Kelivo. حدّث Kelivo قبل استعادتها. تم الاحتفاظ بهذه النسخ.';

  @override
  String get imageContextAllowRecall => 'السماح للنموذج باسترجاع الصور';

  @override
  String get imageContextAllowRecallDescription =>
      'السماح لـ view_image باسترجاع الصور السابقة من هذه المحادثة عند الحاجة. إيقافه لا يؤثر على الصور المرسلة مباشرة مع الرسائل، أو الإدارة التلقائية للصور، أو الوصول إلى ملفات مساحة العمل.';

  @override
  String get imageContextTitle => 'سياق الصور';

  @override
  String get imageContextAutomatic => 'إدارة صور السجل تلقائيًا';

  @override
  String get imageContextDescription =>
      'إدارة الصور المُضمّنة في هذا الدور. تبقى الأصول في محادثتك.';

  @override
  String get imageContextIncluded => 'مُضمّنة';

  @override
  String get imageContextOmitted => 'غير مُضمّنة';

  @override
  String get imageContextExclude => 'استبعاد من السياق';

  @override
  String get imageContextRestore => 'إلغاء الاستبعاد';

  @override
  String get imageContextExcluded => 'استبعدتها أنت';

  @override
  String get imageContextExcludedWithOriginal => 'الصورة الأصلية مستبعدة';

  @override
  String get imageContextPin => 'تثبيت الصورة';

  @override
  String get imageContextUnpin => 'إلغاء تثبيت الصورة';

  @override
  String get imageContextAttachAgain => 'إضافة إلى حقل الكتابة مرة أخرى';

  @override
  String get imageContextEmpty => 'لا توجد صور بعد';

  @override
  String get imageContextUnavailable =>
      'هذه الصورة غير متاحة في السياق الحالي.';

  @override
  String get imageContextEntryDescription => 'مراجعة صور هذا الدور وإدارتها';

  @override
  String get imageContextAutomaticDescription =>
      'تنحية الصور الأقدم عند تجاوز العدد أو ميزانية الصور. الأولوية للصور التي رفعتها.';

  @override
  String get imageContextHistoryLimit => 'حد صور السجل';

  @override
  String get imageContextBudgetOnly => 'استخدام ميزانية الصور فقط';

  @override
  String get imageContextActionsHint =>
      'استبعد صورًا منفردة، أو ثبّتها لإعطائها الأولوية، أو أضفها إلى حقل الكتابة مرة أخرى.';

  @override
  String get imageContextEmptyDescription =>
      'الصور التي ترسلها أو تقرأها الأدوات ستظهر هنا.';

  @override
  String get imageContextUserImages => 'صورك';

  @override
  String get imageContextToolImages => 'صور الأدوات';

  @override
  String get imageContextAssistantImages => 'الصور المُولّدة';

  @override
  String imageContextImageNumber(int index) {
    return 'الصورة $index';
  }

  @override
  String imageContextIncludedCount(int included, int total) {
    return '$included من $total صورة مُضمّنة';
  }

  @override
  String get imageContextMissing => 'غير متاحة';

  @override
  String get imageContextLoadFailed => 'تعذّر تحميل الصور. حاول مرة أخرى.';

  @override
  String get imageContextUpdateFailed => 'تعذّر حفظ تغييراتك. حاول مرة أخرى.';

  @override
  String get contextOperationsTitle => 'سجل الضغط والمسح';

  @override
  String get contextOperationsLoadMore => 'عرض المزيد';

  @override
  String get contextOperationsDescription =>
      'راجع عمليات الضغط والمسح، وتراجع عنها عند الحاجة.';

  @override
  String get contextOperationsEmpty => 'لا توجد سجلات بعد';

  @override
  String contextOperationsStored(int count) {
    return '$count محفوظة';
  }

  @override
  String contextOperationsEffective(int summaries, int messages) {
    String _temp0 = intl.Intl.pluralLogic(
      summaries,
      locale: localeName,
      other: '$summaries ملخصات + ',
      one: 'ملخص واحد + ',
      zero: '',
    );
    String _temp1 = intl.Intl.pluralLogic(
      messages,
      locale: localeName,
      other: '$messages رسالة أصلية',
      one: 'رسالة أصلية واحدة',
    );
    return 'الإرسال التالي · $_temp0$_temp1';
  }

  @override
  String get contextOperationsScope =>
      'يستخدم هذا حد طول السجل الحالي. تُضاف أيضًا تعليمات النظام والذاكرة والأدوات والإدخال غير المرسل إلى السياق. افتح سجلًا لعرض ملخصه أو نطاقه الأصلي أو التراجع عنه.';

  @override
  String get contextOperationsLoadFailed =>
      'تعذّر تحميل هذه السجلات. يُرجى المحاولة مرة أخرى.';

  @override
  String get compressNewConversation => 'الضغط إلى محادثة جديدة';

  @override
  String get compressNewConversationDescription =>
      'عند التفعيل، تُنشأ محادثة جديدة بالملخص والرسائل المحفوظة، وتبقى المحادثة الأصلية دون تغيير. عند الإيقاف، يتم الضغط في هذه المحادثة.';

  @override
  String get contextViewBoundary => 'الانتقال إلى موضع مسح السياق';

  @override
  String get contextFixedStart => 'بداية سياق ثابتة';

  @override
  String get contextSetFixedStart => 'بدء السياق من هنا';

  @override
  String get contextCancelFixedStart => 'إلغاء بداية السياق الثابتة';

  @override
  String get contextFixedStartDescription =>
      'إرسال السجل من هذه الرسالة فصاعدًا، دون حد عدد الرسائل المتحرك.';

  @override
  String get contextBeforeFixedStart =>
      'هذه الرسالة قبل بداية السياق الثابتة. انقل البداية أو ألغِها قبل إعادة توليدها.';

  @override
  String get contextRegenerateFixedStart =>
      'هذا الرد هو بداية السياق الثابتة، لذا سؤاله مستبعد. انقل البداية إلى رسالة أسبق أو ألغِها قبل إعادة التوليد.';

  @override
  String get responseSpeedLabel => 'سرعة الاستجابة';

  @override
  String get responseSpeedStandard => 'قياسي';

  @override
  String get responseSpeedUsageHint =>
      'الأوضاع الأسرع تستهلك حصة أو رصيدًا أكثر.';

  @override
  String get responseSpeedLoading => 'جارٍ التحقق من التوفر…';

  @override
  String get responseSpeedUnavailable => 'لا يتوفر مستوى تسريع لهذا النموذج.';

  @override
  String get responseSpeedSaveFailed =>
      'تعذّر حفظ سرعة الاستجابة. حاول مرة أخرى.';

  @override
  String responseSpeedRequestFailed(String mode) {
    return 'فشل طلب $mode. تحقق من توفر النموذج والحساب، أو انتقل إلى «قياسي» وأعد المحاولة.';
  }

  @override
  String get responseSpeedSelectionUnavailable =>
      'السرعة المحفوظة لم تعد متاحة. ستستخدم هذه المحادثة «قياسي».';

  @override
  String get responseSpeedProviderDependent => 'التوفر يعتمد على مزوّدك.';

  @override
  String responseSpeedTapTo(String mode) {
    return 'اضغط للتبديل إلى $mode';
  }

  @override
  String get responseSpeedUltrafastNeedsResponses =>
      'UltraFast يتطلب Responses API.';

  @override
  String get compressionTemplate => 'قالب الملخص';

  @override
  String get compressionGeneral => 'عام';

  @override
  String get compressionCode => 'برمجة';

  @override
  String get compressionWriting => 'كتابة';

  @override
  String get compressionResearch => 'بحث';

  @override
  String get compressionRoleplay => 'لعب أدوار';

  @override
  String get compressionOriginalPrompt => 'موجّهي الأصلي';

  @override
  String get compressionMore => 'إعدادات إضافية';

  @override
  String get compressionFocus => 'تركيز الملخص (اختياري)';

  @override
  String get compressionFocusHint => 'مثلًا: القرارات والمهام المفتوحة';

  @override
  String get compressionForConversation => 'لهذه المحادثة';

  @override
  String get compressionFollowGlobal => 'اتباع الافتراضيات العامة';

  @override
  String get compressionSetGlobal => 'تعيين كافتراضيات عامة';

  @override
  String get compressionGlobalDescription =>
      'يؤثر فقط على المحادثات التي تتبع الافتراضيات العامة. المحادثات ذات الإعدادات الخاصة لا تتغير.';

  @override
  String get compressionAutoTitle => 'الضغط التلقائي';

  @override
  String get compressionAutoOff => 'معطّل';

  @override
  String get compressionAutoNotify => 'السؤال';

  @override
  String get compressionAutoOn => 'تلقائي';

  @override
  String get compressionNearLimit =>
      'هذه المحادثة قريبة مما يستطيع النموذج استيعابه. يمكنك متابعة الإرسال، أو الضغط أولًا.';

  @override
  String get compressionKeepTurns => 'الإبقاء على الأحدث';

  @override
  String get compressionKeepHint =>
      'الدور هو رسالة مستخدم واحدة مع الردود ونشاط الأدوات التي تليها.';

  @override
  String get compressionLength => 'طول الملخص (بالرموز)';

  @override
  String get compressionTrigger => 'البدء عند';

  @override
  String get compressionTarget => 'الهدف';

  @override
  String get compressionWindow => 'نافذة تخطيط الضغط التلقائي';

  @override
  String get compressionReference =>
      'استخدام موجّه النظام وكتاب العالم والذاكرة';

  @override
  String get compressionReferenceHint =>
      'يمكن للملخص الاستفادة من موجّه نظام المساعد، وعناصر كتاب العالم المطابقة لهذا الجزء من المحادثة، والذكريات المحفوظة في ذلك الوقت. سجل المحادثة هو ما يحدد ما حدث وما تعرفه كل شخصية.';

  @override
  String get compressionInstructionInjections => 'تضمين حقن التعليمات';

  @override
  String get compressionInstructionInjectionsHint =>
      'إرسال بطاقات التعليمات المفعّلة لهذه المحادثة إلى نموذج التلخيص كمراجع خلفية.';

  @override
  String get compressionToolReferences =>
      'استخدام مراجع لنتائج الأدوات المقروءة';

  @override
  String get compressionToolReferencesHint =>
      'ينطبق فقط عند توفر الأدوات. أحدث النتائج غير المقروءة تُحفظ كاملة. النتائج المقروءة مسبقًا تُحفظ كمراجع — يمكنك البحث عنها، لكن لا يمكنك تعديلها.';

  @override
  String get compressionSummaryScan =>
      'مطابقة كلمات كتاب العالم المفتاحية في الملخصات';

  @override
  String get compressionChatModel => 'اتباع نموذج المحادثة الحالي';

  @override
  String get compressionManageTemplates => 'إدارة القوالب';

  @override
  String get compressionLocalPreview => 'معاينة الطلب · بدون استدعاء النموذج';

  @override
  String get compressionTry => 'تجربة ملخص · يستهلك رموز النموذج';

  @override
  String get compressionPreviewOnly =>
      'هذا ينشئ معاينة فقط. استخدمها بعد مراجعتها.';

  @override
  String get compressionTemplateChanged =>
      'القالب الجديد ينطبق على الملخصات المستقبلية فقط. الملخصات الموجودة تبقى كما هي. لاستكمال التفاصيل، أعد التوليد من الأصول.';

  @override
  String compressionRange(int count, int turns) {
    String _temp0 = intl.Intl.pluralLogic(
      turns,
      locale: localeName,
      other: ' · الإبقاء على آخر $turns أدوار',
      one: ' · الإبقاء على آخر دور',
      zero: '',
    );
    return 'تلخيص $count رسالة$_temp0';
  }

  @override
  String compressionCalls(int count) {
    return '$count طلب للنموذج';
  }

  @override
  String get compressionActualUsage => 'استخدام نموذج التلخيص';

  @override
  String compressionUsageValues(String input, String output) {
    return 'الإدخال $input · الإخراج $output رمز';
  }

  @override
  String compressionUsageUnknown(int count) {
    return '$count طلب لم يُرجع بيانات الاستخدام. هذا لا يعني أنها كانت مجانية.';
  }

  @override
  String get compressionIncomplete =>
      'قُطع الملخص أو رُفض، والسياق لم يتغير. ارفع حد الإخراج، أو جرّب نموذجًا مختلفًا.';

  @override
  String get compressionProviderContextRejected =>
      'أبلغ المزوّد أن الطلب كبير جدًا. جرّب نموذجًا بسياق أكبر.';

  @override
  String get compressionReferenceChanged =>
      'تغيّرت المراجع الخلفية. راجع هذا الملخص، أو أنشئ ملخصًا جديدًا.';

  @override
  String get compressionTargetNotReached =>
      'يُقدّر أن النتيجة تستهلك سياقًا مساويًا للأصل على الأقل. يمكنك مراجعة الملخص واختصاره.';

  @override
  String get compressionTemplateMissing =>
      'القالب المحدد غير متاح. يُرجى اختيار قالب آخر.';

  @override
  String get compressionTemplates => 'القوالب';

  @override
  String get compressionRecipes => 'الوصفات';

  @override
  String get compressionNewTemplate => 'قالب جديد';

  @override
  String get compressionEditTemplate => 'تعديل القالب';

  @override
  String get compressionRestoreDefault => 'استعادة الافتراضي';

  @override
  String get compressionCopyEdit => 'نسخ وتعديل';

  @override
  String get compressionTemplateName => 'الاسم';

  @override
  String get compressionPrompt => 'تعليمات التلخيص';

  @override
  String get compressionLanguage => 'لغة الإخراج';

  @override
  String get compressionLanguageConversation => 'اتباع المحادثة';

  @override
  String get compressionLanguageLegacy =>
      'الإبقاء على إعداد اللغة في القالب الأصلي';

  @override
  String get compressionLanguageHint =>
      'أدخل اسم لغة أو رمزها. يمكنك أيضًا استخدام conversation (اتباع المحادثة) أو legacy (الإبقاء على القالب الأصلي).';

  @override
  String get compressionVariables =>
      'يمكنك استخدام هذه المتغيرات. إذا لم يتضمن الموجّه السجل، فسيُلحق تلقائيًا:';

  @override
  String get compressionDeleteTemplate =>
      'اختيار بديل وحذف هذا القالب؟ الملخصات المستخدمة حاليًا والنسخ المحفوظة في الوصفات ستبقى.';

  @override
  String compressionTemplateReferences(int count) {
    return 'مستخدم كتخصيص لكل محادثة في $count محادثة.';
  }

  @override
  String get compressionSaveRecipe => 'حفظ هذه الإعدادات كوصفة';

  @override
  String get compressionBindModel => 'حفظ نموذج التلخيص المحدد حاليًا أيضًا';

  @override
  String get compressionRecipeHint =>
      'حفظ وصفة أو استيرادها لا يفعّل الضغط التلقائي، ولا يطبقها على المحادثة الحالية. يضيف الوصفة إلى مكتبتك فقط.';

  @override
  String get compressionImport => 'استيراد JSON';

  @override
  String get compressionExport => 'تصدير JSON';

  @override
  String get compressionCopyJson => 'نسخ JSON';

  @override
  String get compressionApplyRecipe => 'تطبيق الوصفة';

  @override
  String get compressionInvalidSettings =>
      'تحقق من هذه القيم: يجب أن يكون «الضغط إلى» أقل من «البدء عند»، ويجب أن تكون حدود الطلبات والرموز أكبر من 0.';

  @override
  String get compressionOverflowAction =>
      'الضغط مرة واحدة، ثم إعادة محاولة الرد الذي فشل';

  @override
  String compressionPlannedCalls(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حوالي $count طلبًا',
      few: 'حوالي $count طلبات',
      two: 'حوالي طلبين',
      one: 'حوالي طلب واحد',
    );
    return '$_temp0';
  }

  @override
  String get compressionGlobalTemplateReference => 'مستخدم أيضًا كافتراضي عام.';

  @override
  String compressionRecipeReferences(int count) {
    return '$count وصفة تحتفظ بنسختها الخاصة من القالب من ذلك الوقت.';
  }

  @override
  String get compressionReplacementTemplate => 'القالب البديل';

  @override
  String get compressionGeneralDescription =>
      'الموضوع الحالي والقرارات والأسئلة غير المحسومة.';

  @override
  String get compressionCodeDescription =>
      'تغييرات الكود والفحوصات الفعلية والخطوة الهندسية التالية.';

  @override
  String get compressionWritingDescription =>
      'النص المعتمد والبنية والأسلوب وقيود التحرير.';

  @override
  String get compressionResearchDescription =>
      'الأدلة والمصادر والقياسات ودرجة عدم اليقين.';

  @override
  String get compressionRoleplayDescription =>
      'استمرارية المشهد وحالة الشخصيات ومن يعرف ماذا.';

  @override
  String compressionLastUsed(String date) {
    return 'آخر استخدام: $date';
  }

  @override
  String get compressionManage => 'إدارة';

  @override
  String get compressionOutputSettings => 'إعدادات الملخص';

  @override
  String get compressionSourceSettings => 'المراجع والنص الأصلي';

  @override
  String get compressionSavedSettings => 'المعاينة والإعدادات المحفوظة';

  @override
  String get compressionNoRecipes => 'لا توجد وصفات محفوظة بعد';

  @override
  String get compressionNoTemplatesFound => 'لا توجد قوالب مطابقة';

  @override
  String get compressionBuiltIn => 'مدمج';

  @override
  String get compressionGlobalDefault => 'الافتراضي العام';

  @override
  String get compressionCustomLanguage => 'لغة أخرى';

  @override
  String get compressionCustomLanguageHint =>
      'اسم اللغة أو رمزها، مثال: Arabic / ar';

  @override
  String get compressionLibraryTitle => 'القوالب والوصفات';

  @override
  String get compressionBuiltInTemplates => 'القوالب المدمجة';

  @override
  String get compressionMyTemplates => 'قوالبي';

  @override
  String get compressionSearchTemplates => 'البحث في القوالب';

  @override
  String get compressionSearchRecipes => 'البحث في الوصفات';

  @override
  String get compressionRecipeCreateHint =>
      'احفظ وصفة من «إعدادات إضافية» لإعادة استخدام الإعداد.';

  @override
  String get compressionTurnUnit => 'دور';

  @override
  String get compressionRequestTimeout => 'مهلة طلب الضغط';

  @override
  String get compressionMinuteUnit => 'دقيقة';

  @override
  String get compressionRequestTimeoutDefault => 'افتراضي';

  @override
  String get compressionRequestTimeoutHint =>
      'أدخل عدد دقائق أكبر من 0. اتركه فارغًا للإبقاء على الافتراضي الحالي (5 دقائق للضغط على الخادم). عند التلخيص على أجزاء، يُحتسب وقت كل جزء والدمج بشكل منفصل.';

  @override
  String compressionRequestTimedOut(num minutes) {
    return 'توقف الضغط بعد $minutes دقيقة والسياق لم يتغير. حاول مرة أخرى، أو اسمح بمهلة أطول.';
  }

  @override
  String get compressionAdvancedOptions => 'تفاصيل الضغط';

  @override
  String get compressionAdvancedHint =>
      'المراجع الخلفية والسجل الأصلي وتقديرات التخطيط';

  @override
  String get compressionAutomaticWindow => 'تلقائي';

  @override
  String compressionSummaryWindowEstimate(String tokens, String source) {
    return 'نافذة نموذج التلخيص · $tokens رمز · $source';
  }

  @override
  String get compressionAutoOffHint => 'اضغط يدويًا متى احتجت.';

  @override
  String get compressionAutoNotifyHint =>
      'سيصلك إشعار عندما يقترب الاستخدام من الحد، وأنت تقرر متى تضغط.';

  @override
  String get compressionAutoOnHint =>
      'عندما يصل الاستخدام إلى النسبة المحددة، يُلخّص السجل الأقدم تلقائيًا. يستهلك هذا رموزًا إضافية من النموذج.';

  @override
  String get compressionBudgetHint =>
      'هذه النسب مبنية على سعة الإدخال المتبقية.';

  @override
  String get compressionPreviewAction => 'معاينة محلية';

  @override
  String get compressionSaveRecipeAction => 'حفظ الوصفة';

  @override
  String get compressionManualRange => 'نطاق السجل';

  @override
  String get compressionScopeKeepHint =>
      'الإبقاء على أحدث الأدوار كما هي، وتلخيص السجل الأقدم. يستخدم الضغط التلقائي نفس عدد الأدوار.';

  @override
  String get compressionScopeAllHint =>
      'تلخيص كل السجل الموجود حاليًا في السياق، دون الإبقاء على أصل حديث منفصل. ما زال بالإمكان عرض الرسائل الأصلية.';

  @override
  String get compressionScopeStartHint =>
      'ضمن حد الأحرف، ضغط الرسائل الكاملة الأقدم. الرسائل غير المحددة تبقى نصًا أصليًا.';

  @override
  String get compressionScopeRecentHint =>
      'ضمن حد الأحرف، ضغط الرسائل الكاملة الأحدث. الرسائل غير المحددة تبقى نصًا أصليًا.';

  @override
  String get compressionAutoKeepHint =>
      'يُبقي الضغط التلقائي على الأدوار الأخيرة عند توفر مساحة. يمكنه تلخيص أدوار أقدم إضافية ويحمي الطلب الحالي دائمًا.';

  @override
  String get requestBudgetTitle => 'ميزانيات الصور والطلبات';

  @override
  String get requestBudgetInherited => 'موروث';

  @override
  String get requestBudgetCustom => 'مخصص';

  @override
  String get requestBudgetReset => 'إعادة تعيين';

  @override
  String get requestBudgetSingleImage => 'صورة واحدة (MiB)';

  @override
  String get requestBudgetTotalImages => 'كل الصور (MiB)';

  @override
  String get requestBudgetUnlimited => 'بلا حد';

  @override
  String get requestBudgetImageCount => 'عدد الصور';

  @override
  String get requestBudgetBody => 'محتوى الطلب (MiB)';

  @override
  String get requestBudgetProviderHelp =>
      'فحوصات محلية قبل الإرسال، وليست حدود المزوّد. اترك الحقل فارغًا لاستخدام القيمة الافتراضية المعروضة. أحجام الصور تشمل ترميز Base64؛ وحجم الطلب يشمل محتوى JSON كاملًا.';

  @override
  String get requestBudgetModelHelp =>
      'تجاوز حدود الإرسال المحلية لهذا النموذج. الحقول الفارغة ترث إعدادات المزوّد المعروضة. أحجام الصور تشمل ترميز Base64؛ وحجم الطلب يشمل محتوى JSON كاملًا.';

  @override
  String get requestBudgetRetentionHelp =>
      'الإدارة التلقائية للصور تستخدم هذه الحدود وأي عدد صور تضبطه في «سياق الصور». الميزانيات الأكبر قد تزيد استهلاك ذاكرة الجهاز.';

  @override
  String get requestBudgetInvalid =>
      'أدخل أحجامًا موجبة وعدد صور صحيحًا موجبًا، أو اترك الحقول فارغة للوراثة.';

  @override
  String requestBudgetBytes(String mib, int bytes) {
    return '$mib MiB ($bytes بايت)';
  }

  @override
  String requestBudgetSingleError(int index, String actual, String limit) {
    return 'فحص Kelivo المحلي: الصورة $index حجمها بعد الترميز $actual، وتتجاوز حد الصورة الواحدة $limit.';
  }

  @override
  String requestBudgetTotalError(String actual, String limit) {
    return 'فحص Kelivo المحلي: إجمالي الصور بعد الترميز $actual، ويتجاوز ميزانية الصور $limit.';
  }

  @override
  String requestBudgetCountError(String actual, int limit) {
    return 'فحص Kelivo المحلي: يحتوي الطلب على $actual صورة، ويتجاوز الحد $limit.';
  }

  @override
  String requestBudgetBodyError(String actual, String limit) {
    return 'فحص Kelivo المحلي: محتوى الطلب الكامل $actual، ويتجاوز ميزانية الطلب $limit.';
  }

  @override
  String get requestBudgetPinnedError => 'هذه الصورة مثبّتة.';

  @override
  String get requestBudgetImageHint =>
      'افتح «سياق الصور» لمراجعة الصور المُضمّنة والمثبّتة. قلّل حجم الصور أو عددها، أو ألغِ تثبيت الصور الأقدم، أو عدّل الميزانية من إعدادات المزوّد/النموذج.';

  @override
  String get requestBudgetBodyHint =>
      'اختصر المحادثة أو اضغطها، بما في ذلك نتائج الأدوات، أو عدّل ميزانية محتوى الطلب من إعدادات المزوّد/النموذج.';

  @override
  String imageContextEncodedSize(String size) {
    return '$size MiB بعد الترميز';
  }

  @override
  String get imageContextPinned => 'مثبّتة';

  @override
  String get imageContextSizeUnknown => 'يُفحص الحجم عند الإرسال';

  @override
  String requestBudgetAtLeast(String value) {
    return '$value على الأقل';
  }

  @override
  String get compressionNativeTitle => 'استخدام ضغط OpenAI على الخادم';

  @override
  String get compressionNativeHint =>
      'يستخدم نموذج المحادثة الحالي، ويتم الضغط على الخادم. إذا كان الضغط التلقائي مفعّلًا في هذه المحادثة، فسيستخدم هذه الطريقة أيضًا. يجب أن يدعم مزوّدك Responses API من OpenAI.';

  @override
  String get compressionNativeScopeHint =>
      'الإبقاء على أحدث الأدوار كما هي، وإرسال السجل الأقدم للضغط على الخادم. يستخدم الضغط التلقائي على الخادم نفس العدد؛ وعدد التلخيص النصي لا يتغير.';

  @override
  String get compressionNativeLabel => 'الضغط على الخادم';

  @override
  String get compressionNativeDescription =>
      'تُحفظ نتيجة الضغط من الخادم محليًا وتُستخدم في الإرسال التالي. لا يمكن عرضها أو تعديلها كنص. تُحفظ الرسائل الأصلية، ويمكنك التراجع عن هذا الضغط.';

  @override
  String get compressionNativeIncomplete =>
      'لم يُرجع الخادم نتيجة ضغط كاملة. السياق الأصلي لم يتغير.';

  @override
  String get compressionNativeScopeChanged =>
      'نتيجة الخادم هذه تخص اتصالًا أو حسابًا آخر. عُد إلى الاتصال الأصلي للمتابعة، أو تراجع عن هذا الضغط في المحادثة التي ما زالت تحتوي الأصول وأنشئ ملخصًا نصيًا.';

  @override
  String get compressionNativeTokenHint =>
      'استخدام الرموز للضغط على الخادم يُبلّغ عنه الخادم.';

  @override
  String get compressionNativeCopyHint =>
      'المحادثة الجديدة تحتفظ فقط بنتيجة الخادم الكاملة والأدوار الأخيرة التي أبقيتها. تبقى الأصول في المحادثة الأصلية ولا يمكن استعادتها بالتراجع هنا.';

  @override
  String get compressionNativeInputOverride =>
      'معامل input مخصص في إعدادات النموذج أو المساعد سيستبدل نتيجة الخادم. أزل ذلك المعامل قبل المتابعة.';

  @override
  String get compressionNativeAllHint =>
      'إرسال كل السجل الحالي للضغط على الخادم، دون الإبقاء على أصل حديث منفصل. ما زال بالإمكان عرض الرسائل الأصلية.';

  @override
  String get compressionNativeAutoHint =>
      'عندما يصل الاستخدام إلى النسبة المحددة، يشغّل نموذج المحادثة الحالي الضغط على الخادم، ثم يستمر الإرسال. إذا فشل، يُحفظ السياق الأصلي ولن يرجع إلى التلخيص النصي.';

  @override
  String get languageDisplayRussian => 'الروسية';

  @override
  String get languageDisplayTurkish => 'التركية';

  @override
  String get languageDisplayBangla => 'البنغالية';

  @override
  String get languageDisplayArabic => 'العربية';

  @override
  String get translationLanguageManagerTitle => 'لغات الترجمة';

  @override
  String get translationLanguageManagerHint =>
      'فعّل اللغات التي تريد إظهارها. اسحب لإعادة الترتيب.';

  @override
  String get translationLanguageManagerAdd => 'إضافة لغة';

  @override
  String get translationLanguageManagerEdit => 'تعديل اللغة';

  @override
  String get translationLanguageManagerDelete => 'حذف اللغة';

  @override
  String get translationLanguageManagerName => 'اسم اللغة';

  @override
  String get translationLanguageManagerFlag => 'رمز العَلَم (اختياري)';

  @override
  String get translationLanguageManagerInvalidFlag => 'أدخل رمز عَلَم واحدًا.';

  @override
  String get translationLanguageManagerAddAction => 'إضافة';

  @override
  String get translationLanguageManagerDuplicate =>
      'هذه اللغة موجودة في القائمة مسبقًا.';

  @override
  String get translationLanguageManagerShown => 'ظاهرة في القوائم';

  @override
  String get translationLanguageManagerHidden => 'مخفية';

  @override
  String get translationLanguageManagerKeepOne =>
      'أبقِ لغة ترجمة واحدة على الأقل ظاهرة.';

  @override
  String get translationLanguageManagerSaveFailed =>
      'تعذّر حفظ لغات الترجمة. حاول مرة أخرى.';

  @override
  String sideDrawerDeleteConfirmContent(String title) {
    return 'حذف «$title»؟';
  }

  @override
  String get backupPageCherryImportWarning =>
      'هذه الميزة تجريبية. تستورد المساعدين والمحادثات والمزوّدين والملفات. بعض المزوّدين يتطلبون ‎/v1 أو ‎/v1beta في نهاية الرابط الأساسي. انسخ بياناتك احتياطيًا قبل الاستيراد. هل تريد متابعة اختيار ملف؟';

  @override
  String get themePaletteDefault => 'افتراضي';

  @override
  String get themePaletteBlue => 'أزرق أثيري';

  @override
  String get themePaletteGreen => 'أخضر الخيزران';

  @override
  String get themePalettePurple => 'بنفسجي الغسق';

  @override
  String get themePaletteYellow => 'ذهبي كهرماني';

  @override
  String get themePaletteSmokyRose => 'وردي مدخّن';

  @override
  String get themePaletteTerracotta => 'طين التيراكوتا';

  @override
  String get themePaletteMonochrome => 'رمادي صقيعي';

  @override
  String get themePaletteDocument => 'نعناعي يانع';

  @override
  String get themePaletteCustom => 'مخصص';

  @override
  String get statsPageClose => 'إغلاق';

  @override
  String get statsPageRangeToday => 'اليوم';

  @override
  String get statsPageRangeLast7Days => '7 أيام';

  @override
  String get statsPageRangeThisMonth => 'هذا الشهر';

  @override
  String get statsPageTabOverview => 'نظرة عامة';

  @override
  String get statsPageTabRequests => 'الطلبات';

  @override
  String get statsPageHeatMessages => 'الرسائل';

  @override
  String statsPageHeatmapDayDetails(
    String date,
    String messages,
    String tokens,
    String cost,
  ) {
    return '$date\nالرسائل: $messages\nالرموز: $tokens\nالتكلفة: $cost';
  }

  @override
  String get statsPageMetricTokens => 'الرموز';

  @override
  String get statsPageMetricCost => 'التكلفة';

  @override
  String get statsPageMetricRequests => 'الطلبات';

  @override
  String statsPageHeatmapSummary(int active, int streak) {
    return 'العام الماضي · $active يوم نشاط · أطول سلسلة $streak يوم';
  }

  @override
  String get statsPageCostTitle => 'المُنفق';

  @override
  String statsPageCostChange(String change) {
    return '$change مقارنة بالفترة السابقة';
  }

  @override
  String statsPageRequestCount(String count) {
    return '$count طلب';
  }

  @override
  String statsPageRequestTimes(String count) {
    return '$count×';
  }

  @override
  String statsPageTokenCount(String count) {
    return '$count رمز';
  }

  @override
  String statsPageCacheHit(String rate) {
    return 'إصابة الذاكرة المؤقتة $rate';
  }

  @override
  String get statsPageByProvider => 'حسب المزوّد';

  @override
  String get statsPageByModel => 'حسب النموذج';

  @override
  String get statsPageByPurpose => 'حسب الغرض';

  @override
  String get statsPageByAssistant => 'حسب المساعد';

  @override
  String get statsPageDimensionProvider => 'المزوّد';

  @override
  String get statsPageOther => 'أخرى';

  @override
  String get statsPageTrendTitle => 'الاتجاه';

  @override
  String get statsPageCompositionTitle => 'تفصيل الرموز';

  @override
  String get statsPageUncachedInput => 'إدخال غير مخزّن مؤقتًا';

  @override
  String get statsPageCacheRead => 'قراءة الذاكرة المؤقتة';

  @override
  String get statsPageCacheWrite => 'كتابة الذاكرة المؤقتة';

  @override
  String get statsPageOutput => 'الإخراج';

  @override
  String get statsPageReasoning => 'منها استدلال';

  @override
  String get statsPageCacheHint =>
      'قراءات الذاكرة المؤقتة تُحتسب بسعر الذاكرة المؤقتة، لذا نسبة الإصابة الأعلى تجعل نفس الإدخال أرخص.';

  @override
  String get statsPagePurposeTitle => 'الغرض';

  @override
  String get statsPagePurposeHint => 'الطلبات غير المحادثة تُحتسب هنا أيضًا';

  @override
  String get statsPagePurposeChat => 'المحادثة';

  @override
  String get statsPagePurposeToolRound => 'جولات الأدوات';

  @override
  String get statsPagePurposeTitleGeneration => 'العناوين';

  @override
  String get statsPagePurposeSummary => 'الملخصات';

  @override
  String get statsPagePurposeTranslate => 'الترجمة';

  @override
  String get statsPagePurposeOcr => 'OCR';

  @override
  String get statsPagePurposeSuggestion => 'الاقتراحات';

  @override
  String get statsPagePurposeMemory => 'الذاكرة';

  @override
  String get statsPagePurposeCompression => 'ضغط السياق';

  @override
  String get statsPagePurposeScheduled => 'المهام المجدولة';

  @override
  String get statsPagePurposeMedia => 'الإنشاء';

  @override
  String get statsPageModelTitle => 'النماذج';

  @override
  String get statsPageRequestsColumn => 'الطلبات';

  @override
  String get statsPageInputColumn => 'الإدخال';

  @override
  String get statsPageOutputColumn => 'الإخراج';

  @override
  String get statsPageCacheHitColumn => 'إصابة الذاكرة المؤقتة';

  @override
  String get statsPageSpeedColumn => 'السرعة';

  @override
  String get statsPageCostColumn => 'التكلفة';

  @override
  String get statsPageTimeColumn => 'الوقت';

  @override
  String get statsPageDurationColumn => 'المدة';

  @override
  String statsPageSpeedValue(String speed) {
    return '$speed رمز/ث';
  }

  @override
  String get statsPageEstimatedHint =>
      '≈ تشير إلى استخدام لم يبلّغ عنه المزوّد؛ وتم تقديره محليًا.';

  @override
  String get statsPageUnpriced => 'بلا سعر';

  @override
  String get statsPageSetPrice => 'تعيين السعر';

  @override
  String get statsPageShowMore => 'عرض المزيد';

  @override
  String get statsPageShowLess => 'عرض أقل';

  @override
  String get statsPageConversationTitle => 'أكثر المحادثات';

  @override
  String get statsPageModelUsageTitle => 'استخدام النماذج';

  @override
  String get statsPageAssistantUsageTitle => 'استخدام المساعدين';

  @override
  String get statsPageTopicVolumeTitle => 'حجم المواضيع';

  @override
  String get statsPageTopicColumn => 'الموضوع';

  @override
  String get statsPageMessagesColumn => 'الرسائل';

  @override
  String get statsPageTopicsColumn => 'المواضيع';

  @override
  String get statsPageShowAll => 'عرض الكل';

  @override
  String get statsPageRankEmpty => 'لا شيء بعد';

  @override
  String get statsPageDeletedConversation => 'محادثة محذوفة';

  @override
  String get statsPageDeletedAssistant => 'مساعد محذوف';

  @override
  String get statsPageQuotaTitle => 'حصة الاشتراك';

  @override
  String get statsPageEmptyBody =>
      'يُسجّل الاستخدام من رسالتك التالية فصاعدًا. حذف محادثة لا يمسح ما استهلكته مسبقًا.';

  @override
  String statsPageUnpricedNotice(int count, String tokens) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نموذج بلا سعر',
      one: 'نموذج واحد بلا سعر',
    );
    return '$_temp0؛ و$tokens رمز غير مُضمّنة في التكلفة.';
  }

  @override
  String statsPageOtherCurrencyNotice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب مُسعّرة',
      one: 'طلب واحد مُسعّر',
    );
    return '$_temp0 بعملة أخرى وغير مُضمّنة. عيّن سعر صرف لتضمينها.';
  }

  @override
  String get statsPageFootnote =>
      'التكاليف مقدّرة محليًا من أسعارك ونسبك وسعر الصرف. فاتورة المزوّد هي المرجع.';

  @override
  String get statsPageReprice => 'إعادة الحساب بالأسعار الحالية';

  @override
  String get statsPageRepriceBody =>
      'ستُعاد حساب التكاليف في النطاق الزمني المحدد بأسعار النماذج ونسب المزوّدين وسعر الصرف الحالية. الطلبات التي لم يعد لنموذجها سعر تحتفظ بتكلفتها.';

  @override
  String get statsPageCurrencyTitle => 'عملة العرض';

  @override
  String get statsPageCurrencyRateLabel => 'سعر الصرف';

  @override
  String get statsPageCurrencyRateHint =>
      'يُستخدم لتحويل الأسعار المدرجة بالعملة الأخرى. اتركه فارغًا لإبقائها دون تحويل.';

  @override
  String get statsPageRequestStopped => 'متوقف';

  @override
  String get statsPageRequestFailed => 'فشل';

  @override
  String get statsPageRequestBackfilled => 'سجل سابق';

  @override
  String providerPricingTitle(String name) {
    return 'التسعير · $name';
  }

  @override
  String get providerPricingEntry => 'التسعير';

  @override
  String get providerPricingRateLabel => 'نسبة السعر';

  @override
  String get providerPricingRateSuffix => '× سعر القائمة';

  @override
  String get providerPricingRateHint =>
      'ما يحتسبه هذا المزوّد مقارنة بسعر القائمة للنموذج. 1 يعني سعر القائمة.';

  @override
  String get providerPricingTopUpLabel => 'سعر الشحن';

  @override
  String get providerPricingTopUpSuffix => '= 1 رصيد';

  @override
  String get providerPricingTopUpHint =>
      'تكلفة وحدة واحدة من رصيد هذا المزوّد عليك. اتركه فارغًا لاستخدام عملة القائمة.';

  @override
  String get providerPricingExampleTitle =>
      'نموذج مُدرج بسعر 1.00 دولار لكل مليون رمز يكلّف';

  @override
  String get providerPricingExampleList => 'سعر القائمة';

  @override
  String providerPricingExampleRate(String rate) {
    return '× نسبة السعر $rate';
  }

  @override
  String providerPricingExampleTopUp(String rate) {
    return '× سعر الشحن $rate';
  }

  @override
  String get compressionNativeImported => 'تم تحميل الضغط من الخادم';

  @override
  String get compressionNativeImportedDescription =>
      'تبدأ هذه المحادثة بنتيجة الضغط من الخادم وأحدث الأدوار. لا يمكن عرض النتيجة أو تعديلها كنص. تبقى الأصول الأقدم في المحادثة الأصلية ولا يمكن استعادتها بالتراجع هنا.';

  @override
  String get compressionNativeOpenSource => 'فتح المحادثة الأصلية';

  @override
  String get compressionNativeOriginalsUnavailable =>
      'هذه المحادثة لا تحتوي على أصول لنتيجة الخادم المحمّلة. يمكنك متابعة استخدام الضغط على الخادم، أو العودة إلى المحادثة الأصلية لعرض الأصول أو إنشاء ملخص نصي.';

  @override
  String get compressionNativeTemporaryCopyHint =>
      'المحادثة المؤقتة الجديدة تحتفظ فقط بنتيجة الخادم الكاملة والأدوار الأخيرة. عند مغادرة المحادثة المؤقتة الأصلية، تُحذف هي وأي أصول لم تُنقل ولا يمكن استعادتها هنا.';

  @override
  String get compressionNativeSourceUnavailable =>
      'تحتوي هذه المحادثة على نتيجة الخادم الكاملة والأدوار الأخيرة التي أبقيتها. المحادثة الأصلية لم تعد متاحة. الأصول غير المنسوخة هنا لا يمكن استعادتها، ولا يمكن عرض النتيجة أو تعديلها كنص.';

  @override
  String get modelDetailSheetImageGenerationModel => 'نموذج الصور';

  @override
  String get modelDetailSheetImageGenerationAuto => 'تلقائي';

  @override
  String get modelDetailSheetImageGenerationComplexity => 'تعقيد الصورة';

  @override
  String get modelDetailSheetImageGenerationComplexityDefault => 'افتراضي';

  @override
  String get modelDetailSheetImageGenerationComplexityLow => 'منخفض';

  @override
  String get modelDetailSheetImageGenerationComplexityMedium => 'متوسط';

  @override
  String get modelDetailSheetImageGenerationComplexityHigh => 'عالٍ';

  @override
  String get modelDetailSheetImageGenerationComplexityDescription =>
      'يتحكم في تخطيط الصورة بشكل منفصل عن استدلال المحادثة. الافتراضي يستخدم سلوك الخادم وقد يرث استدلال المحادثة.';

  @override
  String get modelDetailSheetImageGenerationOAuthHint =>
      'تسجيل الدخول عبر ChatGPT قد يستخدم نموذج صور مختلفًا. إعدادات النموذج والتعقيد تعتمد على دعم الخادم.';

  @override
  String get imageGenerationComplexityErrorHint =>
      'عيّن استدلال المحادثة إلى «تلقائي» وتعقيد الصورة إلى «افتراضي»، ثم أعد محاولة توليد الصورة. تسجيل الدخول عبر ChatGPT قد يستخدم نموذج صور مختلفًا أو يرفض تحديد التعقيد صراحة.';

  @override
  String get workspaceEnvNativeShellTitle => 'Shell الافتراضي';

  @override
  String get workspaceEnvNativeShellHint =>
      'اتركه فارغًا للاكتشاف التلقائي. وإلا، أدخل المسار المطلق لـ PowerShell أو cmd أو shell يدعم ‎-lc (مثل bash أو zsh أو fish). ينطبق هذا الإعداد على هذا الجهاز فقط.';

  @override
  String get workspaceEnvNativeShellInvalid =>
      'تعذّر تشغيل هذا الـ shell. تحقق من مساره المطلق وصياغة الأوامر المدعومة.';

  @override
  String get workspaceEnvNativeShellUnavailable => 'Shell غير متاح';

  @override
  String get workspaceEnvNativeShellDetect => 'الاكتشاف مرة أخرى';

  @override
  String get workspaceEnvNativeShellSave => 'حفظ';

  @override
  String get desktopAutostartTitle => 'التشغيل عند بدء النظام';

  @override
  String get desktopAutostartDescription =>
      'تشغيل Kelivo عند تسجيل الدخول إلى هذا الكمبيوتر.';

  @override
  String get desktopAutostartHiddenTitle =>
      'الإخفاء في العلبة عند التشغيل التلقائي';

  @override
  String get desktopAutostartHiddenDescription =>
      'يتطلب التشغيل عند بدء النظام وأيقونة العلبة. فتح Kelivo يدويًا يُظهر النافذة دائمًا.';

  @override
  String get desktopAutostartUnsupported =>
      'التشغيل عند بدء النظام يتطلب macOS 13 أو أحدث.';

  @override
  String get desktopAutostartError =>
      'تعذّر تطبيق إعداد بدء التشغيل. تحقق من هذا التطبيق في إعدادات بدء التشغيل أو عناصر تسجيل الدخول في النظام وحاول مرة أخرى.';

  @override
  String get compressionOutputBudget => 'الحد الإجمالي للإخراج (بالرموز)';

  @override
  String get compressionOutputBudgetHint =>
      'يشمل التفكير والملخص نفسه. اتركه فارغًا لاستخدام طول الملخص. إذا كان التفكير مفعّلًا، يمكنك رفع هذا الحد دون إطالة الملخص. حد الإخراج الخاص بالنموذج ما زال ساريًا.';

  @override
  String get responseOutputLimitReached =>
      'اقتُطع الرد: حد الإخراج يشمل الاستدلال. ارفع حد الإخراج أو قلّل الاستدلال قبل إعادة المحاولة.';

  @override
  String responseContextLimitReached(int inputTokens, int contextWindow) {
    return 'اقتُطع الرد: استخدم هذا الطلب $inputTokens رمز إدخال، قريبًا من حد السياق البالغ $contextWindow رمز. اختصر السياق قبل إعادة المحاولة.';
  }

  @override
  String get responseRetryWithoutImages =>
      'إعادة المحاولة بدون صور (مع الإبقاء على الأصول)';

  @override
  String get browserOperationTimeout => 'مهلة العملية';

  @override
  String get browserOperationTimeoutDescription =>
      'أقصى مدة انتظار لأمر المتصفح. يمكن للمساعد فحص الصفحة بعد انتهاء المهلة.';

  @override
  String browserOperationTimeoutSeconds(int seconds) {
    return '$seconds ثانية';
  }

  @override
  String get browserErrObservationRequired =>
      'افحص الصفحة قبل المتابعة؛ العملية السابقة غير مؤكدة.';

  @override
  String get storageAttachmentRetention => 'تنظيف المرفقات تلقائيًا';

  @override
  String get storageAttachmentRetentionDays => 'الأيام قبل التنظيف';

  @override
  String get storageAttachmentRetentionImmediately => 'التنظيف فورًا';

  @override
  String get storageAttachmentRetentionHint =>
      'بعد حذف رسائل أو محادثات، تُزال الصور والملفات التي لم تعد مستخدمة تلقائيًا.';

  @override
  String get storageAttachmentUnused => 'غير مستخدم';

  @override
  String storageAttachmentPending(String date) {
    return 'بانتظار التنظيف · $date';
  }

  @override
  String storageAttachmentConversations(String names) {
    return 'المحادثات: $names';
  }

  @override
  String get storageAttachmentCleanUnused => 'تنظيف غير المستخدم';

  @override
  String get storageAttachmentProtectedHint =>
      'سيتم الاحتفاظ بالملفات التي ما زالت مستخدمة.';

  @override
  String storageAttachmentDeleteConfirm(int count) {
    return 'حذف $count ملف غير مستخدم الآن؟ سيتم الاحتفاظ بالملفات التي ما زالت مستخدمة.';
  }

  @override
  String get storageAttachmentRetentionDelayed => 'التنظيف لاحقًا';

  @override
  String get storageAttachmentRetentionInvalidDays =>
      'أدخل من 1 إلى 3650 يومًا.';

  @override
  String get storageAttachmentDeleteLocalImage => 'حذف الصورة المحلية';

  @override
  String get storageAttachmentDeleteLocalImageConfirm =>
      'حذف هذه الصورة من هذا الجهاز؟ ستحتفظ المحادثات المدرجة أدناه برسائلها، لكن الصورة لن تكون متاحة للعرض أو الإرسال.';

  @override
  String get storageAttachmentImageRetained =>
      'تم الاحتفاظ بالصورة. تغيّر استخدامها أو ما زالت ميزة أخرى تحتاجها.';

  @override
  String get storageAttachmentImageDeleted => 'تم حذف الصورة';

  @override
  String get storageAttachmentImagesCleanupHint =>
      'حدّد الصور لحذفها. اضغط على اسم المحادثة تحت الصورة لعرض رسالتها الأصلية.';

  @override
  String get storageImagesShowUsage => 'تفاصيل الاستخدام';

  @override
  String storageImagesConfirmRemoval(int count, int chats) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صورة محلية',
      few: '$count صور محلية',
      two: 'صورتين محليتين',
      one: 'صورة محلية واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chats,
      locale: localeName,
      other: 'ستظهر «الصورة محذوفة» مكان الصور في $chats محادثة.',
      one: 'ستظهر «الصورة محذوفة» مكان الصور في محادثة واحدة.',
      zero: 'لا توجد محادثات تستخدم هذه الصور.',
    );
    return 'حذف $_temp0؟ $_temp1';
  }

  @override
  String storageImagesKeptCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيتم الإبقاء على $count من الصور المحددة.',
      one: 'سيتم الإبقاء على صورة محددة واحدة.',
    );
    return '$_temp0';
  }

  @override
  String get storageAttachmentImageCopiesPending =>
      'تم حذف الصورة. سيعيد Kelivo محاولة تنظيف نسخها في المحادثات.';

  @override
  String get storageAttachmentImageFrozen =>
      'هذه الصورة محمية لأن سياق محادثة مضغوطًا قد يرسل نسخة محفوظة منها.';

  @override
  String get storageImageShowSource => 'عرض الرسالة الأصلية';

  @override
  String get storageImageSourceNotFound =>
      'لم يُعثر على رسالة تستخدم هذه الصورة في النسخة الحالية من هذه المحادثة.';

  @override
  String get storageImageSourceBusy =>
      'يتم توليد رد. حاول مرة أخرى عند انتهائه.';

  @override
  String get storageImageSourceFailed =>
      'تعذّر البحث عن الرسالة الأصلية. حاول مرة أخرى.';

  @override
  String get storageAttachmentDetailsTitle => 'معلومات الملف';

  @override
  String get compressionCarryTitle => 'الإبقاء على رسائلي كما هي';

  @override
  String get compressionCarryHint =>
      'من الجزء الذي يصبح ملخصًا، تُرسل رسائلك إلى النموذج كما كتبتها، وليس فقط كما يعيد الملخص روايتها.';

  @override
  String get compressionCarryCountLabel => 'إرسال الأحدث';

  @override
  String get compressionCarryUnit => 'رسالة';

  @override
  String get compressionCarryAll => 'أكبر عدد ممكن';

  @override
  String get compressionCarryAllHint =>
      'بدون عدد محدد. يبدأ من الأحدث ويرجع حتى يمتلئ تقريبًا؛ وإذا كانت الأقدم طويلة جدًا، تُرسل بدايتها ونهايتها فقط.';

  @override
  String get compressionCarryEarlier => 'إعادة رسائل من الملخصات السابقة أيضًا';

  @override
  String get compressionCarryEarlierHint =>
      'يمكن تضمين رسائلك من الأجزاء المضغوطة سابقًا أيضًا.';

  @override
  String compressionCarryPreview(int count, int replyCount, String tokens) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count رسالة مستخدم',
      one: 'رسالة مستخدم واحدة',
    );
    String _temp1 = intl.Intl.pluralLogic(
      replyCount,
      locale: localeName,
      other: '$replyCount رد',
      one: 'رد واحد',
    );
    return '$_temp0 · $_temp1 · حوالي $tokens رمز';
  }

  @override
  String get compressionCarryNone =>
      'الجزء الذي يتم تلخيصه لا يحتوي رسائل منك.';

  @override
  String compressionCarryNotFit(int count) {
    return '$count رسالة أقدم لا تتسع ولن تُرسل هذه المرة.';
  }

  @override
  String compressionCarryMoreRows(int count) {
    return '$count أخرى';
  }

  @override
  String get compressionCarryOverBudget =>
      'هذه الرسائل قد تتجاوز ما يستطيع النموذج الحالي استيعابه. أرسل عددًا أقل، أو انتقل إلى نموذج بسياق أكبر.';

  @override
  String compressionCarryFitAction(int count) {
    return 'التغيير إلى $count';
  }

  @override
  String get compressionCarryTruncated =>
      'طويلة جدًا؛ تُرسل بدايتها ونهايتها فقط';

  @override
  String get compressionCarryAutoToo => 'الضغط التلقائي سيفعل الشيء نفسه.';

  @override
  String get compressionCarryNewChatText =>
      'الصور والملفات لا تُنقل إلى المحادثة الجديدة؛ النص فقط.';

  @override
  String get compressionCarryServerKeeps =>
      'هذه الخدمة تحتفظ برسائلك السابقة بنفسها عند الضغط.';

  @override
  String get contextDetailCarried => 'مُرسلة كما كُتبت';

  @override
  String contextDetailCarriedCount(int count) {
    return '$count من رسائلك السابقة';
  }

  @override
  String get contextDetailServerKept => 'تحتفظ بها الخدمة';

  @override
  String get contextCarriedEditHint =>
      'هذا يغيّر فقط النص المُرسل إلى النموذج. الرسالة الأصلية في المحادثة تبقى كما هي.';

  @override
  String get contextCarriedEmpty =>
      'لا يمكن أن يكون فارغًا. لإيقاف إرساله، اختر «إيقاف الإرسال».';

  @override
  String get contextCarriedRemove => 'إيقاف الإرسال';

  @override
  String get contextCarriedRemoveConfirm =>
      'لن يُرسل هذا إلى النموذج بعد الآن. الرسالة الأصلية في المحادثة لا تتأثر.';

  @override
  String get contextCarriedSourceDeleted =>
      'حُذف الأصل؛ ولم يتبقَّ إلا هذا النص';

  @override
  String get compressionCarryReply => 'تضمين الرد أيضًا';

  @override
  String compressionCarryReplyTokens(String tokens) {
    return '+حوالي $tokens';
  }

  @override
  String get compressionCarryReplyInKept =>
      'الرد موجود مسبقًا في الأدوار المحفوظة';

  @override
  String get contextCarriedReplyLabel => 'الرد';

  @override
  String get contextCarriedRemoveReply => 'عدم إرسال الرد';

  @override
  String get imageEditorCancel => 'إلغاء';

  @override
  String get imageEditorDone => 'تم';

  @override
  String get imageEditorUndo => 'تراجع';

  @override
  String get imageEditorRedo => 'إعادة';

  @override
  String get imageEditorToolCrop => 'قص';

  @override
  String get imageEditorToolDraw => 'رسم';

  @override
  String get imageEditorToolText => 'نص';

  @override
  String get imageEditorToolMosaic => 'تشويش';

  @override
  String get imageEditorPen => 'قلم';

  @override
  String get imageEditorArrow => 'سهم';

  @override
  String get imageEditorEraser => 'ممحاة';

  @override
  String get imageEditorAspectFree => 'حر';

  @override
  String get imageEditorAspectOriginal => 'الأصلي';

  @override
  String get imageEditorRotate => 'تدوير لليسار';

  @override
  String get imageEditorFlip => 'قلب';

  @override
  String get imageEditorTextPlain => 'عادي';

  @override
  String get imageEditorTextOutline => 'محدد';

  @override
  String get imageEditorTextFill => 'معبأ';

  @override
  String get imageEditorAlign => 'محاذاة';

  @override
  String get imageEditorMosaicBrush => 'فرشاة';

  @override
  String get imageEditorMosaicRect => 'مربع';

  @override
  String get imageEditorDiscardTitle => 'تجاهل التغييرات؟';

  @override
  String get imageEditorKeepEditing => 'متابعة التعديل';

  @override
  String get imageEditorDiscard => 'تجاهل';

  @override
  String get imageEditorProcessFailed => 'تعذّرت معالجة الصورة';

  @override
  String get imageEditorRetry => 'إعادة المحاولة';

  @override
  String get imageEditorRemove => 'إزالة';

  @override
  String get imageEditorRestore => 'استرجاع';

  @override
  String imageEditorColor(String color) {
    return 'اللون $color';
  }

  @override
  String get imageViewerPageEditButton => 'تعديل';

  @override
  String get imageViewerPageFileSize => 'حجم الصورة';

  @override
  String get compressionCarryModeCount => 'أحدث الرسائل';

  @override
  String get compressionCarryListTitle => 'معاينة الرسائل';

  @override
  String get compressionCarrySelectAllReplies => 'تحديد كل الردود';

  @override
  String get compressionCarryDeselectAllReplies => 'إلغاء تحديد كل الردود';

  @override
  String get compressionCarryPairNotFit =>
      'هذه الرسالة وردّها يتجاوزان الميزانية المتبقية. سيتم استبعادهما معًا.';

  @override
  String compressionCarryImageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صورة',
      few: '$count صور',
      two: 'صورتان',
      one: 'صورة واحدة',
    );
    return '$_temp0';
  }

  @override
  String compressionCarryAttachmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مرفقًا',
      few: '$count مرفقات',
      two: 'مرفقان',
      one: 'مرفق واحد',
    );
    return '$_temp0';
  }

  @override
  String get compressionCarryNoText => 'لا يوجد نص للرسالة';

  @override
  String get compressionCarryInvalidCount => 'أدخل رقمًا من 1 إلى 10,000.';

  @override
  String get backupRunningInBackground => 'سيستمر النسخ الاحتياطي في الخلفية';

  @override
  String backupBackgroundFailed(String error) {
    return 'فشل النسخ الاحتياطي في الخلفية: $error';
  }

  @override
  String get backupAutoEnableTitle =>
      'النسخ الاحتياطي تلقائيًا عند حلول الموعد';

  @override
  String get backupAutoEnableHint =>
      'عند حلول الموعد المجدول، ينسخ Kelivo احتياطيًا أثناء وجود التطبيق في المقدمة. إذا أُغلق التطبيق أو أُنهي، لا يستمر النسخ الاحتياطي ولا يُستأنف؛ وفي المرة التالية التي تفتح فيها التطبيق، يُجرى نسخ احتياطي كامل واحد إذا كان ما زال مستحقًا.';

  @override
  String get backupAutoDestinationTitle => 'وجهة النسخ الاحتياطي التلقائي';

  @override
  String get backupAutoDestinationWebDav => 'WebDAV';

  @override
  String get backupAutoDestinationS3 => 'S3';

  @override
  String get backupAutoDestinationLocal => 'مجلد محلي';

  @override
  String get backupAutoNeedRemoteHint => 'أعدّ WebDAV أو S3 أولًا.';

  @override
  String get backupAutoNeedDestinationHint =>
      'أعدّ WebDAV أو S3، أو اختر مجلدًا محليًا أولًا.';

  @override
  String get backupAutoNeedFolderHint => 'اختر مجلدًا للنسخ الاحتياطي أولًا.';

  @override
  String get backupAutoLocalFolderChoose => 'اختيار مجلد…';

  @override
  String get backupAutoLocalFolderChange => 'تغيير المجلد';

  @override
  String get backupAutoLocalFolderInvalid =>
      'اختر مجلدًا خارج مجلد بيانات التطبيق نفسه.';

  @override
  String get backupAutoLocalRetentionTitle => 'الاحتفاظ بحد أقصى';

  @override
  String backupAutoLocalRetentionCount(int count) {
    return '$count نسخة احتياطية';
  }

  @override
  String get backupAutoLocalRetentionUnlimited => 'بلا حد';

  @override
  String get backupAutoLocalNow => 'النسخ الاحتياطي إلى هذا المجلد الآن';

  @override
  String get backupAutoLocalDirUnavailable =>
      'تعذّرت الكتابة في المجلد المختار. تحقق من أنه ما زال متاحًا، أو اختر مجلدًا آخر. لن يغيّر Kelivo الموقع المحفوظ من تلقاء نفسه.';

  @override
  String get backupAutoLocalDirPermission =>
      'ليس لديك إذن الكتابة في المجلد المختار. يُرجى اختيار المجلد مرة أخرى. لن يغيّر Kelivo الموقع المحفوظ من تلقاء نفسه.';

  @override
  String get backupAutoLocalDirFull =>
      'لا توجد مساحة كافية على القرص، لذا لم يكتمل النسخ الاحتياطي. نسخك الاحتياطية السابقة ما زالت موجودة.';

  @override
  String get backupAutoLocalBookmarkLost =>
      'تعذّر على Kelivo الوصول إلى المجلد المختار. يُرجى اختياره مرة أخرى. لن يتغير الموقع المحفوظ تلقائيًا.';

  @override
  String get backupAutoNextTitle => 'النسخ الاحتياطي التلقائي التالي';

  @override
  String get backupAutoRememberPasswordTitle =>
      'تذكر كلمة المرور على هذا الجهاز؟';

  @override
  String get backupAutoRememberPasswordMessage =>
      'تذكر كلمة المرور على هذا الجهاز حتى تعمل النسخ الاحتياطية التلقائية. تبقى على هذا الجهاز ولا تُرفع أبدًا.';

  @override
  String get backupAutoRememberPasswordConfirm => 'تذكر';

  @override
  String get backupAutoRememberPasswordDecline => 'ليس الآن';

  @override
  String get backupAutoRememberDeclined =>
      'لم يُفعّل النسخ الاحتياطي التلقائي. سيصلك تذكير عند حلول الموعد.';

  @override
  String get backupAutoKeychainUnavailable =>
      'تعذّر على Kelivo الوصول إلى سلسلة مفاتيح النظام لكلمة مرور النسخ الاحتياطي. ما زال بإمكانك النسخ الاحتياطي يدويًا.';

  @override
  String get backupAutoSucceeded => 'اكتمل النسخ الاحتياطي التلقائي';

  @override
  String backupAutoFailed(String error) {
    return 'فشل النسخ الاحتياطي التلقائي: $error';
  }

  @override
  String get backupAutoFailedPassword =>
      'فشل النسخ الاحتياطي التلقائي: كلمة المرور غير صحيحة.';

  @override
  String get backupReminderSidebarSubtitleAutoFailed =>
      'لم يكتمل النسخ الاحتياطي التلقائي. تحقق من الشبكة أو انسخ احتياطيًا يدويًا.';

  @override
  String get backupEncryptionOnHintRemembered =>
      'النسخ الاحتياطية مشفّرة. كلمة المرور محفوظة على هذا الجهاز.';

  @override
  String get backupRememberPasswordOnDevice =>
      'تذكر كلمة المرور على هذا الجهاز';

  @override
  String get backupForgetDisablesAutomaticHint =>
      'إيقاف هذا يوقف النسخ الاحتياطية التلقائية أيضًا.';

  @override
  String get backupManualPasswordHint =>
      'أدخل كلمة المرور التي عيّنتها للنسخ الاحتياطية المشفّرة.';

  @override
  String get backupManualPasswordNotSaved =>
      'تعذّر حفظ كلمة المرور على هذا الجهاز. سيستمر هذا النسخ الاحتياطي.';

  @override
  String get backupEncryptionAlgorithm => 'خوارزمية التشفير';

  @override
  String get backupEncryptionAlgorithmHint =>
      'AES-256-GCM هي الافتراضية. ChaCha20-Poly1305 قد تسرّع النسخ الاحتياطية الكبيرة. لاستعادتها، استخدم إصدارًا من Kelivo يدعم ChaCha20-Poly1305.';

  @override
  String get backupEncryptionChangePassword =>
      'تغيير كلمة مرور النسخ الاحتياطي';

  @override
  String get backupMacKeychainNeedsUnlock =>
      'تعذّر على macOS فتح سلسلة مفاتيح تسجيل الدخول. افتح «الوصول إلى سلسلة المفاتيح»، وافتح قفل «login»، ثم حاول مرة أخرى في Kelivo.';

  @override
  String get backupMacOpenKeychainAccess => 'فتح «الوصول إلى سلسلة المفاتيح»';

  @override
  String get backupMacKeychainAccessDenied =>
      'رفض macOS الوصول إلى كلمة مرور النسخ الاحتياطي. إذا ظهرت نافذة من النظام، فاسمح لـ Kelivo بالوصول. يمكنك أيضًا التحقق من سلسلة المفاتيح الافتراضية وأذونات عنصر كلمة المرور في «الوصول إلى سلسلة المفاتيح».';

  @override
  String get worldBookGroupActions => 'إجراءات المجموعة';

  @override
  String get worldBookGroupLabel => 'المجموعة';

  @override
  String get worldBookOrder => 'ترتيب الحقن';

  @override
  String get worldBookGroupOrder => 'إعادة ترتيب المجموعات';

  @override
  String worldBookGroupSelectedBooks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تحديد $count كتاب',
      one: 'تم تحديد كتاب واحد',
    );
    return '$_temp0';
  }

  @override
  String get worldBookGroupUngrouped => 'بدون مجموعة';

  @override
  String get worldBookGroupNew => 'مجموعة جديدة';

  @override
  String get worldBookGroupName => 'اسم المجموعة';

  @override
  String get worldBookGroupNameInvalid => 'أدخل اسم مجموعة فريدًا.';

  @override
  String get worldBookGroupRename => 'إعادة تسمية المجموعة';

  @override
  String get worldBookGroupDelete => 'حذف المجموعة';

  @override
  String worldBookGroupDeleteMessage(String group) {
    return 'ستُنقل الكتب في «$group» إلى «بدون مجموعة».';
  }

  @override
  String get worldBookGroupMove => 'نقل إلى مجموعة';

  @override
  String get worldBookGroupSelectBooks => 'تحديد كتب العالم';

  @override
  String get worldBookGroupSaveFailed => 'تعذّر حفظ تغييراتك. حاول مرة أخرى.';

  @override
  String get worldBookGroupSelectAll => 'تحديد الكل في المجموعة';

  @override
  String get worldBookGroupClearSelection => 'مسح تحديد المجموعة';

  @override
  String get sidebarSettingsTitle => 'الشريط الجانبي';

  @override
  String get sidebarCustomize => 'تخصيص الشريط الجانبي';

  @override
  String get sidebarLayoutTitle => 'التخطيط';

  @override
  String get sidebarPresetCurrent => 'كلاسيكي';

  @override
  String get sidebarPresetNavigation => 'قائمة تنقل';

  @override
  String get sidebarPresetAssistantBottom => 'المساعد في الأسفل';

  @override
  String get sidebarPresetAllTop => 'تنقل علوي';

  @override
  String get sidebarPresetCustom => 'تخطيط مخصص';

  @override
  String get sidebarReorderTitle => 'ترتيب الشريط الجانبي';

  @override
  String get sidebarReorderHint =>
      'اسحب المقبض لنقل عنصر فوق قائمة المحادثات أو تحتها.';

  @override
  String get sidebarReorderHandle => 'إعادة الترتيب';

  @override
  String get sidebarBlockUser => 'شريط المستخدم';

  @override
  String get sidebarBlockSearch => 'شريط البحث';

  @override
  String get sidebarBlockEntries => 'العناصر';

  @override
  String get sidebarBlockAssistant => 'المساعد';

  @override
  String get sidebarBlockConversations => 'قائمة المحادثات';

  @override
  String get sidebarBlockTop => 'الأعلى';

  @override
  String get sidebarBlockBottom => 'الأسفل';

  @override
  String get sidebarDisplayAs => 'نمط الاختصارات';

  @override
  String get sidebarStyleList => 'قائمة';

  @override
  String get sidebarStyleIcons => 'أيقونات';

  @override
  String get sidebarVisibilityShow => 'إظهار';

  @override
  String get sidebarMore => 'المزيد';

  @override
  String get sidebarVisibilityHidden => 'إخفاء';

  @override
  String get sidebarLocationEntries => 'قائمة العناصر';

  @override
  String get sidebarLocationSearch => 'بجانب البحث';

  @override
  String get sidebarLocationUserBar => 'أيقونات شريط المستخدم';

  @override
  String get sidebarLocationMore => 'في «المزيد»';

  @override
  String get sidebarLocationHidden => 'مخفي من الشريط الجانبي';

  @override
  String get sidebarLocationRail => 'شريط الأيقونات الجانبي';

  @override
  String get sidebarMenuShow => 'إظهار في الشريط الجانبي';

  @override
  String get sidebarMenuMore => 'نقل إلى «المزيد»';

  @override
  String get sidebarMenuHide => 'إخفاء من الشريط الجانبي';

  @override
  String get sidebarHideCustomize => 'إخفاء من «المزيد»';

  @override
  String get sidebarShowCustomizeInMore =>
      'إظهار إعدادات الشريط الجانبي في «المزيد»';

  @override
  String get sidebarShowCustomizeInMoreHint =>
      'متاحة أيضًا في الإعدادات › التفضيلات › الشريط الجانبي.';

  @override
  String get sidebarCenterSearchContent => 'توسيط الأيقونة ونص التلميح';

  @override
  String get sidebarHideSingleAssistant =>
      'إخفاء أداة التبديل عند وجود مساعد واحد فقط';

  @override
  String get sidebarRestoreDefaults => 'استعادة الافتراضي';

  @override
  String get sidebarOpenSettings => 'فتح إعدادات الشريط الجانبي…';

  @override
  String get creationTitle => 'الإنشاء';

  @override
  String get creationTopics => 'المواضيع';

  @override
  String get creationNewTopic => 'موضوع جديد';

  @override
  String get creationNameAfterSending => 'يُسمّى بعد أول موجّه';

  @override
  String get creationPromptTitle => 'يستخدم بداية موجّهك كعنوان';

  @override
  String get creationSearchTopics => 'البحث في المواضيع والموجّهات';

  @override
  String get creationTopicsEmpty => 'تظهر المواضيع هنا بعد أول موجّه';

  @override
  String get creationNaming => 'جارٍ تسمية الموضوع…';

  @override
  String get creationRenameTopic => 'إعادة تسمية الموضوع';

  @override
  String get creationDeleteTopic => 'حذف الموضوع';

  @override
  String get creationDeleteTopicBody =>
      'حذف هذا الموضوع وكل إنشاءاته؟ الصور المرتبطة في المحادثات وقوائم المراجع ستصبح غير متاحة أيضًا.';

  @override
  String get creationImage => 'صورة';

  @override
  String get creationVideo => 'فيديو';

  @override
  String get creationImagePrompt => 'صِف الصورة المراد إنشاؤها';

  @override
  String get creationVideoPrompt => 'صِف الفيديو المراد توليده';

  @override
  String get creationNewImagePrompt => 'صِف صورة لبدء موضوع جديد';

  @override
  String get creationNewVideoPrompt => 'صِف فيديو لبدء موضوع جديد';

  @override
  String get creationSelectModel => 'اختيار النموذج';

  @override
  String get creationSearchModels => 'البحث في النماذج أو المزوّدين';

  @override
  String get creationNoModelTitle => 'لا توجد نماذج صور أو فيديو بعد';

  @override
  String get creationNoModelBody =>
      'يستخدم «الإنشاء» نماذج الصور والفيديو المُعدّة في المزوّدين. سجّل الدخول باشتراك، أو أدخل مفتاح API لـ fal أو مزوّد آخر.';

  @override
  String get creationEmptyTitle => 'ابدأ بفكرة';

  @override
  String get creationEmptyBody =>
      'صِف ما تريد إنشاءه. إرسال أول موجّه يبدأ موضوعًا للنتيجة والتعديلات اللاحقة.';

  @override
  String get creationAddReference => 'إضافة صورة مرجعية';

  @override
  String creationReferenceTooLarge(int limit) {
    return 'يجب ألا يتجاوز حجم كل صورة مرجعية $limit MiB.';
  }

  @override
  String get creationImageUse => 'استخدام الصور';

  @override
  String creationAutoProtocol(String protocol) {
    return 'تلقائي · $protocol';
  }

  @override
  String creationProtocolFirstFrameOnly(String protocol) {
    return '$protocol (الإطار الأول فقط)';
  }

  @override
  String get creationSeedanceProtocolHint => 'الاسم يوحي بأنه نموذج Seedance';

  @override
  String get creationSwitchToArk => 'استخدام Ark / Seedance';

  @override
  String get creationArkRelayHint =>
      'يُستخدم Ark / Seedance. يجب أن تدعم البوابة واجهة Ark API.';

  @override
  String get creationArkEndpointNameHint =>
      'أدخل اسم النموذج، مثل Seedance 2.5، للتعرّف على نقطة الاتصال هذه.';

  @override
  String creationArkEndpointRecognized(String model) {
    return 'تم التعرّف عليه من الاسم: $model';
  }

  @override
  String get creationVideoReferenceLimitHelp =>
      'اضبطه على صفر لإخفاء وضع الصور المرجعية لنموذج الفيديو هذا.';

  @override
  String creationKeptImageCount(int count) {
    return 'تم الإبقاء على $count صورة';
  }

  @override
  String get creationApiProtocol => 'بروتوكول API للإنشاء';

  @override
  String get creationApiProtocolHelp =>
      '«تلقائي» يستخدم API المزوّد. للبوابات المخصصة، اختر البروتوكول المذكور في توثيقها.';

  @override
  String get creationAspectRatio => 'نسبة العرض إلى الارتفاع';

  @override
  String get creationCountLabel => 'عدد الصور';

  @override
  String get creationDuration => 'المدة';

  @override
  String creationDurationSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$seconds ثانية',
      one: 'ثانية واحدة',
    );
    return '$_temp0';
  }

  @override
  String get creationResolution => 'الدقة';

  @override
  String get creationFirstLastFrame => 'الإطار الأول والأخير';

  @override
  String get creationFirstFrame => 'الإطار الأول';

  @override
  String get creationLastFrame => 'الإطار الأخير';

  @override
  String get creationBothFramesRequired => 'اختر الإطار الأول والأخير معًا.';

  @override
  String get creationFirstFrameRequired =>
      'اختر إطارًا أول. الإطار الأخير اختياري.';

  @override
  String get creationFirstFrameOnly => 'هذا النموذج يدعم الإطار الأول.';

  @override
  String get creationImageModels => 'نماذج الصور';

  @override
  String get creationVideoModels => 'نماذج الفيديو';

  @override
  String get creationPlayVideo => 'تشغيل الفيديو';

  @override
  String get creationPauseVideo => 'إيقاف الفيديو مؤقتًا';

  @override
  String get creationMuteVideo => 'كتم الصوت';

  @override
  String get creationUnmuteVideo => 'إلغاء كتم الصوت';

  @override
  String get creationOpenVideo => 'فتح في مشغّل النظام';

  @override
  String get creationFullScreen => 'ملء الشاشة';

  @override
  String get creationExitFullScreen => 'الخروج من ملء الشاشة';

  @override
  String get creationSaveVideo => 'حفظ الفيديو';

  @override
  String get creationParameters => 'خيارات التوليد';

  @override
  String get creationAuto => 'تلقائي';

  @override
  String get creationGenerate => 'توليد';

  @override
  String get creationWaitingImage => 'جارٍ إنشاء الصورة';

  @override
  String get creationWaitingVideo => 'جارٍ تحضير الفيديو';

  @override
  String get creationDownloading => 'جارٍ التنزيل';

  @override
  String get creationFailed => 'فشل التوليد';

  @override
  String get creationInterrupted => 'توقف التوليد عند إغلاق التطبيق';

  @override
  String get creationCancelled => 'أُلغي';

  @override
  String get creationPartial => 'تعذّر حفظ بعض النتائج';

  @override
  String get creationRetry => 'حاول مرة أخرى';

  @override
  String get creationCopyPrompt => 'نسخ الموجّه';

  @override
  String get creationReuseSettings => 'إعادة استخدام المدخلات';

  @override
  String get creationReuseDraftReplaced => 'تم استبدال مدخلات المسودة';

  @override
  String get creationReuseUndo => 'تراجع';

  @override
  String get creationReuseUndoUnavailable =>
      'تغيّرت المسودة. لم يعد التراجع متاحًا.';

  @override
  String creationReuseSkippedReferences(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّرت إضافة $count من الصور المرجعية إلى المسودة.',
      one: 'تعذّرت إضافة صورة مرجعية واحدة إلى المسودة.',
    );
    return '$_temp0';
  }

  @override
  String get creationSaveImage => 'حفظ الصورة';

  @override
  String get creationCopyImage => 'نسخ الصورة';

  @override
  String get creationShare => 'مشاركة';

  @override
  String get creationReferenceImagesLabel => 'الصور المرجعية';

  @override
  String get creationReferenceDeleted => 'تم حذف هذه الصورة المرجعية';

  @override
  String get creationOriginalDeleted => 'حُذفت الصورة من «الإنشاء»';

  @override
  String get creationMaskLabel => 'القناع';

  @override
  String get creationDeleteItem => 'حذف الإنشاء';

  @override
  String get creationDeleteItemBody =>
      'حذف هذا الإنشاء؟ الصور المرتبطة في المحادثات وقوائم المراجع ستصبح غير متاحة أيضًا.';

  @override
  String get creationActionFailed => 'تعذّر إكمال الإجراء';

  @override
  String get creationOptionSaved => 'تم الحفظ';

  @override
  String get creationOptionCopied => 'تم النسخ';

  @override
  String get backupScopeCreations => 'الإنشاءات';

  @override
  String creationQueuePosition(int count) {
    return 'في الانتظار · $count قبله';
  }

  @override
  String creationImagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صورة',
      one: 'صورة واحدة',
    );
    return '$_temp0';
  }

  @override
  String creationGenerationCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count توليد',
      one: 'توليد واحد',
    );
    return '$_temp0';
  }

  @override
  String creationWorksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count إنشاء',
      one: 'إنشاء واحد',
    );
    return '$_temp0';
  }

  @override
  String creationTopicCount(int count) {
    return 'المواضيع $count';
  }

  @override
  String get creationMoreOptions => 'خيارات إضافية';

  @override
  String get creationImageSize => 'حجم الصورة';

  @override
  String get creationCustomImageSize => 'حجم مخصص';

  @override
  String get creationCustomImageSizeHint => 'العرض × الارتفاع، مثل 1536×864';

  @override
  String get creationInvalidImageSize =>
      'استخدم مضاعفات 16، بحد أقصى 3840 بكسل لكل ضلع و8,294,400 بكسل إجمالًا. يجب أن تكون النسبة بين 1:3 و3:1. الصور الثابتة تحتاج 655,360 بكسل على الأقل.';

  @override
  String get creationExtraHighQuality => 'عالية جدًا';

  @override
  String get creationMaxQuality => 'قصوى';

  @override
  String get creationOutputCompression => 'ضغط المخرجات';

  @override
  String get creationGifFrameCount => 'عدد إطارات GIF';

  @override
  String get creationGifFrameDuration => 'مدة الإطار (م.ث)';

  @override
  String get creationImageModeration => 'مستوى فلترة المحتوى';

  @override
  String get creationGoogleSearch => 'بحث Google';

  @override
  String get creationImageResponse => 'محتوى الرد';

  @override
  String get creationImagesOnly => 'صور فقط';

  @override
  String get creationImagesAndText => 'صور ونص';

  @override
  String get creationQuality => 'الجودة';

  @override
  String get creationLowQuality => 'منخفضة';

  @override
  String get creationMediumQuality => 'متوسطة';

  @override
  String get creationHighQuality => 'عالية';

  @override
  String get creationNegativePrompt => 'الموجّه السلبي';

  @override
  String get creationSeed => 'البذرة (Seed)';

  @override
  String get creationTransparentBackground => 'خلفية شفافة';

  @override
  String get creationOutputFormat => 'تنسيق الإخراج';

  @override
  String get creationExtraJson => 'معاملات إضافية (JSON)';

  @override
  String get creationExtraJsonHint =>
      'تُرسل هذه القيم مع كل طلب. يمكنك تجاوزها من «خيارات إضافية».';

  @override
  String get creationModelKnown =>
      'القيم الافتراضية مأخوذة من بيانات النماذج المدمجة في Kelivo. التغييرات تنطبق على هذا النموذج فقط.';

  @override
  String get creationModelUnknown =>
      'ملأ Kelivo المعاملات الشائعة. يمكنك تعديلها بالاستعانة بتوثيق مزوّدك.';

  @override
  String get creationMaxPerRequest => 'الحد الأقصى لكل طلب';

  @override
  String get creationMaxPerRequestHelp =>
      'الدفعات الأكبر تُقسّم إلى عدة طلبات وتُحفظ في مجموعة واحدة.';

  @override
  String get creationReferenceLimit => 'الصور المرجعية';

  @override
  String get creationReferenceLimitHelp =>
      'عيّنه إلى صفر لإخفاء الصور المرجعية والتعديل لهذا النموذج.';

  @override
  String get creationRatioHelp =>
      'اختر النسب المتاحة في «الإنشاء». «تلقائي» يترك القرار للنموذج.';

  @override
  String get creationMediaOther => 'خيارات أخرى';

  @override
  String get creationEnableOptionHelp =>
      'إظهار عنصر التحكم هذا في «خيارات إضافية».';

  @override
  String get creationImageTypeHelp =>
      'نماذج الصور تظهر في «الإنشاء» وفي أداة توليد الصور.';

  @override
  String get creationVideoTypeHelp => 'نماذج الفيديو تظهر في «الإنشاء».';

  @override
  String get creationFalKeyHint =>
      'أنشئ مفتاحًا من fal.ai › Dashboard › API Keys';

  @override
  String get creationFalCatalogHint =>
      'استخدم «جلب» لتصفح كتالوج fal المباشر، أو استخدم + لإضافة نموذج بمعرّف نقطة الوصول.';

  @override
  String falUnsupportedInput(String field) {
    return 'هذا النموذج يتطلب $field، ولا يستطيع «الإنشاء» توفيره.';
  }

  @override
  String get falUnsupportedOutput =>
      'هذا النموذج لا يُرجع صورة أو فيديو يستطيع «الإنشاء» حفظه.';

  @override
  String get falAdditionalSettings => 'إعدادات إضافية';

  @override
  String get falRefreshAdditionalSettings => 'تحديث إعدادات النموذج';

  @override
  String get falNoPublishedSettings => 'لم ينشر fal إعدادات لنقطة الوصول هذه.';

  @override
  String get falNoAdditionalSettings => 'هذا النموذج ليس له إعدادات إضافية.';

  @override
  String get falCopyDraftId => 'نسخ معرّف المسودة';

  @override
  String get falOptionalPrompt => 'الموجّه (اختياري)';

  @override
  String get falWatermark => 'علامة مائية';

  @override
  String get falSyncMode => 'الوضع المتزامن';

  @override
  String get falSafetyChecker => 'تفعيل فاحص الأمان';

  @override
  String get falCheckingModel => 'جارٍ فحص النموذج…';

  @override
  String get falInvalidEndpointId =>
      'أدخل معرّف نقطة وصول fal، مثل fal-ai/flux/dev.';

  @override
  String get creationOptionalTitle => 'تسمية هذا العمل (اختياري)';

  @override
  String get falCatalogMore => 'تحميل نماذج أكثر';

  @override
  String get falCatalogNoMatch => 'لا توجد نماذج صور أو فيديو مطابقة';

  @override
  String falCatalogLoadFailed(String error) {
    return 'تعذّر تحميل بيانات نماذج fal ($error)';
  }

  @override
  String get creationFalModelId => 'معرّف النموذج';

  @override
  String get creationSelectPlatformImage => 'اختيار صورة';

  @override
  String get creationPlatformOptions => 'خيارات خاصة بالنموذج';

  @override
  String get creationParameterRequired => 'مطلوب';

  @override
  String get creationBackground => 'الخلفية';

  @override
  String get creationOpaqueBackground => 'معتمة';

  @override
  String get creationTransparentOption => 'شفافة';

  @override
  String get creationChatModelBadge => 'نموذج محادثة';

  @override
  String get creationCommonOptions => 'الخيارات الشائعة';

  @override
  String get creationNoCommonOptions => 'هذا النموذج ليس له خيارات شائعة.';

  @override
  String get creationGallery => 'كل الإنشاءات';

  @override
  String get creationFilterAll => 'الكل';

  @override
  String get creationFilterImages => 'الصور';

  @override
  String get creationFilterVideos => 'الفيديوهات';

  @override
  String get creationFilterFavorites => 'المفضلة';

  @override
  String get creationSearchGallery => 'البحث في الموجّهات أو المواضيع';

  @override
  String get creationGalleryEmpty => 'لا توجد إنشاءات بعد';

  @override
  String get creationFavoritesEmpty => 'لا توجد مفضلة بعد';

  @override
  String get creationGalleryNoResults => 'لا توجد إنشاءات مطابقة';

  @override
  String get creationShowInTopic => 'عرض في الموضوع';

  @override
  String get creationFavorite => 'إضافة إلى المفضلة';

  @override
  String get creationUnfavorite => 'إزالة من المفضلة';

  @override
  String get creationFavorited => 'تمت الإضافة إلى المفضلة';

  @override
  String get creationUnfavorited => 'تمت الإزالة من المفضلة';

  @override
  String get creationTopicDisplay => 'عرض المواضيع';

  @override
  String get creationCoversAndTitles => 'الأغلفة والعناوين';

  @override
  String get creationCoversOnly => 'الأغلفة فقط';

  @override
  String get creationTopicList => 'قائمة';

  @override
  String get creationAutoTitle => 'تسمية المواضيع تلقائيًا';

  @override
  String get creationAutoTitleHelp =>
      'استخدام نموذج تلخيص العناوين لتسمية الموضوع من أول موجّه فيه.';

  @override
  String get creationAutoTitleOffHelp => 'استخدام بداية أول موجّه كعنوان.';

  @override
  String get creationCustomCount => 'مخصص';

  @override
  String get creationCustomCountMaximum => 'حتى 16';

  @override
  String creationRequestSplit(String model, int limit, int requests) {
    return '$model يُنتج حتى $limit صورة لكل طلب. سيتم تجميع $requests طلب معًا.';
  }

  @override
  String get creationNoModelPlaceholder =>
      'أضف نموذجًا يستطيع إنشاء الوسائط أولًا';

  @override
  String get creationConnectChatGPT => 'تسجيل الدخول إلى ChatGPT';

  @override
  String get creationConnectGrok => 'تسجيل الدخول إلى Grok';

  @override
  String get creationConfigureFal => 'إعداد fal';

  @override
  String get creationOtherProviders => 'مزوّدون آخرون';

  @override
  String get creationChooseReferenceFile => 'اختيار ملفات…';

  @override
  String get creationChooseFromLibrary => 'اختيار من الصور';

  @override
  String get creationTakeReferencePhoto => 'التقاط صورة';

  @override
  String get creationPasteReference => 'لصق صورة';

  @override
  String get creationRecentImages => 'الصور الأخيرة';

  @override
  String get creationReferenceDrop => 'أفلت لإضافة صور مرجعية';

  @override
  String get creationLastFrameDrop => 'أفلت هنا لتعيينه كإطار أخير';

  @override
  String get creationFirstFrameDrop => 'أفلت لتعيين الإطار الأول';

  @override
  String get creationReferenceDropHint =>
      'يمكنك أيضًا إفلات الصور على «الإنشاء».';

  @override
  String get creationNoClipboardImage => 'لا توجد صورة في الحافظة';

  @override
  String get creationReferenceAdded => 'تمت الإضافة إلى المراجع';

  @override
  String get creationReferenceAlreadyAdded => 'موجودة مسبقًا في مراجعك';

  @override
  String creationReferenceLimitReached(int count) {
    return 'هذا النموذج يقبل حتى $count صورة مرجعية.';
  }

  @override
  String creationReferenceUnsupported(String model) {
    return '$model لا يدعم الصور المرجعية';
  }

  @override
  String get creationReferenceIgnored =>
      'تبقى مراجعك في المسودة. يمكن لنموذج يقبلها استخدامها.';

  @override
  String get creationRecentChat => 'المحادثة';

  @override
  String get creationRecentCreation => 'الإنشاء';

  @override
  String creationReferenceSlotsAvailable(int count) {
    return 'اختر حتى $count إضافية';
  }

  @override
  String get creationTapToSelect => 'اضغط على صورة لتحديدها';

  @override
  String creationSelectedImages(int count) {
    return 'تم تحديد $count';
  }

  @override
  String creationAddSelected(int count) {
    return 'إضافة ($count)';
  }

  @override
  String get creationRecentEmpty => 'لا توجد صور حديثة';

  @override
  String get creationEditImage => 'تعديل الصورة';

  @override
  String get creationUseReference => 'استخدام كمرجع';

  @override
  String get creationEditReference => 'التعديل باستخدام هذه الصورة';

  @override
  String get creationEditPrompt => 'ما الذي يجب تغييره؟';

  @override
  String get creationEditPromptExample =>
      'مثلًا، استخدم خلفية شاطئ مع الإبقاء على الشخص والإضاءة';

  @override
  String get creationEditOriginalRatio => 'النسبة الأصلية';

  @override
  String get creationEditNewGroup => 'توليد مجموعة جديدة';

  @override
  String get creationEditHelp => 'يظهر التعديل كمجموعة جديدة في هذا الموضوع.';

  @override
  String get creationEditStarted =>
      'بدأ التعديل. ستظهر النتيجة في أسفل هذا الموضوع.';

  @override
  String get creationEditedResult => 'النتيجة المعدّلة';

  @override
  String get creationEditedFrom => 'معدّلة من';

  @override
  String get creationRepeat => 'التوليد مرة أخرى';

  @override
  String get creationDeleteBatch => 'حذف المجموعة';

  @override
  String creationDeleteBatchBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حذف هذه المجموعة وملفاتها البالغة $count من هذا الجهاز؟',
      one: 'حذف هذه المجموعة وملفها من هذا الجهاز؟',
      zero: 'حذف سجل التوليد هذا من هذا الجهاز؟',
    );
    return '$_temp0 الصور المرتبطة في المحادثات وقوائم المراجع ستصبح غير متاحة أيضًا.';
  }

  @override
  String get creationRequestDetails => 'تفاصيل الطلب';

  @override
  String get creationNoRequestDetails => 'لا تتوفر تفاصيل للطلب.';

  @override
  String creationReferenceSummary(int count, int limit) {
    return 'المراجع $count / $limit';
  }

  @override
  String get creationPrevious => 'الإنشاء السابق';

  @override
  String get creationNext => 'الإنشاء التالي';

  @override
  String get creationWaitingSketch => 'جارٍ رسم التكوين';

  @override
  String get creationWaitingDetails => 'جارٍ تحسين التفاصيل';

  @override
  String get creationWaitingFinish => 'جارٍ إنهاء الصورة';

  @override
  String get creationWaitingVideoMotion => 'جارٍ تخطيط الحركة';

  @override
  String get creationWaitingVideoFrames => 'جارٍ توليد الإطارات';

  @override
  String get creationWaitingVideoFinish => 'جارٍ إنهاء الفيديو';

  @override
  String get creationWaitingLong => 'يستغرق وقتًا أطول قليلًا';

  @override
  String get creationSuggestionPoster => 'صمّم ملصقًا بسيطًا لحفل موسيقي';

  @override
  String get creationSuggestionLandscape => 'ارسم قرية جبلية عند الفجر';

  @override
  String get creationSuggestionProduct => 'صوّر كوبًا خزفيًا في ضوء نهار ناعم';

  @override
  String get creationSuggestionIllustration =>
      'ارسم ثعلبًا تحت سماء مرصّعة بالنجوم';

  @override
  String get creationSuggestionRoom => 'ارسم ركن قراءة بخشب دافئ';

  @override
  String get creationSuggestionSticker => 'اصنع مجموعة ملصقات نباتات مرحة';

  @override
  String get creationSuggestionMotion => 'اقتراب بطيء من حديقة ممطرة';

  @override
  String get creationSuggestionOcean => 'أمواج تتكسر على الشاطئ عند الغروب';

  @override
  String get creationWaitingDraft => 'جارٍ توليد المسودة الأولى';

  @override
  String get creationWaitingScene => 'جارٍ تجهيز المشهد';

  @override
  String get creationWaitingVideoRendering => 'جارٍ عرض الحركة';

  @override
  String get creationWaitingVideoComposite => 'جارٍ تركيب الفيديو';

  @override
  String get creationWaitingNearlyDone => 'اقتربنا من الانتهاء';

  @override
  String creationUseGroupReferences(int count) {
    return 'استخدام الـ $count كلها كمراجع';
  }

  @override
  String get creationDownloadFailed => 'فشل التنزيل';

  @override
  String get creationAutomaticRetry => 'إعادة محاولة تلقائية';

  @override
  String get creationNoAutomaticRetry => 'إعادة محاولة يدوية';

  @override
  String get creationRetryHistory => 'سجل إعادة المحاولة';

  @override
  String get creationLoggedRequest => 'بيانات الطلب الوصفية';

  @override
  String get creationLoggedResponse => 'بيانات الرد الوصفية';

  @override
  String get creationDefaultImage => 'نموذج توليد الصور';

  @override
  String get creationDefaultImageHelp =>
      'يُستخدم للصور في «الإنشاء» ولأداة توليد الصور في المحادثة.';

  @override
  String get creationDefaultVideo => 'نموذج توليد الفيديو';

  @override
  String get creationDefaultVideoHelp => 'يُستخدم في وضع الفيديو في «الإنشاء».';

  @override
  String get creationDefaultEnhance => 'نموذج تحسين الموجّهات';

  @override
  String get creationDefaultEnhanceHelp =>
      'يحسّن الموجّهات في «الإنشاء». تُضمَّن الصور المرجعية إذا كان هذا النموذج يدعم إدخال الصور.';

  @override
  String creationEnhanceTemplateVariable(String variable) {
    return 'استخدم $variable لموجّه الإنشاء الحالي.';
  }

  @override
  String get creationLocalToolTitle => 'توليد الصور';

  @override
  String get creationLocalToolHelp =>
      'السماح لهذا المساعد برسم الصور أو تعديلها في المحادثة باستخدام نموذج توليد الصور الافتراضي.';

  @override
  String creationStorageFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملف',
      one: 'ملف واحد',
    );
    return '$_temp0';
  }

  @override
  String get creationSelectDefaultImage => 'اختر نموذج صور افتراضيًا';

  @override
  String get creationConfigureImageProvider =>
      'أضف نموذج صور أو فعّله في المزوّدين أولًا.';

  @override
  String get displayChatImagesAtToolCall =>
      'إظهار الصور المُولّدة عند استدعاء الأداة';

  @override
  String get displayChatImageInfo => 'إظهار تفاصيل الصور المُولّدة';

  @override
  String get displayChatImageLink => 'إظهار رابط إلى «الإنشاء»';

  @override
  String get creationLocalToolNeedsModel =>
      'اختر نموذجًا لتوليد الصور من «النماذج الافتراضية» أولًا.';

  @override
  String creationChatSource(String title) {
    return 'المحادثة · $title';
  }

  @override
  String get creationSendToChat => 'إرسال إلى المحادثة';

  @override
  String get creationShowInConversation => 'عرض في المحادثة';

  @override
  String get creationShowInCreation => 'عرض في «الإنشاء»';

  @override
  String get creationChatCancelled => 'أُلغي إنشاء الصورة';

  @override
  String get creationChatRegenerate => 'التوليد مرة أخرى';

  @override
  String get creationChatImageUnavailable => 'الصورة غير متاحة';

  @override
  String creationChatResultCaption(int count, String model, String ratio) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم توليد $count صورة',
      one: 'تم توليد صورة واحدة',
    );
    return '$_temp0 · $model · $ratio';
  }

  @override
  String get creationEnhance => 'تحسين الموجّه';

  @override
  String get creationEnhanceLoading => 'جارٍ إعادة صياغة الموجّه…';

  @override
  String get creationEnhanceResult => 'الموجّه المُعاد صياغته';

  @override
  String get creationEnhanceOriginal => 'الأصلي';

  @override
  String get creationEnhanceAgain => 'تجربة أخرى';

  @override
  String get creationEnhanceApply => 'استبدال';

  @override
  String get creationEnhanceNeedsModel =>
      'اختر نموذجًا لتحسين الموجّهات من «النماذج الافتراضية».';

  @override
  String get creationStorageHint =>
      'الصور والفيديوهات والصور المصغّرة والصور المرجعية التي يخزّنها «الإنشاء».';

  @override
  String get creationStorageDate => 'مسح الإنشاءات حتى هذا التاريخ';

  @override
  String creationStorageConfirm(String date) {
    return 'حذف التوليدات المكتملة حتى $date، بما فيها صورها وفيديوهاتها ونسخ المراجع؟ الصور من هذه التوليدات ستصبح غير متاحة في المحادثة أيضًا.';
  }

  @override
  String creationStorageRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم مسح $count توليد',
      one: 'تم مسح توليد واحد',
      zero: 'لا توجد توليدات لمسحها',
    );
    return '$_temp0';
  }

  @override
  String get creationStorageClean => 'المسح حسب التاريخ';

  @override
  String get creationDisplayAndGames => 'العرض وألعاب الانتظار';

  @override
  String get creationWaitGame => 'لعبة الانتظار';

  @override
  String get creationGameRandom => 'عشوائية';

  @override
  String get creationGameOff => 'معطّلة';

  @override
  String get creationGameSnake => 'الثعبان';

  @override
  String get creationGameBrick => 'كسر الطوب';

  @override
  String get creationGameSnakeControls =>
      'الثعبان. استخدم مفاتيح الأسهم أو W A S D أو السحب للتوجيه. اضغط Space للإيقاف المؤقت أو الاستئناف وEscape للخروج.';

  @override
  String get creationGameBrickControls =>
      'كسر الطوب. اسحب المضرب أو اضغط مطولًا على اليسار أو اليمين أو A أو D للتحريك. اضغط Space للإيقاف المؤقت أو الاستئناف وEscape للخروج.';

  @override
  String creationGameDuringImage(String game) {
    return 'العب $game أثناء توليد الصور';
  }

  @override
  String creationGameDuringVideo(String game) {
    return 'العب $game أثناء توليد الفيديو';
  }

  @override
  String creationGameScore(int score) {
    return 'النقاط $score';
  }

  @override
  String creationGamePaused(int score) {
    return 'متوقفة مؤقتًا · $score';
  }

  @override
  String creationGameEnded(int score) {
    return 'انتهت اللعبة · $score';
  }

  @override
  String creationGameCompleted(int score) {
    return 'الإنشاء جاهز · $score';
  }

  @override
  String get creationNoSelectableModels => 'لا توجد نماذج متاحة';

  @override
  String get creationNoMatchingTopics => 'لا توجد مواضيع مطابقة';

  @override
  String creationAllTopicCount(int count) {
    return 'كل المواضيع $count';
  }

  @override
  String get creationNoImageModels => 'لا توجد نماذج لتوليد الصور بعد';

  @override
  String get creationNoVideoModels => 'لا توجد نماذج لتوليد الفيديو بعد';

  @override
  String get creationFrameSources =>
      'أضف من الصور الأخيرة أو الملفات أو الحافظة';

  @override
  String creationFrameModelFirstOnly(String model) {
    return '$model يدعم الإطار الأول فقط';
  }

  @override
  String get creationSubscriptionLogin => 'اشتراك';

  @override
  String creationModelReferenceLimit(int count) {
    return 'حتى $count مرجع';
  }

  @override
  String get creationTextOnlyImage => 'نص إلى صورة';

  @override
  String get creationTextOnlyVideo => 'نص إلى فيديو';

  @override
  String get creationCustomCountLabel => 'عدد مخصص';

  @override
  String get creationPaymentHint =>
      'تحقق من رصيد المزوّد وحد الإنفاق لمفتاح API هذا.';

  @override
  String creationFailureCategory(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'network': 'اتصال الشبكة',
      'rateLimited': 'تجاوز حد الطلبات',
      'server': 'خطأ من المزوّد',
      'rejected': 'رُفض الطلب',
      'login': 'يلزم تسجيل الدخول',
      'unavailable': 'النموذج أو نقطة الوصول غير متاحة',
      'parameters': 'معاملات غير صالحة',
      'referenceTooLarge': 'المرجع كبير جدًا',
      'download': 'فشل التنزيل',
      'paymentRequired': 'يلزم الدفع',
      'invalidResponse': 'رد غير صالح',
      'other': 'خطأ في التوليد',
    });
    return '$_temp0';
  }

  @override
  String get creationInterruptedHelp =>
      'أُغلق التطبيق قبل انتهاء هذا الطلب. موجّهك وإعداداتك محفوظة.';

  @override
  String get creationCancelledHelp =>
      'موجّهك وإعداداتك محفوظة. يمكنك التوليد مرة أخرى في أي وقت.';

  @override
  String get creationChatImageReady => 'تم إنشاء الصورة';

  @override
  String get conversationSearchHint => 'البحث في المواضيع والرسائل';

  @override
  String get conversationSearchCancel => 'إلغاء';

  @override
  String get conversationSearchScopeAll => 'كل المساعدين';

  @override
  String get conversationSearchRecentQueries => 'عمليات البحث الأخيرة';

  @override
  String get conversationSearchClearRecent => 'مسح';

  @override
  String get conversationSearchRecentTopics => 'المواضيع الأخيرة';

  @override
  String get conversationSearchTopicsSection => 'المواضيع';

  @override
  String get conversationSearchMessagesSection => 'الرسائل';

  @override
  String conversationSearchShowAllTopics(int count) {
    return 'عرض كل المواضيع ($count)';
  }

  @override
  String conversationSearchMoreMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تطابق إضافي',
      one: 'تطابق إضافي واحد',
    );
    return '$_temp0';
  }

  @override
  String get conversationSearchCollapse => 'طيّ';

  @override
  String conversationSearchHiddenMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تطابق إضافي غير معروض',
      one: 'تطابق إضافي واحد غير معروض',
    );
    return '$_temp0';
  }

  @override
  String get conversationSearchRoleUser => 'أنت: ';

  @override
  String get conversationSearchRoleAssistant => 'المساعد: ';

  @override
  String get conversationSearchIndexingTitle => 'جارٍ فهرسة سجل رسائلك';

  @override
  String get conversationSearchIndexingBody =>
      'يحدث هذا مرة واحدة. يمكنك متابعة الكتابة أو المغادرة؛ والرسائل المفهرسة حتى الآن تظهر أدناه.';

  @override
  String conversationSearchNoResultsTitle(String query) {
    return 'لا توجد نتائج لـ «$query»';
  }

  @override
  String conversationSearchNoResultsInAssistant(String assistant) {
    return 'لا يحتويه أي عنوان موضوع أو رسالة لـ $assistant.';
  }

  @override
  String get conversationSearchNoResultsAnywhere =>
      'لا يحتويه أي عنوان موضوع أو رسالة.';

  @override
  String get conversationSearchSearchAll => 'البحث في كل المساعدين';

  @override
  String conversationSearchTruncated(int count) {
    return 'يتم عرض أحدث $count رسالة مطابقة. أضف كلمات لتضييق البحث.';
  }

  @override
  String conversationSearchSummary(int topics, String messages) {
    String _temp0 = intl.Intl.pluralLogic(
      topics,
      locale: localeName,
      other: '$topics موضوع',
      one: 'موضوع واحد',
    );
    return '$_temp0 · $messages رسالة';
  }

  @override
  String get conversationSearchKeySelect => 'تحديد';

  @override
  String get conversationSearchKeyOpen => 'فتح';

  @override
  String get conversationSearchKeyScope => 'تبديل النطاق';

  @override
  String get conversationSearchKeyClose => 'إغلاق';

  @override
  String get appUpdateSection => 'تحديث البرنامج';

  @override
  String appUpdateAboutVersion(String version, String build, String system) {
    return 'الإصدار $version ($build) · $system';
  }

  @override
  String get appUpdateOther => 'أخرى';

  @override
  String get appUpdateCheck => 'التحقق من التحديثات';

  @override
  String get appUpdateChecking => 'جارٍ التحقق…';

  @override
  String appUpdateLastCheck(String time) {
    return 'آخر تحقق $time';
  }

  @override
  String get appUpdateLatest => 'محدّث';

  @override
  String get appUpdateCheckFailed => 'تعذّر الوصول إلى خادم التحديثات';

  @override
  String appUpdateAvailable(String version) {
    return '$version متاح';
  }

  @override
  String get appUpdateAuto => 'التحقق من التحديثات تلقائيًا';

  @override
  String get appUpdateAutoHint =>
      'التحقق مرة عند بدء التشغيل وإظهار الإصدارات الجديدة في الشريط الجانبي';

  @override
  String appUpdateNew(String version) {
    return 'إصدار جديد $version';
  }

  @override
  String appUpdateCurrent(String version) {
    return 'الحالي $version';
  }

  @override
  String get appUpdateView => 'عرض';

  @override
  String get appUpdateUpdate => 'تحديث';

  @override
  String get appUpdateStoreHint => 'التحديث من App Store';

  @override
  String get appUpdateReleaseHint => 'التحديث من موقع Kelivo';

  @override
  String appUpdateDownloading(String version) {
    return 'جارٍ تنزيل $version';
  }

  @override
  String get appUpdateProgress => 'جارٍ التنزيل';

  @override
  String appUpdateRemaining(int seconds) {
    return 'متبقٍ حوالي $seconds ث';
  }

  @override
  String get appUpdateReady => 'التحديث جاهز';

  @override
  String appUpdateRestartHint(String version) {
    return 'أعد التشغيل للتحديث إلى $version';
  }

  @override
  String appUpdateInstallHint(String version) {
    return 'ثبّت للتحديث إلى $version';
  }

  @override
  String get appUpdateRestart => 'إعادة التشغيل';

  @override
  String get appUpdateInstall => 'تثبيت';

  @override
  String appUpdateManualTitle(String version) {
    return 'تم تنزيل $version';
  }

  @override
  String get appUpdateManualHint => 'يلزم التثبيت اليدوي';

  @override
  String get appUpdateInterrupted => 'توقف التنزيل';

  @override
  String appUpdatePartial(String size) {
    return 'تم تنزيل $size · يمكن الاستئناف';
  }

  @override
  String get appUpdateResume => 'استئناف';

  @override
  String get appUpdateCancelDownload => 'إلغاء التنزيل';

  @override
  String get appUpdateSkip => 'تخطي هذا الإصدار';

  @override
  String get appUpdateLater => 'لاحقًا';

  @override
  String get appUpdateDownload => 'تنزيل التحديث';

  @override
  String get appUpdateDownloadInstall => 'التنزيل والتثبيت';

  @override
  String get appUpdateStore => 'التحديث من App Store';

  @override
  String get appUpdateBackground => 'المتابعة في الخلفية';

  @override
  String get appUpdateDownloaded => 'تم التنزيل';

  @override
  String get appUpdateRestartInstall => 'إعادة التشغيل والتحديث';

  @override
  String appUpdateInterruptedHint(String size) {
    return 'توقف التنزيل. سيتم الاحتفاظ بـ $size المُنزّلة حتى تتمكن من الاستئناف.';
  }

  @override
  String get appUpdateResumeDownload => 'استئناف التنزيل';

  @override
  String get appUpdateReleaseLink => 'التنزيل من موقع Kelivo';

  @override
  String get appUpdateManual => 'التثبيت التلقائي غير متاح';

  @override
  String get appUpdateManualMac =>
      'افتح صورة القرص المُنزّلة واسحب Kelivo إلى «التطبيقات».';

  @override
  String get appUpdateManualDesktop =>
      'افتح الحزمة المُنزّلة لإكمال تثبيت هذا التحديث.';

  @override
  String get appUpdateOpenPackage => 'فتح الحزمة';

  @override
  String appUpdateInstalling(String version) {
    return 'جارٍ تثبيت $version';
  }

  @override
  String get appUpdateReopen => 'سيُعاد فتح Kelivo تلقائيًا';

  @override
  String get appUpdateAndroidHint =>
      'إذا طُلب منك، اختر «مثبّت الحزم». سيُغلق Kelivo أثناء التثبيت. بعد التثبيت، اضغط «فتح» للعودة إلى محادثتك.';

  @override
  String get appUpdatePermission => 'السماح لـ Kelivo بتثبيت التحديثات';

  @override
  String get appUpdatePermissionHint =>
      'يتطلب Android إذن «تثبيت التطبيقات غير المعروفة» ليتمكن Kelivo من تثبيت تحديثاته.';

  @override
  String get appUpdatePermissionOpen => 'فتح الإعدادات';

  @override
  String get appUpdatePermissionLater => 'ليس الآن';

  @override
  String appUpdateBusy(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يتم توليد $count رد',
      one: 'يتم توليد رد واحد',
    );
    return '$_temp0';
  }

  @override
  String get appUpdateBusyHint =>
      'إعادة التشغيل الآن ستقاطع الردود. يمكن لـ Kelivo الانتظار حتى تنتهي، ثم إعادة التشغيل والتحديث.';

  @override
  String get appUpdateRestartNow => 'إعادة التشغيل على أي حال';

  @override
  String get appUpdateWait => 'إعادة التشغيل بعد انتهاء الردود';

  @override
  String get appUpdateWaiting => 'بانتظار انتهاء الردود';

  @override
  String appUpdateInstalled(String version) {
    return 'تم التحديث إلى $version';
  }

  @override
  String get appUpdateWhatsNew => 'شاهد ما الجديد';

  @override
  String appUpdateNotes(String version) {
    return 'ما الجديد في Kelivo $version';
  }

  @override
  String get appUpdateAllNotes => 'عرض الإصدار كاملًا على GitHub';

  @override
  String get appUpdateDone => 'فهمت';

  @override
  String appUpdateDate(String date) {
    return 'صدر في $date';
  }

  @override
  String get appUpdateOpenFailed =>
      'تعذّر فتح المثبّت أو الرابط. يُرجى المحاولة مرة أخرى.';

  @override
  String get appUpdateInvalidPackage => 'حزمة تحديث غير صالحة';

  @override
  String get appUpdateInvalidHint =>
      'لا يمكن استخدام هذه الحزمة لهذا التحديث. نزّل نسخة جديدة وحاول مرة أخرى.';

  @override
  String get appUpdateDownloadAgain => 'التنزيل مرة أخرى';

  @override
  String get appUpdateManualLinux =>
      'افتح المجلد وانقل ملف AppImage الجديد إلى موقع قابل للكتابة تحتفظ فيه بـ Kelivo. وشغّله من هناك.';

  @override
  String get appUpdateOpenFolder => 'فتح المجلد';

  @override
  String get appUpdateCannotRead => 'تعذّر فتح صورة القرص';

  @override
  String get appUpdateCannotReadHint =>
      'التنزيل ما زال متاحًا. أعد محاولة التثبيت أو نزّل نسخة جديدة.';

  @override
  String get tokenUsageDisplayTitle => 'عرض استخدام الرموز';

  @override
  String get tokenUsageDetails => 'تفاصيل استخدام الرموز';

  @override
  String get tokenUsageTotal => 'الإجمالي';

  @override
  String get tokenUsageTotalItem => 'إجمالي الرموز';

  @override
  String get tokenUsageInputOutput => 'الإدخال والإخراج';

  @override
  String get tokenUsageCacheRate => 'نسبة إصابة الذاكرة المؤقتة';

  @override
  String tokenUsageCachePercent(String percent) {
    return 'الذاكرة المؤقتة $percent';
  }

  @override
  String get tokenUsageSpeed => 'السرعة';

  @override
  String get tokenUsageRequests => 'عدد الطلبات';

  @override
  String get tokenUsageUncached => 'غير مخزّن مؤقتًا';

  @override
  String get tokenUsageThinking => 'الاستدلال';

  @override
  String get tokenUsageAnswer => 'الإجابة';

  @override
  String get tokenUsageFirstResponse => 'أول استجابة';

  @override
  String get tokenUsageFirstOutput => 'أول مخرجات';

  @override
  String get tokenUsageLastRequest => 'آخر طلب';

  @override
  String get tokenUsageWholeTurn => 'الدور كاملًا';

  @override
  String tokenUsageContext(String percent, String window) {
    return '$percent من نافذة السياق · $window';
  }

  @override
  String tokenUsageCacheSavings(String amount) {
    return 'توفير الذاكرة المؤقتة $amount';
  }

  @override
  String get tokenUsagePosition => 'الموضع';

  @override
  String get tokenUsageCorner => 'أسفل الزاوية';

  @override
  String get tokenUsageBelow => 'أسفل الأزرار';

  @override
  String get tokenUsageCornerHint =>
      'يشارك السطر مع الأزرار. إذا ضاقت المساحة، ينتقل لسطر جديد ويبقى محاذيًا للطرف.';

  @override
  String get tokenUsageBelowHint =>
      'دائمًا في سطر مستقل، محاذيًا لبداية الرسالة.';

  @override
  String get tokenUsageInlineMobile =>
      'الإظهار أسفل الرسائل. اضغط على التسمية لتفاصيل أخرى.';

  @override
  String get tokenUsageInlineDesktop => 'الإظهار أسفل الرسائل';

  @override
  String get tokenUsageHoverHint => 'مرّر الفأرة فوق التسمية لتفاصيل أخرى.';

  @override
  String get tokenUsageRequestsHint =>
      'يظهر عدد الطلبات فقط للردود ذات الطلبات المتعددة.';

  @override
  String get tokenUsageMultiRequest => 'الردود ذات الطلبات المتعددة';

  @override
  String get tokenUsageShowWholeTurn => 'إظهار إجمالي الدور كاملًا';

  @override
  String get tokenUsagePreviewMobile => 'يمكن للخادم حينها اكتشاف التكرارات.';

  @override
  String get tokenUsagePreviewDesktop =>
      'انقله خارج الحلقة حتى تتشارك المحاولات الثلاث نفس المفتاح ويستطيع الخادم اكتشاف التكرارات.';

  @override
  String get mediaPricingTitle => 'تسعير التوليد';

  @override
  String get mediaPricingCatalog => 'السعر المرجعي من الكتالوج';

  @override
  String get mediaPricingUnit => 'وحدة الفوترة';

  @override
  String get mediaPricingRate => 'سعر الوحدة';

  @override
  String get mediaPricingRequest => 'لكل طلب';

  @override
  String get mediaPricingImage => 'لكل صورة';

  @override
  String get mediaPricingVideo => 'لكل فيديو';

  @override
  String get mediaPricingSecond => 'لكل ثانية فيديو';

  @override
  String get mediaPricingMegapixel => 'لكل ميغابكسل';

  @override
  String get mediaPricingTokens => 'لكل مليون رمز';

  @override
  String get mediaPricingRefresh => 'تحديث السعر المرجعي';

  @override
  String statsMediaVideoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فيديو',
      few: '$count فيديوهات',
      two: 'فيديوهان',
      one: 'فيديو واحد',
    );
    return '$_temp0';
  }

  @override
  String statsMediaSeconds(String seconds) {
    return '$seconds ث من الفيديو';
  }

  @override
  String statsMediaUnpriced(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نماذج لها طلبات بلا سعر',
      one: 'نموذج واحد له طلبات بلا سعر',
    );
    return '$_temp0';
  }

  @override
  String get messageFavoriteAdd => 'إضافة للمفضلة';

  @override
  String get messageFavoriteRemove => 'إزالة من المفضلة';

  @override
  String get messageFavoriteAdded => 'أُضيف إلى المفضلة';

  @override
  String get messageFavoriteRemoved => 'أُزيل من المفضلة';

  @override
  String get messageFavoriteView => 'عرض';

  @override
  String get messageFavoriteUndo => 'تراجع';

  @override
  String get messageFavoritesTitle => 'المفضلة';

  @override
  String messageFavoritesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count رد',
      few: '$count ردود',
      two: 'ردّان',
      one: 'رد واحد',
    );
    return '$_temp0';
  }

  @override
  String get messageFavoritesEmptyTitle => 'لا توجد مفضلة بعد';

  @override
  String get messageFavoritesEmptyBody =>
      'افتح قائمة «المزيد» تحت أي رد واختر «إضافة للمفضلة». سيبقى هنا، وعلى بُعد ضغطة واحدة من محادثته.';

  @override
  String messageFavoritesVersion(int index, int count) {
    return 'النسخة $index/$count';
  }

  @override
  String messageFavoritesDeleteNotice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يشمل هذا $count من الردود في المفضلة، وستُزال منها أيضًا.',
      one: 'يشمل هذا ردًا واحدًا في المفضلة، وسيُزال منها أيضًا.',
    );
    return '$_temp0';
  }

  @override
  String get messageFavoritesKeyOpen => 'فتح في المحادثة';

  @override
  String get messageFavoritesCopy => 'نسخ';

  @override
  String get compressionSettingsTitle => 'ضغط السياق';

  @override
  String get compressionQuickAction => 'ضغط الآن';

  @override
  String get compressionCustomAction => 'ضغط مخصص';

  @override
  String get compressionEnableGlobal => 'تفعيل الضغط التلقائي للكل';

  @override
  String get compressionDisableChat => 'عدم السؤال في هذه المحادثة';

  @override
  String get compressionCompressAndSend => 'ضغط وإرسال';

  @override
  String get compressionConfirmMultiple => 'السؤال قبل استخدام عدة طلبات تلخيص';

  @override
  String compressionMultipleNotice(int count, String tokens) {
    return 'قد يحتاج الضغط نحو $count طلبات ويقرأ $tokens رمز.';
  }

  @override
  String get compressionAlwaysAllow => 'السماح دائمًا بعدة طلبات';

  @override
  String get compressionOverflowNotice => 'تجاوز هذا الطلب حد السياق للنموذج.';

  @override
  String get compressionLearnedWindow => 'حسب ما أبلغت به الخدمة';

  @override
  String get compressionProviderWindow =>
      'نافذة السياق الافتراضية للنماذج غير المعروفة';

  @override
  String get compressionProviderWindowHint => 'بالرموز، اختياري';

  @override
  String compressionTriggerPoint(String tokens) {
    return 'يبدأ الضغط عند نحو $tokens رمز إدخال.';
  }

  @override
  String compressionProgressAvailable(int count) {
    return 'حُفظ $count من الأجزاء. استأنف للمتابعة.';
  }

  @override
  String get compressionTruncated => 'توقف النموذج قبل إكمال الملخص.';

  @override
  String get compressionModelRefused => 'رفض النموذج تلخيص هذا المحتوى.';

  @override
  String get compressionThisChatAuto => 'ضغط هذه المحادثة تلقائيًا';

  @override
  String get compressionCustomize => 'تخصيص';

  @override
  String get compressionSources => 'الرسائل والمرفقات المصدر';

  @override
  String get compressionContinueInNewChat => 'المتابعة في محادثة جديدة';

  @override
  String get compressionViaServer => 'ضغط خادم OpenAI';

  @override
  String get compressionFollowChat => 'استخدام نموذج المحادثة';

  @override
  String get compressionAutoRules => 'قواعد الضغط التلقائي';

  @override
  String get compressionSummaryContent => 'محتوى الملخص';

  @override
  String compressionHttpSource(int status) {
    return 'خدمة النموذج (HTTP $status)';
  }

  @override
  String get compressionProviderSource => 'خدمة النموذج';

  @override
  String get compressionLocalSource => 'على هذا الجهاز';

  @override
  String get compressionNetworkSource => 'الاتصال';

  @override
  String get compressionUnknownSource => 'سبب غير معروف';

  @override
  String get compressionHttpAuthFailed =>
      'فشلت المصادقة. تحقق من بيانات اعتماد النموذج.';

  @override
  String get compressionHttpDenied => 'تم رفض الوصول.';

  @override
  String get compressionHttpUnavailable => 'الخدمة غير متاحة مؤقتًا.';

  @override
  String compressionPartsDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اكتمل $count جزء',
      few: 'اكتملت $count أجزاء',
      two: 'اكتمل جزءان',
      one: 'اكتمل جزء واحد',
    );
    return '$_temp0';
  }

  @override
  String get compressionMethod => 'طريقة الضغط';

  @override
  String get compressionTextSummary => 'ملخص نصي';

  @override
  String get compressionBackgroundAndTools => 'الخلفية والأدوات';
}
