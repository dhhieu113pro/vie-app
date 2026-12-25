# Comics

The Comics tab shows only what we publish in `assets/comics/`. The app loads
`index.json` from the `main` branch on GitHub, so comics can be added or changed
without an app update. The copy inside the app is used when GitHub cannot be
reached. Build with `--dart-define=VIE_COMICS_URL=https://…/index.json` to use
another list.

Publish only comics that are ours or that we have permission to share.

- `index.json` lists the sources: `id`, `name`, `about` and `url`.
- A source, such as `vie.json`, lists its comics: `id`, `title`, `author`,
  `about`, `cover` and `chapters`, each with `id`, `title` and `url`.
- A chapter, such as `cao-nho/1.json`, lists its pages in reading order: `image`,
  and in `text` the words that are shown below it and read aloud.

Addresses are relative to the file they are in, or start with `https://`. Keep
every `id` once it is published: the reader's place is remembered by it.

## Reading a website

A website that allows it can be read without copying its pages. The file then
says where things are, with CSS selectors. See `peppercarrot.json`:

- `chapters`: `from` is the page with the list, `each` finds the chapter links,
  and `newestFirst` turns the list around.
- `pages`: `each` finds the pictures (`img`) and paragraphs of a chapter. The
  paragraphs can be listened to.
- `credit`: the author and licence, shown with the comic.

For a website with many stories, `comics` is not a list but
`{ "from": …, "each": …, "credit": …, "chapters": { "each": … }, "pages": { "each": … } }`.
Its `each` finds one block per story with its link and cover. The chapter list
is then read from the story's own page, only the first page of it.

Websites that build their pages with JavaScript cannot be read. Links must stay
on the same website and use `https`. When a website changes its pages, correct
the file: no app update is needed.

A comic that should also work before the first connection needs its folder under
`flutter: assets:` in `pubspec.yaml`.
