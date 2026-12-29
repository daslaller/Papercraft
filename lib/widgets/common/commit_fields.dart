import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

/// A text field that hands over what was written when the writing is done:
/// on Enter, and just as well when the field is left.
///
/// [read] turns the text into the value to keep, or null for something that is
/// not one; the field then goes back to [value]. The same thing written again
/// is no change, and is not handed over.
class CommitTextField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final String? Function(String text)? read;
  final String? hint;
  final TextStyle? style;
  final TextInputType? keyboardType;

  /// Also hand over every readable value while it is being written.
  final bool live;

  const CommitTextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.read,
    this.hint,
    this.style,
    this.keyboardType,
    this.live = false,
  });

  @override
  State<CommitTextField> createState() => _CommitTextFieldState();
}

class _CommitTextFieldState extends State<CommitTextField> {
  late final _ctrl = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  /// What the owner of the value has, as far as this field knows.
  late String _kept = widget.value;

  String? _read(String text) =>
      widget.read == null ? text : widget.read!(text);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(CommitTextField old) {
    super.didUpdateWidget(old);
    _kept = widget.value;
    // Not when the text already says so in other words: "57." while 57.5 is
    // being written.
    if (old.value != widget.value && _read(_ctrl.text) != widget.value) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    // Taken away while it is being written in: another element was chosen, or
    // the editor was left. The tree is locked here, so just after.
    final next = _changed ? _read(_ctrl.text) : null;
    if (next != null && next != _kept) {
      final onChanged = widget.onChanged;
      Future.microtask(() => onChanged(next));
    }
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  /// Whether anything else is written than what is kept. A kept value may lie
  /// outside what the field would take, and only looking at it is no change.
  bool get _changed => _ctrl.text != _kept;

  void _commit() {
    if (!_changed) return;
    final next = _read(_ctrl.text);
    final text = next ?? _kept;
    if (_ctrl.text != text) _ctrl.text = text;
    if (next != null) _hand(next);
  }

  void _hand(String next) {
    if (next == _kept) return;
    _kept = next;
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: color));
    return TextField(
      controller: _ctrl,
      focusNode: _focus,
      keyboardType: widget.keyboardType,
      style: widget.style ?? const TextStyle(fontSize: 11),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        hintText: widget.hint,
        border: border(AppColors.border),
        enabledBorder: border(AppColors.border),
      ),
      onChanged: widget.live
          ? (text) {
              final next = _read(text);
              if (next != null) _hand(next);
            }
          : null,
      onSubmitted: (_) => _commit(),
      onTapOutside: (_) => _focus.unfocus(),
    );
  }
}

/// A [CommitTextField] for a number, written with a point or a comma and kept
/// between [min] and [max].
class NumberField extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final bool live;
  final ValueChanged<double> onChanged;

  const NumberField({
    super.key,
    required this.value,
    this.min = double.negativeInfinity,
    this.max = double.infinity,
    this.live = false,
    required this.onChanged,
  });

  static double? _parse(String text) {
    final v = double.tryParse(text.trim().replaceAll(',', '.'));
    return v != null && v.isFinite ? v : null;
  }

  static String _format(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  @override
  Widget build(BuildContext context) => CommitTextField(
        value: _format(value),
        live: live,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        read: (text) {
          final v = _parse(text);
          return v == null ? null : _format(v.clamp(min, max).toDouble());
        },
        onChanged: (text) => onChanged(double.parse(text)),
      );
}
