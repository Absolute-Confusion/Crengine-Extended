# Changelog

Changes of Crengine-Extended compared with upstream
[KOReader crengine](https://github.com/koreader/crengine). Each version is
compared with the crengine of its KOReader release, file by file (`git diff`
of the crengine sources), not from memory.

## koreader-2026.07.1-extended (2026-10-07)

For KOReader 2026.07.1 (and 2026.07.2, which uses the same crengine). Based on
crengine `b32a88ffbbf505cf2ea5208c1a49002d70d3609f` (2026-07-02): 14 crengine
source files changed, 1,504 lines added and 72 removed. On the KOReader side,
no KOReader file is changed: the project adds one plugin, Advanced Typography
Settings (version `2026.07.1-extended`).

### Added: settings per font category

Text is grouped into 9 categories by its CSS generic font family:
Unclassified (see below), serif, sans-serif, cursive, fantasy, monospace,
emoji, fangsong and math. Each category now has its own font weight, slant
type and decoration weight, independent of the other categories. Its font face
was already settable per category.

New document properties (`crengine/include/lvdocviewprops.h`), applied by
`LVDocView::propsApply()` (`lvdocview.cpp`), each change rerendering the
document:

| Setting | Unclassified | Other categories (`<c>` = serif, sans-serif, cursive, fantasy, monospace, emoji, fangsong, math) | Values |
|---|---|---|---|
| Font weight | `font.face.base.weight` (existing) | `crengine.generic.<c>.font.weight` | 1 to 1000 (default 400) |
| Slant type | `font.italic.style.default` | `crengine.generic.<c>.font.italic.style` | `Italic`, `Oblique`, `synthetic*` (default `Italic`) |
| Decoration weight | `font.face.decoration.weight` | `crengine.generic.<c>.font.decoration.weight` | 50 to 500, in % (default 100) |

- Getters and setters per category in `lvrend.cpp` / `lvrend.h`:
  `LVRendSet/GetGenericFontWeight()`, `LVRendSet/GetGenericItalicStyle()`,
  `LVRendSet/GetGenericDecorationWeight()`, `LVRendSet/GetBaseDecorationWeight()`,
  `LVRendSet/GetBaseItalicStyle()`, and per text family:
  `LVRendGetWeightForFont()`, `LVRendGetItalicStyleForFont()`,
  `LVRendGetDecorationWeightForFont()`, `LVRendGetSlantTypeForFont()`.
  Values are clamped (weight 1 to 1000, decoration weight 50 to 500).
- All these settings are part of the rendering settings hash
  (`calcGlobalSettingsHash()`, `lvtinydom.cpp`), so cached renderings are
  redone when one changes.

### Added: Unclassified category

- New font family value `css_ff_unclassified`, added last to
  `css_font_family_t` (`cssdef.h`) so the existing values don't change.
- Text with no generic family is now Unclassified instead of sans-serif:
  - text with no `font-family` at all (the document root's default,
    `ldomDocument::setRenderProps()`, and `DEFAULT_FONT_FAMILY` in
    `lvdocview.cpp`);
  - a `font-family` naming only specific fonts (eg. `font-family: 'Georgia'`):
    it no longer inherits its parent's category (`lvstsheet.cpp`);
  - `font-family: initial` (`lvstsheet.cpp`).
- Unclassified text uses the main font and the Unclassified settings, so
  changing sans-serif settings no longer changes it.
- The rendering settings hash gets a constant bump, so documents cached
  before this change are rerendered once with the new classification.

### Added: slant type (italic, oblique or synthetic)

Italic text of each category can use the family's italic faces, its oblique
faces, or upright faces slanted by crengine (`synthetic*`).

- **Face classification, as fontconfig's `fc-query`.** Every installed face
  gets a slant value, `LVFONT_SLANT_ROMAN` (0), `LVFONT_SLANT_ITALIC` (100) or
  `LVFONT_SLANT_OBLIQUE` (110) (`lvfntman.h`), computed by the new
  `LVFontGetFcSlant()` (`lvfntman.cpp`) the way fontconfig does it: the style
  names of the font's name table are checked in fontconfig's order (name IDs
  22, 17, then 2; Windows, Unicode, Mac, then ISO platforms; English names
  first), and the first containing "italic" or "kursiv" (italic) or "oblique"
  (oblique) decides; otherwise FreeType's italic flag. This works without
  fontconfig, which KOReader doesn't use. (Checked against `fc-query` on
  17,294 font faces: no difference.)
