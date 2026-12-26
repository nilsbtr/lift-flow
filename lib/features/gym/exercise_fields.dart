import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/equipment.dart';
import '../../domain/logged_sets.dart';
import '../../domain/muscles.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/bodyweight_dialog.dart';
import '../../widgets/common.dart';
import 'equipment_sheet.dart';
import 'exercise_draft.dart';
import 'exercise_form.dart';
import 'muscle_picker_sheet.dart';

/// Keeps a closing picker from handing the focus back to a text field and
/// bringing up the keyboard.
void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

/// The main muscle and the ones that help.
class MuscleFields extends StatelessWidget {
  const MuscleFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.name,
    required this.current,
    required this.missing,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;

  /// The name as typed, which tells what a legacy group stands for.
  final String name;

  /// The saved main muscle, offered even when it is a legacy group.
  final MuscleGroup? current;

  /// Whether saving failed because there is no main muscle.
  final bool missing;

  Future<void> _pickMain(BuildContext context) async {
    _unfocus();
    final g = await pickMainMuscle(
      context,
      selected: draft.group,
      current: [?current],
    );
    if (g != null) onChanged(draft.copyWith(group: g));
  }

  Future<void> _pickSecondary(BuildContext context) async {
    _unfocus();
    final picked = await pickOtherMuscles(
      context,
      main: draft.group,
      selected: draft.secondary,
    );
    if (picked != null) onChanged(draft.copyWith(secondary: picked));
  }

  @override
  Widget build(BuildContext context) {
    final group = draft.group;
    final refined = group == null ? null : refineMuscleGroup(name, group);
    return FormSection(
      'Muscles',
      children: [
        FlatCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              FormPickerTile(
                title: 'Main muscle',
                value: group?.label,
                placeholder: missing
                    ? 'Pick the main muscle'
                    : 'The one that does most of the work',
                error: missing,
                onTap: () => _pickMain(context),
              ),
              const Divider(height: 1),
              FormPickerTile(
                title: 'Also works',
                value: draft.secondary.isEmpty
                    ? null
                    : draft.secondarySorted.map((g) => g.label).join(', '),
                placeholder: 'Optional',
                onTap: () => _pickSecondary(context),
              ),
            ],
          ),
        ),
        if (group != null && group.isLegacy) ...[
          HintText(
            '${group.label} is split into single muscles now. '
            'Pick one to refile this exercise.',
            notice: true,
          ),
          if (refined != null && refined != group)
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                label: Text('Use ${refined.label}'),
                onPressed: () => onChanged(draft.copyWith(group: refined)),
              ),
            ),
        ],
      ],
    );
  }
}

/// The notice under a choice that changes how logged sets are read.
String _countsAnew(String what) => 'Past $what will be recalculated.';

/// What a set of the exercise records, and whether a weight comes on top.
class TypeFields extends ConsumerWidget {
  const TypeFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.saved,
    required this.logged,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;

  /// The exercise as it was opened.
  final ExerciseDraft saved;

