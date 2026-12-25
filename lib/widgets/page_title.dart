import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// App bar title of a page named by the user. It gets smaller, then takes two
/// lines, before anything is cut off.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final t = Theme.of(context).textTheme;
      final scaler = MediaQuery.textScalerOf(context);
      for (final style in [t.headlineSmall!, t.titleLarge!]) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final fits = painter.width <= box.maxWidth;
        painter.dispose();
        if (fits) return Text(text, maxLines: 1, style: style);
      }
      // Two lines are as tall as the bar allows.
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: CardText.of(context).title,
        ),
      );
    },
  );
}
