import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/set_plan.dart';
import '../../domain/units.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/hms_formatter.dart';
import '../../widgets/set_actions.dart';
import '../../widgets/set_type.dart';

/// The columns of a [PlanTable]. Header and rows lay them out the same way.
abstract final class _Cols {
  static const double gap = Space.sm;

  /// What a field needs at the normal text size.
  static const double field = 88;

  /// Fields don't grow any wider than they are useful.
  static const double maxWidth = 420;
}

enum _Field { load, reps, time, distance }

Object? _valueOf(SetPlan p, _Field field) => switch (field) {
  _Field.load => p.loadKg,
  _Field.reps => (p.repsMin, p.repsMax),
  _Field.time => p.seconds,
  _Field.distance => p.metres,
};

/// Edits the planned sets of one exercise of a template. A value that is typed
/// carries down to the sets below that had the same, see [linkedBelow].
class PlanTable extends StatefulWidget {
  const PlanTable({
    super.key,
    required this.exercise,
    required this.sets,
    required this.unit,
    required this.onChanged,
    required this.onDeleted,
  });

  final Exercise exercise;
  final List<SetPlan> sets;
  final WeightUnit unit;
  final ValueChanged<List<SetPlan>> onChanged;

  /// After the set that was at `index` is taken out, so it can be undone.
  final void Function(int index, SetPlan plan) onDeleted;

  @override
  State<PlanTable> createState() => _PlanTableState();
}

class _PlanTableState extends State<PlanTable> {
  late final List<int> _keys = [for (var i = 0; i < widget.sets.length; i++) i];
  late int _nextKey = _keys.length;

  /// Keys of the sets that follow the field being typed in. They are fixed
  /// when it gets the focus, so passing another set's value adds none.
  Set<int> _linked = const {};

  @override
  void didUpdateWidget(PlanTable old) {
    super.didUpdateWidget(old);
    while (_keys.length > widget.sets.length) {
      _keys.removeLast();
    }
    while (_keys.length < widget.sets.length) {
      _keys.add(_nextKey++);
    }
  }

  void _onFocus(int i, _Field field) => _linked = {
    for (final k in linkedBelow(widget.sets, i, (p) => _valueOf(p, field)))
      _keys[k],
  };

  void _edit(int i, SetPlan Function(SetPlan) change) => widget.onChanged([
    for (final (k, p) in widget.sets.indexed)
      k == i || _linked.contains(_keys[k]) ? change(p) : p,
  ]);

  void _insert(int at, SetPlan plan) {
    _keys.insert(at, _nextKey++);
    widget.onChanged([...widget.sets]..insert(at, plan));
  }

  void _addSet() => _insert(
    widget.sets.length,
    widget.sets.isEmpty || widget.sets.last.type.isWarmup
        ? const SetPlan()
        : widget.sets.last,
  );

  void _addWarmup() {
    final working = widget.sets.indexWhere((s) => !s.type.isWarmup);
    _insert(
      working < 0 ? widget.sets.length : working,
      const SetPlan(type: SetType.warmup),
    );
  }

  void _remove(int i) {
    final plan = widget.sets[i];
    _keys.removeAt(i);
    widget.onChanged([...widget.sets]..removeAt(i));
    widget.onDeleted(i, plan);
  }

