"""Run with python3 tests/test_exports.py after building the macOS app. Requires pypdf."""
import os
from pathlib import Path
import struct
import subprocess
from tempfile import TemporaryDirectory
import unittest
import zlib

from pypdf import PdfReader, PdfWriter


BINARY = Path(__file__).resolve().parents[1] / "build/PadPDF.app/Contents/MacOS/PadPDF"


def sample_pdf(path):
    # Nonzero generations exercise references in both rewritten pages and the trailer.
    objects = [
        (1, 1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, 0, "<< /Type /Pages /Count 3 /Kids [3 1 R 4 0 R 5 0 R] >>"),
    ]
    for index in range(3):
        body = (f"<< /Type /Page /Parent 2 0 R /MediaBox [10 20 {210+index} 320] "
                f"/Rotate {90 if index == 1 else 0} /Contents {6+index} 0 R "
                "/Resources << /Font << /F1 9 2 R >> >> >>")
        objects.append((3 + index, int(index == 0), body))
    for index in range(3):
        text = f"BT /F1 12 Tf 40 60 Td (Section {index+1}) Tj ET"
        objects.append((6 + index, 0, f"<< /Length {len(text)} >>\nstream\n{text}\nendstream"))
    objects.append((9, 2, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"))
    data = bytearray(b"%PDF-1.4\n")
    entries = ["0000000000 65535 f \n"]
    for number, generation, body in objects:
        entries.append(f"{len(data):010} {generation:05} n \n")
        data.extend(f"{number} {generation} obj\n{body}\nendobj\n".encode())
    pos = len(data)
    data.extend(("xref\n0 10\n" + "".join(entries) +
                 f"trailer\n<< /Size 10 /Root 1 1 R >>\nstartxref\n{pos}\n%%EOF\n").encode())
    path.write_bytes(data)


class Exports(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.source = self.folder / "source.pdf"
        self.output = self.folder / "export.pdf"
        sample_pdf(self.source)
        self.original = self.source.read_bytes()

    def run_cli(self, command, *options, source=None, output=None, success=True):
        result = subprocess.run([BINARY, command, source or self.source, output or self.output, *options],
                                capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode == 0, success, result.stderr)
        self.assertGreaterEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.source.read_bytes(), self.original)
        self.assertFalse(list(self.folder.glob(".padpdf-*")))

    def test_adjust_and_reopen_incremental(self):
        self.run_cli("--crop", "--pages", "odd", "--left", "25.4")
        self.assertTrue(self.output.read_bytes().startswith(self.original))
        pages = PdfReader(self.output, strict=True).pages
        self.assertEqual([p.cropbox.left for p in pages], [-62, 10, -62])
        self.assertEqual([p.extract_text().strip() for p in pages], ["Section 1", "Section 2", "Section 3"])
        again = self.folder / "again.pdf"
        self.run_cli("--crop", "--pages", "even", "--top", "25.4", source=self.output, output=again)
        pages = PdfReader(again, strict=True).pages
        self.assertEqual(pages[1].rotation, 90)
        self.assertEqual(sorted([pages[1].cropbox.width, pages[1].cropbox.height]), [273, 300])
        self.assertEqual(pages[2].cropbox.left, -62)

    def test_extract_original_order_and_content(self):
        for pages, expected in [("3，1、3", [1, 3]), ("even", [2]), ("3~2", [2, 3]), ("all", [1, 2, 3])]:
            with self.subTest(pages=pages):
                self.run_cli("--extract", "--pages", pages)
                result = PdfReader(self.output, strict=True).pages
                self.assertEqual([p.extract_text().strip() for p in result], [f"Section {n}" for n in expected])
                self.assertEqual([p.rotation for p in result], [90 if n == 2 else 0 for n in expected])

    def test_reject_invalid_input_preserves_destination(self):
        self.output.write_bytes(b"previous export")
        for args in [("--pages", ""), ("--pages", "1,4"), ("--pages", "x"),
                     ("--pages", "1-9999999999"), ("--left", "-10000"),
                     ("--left", "nan"), ("--right",), ("--unknown", "1")]:
            with self.subTest(args=args):
                self.run_cli("--crop", *args, success=False)
                self.assertEqual(self.output.read_bytes(), b"previous export")

    def test_protect_input_and_aliases(self):
        alias = self.folder / "alias.pdf"
        os.link(self.source, alias)
        sym = self.folder / "symbolic.pdf"
        sym.symlink_to(self.source)
        for path in [self.source, alias, sym]:
            for command in ["--extract", "--crop"]:
                self.run_cli(command, output=path, success=False)

    def test_embedded_chinese_fonts(self):
        source = self.folder / "print.pdf"
        fixture = Path(__file__).with_name("chinese-pages.swift")
        subprocess.run(["swift", fixture, source], check=True)
        self.run_cli("--extract", "--pages", "2", source=source)
        source_page = PdfReader(source, strict=True).pages[1]
        pages = PdfReader(self.output, strict=True).pages
        self.assertEqual(len(pages), 1)
        self.assertTrue(source_page.extract_text().strip())
        self.assertEqual(pages[0].extract_text(), source_page.extract_text())
        self.assertEqual(pages[0].get_contents().get_data(), source_page.get_contents().get_data())

    def test_object_stream_and_binary_image(self):
        # The page dictionary lives in an object stream. The xref and the image
        # start with zero bytes, which are meaningful stream data.
        source = self.folder / "scan.pdf"
        data = bytearray(b"%PDF-1.5\n")
        offsets = {}

        def obj(number, body):
            offsets[number] = len(data)
            data.extend(f"{number} 0 obj\n".encode() + body + b"\nendobj\n")

        def stream(attrs, payload):
            return (b"<< " + attrs + f" /Length {len(payload)} >>\nstream\n".encode()
                    + payload + b"\nendstream")

        obj(1, b"<< /Type /Catalog /Pages 2 0 R >>")
        obj(2, b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200.12345678 300] "
               b"/Resources << /XObject << /Scan 4 0 R >> >> >>")
        pixels = b"\x00\x20\x0a\xff"
        obj(4, stream(b"/Type /XObject /Subtype /Image /Width 2 /Height 2 "
                      b"/ColorSpace /DeviceGray /BitsPerComponent 8", pixels))
        commands = b"q 200 0 0 300 0 0 cm /Scan Do Q"
        obj(5, stream(b"", commands))
        body = b"3 0 << /Type /Page /Parent 2 0 R /Contents 5 0 R >>"
        obj(6, stream(b"/Type /ObjStm /N 1 /First 4 /Filter /FlateDecode", zlib.compress(body)))
        offsets[7] = len(data)
        rows = [(0, 0, 65535)] + [
            (2, 6, 0) if i == 3 else (1, offsets[i], 0) for i in range(1, 8)
        ]
        xref = b"".join(struct.pack(">BIH", *row) for row in rows)
        obj(7, stream(b"/Type /XRef /Size 8 /Root 1 0 R /W [1 4 2]", xref))
        data.extend(f"startxref\n{offsets[7]}\n%%EOF\n".encode())
        source.write_bytes(data)

        self.run_cli("--extract", "--pages", "1", source=source)
        page = PdfReader(self.output, strict=True).pages[0]
        self.assertEqual(float(page.mediabox.right), 200.12345678)
        self.assertEqual(page.get_contents().get_data(), commands)
        self.assertEqual(page["/Resources"]["/XObject"]["/Scan"].get_data(), pixels)

    def test_encrypted_input(self):
        locked = self.folder / "locked.pdf"
        writer = PdfWriter()
        writer.add_blank_page(width=200, height=300)
        writer.encrypt("test")
        writer.write(locked)
        for command in ["--extract", "--crop"]:
            self.run_cli(command, source=locked, success=False)
            self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
