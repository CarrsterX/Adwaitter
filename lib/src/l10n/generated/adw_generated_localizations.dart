import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'adw_generated_localizations_en.dart';
import 'adw_generated_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AdwGeneratedLocalizations
/// returned by `AdwGeneratedLocalizations.of(context)`.
///
/// Applications need to include `AdwGeneratedLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/adw_generated_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AdwGeneratedLocalizations.localizationsDelegates,
///   supportedLocales: AdwGeneratedLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AdwGeneratedLocalizations.supportedLocales
/// property.
abstract class AdwGeneratedLocalizations {
  AdwGeneratedLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AdwGeneratedLocalizations of(BuildContext context) {
    return Localizations.of<AdwGeneratedLocalizations>(
        context, AdwGeneratedLocalizations)!;
  }

  static const LocalizationsDelegate<AdwGeneratedLocalizations> delegate =
      _AdwGeneratedLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es')
  ];

  /// Tooltip for the window close button.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeButtonTooltip;

  /// Tooltip for the window minimize button.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimizeButtonTooltip;

  /// Tooltip for the window maximize button.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get maximizeButtonTooltip;

  /// Tooltip for the window unmaximize/restore button.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreButtonTooltip;

  /// Standard Cancel dialog action label.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelLabel;

  /// Standard OK dialog action label.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get okLabel;

  /// Standard Close dialog action label.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeLabel;

  /// Standard Reset action label.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get resetLabel;

  /// Standard Copy action label.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copyLabel;

  /// Standard Paste action label.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get pasteLabel;

  /// Standard Select All action label.
  ///
  /// In en, this message translates to:
  /// **'Select All'**
  String get selectAllLabel;

  /// Standard Clear action label.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearLabel;

  /// Standard Open in File Manager action label.
  ///
  /// In en, this message translates to:
  /// **'Open in File Manager'**
  String get openInFileManagerLabel;

  /// Standard Share action label.
  ///
  /// In en, this message translates to:
  /// **'Share…'**
  String get shareLabel;

  /// Default title for AdwAboutDialog.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutDialogTitle;

  /// Label for the version section in AdwAboutDialog.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get versionLabel;

  /// Label for the credits section in AdwAboutDialog.
  ///
  /// In en, this message translates to:
  /// **'Credits'**
  String get creditsLabel;

  /// Label for the license section in AdwAboutDialog.
  ///
  /// In en, this message translates to:
  /// **'License'**
  String get licenseLabel;

  /// Label for the website link in AdwAboutDialog.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get websiteLabel;

  /// Default placeholder text for search inputs.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchPlaceholder;

  /// Default placeholder text for tab search inputs.
  ///
  /// In en, this message translates to:
  /// **'Search tabs'**
  String get searchTabsPlaceholder;

  /// Tooltip for clear-text buttons inside entries and search bars.
  ///
  /// In en, this message translates to:
  /// **'Clear text'**
  String get clearTextTooltip;

  /// Default title shown when a search query yields no results.
  ///
  /// In en, this message translates to:
  /// **'No Results Found'**
  String get noResultsTitle;

  /// Default description shown when a search query yields no results.
  ///
  /// In en, this message translates to:
  /// **'Try a different search'**
  String get noResultsDescription;

  /// Default Apply button label in AdwEntryRow.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get applyLabel;

  /// Context menu action to open the emoji picker.
  ///
  /// In en, this message translates to:
  /// **'Insert Emoji'**
  String get insertEmojiLabel;

  /// Confirmation label shown after copying a code block.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copiedLabel;

  /// Heading for GitHub-flavored Markdown Note callout.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get alertNoteLabel;

  /// Heading for GitHub-flavored Markdown Tip callout.
  ///
  /// In en, this message translates to:
  /// **'Tip'**
  String get alertTipLabel;

  /// Heading for GitHub-flavored Markdown Important callout.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get alertImportantLabel;

  /// Heading for GitHub-flavored Markdown Warning callout.
  ///
  /// In en, this message translates to:
  /// **'Warning'**
  String get alertWarningLabel;

  /// Heading for GitHub-flavored Markdown Caution callout.
  ///
  /// In en, this message translates to:
  /// **'Caution'**
  String get alertCautionLabel;

  /// Default placeholder text with ellipsis for inline search bars.
  ///
  /// In en, this message translates to:
  /// **'Search…'**
  String get searchEllipsisPlaceholder;

  /// Label for the floating New Tab button in AdwTabOverview.
  ///
  /// In en, this message translates to:
  /// **'New Tab'**
  String get newTabLabel;

  /// Header title showing the number of open tabs in AdwTabOverview.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tab} other{{count} tabs}}'**
  String tabCountLabel(int count);

  /// Default section header in AdwSearchResultsView.
  ///
  /// In en, this message translates to:
  /// **'Search Results'**
  String get searchResultsTitle;

  /// Default empty state message when a search query yields no results.
  ///
  /// In en, this message translates to:
  /// **'No results found'**
  String get emptySearchResultsText;

  /// Default prompt shown in AdwSearchResultsView when the query is empty.
  ///
  /// In en, this message translates to:
  /// **'Type to search'**
  String get emptySearchQueryText;

  /// Default title for AdwPreferencesDialog.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferencesDialogTitle;

  /// Default search field placeholder in AdwPreferencesDialog.
  ///
  /// In en, this message translates to:
  /// **'Search preferences'**
  String get searchPreferencesPlaceholder;

  /// Default title for AdwShortcutsDialog.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get shortcutsDialogTitle;

  /// Default search field placeholder in AdwShortcutsDialog.
  ///
  /// In en, this message translates to:
  /// **'Search shortcuts'**
  String get searchShortcutsPlaceholder;

  /// Accessible semantic label for dismissing modal barriers and popovers.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismissLabel;

  /// Default header label for the primary name column in AdwItemView.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameColumnLabel;
}

class _AdwGeneratedLocalizationsDelegate
    extends LocalizationsDelegate<AdwGeneratedLocalizations> {
  const _AdwGeneratedLocalizationsDelegate();

  @override
  Future<AdwGeneratedLocalizations> load(Locale locale) {
    return SynchronousFuture<AdwGeneratedLocalizations>(
        lookupAdwGeneratedLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AdwGeneratedLocalizationsDelegate old) => false;
}

AdwGeneratedLocalizations lookupAdwGeneratedLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AdwGeneratedLocalizationsEn();
    case 'es':
      return AdwGeneratedLocalizationsEs();
  }

  throw FlutterError(
      'AdwGeneratedLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
