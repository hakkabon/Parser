import IncrementalParsing
import Testing
@testable import Parser

struct ParseSyntaxInspectionTests {
    private func graph(_ nodes: [ParseForestNode], _ edges: [(String, String)], root: String = "root") -> ParseForestSnapshot {
        .init(nodes: nodes, edges: edges.map { .init(parent: $0.0, child: $0.1) }, roots: [root], ambiguityNodes: [])
    }
    @Test func repairsAndEmptyExtentsUseSharedOriginalMapping() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(2, 4), .init(8, 9)],
            endOfInputOffset: 9, edits: [.insert(terminal: "SEMICOLON", atToken: 1)])
        let forest = graph([
            .init(id: "root", kind: .symbol, label: "program", leftExtent: 0, rightExtent: 3),
            .init(id: "a", kind: .token, label: "ID", leftExtent: 0, rightExtent: 1),
            .init(id: "b", kind: .token, label: ";", leftExtent: 1, rightExtent: 2),
            .init(id: "empty", kind: .symbol, label: "empty", leftExtent: 2, rightExtent: 2)
        ], [("root", "a"), ("root", "b"), ("root", "empty")])
        let view = ParseSyntaxInspection(forest: forest, sourceMap: map, revision: .init(1), coverage: .recovered)
        #expect(view.rows.first?.range == .init(2, 9))
        #expect(view.rows.first { $0.nodeID == "b" }?.missing == true)
        #expect(view.rows.first { $0.nodeID == "b" }?.range == .init(8, 8))
        #expect(view.rows.first { $0.nodeID == "empty" }?.range == .init(8, 8))
        #expect(!view.truncated)
    }
    @Test func ambiguityIsPreservedAndCyclesAndExpansionAreBounded() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(0, 1)], endOfInputOffset: 1)
        let forest = graph([
            .init(id: "root", kind: .symbol, label: "choice", leftExtent: 0, rightExtent: 1),
            .init(id: "p1", kind: .packed, leftExtent: 0, rightExtent: 1),
            .init(id: "p2", kind: .packed, leftExtent: 0, rightExtent: 1),
            .init(id: "token", kind: .token, label: "ID", leftExtent: 0, rightExtent: 1)
        ], [("root", "p1"), ("root", "p2"), ("p1", "root"), ("p2", "token")])
        let view = ParseSyntaxInspection(forest: forest, sourceMap: map, revision: .init(1), coverage: .complete)
        #expect(view.rows.filter { $0.kind == .alternative }.count == 2)
        #expect(view.rows.contains { $0.kind == .cycle })
        #expect(view.rows.contains { $0.nodeID == "token" })
        let limited = ParseSyntaxInspection(forest: forest, sourceMap: map, revision: .init(1), coverage: .complete, maximumRows: 2)
        #expect(limited.truncated)
        #expect(limited.rows.count <= 2)
    }
    @Test func deletedSourceIsNotInventedAndLexemesUseOriginalIndices() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(0, 1), .init(2, 3), .init(4, 8)],
            endOfInputOffset: 8, edits: [.delete(terminal: "BAD", atToken: 1)])
        let forest = graph([
            .init(id: "root", kind: .symbol, label: "program", leftExtent: 0, rightExtent: 2),
            .init(id: "tail", kind: .token, label: "ID", leftExtent: 1, rightExtent: 2)
        ], [("root", "tail")])
        let view = ParseSyntaxInspection(forest: forest, sourceMap: map, revision: .init(1), coverage: .recovered,
            tokenText: { $0 == 2 ? "tail" : "wrong" })
        #expect(view.deletedRanges == [.init(2, 3)])
        #expect(view.rows.last?.lexeme == "tail")
        #expect(view.rows.last?.range == .init(4, 8))
    }
    @Test func generatedMetadataDoesNotHideAuthoredEmptyRules() throws {
        let map = try ParseRecoverySourceMap(originalTokenRanges: [.init(0, 1)], endOfInputOffset: 1)
        let forest = graph([
            .init(id: "root", kind: .symbol, label: "program", leftExtent: 0, rightExtent: 1),
            .init(id: "generated", kind: .symbol, label: "@helper", leftExtent: 0, rightExtent: 1),
            .init(id: "token", kind: .token, label: "ID", leftExtent: 0, rightExtent: 1),
            .init(id: "authored", kind: .symbol, label: "@authored_empty", leftExtent: 1, rightExtent: 1),
            .init(id: "epsilon", kind: .token, label: "ε", leftExtent: 1, rightExtent: 1)
        ], [("root", "generated"), ("generated", "token"), ("generated", "authored"), ("authored", "epsilon")])
        let view = ParseSyntaxInspection(forest: forest, sourceMap: map, revision: .init(1), coverage: .complete,
            transparentNonterminals: ["@helper"])
        #expect(view.rows.map(\.label) == ["program", "ID", "@authored_empty"])
        #expect(view.rows.last?.range == .init(1, 1))
        #expect(view.rows.last?.missing == false)
    }

}
