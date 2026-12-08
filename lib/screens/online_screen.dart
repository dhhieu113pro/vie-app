import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/data/online.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/online_audio_player.dart';
import 'package:vie_app/services/online_catalog.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

enum _View { loading, error, list, detail }

/// Browses the documents published at termux.io.vn/catalog.json.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({
    super.key,
    required this.locale,
    required this.client,
    required this.store,
    required this.player,
    this.downloadDir,
    this.imageCache,
    this.onMessage,
  });

  final Locale locale;
  final OnlineCatalogClient client;
  final LibraryStore store;
  final OnlineAudioPlayer player;
  final Directory? downloadDir;
  final BaseCacheManager? imageCache;
  final ValueChanged<String>? onMessage;

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  _View _view = _View.loading;
  OnlineCatalog _catalog = const OnlineCatalog(version: 1, documents: []);
  OnlineDocument? _selected;
  String _error = '';
  bool _grid = true;
  bool _busy = false;

  Directory get _root => widget.downloadDir ?? Directory.systemTemp;

  Directory _audioDir(String id) => Directory('${_root.path}/online_audio/$id');

  bool _isDownloaded(OnlineDocument document) => widget.store.books.any(
        (book) => book.sourcePath == _audioDir(document.id).path,
      );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _view = _View.loading);
    try {
      final catalog = await widget.client.fetch();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _view = _View.list;
      });
    } on OnlineCatalogException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _view = _View.error;
      });
    }
  }

  void _open(OnlineDocument document) {
    setState(() {
      _selected = document;
      _view = _View.detail;
    });
  }

  Future<void> _play(OnlineDocument document) async {
    final dir = _audioDir(document.id);
    final urls = document.audioUrls;
    final local = <String>[];
    for (var i = 0; i < urls.length; i++) {
      final file = File('${dir.path}/${_name(i)}.mp3');
      if (!await file.exists()) break;
      local.add(file.path);
    }
    await widget.player.playUrls(
      local.length == urls.length && local.isNotEmpty ? local : urls,
    );
  }

  Future<void> _download(OnlineDocument document) async {
    if (_busy || _isDownloaded(document)) return;
    final s = AppStrings(widget.locale);
    setState(() => _busy = true);
    try {
      final dir = _audioDir(document.id);
      await dir.create(recursive: true);
      final urls = document.audioUrls;
      for (var i = 0; i < urls.length; i++) {
        if (urls[i].isEmpty) continue;
        final bytes = await widget.client.download(urls[i]);
        await File('${dir.path}/${_name(i)}.mp3').writeAsBytes(bytes);
      }
      await File('${dir.path}/${document.id}.txt').writeAsString(document.text);
      if (!_isDownloaded(document)) {
        await widget.store.add(
          LibraryBook(
            id: '',
            title: document.title,
            author: document.author,
            format: 'txt',
            sourcePath: dir.path,
            text: document.text,
            addedAt: DateTime.now(),
          ),
        );
      }
      if (mounted) widget.onMessage?.call('${document.title} · ${s.onlineDownloaded}');
    } on Object catch (_) {
      if (mounted) widget.onMessage?.call(s.onlineDownloadFailed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _selected = document;
          _view = _View.detail;
        });
      }
    }
  }

  static String _name(int index) => index.toString().padLeft(3, '0');

  Widget _thumbnail(String url, {double height = 120}) => SizedBox(
    height: height,
    width: double.infinity,
    child: url.isEmpty
        ? _imagePlaceholder(context, Icons.article_outlined)
        : _CachedCommunityImage(
            key: ValueKey(url),
            url: url,
            cache: widget.imageCache ?? DefaultCacheManager(),
          ),
  );

  Widget _card(OnlineDocument document, AppStrings s) {
    final downloaded = _isDownloaded(document);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('online-card-${document.id}'),
        onTap: () => _open(document),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _thumbnail(document.cover),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    document.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.labelLg,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      document.author,
                      document.date,
                      '${document.sections.length} ${s.onlineSections}',
                      if (downloaded) s.onlineDownloaded,
                    ].where((part) => part.isNotEmpty).join(' · '),
                    maxLines: 2,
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
  }

  Widget _list(AppStrings s) {
    final documents = _catalog.documents;
    if (documents.isEmpty) {
      return Center(child: Text(s.onlineEmpty));
    }
    if (_grid) {
      return GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 280,
          mainAxisExtent: 160 + MediaQuery.textScalerOf(context).scale(80),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: documents.length,
        itemBuilder: (_, index) => _card(documents[index], s),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: documents.length,
      itemBuilder: (_, index) => _card(documents[index], s),
    );
  }

  Widget _detail(OnlineDocument document, AppStrings s) {
    final sentences = document.sections
        .expand((section) => section.sentences)
        .toList();
    final offsets = <int>[];
    var running = 0;
    for (final section in document.sections) {
      offsets.add(running);
      running += section.sentences.length;
    }
    final hasAudio = document.audioUrls.any((url) => url.isNotEmpty);
    final index = widget.player.index;
    final sectionIndex = offsets.lastWhere(
      (offset) => offset <= index,
      orElse: () => 0,
    );
    final sectionNumber = offsets.indexOf(sectionIndex);
    final image = sectionNumber >= 0 &&
            sectionNumber < document.sections.length
        ? document.sections[sectionNumber].image
        : '';
    return ListenableBuilder(
      listenable: widget.player,
      builder: (context, _) => Column(
        children: [
          _thumbnail(document.cover, height: 150),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(document.title, style: AppType.headlineSm),
          ),
          if (document.author.isNotEmpty || document.date.isNotEmpty)
            Text(
              [document.author, document.date]
                  .where((part) => part.isNotEmpty)
                  .join(' · '),
              style: AppType.bodySm,
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (var i = 0; i < document.sections.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ActionChip(
                      label: Text('${i + 1}'),
                      onPressed: () => widget.player.playAt(offsets[i]),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: sentences.length,
              itemBuilder: (_, sentenceIndex) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  sentences[sentenceIndex].text,
                  style: AppType.bodyMd.copyWith(
                    color: sentenceIndex == index
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    fontWeight: sentenceIndex == index
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ),
          if (widget.player.hasAudio)
            ListTile(
              leading: SizedBox(
                width: 48,
                height: 48,
                child: _thumbnail(image, height: 48),
              ),
              title: Text(index < sentences.length ? sentences[index].text : ''),
              subtitle: Text('${index + 1} / ${sentences.length}'),
            ),
          if (!hasAudio) Padding(
            padding: const EdgeInsets.all(12),
            child: Text(s.onlineNoAudio),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: [
                if (hasAudio)
                  IconButton(
                    key: const Key('online-play'),
                    tooltip: widget.player.playing ? s.pauseDocument : s.playDocument,
                    icon: Icon(widget.player.playing
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_fill),
                    onPressed: () async {
                      if (widget.player.playing) {
                        await widget.player.pause();
                      } else if (widget.player.hasAudio) {
                        await widget.player.resume();
                      } else {
                        await _play(document);
                      }
                    },
                  ),
                if (hasAudio)
                  IconButton(
                    key: const Key('online-next'),
                    tooltip: s.onlineNext,
                    icon: const Icon(Icons.skip_next),
                    onPressed: () => widget.player.next(),
                  ),
                const Spacer(),
                OutlinedButton.icon(
                  key: const Key('online-download'),
                  onPressed: _busy || _isDownloaded(document)
                      ? null
                      : () => _download(document),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(_isDownloaded(document)
                      ? s.onlineDownloaded
                      : s.onlineDownload),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(
            children: [
              if (_view == _View.detail)
                IconButton(
                  key: const Key('online-back'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() {
                    _view = _View.list;
                    _selected = null;
                  }),
                ),
              Expanded(
                child: BrandedTitle(
                  _view == _View.detail ? _selected!.title : s.tabSearch,
                  style: AppType.headlineSm,
                ),
              ),
              if (_view == _View.list)
                IconButton(
                  key: const Key('online-layout-toggle'),
                  tooltip: _grid ? s.onlineList : s.onlineGrid,
                  icon: Icon(_grid ? Icons.view_list : Icons.grid_view),
                  onPressed: () => setState(() => _grid = !_grid),
                ),
              const NightReadingButton(),
            ],
          ),
        ),
        Expanded(
          child: switch (_view) {
            _View.loading => const Center(child: CircularProgressIndicator()),
            _View.error => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(s.onlineLoadFailed),
                    Text(_error, style: AppType.bodySm),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      key: const Key('online-retry'),
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: Text(s.onlineRetry),
                    ),
                  ],
                ),
              ),
            _View.list => _list(s),
            _View.detail => _detail(_selected!, s),
          },
        ),
      ],
    );
  }
}


Widget _imagePlaceholder(BuildContext context, IconData icon) => ColoredBox(
  color: Theme.of(context).colorScheme.surfaceContainerHighest,
  child: Icon(icon, size: 32),
);

class _CachedCommunityImage extends StatefulWidget {
  const _CachedCommunityImage({
    super.key,
    required this.url,
    required this.cache,
  });

  final String url;
  final BaseCacheManager cache;

  @override
  State<_CachedCommunityImage> createState() => _CachedCommunityImageState();
}

class _CachedCommunityImageState extends State<_CachedCommunityImage> {
  late final _files = widget.cache.getFileStream(widget.url);

  @override
  Widget build(BuildContext context) => StreamBuilder<FileResponse>(
    stream: _files,
    builder: (context, snapshot) {
      if (snapshot.data case final FileInfo entry) {
        return Image.file(
          entry.file,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              _imagePlaceholder(context, Icons.broken_image_outlined),
        );
      }
      return _imagePlaceholder(
        context,
        snapshot.hasError ? Icons.broken_image_outlined : Icons.article_outlined,
      );
    },
  );
}
