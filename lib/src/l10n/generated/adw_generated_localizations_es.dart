// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'adw_generated_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AdwGeneratedLocalizationsEs extends AdwGeneratedLocalizations {
  AdwGeneratedLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get closeButtonTooltip => 'Cerrar';

  @override
  String get minimizeButtonTooltip => 'Minimizar';

  @override
  String get maximizeButtonTooltip => 'Maximizar';

  @override
  String get restoreButtonTooltip => 'Restaurar';

  @override
  String get cancelLabel => 'Cancelar';

  @override
  String get okLabel => 'Aceptar';

  @override
  String get closeLabel => 'Cerrar';

  @override
  String get resetLabel => 'Restablecer';

  @override
  String get copyLabel => 'Copiar';

  @override
  String get pasteLabel => 'Pegar';

  @override
  String get selectAllLabel => 'Seleccionar todo';

  @override
  String get clearLabel => 'Limpiar';

  @override
  String get openInFileManagerLabel => 'Abrir en el gestor de archivos';

  @override
  String get shareLabel => 'Compartir…';

  @override
  String get aboutDialogTitle => 'Acerca de';

  @override
  String get versionLabel => 'Versión';

  @override
  String get creditsLabel => 'Créditos';

  @override
  String get licenseLabel => 'Licencia';

  @override
  String get websiteLabel => 'Sitio web';

  @override
  String get searchPlaceholder => 'Buscar';

  @override
  String get searchTabsPlaceholder => 'Buscar pestañas';

  @override
  String get clearTextTooltip => 'Limpiar texto';

  @override
  String get noResultsTitle => 'No se encontraron resultados';

  @override
  String get noResultsDescription => 'Pruebe una búsqueda diferente';

  @override
  String get applyLabel => 'Aplicar';

  @override
  String get insertEmojiLabel => 'Insertar emoji';

  @override
  String get copiedLabel => 'Copiado';

  @override
  String get alertNoteLabel => 'Nota';

  @override
  String get alertTipLabel => 'Consejo';

  @override
  String get alertImportantLabel => 'Importante';

  @override
  String get alertWarningLabel => 'Advertencia';

  @override
  String get alertCautionLabel => 'Precaución';

  @override
  String get searchEllipsisPlaceholder => 'Buscar…';

  @override
  String get newTabLabel => 'Nueva pestaña';

  @override
  String tabCountLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pestañas',
      one: '1 pestaña',
    );
    return '$_temp0';
  }

  @override
  String get searchResultsTitle => 'Resultados de búsqueda';

  @override
  String get emptySearchResultsText => 'No se encontraron resultados';

  @override
  String get emptySearchQueryText => 'Escriba para buscar';

  @override
  String get preferencesDialogTitle => 'Preferencias';

  @override
  String get searchPreferencesPlaceholder => 'Buscar preferencias';

  @override
  String get shortcutsDialogTitle => 'Atajos de teclado';

  @override
  String get searchShortcutsPlaceholder => 'Buscar atajos';

  @override
  String get dismissLabel => 'Descartar';

  @override
  String get nameColumnLabel => 'Nombre';
}
