# Tests

Automated tests for the patched crengine and the Advanced Typography Settings
plugin. They check behaviour (what's drawn on the page, what's saved), so they
stay valid on newer KOReader versions: after porting the patch, they're how to
know it still works.

## Run

You need a KOReader source tree with the patch applied, built with
`./kodev build`, and the plugin installed in its `plugins/` folder.

```sh
./run_tests.sh /path/to/koreader              # all suites (about 20 seconds)
./run_tests.sh /path/to/koreader slant cache  # only suites whose name contains a word
./run_tests.sh --keep /path/to/koreader       # keep the work folder (logs, test books)
AT_FONTS_CACHE=/path/to/crengine_fonts.dat ./run_tests.sh /path/to/koreader fcquery  # suite 12 on another font cache
```

Output:

```
PASS  01_independence                 0s
...
19 passed, 0 failed, 0 skipped, in 18s
```

The exit code is 0 only if no suite failed. A failed suite shows its first
failures, and the work folder with full logs (`logs/<suite>.log`) is kept.

**Your own KOReader is never used or changed.** Each run gets a throwaway
folder for KOReader's data (settings, history, caches), and only KOReader's
bundled fonts plus the test fonts in `fonts/` are installed. It can run while
the emulator is open, but don't build or start KOReader (`./kodev build`,
`./kodev run`) during a run: that reinstalls files the tests read (such as the
default style sheets), and the suites opening books at that moment then fail.

## What the suites check

