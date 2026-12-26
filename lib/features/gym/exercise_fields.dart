import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/muscles.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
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

/// What a set of the exercise records, and whether load comes on top.
class TypeFields extends ConsumerWidget {
  const TypeFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.logged,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;

  /// Whether it has logged sets, which keep the type as it is. Null while that
  /// isn't known.
  final bool? logged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FormSection(
    'Type',
    children: [
      ChipWrap(
        children: [
          for (final v in TrackingType.values)
            ChoiceChip(
              label: Text(v.label),
              // Tight enough for one line on a phone.
              labelPadding: const EdgeInsets.symmetric(horizontal: Space.xs),
              selected: draft.type == v,
              onSelected: (logged ?? true) && v != draft.type
                  ? null
                  : (_) => onChanged(draft.copyWith(type: v)),
            ),
        ],
      ),
      if (logged ?? false)
        const HintText('Type is locked because this exercise has logged sets.'),
      Reveal(
        child: draft.type == TrackingType.weights ? null : _load(context, ref),
      ),
    ],
  );

  Widget _load(BuildContext context, WidgetRef ref) {
    final type = draft.type;
    final mode = draft.mode.forType(type);
    final distanceUnit = type != TrackingType.distance
        ? null
        : DistanceUnit.of(
            ref.watch(settingsProvider.select((s) => s.weightUnit)),
            mode,
          ).label;
    final missingBodyweight =
        type == TrackingType.bodyweight &&
        ref.watch(settingsProvider.select((s) => s.bodyweightKg)) == null;
    return FormSection(
      'Load',
      children: [
        ChipWrap(
          children: [
            for (final m in LoadMode.values)
              if (m.forType(type) == m)
                ChoiceChip(
                  label: Text(
                    m == LoadMode.none && !type.hasReps ? 'No weight' : m.label,
                  ),
                  selected: mode == m,
                  onSelected: (_) => onChanged(draft.copyWith(mode: m)),
                ),
          ],
        ),
        HintText(switch ((type, mode)) {
          (TrackingType.duration, LoadMode.none) =>
            'Track time only, e.g. a plank or a hang.',
          (TrackingType.duration, _) =>
            'Log the weight too, e.g. a weighted plank or hold.',
          (TrackingType.distance, LoadMode.none) =>
            'Track distance in $distanceUnit, with a time if you like, e.g. '
                'a run or a row.',
          (TrackingType.distance, _) =>
            'Log the weight too, e.g. a carry or a sled push. Distance is in '
                '$distanceUnit.',
          (_, LoadMode.none) => 'Track reps only.',
          (_, LoadMode.added) => 'Log extra weight, e.g. a dip belt or vest.',
          (_, LoadMode.assisted) =>
            'Log assistance, e.g. a band or assisted machine.',
        }),
        if (missingBodyweight)
          const HintText(
            'Tip: set your body weight in Settings to get volume and e1RM for '
            'bodyweight exercises.',
            notice: true,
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
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref.watch(customEquipmentProvider);
    final own = custom[draft.customId];
    final equipment = draft.equipment;
    final weights = draft.type == TrackingType.weights;

    Future<void> add() async {
      _unfocus();
      final added = await showEquipmentSheet(context);
      if (added == null) return;
      onChanged(draft.withEquipment(Equipment.other, customId: added.id));
    }

    return FormSection(
      'Equipment',
      children: [
        ChipWrap(
          children: [
            for (final q in Equipment.values)
              if (q != Equipment.other || (equipment == q && own == null))
                ChoiceChip(
                  label: Text(q.label),
                  selected: equipment == q,
                  onSelected: (_) => onChanged(draft.withEquipment(q)),
                ),
            for (final q in custom.values)
              ChoiceChip(
                label: Text(q.name),
                selected: draft.customId == q.id,
                onSelected: (_) => onChanged(
                  draft.withEquipment(Equipment.other, customId: q.id),
                ),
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
          LinkButton(
            'Edit ${own.name}',
            icon: AppIcons.edit,
            onPressed: () => showEquipmentSheet(context, existing: own),
          )
        else if (equipment.isBar && weights)
          BarWeightButton(equipment),
        if (equipment == Equipment.machine && weights)
          FormSwitch(
            title: 'Loaded with plates',
            subtitle: 'E.g. a leg press. Shows which plates to load.',
            value: draft.takesPlates,
            onChanged: (v) => onChanged(draft.copyWith(takesPlates: v)),
          ),
      ],
    );
  }
}

/// What the entered weight, reps and time stand for.
class LoggingFields extends ConsumerWidget {
  const LoggingFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.logged,
  });
  final ExerciseDraft draft;
  final ValueChanged<ExerciseDraft> onChanged;

  /// The saved choices of an exercise with logged sets, which a change here
  /// reads differently.
  final ExerciseDraft? logged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(customEquipmentProvider)[draft.customId];
    final machine = draft.equipment == Equipment.machine;
    final loadsPlates = draft.loadsPlates(own);
    final entry = loadsPlates ? draft.entry : PlateEntry.total;
    final old = logged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loadsPlates)
          FormSection(
            'Weight you enter',
            children: [
              RadioGroup<PlateEntry>(
                groupValue: draft.entry,
                onChanged: (v) => onChanged(draft.copyWith(entry: v)),
                child: Column(
                  children: [
                    FormOption(
                      value: PlateEntry.total,
                      title: 'Total',
                      subtitle: machine
                          ? 'The plates of both sides.'
                          : 'The bar and the plates of both sides.',
                    ),
                    FormOption(
                      value: PlateEntry.oneSide,
                      title: 'One side',
                      subtitle: machine
                          ? 'The plates on one side. Volume counts both.'
                          : 'The plates on one side, without the bar. '
                                'Volume counts both sides.',
                    ),
                    FormOption(
                      value: PlateEntry.oneEnd,
                      title: 'Loaded at one end',
                      subtitle: machine
                          ? 'E.g. a T-bar row. The plates on that end.'
                          : 'E.g. a landmine press. The plates on that end, '
                                'without the bar.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (draft.equipment == Equipment.dumbbell && draft.type.hasReps)
          FormSection(
            'How you log it',
            children: [
              // (per dumbbell, per side)
              RadioGroup<(bool, bool)>(
                groupValue: (draft.perDumbbell, draft.perSide),
                onChanged: (v) => onChanged(
                  draft.copyWith(perDumbbell: v!.$1, perSide: v.$2),
                ),
                child: const Column(
                  children: [
                    FormOption(
                      value: (false, false),
                      title: 'One dumbbell',
                      subtitle: 'E.g. goblet squat. Or enter the total of two.',
                    ),
                    FormOption(
                      value: (true, false),
                      title: 'Two dumbbells',
                      subtitle:
                          'E.g. bench press. Enter the weight of one, and '
                          'volume counts both.',
                    ),
                    FormOption(
                      value: (false, true),
                      title: 'One dumbbell, one side at a time',
                      subtitle:
                          'E.g. one-arm row. Enter the reps of one side, and '
                          'volume counts both.',
                    ),
                    FormOption(
                      value: (true, true),
                      title: 'Two dumbbells, one side at a time',
                      subtitle:
                          'E.g. split squat. Enter the weight of one and the '
                          'reps of one side.',
                    ),
                  ],
                ),
              ),
            ],
          )
        else if (draft.type != TrackingType.distance) ...[
          const SizedBox(height: Space.sm),
          FormSwitch(
            title: 'One side at a time',
            subtitle: draft.type.hasReps
                ? 'Enter the reps of one side, and volume counts both.'
                : 'Enter the time of one side, and total time counts both.',
            value: draft.perSide,
            onChanged: (v) => onChanged(draft.copyWith(perSide: v)),
          ),
        ],
        if (old != null && loadsPlates && old.entry != entry)
          const HintText(
            'Logged weights keep their numbers and now count this way.',
          ),
        if (old != null &&
            (old.perSide != draft.perSide ||
                old.perDumbbell != draft.perDumbbell ||
                (old.entry == PlateEntry.oneSide) !=
                    (entry == PlateEntry.oneSide)))
          const HintText('Volume of past workouts will be recalculated.'),
      ],
    );
  }
}
