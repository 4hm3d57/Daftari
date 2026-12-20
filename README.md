# Daftari

Daftari (دفتري — "my notebook") is a fast, no-nonsense PDF reader for
Android. It keeps your library organized, remembers exactly where you left
off, and gives you a clean, customizable reading experience.

<img src="docs/screenshots/library.jpeg" width="360" alt="Library">

## Your library

- **Import** PDFs with the + button — pick files from anywhere on your
  phone and they're copied into the app, so the originals can stay where
  they are. Cover thumbnails are generated from the first page
  automatically.
- Each cover shows your **reading progress** (current/total page) with a
  progress bar.
- **Categories** let you group books — long-press a book (or several) to
  select them, then assign categories and filter the grid by the category
  tabs up top.
- **Sort** by last read, title, date added, or progress; **filter** to
  unread, started, or finished books; **search** the library by title.
- Grid **column count** is adjustable in Settings → Library.

## Reading

Tap a book and it opens right where you left off — the last page is
remembered per book.

<img src="docs/screenshots/reader.jpeg" width="360" alt="Reader">

Tap the middle of the page to reveal the bars: the top bar gives you back,
bookmark, search and the overflow menu, and the bottom bar shows your page
with a seek slider and the reading-settings shortcut.

### Moving around

The screen is split into **tap zones**:

| Where you tap | What happens |
|---------------|--------------|
| Left third | Previous page |
| Middle third | Show / hide the top and bottom bars |
| Right third | Next page |

In right-to-left mode the page directions flip automatically. An alternate
tap layout ("kindle-ish") is available in Settings → Navigation layout.

- **Swipe** to turn pages — a swipe always moves exactly one page, and the
  page never rests halfway between two pages.
- Use the **seek-bar slider** (bottom bar) to jump around quickly — it
  shows your current page out of the total.
- **Pinch** to zoom, **double-tap** to zoom in on a spot.

### Reading modes

From the reader's settings sheet (top bar → settings icon):

- **Paged** left-to-right, paged right-to-left (for RTL documents), and
  **continuous** vertical scrolling / webtoon.
- **Page fit**: fill screen, fit width, or fit whole page.
- **Dual-page spread** — great on tablets and foldables.
- **Looks**: invert colors, grayscale, page background (white / black /
  gray / sepia), and a screen brightness override.
- Keep-screen-on while reading.

All of these are remembered per book, and defaults for new books can be
set in the app's Settings.

<img src="docs/screenshots/r_settings.jpeg" width="360" alt="Reader settings">

## Working with documents

- **Bookmarks** — tap the bookmark icon on any page; all bookmarks live in
  the side panel for quick jumping.
- **Outline / TOC** — if the PDF has chapters, they're one tap away.
- **Text search** — the search icon finds every match in the document and
  lets you step through them.
- **Annotations** — long-press and drag to select text (a stylus works
  too), then choose **Highlight**, **Underline**, **Strikeout**,
  **Squiggly**, or **Note** from the menu. Tap an annotation later to edit
  its note or delete it; the annotations panel lists everything per book.
- **Links** — internal document links and external URLs just work.
- **History** — the History tab lists recently opened books so you can get
  back to whatever you were reading.

<img src="docs/screenshots/history.jpeg" width="360" alt="History">

## Make it yours

In **Settings** you can pick the theme (system / light / dark, with an
AMOLED pure-black option), choose an **accent color** for the whole app,
set the default reader settings for new books, switch the navigation
layout, and manage library categories.

<img src="docs/screenshots/settings.jpeg" width="360" alt="Settings">
