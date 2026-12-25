import 'package:material_ui/material_ui.dart';


/// App-specific semantic colors not covered by [ColorScheme].
@immutable
class LiftColors extends ThemeExtension<LiftColors> {
  const LiftColors({
    required this.done,
    required this.rest,
    required this.record,
    required this.raised,
    required this.muted,
  });

  final Color done;
  final Color rest;
  final Color record;
  final Color raised;
  final Color muted;

  static LiftColors of(BuildContext context) =>
      Theme.of(context).extension<LiftColors>()!;

  @override
  LiftColors copyWith({
    Color? done,
    Color? rest,
    Color? record,
    Color? raised,
    Color? muted,
  }) => LiftColors(
    done: done ?? this.done,
    rest: rest ?? this.rest,
    record: record ?? this.record,
    raised: raised ?? this.raised,
    muted: muted ?? this.muted,
  );

  @override
  LiftColors lerp(LiftColors? other, double t) {
    if (other == null) return this;
    return LiftColors(
      done: Color.lerp(done, other.done, t)!,
      rest: Color.lerp(rest, other.rest, t)!,
      record: Color.lerp(record, other.record, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
    );
  }
}

/// Nudges [c] toward black or white until it reaches [min] contrast against
/// every one of [backgrounds]. Colors that already do are returned as they are.
Color ensureContrast(Color c, List<Color> backgrounds, {double min = 4.5}) {
  double ratio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (la > lb ? la + 0.05 : lb + 0.05) /
        (la > lb ? lb + 0.05 : la + 0.05);
  }

  final toward = backgrounds.first.computeLuminance() > 0.5
      ? Colors.black
      : Colors.white;
  var out = c;
  for (var i = 0; i < 20 && backgrounds.any((b) => ratio(out, b) < min); i++) {
    out = Color.lerp(out, toward, 0.08)!;
  }
  return out;
}
