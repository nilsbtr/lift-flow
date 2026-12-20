import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/equipment.dart';
import '../../domain/muscles.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../settings/barbell_settings.dart';
import 'equipment_sheet.dart';
import 'muscle_picker_sheet.dart';

/// Opens the create/edit exercise sheet. Returns the saved exercise.
Future<Exercise?> showExerciseEditor(
  BuildContext context, {
  Exercise? existing,
  String? initialName,
}) => showAppSheet<Exercise>(
  context,
  (_) => ExerciseEditorSheet(existing: existing, initialName: initialName),
);

class ExerciseEditorSheet extends ConsumerStatefulWidget {
  const ExerciseEditorSheet({super.key, this.existing, this.initialName});
  final Exercise? existing;
  final String? initialName;

  @override
  ConsumerState<ExerciseEditorSheet> createState() =>
      _ExerciseEditorSheetState();
}

class _ExerciseEditorSheetState extends ConsumerState<ExerciseEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _notes;
  final _groupKey = GlobalKey();
  late MuscleGroup? _group;
  late Set<MuscleGroup> _secondary;
  late TrackingType _type;
  late LoadMode _mode;
  late Equipment _equipment;
  late int? _customId;
  late bool _perSide;
  late bool _perDumbbell;
  late bool _takesPlates;
  late PlateEntry _entry;
  bool _typeLocked = false;
  bool _showNotes = false;
  bool _saving = false;
  bool _groupMissing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? widget.initialName ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _group = e?.muscleGroup;
    _secondary = {...?e?.secondaryMuscles};
    _type = e?.trackingType ?? TrackingType.weights;
    _mode = e?.loadMode ?? LoadMode.none;
    _equipment = e?.equipment ?? Equipment.none;
    _customId = e?.customEquipmentId;
    _perSide = e?.perSide ?? false;
    _perDumbbell = e?.perDumbbell ?? false;
    _takesPlates = e?.takesPlates ?? false;
    _entry = e?.plateEntry ?? PlateEntry.total;
    _showNotes = (e?.notes ?? '').isNotEmpty;
    if (e != null) {
      ref.read(exerciseRepoProvider).hasLoggedSets(e.id).then((used) {
        if (mounted && used) setState(() => _typeLocked = true);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Keeps a closing picker from handing the focus back to the name field and
  /// bringing up the keyboard.
  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _pickMain() async {
    _unfocus();
    final g = await pickMainMuscle(
      context,
      selected: _group,
      current: [?widget.existing?.muscleGroup],
    );
    if (g != null && mounted) _setGroup(g);
  }

  void _setGroup(MuscleGroup g) => setState(() {
    _group = g;
    _groupMissing = false;
    _secondary = _secondary.difference({g});
  });

  Future<void> _pickSecondary() async {
    _unfocus();
    final picked = await pickOtherMuscles(
      context,
      main: _group,
      selected: _secondary,
    );
    if (picked != null && mounted) setState(() => _secondary = picked);
  }

  void _setEquipment(Equipment q, {int? customId}) => setState(() {
    _equipment = q;
    _customId = customId;
    if (q != Equipment.dumbbell) _perDumbbell = false;
  });

  /// Whether the exercise is loaded with plates as it is set now.
  bool _loadsPlates(CustomEquipment? own) =>
      _type == TrackingType.weights &&
      switch (_equipment) {
        Equipment.barbell || Equipment.szBar => true,
        Equipment.machine => _takesPlates,
        Equipment.other => own?.barWeightKg != null,
        _ => false,
      };

  Future<void> _addEquipment() async {
    _unfocus();
    final added = await showEquipmentSheet(context);
    if (added == null || !mounted) return;
    _setEquipment(Equipment.other, customId: added.id);
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = ExerciseRepository.normalizeName(_name.text);
    final group = _group;
    if (name.isEmpty || group == null) {
      setState(() {
        _error = name.isEmpty ? 'Give it a name' : null;
        _groupMissing = group == null;
      });
      if (name.isNotEmpty) {
        Scrollable.ensureVisible(
          _groupKey.currentContext!,
          duration: Motion.of(context, Motion.medium),
        );
      }
      return;
    }
    final secondary = [
      for (final g in MuscleGroup.values)
        if (_secondary.contains(g)) g,
    ];
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(exerciseRepoProvider);
    // Only what the type offers is kept.
    final perSide = _perSide && _type != TrackingType.distance;
    final perDumbbell = _perDumbbell && _type.hasReps;
    // The equipment may have been deleted while the sheet was open.
    final own = ref.read(customEquipmentProvider)[_customId];
    final customId = own?.id;
    final entry = _loadsPlates(own) ? _entry : PlateEntry.total;
    try {
      final Exercise saved;
      final e = widget.existing;
      if (e == null) {
        saved = await repo.create(
          name: name,
          muscleGroup: group,
          trackingType: _type,
          loadMode: _mode,
          notes: _notes.text,
          equipment: _equipment,
          perSide: perSide,
          perDumbbell: perDumbbell,
          secondaryMuscles: secondary,
          customEquipmentId: customId,
          takesPlates: _takesPlates,
          plateEntry: entry,
        );
      } else {
        await repo.update(
          e.id,
          name: name,
          muscleGroup: group,
          trackingType: _type,
          loadMode: _mode,
          notes: _notes.text,
          equipment: _equipment,
          perSide: perSide,
          perDumbbell: perDumbbell,
          secondaryMuscles: secondary,
          customEquipmentId: customId,
          takesPlates: _takesPlates,
          plateEntry: entry,
        );
        saved = (await repo.getById(e.id))!;
      }
      if (mounted) Navigator.pop(context, saved);
    } on DuplicateNameException {
      setState(() {
        _saving = false;
        _error = 'You already have an exercise with this name';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lift = LiftColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final e = widget.existing;
    final group = _group;
    final suggested = group == null
        ? null
        : refineMuscleGroup(_name.text, group);
    final missingBodyweight =
        _type == TrackingType.bodyweight &&
        ref.watch(settingsProvider.select((s) => s.bodyweightKg)) == null;
    final mode = _mode.forType(_type);
    final distanceUnit = _type != TrackingType.distance
        ? null
        : DistanceUnit.of(
            ref.watch(settingsProvider.select((s) => s.weightUnit)),
            mode,
          ).label;

    final custom = ref.watch(customEquipmentProvider);
    final own = custom[_customId];
    final loadsPlates = _loadsPlates(own);
    final entry = loadsPlates ? _entry : PlateEntry.total;
    final flagsChanged =
        e != null &&
        _typeLocked &&
        (e.perSide != _perSide ||
            e.perDumbbell != _perDumbbell ||
            (e.plateEntry == PlateEntry.oneSide) !=
                (entry == PlateEntry.oneSide));
    final entryChanged =
        e != null && _typeLocked && loadsPlates && e.plateEntry != entry;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.existing == null ? 'New exercise' : 'Edit exercise',
                  style: t.headlineSmall,
                ),
                const SizedBox(height: Space.lg),
                TextField(
                  controller: _name,
                  autofocus:
                      widget.existing == null && widget.initialName == null,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  decoration: InputDecoration(
                    hintText: 'Name, e.g. Bench press',
                    errorText: _error,
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: Space.lg),
                KeyedSubtree(key: _groupKey, child: const _Label('Muscles')),
                FlatCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _Field(
                        title: 'Main muscle',
                        value: group?.label,
                        placeholder: _groupMissing
                            ? 'Pick the main muscle'
                            : 'The one that does most of the work',
                        error: _groupMissing,
                        onTap: _pickMain,
                      ),
                      const Divider(height: 1),
                      _Field(
                        title: 'Also works',
                        value: _secondary.isEmpty
                            ? null
                            : [
                                for (final g in MuscleGroup.values)
                                  if (_secondary.contains(g)) g.label,
                              ].join(', '),
                        placeholder: 'Optional',
                        onTap: _pickSecondary,
                      ),
                    ],
                  ),
                ),
                if (group != null && group.isLegacy)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: Wrap(
                      spacing: Space.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${group.label} is split into single muscles now. '
                          'Pick one to refile this exercise.',
                          style: t.bodySmall?.copyWith(color: lift.rest),
                        ),
                        if (suggested != null && suggested != group)
                          ActionChip(
                            label: Text('Use ${suggested.label}'),
                            onPressed: () => _setGroup(suggested),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: Space.lg),
                const _Label('Type'),
                _Chips([
                  for (final v in TrackingType.values)
                    ChoiceChip(
                      label: Text(v.label),
                      // Tight enough for one line on a phone.
                      labelPadding: const EdgeInsets.symmetric(
                        horizontal: Space.xs,
                      ),
                      selected: _type == v,
                      onSelected: _typeLocked && v != _type
                          ? null
                          : (_) => setState(() => _type = v),
                    ),
                ]),
                if (_typeLocked)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text(
                      'Type is locked because this exercise has logged sets.',
                      style: t.bodySmall?.copyWith(color: lift.muted),
                    ),
                  ),
                AnimatedSize(
                  duration: Motion.of(context, Motion.medium),
                  curve: Motion.curve,
                  alignment: Alignment.topCenter,
                  child: _type != TrackingType.weights
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: Space.lg),
                            const _Label('Load'),
                            _Chips([
                              for (final m in LoadMode.values)
                                if (m.forType(_type) == m)
                                  ChoiceChip(
                                    label: Text(
                                      m == LoadMode.none && !_type.hasReps
                                          ? 'No weight'
                                          : m.label,
                                    ),
                                    selected: mode == m,
                                    onSelected: (_) =>
                                        setState(() => _mode = m),
                                  ),
                            ]),
                            const SizedBox(height: Space.xs),
                            Text(switch ((_type, mode)) {
                              (TrackingType.duration, LoadMode.none) =>
                                'Track time only, e.g. a plank or a hang.',
                              (TrackingType.duration, _) => 'Log the weight too, e.g. a weighted plank or hold.',
                              (TrackingType.distance, LoadMode.none) =>
                                'Track distance in $distanceUnit, with a time if '
                                    'you like, e.g. a run or a row.',
                              (TrackingType.distance, _) =>
                                'Log the weight too, e.g. a carry or a sled push. '
                                    'Distance is in $distanceUnit.',
                              (_, LoadMode.none) => 'Track reps only.',
                              (_, LoadMode.added) =>
                                'Log extra weight, e.g. a dip belt or vest.',
                              (_, LoadMode.assisted) => 'Log assistance, e.g. a band or assisted machine.',
                            }, style: t.bodySmall?.copyWith(color: lift.muted)),
                            if (missingBodyweight) ...[
                              const SizedBox(height: Space.sm),
                              Text(
                                'Tip: set your body weight in Settings to get '
                                'volume and e1RM for bodyweight exercises.',
                                style: t.bodySmall?.copyWith(color: lift.rest),
                              ),
                            ],
                          ],
                        )
                      : const SizedBox(width: double.infinity),
                ),
                const SizedBox(height: Space.lg),
                const _Label('Equipment'),
                _Chips([
                  for (final q in Equipment.values)
                    if (q != Equipment.other ||
                        (_equipment == Equipment.other && own == null))
                      ChoiceChip(
                        label: Text(q.label),
                        selected: _equipment == q,
                        onSelected: (_) => _setEquipment(q),
                      ),
                  for (final q in custom.values)
                    ChoiceChip(
                      label: Text(q.name),
                      selected: _customId == q.id,
                      onSelected: (_) =>
                          _setEquipment(Equipment.other, customId: q.id),
                    ),
                  ActionChip(
                    avatar: AppIcon(
                      AppIcons.plus,
                      size: IconSizes.xs,
                      color: scheme.primary,
                    ),
                    label: const Text('Add your own'),
                    onPressed: _addEquipment,
                  ),
                ]),
                if (own != null)
                  _LinkButton(
                    label: 'Edit ${own.name}',
                    onPressed: () => showEquipmentSheet(context, existing: own),
                  )
                else if (_equipment.isBar && _type == TrackingType.weights)
                  _BarWeightButton(_equipment),
                if (_equipment == Equipment.machine &&
                    _type == TrackingType.weights)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Loaded with plates'),
                    subtitle: const Text(
                      'E.g. a leg press. Shows which plates to load.',
                    ),
                    value: _takesPlates,
                    onChanged: (v) => setState(() => _takesPlates = v),
                  ),
                const SizedBox(height: Space.lg),
                if (loadsPlates) ...[
                  const _Label('Weight you enter'),
                  RadioGroup<PlateEntry>(
                    groupValue: _entry,
                    onChanged: (v) => setState(() => _entry = v!),
                    child: Column(
                      children: [
                        _Option(
                          value: PlateEntry.total,
                          title: 'Total',
                          subtitle: _equipment == Equipment.machine
                              ? 'The plates of both sides.'
                              : 'The bar and the plates of both sides.',
                        ),
                        _Option(
                          value: PlateEntry.oneSide,
                          title: 'One side',
                          subtitle: _equipment == Equipment.machine
                              ? 'The plates on one side. Volume counts both.'
                              : 'The plates on one side, without the bar. '
                                    'Volume counts both sides.',
                        ),
                        _Option(
                          value: PlateEntry.oneEnd,
                          title: 'Loaded at one end',
                          subtitle: _equipment == Equipment.machine
                              ? 'E.g. a T-bar row. The plates on that end.'
                              : 'E.g. a landmine press. The plates on that '
                                    'end, without the bar.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (_equipment == Equipment.dumbbell && _type.hasReps) ...[
                  const _Label('How you log it'),
                  // (per dumbbell, per side)
                  RadioGroup<(bool, bool)>(
                    groupValue: (_perDumbbell, _perSide),
                    onChanged: (v) => setState(() {
                      _perDumbbell = v!.$1;
                      _perSide = v.$2;
                    }),
                    child: const Column(
                      children: [
                        _Option(
                          value: (false, false),
                          title: 'One dumbbell',
                          subtitle:
                              'E.g. goblet squat. Or enter the total of two.',
                        ),
                        _Option(
                          value: (true, false),
                          title: 'Two dumbbells',
                          subtitle:
                              'E.g. bench press. Enter the weight of one, and '
                              'volume counts both.',
                        ),
                        _Option(
                          value: (false, true),
                          title: 'One dumbbell, one side at a time',
                          subtitle:
                              'E.g. one-arm row. Enter the reps of one side, and '
                              'volume counts both.',
                        ),
                        _Option(
                          value: (true, true),
                          title: 'Two dumbbells, one side at a time',
                          subtitle:
                              'E.g. split squat. Enter the weight of one and the '
                              'reps of one side.',
                        ),
                      ],
                    ),
                  ),
                ] else if (_type != TrackingType.distance)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('One side at a time'),
                    subtitle: Text(
                      _type.hasReps
                          ? 'Enter the reps of one side, and volume counts both.'
                          : 'Enter the time of one side, and total time counts both.',
                    ),
                    value: _perSide,
                    onChanged: (v) => setState(() => _perSide = v),
                  ),
                if (entryChanged)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text(
                      'Logged weights keep their numbers and now count this '
                      'way.',
                      style: t.bodySmall?.copyWith(color: lift.muted),
                    ),
                  ),
                if (flagsChanged)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text(
                      'Volume of past workouts will be recalculated.',
                      style: t.bodySmall?.copyWith(color: lift.muted),
                    ),
                  ),
                const SizedBox(height: Space.lg),
                if (_showNotes)
                  TextField(
                    controller: _notes,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'Notes (seat height, grip, …)',
                      counterText: '',
                    ),
                  )
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _showNotes = true),
                      icon: const AppIcon(AppIcons.note, size: IconSizes.sm),
                      label: const Text('Add note'),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.existing == null ? 'Create' : 'Save'),
          ),
        ),
      ],
    );
  }
}

