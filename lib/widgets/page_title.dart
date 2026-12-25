import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'text_metrics.dart';

/// App bar of a page below a tab. Its title sits close to the way back, which
/// a page beside its list does without.
class PageBar extends StatelessWidget implements PreferredSizeWidget {
  const PageBar(
    this.title, {
    super.key,
    this.back = true,
    this.actions = const [],
  });
  final String title;
  final bool back;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: back,
    titleSpacing: back ? 0 : null,
    // A filled button has no padding of its own to keep the title away.
    title: Padding(
      padding: const EdgeInsetsDirectional.only(end: Space.sm),
      child: PageTitle(title),
    ),
    actions: actions,
  );
}

/// App bar title of a page named by the user. It gets smaller, then takes two
/// lines, before anything is cut off.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  /// The smallest one-line title, still above the title of a card.
  static const double _smallest = 22;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final t = Theme.of(context).textTheme;
      final style = t.titleLarge!;
      if (textWidth(context, [text], t.headlineSmall) <= box.maxWidth) {
        return Text(text, maxLines: 1, style: t.headlineSmall);
      }
      final width = textWidth(context, [text], style);
      if (width <= box.maxWidth) return Text(text, maxLines: 1, style: style);
      final size = MediaQuery.textScalerOf(context).scale(style.fontSize!);
      if (size * box.maxWidth / width >= _smallest) {
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(text, maxLines: 1, style: style),
        );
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
