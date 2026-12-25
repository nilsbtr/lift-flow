import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// A button below a dialog. A [danger] one is red.
class DialogAction extends StatelessWidget {
  const DialogAction(
    this.label, {
    super.key,
    required this.onPressed,
    this.danger = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: danger
        ? TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          )
        : null,
    child: Text(label),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        DialogAction('Cancel', onPressed: () => Navigator.pop(ctx, false)),
        DialogAction(
          action,
          onPressed: () => Navigator.pop(ctx, true),
          danger: destructive,
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Asks before changes are thrown away. True to go on without saving them.
Future<bool> confirmDiscard(BuildContext context) => confirm(
  context,
  title: 'Discard changes?',
  message: 'Your edits haven’t been saved.',
  action: 'Discard',
  destructive: true,
);

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Says what was deleted or replaced and offers to bring it back.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> toastUndo(
  BuildContext context,
  String message, {
  required VoidCallback onUndo,
}) {
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
      duration: const Duration(seconds: 4),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: onUndo),
    ),
  );
}

/// The frame of every dialog that takes input: a title, a [message], the
/// fields, then Cancel and [action]. It scrolls when the keyboard leaves little
/// room. [reset] goes back to a default and stands below the fields, so there
/// are never more than two buttons side by side.
class InputDialog extends StatelessWidget {
  const InputDialog({
    super.key,
    required this.title,
    this.message,
    required this.children,
    this.reset,
    this.action = 'Save',
    required this.onSubmit,
  });
  final String title;
  final String? message;
  final List<Widget> children;
  final Widget? reset;
  final String action;

  /// Null while there is nothing to submit.
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message case final m?) ...[
          Text(
            m,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: LiftColors.of(context).muted),
          ),
          const SizedBox(height: Space.lg),
        ],
        ...children,
        if (reset case final r?)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Center(child: r),
          ),
      ],
    ),
    actions: [
      DialogAction('Cancel', onPressed: () => Navigator.pop(context)),
      DialogAction(action, onPressed: onSubmit),
    ],
  );
}

/// Asks for a name. Returns null on cancel and never an empty one.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  required String action,
  TextCapitalization capitalization = TextCapitalization.words,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextDialog(
    title: title,
    initial: initial,
    hint: hint,
    action: action,
    capitalization: capitalization,
  ),
);

/// Asks for a note. Returns null on cancel and '' to remove the note.
Future<String?> askNote(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextDialog(
    title: title,
    initial: initial,
    hint: hint,
    action: 'Save',
    capitalization: TextCapitalization.sentences,
    note: true,
  ),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.initial,
    required this.hint,
    required this.action,
    required this.capitalization,
    this.note = false,
  });
  final String title;
  final String initial;
  final String? hint;
  final String action;
  final TextCapitalization capitalization;

  /// Longer text that may also be removed.
  final bool note;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _ctrl.text.trim());

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _ctrl,
    builder: (context, value, field) {
      final empty = value.text.trim().isEmpty;
      return InputDialog(
        title: widget.title,
        action: widget.action,
        // An empty note removes it. An empty name is no name.
        onSubmit: empty && !widget.note ? null : _submit,
        reset: widget.note && widget.initial.isNotEmpty
            ? DialogAction(
                'Remove note',
                onPressed: () => Navigator.pop(context, ''),
                danger: true,
              )
            : null,
        children: [field!],
      );
    },
    child: Semantics(
      label: widget.title,
      child: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLength: widget.note ? 200 : 60,
        minLines: 1,
        maxLines: widget.note ? 3 : 1,
        textCapitalization: widget.capitalization,
        decoration: InputDecoration(hintText: widget.hint, counterText: ''),
        onSubmitted: widget.note
            ? null
            : (v) {
                if (v.trim().isNotEmpty) _submit();
              },
      ),
    ),
  );
}
