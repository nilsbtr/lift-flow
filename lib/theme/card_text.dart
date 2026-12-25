import 'package:material_ui/material_ui.dart';


/// Text styles for what stands on a card, by role. Cards take their styles from
/// here, so the same kind of text looks the same on every card.
@immutable
class CardText extends ThemeExtension<CardText> {
  const CardText({
    required this.title,
    required this.stat,
    required this.item,
    required this.value,
    required this.body,
    required this.support,
    required this.caption,
    required this.label,
    required this.tag,
  });

  CardText.from(TextTheme t, {required Color muted})
    : this(
        title: t.titleLarge!.copyWith(fontSize: 17, height: 22 / 17),
        stat: t.headlineSmall!,
        item: t.titleSmall!.copyWith(fontWeight: FontWeight.w600),
        value: t.titleSmall!,
        body: t.bodyMedium!,
        support: t.bodyMedium!.copyWith(color: muted),
        caption: t.bodySmall!.copyWith(color: muted),
        label: t.labelSmall!.copyWith(color: muted),
        tag: t.labelSmall!.copyWith(letterSpacing: 0),
      );

  /// Name of the card. One per card.
  final TextStyle title;

  /// The number a card is about.
  final TextStyle stat;

  /// Name of a row inside a card, or a logged set.
  final TextStyle item;

  /// Number at the end of a row.
  final TextStyle value;

  /// Running text.
  final TextStyle body;

  /// Line below the title: summaries, targets and notes.
  final TextStyle support;

  /// Smallest text: what belongs to a row or stat, and footnotes.
  final TextStyle caption;

  /// Uppercase column heads and weekdays.
  final TextStyle label;

  /// Badges, in sentence case. Has no color of its own.
  final TextStyle tag;

  static CardText of(BuildContext context) =>
      Theme.of(context).extension<CardText>()!;

  @override
  CardText copyWith() => this;

  @override
  CardText lerp(CardText? other, double t) {
    if (other == null) return this;
    TextStyle mix(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return CardText(
      title: mix(title, other.title),
      stat: mix(stat, other.stat),
      item: mix(item, other.item),
      value: mix(value, other.value),
      body: mix(body, other.body),
      support: mix(support, other.support),
      caption: mix(caption, other.caption),
      label: mix(label, other.label),
      tag: mix(tag, other.tag),
    );
  }
}
