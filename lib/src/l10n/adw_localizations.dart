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
    final code = AdwGeneratedLocalizations.delegate.isSupported(locale)
        ? locale.languageCode
        : 'en';
    return _bundleCache.putIfAbsent(
      code,
      () => lookupAdwGeneratedLocalizations(Locale(code)),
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
