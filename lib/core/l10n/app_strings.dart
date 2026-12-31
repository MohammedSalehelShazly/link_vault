import 'package:flutter/widgets.dart';

const String kUncategorizedCategory = 'Uncategorized';

class AppStrings {
  const AppStrings({required this.isArabic});

  final bool isArabic;

  static AppStrings of(BuildContext context) {
    final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
    return AppStrings(isArabic: code == 'ar');
  }

  String displayCategory(String category) {
    if (category.trim().isEmpty ||
        category.toLowerCase() == kUncategorizedCategory.toLowerCase()) {
      return isArabic ? 'غير مصنف' : 'Uncategorized';
    }
    return category;
  }

  // Brand & common
  String get appTitle => 'Link vault';
  String savedLinksCount(int n) => isArabic ? '$n رابط محفوظ' : '$n saved links';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get save => isArabic ? 'حفظ' : 'Save';
  String get delete => isArabic ? 'حذف' : 'Delete';
  String get edit => isArabic ? 'تعديل' : 'Edit';
  String get rename => isArabic ? 'تغيير الاسم' : 'Rename';
  String get close => isArabic ? 'إغلاق' : 'Close';
  String get apply => isArabic ? 'تطبيق' : 'Apply';
  String get copy => isArabic ? 'نسخ' : 'Copy';
  String get change => isArabic ? 'تغيير' : 'Change';
  String get open => isArabic ? 'فتح' : 'Open';
  String get uncategorized => isArabic ? 'غير مصنف' : 'Uncategorized';

  // Theme & Language
  String get lightMode => isArabic ? 'الوضع النهاري' : 'Light mode';
  String get darkMode => isArabic ? 'الوضع الليلي' : 'Dark mode';
  String get switchLanguage => isArabic ? 'Switch to English' : 'التبديل للعربية';
  String get languageBadge => isArabic ? 'EN' : 'ع';

  // Sidebar
  String get allLinks => isArabic ? 'كل الروابط' : 'All Links';
  String get categories => isArabic ? 'التصنيفات' : 'CATEGORIES';
  String get tags => isArabic ? 'الوسوم' : 'TAGS';
  String get noCategoriesYet => isArabic ? 'لا توجد تصنيفات بعد' : 'No categories yet';
  String get noTagsYet => isArabic ? 'لا توجد وسوم بعد' : 'No tags yet';
  String get categoriesAndTags => isArabic ? 'التصنيفات والوسوم' : 'Categories & Tags';

  // Google Drive & Local File
  String get signInWithGoogle => isArabic ? 'تسجيل الدخول بـ Google' : 'Sign in with Google';
  String get signingIn => isArabic ? 'جاري تسجيل الدخول...' : 'Signing in...';
  String get syncWithDriveSubtitle =>
      isArabic ? 'مزامنة الروابط مع Google Drive' : 'Sync links with Google Drive';
  String get syncingOnline => isArabic ? 'جاري المزامنة...' : 'Syncing online...';
  String get syncNow => isArabic ? 'مزامنة' : 'Sync';
  String get signOut => isArabic ? 'خروج' : 'Sign out';
  String get ready => isArabic ? 'جاهز' : 'Ready';
  String get justNow => isArabic ? 'الآن' : 'Just now';
  String minutesAgo(int m) => isArabic ? 'منذ $m د' : '${m}m ago';
  String get localAutoSave => isArabic ? 'الحفظ المحلي التلقائي' : 'Local Auto-Save';
  String get localCacheWebNote =>
      isArabic ? 'البيانات محفوظة محلياً في المتصفح' : 'Cached offline in browser storage';
  String get copyPath => isArabic ? 'نسخ المسار' : 'Copy path';
  String get pathCopied => isArabic ? 'تم نسخ مسار الملف' : 'File path copied';
  String get openFolder => isArabic ? 'فتح المجلد' : 'Open folder';
  String get changeLocation => isArabic ? 'تغيير المكان' : 'Change';
  String get importBtn => isArabic ? 'استيراد' : 'Import';
  String get exportBtn => isArabic ? 'تصدير' : 'Export';

