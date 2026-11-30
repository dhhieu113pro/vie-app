import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/data/library.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/library_store.dart';
import 'package:vieneu_app/services/playback.dart';
import 'package:vieneu_app/widgets/document_audio_status.dart';
import 'package:vieneu_app/widgets/document_updated_at.dart';

/// Stitch audiobook library backed by the user's persisted documents.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.locale,
    required this.store,
    this.onOpenDocument,
    this.onOpenRecentDocument,
    this.onPlayDocument,
    this.playback,
    this.onOpenHistory,
  });

  final Locale locale;
  final LibraryStore store;
  final ValueChanged<LibraryBook>? onOpenDocument;
  final ValueChanged<LibraryBook>? onOpenRecentDocument;
  final ValueChanged<LibraryBook>? onPlayDocument;
  final PlaybackController? playback;
  final VoidCallback? onOpenHistory;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String? _category;
  bool _favoritesOnly = false;
  String _query = '';
  Timer? _searchDebounce;
  bool _grid = true;
  final TextEditingController _search = TextEditingController();
  String _message = '';

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _scheduleSearch(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      _applySearch(query);
    } else if (query != _query) {
      _searchDebounce = Timer(
        const Duration(milliseconds: 300),
        () => _applySearch(query),
      );
    }
  }

  void _applySearch(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    if (_query != query) setState(() => _query = query);
  }

  String _categoryLabel(AppStrings strings, String category) =>
      category.isEmpty ? strings.generalCategory : category;

  Widget _filters(AppStrings strings) {
    final options = {
      for (final book in widget.store.books) book.category,
      if (_category case final category?) category,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          PopupMenuButton<({String? category})>(
            key: const Key('library-category-filter'),
            tooltip: strings.libraryFilterByCategory,
            initialValue: (category: _category),
            onSelected: (option) => setState(() => _category = option.category),
            itemBuilder: (_) => [
              PopupMenuItem(
                key: const Key('library-category-all'),
                value: (category: null),
                child: Text(strings.libraryAllCategories),
              ),
              for (final category in options)
                PopupMenuItem(
                  key: Key('library-category-option-$category'),
                  value: (category: category),
                  child: Text(_categoryLabel(strings, category)),
                ),
            ],
            child: Chip(
              avatar: const Icon(Icons.folder_outlined, size: 18),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 128),
                child: Text(
                  _category == null
                      ? strings.libraryAllCategories
                      : _categoryLabel(strings, _category!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          FilterChip(
            key: const Key('library-favorites-filter'),
            avatar: const Icon(Icons.star_border, size: 18),
            label: Text(strings.filterFavorites),
            selected: _favoritesOnly,
            onSelected: (value) => setState(() => _favoritesOnly = value),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    final searchPage = widget.onOpenHistory != null;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final waitingForQuery = searchPage && _query.isEmpty;
        final recent = waitingForQuery
            ? widget.store.recent.take(5).toList()
            : const <LibraryBook>[];
        final hasFilters = _category != null || _favoritesOnly;
        final groups = <String, List<LibraryBook>>{};
        if (!waitingForQuery) {
          final candidates = widget.store.books.where(
            (book) =>
                (_category == null || _category == book.category) &&
                (!_favoritesOnly || book.favorite),
          );
          for (final book in widget.store.search(
            _query,
            candidates: candidates,
          )) {
            (groups[book.category] ??= []).add(book);
          }
        }
        final categories = groups.keys.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            searchPage ? s.searchTitle : s.libraryTitle,
                            style: Theme.of(context).textTheme.headlineSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (searchPage)
                          IconButton(
                            key: const Key('history-open'),
                            onPressed: widget.onOpenHistory,
                            tooltip: s.readingHistoryTitle,
                            icon: const Icon(Icons.history),
                          )
                        else
                          IconButton(
                            key: const Key('library-layout'),
                            tooltip: _grid ? s.libraryList : s.libraryGrid,
                            onPressed: () => setState(() => _grid = !_grid),
                            icon: Icon(
                              _grid ? Icons.view_list : Icons.grid_view,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      label: s.librarySearchLabel,
                      child: TextField(
                        key: const Key('library-search-field'),
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        onChanged: _scheduleSearch,
                        onSubmitted: _applySearch,
                        decoration: InputDecoration(
                          labelText: s.librarySearchLabel,
                          hintText: s.librarySearchHint,
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _search,
                            builder: (context, value, _) => value.text.isEmpty
                                ? const SizedBox.shrink()
                                : IconButton(
                                    key: const Key('library-clear-search'),
                                    tooltip: s.libraryClearSearch,
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _search.clear();
                                      _applySearch('');
                                    },
                                  ),
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                    if (!searchPage) _filters(s),
                    if (_message.isNotEmpty)
                      Text(
                        _message,
                        key: const Key('library-action-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (waitingForQuery) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    s.libraryRecentDocuments,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: recent.isEmpty
                    ? SliverToBoxAdapter(child: Text(s.noRecentDocuments))
                    : _group(context, recent, s),
              ),
            ] else if (categories.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _query.isNotEmpty || _category != null
                              ? s.noMatchingDocuments
                              : _favoritesOnly
                              ? s.libraryNoFavorites
                              : s.libraryEmpty,
                          key: const Key('library-empty'),
                          textAlign: TextAlign.center,
                        ),
                        if (hasFilters)
                          TextButton(
                            key: const Key('library-clear-filters'),
                            onPressed: () => setState(() {
                              _category = null;
                              _favoritesOnly = false;
                            }),
                            child: Text(s.libraryClearFilters),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            for (final category in categories) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Text(
                    _categoryLabel(s, category),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: _group(context, groups[category]!, s),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        );
      },
    );
  }

  Widget _group(BuildContext context, List<LibraryBook> books, AppStrings s) {
    final children = SliverChildBuilderDelegate((context, index) {
      final book = books[index];
      final playback = widget.playback;
      if (playback == null) return _document(context, book, s);
      return ListenableBuilder(
        key: ValueKey(book.id),
        listenable: playback,
        builder: (context, _) => _document(context, book, s),
      );
    }, childCount: books.length);
    return _grid
        ? SliverGrid(
            delegate: children,
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 250,
              mainAxisExtent: 128 + MediaQuery.textScalerOf(context).scale(72),
              crossAxisSpacing: 8,
            ),
          )
        : SliverList(delegate: children);
  }

  Widget _document(BuildContext context, LibraryBook book, AppStrings s) {
    final playback = widget.playback;
    final play = widget.onPlayDocument;
    final open = _query.isEmpty && widget.onOpenHistory != null
        ? widget.onOpenRecentDocument ?? widget.onOpenDocument
        : widget.onOpenDocument;
    final title = book.title.isEmpty ? s.untitledDocument : book.title;
    final position = playback?.position;
    final duration = playback?.duration;
    final progress =
        playback?.title == book.title &&
            playback?.text == book.text &&
            position != null &&
            duration != null &&
            duration > Duration.zero
        ? position.inMicroseconds / duration.inMicroseconds
        : book.progress;
    final metadata = Row(
      children: [
        Flexible(
          child: DocumentUpdatedAt(date: book.updatedAt, strings: s),
        ),
        const SizedBox(width: 6),
        DocumentAudioStatus(document: book, playback: playback, strings: s),
        if (progress > 0) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${(progress.clamp(0, 1) * 100).round()}%',
              maxLines: 1,
            ),
          ),
        ],
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (play != null)
          IconButton(
            key: Key('library-play-${book.id}'),
            tooltip: s.playDocument,
            onPressed:
                playback?.isSwitchingEngine == true || book.text.trim().isEmpty
                ? null
                : () => play(book),
            icon: const Icon(Icons.play_circle_outline),
          ),
        PopupMenuButton<bool>(
          key: Key('library-actions-${book.id}'),
          onSelected: (favorite) async {
            try {
              if (favorite) {
                await widget.store.toggleFavorite(book.id);
              } else {
                await widget.store.remove(book.id);
              }
            } catch (_) {
              if (mounted) setState(() => _message = s.documentSaveFailed);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              key: Key('library-favorite-${book.id}'),
              value: true,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(book.favorite ? Icons.star : Icons.star_border),
                title: Text(s.filterFavorites),
              ),
            ),
            PopupMenuItem(
              key: Key('library-delete-${book.id}'),
              value: false,
              child: Text(s.libraryDelete),
            ),
          ],
        ),
      ],
    );
    final key = Key('library-card-${book.id}');
    if (!_grid) {
      return Column(
        key: key,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.only(left: 4),
            leading: const Icon(Icons.description_outlined),
            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: open == null ? null : () => open(book),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (book.author.isNotEmpty)
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                metadata,
              ],
            ),
            trailing: actions,
          ),
          const Divider(height: 1, indent: 44),
        ],
      );
    }
    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open == null ? null : () => open(book),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.description_outlined, size: 20),
              const SizedBox(height: 6),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              metadata,
              const Spacer(),
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          ),
        ),
      ),
    );
  }
}
