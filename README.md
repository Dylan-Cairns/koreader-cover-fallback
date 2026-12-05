# Cover Fallback for KOReader

KOReader's stock Cover image plugin writes a screensaver image only when the
current book has a cover image. For a book without one it returns early and
leaves the previous book's cover on the screen. Cover Fallback fills that gap:
it draws a typographic jacket for the current book and writes it to the same
screensaver file.

Books that do have a cover are left entirely to the stock plugin; Cover
Fallback never overwrites a real cover. It is useful for any book that does not
include a cover image.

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

It writes only when the book has no cover image and the screensaver folder
exists.

## Compatibility

Tested with KOReader v2026.07.2 on a BOOX Go 6 (Android 11). On that device it
was checked with books that have no cover image (including a PDF) and across
deep sleep and wake; books with real covers were left alone. The plugin uses KOReader's plugin
and UI APIs rather than platform-specific services, but it has only been tested
there, so re-check it after a KOReader upgrade.

## How it works

`onReaderReady` reads the stock settings, asks
`FileManagerBookInfo:getCoverImage()` whether the book has a cover image,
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

Copyright (C) 2026 Dylan Cairns.

This plugin is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version.

It is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR
A PARTICULAR PURPOSE. See [LICENSE](LICENSE) for the full text.
