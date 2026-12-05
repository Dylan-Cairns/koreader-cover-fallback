# Cover Fallback for KOReader

KOReader's stock Cover image plugin writes a screensaver image only when the
current book has an embedded cover. For a book without one it returns early and
leaves the previous book's cover on the screen. Cover Fallback fills that gap:
it draws a typographic jacket for the current book and writes it to the same
screensaver file.

Books that do have a cover are left entirely to the stock plugin; Cover
Fallback never overwrites a real cover. It is useful for generated EPUBs
(reports, notes, clippings) and other books that ship without cover art.

## The jacket

Cream paper, a hairline frame, a serif title, a rule and an author line.
Titles with a useful colon split into a main title and subtitle; a series line
is drawn when the book has series metadata. The layout is rendered at the
current screen size, so there are no image assets and no network access. It
uses EBGaramond when installed, then Noto Serif, then the UI fonts.

## Install

1. Copy `coverfallback.koplugin` into `koreader/plugins/` on the device.
2. Restart KOReader.

The stock Cover image plugin must be enabled and configured normally; Cover
Fallback only supplies the missing cover.

## Settings

There is nothing extra to configure. Cover Fallback follows the stock Cover
image settings:

- `cover_image_enabled`
- `cover_image_path`, or the device default
- `cover_image_format`
- `cover_image_quality`
- `cover_image_grayscale`
- `cover_image_rotate`
- the per-book "exclude cover image" flag

It writes only when the book has no embedded cover and the screensaver folder
exists.

## Compatibility

Tested with KOReader v2026.07.2 on a BOOX Go 6 (Android 11). On that device it
was checked with report EPUBs without covers, a PDF, and across deep sleep and
wake; books with real covers were left alone. The plugin uses KOReader's plugin
and UI APIs rather than platform-specific services, but it has only been tested
there, so re-check it after a KOReader upgrade.

## How it works

`onReaderReady` reads the stock settings, asks
`FileManagerBookInfo:getCoverImage()` whether the book has an embedded cover,
and returns if it does. Otherwise it renders a full-screen 8-bit blitbuffer and
writes it to the configured screensaver path with the configured format,
quality, grayscale and rotation options. `onSetRotationMode` redraws the jacket
when rotation changes and rotation-aware covers are enabled.

## Development

The plugin is pure Lua; no build step or generated assets are needed.

```sh
luacheck .
```

## Licence

No licence file, by the author's choice.
