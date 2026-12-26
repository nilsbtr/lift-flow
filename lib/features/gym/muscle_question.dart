import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/enums.dart';
import '../../theme/tokens.dart';
import '../../widgets/body_map.dart';
import '../../widgets/common.dart';
import '../../widgets/control_tile.dart';
import '../../widgets/text_metrics.dart';
import 'exercise_draft.dart';
import 'exercise_setup.dart';

/// The heading of a question.
class QuestionTitle extends StatelessWidget {
  const QuestionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.sm, bottom: Space.md),
    child: Semantics(
      container: true,
      header: true,
      // Read out when an answer brings up the next question.
      liveRegion: true,
      child: Text(
        text,
        style: textScaleOf(context) > 1.5
            ? Theme.of(context).textTheme.titleLarge
            : Theme.of(context).textTheme.headlineSmall,
      ),
    ),
  );
}

/// Content that scrolls above a [footer] that doesn't, unless the window is
/// too low for both.
class QuestionLayout extends StatelessWidget {
  const QuestionLayout({super.key, required this.children, this.footer});
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final tight = box.maxHeight < AppSheet.tightHeight;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ScrollEdge(
              bottom: footer != null && !tight,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      key: const ValueKey('content'),
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        Space.sm,
                        Space.lg,
                        Space.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                    if (tight) ?footer,
                  ],
                ),
              ),
            ),
          ),
          if (!tight) ?footer,
        ],
      );
    },
  );
}

/// Asks for the main muscle and the ones that help, on a body or by name.
/// Cardio only has ones that help.
class MuscleQuestion extends StatefulWidget {
  const MuscleQuestion({
    super.key,
    required this.draft,
    required this.onChanged,
    this.suggestion,
    required this.action,
    required this.onAction,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;

  /// The single muscle a legacy main one stands for.
  final MuscleGroup? suggestion;
  final String action;
  final VoidCallback? onAction;

  @override
  State<MuscleQuestion> createState() => _MuscleQuestionState();
}

class _MuscleQuestionState extends State<MuscleQuestion> {
  /// Whether a tap picks the main muscle or one that helps.
  late bool _main = !_cardio;

  bool get _cardio => widget.draft.isPureCardio;

  void _tap(MuscleGroup g) {
    final d = widget.draft;
    // The main muscle can't help itself.
    if (g == d.group) return;
    unawaited(HapticFeedback.selectionClick());
    if (_main) {
      widget.onChanged(d.copyWith(group: g));
    } else {
      final help = {...d.secondary};
      if (!help.remove(g)) help.add(g);
      widget.onChanged(d.copyWith(secondary: help));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final main = d.group;
    final groups = [
      for (final g in MuscleGroup.selectableWith([?main, ...d.secondary]))
        if (!_cardio || g != main) g,
    ];
    final page = Theme.of(context).scaffoldBackgroundColor;
    return QuestionLayout(
      footer: SheetFooter(label: widget.action, onPressed: widget.onAction),
      children: [
        const QuestionTitle('Which muscles work?'),
        if (!_cardio)
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(
                value: true,
                label: SegmentLabel('Main muscle'),
              ),
              ButtonSegment(
                value: false,
                label: const SegmentLabel('Also works'),
                enabled: main != null,
              ),
            ],
            selected: {_main},
            onSelectionChanged: (s) => setState(() => _main = s.first),
          ),
        HintText(
          !_main
              ? 'Optional. A set counts half for each.'
              : switch (main) {
                  MuscleGroup.fullBody => 'E.g. cleans, burpees, thrusters.',
                  MuscleGroup.other => 'E.g. mobility, neck.',
                  _ => 'The one that works hardest.',
                },
        ),
        if (main != null && main.isLegacy) ...[
          HintText(
            '${main.label} is split into single muscles now.',
            notice: true,
          ),
          if (widget.suggestion case final s? when s != main)
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                label: Text('Use ${s.label}'),
                onPressed: () => widget.onChanged(d.copyWith(group: s)),
              ),
            ),
        ],
        const SizedBox(height: Space.lg),
        Center(
          child: BodyMap(
            main: main,
            help: d.secondary,
            // In a low window the names need room as well.
            height: (MediaQuery.sizeOf(context).height * 0.27).clamp(160, 256),
            ground: page,
            onTap: _tap,
          ),
        ),
        const SizedBox(height: Space.lg),
        ChipWrap(
          children: [
            for (final g in groups)
              _MuscleChip(
                g,
                main: g == main,
                helps: d.secondary.contains(g),
                onTap: () => _tap(g),
              ),
          ],
        ),
      ],
    );
  }
}

/// The name of a muscle: filled for the main one, tinted for one that helps.
class _MuscleChip extends StatelessWidget {
  const _MuscleChip(
    this.group, {
    required this.main,
    required this.helps,
    required this.onTap,
  });
  final MuscleGroup group;
  final bool main;
  final bool helps;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      value: main
          ? 'main muscle'
          : helps
          ? 'also works'
          : null,
      child: ChoiceChip(
        label: Text(
          group.label,
          style: main ? TextStyle(color: scheme.onPrimary) : null,
        ),
        selected: main || helps,
        selectedColor: main ? scheme.primary : null,
        onSelected: (_) => onTap(),
      ),
    );
  }
}
