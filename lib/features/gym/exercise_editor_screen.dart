import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/exercise_repository.dart';
import '../../domain/equipment.dart';
import '../../domain/logged_sets.dart';
import '../../domain/muscles.dart';
import '../../domain/set_rewrite.dart';
import '../../domain/units.dart';
import '../../providers.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/adaptive.dart';
import '../../widgets/bar_weight_dialog.dart';
import '../../widgets/bodyweight_dialog.dart';
import '../../widgets/common.dart';
import '../../widgets/drawing.dart';
import '../../widgets/picture_tile.dart';
import '../../widgets/text_metrics.dart';
import 'equipment_sheet.dart';
import 'exercise_draft.dart';
import 'exercise_setup.dart';
import 'exercise_summary.dart';
import 'muscle_question.dart';
import 'rewrite_sheet.dart';

/// Sets up a new exercise, one question at a time, or changes [existing].
/// Returns the saved exercise.
Future<Exercise?> showExerciseEditor(
  BuildContext context, {
  Exercise? existing,
  String? initialName,
}) => Navigator.of(context, rootNavigator: true).push<Exercise>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ReadableWidth(
      child: ExerciseEditorScreen(existing: existing, initialName: initialName),
    ),
  ),
);

const _whyNot = 'The others don’t fit your logged sets.';
const _maxName = 60;
const _takenName = 'You already have an exercise with this name';
// An emoji counts more than once.
const _longName = 'This name is too long';

enum _Step { name, kit, how, count, muscles, review }

class ExerciseEditorScreen extends ConsumerStatefulWidget {
  const ExerciseEditorScreen({super.key, this.existing, this.initialName});
  final Exercise? existing;
  final String? initialName;

  @override
  ConsumerState<ExerciseEditorScreen> createState() =>
      _ExerciseEditorScreenState();
}

class _ExerciseEditorScreenState extends ConsumerState<ExerciseEditorScreen> {
  // A search can be longer than a name.
  late final _initialName =
      widget.existing?.name ??
      ExerciseRepository.normalizeName(widget.initialName ?? '').characters
          .take(_maxName)
          .toString();
  late final _initialNotes = widget.existing?.notes ?? '';
  late final _name = TextEditingController(text: _initialName);
  late final _notes = TextEditingController(text: _initialNotes);
  final _nameFocus = FocusNode();
  // Both pages are there while one slides into the other.
  final _finalNameFocus = FocusNode();
  final _notesFocus = FocusNode();
  late bool _showNotes = _initialNotes.isNotEmpty;
  String? _nameError;

  late final ExerciseDraft _initialDraft = switch (widget.existing) {
    final e? => ExerciseDraft.of(e),
    _ => const ExerciseDraft(),
  };
  late ExerciseDraft _draft = _initialDraft;

  /// What the name of a new exercise gave away.
  SetupGuess _guess = const SetupGuess(ExerciseDraft());

  /// The questions the user has answered, which a new name leaves alone.
  var _answered = <_Step>{};

  /// What to go back to when a question opened from the last page isn’t
  /// answered after all.
  late (ExerciseDraft, Set<_Step>) _before = (_draft, _answered);

  /// The pages gone through, the open one last. Back returns to the one before.
  late final List<_Step> _path;
  bool _forward = true;
  bool _saving = false;
  bool _scrolled = false;

  /// Null until it is known. What it could rule out can't be changed before.
  late LoggedSets? _logged = _isNew ? const LoggedSets() : null;

  bool get _isNew => widget.existing == null;
  _Step get _step => _path.last;

  /// Whether a page was opened from the last one, to change one thing.
  bool get _changing => _path.length > 1 && _path.contains(_Step.review);

  CustomEquipment? get _own =>
      ref.read(customEquipmentProvider)[_draft.customId];

