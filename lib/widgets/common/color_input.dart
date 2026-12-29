import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import 'commit_fields.dart';

/// [text] as the editor stores a colour, `#RRGGBB` or `transparent`, or null
/// when it is no colour. Takes `#RGB` too, and any of them without the `#`.
String? readColor(String text) {
  final t = text.trim();
  if (t.toLowerCase() == 'transparent') return 'transparent';
  var hex = t.replaceFirst('#', '');
  if (!RegExp(r'^([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$').hasMatch(hex)) return null;
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  return '#${hex.toUpperCase()}';
}

class ColorInput extends StatelessWidget {
  final String value;
  final void Function(String) onChanged;

  const ColorInput({super.key, required this.value, required this.onChanged});

  Color get _color {
    final hex = readColor(value);
    if (hex == null) return Colors.black;
    if (hex == 'transparent') return Colors.white;
    return Color(int.parse('FF${hex.substring(1)}', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      GestureDetector(
        onTap: () => _openPicker(context),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _color,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: CommitTextField(
          value: readColor(value) ?? value,
          read: readColor,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
        ),
      ),
    ]);
  }

  void _openPicker(BuildContext context) async {
    Color? picked = await showDialog<Color>(
      context: context,
      builder: (_) => _ColorPickerDialog(initial: _color),
    );
    if (picked != null) {
      final hex = '#${picked.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
      onChanged(hex);
    }
  }
}

class _ColorPickerDialog extends StatefulWidget {
  final Color initial;
  const _ColorPickerDialog({required this.initial});

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    final hex = widget.initial.toARGB32().toRadixString(16).substring(2).toUpperCase();
    _ctrl = TextEditingController(text: '#$hex');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pick a color'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          '#000000', '#FFFFFF', '#FF0000', '#00FF00', '#0000FF',
          '#FFFF00', '#FF00FF', '#00FFFF', '#FFA500', '#800080',
          '#6366F1', '#EC4899', '#F04E4E', '#1A1C23', '#E8E6E1',
        ].map((hex) {
          final c = Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
          return GestureDetector(
            onTap: () => Navigator.of(context).pop(c),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: c,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          );
        }).toList()),
        const SizedBox(height: 12),
        TextField(
          controller: _ctrl,
          decoration: const InputDecoration(labelText: 'Hex color (#RRGGBB)'),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final hex = readColor(_ctrl.text);
            if (hex == null || hex == 'transparent') return;
            Navigator.of(context)
                .pop(Color(int.parse('FF${hex.substring(1)}', radix: 16)));
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}