  // Toolbar & Sort
  String get searchHintPhone => isArabic ? 'ابحث في الروابط أو الوسوم...' : 'Search links or tags...';
  String get searchHintDesktop =>
      isArabic ? 'ابحث بالعنوان أو الوصف أو الرابط أو الوسوم...' : 'Search title, description, URL, or tags...';
  String get sortNewest => isArabic ? 'الأحدث' : 'Newest';
  String get sortOldest => isArabic ? 'الأقدم' : 'Oldest';
  String get sortTitleAsc => isArabic ? 'أبجدي أ-ي' : 'Title A-Z';
  String get sortCustom => isArabic ? 'مخصص' : 'Custom';
  String get switchToList => isArabic ? 'عرض كقائمة' : 'Switch to List view';
  String get switchToGrid => isArabic ? 'عرض كشبكة' : 'Switch to Grid view';
  String get addLink => isArabic ? 'إضافة رابط' : 'Add Link';
  String showingCount(int shown, int total) =>
      isArabic ? 'عرض $shown من $total' : 'Showing $shown of $total';
  String get clearAll => isArabic ? 'مسح الكل' : 'Clear all';
  String get clearFilters => isArabic ? 'مسح الفلاتر' : 'Clear Filters';

  // Empty state
  String get noMatchingLinks => isArabic ? 'لا توجد روابط مطابقة' : 'No matching links found';
  String get vaultEmpty => isArabic ? 'خزينة الروابط فارغة' : 'Your Link vault is empty';
  String get noMatchingHint => isArabic
      ? 'جرب تعديل كلمات البحث أو مسح الفلاتر النشطة.'
      : 'Try adjusting your search query or clearing active filters.';
  String get vaultEmptyHint => isArabic
      ? 'أضف أول رابط ليتم جلب معاينته وحفظ صورته تلقائياً على جهازك.'
      : 'Add your first link to automatically fetch its preview and cache its thumbnail locally.';
  String get addFirstLink => isArabic ? 'إضافة أول رابط' : 'Add First Link';

  // Reorder Mode
  String reorderModeTitle(int count, bool isPhone) => isPhone
      ? (isArabic ? 'ترتيب ($count)' : 'Reorder ($count)')
      : (isArabic ? 'وضع إعادة الترتيب ($count عنصر)' : 'Reorder Mode ($count items)');
  String get reorderModeHint => isArabic
      ? 'اسحب العناصر لترتيبها ثم اضغط حفظ الترتيب.'
      : 'Drag items by the handle to rearrange, then tap Save Order.';
  String get saveOrder => isArabic ? 'حفظ الترتيب' : 'Save Order';

