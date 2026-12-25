import 'package:material_ui/material_ui.dart';


/// The time of day of [t] as the phone shows it: "17:30" or "5:30 PM".
String fmtTime(BuildContext context, DateTime t) =>
    TimeOfDay.fromDateTime(t).format(context);
