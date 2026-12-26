import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/body_map.dart';
import '../../widgets/common.dart';
import '../../widgets/drawing.dart';
import '../../widgets/text_metrics.dart';
import 'exercise_draft.dart';
import 'exercise_setup.dart';

/// The parts an exercise is made of.
enum SetupPart {
  load('Equipment'),
  count('Count'),
  muscles('Muscle');

  const SetupPart(this.label);
  final String label;
}

String _spoken((String, String?) text) => [text.$1, ?text.$2].join(', ');

/// The parts of a new exercise on top of its questions: what is known already
/// and which one the question is about.
class SetupStrip extends StatelessWidget {
  const SetupStrip({
    super.key,
    required this.draft,
    required this.own,
    required this.known,
    this.current,
    this.onTap,
  });
  final ExerciseDraft draft;
  final CustomEquipment? own;
  final Set<SetupPart> known;
  final SetupPart? current;

  /// What a tap on a part does. Null where it leads nowhere.
  final VoidCallback? Function(SetupPart)? onTap;

  static const _height = 40.0;

  @override
  Widget build(BuildContext context) => FlatCard(
    padding: EdgeInsets.zero,
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in SetupPart.values) ...[
            if (p.index > 0) const VerticalDivider(),
            Expanded(child: _part(context, p)),
          ],
        ],
      ),
    ),
  );

  Widget _part(BuildContext context, SetupPart part) {
    final scheme = Theme.of(context).colorScheme;
    final here = part == current;
    final ground = here ? scheme.primaryContainer : scheme.surface;
    final answered = known.contains(part);
    // Until it is known how it goes, it is only about the equipment.
    final settled = known.contains(SetupPart.count);
    final label = !answered
        ? part.label
        : switch (part) {
            SetupPart.load =>
              own?.name ?? (settled ? draft.loadText(own).$1 : draft.kit.label),
            SetupPart.count => draft.countText(WeightUnit.kg).$1,
            SetupPart.muscles => draft.shownMuscle!.label,
          };
    final Widget picture = switch (part) {
      SetupPart.load => Drawing(
        !answered
            ? AppDrawing.barbell
            : settled
            ? draft.loadDrawing(own)
            : draft.kitDrawing(own),
        height: _height,
        ground: ground,
        muted: !answered && !here,
      ),
      SetupPart.count => Drawing(
        draft.countDrawing,
        height: _height,
        ground: ground,
        muted: !answered,
      ),
      SetupPart.muscles => BodyMap.closeUp(
        main: answered ? draft.shownMuscle : null,
        height: _height,
        ground: ground,
      ),
    };
    final tap = onTap?.call(part);
    return Semantics(
      container: true,
      button: tap != null,
      selected: here,
      label: answered ? '${part.label}: $label' : '${part.label}, not set',
      onTap: tap,
      excludeSemantics: true,
      child: Material(
        color: ground,
        animationDuration: Motion.of(context, Motion.medium),
        child: InkWell(
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.xs,
              Space.md,
              Space.xs,
              Space.sm,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: Space.xs,
              children: [
                AnimatedSwitcher(
                  duration: Motion.of(context, Motion.medium),
                  child: KeyedSubtree(
                    key: ValueKey((label, answered)),
                    child: picture,
                  ),
                ),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CardText.of(context).caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: here
                        ? scheme.primary
                        : answered
                        ? scheme.onSurface
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a set of the exercise is made of, in two halves that can be changed.
class LoggedCard extends ConsumerWidget {
  const LoggedCard({
    super.key,
    required this.draft,
    required this.own,
    required this.onLoad,
    required this.onCount,
  });
  final ExerciseDraft draft;
  final CustomEquipment? own;
  final VoidCallback onLoad;
  final VoidCallback onCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final load = draft.loadText(own);
    final count = draft.countText(unit);
    final note = draft.volumeNote(own);
    final halves = [
      _Half(
        part: SetupPart.load,
        drawing: draft.loadDrawing(own),
        text: load,
        onTap: onLoad,
      ),
      _Half(
        part: SetupPart.count,
        drawing: draft.countDrawing,
        text: count,
        onTap: onCount,
      ),
    ];
    return FlatCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, box) {
          // Side by side unless large text would break its words.
          final stacked = box.maxWidth < 300 * textScaleOf(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked) ...[
                halves[0],
                const Divider(),
                halves[1],
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: halves[0]),
                      const VerticalDivider(),
                      Expanded(child: halves[1]),
                    ],
                  ),
                ),
              Reveal(
                child: note == null
                    ? null
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.lg,
                              vertical: Space.md,
                            ),
                            child: Text(
                              note,
                              textAlign: TextAlign.center,
                              style: CardText.of(context).caption,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Half extends StatelessWidget {
  const _Half({
    required this.part,
    required this.drawing,
    required this.text,
    required this.onTap,
  });
  final SetupPart part;
  final AppDrawing drawing;
  final (String, String?) text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = CardText.of(context);
    return Semantics(
      container: true,
      button: true,
      label: '${part.label}: ${_spoken(text)}',
      onTapHint: 'change',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            const Positioned(
              top: Space.md,
              right: Space.md,
              child: RowChevron(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                Space.xl,
                Space.md,
                Space.lg,
              ),
              child: Column(
                children: [
                  Drawing(drawing, height: 68),
                  const SizedBox(height: Space.lg),
                  Text(
                    text.$1,
                    textAlign: TextAlign.center,
                    style: style.title.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  if (text.$2 case final sub?) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      textAlign: TextAlign.center,
                      style: style.support,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The muscles of the exercise, on a body and by name.
class MusclesCard extends StatelessWidget {
  const MusclesCard({super.key, required this.draft, required this.onTap});
  final ExerciseDraft draft;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = CardText.of(context);
    final main = draft.group;
    final others = [
      for (final g in draft.secondarySorted) g.label.toLowerCase(),
    ].join(', ');
    // Without a main muscle the others stand alone.
    final alone = draft.isPureCardio;
    return Semantics(
      container: true,
      button: true,
      label: [
        if (!alone) 'Main muscle: ${main?.label ?? 'none'}',
        if (others.isNotEmpty) '${alone ? 'Muscles' : 'Also works'}: $others',
      ].join('. '),
      onTapHint: 'change',
      onTap: onTap,
      excludeSemantics: true,
      child: FlatCard(
        onTap: onTap,
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          spacing: Space.lg,
          children: [
            BodyMap(main: main, help: draft.secondary, height: 104),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.xs,
                children: [
                  Text(
                    alone
                        ? toBeginningOfSentenceCase(others)
                        : main?.label ?? 'Pick a muscle',
                    style: text.title.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  if (others.isNotEmpty && !alone)
                    Text('Also $others', style: text.support),
                ],
              ),
            ),
            const RowChevron(),
          ],
        ),
      ),
    );
  }
}