  Future<void> _menu(int i) async {
    final key = _keys[i];
    final labels = setLabels(widget.sets.map((s) => s.type));
    final plan = widget.sets[i];
    unawaited(HapticFeedback.selectionClick());
    // Or the keyboard would come back after the menu.
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showAppSheet<Object>(
      context,
      (_) => _PlanMenu(
        type: plan.type,
        title: setSemantics(plan.type, labels[i]),
        canDelete: widget.sets.length > 1,
      ),
    );
    final at = _keys.indexOf(key);
    if (!mounted || at < 0) return;
    if (result is SetType) {
      widget.onChanged([
        for (final (k, p) in widget.sets.indexed)
          k == at ? p.copyWith(type: result).fitting(widget.exercise) : p,
      ]);
    } else if (result == _PlanMenu.delete) {
      _remove(at);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    final scheme = Theme.of(context).colorScheme;
    final labels = setLabels(widget.sets.map((s) => s.type));
    final full = widget.sets.length >= kMaxPlannedSets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(exercise: e, unit: widget.unit),
        const SizedBox(height: Space.xs),
        for (final (i, plan) in widget.sets.indexed)
          Dismissible(
            key: ValueKey(_keys[i]),
            direction: widget.sets.length > 1
                ? DismissDirection.endToStart
                : DismissDirection.none,
            background: Container(
              color: scheme.error.withValues(alpha: 0.9),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: Space.xl),
              child: AppIcon(AppIcons.trash, color: scheme.onError),
            ),
            onDismissed: (_) => _remove(i),
            child: _PlanRow(
              exercise: e,
              plan: plan,
              label: labels[i],
              unit: widget.unit,
              onFocus: (f) => _onFocus(i, f),
              onEdit: (change) => _edit(i, change),
              onMenu: () => _menu(i),
            ),
          ),
        SetActions(
          onAdd: full ? null : _addSet,
          onWarmup: full ? null : _addWarmup,
        ),
      ],
    );
  }
}

/// Lays out one line of the table: the set, the load if there is one, and what
/// the sets record. The text of the fields grows as far as they have room.
class _Line extends StatelessWidget {
  const _Line({
    required this.set,
    required this.hasLoad,
    required this.load,
    required this.value,
  });

  final Widget set;
  final bool hasLoad;
  final Widget load;

