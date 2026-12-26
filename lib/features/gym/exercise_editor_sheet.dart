import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/logged_sets.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import 'exercise_draft.dart';
import 'exercise_fields.dart';

/// Opens the create/edit exercise sheet. Returns the saved exercise.
Future<Exercise?> showExerciseEditor(
  BuildContext context, {
  Exercise? existing,
  String? initialName,
}) => showAppSheet<Exercise>(
  context,
  form: true,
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
  late final _initialName = widget.existing?.name ?? widget.initialName ?? '';
  late final _initialNotes = widget.existing?.notes ?? '';
  late final _initialDraft = switch (widget.existing) {
    final e? => ExerciseDraft.of(e),
    _ => const ExerciseDraft(),
  };
  late final _name = TextEditingController(text: _initialName);
  late final _notes = TextEditingController(text: _initialNotes);
  final _nameFocus = FocusNode();
  final _notesFocus = FocusNode();
  final _musclesKey = GlobalKey();
  late var _draft = _initialDraft;
  late bool _showNotes = _initialNotes.isNotEmpty;

  /// Null until it is known. What it could rule out can't be changed before.
  late LoggedSets? _logged = widget.existing == null
      ? const LoggedSets()
      : null;
  bool _saving = false;
  bool _groupMissing = false;
  String? _nameError;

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

  Future<void> _save() async {
    if (_saving) return;
    final name = ExerciseRepository.normalizeName(_name.text);
    final draft = _fitted(_draft);
    final group = draft.group;
    setState(() => _groupMissing = group == null);
    if (name.isEmpty) return _rejectName('Give it a name');
    if (group == null) return revealContext(_musclesKey.currentContext!);
    setState(() => _saving = true);
    final repo = ref.read(exerciseRepoProvider);
    try {
      final Exercise saved;
      if (widget.existing case final e?) {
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
      if (mounted) Navigator.pop(context, saved);
    } on DuplicateNameException {
      if (!mounted) return;
      setState(() => _saving = false);
      _rejectName('You already have an exercise with this name');
    } on Exception {
      if (!mounted) return;
      setState(() => _saving = false);
      _rejectName('Couldn’t save it. Try again');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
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
              maxLength: 60,
              decoration: InputDecoration(
                hintText: 'Name, e.g. Bench press',
                errorText: _nameError,
                counterText: '',
              ),
              onChanged: (_) => setState(() => _nameError = null),
            ),
          ),
          MuscleFields(
            key: _musclesKey,
            draft: _draft,
            onChanged: _change,
            name: _name.text,
            current: _initialDraft.group,
            missing: _groupMissing,
          ),
          TypeFields(
            draft: _draft,
            onChanged: _change,
            saved: _initialDraft,
            logged: _logged,
          ),
          EquipmentFields(
            draft: _draft,
            onChanged: _change,
            saved: _initialDraft,
            logged: _logged,
          ),
          LoggingFields(
            draft: _draft,
            onChanged: _change,
            saved: _initialDraft,
            logged: _logged,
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
            LinkButton(
              'Add note',
              icon: AppIcons.note,
              onPressed: _addNote,
            ),
          const SizedBox(height: Space.sm),
        ],
      ),
    );
  }
}
