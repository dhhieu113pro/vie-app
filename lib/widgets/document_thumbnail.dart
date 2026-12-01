import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

class DocumentThumbnail extends StatelessWidget {
  const DocumentThumbnail({
    super.key,
    required this.bytes,
    required this.width,
    required this.height,
    this.fallback = const SizedBox.shrink(),
  });

  final Uint8List bytes;
  final double width;
  final double height;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.memory(
        bytes,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => Center(child: fallback),
      ),
    ),
  );
}
