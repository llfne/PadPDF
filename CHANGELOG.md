# Changelog

## 1.0.0

First public release.

### Features

- Adjust page margins on any PDF without re-rendering: only `CropBox` and
  `MediaBox` are rewritten, via a pure incremental append.
- Signed margins in millimetres — positive adds white space, negative crops in.
- Four independent edges (top / right / bottom / left), or drag the box directly on
  the preview.
- Rotation-aware: margins follow the visual orientation on pages carrying `/Rotate`.
- Fit-to-content: snap the box to the ink bounds of the current page or the whole
  document.
- Page scope: all pages, current page, or an explicit range such as `1-3,7`.
- Unify page size to A4 / A3 / A5 / B5 / Letter, with optional content scaling.
- Batch export: multiple PDFs, one margin setting, one click.
- Command line mode (`--info`, `--crop`).

### UI

- Smooth continuous scrolling between pages instead of page-by-page snapping.
- Tooltips on every toolbar and navigator control.
- Batch export sheet: pick files, choose between per-file margins or inheriting the
  current file's margins, live progress, per-file failure reporting, configurable
  output folder and filename suffix.

### Robustness

- Handles classic xref tables, PDF 1.5+ xref streams, object streams, PNG/TIFF
  predictors, and documents that already contain incremental updates.
- Constant memory regardless of file size — a 1.5 GB PDF is written in 0.04 s with
  a 6 MB peak RSS.
- The source file is never modified: output is a clone with appended revisions.
- Encrypted PDFs are detected and refused with a clear message rather than
  producing a corrupt file.
