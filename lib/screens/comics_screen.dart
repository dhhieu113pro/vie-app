import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/comics.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/comics.dart';
import 'package:vie_app/theme/app_palette.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/night_reading.dart';
import 'package:vie_app/widgets/vie_logo.dart';

/// Reads [text] aloud in the player.
typedef ListenToComic = void Function(String title, String text);

/// What every comic screen needs.
typedef _Comics = ({
  ComicsClient client,
  ComicProgress progress,
  AppStrings s,
  ListenToComic? onListen,
});

/// The Comics tab: the sources we offer.
class ComicsScreen extends StatelessWidget {
  const ComicsScreen({
    super.key,
    required this.locale,
    required this.client,
    required this.progress,
    this.onListen,
  });

  final Locale locale;
  final ComicsClient client;
  final ComicProgress progress;
  final ListenToComic? onListen;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(locale);
    final comics = (
      client: client,
      progress: progress,
      s: s,
      onListen: onListen,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: BrandedTitle(s.tabComics, style: AppType.headlineSm),
              ),
              const NightReadingButton(),
            ],
          ),
        ),
        Expanded(
          child: _Loader(
            s: s,
            load: client.sources,
            builder: (context, sources) => ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final source in sources)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      key: ValueKey('comic-source-${source.id}'),
                      minTileHeight: 72,
                      leading: const Icon(Icons.auto_stories_outlined),
                      title: Text(source.name, style: AppType.labelLg),
                      subtitle: source.about.isEmpty
                          ? null
                          : Text(source.about),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          _push(context, _SourceScreen(comics, source)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

void _push(BuildContext context, Widget screen) => unawaited(
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)),
);

/// Loads a list, with a way to try again when that fails.
class _Loader<T> extends StatefulWidget {
  const _Loader({
    super.key,
    required this.s,
    required this.load,
    required this.builder,
  });

  final AppStrings s;
  final Future<List<T>> Function() load;
  final Widget Function(BuildContext, List<T>) builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<List<T>> _items = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final items = snapshot.data;
      if (items != null && items.isNotEmpty) {
        return widget.builder(context, items);
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text(switch (snapshot.error) {
                null => widget.s.comicsEmpty,
                ComicSiteChanged() => widget.s.comicSiteChanged,
                _ => widget.s.comicsFailed,
              }, textAlign: TextAlign.center),
              FilledButton.icon(
                key: const Key('comics-retry'),
                onPressed: () => setState(() {
                  _items = widget.load();
                }),
                icon: const Icon(Icons.refresh),
                label: Text(widget.s.onlineRetry),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SourceScreen extends StatelessWidget {
  const _SourceScreen(this.comics, this.source);

  final _Comics comics;
  final ComicSource source;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(source.name)),
    body: _Loader(
      s: comics.s,
      load: () => comics.client.comics(source),
      builder: (context, list) => GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          mainAxisExtent: 220 + MediaQuery.textScalerOf(context).scale(76),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final comic = list[index];
          return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('comic-${comic.id}'),
              onTap: () => _push(context, _ComicScreen(comics, source, comic)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _Cover(comics, comic)),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          comic.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.labelLg,
                        ),
                        Text(
                          comic.site == null
                              ? comics.s.comicChapters(comic.chapters.length)
                              : comic.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySm,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _Cover extends StatelessWidget {
  const _Cover(this.comics, this.comic);

  final _Comics comics;
  final Comic comic;

  @override
  Widget build(BuildContext context) => switch (comic.cover) {
    final cover? => ExcludeSemantics(
      child: _ComicImage(comics, cover, fit: BoxFit.cover),
    ),
    null => ColoredBox(
      color: AppPalette.of(context).surfaceContainerHigh,
      child: const Icon(Icons.auto_stories_outlined, size: 32),
    ),
  };
}

class _ComicScreen extends StatelessWidget {
  const _ComicScreen(this.comics, this.source, this.comic);

  final _Comics comics;
  final ComicSource source;
  final Comic comic;

  @override
  Widget build(BuildContext context) {
    final s = comics.s;
    final id = '${source.id}/${comic.id}';
    return Scaffold(
      appBar: AppBar(title: Text(comic.title)),
      body: _Loader(
        s: s,
        load: () => comics.client.chapters(comic),
        builder: (context, chapters) => _chapters(id, chapters),
      ),
    );
  }

  Widget _chapters(String id, List<ComicChapter> chapters) {
    final s = comics.s;
    return ListenableBuilder(
      listenable: comics.progress,
      builder: (context, _) {
        void read(int index) => _push(
          context,
          _ReaderScreen(comics, comic.title, chapters, id, index),
        );
        final last = chapters.indexWhere(
          (chapter) => chapter.id == comics.progress.chapterOf(id),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              spacing: 16,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 96,
                    height: 128,
                    child: _Cover(comics, comic),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(comic.title, style: AppType.headlineSm),
                      if (comic.author.isNotEmpty) Text(comic.author),
                      Text(s.comicChapters(chapters.length)),
                    ],
                  ),
                ),
              ],
            ),
            if (comic.about.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(comic.about),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('comic-read'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => read(last < 0 ? 0 : last),
              icon: const Icon(Icons.menu_book),
              label: Text(last < 0 ? s.comicRead : s.comicContinue),
            ),
            const SizedBox(height: 16),
            for (final (index, chapter) in chapters.indexed)
              ListTile(
                key: ValueKey('comic-chapter-${chapter.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(chapter.title),
                subtitle: index == last ? Text(s.comicLastRead) : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => read(index),
              ),
            if (comic.credit.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(comic.credit, style: AppType.bodySm),
              ),
          ],
        );
      },
    );
  }
}