| Suite | Checks |
|---|---|
| 01_independence | Changing one category's weight or decoration weight changes only that category's text, and changing it back restores it exactly. Includes what counts as Unclassified (no generic family, named fonts only, `initial`) |
| 02_slant_selection | For all 9 categories, slanted regular and bold text uses exactly the face the slant type asks for (or the other kind, then synthetic, when missing), pixel for pixel. Also each category changed alone |
| 03_variable_font | A variable font with a slant axis and no italic: Oblique uses the axis, Italic falls back to it, synthetic* doesn't |
| 04_glyph_fallback | Characters taken from the fallback font follow their category's slant type |
| 05_live_slant_nine | Live slant type changes through the menu, in an EPUB with partial rerendering (as in the app): 33 combinations × 18 lines, each exactly as after reopening the book |
| 06_live_27_settings | All 27 settings live through the menu: shown at once, only in their category, restored when changed back; nothing written to disk until the book is closed; all saved, and reloaded identically |
| 07_live_linearity | Weight and decoration weight: a higher value never gives lighter text, in all 9 categories, other categories unchanged |
| 08_plugin_end_to_end | Greying out of unavailable slant types; global fonts (per-book ones ignored and never saved; KOReader's own font menus made global); switching to the other real kind (Italic ↔ Oblique) when a font lacks the chosen kind and has it, else to synthetic* (never switched itself); a second book |
| 09_family_grouping | Width/spacing words added only on a mix; former names hidden but still found; grouped names accepted by KOReader's font menu; the plugin names families as crengine does |
| 10_menu_and_modules | Coexists with KOReader's Typography module (custom hyphenation available); menu entry right after "Typography rules", then Font cache, Extra font folders, No document cache and Saving settings last; applying any of the 4 settings of any category leaves the menu open, showing the new value; the font list tags monospace fonts as KOReader's font menu does, and with the on-screen keyboard open, a tap on a font or Back still works (and closes the keyboard) while a tap on the keyboard still types; a swipe down, a multiswipe and the Back key close the keyboard first, then the list, which can always be drawn again; the page number's dialog searches the text as typed; native weight slider hidden; exit patch; a PDF and a DjVu open normally, with no plugin error logged |
| 11_font_cache | Over several startups: the same fonts with or without the cache; the cache is really used; it's only rewritten when font files are added, changed or removed, and those changes are seen. The Font cache menu (size, date, count, Clear, Rebuild) |
| 12_slant_vs_fcquery | crengine's slant classification, as recorded in its font cache (which the plugin reads), agrees with `fc-query` on every test and bundled font face; with `AT_FONTS_CACHE`, on another cache, eg. one of all your system fonts (skipped without fontconfig's tools) |
| 13_plugin_portable | The plugin calls no C library function directly: KOReader's Android build doesn't provide most of them |
| 14_no_document_cache | No document cache: turning it on deletes the book caches without writing settings, and opening and closing books (one open at that moment, ones cached before) then leaves no cache file; a live change equals a fresh open; the font cache is kept; turning it off caches books again |
| 15_markdown_links | Links inside Markdown documents: each heading gets GitHub's id (14 kinds: punctuation, inline formatting, other alphabets, symbols, repeats), a heading written in HTML keeps its own; a tap on each link goes to its heading; every internal link of `DESIGN.md` has its target; an HTML book's headings get no id; a Markdown book's cache has Crengine-Extended's version, and one with an unmodified crengine's version isn't used |
| 16_saving_settings | Saving settings: with each option off, closing a book, opening one from the file browser (when the browser closes) and suspending don't write the settings file, while the book's own file is still written; with it on (the default) they do, as in KOReader. Both off: KOReader's "Save book metadata" action and exit still write. Autosave sets KOReader's own interval (4 hours, off); turning the options on or off writes nothing |
| 17_extra_font_folders | Over several startups (each a new process): crengine registers the fonts of an added folder and its subfolders; the font cache is written once, then not at the next startups, also when crengine starts before the plugin (KOReader opening a book at startup); leaving out subfolders or removing the folder deletes the font cache, rebuilt with only the fonts crengine has; a rebuild includes them. A folder KOReader already reads, or one already listed, isn't added; adding writes no setting until KOReader saves. In the reader, the fonts work in KOReader's own font menu, the plugin's Font Face list and slant greying; with the folder unset but the font cache kept (as after KOReader's system fonts are turned off), slant greying leaves their records out, and registered families keep their kinds |
| 18_own_fonts_first | On Android (`ANDROID_ROOT` set, here to a folder of the test), the user's fonts replace the copies KOReader and the system have, by file and as drawn: from an extra font folder, with the plugin loaded before or after crengine starts; a variable font in KOReader's user folder instead of fixed weights; a family with only a Light; as fallback font; in a book laid out before (its cache is found, and it's laid out again). Styles only the others have, another style with the same weight, and the families and their order stay as they were; without the user's fonts, or `ANDROID_ROOT`, nothing is replaced |
| 19_font_conflicts | The font conflicts the plugin shows, on Android and elsewhere: two styles crengine reads as the same one, copies of a font (also of KOReader's own), an italic not marked as italic (made by the suite), a family split by spacing (its files are then in reverse order). The first file is the one crengine uses, and the files never used are said to be. Not listed: a variable font beside fixed weights, two widths, copies among the system's own fonts; a folder read by two paths counts once. Names read from the files, damaged ones too. The page: number in the menu (0 and greyed out without a cache), two sections and their explanations, a conflict's files, the search (names, paths), taps with the on-screen keyboard open, Back, and the same ways to close it and the same dialog as the font list's (suite 10) |

Each check that compares pages first checks that the things it compares
really differ (eg. Italic and Oblique look different), so a test can't pass by
comparing nothing.

## Files

| Path | What |
|---|---|
| `run_tests.sh` | Runs the suites |
| `suites/` | One file per suite |
| `lib/common.lua` | Shared helpers: test books, rendering, menu actions |
| `lib/startup.lua` | One crengine startup, in its own process (used by the font cache and extra font folders suites; optionally with the plugin loaded before or after crengine starts) |
| `lib/own_fonts.lua` | One session with a system font folder and the user's own fonts (used by the own fonts first suite) |
| `lib/font_conflicts.lua` | One session writing the fonts in conflict and the files crengine uses (used by the font conflicts suite) |
| `lib/list_page.lua` | The ways to close the plugin's list pages, and their page number's dialog (used by the menu and font conflicts suites) |
| `lib/extra_fonts_reader.lua` | One reader session with extra font folders (used by the extra font folders suite) |
| `fonts/`, `fonts-extra/` | Test fonts (SIL Open Font License: see `OFL.txt`) |
| `tools/make_fonts.py` | How the test fonts were made (only needed to change them) |

The test fonts are made from Iosevka Slab, Recursive and Noto Sans, cut down to
ASCII and renamed: TestSlab (all weights 200 to 900, italic and oblique),
single-file reference fonts (Ref…), families missing slant kinds (MixFam,
OblFam, UprFam), one missing Q (NoQFam), width and spacing mixes (Grp…), and a
variable font (TestVar). More, in `fonts-extra/` and not installed, are added by
suites: CacheTest (font cache), FolderTest (extra font folders), and, for own
fonts first, a system's fonts (Stock...) and the user's copies of them and of
KOReader's Noto Serif (Own...: the same names, other glyphs), which the font
conflicts suite uses too.

## When a test fails after porting

- Read the suite's log first: it says which category, setting and line.
- If KOReader renamed or reworked something the tests use (the reader, the
  menu, document functions), the test may need updating rather than the patch.
  Keep what it checks: only change how it gets there.
- If what a test checks has really broken, fix the port, not the test.
