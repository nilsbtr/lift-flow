import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/set_rewrite.dart';
import '../../domain/units.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// Asks how the numbers so far were entered, before they are read another way:
/// already like that, so they stay, or as it was, so they are rewritten.
/// Null when dismissed.
Future<({SetRewrite? rewrite})?> askRewrite(
  BuildContext context, {
  required SetRewrite rewrite,
  required RewritePreview preview,
  required WeightUnit unit,
  required TrackingType type,
  required DistanceUnit distanceUnit,
}) => showAppSheet(
  context,
  form: true,
  (_) => _RewriteSheet(
    rewrite: rewrite,
    preview: preview,
    unit: unit,
    type: type,
    distanceUnit: distanceUnit,
  ),
);

class _RewriteSheet extends StatefulWidget {
  const _RewriteSheet({
    required this.rewrite,
    required this.preview,
    required this.unit,
    required this.type,
    required this.distanceUnit,
  });
  final SetRewrite rewrite;
  final RewritePreview preview;
  final WeightUnit unit;
  final TrackingType type;
  final DistanceUnit distanceUnit;

  @override
  State<_RewriteSheet> createState() => _RewriteSheetState();
}

class _RewriteSheetState extends State<_RewriteSheet> {
  /// Null until answered. There is only one answer when a set rules the other
  /// out.
  late bool? _convert = widget.preview.isPossible ? null : false;

  bool get _reps => widget.type.hasReps;

  /// What was entered under a rule, in words.
  String _rule(EntryRule r, EntryRule other) {
    final x = widget.rewrite;
    final weight = switch (r.entry) {
      _ when !x.changesLoad => null,
      PlateEntry.oneSide => 'Plates on one side',
      PlateEntry.oneEnd => 'Plates on one end',
      _ when r.pair => 'Weight of one',
      _ when other.pair => 'Weight of both together',
      _ when r.barKg > 0 => 'Bar and plates',
      _ => 'The whole weight',
    };
    final count = !x.changesCount
        ? null
        : '${_reps ? 'Reps' : 'Time'} '
              '${r.perSide ? 'per side' : 'of both sides together'}';
    return [
      ?weight,
      if (count != null) weight == null ? count : count.toLowerCase(),
    ].join(', ');
  }

  /// The set logged last, as it reads under a rule.
  String _set(EntryRule r, {required bool converted}) {
    final x = widget.rewrite;
    final last = widget.preview.last!;
    final type = widget.type;
    final unit = widget.unit;
    final kg = converted ? x.load(last.loadKg) : last.loadKg;
    int? count(int? n) => converted ? x.count(n) : n;
    final part = switch (r.entry) {
      PlateEntry.oneSide => ' per side',
      PlateEntry.oneEnd => ' on one end',
      PlateEntry.total => r.pair ? ' each' : '',
    };
    final side = r.perSide ? ' per side' : '';
    // On top of the body weight, nothing is nothing.
    final load = kg == null || kg == 0 && type != TrackingType.weights
        ? null
        : '${type.hasReps ? fmtLoad(type: type, loadKg: kg, unit: unit) : fmtWeight(kg, unit)} '
              '${unit.label}$part';
    final done = switch (type) {
      TrackingType.distance => switch (last.distanceM) {
        final m? =>
          '${fmtDistance(m, widget.distanceUnit)} ${widget.distanceUnit.label}',
        _ => null,
      },
      TrackingType.duration => switch (count(last.durationSeconds)) {
        final s? => '${fmtHms(s)}$side',
        _ => null,
      },
      _ => switch (count(last.reps)) {
        final n? => '${load == null ? fmtCount(n, 'rep') : n}$side',
        _ => null,
      },
    };
    return [?load, ?done].join(' $kTimes ');
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.rewrite;
    final p = widget.preview;
    final light = p.tooLight;
    final possible = p.isPossible;
    final bar = noBreak(
      '${fmtWeight(x.barKg, widget.unit)} ${widget.unit.label}',
    );
    final what = p.sets > 0
        ? fmtCount(p.sets, 'logged set')
        : fmtCount(p.targets, 'planned set');
    final many = (p.sets > 0 ? p.sets : p.targets) > 1;
    final converts = [
      x.usesBar
          ? 'Converts the numbers, with a $bar bar.'
          : 'Converts the numbers.',
      if (p.targets > 0 && p.sets > 0) 'Your templates follow.',
      if (p.rounded > 0)
        '${fmtCount(p.rounded, 'odd number')} '
            '${p.rounded == 1 ? 'is' : 'are'} rounded up.',
    ].join(' ');
    return AppSheet(
      title: 'What did you enter so far?',
      message:
          'This changes what $what ${many ? 'mean' : 'means'}.'
          '${p.sets > 0 ? ' Records and volume are recalculated.' : ''}',
      closable: true,
      inset: true,
      footer: SheetFooter(
        label: 'Save',
        onPressed: _convert == null
            ? null
            : () => Navigator.pop(context, (rewrite: _convert! ? x : null)),
      ),
      children: [
        const SizedBox(height: Space.xs),
        _Choice(
          title: _rule(x.from, x.to),
          effect: light > 0
              ? '${fmtCount(light, 'set')} ${light == 1 ? 'is' : 'are'} '
                    'lighter than the $bar bar, so this can’t be.'
              : !possible
              ? '${fmtCount(p.tooMuch, 'set')} would be more than can be '
                    'logged, so this can’t be.'
              : converts,
          from: p.last == null ? null : _set(x.from, converted: false),
          to: p.last == null || !possible ? null : _set(x.to, converted: true),
          selected: _convert ?? false,
          onTap: possible ? () => setState(() => _convert = true) : null,
        ),
        const SizedBox(height: Space.sm),
        _Choice(
          title: 'Already ${_rule(x.to, x.from).toLowerCase()}',
          effect: 'Keeps the numbers.',
          from: p.last == null ? null : _set(x.from, converted: false),
          to: p.last == null ? null : _set(x.to, converted: false),
          selected: _convert == false,
          onTap: () => setState(() => _convert = false),
        ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}

/// One answer, with the last set before and after.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.effect,
    required this.from,
    required this.to,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String effect;
  final String? from;
  final String? to;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lift = LiftColors.of(context);
    final text = CardText.of(context);
    Widget pill(String set, {required bool now}) => Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      decoration: BoxDecoration(
        color: selected ? scheme.surface : lift.raised,
        borderRadius: Radii.smAll,
      ),
      child: Text(set, style: now ? text.item : text.support),
    );
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: [
        '$title. $effect',
        if (to case final now?) 'Last set: $from becomes $now',
      ].join(' '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.mdAll,
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  spacing: Space.sm,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: text.title.copyWith(
                          color: onTap == null
                              ? lift.muted
                              : selected
                              ? scheme.primary
                              : null,
                        ),
                      ),
                    ),
                    if (selected)
                      AppIcon(
                        AppIcons.checkSolid,
                        size: IconSizes.sm,
                        color: scheme.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(effect, style: text.support),
                if (to case final now?) ...[
                  const SizedBox(height: Space.md),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      pill(from!, now: false),
                      AppIcon(
                        AppIcons.arrowRight,
                        size: IconSizes.xs,
                        color: lift.muted,
                      ),
                      pill(now, now: true),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