class _ReaderScreen extends StatefulWidget {
  const _ReaderScreen(
    this.comics,
    this.title,
    this.chapters,
    this.id,
    this.index,
  );

  final _Comics comics;
  final String title;
  final List<ComicChapter> chapters;
  final String id;
  final int index;

  @override
  State<_ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<_ReaderScreen> {
  late int _index = widget.index;

  ComicChapter get _chapter => widget.chapters[_index];

  @override
  void initState() {
    super.initState();
    _remember();
  }

  /// After the frame, because the screen below listens to the progress.
  void _remember() => WidgetsBinding.instance.addPostFrameCallback(
    (_) => widget.comics.progress.opened(widget.id, _chapter.id),
  );

  void _next() => setState(() {
    _index++;
    _remember();
  });

  @override
  Widget build(BuildContext context) => NightReadingSurface(
    child: Scaffold(
      appBar: AppBar(
        title: Text(_chapter.title),
        actions: const [NightReadingButton()],
      ),
      body: SafeArea(
        child: _Loader(
          key: ValueKey(_chapter.id),
          s: widget.comics.s,
          load: () => widget.comics.client.pages(_chapter),
          builder: _pages,
        ),
      ),
    ),
  );

  Widget _pages(BuildContext context, List<ComicPage> pages) {
    final s = widget.comics.s;
    final listen = widget.comics.onListen;
    final text = [
      for (final page in pages)
        if (page.text.isNotEmpty) page.text,
    ].join('\n\n');
    return Column(
      children: [
        Expanded(
          child: InteractiveViewer(
            maxScale: 4,
            child: ListView.builder(
              itemCount: pages.length + 1,
              itemBuilder: (context, index) {
                if (index == pages.length) {
                  final last = _index == widget.chapters.length - 1;
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: last
                        ? Text(s.comicEnd, textAlign: TextAlign.center)
                        : FilledButton.icon(
                            key: const Key('comic-next'),
                            onPressed: _next,
                            icon: const Icon(Icons.arrow_forward),
                            label: Text(s.comicNext),
                          ),
                  );
                }
                final page = pages[index];
                return Column(
                  children: [
                    if (page.image case final image?)
                      Semantics(
                        image: true,
                        label: s.comicPage(index + 1, pages.length),
                        child: _ComicImage(
                          widget.comics,
                          image,
                          fit: BoxFit.fitWidth,
                        ),
                      ),
                    if (page.text.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(page.text, style: AppType.bodyLg),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        if (listen != null && text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: OutlinedButton.icon(
              key: const Key('comic-listen'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () =>
                  listen('${widget.title}: ${_chapter.title}', text),
              icon: const Icon(Icons.headphones),
              label: Text(s.comicListen),
            ),
          ),
      ],
    );
  }
}

class _ComicImage extends StatefulWidget {
  const _ComicImage(this.comics, this.uri, {required this.fit});

  final _Comics comics;
  final Uri uri;
  final BoxFit fit;

  @override
  State<_ComicImage> createState() => _ComicImageState();
}

class _ComicImageState extends State<_ComicImage> {
  late Future<File>? _file = _load();

  Future<File>? _load() => widget.uri.isScheme('asset')
      ? null
      : widget.comics.client.picture(widget.uri);

  Widget _placeholder(Widget child) => SizedBox(
    height: 240,
    child: ColoredBox(
      color: AppPalette.of(context).surfaceContainer,
      child: Center(child: child),
    ),
  );

  Widget _failed(BuildContext context, Object _, StackTrace? _) =>
      _placeholder(const Icon(Icons.broken_image_outlined, size: 32));

  @override
  Widget build(BuildContext context) {
    if (_file == null) {
      return Image.asset(
        ComicsClient.assetKey(widget.uri),
        width: double.infinity,
        fit: widget.fit,
        errorBuilder: _failed,
      );
    }
    return LayoutBuilder(
      builder: (context, box) => FutureBuilder(
        future: _file,
        builder: (context, snapshot) {
          if (snapshot.data case final file?) {
            return Image.file(
              file,
              width: double.infinity,
              fit: widget.fit,
              // Pages can be far larger than the screen; 2 leaves room to zoom.
              cacheWidth:
                  (box.maxWidth * MediaQuery.devicePixelRatioOf(context) * 2)
                      .round(),
              errorBuilder: _failed,
            );
          }
          if (!snapshot.hasError) {
            return _placeholder(const CircularProgressIndicator());
          }
          return _placeholder(
            IconButton(
              tooltip: widget.comics.s.onlineRetry,
              icon: const Icon(Icons.refresh, size: 32),
              onPressed: () => setState(() {
                _file = _load();
              }),
            ),
          );
        },
      ),
    );
  }
}
