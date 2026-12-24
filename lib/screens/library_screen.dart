import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/widgets/document_updated_at.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

/// The bookshelf: the app's first screen, backed by the user's documents.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.locale,
    required this.store,
    this.onOpenDocument,
    this.onPlayDocument,
    this.playback,
  });

  final Locale locale;
  final LibraryStore store;
  final ValueChanged<LibraryBook>? onOpenDocument;
  final ValueChanged<LibraryBook>? onPlayDocument;
  final PlaybackController? playback;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  static const _all = 0;
  static const _reading = 1;
  static const _favorites = 2;
  static const _completed = 3;

  String? _category;
  // An index of [LibraryStore.filter].
  int _status = _all;
  String _query = '';
  Timer? _searchDebounce;
  bool _grid = false;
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
          for (final (status, name, label) in [
            (_all, 'all', strings.filterAll),
            (_reading, 'reading', strings.filterReading),
            (_favorites, 'favorites', strings.filterFavorites),
            (_completed, 'completed', strings.filterCompleted),
          ])
            ChoiceChip(
              key: Key('library-$name-filter'),
              showCheckmark: false,
              label: Text(label),
              selected: _status == status,
              onSelected: (_) => setState(() => _status = status),
            ),
          if (options.length > 1 || _category != null)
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
        ],
      ),
    );
  }

  /// One tap back into the last book. While something plays, the mini-player
  /// already does this.
  Widget _continueCard(AppStrings s) {
    final play = widget.onPlayDocument;
    final playback = widget.playback;
    if (play == null || playback == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final book = widget.store.continueReading;
        if (book == null || playback.playbackTitle != null) {
          return const SizedBox.shrink();
        }
        final colors = Theme.of(context).colorScheme;
        final part = _partAt(book);
        return Card(
          key: const Key('library-continue'),
          color: colors.primary,
          margin: const EdgeInsets.only(top: 12),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            textColor: colors.onPrimary,
            iconColor: colors.onPrimary,
            title: Text(s.continueListening),
            subtitle: Text(
              [
                if (book.title.isEmpty) s.untitledDocument else book.title,
                if (part.isNotEmpty) part,
                _percent(book.progress),
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.play_circle_fill, size: 40),
            onTap: playback.isSwitchingEngine ? null : () => play(book),
          ),
        );
      },
    );
  }

  static String _partAt(LibraryBook book) {
    if (book.parts.length < 2) return '';
    final at = book.progress * book.text.length + 0.5;
    return book.parts
        .lastWhere((part) => part.start <= at, orElse: () => book.parts.first)
        .title;
  }

  static String _percent(double progress) =>
      '${(progress.clamp(0, 1) * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final hasFilters = _category != null || _status != _all;
        final groups = <String, List<LibraryBook>>{};
        final candidates = widget.store
            .filter(_status)
            .where((book) => _category == null || _category == book.category);
        for (final book in widget.store.search(
          _query,
          candidates: candidates,
        )) {
          (groups[book.category] ??= []).add(book);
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
                          child: BrandedTitle(
                            s.libraryTitle,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        IconButton(
                          key: const Key('library-layout'),
                          tooltip: _grid ? s.libraryList : s.libraryGrid,
                          onPressed: () => setState(() => _grid = !_grid),
                          icon: Icon(_grid ? Icons.view_list : Icons.grid_view),
                        ),
                        const NightReadingButton(),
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
                          hintText: s.librarySearchLabel,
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
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    if (!hasFilters && _query.isEmpty) _continueCard(s),
                    const SizedBox(height: 4),
                    _filters(s),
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
            if (categories.isEmpty)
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
                              : _status == _favorites
                              ? s.libraryNoFavorites
                              : _status != _all
                              ? s.noMatchingDocuments
                              : s.libraryEmpty,
                          key: const Key('library-empty'),
                          textAlign: TextAlign.center,
                        ),
                        if (hasFilters)
                          TextButton(
                            key: const Key('library-clear-filters'),
                            onPressed: () => setState(() {
                              _category = null;
                              _status = _all;
                            }),
                            child: Text(s.libraryClearFilters),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            for (final category in categories) ...[
              if (categories.length > 1)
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
            // Keeps the last row clear of the add button.
            const SliverToBoxAdapter(child: SizedBox(height: 88)),
          ],
        );
      },
    );
  }

  Widget _group(BuildContext context, List<LibraryBook> books, AppStrings s) {
    final children = SliverChildBuilderDelegate((context, index) {
      final playback = widget.playback;
      if (playback == null) return _document(context, books[index], s);
      return ListenableBuilder(
        key: ValueKey(books[index].id),
        listenable: playback,
        builder: (context, _) => _document(context, books[index], s),
      );
    }, childCount: books.length);
    return _grid
        ? SliverGrid(
            delegate: children,
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 250,
              mainAxisExtent: 108 + MediaQuery.textScalerOf(context).scale(64),
              crossAxisSpacing: 8,
            ),
          )
        : SliverList(delegate: children);
  }

  Widget _cover(BuildContext context, LibraryBook book) {
    final (icon, format) = switch (book.format.toLowerCase()) {
      'pdf' => (Icons.picture_as_pdf_outlined, 'PDF'),
      'txt' => (Icons.text_snippet_outlined, 'TXT'),
      'epub' => (Icons.menu_book_outlined, 'EPUB'),
      _ => (Icons.description_outlined, ''),
    };
    final colors = Theme.of(context).colorScheme;
    final cover = Container(
      width: 44,
      height: 56,
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: colors.onSecondaryContainer),
    );
    return format.isEmpty ? cover : Tooltip(message: format, child: cover);
  }

  Widget _readingState(BuildContext context, LibraryBook book, AppStrings s) {
    if (book.progress <= 0) {
      return DocumentUpdatedAt(date: book.updatedAt, strings: s);
    }
    final theme = Theme.of(context);
    final done = book.progress >= 1;
    return Row(
      children: [
        if (done)
          Icon(Icons.check_circle, size: 16, color: theme.colorScheme.primary)
        else
          Expanded(
            child: LinearProgressIndicator(
              value: book.progress,
              semanticsLabel: s.filterReading,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        const SizedBox(width: 8),
        Text(
          done ? s.filterCompleted : _percent(book.progress),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _document(BuildContext context, LibraryBook book, AppStrings s) {
    final playback = widget.playback;
    final play = widget.onPlayDocument;
    final open = widget.onOpenDocument;
    final theme = Theme.of(context);
    final title = Row(
      children: [
        Flexible(
          child: Text(
            book.title.isEmpty ? s.untitledDocument : book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
        ),
        if (book.favorite) ...[
          const SizedBox(width: 6),
          Icon(
            Icons.favorite,
            key: Key('library-heart-${book.id}'),
            size: 14,
            color: theme.colorScheme.primary,
            semanticLabel: s.filterFavorites,
          ),
        ],
      ],
    );
    final playButton = play == null
        ? null
        : IconButton(
            key: Key('library-play-${book.id}'),
            tooltip: s.playDocument,
            color: theme.colorScheme.primary,
            iconSize: 32,
            onPressed:
                playback?.isSwitchingEngine == true || book.text.trim().isEmpty
                ? null
                : () => play(book),
            icon: const Icon(Icons.play_circle_outline),
          );
    final menu = PopupMenuButton<bool>(
      key: Key('library-actions-${book.id}'),
      onSelected: (favorite) => _run(
        s,
        () => favorite
            ? widget.store.toggleFavorite(book.id)
            : widget.store.remove(book.id),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          key: Key('library-favorite-${book.id}'),
          value: true,
          child: Text(book.favorite ? s.removeFavorite : s.addFavorite),
        ),
        PopupMenuItem(
          key: Key('library-delete-${book.id}'),
          value: false,
          child: Text(s.libraryDelete),
        ),
      ],
    );
    final Widget content;
    if (_grid) {
      content = Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_cover(context, book), const Spacer(), ?playButton, menu],
            ),
            const SizedBox(height: 8),
            title,
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _readingState(context, book, s),
            ),
          ],
        ),
      );
    } else {
      content = Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
        child: Row(
          children: [
            _cover(context, book),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  if (book.author.isNotEmpty)
                    Text(
                      book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 4),
                  _readingState(context, book, s),
                ],
              ),
            ),
            const SizedBox(width: 4),
            ?playButton,
            menu,
          ],
        ),
      );
    }
    return Card(
      key: Key('library-card-${book.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open == null ? null : () => open(book),
        child: content,
      ),
    );
  }

  Future<void> _run(AppStrings s, Future<void> Function() change) async {
    try {
      await change();
    } catch (_) {
      if (mounted) setState(() => _message = s.documentSaveFailed);
    }
  }
}