- **Selection** (`LVFontSelector::matchBySlantType()`, `lvfntman.cpp`): for
  italic text in installed fonts, the slant type picks the kind of face for
  the whole family, before the weight is chosen:
  - `Italic`: italic faces (or an `ital` variation axis); if the family has
    none, its oblique faces; if none either, upright faces with synthetic
    italic.
  - `Oblique`: oblique faces (or a `slnt` variation axis); if none, italic
    faces; then synthetic.
  - `synthetic*`: upright faces with synthetic italic (slanted faces only if
    the family has no upright face).

  All weights of a category's italic text thus use the same kind of face.
  Missing weights are synthesized from the chosen kind.
- **Embedded fonts** (from a book's `@font-face`) keep crengine's behaviour:
  they're tried first, and the slant type applies only to installed fonts.
- **Glyph fallback**: characters taken from the fallback fonts follow the slant
  type of the text's category (`GetFallbackFont()` gets the text's family).

### Added: width and spacing family grouping

Installed font families that mix widths or spacings are split into separate
families, as crengine-ng does, but only when they mix them
(`LVFontRegistry::registerInstalledFace()`, `lvfntman.cpp`):

- Width and spacing of each face are computed like fontconfig's `FC_WIDTH`
  (from the OS/2 `usWidthClass`, `LVFontGetFcWidth()`) and `FC_SPACING` (from
  the glyph advances, `LVFontGetFcSpacing()`), read without fontconfig.
  Variable-width fonts count as normal width.