  /// What its sets hold, which rules out some choices. Null while that isn't
  /// known.
  final LoggedSets? logged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = draft.type;
    bool fits(TrackingType t) =>
        logged?.allowsType(saved.type, t) ?? t == saved.type;
    return FormSection(
      'Type',
      children: [
        ChipWrap(
          children: [
            for (final v in TrackingType.values)
              ChoiceChip(
                label: Text(v.label),
                selected: type == v,
                onSelected: fits(v)
                    ? (_) => onChanged(draft.copyWith(type: v))
                    : null,
              ),
          ],
        ),
        HintText(switch (type) {
          TrackingType.weights => 'Weight and reps, e.g. bench press.',
          TrackingType.bodyweight =>
            'Your body weight counts as the load, e.g. pull-ups.',
          TrackingType.reps => 'Reps without a weight, e.g. bands or crunches.',
          TrackingType.duration => 'E.g. planks and hangs.',
          TrackingType.distance =>
            'With a time if you like, e.g. runs, rows and carries.',
        }),
        if (logged != null && !TrackingType.values.every(fits))
          const HintText('The other types don’t fit your logged sets.'),
        if ((logged?.any ?? false) && type != saved.type)
          HintText(_countsAnew('volume'), notice: true),
        Reveal(child: type.hasLoadMode ? _load(context, ref) : null),
      ],
    );
  }

  Widget _load(BuildContext context, WidgetRef ref) {
    final type = draft.type;
    final mode = draft.mode.forType(type);
    final modes = [
      for (final m in LoadMode.values)
        if (m.forType(type) == m) m,
    ];
    bool fits(LoadMode m) => logged?.allowsMode(saved.mode, m) ?? m == mode;
    final missingBodyweight =
        type == TrackingType.bodyweight &&
        ref.watch(settingsProvider.select((s) => s.bodyweightKg)) == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (missingBodyweight) ...[
          const HintText(
            'Volume and e1RM need your body weight.',
            notice: true,
          ),
          LinkButton(
            'Set body weight',
            icon: AppIcons.plus,
            onPressed: () {
              _unfocus();
              unawaited(logBodyweight(context, ref));
            },
          ),
        ],
        FormSection(
          'Weight',
          children: [
            ChipWrap(
              children: [
                for (final m in modes)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: mode == m,
                    onSelected: fits(m)
                        ? (_) => onChanged(draft.copyWith(mode: m))
                        : null,
                  ),
              ],
            ),
            if (switch ((type, mode)) {
                  (_, LoadMode.none) => null,
                  (_, LoadMode.assisted) =>
                    'Enter how much the machine or band takes off you.',
                  (TrackingType.duration, _) => 'E.g. a weighted plank.',
                  (TrackingType.distance, _) => 'E.g. a carry or a sled push.',
                  _ => 'E.g. a dip belt or a vest. Enter 0 for none.',
                }
                case final hint?)
              HintText(hint),
            if (logged != null)
              if ([
                    for (final m in modes)
                      if (!fits(m)) m.label,
                  ]
                  case [final first, ...final more])
                HintText(
                  '${more.isEmpty ? '$first doesn’t' : 'The others don’t'} fit '
                  'your logged sets.',
                ),
          ],
        ),
        if (type == TrackingType.distance) _distanceUnit(ref),
      ],
    );
  }

  Widget _distanceUnit(WidgetRef ref) {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    return FormSection(
      'Distance in',
      children: [
        ChipChoice(
          values: DistanceUnit.values,
          selected: draft.distanceIn(unit),
          label: (v) => v.title,
          onSelected: (v) => onChanged(
            draft.copyWith(
              distanceUnit: () => v == draft.usualDistance(unit) ? null : v,
            ),
          ),
        ),
      ],
    );
  }
}

/// The equipment, built in or added by the user, with its bar and plates.
class EquipmentFields extends ConsumerWidget {
  const EquipmentFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.saved,
    required this.logged,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;
  final ExerciseDraft saved;
  final LoggedSets? logged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref.watch(customEquipmentProvider);
    final own = custom[draft.customId];
    final equipment = draft.equipment;
    final weights = draft.type == TrackingType.weights;
    final ownNames = {for (final q in custom.values) q.name};
    final repsOnly = logged?.allowsType(saved.type, TrackingType.reps) ?? false;

    void use(Equipment q, {int? customId}) => onChanged(
      draft.withEquipment(
        q,
        customId: customId,
        hasWeights: logged?.hasWeights ?? true,
      ),
    );

    Future<void> add() async {
      _unfocus();
      final added = await showEquipmentSheet(context);
      if (added != null) use(Equipment.other, customId: added.id);
    }

    return FormSection(
      'Equipment',
      children: [
        ChipWrap(
          children: [
            for (final q in Equipment.values)
              if (equipment == q && own == null ||
                  // Own equipment may have the name of a kind added later.
                  q != Equipment.other && !ownNames.contains(q.label))
                ChoiceChip(
                  label: Text(q.label),
                  selected: equipment == q,
                  onSelected: (_) => use(q),
                ),
            for (final q in custom.values)
              ChoiceChip(
                label: Text(q.name),
                selected: draft.customId == q.id,
                onSelected: (_) => use(Equipment.other, customId: q.id),
              ),
            ActionChip(
              avatar: AppIcon(
                AppIcons.plus,
                size: IconSizes.xs,
                color: Theme.of(context).colorScheme.primary,
              ),
              label: const Text('Add your own'),
              onPressed: add,
            ),
          ],
        ),
        if (own != null)
          EquipmentButton(own)
        else if (equipment.isBar && weights)
          BarWeightButton(equipment),
        if (equipment == Equipment.machine && weights)
          FormSwitch(
            title: 'Loaded with plates',
            subtitle: 'E.g. a leg press. Shows which plates to load.',
            value: draft.takesPlates,
            onChanged: (v) => onChanged(draft.copyWith(takesPlates: v)),
          ),
        if (equipment == Equipment.band && weights && repsOnly) ...[
          const HintText('No weight to enter?'),
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              label: const Text('Use Reps only'),
              onPressed: () =>
                  onChanged(draft.copyWith(type: TrackingType.reps)),
            ),
          ),
        ],
        // Without a choice of what the weight counts, there is no better place.
        if (!draft.asksPair && !draft.asksEntry(own))
          ?_weightNotice(saved, draft, logged, custom),
      ],
    );
  }
}

