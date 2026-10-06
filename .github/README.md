# Crengine-Extended

**For KOReader 2026.07.1** (and 2026.07.2): based on crengine
[`b32a88f`](https://github.com/koreader/crengine/commit/b32a88ffbbf505cf2ea5208c1a49002d70d3609f),
the engine version these KOReader releases use. Other versions: [Versions](#versions).

Finer typography control for [KOReader](https://github.com/koreader/koreader):
a fork of [KOReader's crengine](https://github.com/koreader/crengine) (its
EPUB/HTML/FB2 rendering engine) with a KOReader plugin, **Advanced Typography
Settings**, to control it.

Books mark their text with font categories (serif, sans-serif, monospace...).
Crengine-Extended lets you set, for each of 9 categories, independently and
for all books:

- **Font face**
- **Font weight**, from 100 to 1000
- **Slant type**: true **Italic** faces, **Oblique** faces, or **synthetic\***
  slanting, chosen the way fontconfig (`fc-query`) classifies fonts
- **Decoration weight**: thickness of underlines and strike-throughs, 50 % to 500 %

The categories: Unclassified (text with no category, a new category of its
own), Serif, Sans-serif, Cursive, Fantasy, Monospace, Emoji, Fangsong and Math.
Changes show at once.

Also:

- Font families mixing widths or spacings are split into clear entries
  ("Iosevka Slab Expanded", "CMU Typewriter Text Monospace"), only when needed.
- A font cache makes startup much faster with many fonts installed.
- Font conflicts: a list of the fonts of which only one file can be used, though
  there are several (styles that can't be told apart, or copies), and which file it is.
- Several text decorations at once (`text-decoration: underline line-through`).
- Links inside Markdown documents work (headings get the ids GitHub gives them).
- Extra font folders: fonts from any folders you choose (with their subfolders,
  if you like), besides KOReader's own font folders. On Android, your own fonts
  are used before the copies KOReader and Android come with.
- Fewer writes: choose whether settings are saved when opening or closing a book
  and when suspending, and the autosave interval; they're always saved at exit.

## Screenshots

In a book, the plugin's menu is in the top menu's document tab, right after
KOReader's own "Typography rules":

![The Advanced Typography Settings entry in KOReader's document menu](../extended/screenshots/plugin_settings_location.png)

The 9 categories and the font cache, then, on the menu's second page, extra
font folders, no document cache and saving settings:

![The 9 font categories and the font cache entry](../extended/screenshots/plugin_settings_overview.png)

![The menu's second page: Extra font folders, No document cache, Saving settings](../extended/screenshots/plugin_settings_overview_page2.png)

Each category has its own 4 settings, each showing its current value:

![A category's menu: Font Face, Font Weight, Slant Type and Decoration Weight, with their current values](../extended/screenshots/plugin_font_category_overview.png)

Its **font face** is picked from a searchable list of all your fonts, where
monospace fonts are tagged "ᴹ", as in KOReader's own font menu:

![The font list, with a search field, and a monospace font tagged](../extended/screenshots/plugin_font_menu.png)

Its **font weight**, **slant type** (a kind the category's font doesn't have
is greyed out; with such a font the slant type switches to its other kind, or
to synthetic\* if it has neither) and **decoration weight**:

<p>
  <img src="../extended/screenshots/plugin_font_weight_menu.png" alt="Font weight dialog" width="32%">
  <img src="../extended/screenshots/plugin_slant_type_menu.png" alt="Slant type choice: Italic, Oblique, synthetic*" width="32%">
  <img src="../extended/screenshots/plugin_font_decoration_weight_menu.png" alt="Decoration weight dialog" width="32%">
</p>

Note: the font weight is now set per category, but bold text behaves as in
KOReader: it stays 300 heavier than the weight set (bold is weight 700 in a
book, normal text 400), up to the maximum weight of 999.

And the font cache, with its size, date and number of fonts:

![The font cache menu: size, date, number of fonts, Clear, Rebuild and Show conflicts](../extended/screenshots/plugin_font_cache_menu.png)

**Font conflicts** (*Show conflicts* in the font cache menu): the fonts of which only
one file can be used, though there are several, in a searchable list with two parts.
First, **different styles read as the same one**: crengine can't tell these files
apart by weight and slant, so the wrong style may be shown:

![The font conflicts, first part: Different styles read as the same one, with each font's weight, style and number of files](../extended/screenshots/plugin_font_conflicts.png)

Then, the **same font in several files**: copies or versions of one font, of which
only one is needed:

![The font conflicts, second part: Same font in several files](../extended/screenshots/plugin_font_conflicts_copies.png)

Tapping a conflict shows its files, and which one is used:

![A conflict: Fira Code Regular is used, Fira Code Retina isn't](../extended/screenshots/plugin_font_conflicts_details.png)

**Extra font folders**: more folders whose fonts are used for books, besides
KOReader's own; each with or without its subfolders, or removed (changes take
effect when KOReader restarts):

![The extra font folders menu: Add folder, and a folder added](../extended/screenshots/plugin_extra_font_folders.png)

![A folder's settings: Include subfolders, Remove folder](../extended/screenshots/plugin_extra_font_folders_settings.png)

**Saving settings**: whether KOReader writes its settings file when a book is
opened or closed and when the device suspends, and how often it autosaves;
settings are always saved when KOReader exits:

![The saving settings menu: Save when opening or closing a book, Save when suspending, Autosave, Always saved when KOReader exits](../extended/screenshots/plugin_saving_settings_menu.png)

## Versions

| Tag | For KOReader |
|---|---|
| [`koreader-2026.07.1-extended`](https://github.com/Absolute-Confusion/Crengine-Extended/tree/koreader-2026.07.1-extended) | 2026.07.1, 2026.07.2 |

Each KOReader release needs its own version: KOReader doesn't include these
changes, so they are moved onto each release's crengine.

## Install

Ready-made builds for Linux (x86_64 AppImage) and Android (arm64 APK) are in the
[Releases](https://github.com/Absolute-Confusion/Crengine-Extended/releases).

For other devices, Crengine-Extended has to be built into KOReader from source
(the plugin needs the extended engine). See
**[extended/README.md](../extended/README.md)**: get the extended crengine into a
KOReader source tree, build, install the plugin, and test.

## Documentation

- [extended/README.md](../extended/README.md): install, test, and port to newer
  KOReader versions
- [extended/CHANGELOG.md](../extended/CHANGELOG.md): every change compared with
  upstream crengine
- [extended/tests/README.md](../extended/tests/README.md): the automated tests

## Why a fork

These features were offered to KOReader, whose developers decided not to
include them. This fork keeps them available, ported to each KOReader release.
The crengine changes are a single commit on top of upstream, so they stay easy
to review, or to take in part.

## License

crengine and the changes to it: GNU GPL v2. The plugin and tests: GNU AGPL v3,
as KOReader. Test fonts: SIL OFL 1.1. Details:
[extended/LICENSE.md](../extended/LICENSE.md).
