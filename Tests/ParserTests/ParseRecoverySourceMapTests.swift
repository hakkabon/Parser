import IncrementalParsing
import Parser
import Testing

struct ParseRecoverySourceMapTests {
    @Test func identityAndUTF16SourceEnvelopes() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(0, 1), .init(4, 7)], endOfInputOffset: 9)
        #expect(map.tokens.map(\.originalTokenIndex) == [0, 1])
        #expect(map.sourceRange(leftExtent: 0, rightExtent: 2) == .init(0, 7))
        #expect(map.sourceRange(leftExtent: 2, rightExtent: 2) == .init(9, 9))
        #expect(map.sourceRange(leftExtent: -1, rightExtent: 1) == nil)
        #expect(map.sourceRange(leftExtent: 0, rightExtent: 3) == nil)
        #expect(map.originalTokenIndex(at: 2) == nil)
    }

    @Test func evolvingIndicesPreserveSurvivorsAndSyntheticAnchors() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(2, 3), .init(6, 7), .init(9, 10)],
            endOfInputOffset: 12, edits: [.insert(terminal: ";", atToken: 1),
                .delete(terminal: "extra", atToken: 2), .insert(terminal: ".", atToken: 3)])
        #expect(map.tokens.map(\.originalTokenIndex) == [0, nil, 2, nil])
        #expect(map.tokens.map(\.range) == [.init(2, 3), .init(6, 6), .init(9, 10), .init(12, 12)])
        #expect(map.editRanges == [.init(6, 6), .init(6, 7), .init(12, 12)])
        #expect(map.sourceRange(leftExtent: 1, rightExtent: 2) == .init(6, 6))
        #expect(map.sourceRange(leftExtent: 0, rightExtent: 3) == .init(2, 10))
        #expect(map.originalTokenExtent(leftExtent: 0, rightExtent: 3) == 0..<3)
        #expect(map.originalTokenExtent(leftExtent: 1, rightExtent: 2) == nil)
        #expect(map.originalTokenExtent(leftExtent: 2, rightExtent: 2) == nil)
        #expect(map.originalTokenExtent(leftExtent: 0, rightExtent: 5) == nil)
    }

    @Test func insertThenDeleteAndSkipUseTheCurrentStream() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(0, 1), .init(2, 3)],
            endOfInputOffset: 4, edits: [.insert(terminal: ";", atToken: 0),
                .delete(terminal: ";", atToken: 0), .skip(terminals: ["a", "b"], fromToken: 0)])
        #expect(map.tokens.isEmpty)
        #expect(map.editRanges == [.init(0, 0), .init(0, 0), .init(0, 3)])
    }

    @Test func onlySyntheticTokensNeverAcquireOriginalIdentity() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(0, 1), .init(2, 3)],
            endOfInputOffset: 3, edits: [.insert(terminal: "x", atToken: 0),
                .insert(terminal: "y", atToken: 2), .delete(terminal: "a", atToken: 1),
                .delete(terminal: "b", atToken: 2)])
        #expect(map.tokens.map(\.originalTokenIndex) == [nil, nil])
        #expect(map.originalTokenExtent(leftExtent: 0, rightExtent: 2) == nil)
        // Different insertion anchors may envelope deleted text; an envelope
        // is not evidence of surviving tokens or an unchanged declaration.
        #expect(map.sourceRange(leftExtent: 0, rightExtent: 2) == .init(0, 2))
    }

    @Test func invalidCoordinatesAreRejected() {
        #expect(throws: ParseRecoverySourceMap.MappingError.self) {
            try ParseRecoverySourceMap(originalTokenRanges: [.init(2, 4), .init(3, 5)], endOfInputOffset: 5)
        }
        #expect(throws: ParseRecoverySourceMap.MappingError.self) {
            try ParseRecoverySourceMap(originalTokenRanges: [], endOfInputOffset: 0,
                edits: [.insert(terminal: ";", atToken: 1)])
        }
        #expect(throws: ParseRecoverySourceMap.MappingError.self) {
            try ParseRecoverySourceMap(originalTokenRanges: [], endOfInputOffset: 0,
                edits: [.delete(terminal: "a", atToken: 0)])
        }
    }
}
