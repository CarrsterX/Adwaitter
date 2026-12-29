import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';

import 'generated/adw_generated_localizations.dart';

/// Localized strings for Adwaitter components, generated from `.arb` files
/// under `lib/src/l10n/` via `flutter gen-l10n` (default fallback: English).
///
/// To add a new language, add `lib/src/l10n/adw_<lang>.arb` and run
/// `flutter gen-l10n` inside `packages/adwaitter/`.
///
/// Retrieve the active instance using `AdwLocalizations.of(context)`.
///
/// {@category Theming & Localization}
class AdwLocalizations {
  /// Active locale for this localization bundle.
  final Locale locale;

  /// Creates a localization bundle for [locale], falling back to English when
  /// [locale] has no matching `.arb` translation file.
  const AdwLocalizations(this.locale);

  static const AdwLocalizations _defaultInstance =
      AdwLocalizations(Locale('en'));

  static final Map<String, AdwGeneratedLocalizations> _bundleCache =
      <String, AdwGeneratedLocalizations>{};

  /// Locales backed by `.arb` translation files under `lib/src/l10n/`.
  static const List<Locale> supportedLocales =
      AdwGeneratedLocalizations.supportedLocales;

  /// Returns the nearest [AdwLocalizations] from [context], falling back to
  /// English defaults when no [Localizations] ancestor is present.
  static AdwLocalizations of(BuildContext context) {
    return Localizations.of<AdwLocalizations>(context, AdwLocalizations) ??
        _defaultInstance;
  }

  AdwGeneratedLocalizations get _bundle {
    final supported = AdwGeneratedLocalizations.delegate.isSupported(locale);
    final effectiveLocale = supported ? locale : const Locale('en');
    final key = effectiveLocale.toLanguageTag();
    return _bundleCache.putIfAbsent(
      key,
      () => lookupAdwGeneratedLocalizations(effectiveLocale),
    );
  }

  /// Tooltip for the window close button.
  String get closeButtonTooltip => _bundle.closeButtonTooltip;

  /// Tooltip for the window minimize button.
  String get minimizeButtonTooltip => _bundle.minimizeButtonTooltip;

  /// Tooltip for the window maximize button.
  String get maximizeButtonTooltip => _bundle.maximizeButtonTooltip;

  /// Tooltip for the window unmaximize/restore button.
  String get restoreButtonTooltip => _bundle.restoreButtonTooltip;

  /// Standard "Cancel" dialog action label.
  String get cancelLabel => _bundle.cancelLabel;

  /// Standard "OK" dialog action label.
  String get okLabel => _bundle.okLabel;

  /// Standard "Close" dialog action label.
  String get closeLabel => _bundle.closeLabel;

  /// Standard "Reset" action label.
  String get resetLabel => _bundle.resetLabel;

  /// Standard "Copy" action label.
  String get copyLabel => _bundle.copyLabel;

  /// Standard "Paste" action label.
  String get pasteLabel => _bundle.pasteLabel;

  /// Standard "Select All" action label.
  String get selectAllLabel => _bundle.selectAllLabel;

  /// Standard "Clear" action label.
  String get clearLabel => _bundle.clearLabel;

  /// Standard "Open in File Manager" action label.
  String get openInFileManagerLabel => _bundle.openInFileManagerLabel;

  /// Standard "Share…" action label.
  String get shareLabel => _bundle.shareLabel;

  /// Default title for [AdwAboutDialog].
  String get aboutDialogTitle => _bundle.aboutDialogTitle;

  /// Label for the version section in [AdwAboutDialog].
  String get versionLabel => _bundle.versionLabel;

  /// Label for the credits section in [AdwAboutDialog].
  String get creditsLabel => _bundle.creditsLabel;

  /// Label for the license section in [AdwAboutDialog].
  String get licenseLabel => _bundle.licenseLabel;

