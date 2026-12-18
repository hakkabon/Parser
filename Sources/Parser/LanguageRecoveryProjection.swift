import IncrementalParsing

public extension LanguageRecoveryAction where Token: ConcreteSyntaxToken, Token.Kind == TokenKind {
    /// Authored coordinates: insertions are zero-width and never change source.
    var range: SourceRange {
        switch self {
        case let .insert(_, offset): return SourceRange(location: offset, length: 0)
        case let .delete(token): return token.concreteRange
        }
    }
}

public extension LanguageConcreteSyntaxTree {
    /// Projects repairs without rewriting the parser tree or the authored tokens.
    /// The caller owns synthetic identity spelling and source-position lookup;
    /// token coordinates alone cannot reconstruct positions inside skipped trivia.
    init<Token: ConcreteSyntaxToken & Equatable>(
        root: LanguageSyntaxNode<NodeKind>, sourceTokens: [Token],
        recoveryActions: [LanguageRecoveryAction<TokenKind, Token>],
        missingIdentity: (Int, TokenKind, Int) -> TokenIdentity,
        insertionPosition: (Int) -> SourcePosition
    ) where Token.Kind == TokenKind, Token.Identity == TokenIdentity {
        let deleted = Set(recoveryActions.compactMap { action -> TokenIdentity? in
            if case let .delete(token) = action { return token.concreteIdentity }
            return nil
        })
        typealias Terminal = ConcreteSyntaxTerminal<TokenKind, TokenIdentity>
        var positioned: [(terminal: Terminal, order: Int)] = sourceTokens
            .filter { !$0.isEndOfInput }.enumerated().map { index, token in
                (Terminal(id: token.concreteIdentity, kind: token.concreteKind,
                          lexeme: token.concreteLexeme, range: token.concreteRange,
                          position: token.concretePosition,
                          disposition: deleted.contains(token.concreteIdentity) ? .skipped : .source), index)
            }
        for (sequence, action) in recoveryActions.enumerated() {
            guard case let .insert(kind, offset) = action else { continue }
            positioned.append((Terminal(
                id: missingIdentity(sequence, kind, offset), kind: kind, lexeme: "",
                range: SourceRange(location: offset, length: 0),
                position: insertionPosition(offset), disposition: .missing), sequence))
        }
        self.init(root: root, terminals: positioned.sorted { lhs, rhs in
            if lhs.terminal.range.location != rhs.terminal.range.location {
                return lhs.terminal.range.location < rhs.terminal.range.location
            }
            // Insertions precede authored tokens at the same boundary. Source
            // and skipped terminals retain their original order, independently
            // of their disposition (a strict ordering even for overlapping input).
            let leftMissing = lhs.terminal.disposition == .missing
            let rightMissing = rhs.terminal.disposition == .missing
            if leftMissing != rightMissing { return leftMissing }
            return lhs.order < rhs.order
        }.map(\.terminal))
    }
}

public extension LanguageRecoveryModel where Token: ConcreteSyntaxToken, Token.Kind == TokenKind {
    /// Associates repairs with parser expectations and diagnostics at their
    /// authored boundary. Identity and cost remain language/engine policy.
    init(actions: [LanguageRecoveryAction<TokenKind, Token>],
         expectations: [LanguageParseExpectation<TokenKind>],
         diagnostics: [LanguageParseDiagnostic<TokenKind>],
         eventIdentity: (Int, LanguageRecoveryAction<TokenKind, Token>) -> String,
         actionCost: (LanguageRecoveryAction<TokenKind, Token>) -> Int) {
        let expectedAt = Dictionary(grouping: expectations, by: \.offset)
        let diagnosticsAt = Dictionary(grouping: diagnostics, by: { $0.range.location })
        self.init(events: actions.enumerated().map { sequence, action in
            let offset = action.range.location
            var expected = (expectedAt[offset] ?? []).flatMap(\.kinds)
            if case let .insert(kind, _) = action, !expected.contains(kind) {
                expected.append(kind)
            }
            return LanguageRecoveryEvent(
                id: eventIdentity(sequence, action), sequence: sequence,
                action: action, expected: expected,
                diagnosticIDs: (diagnosticsAt[offset] ?? []).map(\.id), cost: actionCost(action))
        }, expectations: expectations)
    }
}
