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
every `id` once it is published: the reader's place is remembered by it. After a
change, the app may show the old version once before it shows the new one.

A comic that should also work before the first connection needs its folder under
`flutter: assets:` in `pubspec.yaml`.
