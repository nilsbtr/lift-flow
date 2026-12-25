import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

/// Material’s own texts, with the app’s first day of the week and date format
/// in the date picker.
class AppLocalizations extends DefaultMaterialLocalizations {
  const AppLocalizations(this.firstDayOfWeek);

  /// 1 is Monday, 7 Sunday, as in the settings.
  final int firstDayOfWeek;

  @override
  int get firstDayOfWeekIndex => firstDayOfWeek % 7;

  @override
  String formatMediumDate(DateTime date) =>
      DateFormat('EEE d MMM').format(date);
}

class AppLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const AppLocalizationsDelegate(this.firstDayOfWeek);
  final int firstDayOfWeek;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(firstDayOfWeek));

  @override
  bool shouldReload(AppLocalizationsDelegate old) =>
      old.firstDayOfWeek != firstDayOfWeek;
}