- Within a family (FreeType's family name), a face gets a width word
  (`Ultra-Condensed` … `Ultra-Expanded`) only if the family has faces of
  several widths, and a spacing word (`Proportional`, `Duospace`, `Monospace`,
  `Charcell`) only if it has faces of several spacings, in that order. For
  example "Iosevka Slab" and "Iosevka Slab Expanded", or "CMU Typewriter Text
  Monospace" and "CMU Typewriter Text Proportional". Families of a single width
  and spacing keep their name.
- The names this replaces (crengine's former names, such as
  "DejaVu Sans Condensed", and family names no family has anymore) still find
  a font, the most regular one of the group, when a book asks for them; they
  aren't listed (`findFamily()`).
- Duplicate installed faces are detected with a hash table instead of a scan.

### Added: installed fonts cache

Startup registers installed fonts without opening their files, from a cache
(`lvfntman.cpp`):

- `cache/fontlist/crengine_fonts.dat`, next to KOReader's own font list cache
  (in crengine's document cache directory when it isn't named `cr3cache`). The
  new `ldomDocCache::getCacheDir()` (`lvtinydom.cpp`) gives that directory.
- A plain text file: a header (`crengine-extended fonts cache`, format version,
  numbers of files and faces), then per font file its path, size and
  modification time, and per face everything registration found (slant,
  width, spacing, names, variation axes...). Files that couldn't be registered
  are remembered too.
- A file whose size and modification time are unchanged is registered from the
  cache; a font file is only opened when a font is used. Added, changed and
  removed files are detected.
- Read at the first font registration; written by
  `RegularizeRegisteredFontsWeights()` (called once all fonts are registered),
  only if something changed, through a temporary file and a rename. An invalid
  cache is rebuilt.
- `FONTS_CACHE_VERSION` is to be increased whenever what is cached, or how it
  is computed, changes: existing caches are then rebuilt once.

### Changed: text decorations

- **Several decorations at once.** `text-decoration` values are now bit flags
  (`css_text_decoration_t`, `cssdef.h`: underline 2, overline 4, line-through
  8, blink 16), and the CSS parser reads several values
  (`text-decoration: underline line-through`) (`lvstsheet.cpp`).
- A decoration declared on an element adds to those of its ancestors, and
  `text-decoration: none` removes them (`renderFinalBlock()`, `lvrend.cpp`).
- **Decoration weight.** The thickness of underlines, overlines and
  line-throughs is scaled by the decoration weight of the decorated text's own
  category (50 % to 500 %, at least 1 pixel), in all 3 font
  drawing paths of `lvfntman.cpp`. The weight is stored per text fragment
  (`decoration_weight`, `lvtextfm.h` / `lvtextfm.cpp`) and passed to drawing in
  the flags (`LFNT_DRAW_DECORATION_WEIGHT_MASK`).
- When drawing, a decoration is joined with the previous word's only if both
  have the same decorations and weight (`LFormattedText::Draw()`).

### Changed: font weight

- The weight setting applying to a text is its category's
  (`getFont()`, `lvrend.cpp`): the existing base weight now applies to
  Unclassified text only.
- The base weight setting is no longer limited to upstream's 16 values
  (`propsUpdateDefaults()`, `lvdocview.cpp`).
- The document's default font object is created at weight 400
  (`LVDocView::setRenderProps()`); weights are applied per category.

### Changed: font identity (live changes)

So that changing a setting shows at once, also when a book is rerendered
partially:

- Font instances are cached per category and slant type: the instance key
  includes the requested family and slant type (`LVFontInstanceKey`), and a
  font reports the category it was requested for (`getFontFamily()`).
- A font's face slant (`getFaceSlant()`, `lvfntman.h`) is part of its identity
  (`calcHash()`, `lvstyles.cpp`, and `operator==`, `lvfntman.cpp`), so italic
  and oblique fonts are never confused by the document's font cache.

### Added: Advanced Typography Settings plugin (KOReader)

`advancedtypography.koplugin`: a menu for all of the above, in the reader's
document (typeset) menu, right after KOReader's "Typography rules".

- For each of the 9 categories (1. Default (unclassified) … 9. Math):
  - **Font Face**: a searchable list of crengine's fonts, or "(Use main font)".
  - **Font Weight**: 100 to 1000, by 25.
  - **Slant Type**: Italic, Oblique or synthetic\*. A kind the category's font
    doesn't have is greyed out, and if the current one isn't available it is
    switched to the font's other kind (Italic ↔ Oblique), or to synthetic\* if
    it has neither (since 2026-11-17; before, always synthetic\*). The font kinds come from crengine's own
    classification, read from its font cache (`slantinfo.lua`).
  - **Decoration Weight**: 50 % to 500 %, by 25.
- **Font cache**: size, date and number of fonts of the cache, with Clear and
  Rebuild.
- All settings, font faces included, are global (the same for all books):
  KOReader's per-book font choices are ignored and no longer saved, and fonts
  picked in KOReader's own font menus become the global ones. Grouped family
  names (eg. "Iosevka Slab Expanded") are accepted there.
- Changes apply at once. Settings are kept in memory and written to disk with
  KOReader's own saving (closing a book, suspend, exit), never on each change.
  Settings are also flushed before KOReader exits.
- KOReader's own font weight slider is hidden (the per-category weights
  replace it).

### Added: release packages

- A Linux AppImage of KOReader with Crengine-Extended, built in KOReader's
  AppImage container.
- Android APKs of **KOReader Extended**: a separate app (its own app ID,
  `io.github.absoluteconfusion.koreader`, and name) that installs next to the
  official KOReader, with KOReader's in-app updater off. Built by
  `android/build_apk.sh` in KOReader's Android container, with a Gradle init
  script (`android/init.gradle`): no KOReader file is changed.

### Added (2026-10-08)

- Plugin: **No document cache**, the menu's last entry (off by default). When
  on, crengine keeps no cache file of opened books (`cache/cr3cache`): turning
  it on deletes the existing ones, and opening or closing a book writes none.
  Books are laid out again at each opening (slower for large books), and a
  setting change lays out the whole book. The font cache is kept. A new test,
  suite 14, checks it. No crengine change.

### Fixed (2026-10-08)

- Android: opening a book failed with "No reader engine for this file or
  invalid file." The plugin classified fonts itself by calling FreeType and
  HarfBuzz functions directly, which KOReader's Android build doesn't provide.
  It now reads crengine's classification from crengine's font cache, with no
  direct library calls (a new test, suite 13, checks this). The Android APK of
  this version was rebuilt.

### Added (2026-10-14)

