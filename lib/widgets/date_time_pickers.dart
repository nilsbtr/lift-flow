import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';

/// Material's date picker with the icons of the app, for a day up to [last].
Future<DateTime?> pickDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime last,
  String? helpText,
}) => showDatePicker(
  context: context,
  initialDate: initial,
  firstDate: DateTime(2000),
  lastDate: last,
  helpText: helpText,
  switchToInputEntryModeIcon: const MaterialAppIcon(AppIcons.edit),
  switchToCalendarEntryModeIcon: const MaterialAppIcon(AppIcons.calendar),
);

/// Material's time picker with the icons of the app.
Future<TimeOfDay?> pickTime(
  BuildContext context, {
  required TimeOfDay initial,
  String? helpText,
}) => showTimePicker(
  context: context,
  initialTime: initial,
  helpText: helpText,
  switchToInputEntryModeIcon: const MaterialAppIcon(AppIcons.keyboard),
  switchToTimerEntryModeIcon: const MaterialAppIcon(AppIcons.history),
);
