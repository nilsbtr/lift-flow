import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/equipment.dart';
import '../../domain/logged_sets.dart';
import '../../domain/set_rewrite.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'exercise_draft.dart';
import 'exercise_fields.dart';
import 'rewrite_sheet.dart';

/// Opens the create/edit exercise sheet. Returns the saved exercise. The sheet
/// stays open until [onSaved] is done.
Future<Exercise?> showExerciseEditor(
  BuildContext context, {
  Exercise? existing,
  String? initialName,
  Future<void> Function(Exercise)? onSaved,
}) => showAppSheet<Exercise>(
  context,
  form: true,
  (_) => ExerciseEditorSheet(
    existing: existing,
    initialName: initialName,
    onSaved: onSaved,
  ),
);

const _maxName = 60;

class ExerciseEditorSheet extends ConsumerStatefulWidget {
  const ExerciseEditorSheet({
    super.key,
    this.existing,
    this.initialName,
    this.onSaved,
  });
  final Exercise? existing;
  final String? initialName;
  final Future<void> Function(Exercise)? onSaved;

  @override
  ConsumerState<ExerciseEditorSheet> createState() =>
      _ExerciseEditorSheetState();
}

class _ExerciseEditorSheetState extends ConsumerState<ExerciseEditorSheet> {
  // A search can be longer than a name.
  late final _initialName =
      widget.existing?.name ??
      ExerciseRepository.normalizeName(widget.initialName ?? '').characters
          .take(_maxName)
          .toString();
  late final _initialNotes = widget.existing?.notes ?? '';
  late final _initialDraft = switch (widget.existing) {
    final e? => ExerciseDraft.of(e),
    _ => _fromName(_initialName),
  };
  late final _name = TextEditingController(text: _initialName);
  late final _notes = TextEditingController(text: _initialNotes);
  final _nameFocus = FocusNode();
  final _notesFocus = FocusNode();
  final _musclesKey = GlobalKey();
  late var _draft = _initialDraft;

  /// What the user has set, which another name leaves alone.
  bool _musclesSet = false;
  bool _loggingSet = false;

  late bool _showNotes = _initialNotes.isNotEmpty;