- Plugin: the Font Face list tags monospace fonts with "ᴹ", as KOReader's own
  font menu does (same rule: crengine's monospace family). Only the fonts on
  the page shown are looked up, so the list opens as fast with many fonts.

### Fixed (2026-10-14)

- Plugin: applying a category's Font Weight, Slant Type or Decoration Weight
  closed the whole menu. It now returns to the category's menu, showing the
  new value, as Font Face already did (test suite 10 checks all 9 categories).
- Plugin: opening a PDF or DjVu logged an error (KOReader ignored it, and the
  document opened normally): the plugin tried to apply its settings, which
  only crengine has. It now leaves documents crengine doesn't render alone.
- Plugin: while searching the Font Face list with the on-screen keyboard
  (Android, Kobo, Kindle and other touch devices), tapping a font or Back did
  nothing until the keyboard was closed. It now works, and closes the keyboard
  with the list.

### Fixed (2026-11-07)

- crengine: a link to a heading of the same Markdown document
  (`[Principles](#5-principles)`) led nowhere. crengine converts Markdown with
  md4c, which writes headings without an id, so the link had no target (in this
  project's `DESIGN.md`, 0 of its 18 internal links worked). The Markdown
  importer (`crengine/src/mdfmt.cpp`) now gives each heading, before the HTML is
  read, the id GitHub and GitLab give it: its text lowercased, keeping letters,
  combining marks, digits, `_` and `-` (Unicode's word characters, through
  utf8proc), each space a hyphen; a repeated id numbered (`-1`, `-2`...);
  written as md4c writes a link's target (bytes other than ASCII as `%XX`), so
  a link to it is the same string. A heading written in HTML keeps its own id;
  other formats are unchanged. Adapted from crengine-ng-extended's fix (KOReader's
  crengine has the same Markdown importer, taken from crengine-ng).
- crengine: the book cache's format version is now `3.05.80e` (upstream's
  `3.05.80k`, with `e`), so the books cached before are laid out again once
  (their Markdown headings had no ids), and Crengine-Extended and an unmodified
  crengine (eg. the official KOReader, which shares the `koreader` folder on
  Android) never use each other's cache files.
- A new test, suite 15, checks both: 14 kinds of heading, a tap on each link,
  every internal link of `DESIGN.md`, the cache version and that a cache with
  an unmodified crengine's version isn't used. 7 of its 10 checks fail without
  the change.
- Commit 1 is now 14 files, 1,400 lines added and 72 removed; the patch files
  are regenerated. The AppImage and the APK are rebuilt from source.

### Added (2026-11-09)

- Plugin: **Saving settings**, the menu's last entry: when KOReader writes its
  settings file (`settings.reader.lua`, all its settings), besides at exit,
  which always writes. *Save when opening or closing a book* and *Save when
  suspending* (also Android going to the background), both on by default as
  in KOReader: off, that write is skipped and the settings are written at the
  next moment that is on, or at exit; each book's own file (position,
  highlights, bookmarks) is still written. *Autosave*: off, or every 5, 15,
  30, 60 minutes, 2 or 4 hours (KOReader's own setting, whose menu stops at an
  hour). KOReader's "Save book metadata" action still writes. A crash, or
  Android closing KOReader in the background, loses settings not yet written.
  No crengine change.
- A new test, suite 16, checks each moment on and off; with the plugin's
  skipping disabled, its 3 "off" checks fail.
- Plugin: **Extra font folders**, after Font cache: folders whose fonts crengine
  also uses for books, besides KOReader's own font folders, each with or
  without its subfolders. Added with KOReader's folder chooser (a folder
  KOReader already reads, or one already listed, isn't added); each change
  takes effect when KOReader restarts. The fonts are registered like any other
  (KOReader's and the plugin's font menus, slant greying, the font cache), also
  when KOReader opens a book at startup. Removing a folder, or leaving out its
  subfolders, deletes the font cache (as Rebuild does): it keeps a record of
  every font file still on disk, and the plugin reads it, so it's rebuilt with
  only the fonts crengine has. No crengine change.
- A new test, suite 17, with a new test font (FolderTest, in
  `tests/fonts-extra/`); with the plugin's loading of the folders disabled, 12
  of its checks fail, and without the cache deleted on removal, 4.

### Fixed (2026-11-09)

