import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/l10n/app_localizations.dart';

const testLocale = Locale('zh', 'CN');
const testSupportedLocales = AppLocalizations.supportedLocales;
const testLocalizationsDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];