  /// Null until it is known. What it could rule out can't be changed before.
  late LoggedSets? _logged = _isNew ? const LoggedSets() : null;
  bool _saving = false;
  bool _groupMissing = false;
  String? _nameError;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    if (widget.existing case final e?) {
      unawaited(_loadLogged(e.id));
    }
  }

  Future<void> _loadLogged(int id) async {
    // Stays locked when in doubt.
    var logged = const LoggedSets(any: true, added: true, assisted: true);
    try {
      logged = await ref.read(exerciseRepoProvider).loggedSets(id);
    } on Exception catch (_) {}
    if (mounted) setState(() => _logged = logged);
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _nameFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  ExerciseDraft _fitted(ExerciseDraft d) =>
      d.fitted(ref.read(customEquipmentProvider)[d.customId]);

  bool get _dirty =>
      _fitted(_draft) != _fitted(_initialDraft) ||
      _name.text != _initialName ||
      _notes.text != _initialNotes;

  ExerciseDraft _fromName(String name) =>
      ExerciseDraft.fromName(name, ref.read(customEquipmentProvider));

  /// Whether what the form shows comes from the name.
  bool get _filledIn =>
      _isNew && !_musclesSet && !_loggingSet && _draft != const ExerciseDraft();

  void _nameChanged(String name) => setState(() {
    _nameError = null;
    if (!_isNew || _musclesSet && _loggingSet) return;
    final guess = _fromName(name);
    _draft = (_loggingSet ? _draft : guess).withMuscles(
      _musclesSet ? _draft.group : guess.group,
      _musclesSet ? _draft.secondary : guess.secondary,
    );
    _groupMissing = _groupMissing && _draft.group == null;
  });

  void _changeMuscles(ExerciseDraft draft) {
    _musclesSet = true;
    _change(draft);
  }

  void _changeLogging(ExerciseDraft draft) {
    _loggingSet = true;
    _change(draft);
  }

  void _change(ExerciseDraft draft) {
    if (!mounted) return;
    setState(() {
      _draft = draft;
      _groupMissing = _groupMissing && draft.group == null;
    });
  }

  void _addNote() {
    setState(() => _showNotes = true);
    _notesFocus.requestFocus();
  }

  void _rejectName(String error) {
    setState(() => _nameError = error);
    unawaited(revealField(_nameFocus));
  }

  /// How the numbers entered so far would have to change to mean the same with
  /// [draft]. Null when they already do.
  SetRewrite? _rewriteTo(ExerciseDraft draft) {
    final e = widget.existing;
    if (e == null) return null;
    final settings = ref.read(settingsProvider);
    final custom = ref.read(customEquipmentProvider);
    double bar(ExerciseDraft d) =>
        custom[d.customId]?.barWeightKg ??
        settingsBarKg(d.equipment, settings) ??
        0;
    final old = _initialDraft;
    // Numbers that aren't used any more need no new meaning.
    bool loads(ExerciseDraft d) =>
        d.type == TrackingType.weights ||
        d.mode.forType(d.type) == LoadMode.added;
    // Older versions could take the load away from logged weights.
    final sameLoad = loads(draft) && (loads(old) || (_logged?.added ?? false));
    final sameCount =
        draft.type != TrackingType.distance &&
        (old.type == draft.type || old.type.hasReps && draft.type.hasReps);
    return SetRewrite.between(
      EntryRule.of(e, barKg: bar(old)),
      EntryRule(
        entry: sameLoad ? draft.entry : e.plateEntry,
        barKg: bar(draft),
        pair: sameLoad ? draft.perDumbbell : e.perDumbbell,
        perSide: sameCount ? draft.perSide : e.perSide,
      ),
      type: e.trackingType,
    );
  }

  /// Asks what the numbers entered so far mean, if they would now be read
  /// another way. Null if the user backs out.
  Future<({SetRewrite? rewrite})?> _askRewrite(
    Exercise e,
    ExerciseDraft draft,
  ) async {
    final rewrite = _rewriteTo(draft);
    if (rewrite == null) return (rewrite: null);
    final preview = await ref
        .read(exerciseRepoProvider)
        .previewRewrite(e.id, rewrite);
    if (!mounted) return null;
    if (preview.isEmpty) return (rewrite: null);
    final unit = ref.read(settingsProvider).weightUnit;
    return askRewrite(
      context,
      rewrite: rewrite,
      preview: preview,
      unit: unit,
      type: e.trackingType,
      distanceUnit: e.distanceIn(unit),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = ExerciseRepository.normalizeName(_name.text);
    final draft = _fitted(_draft);
    final group = draft.group;
    setState(() => _groupMissing = group == null);
    if (name.isEmpty) return _rejectName('Give it a name');
    // An emoji counts more than once.
    if (name.length > _maxName) return _rejectName('This name is too long');
    if (group == null) return revealContext(_musclesKey.currentContext!);
    setState(() => _saving = true);
    final repo = ref.read(exerciseRepoProvider);
    try {
      final Exercise saved;
      if (widget.existing case final e?) {
        final answer = await _askRewrite(e, draft);
        if (!mounted || answer == null) return;
        await repo.update(
          e.id,
          name: name,
          muscleGroup: group,
          trackingType: draft.type,
          loadMode: draft.mode,
          notes: _notes.text,
          equipment: draft.equipment,
          perSide: draft.perSide,
          perDumbbell: draft.perDumbbell,
          secondaryMuscles: draft.secondarySorted,
          customEquipmentId: draft.customId,
          takesPlates: draft.takesPlates,
          plateEntry: draft.entry,
          distanceUnit: Value(draft.distanceUnit),
          rewrite: answer.rewrite,
        );
        saved = (await repo.getById(e.id))!;
      } else {
        saved = await repo.create(
          name: name,
          muscleGroup: group,
          trackingType: draft.type,
          loadMode: draft.mode,
          notes: _notes.text,
          equipment: draft.equipment,
          perSide: draft.perSide,
          perDumbbell: draft.perDumbbell,
          secondaryMuscles: draft.secondarySorted,
          customEquipmentId: draft.customId,
          takesPlates: draft.takesPlates,
          plateEntry: draft.entry,
          distanceUnit: draft.distanceUnit,
        );
      }
      try {
        await widget.onSaved?.call(saved);
      } finally {
        // It is saved. Saving again would convert the sets twice.
        if (mounted) Navigator.pop(context, saved);
      }
    } on DuplicateNameException {
      if (mounted) _rejectName('You already have an exercise with this name');
    } on Exception {
      if (mounted) _rejectName('Couldn’t save it. Try again');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = _isNew;
    // The bar and the equipment can be edited from here, which [_fitted] and
    // [_rewriteTo] go by.
    ref.watch(customEquipmentProvider);
    if (!isNew) ref.watch(settingsProvider);
    final rewrite = _rewriteTo(_fitted(_draft));
    return DiscardGuard(
      dirty: () => _dirty,
      saving: _saving,
      child: AppSheet(
        title: isNew ? 'New exercise' : 'Edit exercise',
        closable: true,
        inset: true,
        footer: SheetFooter(
          label: isNew ? 'Create' : 'Save',
          onPressed: _saving ? null : _save,
        ),
        children: [
          const SizedBox(height: Space.sm),
          Semantics(
            label: 'Exercise name',
            child: TextField(
              controller: _name,
              focusNode: _nameFocus,
              autofocus: isNew && widget.initialName == null,
              textCapitalization: TextCapitalization.sentences,
              maxLength: _maxName,
              decoration: InputDecoration(
                hintText: 'Name, e.g. Bench press',
                errorText: _nameError,
                counterText: '',
              ),
              onChanged: _nameChanged,
            ),
          ),
          Reveal(
            child: _filledIn
                ? const HintText(
                    'Filled in from the name. Change what doesn’t fit.',
                  )
                : null,
          ),
          MuscleFields(
            key: _musclesKey,
            draft: _draft,
            onChanged: _changeMuscles,
            name: _name.text,
            current: _initialDraft.group,
            missing: _groupMissing,
          ),
          TypeFields(
            draft: _draft,
            onChanged: _changeLogging,
            saved: _initialDraft,
            logged: _logged,
          ),
          EquipmentFields(
            draft: _draft,
            onChanged: _changeLogging,
            saved: _initialDraft,
            logged: _logged,
            rewrite: rewrite,
          ),
          LoggingFields(
            draft: _draft,
            onChanged: _changeLogging,
            logged: _logged,
            rewrite: rewrite,
          ),
          const SizedBox(height: Space.lg),
          if (_showNotes)
            Semantics(
              label: 'Note',
              child: TextField(
                controller: _notes,
                focusNode: _notesFocus,
                minLines: 1,
                maxLines: 4,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Shown in every workout, e.g. seat height',
                  counterText: '',
                ),
              ),
            )
          else
            LinkButton('Add note', icon: AppIcons.note, onPressed: _addNote),
          const SizedBox(height: Space.sm),
        ],
      ),
    );
  }
}
