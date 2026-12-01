import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

class DocumentThumbnail extends StatelessWidget {
  const DocumentThumbnail({
    super.key,
    required this.bytes,
    required this.format,
    required this.width,
    required this.height,
  });

  final Uint8List? bytes;
  final String format;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (format.toLowerCase()) {
      'pdf' => (Icons.picture_as_pdf_outlined, 'PDF'),
      'txt' => (Icons.text_snippet_outlined, 'TXT'),
      'epub' => (Icons.menu_book_outlined, 'EPUB'),
      _ => (Icons.description_outlined, null),
    };
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      key: const Key('document-thumbnail-placeholder'),
      color: colors.surfaceContainerHigh,
      child: Center(
        child: Icon(
          icon,
          size: width >= 40 ? 22 : 18,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    final imageBytes = bytes;
    final thumbnail = SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: imageBytes == null
            ? placeholder
            : Image.memory(
                imageBytes,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
    return label == null
        ? thumbnail
        : Tooltip(message: label, child: thumbnail);
  }
}