/// Says that weights entered so far will count differently, if they will.
Widget? _weightNotice(
  ExerciseDraft saved,
  ExerciseDraft draft,
  LoggedSets? logged,
  CustomEquipmentById custom,
) {
  final old = saved.fitted(custom[saved.customId]);
  final now = draft.fitted(custom[draft.customId]);
  if (!(logged?.hasWeights ?? false) ||
      old.entry == now.entry && old.perDumbbell == now.perDumbbell) {
    return null;
  }
  final volume =
      logged!.added && now.type.hasReps && old.doubleLoad != now.doubleLoad;
  return HintText(
    [
      'Weights entered so far keep their numbers and now count this way.',
      if (volume) _countsAnew('volume'),
    ].join(' '),
    notice: true,
  );
}

/// What the entered weight, reps and time stand for.
class LoggingFields extends ConsumerWidget {
  const LoggingFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.saved,
    required this.logged,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;
  final ExerciseDraft saved;
  final LoggedSets? logged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref.watch(customEquipmentProvider);
    final own = custom[draft.customId];
    final type = draft.type;
    final plates = draft.asksEntry(own);
    final now = draft.fitted(own);
    final one = draft.equipment.label.toLowerCase();
    // Machines and some custom equipment have no bar to count.
    final bar = draft.equipment.isBar || (own?.barWeightKg ?? 0) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plates || draft.asksPair)
          FormSection(
            'Weight you enter',
            children: [
              if (plates) ...[
                ChipChoice(
                  values: PlateEntry.values,
                  selected: draft.entry,
                  label: (v) => v.label,
                  onSelected: (v) => onChanged(draft.copyWith(entry: v)),
                ),
                HintText(switch (draft.entry) {
                  PlateEntry.total =>
                    bar ? 'The bar and all plates.' : 'All plates together.',
                  PlateEntry.oneSide =>
                    'The plates on one side${bar ? ', without the bar' : ''}. '
                        'Volume counts the plates of both.',
                  PlateEntry.oneEnd =>
                    bar
                        ? 'The plates on the loaded end, without the bar, e.g. '
                              'a landmine press.'
                        : 'The plates on the only loaded end, e.g. a T-bar '
                              'row.',
                }),
              ] else ...[
                ChipChoice<bool>(
                  values: const [false, true],
                  selected: draft.perDumbbell,
                  label: (pair) => pair ? 'Each of two' : 'Total',
                  onSelected: (v) => onChanged(draft.copyWith(pair: v)),
                ),
                HintText(
                  !draft.perDumbbell
                      ? 'One $one, or two added up.'
                      : type.hasReps
                      ? 'Enter the weight of one. Volume counts both.'
                      : 'Enter the weight of one.',
                ),
              ],
              ?_weightNotice(saved, draft, logged, custom),
            ],
          ),
        if (type != TrackingType.distance) ...[
          const SizedBox(height: Space.sm),
          FormSwitch(
            title: type.hasReps ? 'Reps per side' : 'Time per side',
            subtitle: switch (type) {
              TrackingType.duration =>
                'For one side at a time, e.g. a side plank. '
                    'Total time counts both.',
              TrackingType.reps => 'For one arm or leg at a time.',
              _ => 'For one arm or leg at a time. Volume counts both sides.',
            },
            value: draft.perSide,
            onChanged: (v) => onChanged(draft.copyWith(perSide: v)),
          ),
          // Both together count four times the weight, which is easy to miss.
          if (now.perSide && now.doubleLoad && type.hasReps)
            HintText(switch (draft.equipment) {
              Equipment.dumbbell || Equipment.kettlebell =>
                'Volume counts both ${one}s for each side, as in a split '
                    'squat. For one-arm rows or alternating curls, choose '
                    'Total.',
              Equipment.cable =>
                'Volume counts both cables for each side. For one arm or leg '
                    'at a time, choose Total.',
              _ when bar =>
                'Volume counts all plates for each side, as in a lunge.',
              _ =>
                'Volume counts all plates for each side. If each arm has its '
                    'own plates, choose One end.',
            }),
          if ((logged?.any ?? false) &&
              saved.perSide != draft.perSide &&
              type != TrackingType.reps)
            HintText(
              _countsAnew(
                type == TrackingType.duration ? 'total time' : 'volume',
              ),
              notice: true,
            ),
        ],
      ],
    );
  }
}
