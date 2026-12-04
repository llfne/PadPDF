# Contributing

Thanks for taking a look. This is a small, focused tool — the goal is to stay that
way.

## Before you start

For anything larger than a typo fix, please open an issue first and describe what
you want to change and why. It is much easier to agree on a direction than to
rework a pull request.

## Building

```bash
bash scripts/build.sh
```

The macOS build requires macOS 13+ and the Command Line Tools. The script compiles
the Swift files in `Sources/`. The iOS and iPadOS target uses
`PadPDFMobile.xcodeproj`. Add shared engine files to that target as well.

## Code layout

Two clearly separated halves:

- **PDF engine** (`PDF*.swift`, `PageRotation.swift`) — pure Foundation, no UI.
  This is where the real complexity lives: cross-reference parsing, object streams,
  predictors, incremental writing.
- **UI** (`ContentView.swift`, `EditorView.swift`, `PDFPreview.swift`,
  `InspectorPanel.swift`, `DocumentStore.swift`) — SwiftUI + PDFKit.

Keep the engine free of UI imports. It is testable on its own and the CLI uses it
directly.

## Testing

After building the macOS app, run the export regression suite with Python 3 and
pypdf installed in your test environment.

```bash
python3 tests/test_exports.py
```

To check a particular document locally, use the CLI.

```bash
BIN=build/PadPDF.app/Contents/MacOS/PadPDF
$BIN --info sample.pdf
$BIN --crop sample.pdf out.pdf --left 20
```

Then verify the result:

```bash
python3 -c "import pypdf; r=pypdf.PdfReader('out.pdf'); p=r.pages[0]; print(p.mediabox, p.cropbox)"
```

Two things are worth checking on any change to the writer:

1. `CropBox` never falls outside `MediaBox`.
2. The output still parses under `PdfReader(..., strict=True)`.

## PDF correctness

Anything touching the writer should be tested against documents that exercise the
awkward corners of the format:

- a classic cross-reference table,
- a PDF 1.5+ xref stream with an object stream,
- a file that already carries an incremental update (`/Prev` chain),
- a page with `/Rotate 90` or `270`,
- a page whose `MediaBox` does not start at the origin.

The rotation matrix in `PageRotation.swift` is derived from render tests, not from
first principles. If you touch it, re-run a visual check for all four rotations and
all four edges.

## Style

Match the surrounding code. No dependencies, no new frameworks unless there is a
strong reason — the small binary and the lack of a bundled runtime are features.
