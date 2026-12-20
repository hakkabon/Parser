import IncrementalParsing

public extension LanguageParserReuseMetrics {
    /// Projects the generic parser's existing counters without combining token
    /// work with syntax-node work. Native LR/chart evidence keeps its own
    /// engine-specific dimensions and does not pass through this conversion.
    ///
    /// The caller supplies the token total using the same EOF convention as
    /// `reusedTokenCount`; this projection neither removes nor synthesizes EOF.
    /// Strategy follows the execution flag even when an incremental run reuses
    /// nothing. Per-measurement strategy labels remain unspecified.
    /// - Precondition: `totalTokenCount >= reusedTokenCount`.
    func incrementalEvidence(totalTokenCount: Int) -> IncrementalExecutionEvidence {
        precondition(totalTokenCount >= reusedTokenCount)
        return .init(
            strategy: incremental ? .incremental : .full,
            measurements: [
                .init(dimension: .tokens, reused: reusedTokenCount,
                      rebuilt: totalTokenCount - reusedTokenCount),
                .init(dimension: .syntaxNodes, reused: reusedNodeCount,
                      rebuilt: parsedNodeCount),
            ])
    }
}
