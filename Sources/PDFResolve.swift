import Foundation

extension PDFFile {
    func resolve(_ num: Int) throws -> PDFObj {
        try object(num)
    }
}
