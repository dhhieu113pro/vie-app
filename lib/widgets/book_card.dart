import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/data/sample.dart';
import 'package:vieneu_app/theme/app_palette.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

/// Stitch library card: cover with badges/progress plus title and metadata.
class BookCard extends StatelessWidget {
  const BookCard({super.key, required this.book});

  final Book book;

  Color _coverColor(AppPalette p) => switch (book.style) {
        CoverStyle.reading => p.primaryContainer,
        CoverStyle.article => p.surfaceContainerHigh,
        CoverStyle.epub => p.surfaceContainerHigh,
        CoverStyle.practice => p.surfaceContainer,
      };

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final dark = book.style == CoverStyle.article || book.style == CoverStyle.epub;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 4 / 4.6,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _coverColor(p),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: _badge(dark, p)),
                      SizedBox(
                        width: 15,
                        child: Icon(
                          book.favorite ? Icons.star : Icons.more_vert,
                          color: dark ? p.primaryFixed : p.outline,
                          size: 15,
                        ),
                      ),
                    ],
                  ),
                  if (book.centerTag == 'HTML')
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: p.primary.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.description,
                            size: 22, color: p.primaryFixed),
                      ),
                    )
                  else if (book.style == CoverStyle.practice)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                        ),
                        child: Icon(Icons.record_voice_over,
                            size: 20, color: p.secondary),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  _footer(dark, p),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySm.copyWith(
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppType.fontFamily,
              fontSize: 11,
              color: p.inkSoft,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(book.metaIcon, size: 12, color: p.outline),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  book.meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppType.fontFamily,
                    fontSize: 11,
                    color: p.inkSoft,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(bool dark, AppPalette p) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: dark ? p.surface.withValues(alpha: 0.8) : const Color(0x33FFFFFF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (book.style == CoverStyle.reading)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(Icons.circle,
                    size: 5, color: p.onTertiaryContainer),
              ),
            Flexible(
              child: Text(
                book.badge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                fontFamily: AppType.fontFamily,
                fontSize: 10,
                fontWeight: FontWeight.w500,
                  color: dark ? p.ink : Colors.white,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _footer(bool dark, AppPalette p) {
    final label = book.style == CoverStyle.practice
        ? book.centerTag
        : book.duration;
    final color = dark || book.style == CoverStyle.reading
        ? Colors.white
        : p.inkSoft;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (book.progress > 0)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: book.progress,
                    minHeight: 4,
                    backgroundColor: p.primary.withValues(alpha: 0.6),
                    valueColor:
                        AlwaysStoppedAnimation(p.onTertiaryContainer),
                  ),
                ),
                const SizedBox(height: 2),
                Text('20%', style: TextStyle(fontSize: 10, color: color)),
              ],
            ),
          )
        else
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: color),
            ),
          ),
        if (book.style == CoverStyle.reading)
          Text(book.duration, style: TextStyle(fontSize: 10, color: color))
        else if (book.trailingIcon != null)
          Icon(book.trailingIcon, size: 16, color: color)
        else
          Text(
            'New',
            style: AppType.labelSm.copyWith(
              color: p.onTertiaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}