/// Chips already pad themselves to the minimum tap height, so the runs need no
/// gap of their own.
class _Chips extends StatelessWidget {
  const _Chips(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: Space.sm, children: children);
}

/// Opens a picker and shows what was picked.
class _Field extends StatelessWidget {
  const _Field({
    required this.title,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.error = false,
  });
  final String title;
  final String? value;
  final String placeholder;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = error
        ? scheme.error
        : value == null
        ? LiftColors.of(context).muted
        : scheme.primary;
    return ListTile(
      title: Text(title),
      subtitle: Text(value ?? placeholder, style: TextStyle(color: color)),
      trailing: const AppIcon(AppIcons.chevronRight),
      onTap: onTap,
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: onPressed,
      icon: const AppIcon(AppIcons.edit, size: IconSizes.sm),
      label: Text(label),
    ),
  );
}

/// The weight of the bar in the settings, with a way to change it.
class _BarWeightButton extends ConsumerWidget {
  const _BarWeightButton(this.equipment);
  final Equipment equipment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final kg = settingsBarKg(equipment, s);
    if (kg == null) return const SizedBox.shrink();
    return _LinkButton(
      label: 'Bar: ${fmtWeight(kg, s.weightUnit)} ${s.weightUnit.label}',
      onPressed: () => editBarWeight(context, ref, equipment),
    );
  }
}

class _Option<T extends Object> extends StatelessWidget {
  const _Option({
    required this.value,
    required this.title,
    required this.subtitle,
  });
  final T value;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => RadioListTile<T>(
    contentPadding: EdgeInsets.zero,
    value: value,
    title: Text(title),
    subtitle: Text(subtitle),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: LiftColors.of(context).muted, letterSpacing: 0.8),
    ),
  );
}
