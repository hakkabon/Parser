import IncrementalParsing
import Parser
import Testing

struct LanguageParserReuseEvidenceTests {
    @Test func emptyParsePreservesBothDimensions() {
        #expect(LanguageParserReuseMetrics.fullParse.incrementalEvidence(totalTokenCount: 0)
            == .init(strategy: .full, measurements: [
                .init(dimension: .tokens, reused: 0, rebuilt: 0),
                .init(dimension: .syntaxNodes, reused: 0, rebuilt: 0)]))
    }

    @Test func fullParseReportsAllTokensAndBuiltNodes() {
        let metrics = LanguageParserReuseMetrics(reusedNodeCount: 0, reusedTokenCount: 0,
                                                parsedNodeCount: 5, incremental: false)
        #expect(metrics.incrementalEvidence(totalTokenCount: 7)
            == .init(strategy: .full, measurements: [
                .init(dimension: .tokens, reused: 0, rebuilt: 7),
                .init(dimension: .syntaxNodes, reused: 0, rebuilt: 5)]))
    }

    @Test func partialReuseKeepsCountsAndUnspecifiedMeasurementStrategies() {
        let metrics = LanguageParserReuseMetrics(reusedNodeCount: 3, reusedTokenCount: 4,
                                                parsedNodeCount: 2, incremental: true)
        #expect(metrics.incrementalEvidence(totalTokenCount: 7)
            == .init(strategy: .incremental, measurements: [
                .init(dimension: .tokens, reused: 4, rebuilt: 3),
                .init(dimension: .syntaxNodes, reused: 3, rebuilt: 2)]))
    }

    @Test func completeReuseReportsNoRebuiltWork() {
        let metrics = LanguageParserReuseMetrics(reusedNodeCount: 5, reusedTokenCount: 7,
                                                parsedNodeCount: 0, incremental: true)
        #expect(metrics.incrementalEvidence(totalTokenCount: 7)
            == .init(strategy: .incremental, measurements: [
                .init(dimension: .tokens, reused: 7, rebuilt: 0),
                .init(dimension: .syntaxNodes, reused: 5, rebuilt: 0)]))
    }

    @Test func executionFlagAndCallerTokenConventionArePreserved() {
        let metrics = LanguageParserReuseMetrics(reusedNodeCount: 0, reusedTokenCount: 0,
                                                parsedNodeCount: 2, incremental: true)
        let withoutEOF = metrics.incrementalEvidence(totalTokenCount: 3)
        let withEOF = metrics.incrementalEvidence(totalTokenCount: 4)
        #expect(withoutEOF.strategy == .incremental)
        #expect(withoutEOF.measurements.first { $0.dimension == .tokens }?.rebuilt == 3)
        #expect(withEOF.measurements.first { $0.dimension == .tokens }?.rebuilt == 4)
        #expect(withoutEOF.measurements.first { $0.dimension == .syntaxNodes }
            == withEOF.measurements.first { $0.dimension == .syntaxNodes })
    }
}
