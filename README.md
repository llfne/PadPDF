# PadPDF

A native macOS app for adjusting PDF page margins — without re-rendering the content.

Built with SwiftUI + PDFKit. No Python, no Electron, no bundled runtime: a single
~1.5 MB universal binary linking only against system frameworks.

<p align="center">
  <img src="docs/screenshot.png" width="860">
</p>

## Why

Adjusting a PDF's white margins usually means either:

- opening it in Preview and cropping — PDFKit rewrites the whole document, and large
  files balloon in memory, or
- running Ghostscript / PyMuPDF — pages get re-rendered, which can degrade quality
  and break text selection.

PadPDF edits only the page box (`CropBox` / `MediaBox`) using a **pure append**
strategy: the original bytes are left untouched, and the changed page dictionaries
plus a new cross-reference table are appended at the end of the file. Content
streams are never rewritten, so text stays selectable, fonts stay intact, and memory
use stays flat regardless of file size.

## Features

- **Signed margins.** Positive = add white space, negative = crop in. Four
  independent values (top / right / bottom / left), in millimetres, or just drag
  the box.
- **Rotation-aware.** Margins follow what you see on screen. On a page with
  `/Rotate 90`, "left" means the visual left, not the unrotated left.
- **WYSIWYG preview.** New white space is drawn as actual paper, and the view zooms
  out so the whole resulting page stays visible - you see the page grow instead of
  a box wandering off-screen. The footer shows `original -> adjusted (+delta)`.
- **Smooth continuous scrolling.** Pages flow into one another rather than
  snapping page by page, and the crop box tracks the page under the cursor.
- **Absolute, not proportional.** The same margin set applies to every page. An A4
  and a B5 page in one file each get +100 mm on the left; their final widths differ.
- **Fit to content.** Snap the box to the ink bounds of the current page or the
  whole document.
- **Page scope.** Apply to all pages, the current page, or a range like `1-3,7`.
- **Unify page size.** Force every page to A4 / A3 / A5 / B5 / Letter, optionally
  scaling and centring the content.
- **Batch export with relative margins.** Tick the files you want, then choose
  whether every file should inherit the current file's margins. This is the
  *relative* model: set "+10 cm on the right" on one file and every selected file
  gets +10 cm on the right, regardless of its own page size. A live progress bar
  shows what is being written, and failures are reported per file.
- **Flexible output.** Choose the output folder, the filename suffix, and let
  existing files be preserved (duplicates get `-2`, `-3`).
- **Large files.** The writer appends incrementally, so a 2 GB PDF is as cheap as
  a 200 KB one. Measured on a 1.5 GB file: 0.04 s, 6 MB peak RSS.
- **Handles the messy real world.** Classic xref tables, PDF-1.5+ xref streams,
  object streams, PNG/TIFF predictors, and documents already carrying incremental
  updates. Encrypted files are detected and refused with a clear message instead of
  producing a corrupt output.

## Install

Download the `.dmg` from [Releases](../../releases), open it, drag PadPDF into
Applications.

This build is signed ad-hoc, so Gatekeeper will warn you the first time
("cannot be opened because the developer cannot be verified"). Right-click the app
and choose **Open**, or run:

```bash
xattr -d com.apple.quarantine /Applications/PadPDF.app
```

Building from source avoids the warning entirely.

## Build

Requires macOS 13+ and Command Line Tools (`xcode-select --install`). Xcode is
not needed.

```bash
git clone https://github.com/llfne/PadPDF.git
cd PadPDF
bash scripts/build.sh
```

Outputs `build/PadPDF.app` and `dist/PadPDF-1.0.0.dmg`.

## Command line

The same binary exposes a small CLI, handy for scripting:

```bash
PadPDF --info input.pdf                                 # page count and boxes
PadPDF --crop in.pdf out.pdf --left 100                 # add 10 cm on the left
PadPDF --crop in.pdf out.pdf --top 5 --right 5 --bottom 5 --left 5   # trim 5 mm
```

```
Usage: PadPDF --crop <input.pdf> <output.pdf> [--top mm] [--right mm] [--bottom mm] [--left mm]
       PadPDF --info <input.pdf>
```

## How it works

```
Sources/
  PDFObjects.swift        object model
  PDFLexer.swift          tokenizer
  PDFParser.swift         recursive-descent object parser
  PDFSerialize.swift      object writer
  PDFFile.swift           xref chain, classic tables, xref streams, /Prev
  PDFObjectsRead.swift    indirect objects, object streams, stream decoding
  PDFPages.swift          page tree walk, inherited MediaBox / CropBox
  PDFPageRotation.swift   inherited /Rotate lookup
  PDFPredictor.swift      PNG / TIFF predictors
  PageRotation.swift      visual edge <-> unrotated edge mapping
  PDFWriter.swift         incremental append writer
  PDFWriterMargins.swift  margin application
  PDFWriterUnify.swift    page-size unification
  CropSpec.swift          margin model
  PDFWriteError.swift     error types
  PadPDFApp.swift         SwiftUI app + CLI entry
  AppDelegate.swift       Finder / Dock open events
  CLI.swift               command line mode
  ContentView.swift       sidebar / empty state
  EditorView.swift        preview + pager
  PDFPreview.swift        PDFKit view + draggable overlay
  InspectorPanel.swift    margin fields, scope, unify, fit-to-content
  DocumentStore.swift     file queue, export
```

The writer opens the source read-only with `mmap`, resolves the page tree, and for
each modified page emits a new object carrying only `MediaBox` and `CropBox`. It
then appends an `xref` section and a trailer whose `/Prev` points at the old
cross-reference offset. Readers follow the chain, so the new boxes win.

## Limitations

- Growing `MediaBox` adds blank area; existing content is not moved.
- Cropping hides content outside the box but does not delete it — anyone can widen
  the box again.
- Encrypted PDFs are refused (no decryption support).
- Not notarized.

## License

MIT. See [LICENSE](LICENSE).
