import Foundation
import Parser
import Testing

@Test func diagnosticUTF16RangeUsesItsOwnSourceWithoutInventingFallbacks() throws {
    let source = "😀\r\né!"
    let range = try #require(source.range(of: "é"))
    let diagnostic = ParseDiagnostic(reason: .unexpectedToken, message: "Unexpected",
                                     range: range, tokenIndex: 0, source: source)
    #expect(diagnostic.utf16Range == .init(location: 4, length: 1))

    let eof = ParseDiagnostic(reason: .prematureEndOfInput, message: "Missing",
                              range: source.endIndex..<source.endIndex, source: source)
    #expect(eof.utf16Range == .init(location: 6, length: 0))

    let indexed = ParseDiagnostic(reason: .unexpectedToken, message: "Unexpected",
                                  tokenIndex: 0, source: source)
    #expect(indexed.utf16Range == nil)
}
