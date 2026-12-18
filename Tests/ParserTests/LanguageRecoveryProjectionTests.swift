import IncrementalParsing
import Parser
import Testing

@Suite("Language-neutral recovery projection")
struct LanguageRecoveryProjectionTests {
    enum Kind: String, Sendable { case word, close, eof }
    struct Token: ConcreteSyntaxToken, Equatable {
        let concreteIdentity: Int
        let concreteKind: Kind
        let concreteRange: SourceRange
        var concreteLexeme: String { "word" }
        var concretePosition: SourcePosition {
            SourcePosition(offset: concreteRange.location, line: 1,
                           column: concreteRange.location + 1)
        }
        var isEndOfInput: Bool { concreteKind == .eof }
    }
    typealias Action = LanguageRecoveryAction<Kind, Token>

    @Test func repairsPreserveSourceAndOrderAtSharedBoundaries() {
        let skipped = Token(concreteIdentity: 1, concreteKind: .word,
                            concreteRange: SourceRange(location: 0, length: 2))
        let source = Token(concreteIdentity: 2, concreteKind: .word,
                           concreteRange: SourceRange(location: 0, length: 2))
        let eof = Token(concreteIdentity: 3, concreteKind: .eof,
                        concreteRange: SourceRange(location: 2, length: 0))
        let root = LanguageSyntaxNode(kind: "root", range: SourceRange(location: 0, length: 2))
        let actions: [Action] = [.insert(kind: .close, at: 0), .delete(token: skipped),
                                 .insert(kind: .close, at: 0)]
        let position = SourcePosition(offset: 0, line: 8, column: 3)
        let tree = LanguageConcreteSyntaxTree(
            root: root, sourceTokens: [skipped, source, eof], recoveryActions: actions,
            missingIdentity: { sequence, _, _ in -sequence - 1 },
            insertionPosition: { _ in position })
        #expect(tree.root == root)
        #expect(tree.terminals.map(\.id) == [-1, -3, 1, 2])
        #expect(tree.terminals.map(\.disposition) == [.missing, .missing, .skipped, .source])
        #expect(tree.missingTerminals.allSatisfy { $0.position == position && $0.range.length == 0 })
        #expect(tree.skippedTerminals.first?.lexeme == skipped.concreteLexeme)
        #expect(tree.terminals(in: root).count == 4)
    }

    @Test func eventsLinkExpectationsAndDiagnosticsWithoutChangingRepairPolicy() {
        let token = Token(concreteIdentity: 1, concreteKind: .word,
                          concreteRange: SourceRange(location: 4, length: 2))
        let diagnostic = LanguageParseDiagnostic<Kind>(severity: .error, message: "missing close",
                                                       range: SourceRange(location: 4, length: 0))
        let expectations = [LanguageParseExpectation(offset: 4, kinds: [Kind.word])]
        let model = LanguageRecoveryModel(
            actions: [Action.insert(kind: .close, at: 4), .delete(token: token)],
            expectations: expectations, diagnostics: [diagnostic],
            eventIdentity: { sequence, _ in "event-\(sequence)" },
            actionCost: { if case .insert = $0 { return 2 }; return 3 })
        #expect(model.events.map(\.id) == ["event-0", "event-1"])
        #expect(model.events.map(\.sequence) == [0, 1])
        #expect(model.events.map(\.expected) == [[.word, .close], [.word]])
        #expect(model.events.allSatisfy { $0.diagnosticIDs == [diagnostic.id] })
        #expect(model.totalCost == 5)
        #expect(model.expectations == expectations)
        #expect(model.actions.map(\.range) == [SourceRange(location: 4, length: 0), token.concreteRange])
    }
}