  /// Label for the website link in [AdwAboutDialog].
  String get websiteLabel => _bundle.websiteLabel;

  /// Default placeholder text for search inputs.
  String get searchPlaceholder => _bundle.searchPlaceholder;

  /// Default placeholder text for tab search inputs.
  String get searchTabsPlaceholder => _bundle.searchTabsPlaceholder;

  /// Tooltip for clear-text buttons inside entries and search bars.
  String get clearTextTooltip => _bundle.clearTextTooltip;

  /// Default title shown when a search query yields no results.
  String get noResultsTitle => _bundle.noResultsTitle;

  /// Default description shown when a search query yields no results.
  String get noResultsDescription => _bundle.noResultsDescription;

  /// Default "Apply" button label in [AdwEntryRow].
  String get applyLabel => _bundle.applyLabel;

  /// Context menu action label for inserting an emoji.
  String get insertEmojiLabel => _bundle.insertEmojiLabel;

  /// Confirmation label shown after copying a code block.
  String get copiedLabel => _bundle.copiedLabel;

  /// Heading for GitHub-flavored Markdown Note callouts.
  String get alertNoteLabel => _bundle.alertNoteLabel;

  /// Heading for GitHub-flavored Markdown Tip callouts.
  String get alertTipLabel => _bundle.alertTipLabel;

  /// Heading for GitHub-flavored Markdown Important callouts.
  String get alertImportantLabel => _bundle.alertImportantLabel;

  /// Heading for GitHub-flavored Markdown Warning callouts.
  String get alertWarningLabel => _bundle.alertWarningLabel;

  /// Heading for GitHub-flavored Markdown Caution callouts.
  String get alertCautionLabel => _bundle.alertCautionLabel;

  /// Default placeholder text with ellipsis for inline search bars.
  String get searchEllipsisPlaceholder => _bundle.searchEllipsisPlaceholder;

  /// Label for the floating New Tab button in [AdwTabOverview].
  String get newTabLabel => _bundle.newTabLabel;

  /// Header title showing the number of open tabs in [AdwTabOverview].
  String tabCountLabel(int count) => _bundle.tabCountLabel(count);

  /// Default section header in [AdwSearchResultsView].
  String get searchResultsTitle => _bundle.searchResultsTitle;

  /// Default empty state message when a search query yields no results.
  String get emptySearchResultsText => _bundle.emptySearchResultsText;

  /// Default prompt shown in [AdwSearchResultsView] when the query is empty.
  String get emptySearchQueryText => _bundle.emptySearchQueryText;

  /// Default title for [AdwPreferencesDialog].
  String get preferencesDialogTitle => _bundle.preferencesDialogTitle;

  /// Default search field placeholder in [AdwPreferencesDialog].
  String get searchPreferencesPlaceholder =>
      _bundle.searchPreferencesPlaceholder;

  /// Default title for [AdwShortcutsDialog].
  String get shortcutsDialogTitle => _bundle.shortcutsDialogTitle;

  /// Default search field placeholder in [AdwShortcutsDialog].
  String get searchShortcutsPlaceholder => _bundle.searchShortcutsPlaceholder;

  /// Accessible semantic label for dismissing modal barriers and popovers.
  String get dismissLabel => _bundle.dismissLabel;

  /// Default header label for the primary name column in [AdwItemView].
  String get nameColumnLabel => _bundle.nameColumnLabel;
}

/// Localization delegate for [AdwLocalizations].
///
/// Supports any [Locale] by delegating to `.arb`-backed translations when
/// available and falling back to English otherwise.
///
/// {@category Theming & Localization}
class AdwLocalizationsDelegate extends LocalizationsDelegate<AdwLocalizations> {
  /// Creates a localization delegate for [AdwLocalizations].
  const AdwLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AdwLocalizations> load(Locale locale) {
    return SynchronousFuture<AdwLocalizations>(AdwLocalizations(locale));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AdwLocalizations> old) =>
      false;
}
