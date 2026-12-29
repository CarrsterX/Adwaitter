// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'adw_generated_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AdwGeneratedLocalizationsEn extends AdwGeneratedLocalizations {
  AdwGeneratedLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get closeButtonTooltip => 'Close';

  @override
  String get minimizeButtonTooltip => 'Minimize';

  @override
  String get maximizeButtonTooltip => 'Maximize';

  @override
  String get restoreButtonTooltip => 'Restore';

  @override
  String get cancelLabel => 'Cancel';

  @override
  String get okLabel => 'OK';

  @override
  String get closeLabel => 'Close';

  @override
  String get resetLabel => 'Reset';

  @override
  String get copyLabel => 'Copy';

  @override
  String get pasteLabel => 'Paste';

  @override
  String get selectAllLabel => 'Select All';

  @override
  String get clearLabel => 'Clear';

  @override
  String get openInFileManagerLabel => 'Open in File Manager';

  @override
  String get shareLabel => 'Share…';

  @override
  String get aboutDialogTitle => 'About';

  @override
  String get versionLabel => 'Version';

  @override
  String get creditsLabel => 'Credits';

  @override
  String get licenseLabel => 'License';

  @override
  String get websiteLabel => 'Website';

  @override
  String get searchPlaceholder => 'Search';

  @override
  String get searchTabsPlaceholder => 'Search tabs';

  @override
  String get clearTextTooltip => 'Clear text';

  @override
  String get noResultsTitle => 'No Results Found';

  @override
  String get noResultsDescription => 'Try a different search';

  @override
  String get applyLabel => 'Apply';

  @override
  String get insertEmojiLabel => 'Insert Emoji';

  @override
  String get copiedLabel => 'Copied';

  @override
  String get alertNoteLabel => 'Note';

  @override
  String get alertTipLabel => 'Tip';

  @override
  String get alertImportantLabel => 'Important';

  @override
  String get alertWarningLabel => 'Warning';

  @override
  String get alertCautionLabel => 'Caution';

  @override
  String get searchEllipsisPlaceholder => 'Search…';

  @override
  String get newTabLabel => 'New Tab';

  @override
  String tabCountLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tabs',
      one: '1 tab',
    );
    return '$_temp0';
  }

  @override
  String get searchResultsTitle => 'Search Results';

  @override
  String get emptySearchResultsText => 'No results found';

  @override
  String get emptySearchQueryText => 'Type to search';

  @override
  String get preferencesDialogTitle => 'Preferences';

  @override
  String get searchPreferencesPlaceholder => 'Search preferences';

  @override
  String get shortcutsDialogTitle => 'Keyboard Shortcuts';

  @override
  String get searchShortcutsPlaceholder => 'Search shortcuts';

  @override
  String get dismissLabel => 'Dismiss';

  @override
  String get nameColumnLabel => 'Name';
}