  // Card & Detail Sheet
  String get openInBrowser => isArabic ? 'فتح في المتصفح' : 'Open in browser';
  String get copyLink => isArabic ? 'نسخ الرابط' : 'Copy link';
  String get urlCopied => isArabic ? 'تم نسخ الرابط' : 'URL copied to clipboard';
  String get cachedLocally => isArabic ? 'الصورة محفوظة محلياً' : 'Thumbnail cached locally';
  String get deleteLinkTitle => isArabic ? 'حذف الرابط؟' : 'Delete Link?';
  String deleteLinkBody(String title) => isArabic
      ? 'سيتم حذف "$title" وصورته المحفوظة نهائياً.'
      : 'This will permanently remove "$title" and its cached thumbnail.';
  String get linkDetails => isArabic ? 'تفاصيل الرابط' : 'Link Details';
  String get editLink => isArabic ? 'تعديل الرابط' : 'Edit Link';
  String get addNewLink => isArabic ? 'إضافة رابط جديد' : 'Add New Link';
  String get saveChanges => isArabic ? 'حفظ التعديلات' : 'Save Changes';
  String get saveLink => isArabic ? 'حفظ الرابط' : 'Save Link';
  String get description => isArabic ? 'الوصف' : 'Description';
  String get title => isArabic ? 'العنوان' : 'Title';
  String get url => isArabic ? 'الرابط' : 'URL';
  String get category => isArabic ? 'التصنيف' : 'Category';
  String get tagsLabel => isArabic ? 'الوسوم' : 'Tags';
  String get fetch => isArabic ? 'جلب' : 'Fetch';
  String get fetching => isArabic ? 'جاري الجلب...' : 'Fetching...';
  String get fetchPreview => isArabic ? 'جلب المعاينة' : 'Fetch Preview';
  String get fetchingPreview => isArabic ? 'جاري جلب المعاينة...' : 'Fetching preview...';
  String get thumbnailPreview => isArabic ? 'معاينة الصورة' : 'Thumbnail Preview';
  String get cachedAutoHint =>
      isArabic ? 'تُحفظ تلقائياً على جهازك عند الحفظ.' : 'Cached automatically on disk when saved.';
  String get uploadImage => isArabic ? 'رفع صورة' : 'Upload Image';
  String get imageUrl => isArabic ? 'رابط صورة' : 'Image URL';
  String get placeholder => isArabic ? 'بدون صورة' : 'Placeholder';
  String get uploadShort => isArabic ? 'رفع' : 'Upload';
  String get urlShort => isArabic ? 'رابط' : 'URL';
  String get clearShort => isArabic ? 'مسح' : 'Clear';
  String get customThumbnailUrl => isArabic ? 'رابط صورة مخصص' : 'Custom Thumbnail URL';
  String get chooseCustomThumbnail => isArabic ? 'اختر صورة مخصصة' : 'Choose Custom Thumbnail';
  String get pasteImageAddress => isArabic ? 'الصق رابط الصورة هنا...' : 'Paste image address...';
  String get copyUrl => isArabic ? 'نسخ الرابط' : 'Copy URL';
  String savedAt(String date) => isArabic ? 'تم الحفظ في $date' : 'Saved $date';
  String get saving => isArabic ? 'جاري الحفظ...' : 'Saving...';
  String get enterUrlFirst => isArabic ? 'أدخل الرابط أولاً.' : 'Enter a URL first.';
  String get previewFetchedNoImage => isArabic
      ? 'تم جلب المعاينة (لم يتم العثور على صورة — يمكنك اختيار أو لصق صورة مخصصة).'
      : 'Preview fetched (no image found — you can pick or paste a custom thumbnail).';
  String get previewFetchedShortNoImage =>
      isArabic ? 'تم جلب المعاينة (لم يتم العثور على صورة).' : 'Preview fetched (no image found).';
  String get previewFetchedSuccess => isArabic
      ? 'تم جلب المعاينة! يمكنك تعديل أي حقل قبل الحفظ.'
      : 'Preview fetched! You can edit any field before saving.';
  String get previewUpdatedSuccess => isArabic
      ? 'تم تحديث المعاينة! راجع البيانات واحفظ التعديلات.'
      : 'Preview updated! Review and save changes.';
  String get previewFetchFailed => isArabic
      ? 'تعذر جلب المعاينة تلقائياً (قد يمنع الموقع ذلك). يمكنك إدخال البيانات واختيار صورة يدوياً.'
      : 'Could not auto-fetch preview (site may block scraping). You can still edit fields and pick an image manually.';
  String get previewFetchFailedShort =>
      isArabic ? 'تعذر جلب المعاينة تلقائياً.' : 'Could not auto-fetch preview.';
  String get searchOrTypeCategory =>
      isArabic ? 'ابحث أو اكتب تصنيفاً...' : 'Search or type a category...';
  String get typeTagHintMobile => isArabic ? 'اكتب وسماً...' : 'Type a tag...';
  String get typeTagHintDesktop =>
      isArabic ? 'اكتب وسماً واضغط Enter أو فاصلة...' : 'Type a tag & press Enter or comma...';
  String get addTagHint => isArabic ? 'أضف وسماً...' : 'Add tag...';
  String get pageTitleHint => isArabic ? 'عنوان الصفحة' : 'Page title';
  String get descHint =>
      isArabic ? 'ملخص قصير أو ملاحظات عن الرابط' : 'Short summary or notes about this link';
  String get urlRequired => isArabic ? 'الرابط مطلوب' : 'URL is required';
  String get enterValidUrl => isArabic ? 'أدخل رابطاً صحيحاً' : 'Enter a valid URL';

  // Rename / Delete Category & Tag dialogs
  String get renameCategoryTitle => isArabic ? 'تعديل اسم التصنيف' : 'Rename Category';
  String get newCategoryName => isArabic ? 'اسم التصنيف الجديد' : 'New category name';
  String get deleteCategoryTitle => isArabic ? 'حذف التصنيف؟' : 'Delete Category?';
  String deleteCategoryBody(String name) => isArabic
      ? 'سيتم حذف التصنيف "$name" من كافة العناصر، وستبقى جميع الروابط كما هي وتنتقل إلى "غير مصنف".'
      : 'Category "$name" will be removed from all items. Your links will remain intact and move to "Uncategorized".';
  String get renameTagTitle => isArabic ? 'تعديل اسم الوسم' : 'Rename Tag';
  String get newTagName => isArabic ? 'اسم الوسم الجديد' : 'New tag name';
  String get deleteTagTitle => isArabic ? 'حذف الوسم؟' : 'Delete Tag?';
  String deleteTagBody(String name) => isArabic
      ? 'سيتم حذف الوسم "#$name" من كافة العناصر مع بقاء جميع الروابط كما هي.'
      : 'Tag "#$name" will be removed from all items while keeping all links intact.';
}

extension AppStringsX on BuildContext {
  AppStrings get l10n => AppStrings.of(this);
}
