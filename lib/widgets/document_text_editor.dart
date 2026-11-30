import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

class DocumentTextEditor extends StatelessWidget {
  const DocumentTextEditor({
    super.key,
    required this.strings,
    required this.controller,
    required this.fieldKey,
    required this.copyKey,
    required this.pasteKey,
    required this.clearKey,
    required this.label,
    required this.hint,
    this.minLines,
    this.maxLines,
    this.expands = false,
    this.toolbarBelow = false,
    this.readOnly = false,
    this.onChanged,
    this.onPaste,
    this.onClear,
  });

  final AppStrings strings;
  final TextEditingController controller;
  final Key fieldKey;
  final Key copyKey;
  final Key pasteKey;
  final Key clearKey;
  final String label;
  final String hint;
  final int? minLines;
  final int? maxLines;
  final bool expands;
  final bool toolbarBelow;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final Future<void> Function()? onPaste;
  final VoidCallback? onClear;

  Future<void> _paste() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final pasted = clipboard?.text;
    if (pasted == null || pasted.isEmpty) return;
    final value = controller.value;
    final selection = value.selection;
    final int start = selection.isValid ? selection.start : value.text.length;
    final int end = selection.isValid ? selection.end : start;
    controller.value = TextEditingValue(
      text: value.text.replaceRange(start, end, pasted),
      selection: TextSelection.collapsed(offset: start + pasted.length),
    );
    onChanged?.call(controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final text = controller.text;
    final field = Semantics(
      label: label,
      child: TextField(
        key: fieldKey,
        controller: controller,
        readOnly: readOnly,
        minLines: expands ? null : minLines,
        maxLines: expands ? null : maxLines,
        expands: expands,
        textAlignVertical: expands ? TextAlignVertical.top : null,
        textCapitalization: TextCapitalization.sentences,
        style: AppType.bodyLg.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        ),
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          labelText: label,
          hintText: hint,
          alignLabelWithHint: true,
        ),
        onChanged: onChanged,
      ),
    );

    final toolbar = Row(
      children: [
        IconButton(
          key: copyKey,
          tooltip: strings.copyDocument,
          onPressed: text.isEmpty
              ? null
              : () => Clipboard.setData(ClipboardData(text: text)),
          icon: const Icon(Icons.copy),
        ),
        IconButton(
          key: pasteKey,
          tooltip: strings.pasteDocument,
          onPressed: readOnly ? null : (onPaste ?? _paste),
          icon: const Icon(Icons.content_paste),
        ),
        IconButton(
          key: clearKey,
          tooltip: strings.clearDocument,
          onPressed: readOnly || text.isEmpty
              ? null
              : (onClear ?? controller.clear),
          icon: CustomPaint(
            size: const Size.square(24),
            painter: _EraserPainter(
              IconTheme.of(context).color ??
                  Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        Expanded(
          child: Text(
            '${text.length} ${strings.characters}',
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!toolbarBelow) toolbar,
        if (expands) Expanded(child: field) else field,
        if (toolbarBelow) toolbar,
      ],
    );
  }
}

class _EraserPainter extends CustomPainter {
  const _EraserPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final shape = Path()
      ..moveTo(3, 13)
      ..lineTo(13, 3)
      ..quadraticBezierTo(14.5, 1.5, 16, 3)
      ..lineTo(21, 8)
      ..quadraticBezierTo(22.5, 9.5, 21, 11)
      ..lineTo(12, 20)
      ..lineTo(8, 20)
      ..lineTo(3, 15)
      ..quadraticBezierTo(2, 14, 3, 13)
      ..close();
    canvas.drawPath(shape, outline);
    canvas.drawLine(const Offset(8, 8), const Offset(16, 16), outline);
    canvas.drawLine(const Offset(10, 20), const Offset(22, 20), outline);
  }

  @override
  bool shouldRepaint(_EraserPainter oldDelegate) => color != oldDelegate.color;
}