- Plugin: slant greying could count fonts crengine doesn't use. Its source,
  crengine's font cache, keeps a record of every font file still on disk, even
  one crengine no longer registers: after KOReader's "system fonts" are turned
  off, for example, their files stay, and the plugin could show a slant type
  of such a font as available. It now only counts the fonts crengine
  registered this session (`slantinfo.lua`). Rendering wasn't affected:
  crengine chooses from what it has. Suite 17 checks it (it fails without the
  fix).

### Changed (2026-11-17)

- Plugin: when a category's font changes to one without its slant type, the
  slant type now becomes the font's other real kind (Italic ↔ Oblique) if it
  has it, and synthetic\* only if it has neither; before, it always became
  synthetic\*, although crengine itself would have used the font's other kind.
  synthetic\* is never switched. The same rule as LxReader-Qt's and LxReader
  Extended's menus (crengine-ng-extended). `enforceSlantAvailability()`,
  `main.lua`; no crengine change. Suite 08 checks Italic → Oblique, Oblique →
  Italic, → synthetic\* and synthetic\* kept; against the previous rule, 8 of
  its checks fail.

### Added (2026-12-29)

- **On Android, your own fonts are used before KOReader's and Android's.** When
  a font is both among yours (the `fonts` and `koreader/fonts` folders of the
  device's storage, an extra font folder) and among the fonts KOReader comes
  with or Android's, crengine now uses your file, eg. a newer Noto Serif.
  Before, crengine used the first file registered for each style: KOReader's
  own, then those of `fonts` and `koreader/fonts`, then Android's, and the extra
  font folders' last.
  - Style by style: the styles you don't have still come from the others, and
    without your file (deleted, its SD card out, its folder taken off the
    list) theirs is used again.
  - It's always your file, whatever its version, also as a fallback font (for
    the characters missing from a book's font): an older one, with fewer
    characters, is used too. To have the other one back, remove yours.
  - Only copies of the same font count: same family, slant, width and spacing,
    and same weight and style name (another style can have the same weight, eg.
    Caption and Regular). A variable font replaces all the weights it covers.
  - The same rule as LxReader Extended's (crengine-ng-extended). Among your own
    fonts nothing changes: `fonts`, then `koreader/fonts`, then the extra font
    folders.
  - Elsewhere than on Android nothing changes.
- **How:** when crengine registers an installed font (`registerInstalledFace()`,
  `lvfntman.cpp`), a user's face takes the place of the copy already
  registered, and a copy that comes after the user's isn't registered
  (`replaceStockFaces()`). Font selection, weights and decorations are
  unchanged: they only see one of the two. crengine recognizes Android by the
  `ANDROID_ROOT` environment variable, which Android sets for every app. No
  KOReader or plugin change. A book opened before is laid out again by itself,
  as whenever its fonts change.
- A new test, suite 18, with 9 small test fonts (`tests/fonts-extra/`); with
  crengine as it was before, 18 of its checks fail.
- Checked with about 12,500 installed fonts. Without `ANDROID_ROOT`, the 1,494
  font families, their order, files and weights are the same as before. With it,
  KOReader's fonts and an Android 17 tablet's (305 font faces) and those 12,500
  as an extra font folder:
  - 201 of the 305 have a copy among the 12,500, and each file that changed is
    one of these, replaced by its copy;
  - the families and their order are the same, and so are their weights, but for
    5 families of Noto Sans CJK, which have more (100 to 900 instead of 400 to
    900, from the copy, a variable font).

  The compilers (Linux and Android) give the same warnings as before.
- Checked on Android:
  - in the app, on Android 11 (emulator, x86_64): your fonts in each of these
    folders, KOReader opening a book or its file browser at start, Android's fonts
    on or off, single styles, and your fonts removed again (the pages are then the
    same as at first);
  - in the arm64 app on an Android 17 tablet, before and after the update, with an
    extra font folder of 7,720 fonts: 10 of 2,824 style choices changed (with
    Android's fonts on, tried with the app's engine alone: 18 of 3,660), each
    from KOReader's or Android's copy to the user's; same families, in the same
    order;
  - a book laid out and cached with the engine before the change is laid out
    again, as without its cache.
- Plugin: **Show conflicts**, in the Font cache menu, with their number: the
  fonts of which crengine can use only one file, though there are several, as it
  takes them for the same weight and slant.
  - *Different styles read as the same one*: eg. Fira Code Retina, which it
    takes for Regular. Only one of the two is ever shown.
  - *Same font in several files*: copies or versions of a font.
  - Each shows its family, weight, width and style, and its files, the one used
    first. The search looks in the names and paths of all of them.
  - A slanted font whose file isn't marked as italic is used for upright text
    too: it's listed with the upright fonts it competes with, and marked.
  - Only shown, never changed: to choose a file, remove the others. Conflicts
    among KOReader's and Android's own fonts only are left out, as nothing can be
    done about them, and a file reached by two paths (a linked folder) counts
    once.
  - The same page as LxReader Extended's (crengine-ng-extended), with the rules
    of KOReader's crengine. No crengine change.
- **How:** a new plugin file, `fontconflicts.lua`. It finds them in crengine's font
  cache (`slantinfo.lua`), which has all that crengine chooses by, and reads the
  fonts' names from their files when the page opens.
- A new test, suite 19. With the plugin's order of the files, its handling of the
  user's copies, of variable fonts or of the system's fonts broken on purpose, it
  fails each time.
- Checked against crengine itself, with 20 random choices and orders of 12,679
  installed font files, each as on Android and as elsewhere: of 30,358 conflicts,
  the file named was one crengine uses in all but 2 (the same font both times: see
  `DESIGN.md`, 6.9), and no file said not to be used was.
- Checked in the app on an Android 17 tablet with 7,744 font files: 250 conflicts,
  67 of different styles and 183 of the same font, each file named being the one
  crengine uses wherever it can be asked; the page, its search and the on-screen
  keyboard by touch. Finding them takes 0.3 seconds; the page opens in about 3
  seconds the first time, as it reads the names from the files, then at once. The
  fonts used for books are the same as without the page.
- Commit 1 is now 14 files, 1,504 lines added and 72 removed; the patch files are
  regenerated (they apply to newer crengine versions as before). The AppImage and
  the APK have both changes.

### Fixed (2026-12-29)

- Plugin: KOReader crashed after a swipe down in the list of the font conflicts
  or in the Font Face list (this one in earlier versions too). KOReader's lists
  close on a swipe down, but only the list closed, not the page it's in: the page
  stayed on screen, emptied, and KOReader crashed at the next touch. A swipe down
  now closes the page or, while searching, first the on-screen keyboard, as
  Android's Back does.
- Plugin: in the Font Face list, *Search* and *Go to letter* in the page number's
  dialog crashed KOReader. In both lists they now also find `(`, `[` or `%`, which
  crash KOReader's own lists (it reads the text as a search pattern).
- Test suites 10 and 19 check both pages: each way to close them, with and without
  the keyboard, and that dialog; they fail with the plugin as it was before.
  Checked in the emulator with many more, without a crash: on the two pages, every
  kind of touch in 3,220 places and states, and 15,370 random ones; 7,900 random
  ones on the plugin's other menus. Before, 91 of 4,454 on the font conflicts page
  crashed KOReader.

### Files changed (crengine)

| File | Added | Removed |
|---|---:|---:|
| `crengine/include/cssdef.h` | 8 | 5 |
| `crengine/include/lvdocviewprops.h` | 37 | 0 |
| `crengine/include/lvfntman.h` | 13 | 1 |
| `crengine/include/lvrend.h` | 18 | 0 |
| `crengine/include/lvtextfm.h` | 7 | 1 |
| `crengine/include/lvtinydom.h` | 2 | 0 |
| `crengine/src/lvdocview.cpp` | 158 | 5 |
| `crengine/src/lvfntman.cpp` | 857 | 31 |
| `crengine/src/lvrend.cpp` | 212 | 11 |
| `crengine/src/lvstsheet.cpp` | 18 | 7 |
| `crengine/src/lvstyles.cpp` | 1 | 0 |
| `crengine/src/lvtextfm.cpp` | 21 | 9 |
| `crengine/src/lvtinydom.cpp` | 22 | 2 |
| `crengine/src/mdfmt.cpp` | 130 | 0 |
| **14 files** | **1,504** | **72** |
