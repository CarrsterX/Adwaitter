import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';

/// Localized strings for Libadwaitter components (default: English).
///
/// Retrieve the active instance using `AdwLocalizations.of(context)`.
///
/// {@category Theming & Localization}
class AdwLocalizations {
  /// Active locale for this localization bundle.
  final Locale locale;

  /// Creates a localization bundle for [locale].
  const AdwLocalizations(this.locale);

  static const AdwLocalizations _defaultInstance =
      AdwLocalizations(Locale('en'));

  /// Returns the nearest [AdwLocalizations] from [context], falling back to
  /// English defaults when no [Localizations] ancestor is present.
  static AdwLocalizations of(BuildContext context) {
    return Localizations.of<AdwLocalizations>(context, AdwLocalizations) ??
        _defaultInstance;
  }

  bool get _isSpanish => locale.languageCode == 'es';

  /// Tooltip for the window close button.
  String get closeButtonTooltip => _isSpanish ? 'Cerrar' : 'Close';

  /// Tooltip for the window minimize button.
  String get minimizeButtonTooltip => _isSpanish ? 'Minimizar' : 'Minimize';

  /// Tooltip for the window maximize button.
  String get maximizeButtonTooltip => _isSpanish ? 'Maximizar' : 'Maximize';

  /// Tooltip for the window unmaximize/restore button.
  String get restoreButtonTooltip => _isSpanish ? 'Restaurar' : 'Restore';

  /// Standard "Cancel" dialog action label.
  String get cancelLabel => _isSpanish ? 'Cancelar' : 'Cancel';

  /// Standard "OK" dialog action label.
  String get okLabel => _isSpanish ? 'Aceptar' : 'OK';

  /// Standard "Close" dialog action label.
  String get closeLabel => _isSpanish ? 'Cerrar' : 'Close';

  /// Standard "Reset" action label.
  String get resetLabel => _isSpanish ? 'Restablecer' : 'Reset';

  /// Standard "Copy" action label.
  String get copyLabel => _isSpanish ? 'Copiar' : 'Copy';

  /// Standard "Paste" action label.
  String get pasteLabel => _isSpanish ? 'Pegar' : 'Paste';

  /// Standard "Select All" action label.
  String get selectAllLabel =>
      _isSpanish ? 'Seleccionar todo' : 'Select All';

  /// Standard "Clear" action label.
  String get clearLabel => _isSpanish ? 'Limpiar' : 'Clear';

  /// Standard "Open in File Manager" action label.
  String get openInFileManagerLabel =>
      _isSpanish ? 'Abrir en el gestor de archivos' : 'Open in File Manager';

  /// Standard "Share…" action label.
  String get shareLabel => _isSpanish ? 'Compartir…' : 'Share…';

  /// Default title for [AdwAboutDialog].
  String get aboutDialogTitle => _isSpanish ? 'Acerca de' : 'About';

  /// Label for the version section in [AdwAboutDialog].
  String get versionLabel => _isSpanish ? 'Versión' : 'Version';

  /// Label for the credits section in [AdwAboutDialog].
  String get creditsLabel => _isSpanish ? 'Créditos' : 'Credits';

  /// Label for the license section in [AdwAboutDialog].
  String get licenseLabel => _isSpanish ? 'Licencia' : 'License';

  /// Label for the website link in [AdwAboutDialog].
  String get websiteLabel => _isSpanish ? 'Sitio web' : 'Website';

  /// Default placeholder text for search inputs.
  String get searchPlaceholder => _isSpanish ? 'Buscar' : 'Search';

  /// Default placeholder text for tab search inputs.
  String get searchTabsPlaceholder =>
      _isSpanish ? 'Buscar pestañas' : 'Search tabs';

  /// Tooltip for clear-text buttons inside entries and search bars.
  String get clearTextTooltip => _isSpanish ? 'Limpiar texto' : 'Clear text';

  /// Default title shown when a search query yields no results.
  String get noResultsTitle =>
      _isSpanish ? 'No se encontraron resultados' : 'No Results Found';

  /// Default description shown when a search query yields no results.
  String get noResultsDescription =>
      _isSpanish ? 'Pruebe una búsqueda diferente' : 'Try a different search';
}

/// Localization delegate for [AdwLocalizations].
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