  /// The reps, time or distance.
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.md),
    child: Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _Cols.maxWidth),
        child: LayoutBuilder(
          builder: (context, box) {
            final wanted = hasLoad ? 2 * _Cols.field + _Cols.gap : _Cols.field;
            final set = SetTypeButton.widthFor(
              MediaQuery.textScalerOf(context).scale(100) / 100,
            );
            final room = box.maxWidth - set - _Cols.gap;
            return Row(
              children: [
                SizedBox(width: set, child: this.set),
                const SizedBox(width: _Cols.gap),
                Expanded(
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: (room / wanted).clamp(1.0, 2.0),
                    child: Row(
                      children: [
                        if (hasLoad) ...[
                          Expanded(child: load),
                          const SizedBox(width: _Cols.gap),
                        ],
                        Expanded(child: value),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.exercise, required this.unit});
  final Exercise exercise;
  final WeightUnit unit;

  @override
  Widget build(BuildContext context) {
    final style = CardText.of(context).label;
    Widget cell(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, style: style, maxLines: 1),
    );
    final u = unit.label.toUpperCase();
    final type = exercise.trackingType;
    return _Line(
      set: cell('SET'),
      hasLoad: takesLoad(exercise),
      load: cell(
        exercise.plateEntry == PlateEntry.oneSide
            ? '$u / SIDE'
            : type != TrackingType.bodyweight
            ? u
            : exercise.loadMode == LoadMode.assisted
            ? '$kMinus$u'
            : '+$u',
      ),
      value: cell(switch (type) {
        TrackingType.duration => 'TIME',
        TrackingType.distance => DistanceUnit.of(
          unit,
          exercise.loadMode,
        ).label.toUpperCase(),
        _ => 'REPS',
      }),
    );
  }
}

class _PlanRow extends StatefulWidget {
  const _PlanRow({
    required this.exercise,
    required this.plan,
    required this.label,
    required this.unit,
    required this.onFocus,
    required this.onEdit,
    required this.onMenu,
  });

  final Exercise exercise;
  final SetPlan plan;
  final String label;
  final WeightUnit unit;
  final ValueChanged<_Field> onFocus;
  final ValueChanged<SetPlan Function(SetPlan)> onEdit;
  final VoidCallback onMenu;

  @override
  State<_PlanRow> createState() => _PlanRowState();
}

class _PlanRowState extends State<_PlanRow> {
  late final _load = TextEditingController(text: _loadText);
  late final _min = TextEditingController(text: _minText);
  late final _max = TextEditingController(text: _maxText);

  /// Time or distance.
  late final _value = TextEditingController(text: _valueText);
  final _loadFocus = FocusNode();
  final _minFocus = FocusNode();
  final _maxFocus = FocusNode();
  final _valueFocus = FocusNode();

  /// The keyboard’s next key goes from field to field.
  final _menuFocus = FocusNode(skipTraversal: true);

  TrackingType get _type => widget.exercise.trackingType;
  bool get _amrap => widget.plan.type == SetType.amrap;

  /// Assisted loads are entered as a positive number but stored negative.
  bool get _assisted =>
      _type == TrackingType.bodyweight &&
      widget.exercise.loadMode == LoadMode.assisted;

  DistanceUnit get _du =>
      DistanceUnit.of(widget.unit, widget.exercise.loadMode);

  String get _loadText => switch (widget.plan.loadKg) {
    null => '',
    final kg => fmtWeight(kg.abs(), widget.unit),
  };
  String get _minText => widget.plan.repsMin?.toString() ?? '';
  String get _maxText => widget.plan.repsMax?.toString() ?? '';
  String get _valueText => _type == TrackingType.distance
      ? (widget.plan.metres == null
            ? ''
            : fmtDistance(widget.plan.metres!, _du))
      : (widget.plan.seconds == null ? '' : fmtHms(widget.plan.seconds!));

  @override
  void initState() {
    super.initState();
    _watch(_loadFocus, _load, _Field.load);
    _watch(_minFocus, _min, _Field.reps);
    _watch(_maxFocus, _max, _Field.reps);
    _watch(
      _valueFocus,
      _value,
      _type == TrackingType.distance ? _Field.distance : _Field.time,
    );
  }

  void _watch(FocusNode node, TextEditingController c, _Field field) =>
      node.addListener(() {
        if (node.hasFocus) {
          widget.onFocus(field);
          // Typing replaces the value.
          c.selection = TextSelection(
            baseOffset: 0,
            extentOffset: c.text.length,
          );
        }
        if (!mounted) return;
        _show();
        // The reps show their max while they are typed in.
        if (field == _Field.reps) setState(() {});
      });

  /// Shows what is stored in the fields that aren't being typed in. A pair of
  /// reps counts as one field, so a max can be typed before the min.
  void _show() {
    void show(TextEditingController c, String text, bool typing) {
      if (!typing && c.text != text) c.text = text;
    }

    final reps = _minFocus.hasFocus || _maxFocus.hasFocus;
    show(_load, _loadText, _loadFocus.hasFocus);
    show(_min, _minText, reps);
    show(_max, _maxText, reps);
    show(_value, _valueText, _valueFocus.hasFocus);
  }

  @override
  void didUpdateWidget(_PlanRow old) {
    super.didUpdateWidget(old);
    _show();
  }

  @override
  void dispose() {
    _load.dispose();
    _min.dispose();
    _max.dispose();
    _value.dispose();
    _loadFocus.dispose();
    _minFocus.dispose();
    _maxFocus.dispose();
    _valueFocus.dispose();
    _menuFocus.dispose();
    super.dispose();
  }

  void _onLoad(String v) {
    final n = parseNumber(v)?.abs();
    final kg = n == null || n == 0 || n > 9999
        ? null
        : unitToKg(n, widget.unit) * (_assisted ? -1 : 1);
    widget.onEdit((p) => p.copyWith(loadKg: () => kg));
  }

  void _onReps(String _) {
    final r = repsFromFields(_min.text, _amrap ? '' : _max.text);
    widget.onEdit(
      (p) => p.copyWith(repsMin: () => r.min, repsMax: () => r.max),
    );
  }

  void _onValue(String v) {
    if (_type == TrackingType.distance) {
      final metres = parseDistance(v, _du);
      widget.onEdit((p) => p.copyWith(metres: () => metres));
    } else {
      final seconds = parseHms(v);
      widget.onEdit((p) => p.copyWith(seconds: () => seconds));
    }
  }

  static final _decimal = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
    LengthLimitingTextInputFormatter(6),
  ];
  static final _digits = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(3),
  ];

  Widget _field(
    String label,
    TextEditingController c,
    FocusNode focus,
    ValueChanged<String> onChanged, {
    Key? key,
    List<TextInputFormatter>? formatters,
    bool decimal = false,
    String hint = '–',
    TextAlign align = TextAlign.center,
    bool bare = false,
  }) => Semantics(
    key: key,
    // A node of its own, or it would become part of the row.
    container: true,
    label: '$label, set ${widget.label}',
    child: TextField(
      controller: c,
      focusNode: focus,
      onChanged: onChanged,
      textAlign: align,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontFeatures: Fonts.tabular),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: formatters,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(vertical: Space.md),
        filled: !bare,
        enabledBorder: bare ? InputBorder.none : null,
        focusedBorder: bare ? InputBorder.none : null,
      ),
    ),
  );

  /// Min and max reps in one box. The max is only there when it is set or
  /// while typing. An AMRAP set has none.
  Widget _reps() {
    final scheme = Theme.of(context).colorScheme;
    final typing = _minFocus.hasFocus || _maxFocus.hasFocus;
    final empty = widget.plan.repsMin == null;
    final pair = !_amrap && (typing || widget.plan.repsMax != null);
    final plus = _amrap && (typing || !empty);
    // Tapping between the fields must not miss them both.
    Widget sign(String s, {double padding = 0}) => ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _minFocus.requestFocus,
        child: Container(
          // Less than a field, which sets the height of the box.
          height: kCompactTap,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: Text(
            s,
            textScaler: TextScaler.noScaling,
            style: CardText.of(context).support,
          ),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: LiftColors.of(context).raised,
        borderRadius: Radii.smAll,
      ),
      // Always there: adding it on focus would rebuild the fields and drop
      // their keyboard.
      foregroundDecoration: BoxDecoration(
        borderRadius: Radii.smAll,
        border: Border.all(
          color: typing ? scheme.primary : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _field(
              _amrap ? 'Reps' : 'Min reps',
              _min,
              _minFocus,
              _onReps,
              formatters: _digits,
              align: pair || plus ? TextAlign.end : TextAlign.center,
              hint: !typing
                  ? '–'
                  : _amrap
                  ? ''
                  : 'Min',
              bare: true,
            ),
          ),
          if (pair) ...[
            sign('–', padding: Space.sm),
            Expanded(
              child: _field(
                'Max reps',
                _max,
                _maxFocus,
                _onReps,
                key: const ValueKey('max'),
                formatters: _digits,
                hint: 'Max',
                align: TextAlign.start,
                bare: true,
              ),
            ),
          ],
          if (plus) ...[
            sign('+'),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _minFocus.requestFocus,
                child: const SizedBox(height: kCompactTap),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.plan.type;
    final distance = _type == TrackingType.distance;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: _Line(
        set: SetTypeButton(
          widget.label,
          type: type,
          focusNode: _menuFocus,
          onTap: widget.onMenu,
        ),
        hasLoad: takesLoad(widget.exercise),
        load: _field(
          'Weight',
          _load,
          _loadFocus,
          _onLoad,
          formatters: _decimal,
          decimal: true,
        ),
        value: _type.hasReps
            ? _reps()
            : _field(
                distance ? 'Distance' : 'Time',
                _value,
                _valueFocus,
                _onValue,
                formatters: distance ? _decimal : const [HmsFormatter()],
                decimal: distance,
              ),
      ),
    );
  }
}

/// Set type and delete for one planned set.
class _PlanMenu extends StatelessWidget {
  const _PlanMenu({
    required this.type,
    required this.title,
    required this.canDelete,
  });
  static const delete = 'delete';

  final SetType type;
  final String title;
  final bool canDelete;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final v in SetType.values)
              SetTypeTile(
                v,
                selected: v == type,
                planned: true,
                onTap: () => Navigator.pop(context, v),
              ),
            if (canDelete) ...[
              const Divider(),
              ListTile(
                leading: AppIcon(AppIcons.trash, color: error),
                title: Text('Delete set', style: TextStyle(color: error)),
                onTap: () => Navigator.pop(context, delete),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
