
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../domain/set_plan.dart';
import '../../domain/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/fields.dart';
import '../../widgets/hms_formatter.dart';
import '../../widgets/set_type.dart';
import '../../widgets/text_metrics.dart';

/// The columns of a [PlanTable]. Header and rows lay them out the same way.
abstract final class _Cols {
  static const double gap = Space.sm;

  /// What a field needs at the normal text size.
  static const double field = 88;

  /// Fields don't grow any wider than they are useful.
  static const double maxWidth = 420;
}

enum PlanField { load, reps, time, distance }

Object? planValue(SetPlan p, PlanField field) => switch (field) {
  PlanField.load => p.loadKg,
  PlanField.reps => (p.repsMin, p.repsMax),
  PlanField.time => p.seconds,
  PlanField.distance => p.metres,
};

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

  /// The set column with the target of its button around it, see
  /// [SetTypeButton.slop]. Its center is the center of the column.
  static double setWidth(BuildContext context) =>
      SetTypeButton.widthFor(textScaleOf(context)) + 2 * SetTypeButton.slop;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      left: Space.md - SetTypeButton.slop,
      right: Space.md,
    ),
    child: Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: _Cols.maxWidth + SetTypeButton.slop,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final wanted = hasLoad ? 2 * _Cols.field + _Cols.gap : _Cols.field;
            final set = setWidth(context);
            final room = box.maxWidth - set;
            return Row(
              children: [
                SizedBox(
                  width: set,
                  child: Center(child: this.set),
                ),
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

class PlanHeader extends StatelessWidget {
  const PlanHeader({super.key, required this.exercise, required this.unit});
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

class PlanRow extends StatefulWidget {
  const PlanRow({
    super.key,
    required this.exercise,
    required this.plan,
    required this.index,
    required this.label,
    required this.unit,
    required this.onFocus,
    required this.onEdit,
    required this.onMenu,
  });

  final Exercise exercise;
  final SetPlan plan;
  final int index;
  final String label;
  final WeightUnit unit;
  final ValueChanged<PlanField> onFocus;
  final ValueChanged<SetPlan Function(SetPlan)> onEdit;
  final VoidCallback onMenu;

  @override
  State<PlanRow> createState() => _PlanRowState();
}

class _PlanRowState extends State<PlanRow> {
  late final _load = TextEditingController(text: _loadText);
  late final _min = TextEditingController(text: _minText);
  late final _max = TextEditingController(text: _maxText);

  /// Time or distance.
  late final _value = TextEditingController(text: _valueText);
  final _loadFocus = FocusNode();
  final _minFocus = FocusNode();
  final _maxFocus = FocusNode();
  final _valueFocus = FocusNode();

  bool _inReps = false;

  /// The keyboard’s next key goes from field to field.
  final _menuFocus = FocusNode(skipTraversal: true);

  TrackingType get _type => widget.exercise.trackingType;
  bool get _amrap => widget.plan.type == SetType.amrap;

  /// Assisted loads are entered as a positive number but stored negative.
  bool get _assisted =>
      _type == TrackingType.bodyweight &&
      widget.exercise.loadMode == LoadMode.assisted;

  /// As the header has it, in words.
  String get _loadLabel {
    final what = switch (widget.exercise.loadMode) {
      _ when _type == TrackingType.weights => 'Weight',
      LoadMode.assisted => 'Assistance',
      _ => 'Added weight',
    };
    final side = widget.exercise.plateEntry == PlateEntry.oneSide
        ? ' per side'
        : '';
    return '$what in ${widget.unit.label}$side';
  }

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
    _watch(_loadFocus, _load, PlanField.load);
    _watch(_minFocus, _min, PlanField.reps);
    _watch(_maxFocus, _max, PlanField.reps);
    _watch(
      _valueFocus,
      _value,
      _type == TrackingType.distance ? PlanField.distance : PlanField.time,
    );
  }

  void _watch(FocusNode node, TextEditingController c, PlanField field) =>
      node.addListener(() {
        // Going from the min to the max stays in the same value.
        final reps = _minFocus.hasFocus || _maxFocus.hasFocus;
        if (field == PlanField.reps ? reps && !_inReps : node.hasFocus) {
          widget.onFocus(field);
        }
        _inReps = reps;
        if (node.hasFocus) {
          // Typing replaces the value.
          c.selection = TextSelection(
            baseOffset: 0,
            extentOffset: c.text.length,
          );
        }
        if (!mounted) return;
        _show();
        // The reps show their max while they are typed in.
        if (field == PlanField.reps) setState(() {});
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
  void didUpdateWidget(PlanRow old) {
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
    final n = parseNumber(v);
    if (_unread(v, n)) return;
    final kg = n == null || n == 0
        ? null
        : unitToKg(n, widget.unit) * (_assisted ? -1 : 1);
    widget.onEdit((p) => p.copyWith(loadKg: () => kg));
  }

  /// Text that is no value, such as a lone separator, leaves the target as it
  /// was. An empty field and a zero clear it.
  static bool _unread(String text, Object? value) =>
      value == null && text.isNotEmpty && !_zero.hasMatch(text);

  static final _zero = RegExp(r'^[.,:]*0[0.,:]*$');

  void _onReps(String _) {
    final r = repsFromFields(_min.text, _amrap ? '' : _max.text);
    widget.onEdit(
      (p) => p.copyWith(repsMin: () => r.min, repsMax: () => r.max),
    );
  }

  void _onValue(String v) {
    if (_type == TrackingType.distance) {
      final metres = parseDistance(v, _du);
      if (_unread(v, metres)) return;
      widget.onEdit((p) => p.copyWith(metres: () => metres));
    } else {
      final seconds = parseHms(v);
      if (_unread(v, seconds)) return;
      widget.onEdit((p) => p.copyWith(seconds: () => seconds));
    }
  }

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
    label: [
      label,
      setSemantics(widget.plan.type, widget.label),
      // Only normal sets are numbered.
      if (widget.plan.type != SetType.normal) 'row ${widget.index + 1}',
      widget.exercise.name,
    ].join(', '),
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
          _loadLabel,
          _load,
          _loadFocus,
          _onLoad,
          formatters: decimalInput(),
          decimal: true,
        ),
        value: _type.hasReps
            ? _reps()
            : _field(
                distance ? 'Distance in ${_du.label}' : 'Time',
                _value,
                _valueFocus,
                _onValue,
                formatters: distance
                    ? decimalInput(
                        whole: 6,
                        max: kMaxSetMetres / _du.metres,
                      )
                    : const [HmsFormatter()],
                decimal: distance,
              ),
      ),
    );
  }
}
