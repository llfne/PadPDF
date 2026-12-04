// Core Graphics emits embedded subsets for these Chinese headlines.
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
var bounds = CGRect(x: 0, y: 0, width: 440, height: 584)
let pdf = CGContext(output as CFURL, mediaBox: &bounds, nil)!
for title in ["纸张与开本", "装订与留白", "印前检查"] {
    pdf.beginPDFPage(nil)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: false)
    (title as NSString).draw(at: CGPoint(x: 40, y: 400),
                             withAttributes: [.font: NSFont.boldSystemFont(ofSize: 38)])
    NSGraphicsContext.restoreGraphicsState()
    pdf.endPDFPage()
}
pdf.closePDF()