  @override
  void initState() {
    super.initState();
    if (widget.existing case final e?) {
      _path = [_Step.review];
      unawaited(_loadLogged(e.id));
    } else {
      _readName();
      _path = [_initialName.isEmpty ? _Step.name : _nextQuestion()];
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
    _finalNameFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  // --------------------------------------------------------------- answers

  ExerciseDraft _fitted(ExerciseDraft d) =>
      d.fitted(ref.read(customEquipmentProvider)[d.customId]);

  bool get _dirty => _isNew
      ? _answered.isNotEmpty ||
            _name.text.trim() != _initialName ||
            _notes.text.isNotEmpty
      : _fitted(_draft) != _fitted(_initialDraft) ||
            _name.text != _initialName ||
            _notes.text != _initialNotes;

  /// Whether the logged sets still make sense with [d].
  bool _allows(ExerciseDraft d) {
    final logged = _logged;
    if (logged == null) return d.sameAs(_draft, _own);
    return logged.allowsType(_initialDraft.type, d.type) &&
        logged.allowsMode(
          _initialDraft.mode.forType(_initialDraft.type),
          d.mode.forType(d.type),
        );
  }

  /// Fills in what the name says and nobody has answered yet.
  void _readName() {
    _guess = SetupGuess.of(_name.text, ref.read(customEquipmentProvider));
    final guess = _guess.draft;
    if (_answered.contains(_Step.kit) || _answered.contains(_Step.how)) {
      if (_answered.contains(_Step.muscles)) return;
      _draft = _draft.withMuscles(guess.group, guess.secondary);
    } else {
      _draft = _answered.contains(_Step.muscles)
          ? guess.withMuscles(_draft.group, _draft.secondary)
          : guess;
    }
  }

  bool get _knowsKit => !_isNew || _guess.kit || _answered.contains(_Step.kit);

  bool get _knowsHow =>
      !_isNew ||
      _answered.contains(_Step.how) ||
      (_answered.contains(_Step.kit) || !_guess.how) && !_draft.kit.asksHow ||
      _guess.how &&
          (!_answered.contains(_Step.kit) ||
              _own == null && _draft.kit == _guess.draft.kit);

  Set<SetupPart> get _known => {
    if (_knowsKit) SetupPart.load,
    if (_knowsKit && _knowsHow) SetupPart.count,
    if (_draft.group != null && !_noMuscle) SetupPart.muscles,
  };

  /// Whether it is cardio, which needs no muscle, and has none.
  bool get _noMuscle => _draft.isPureCardio && _draft.secondary.isEmpty;

  _Step _nextQuestion() => !_knowsKit
      ? _Step.kit
      : !_knowsHow
      ? _Step.how
      : _draft.group == null
      ? _Step.muscles
      : _Step.review;

  // ------------------------------------------------------------ navigation

  /// Opens a page. One that is open already is returned to, but only as far
  /// as the last page: from there the questions open once more, to change them.
  void _go(_Step step, {bool? forward}) {
    if (step == _step) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_step == _Step.review || step == _Step.count && !_changing) {
      _before = (_draft, {..._answered});
    }
    final at = _path.lastIndexOf(step);
    final open = at >= 0 && at >= _path.lastIndexOf(_Step.review);
    setState(() {
      _forward = forward ?? !open;
      if (open) {
        _path.removeRange(at + 1, _path.length);
      } else {
        _path.add(step);
      }
    });
  }

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _forward = false;
      final left = _path.removeLast();
      // Only Done keeps what was changed.
      if (_step == _Step.review || left == _Step.count) {
        _draft = _before.$1;
        _answered = _before.$2;
      }
    });
  }

  /// Leaves a question for the next open one, or for the page it was opened
  /// from.
  void _proceed() {
    if (_changing) return _go(_Step.review);
    // It is no question of its own, so it goes back to the one it covers.
    if (_step == _Step.count) {
      return setState(() {
        _forward = false;
        _path.removeLast();
      });
    }
    _go(_nextQuestion());
  }

  ExerciseDraft _withKit(Kit kit, [CustomEquipment? own]) => _draft.withKit(
    kit,
    own: own,
    fresh: _isNew,
    hasWeights: _logged?.hasWeights ?? true,
    allows: _allows,
  );

  void _pickKit(Kit kit, [CustomEquipment? own]) {
    final next = _withKit(kit, own);
    final other = !next.sameAs(_draft, _own);
    final guess = _guess.draft;
    setState(() {
      // The muscles that help cardio say nothing about the main one.
      if (_draft.isPureCardio && kit != Kit.cardio) {
        _answered.remove(_Step.muscles);
      }
      _draft = next;
      if (_isNew) {
        final asked = _answered.contains(_Step.muscles);
        // Cardio trains no muscle in particular.
        if (kit != Kit.cardio) {
          if (!asked) {
            _draft = next.withMuscles(
              guess.isPureCardio ? null : guess.group,
              guess.secondary,
            );
          }
        } else if (asked) {
          _draft = next.withoutMain();
        } else if (guess.kit != Kit.cardio || guess.group == null) {
          _draft = next.withMuscles(MuscleGroup.other, const {});
        }
        // What the name said counts again for the kit it was about.
        if (other && _guess.how && own == null && kit == guess.kit) {
          _draft = guess.withMuscles(_draft.group, _draft.secondary);
        }
      }
      _answered.add(_Step.kit);
      if (other) _answered.remove(_Step.how);
      // Back must not lead to a question that is gone.
      if (!next.kit.asksHow) _path.removeWhere((s) => s == _Step.how);
    });
    if (_changing && other && next.kit.asksHow) {
      return _go(_Step.how, forward: true);
    }
    _proceed();
  }

  void _pickHow(ExerciseDraft draft) {
    setState(() {
      _draft = draft;
      _answered.add(_Step.how);
    });
    _proceed();
  }

  Future<void> _addEquipment() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final added = await showEquipmentSheet(context);
    if (added != null && mounted) _pickKit(Kit.other, added);
  }

  // ------------------------------------------------------------------ save

  void _rejectName(String error) {
    if (_step != _Step.review && _step != _Step.name) _go(_Step.review);
    setState(() => _nameError = error);
    unawaited(revealField(_step == _Step.name ? _nameFocus : _finalNameFocus));
  }

  /// Asks what the numbers entered so far mean, if they would now be read
  /// another way. Null if the user backs out.
  Future<({SetRewrite? rewrite})?> _askRewrite(
    Exercise e,
    ExerciseDraft draft,
  ) async {
    final settings = ref.read(settingsProvider);
    final custom = ref.read(customEquipmentProvider);
    double bar(ExerciseDraft d) =>
        custom[d.customId]?.barWeightKg ??
        settingsBarKg(d.equipment, settings) ??
        0;
    final old = ExerciseDraft.of(e);
    // Numbers that aren't used any more need no new meaning.
    bool loads(ExerciseDraft d) =>
        d.type == TrackingType.weights ||
        d.mode.forType(d.type) != LoadMode.none;
    final sameLoad = loads(old) && loads(draft);
    final sameCount =
        old.type == draft.type || old.type.hasReps && draft.type.hasReps;
    final rewrite = SetRewrite.between(
      EntryRule.of(e, barKg: bar(old)),
      EntryRule(
        entry: sameLoad ? draft.entry : e.plateEntry,
        barKg: bar(draft),
        pair: sameLoad ? draft.perDumbbell : e.perDumbbell,
        perSide: sameCount ? draft.perSide : e.perSide,
      ),
      timed: !e.trackingType.hasReps,
    );
    if (rewrite == null) return (rewrite: null);
    final preview = await ref
        .read(exerciseRepoProvider)
        .previewRewrite(e.id, rewrite);
    if (!mounted) return null;
    if (preview.isEmpty) return (rewrite: null);
    return askRewrite(
      context,
      rewrite: rewrite,
      preview: preview,
      unit: settings.weightUnit,
      type: e.trackingType,
      distanceUnit: e.distanceIn(settings.weightUnit),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = ExerciseRepository.normalizeName(_name.text);
    final draft = _fitted(_draft);
    final group = draft.group;
    if (name.isEmpty) return _rejectName('Give it a name');
    if (name.length > _maxName) return _rejectName(_longName);
    if (group == null) return _go(_Step.muscles);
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
      if (mounted) Navigator.pop(context, saved);
    } on DuplicateNameException {
      if (mounted) _rejectName(_takenName);
    } on Exception {
      if (mounted) _rejectName('Couldn’t save it. Try again');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _close() async {
    if (_dirty && !await confirmDiscard(context)) return;
    if (mounted) Navigator.pop(context);
  }

  // ----------------------------------------------------------------- pages

  @override
  Widget build(BuildContext context) {
    ref.listen(customEquipmentProvider, (_, _) {
      // The equipment was changed or deleted, and its question is gone.
      if (_step == _Step.how && _draft.howOptions(_own).isEmpty) _proceed();
    });
    ref.watch(customEquipmentProvider);
    final first = _path.length == 1;
    final color = appBarColor(context, scrolled: _scrolled);
    final title = _isNew ? 'New exercise' : 'Edit exercise';
    final name = ExerciseRepository.normalizeName(_name.text);
    return PopScope(
      canPop: first && !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (_path.length > 1) return _back();
        await _close();
      },
      child: AbsorbPointer(
        absorbing: _saving,
        child: Scaffold(
          appBar: AppBar(
            notificationPredicate: (_) => false,
            backgroundColor: color,
            leading: first ? const CloseButton() : const BackButton(),
            titleSpacing: 0,
            title: Padding(
              padding: const EdgeInsetsDirectional.only(end: Space.lg),
              child: _step == _Step.review
                  ? PageTitle(title)
                  // The question is the heading.
                  : Text(
                      _step == _Step.name || name.isEmpty ? title : name,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: LiftColors.of(context).muted),
                    ),
            ),
            actions: [
              // Back takes one question at a time.
              if (_isNew && !first && (!_changing || _step == _Step.review))
                CloseButton(onPressed: _close),
            ],
          ),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, box) => Column(
                children: [
                  if (_isNew &&
                      _step != _Step.review &&
                      _step != _Step.name &&
                      !_changing &&
                      box.maxHeight > 420 * textScaleOf(context))
                    Container(
                      color: color,
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        Space.xs,
                        Space.lg,
                        Space.sm,
                      ),
                      child: _strip(),
                    ),
                  Expanded(
                    child: ScrolledListener(
                      onChanged: (scrolled) {
                        if (scrolled == _scrolled) return;
                        setState(() => _scrolled = scrolled);
                      },
                      child: _pages(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _strip() => SetupStrip(
    draft: _draft,
    own: _own,
    known: _known,
    current: switch (_step) {
      _Step.kit || _Step.how => SetupPart.load,
      _Step.count => SetupPart.count,
      _Step.muscles => SetupPart.muscles,
      _ => null,
    },
    onTap: (part) {
      // What is counted follows from how it goes, so that comes first.
      if (part == SetupPart.count && !_known.contains(part)) return null;
      final to = switch (part) {
        SetupPart.load => _Step.kit,
        SetupPart.count => _Step.count,
        SetupPart.muscles => _Step.muscles,
      };
      return to == _step ? null : () => _go(to);
    },
  );

  /// The open page, which slides in from the side it lies on.
  Widget _pages() => AnimatedSwitcher(
    duration: Motion.of(context, Motion.medium),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve.flipped,
    layoutBuilder: (current, previous) => Stack(
      fit: StackFit.expand,
      children: [
        for (final p in previous)
          IgnorePointer(child: ExcludeSemantics(child: p)),
        ?current,
      ],
    ),
    transitionBuilder: (child, animation) {
      final enters = child.key == ValueKey(_step);
      final side = enters == _forward ? 1.0 : -1.0;
      return FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          builder: (_, child) => Transform.translate(
            offset: Offset(side * Space.xl * (1 - animation.value), 0),
            child: child,
          ),
          child: child,
        ),
      );
    },
    child: KeyedSubtree(
      key: ValueKey(_step),
      child: switch (_step) {
        _Step.name => _namePage(),
        _Step.kit => _kitPage(),
        _Step.how => _howPage(),
        _Step.count => _countPage(),
        _Step.muscles => _musclesPage(),
        _Step.review => _reviewPage(),
      },
    ),
  );

  Widget _nameField({required bool first}) => Semantics(
    label: 'Exercise name',
    child: TextField(
      controller: _name,
      focusNode: first ? _nameFocus : _finalNameFocus,
      autofocus: first,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: first ? TextInputAction.next : TextInputAction.done,
      maxLength: _maxName,
      decoration: InputDecoration(
        hintText: 'E.g. Incline dumbbell press',
        errorText: _nameError,
        counterText: '',
      ),
      onChanged: (_) => setState(() {
        _nameError = null;
        if (first) _readName();
      }),
      onSubmitted: first ? (_) => unawaited(_leaveName()) : null,
    ),
  );

  Future<void> _leaveName() async {
    final name = ExerciseRepository.normalizeName(_name.text);
    if (name.isEmpty) return _rejectName('Give it a name');
    if (name.length > _maxName) return _rejectName(_longName);
    final taken = await ref.read(exerciseRepoProvider).isNameTaken(name);
    if (!mounted || _step != _Step.name) return;
    if (taken) return _rejectName(_takenName);
    _proceed();
  }

  Widget _namePage() => _QuestionPage(
    question: 'What is it called?',
    action: 'Next',
    onAction: _name.text.trim().isEmpty ? null : _leaveName,
    children: [
      _nameField(first: true),
      Reveal(
        // Large text leaves no room for the words of all three.
        child: _known.isEmpty || textScaleOf(context) > 1.5
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: Space.lg),
                child: _strip(),
              ),
      ),
    ],
  );

  Widget _kitPage() {
    final custom = ref.watch(customEquipmentProvider);
    final taken = {for (final q in custom.values) q.name};
    final shown = _knowsKit || _answered.contains(_Step.kit);
    bool fits(Kit kit, [CustomEquipment? own]) {
      final d = _withKit(kit, own);
      return d.kit == kit && d.customId == own?.id;
    }

    return _QuestionPage(
      question: 'What do you use?',
      children: [
        PictureTiles(
          perRow: 3,
          children: [
            for (final k in Kit.values)
              // Own equipment may have the name of a kind added later.
              if (!taken.contains(k.label))
                PictureTile(
                  drawing: k.drawing,
                  title: k.label,
                  likely: !_changing && k == _guess.likely,
                  selected: shown && _draft.kit == k && _own == null,
                  onTap: fits(k) ? () => _pickKit(k) : null,
                ),
            for (final q in custom.values)
              PictureTile(
                drawing: drawingOf(q),
                title: q.name,
                selected: shown && _draft.customId == q.id,
                onTap: fits(Kit.other, q) ? () => _pickKit(Kit.other, q) : null,
              ),
            PictureTile.action(
              icon: AppIcons.plus,
              title: 'Add your own',
              onTap: _addEquipment,
            ),
          ],
        ),
        if ((_logged?.any ?? false) && !Kit.values.every(fits))
          const HintText(_whyNot),
        if (_own case final own? when _changing) ...[
          const SizedBox(height: Space.sm),
          EquipmentButton(own),
        ],
      ],
    );
  }

  /// One of several answers, each with what the exercise becomes.
  Widget _options(
    List<SetupOption> options, {
    required ValueChanged<ExerciseDraft> onPick,
    int? perRow,
    bool answered = true,
  }) {
    final likely = _isNew && !_answered.contains(_Step.how);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PictureTiles(
          perRow:
              perRow ?? (options.length.isEven && options.length > 2 ? 2 : 1),
          children: [
            for (final o in options)
              PictureTile(
                drawing: o.drawing,
                title: o.title,
                example: o.example,
                likely:
                    !answered &&
                    likely &&
                    _guess.draft.kit == _draft.kit &&
                    o.draft.sameAs(_guess.draft, _own),
                selected: answered && o.draft.sameAs(_draft, _own),
                onTap: _allows(o.draft) ? () => onPick(o.draft) : null,
              ),
          ],
        ),
        if (_logged != null && !options.every((o) => _allows(o.draft)))
          const HintText(_whyNot),
      ],
    );
  }

  Widget _howPage() {
    final kit = _draft.kit;
    final own = _own;
    final options = _draft.howOptions(own);
    return _QuestionPage(
      question: _draft.howQuestion(own),
      above: !_changing
          ? null
          : _LinkRow(
              drawing: _draft.kitDrawing(own),
              title: own?.name ?? kit.label,
              subtitle: 'Change equipment',
              onTap: () => _go(_Step.kit),
            ),
      children: [
        _options(options, answered: _knowsHow, onPick: _pickHow),
        if (_changing) ...[
          const SizedBox(height: Space.sm),
          if (own != null)
            EquipmentButton(own)
          else if (_draft.equipment.isBar && _draft.loadsPlates(own))
            _BarWeightButton(_draft.equipment),
        ],
      ],
    );
  }

  Widget _countPage() {
    final unit = ref.watch(settingsProvider.select((s) => s.weightUnit));
    final move = _draft.asksPair
        ? _draft
              .howOptions(_own)
              .firstWhereOrNull((o) => o.draft.sameAs(_draft, _own))
        : null;
    void pick(ExerciseDraft d) => setState(() {
      _draft = d;
      _answered.add(_Step.how);
    });
    return _QuestionPage(
      question: 'What do you count?',
      action: 'Done',
      onAction: _proceed,
      children: [
        _options(_draft.countOptions, perRow: 3, onPick: pick),
        if (_draft.type == TrackingType.distance)
          FormSection(
            'Distance in',
            children: [
              ChipChoice(
                values: DistanceUnit.values,
                selected: _draft.distanceIn(unit),
                label: (v) => v.title,
                onSelected: (v) => pick(
                  _draft.copyWith(
                    distanceUnit: () =>
                        v == _draft.usualDistance(unit) ? null : v,
                  ),
                ),
              ),
              const HintText('A time is optional.'),
            ],
          )
        else if (move != null) ...[
          // Says it for the weight and the reps at once.
          const SizedBox(height: Space.lg),
          _LinkRow(
            drawing: move.drawing,
            title: move.title,
            subtitle: 'Change the movement',
            onTap: () => _go(_Step.how),
          ),
        ] else
          FormSection(
            'One side or both',
            children: [_options(_draft.sideOptions, perRow: 2, onPick: pick)],
          ),
      ],
    );
  }

  Widget _musclesPage() => MuscleQuestion(
    draft: _draft,
    // A legacy group of the saved exercise is split up by its name.
    suggestion: switch (_draft.group) {
      final g? when g.isLegacy => refineMuscleGroup(_name.text, g),
      _ => null,
    },
    action: _changing ? 'Done' : 'Next',
    onChanged: (d) => setState(() {
      _draft = d;
      _answered.add(_Step.muscles);
    }),
    onAction: _draft.group == null ? null : _proceed,
  );

  Widget _reviewPage() {
    final legacy = _draft.group?.isLegacy ?? false;
    final own = _own;
    final hasHow = _draft.howOptions(own).isNotEmpty;
    final missingBodyweight =
        _draft.type == TrackingType.bodyweight &&
        ref.watch(settingsProvider.select((s) => s.bodyweightKg)) == null;
    return _QuestionPage(
      action: _isNew ? 'Create' : 'Save',
      onAction: _saving ? null : _save,
      children: [
        _nameField(first: false),
        FormSection(
          'What you log',
          children: [
            LoggedCard(
              draft: _draft,
              own: own,
              onLoad: () => _go(hasHow ? _Step.how : _Step.kit),
              onCount: () => _go(_Step.count),
            ),
            if (missingBodyweight) ...[
              const HintText(
                'Volume and e1RM need your body weight.',
                notice: true,
              ),
              LinkButton(
                'Set body weight',
                icon: AppIcons.plus,
                onPressed: () => logBodyweight(context, ref),
              ),
            ],
          ],
        ),
        if (!_noMuscle)
          FormSection(
            'Muscles',
            children: [
              MusclesCard(draft: _draft, onTap: () => _go(_Step.muscles)),
              if (legacy)
                HintText(
                  '${_draft.group!.label} is split into single muscles now. '
                  'Tap to pick one.',
                  notice: true,
                ),
            ],
          ),
        if (_noMuscle) ...[
          const SizedBox(height: Space.lg),
          LinkButton(
            'Add muscles',
            icon: AppIcons.plus,
            onPressed: () => _go(_Step.muscles),
          ),
        ],
        if (_showNotes)
          FormSection(
            'Note',
            children: [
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
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          )
        else ...[
          if (!_noMuscle) const SizedBox(height: Space.lg),
          LinkButton(
            'Add note',
            icon: AppIcons.note,
            onPressed: () {
              setState(() => _showNotes = true);
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => unawaited(revealField(_notesFocus)),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// A page of the setup: a question with its answers, which scroll, and the
/// button that leads on, which stays put where there is room.
class _QuestionPage extends StatelessWidget {
  const _QuestionPage({
    this.question,
    this.above,
    required this.children,
    this.action,
    this.onAction,
  });
  final String? question;
  final Widget? above;
  final List<Widget> children;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => QuestionLayout(
    footer: action == null
        ? null
        : SheetFooter(label: action!, onPressed: onAction),
    children: [
      if (above case final a?) ...[a, const SizedBox(height: Space.lg)],
      if (question case final q?) QuestionTitle(q),
      ...children,
    ],
  );
}

/// The answer a question goes on from, with the way to another one.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.drawing,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final AppDrawing drawing;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FlatCard(
    padding: EdgeInsets.zero,
    child: ListTile(
      leading: Drawing(drawing, height: 36),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const RowChevron(),
      onTap: onTap,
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
    return LinkButton(
      'Bar: ${fmtWeight(kg, s.weightUnit)} ${s.weightUnit.label}',
      icon: AppIcons.edit,
      onPressed: () => editBarWeight(context, ref, equipment),
    );
  }
}
