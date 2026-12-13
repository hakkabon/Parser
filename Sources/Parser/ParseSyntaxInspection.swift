import IncrementalParsing

/// An optional query on an existing analysis session. It must not start another
/// parse or claim that a recovered/partial forest is the original accepted CST.
public protocol ParseSyntaxInspectionSession: Sendable {
    func inspectSyntax() async throws -> ParseSyntaxInspection?
}

/// Bounded, read-only outline of a native forest in original UTF-16 coordinates.
/// Rows are occurrences: shared graph nodes may appear under several parents.
/// Row IDs are local to this snapshot; nodeID retains the native graph identity.
/// Limits are clamped to 100,000 rows and 512 visible levels. tokenText queries
/// original token indices, never repaired-stream positions or invented IDs.
public struct ParseSyntaxInspection: Sendable, Equatable {
    public enum Coverage: String, Sendable { case complete, recovered, partial }
    public struct Row: Identifiable, Sendable, Equatable {
        public enum Kind: String, Sendable { case rule, terminal, alternatives, alternative, cycle }
        public let id: Int
        public let nodeID: String
        public let label: String
        public let range: SourceRange
        public let depth: Int
        public let kind: Kind
        public let missing: Bool
        public let lexeme: String?
    }
    public let revision: SourceRevision
    public let coverage: Coverage
    public let rows: [Row]
    public let deletedRanges: [SourceRange]
    public let truncated: Bool

    public init(forest: ParseForestSnapshot, sourceMap: ParseRecoverySourceMap,
                revision: SourceRevision, coverage: Coverage,
                maximumRows: Int = 5_000, maximumDepth: Int = 128,
                transparentNonterminals: Set<String> = [],
                tokenText: (Int) -> String? = { _ in nil }) {
        self.revision = revision
        self.coverage = coverage
        deletedRanges = sourceMap.editRanges.filter { $0.length > 0 }
        let nodes = Dictionary(forest.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let edges = Dictionary(grouping: forest.edges, by: \.parent).mapValues { edges in
            edges.compactMap { nodes[$0.child] }.sorted {
                ($0.leftExtent, $0.rightExtent, $0.id) < ($1.leftExtent, $1.rightExtent, $1.id)
            }
        }
        let rowLimit = max(0, min(maximumRows, 100_000))
        let depthLimit = max(0, min(maximumDepth, 512))
        let workLimit = max(1, rowLimit) * 32
        var result: [Row] = []
        var limited = false
        var work = 0
        // Bound graph visits too: transparent nodes and DAG expansion must not
        // bypass the visible-row budget. No recursion or tree enumeration.
        enum Visit { case enter(String, Int, Bool), leave(String) }
        let roots = forest.roots.compactMap { nodes[$0] }.sorted {
            ($0.leftExtent, $0.rightExtent, $0.id) < ($1.leftExtent, $1.rightExtent, $1.id)
        }
        var pending = roots.prefix(workLimit).reversed().map { Visit.enter($0.id, 0, false) }
        if roots.count > workLimit { limited = true }
        var active: Set<String> = []
        while let visit = pending.popLast() {
            switch visit {
            case .leave(let id): active.remove(id)
            case .enter(let id, let depth, let alternative):
                guard result.count < rowLimit, depth <= depthLimit,
                      work < workLimit else { limited = true; break }
                work += 1
                guard let node = nodes[id], let range = sourceMap.sourceRange(
                    leftExtent: node.leftExtent, rightExtent: node.rightExtent) else { limited = true; continue }
                if active.contains(id) {
                    result.append(.init(id: result.count, nodeID: id, label: "Cycle reference",
                        range: range, depth: depth, kind: .cycle, missing: false, lexeme: nil))
                    continue
                }
                active.insert(id)
                pending.append(.leave(id))
                let children = edges[id, default: []]
                let ambiguous = children.filter { $0.kind == .packed }.count > 1
                let kind: Row.Kind?
                let label: String
                if alternative { kind = .alternative; label = "Alternative" }
                // Trust the grammar producer's generated-rule metadata, never
                // a label-prefix heuristic. Named empty rules remain visible;
                // zero-width epsilon leaves are not source or missing tokens.
                else if node.kind == .symbol && !transparentNonterminals.contains(node.label ?? "") {
                    kind = .rule; label = node.label ?? "Rule"
                }
                else if node.kind == .token && node.rightExtent > node.leftExtent {
                    kind = .terminal; label = node.label ?? "Token"
                }
                else if ambiguous { kind = .alternatives; label = "Ambiguous alternatives" }
                else { kind = nil; label = "" }
                if let kind {
                    let missing = node.kind == .token && node.rightExtent == node.leftExtent + 1
                        && sourceMap.tokens.indices.contains(node.leftExtent)
                        && sourceMap.tokens[node.leftExtent].originalTokenIndex == nil
                    result.append(.init(id: result.count, nodeID: id, label: label,
                        range: range, depth: depth, kind: kind, missing: missing,
                        lexeme: node.kind == .token && node.rightExtent == node.leftExtent + 1
                            ? sourceMap.originalTokenIndex(at: node.leftExtent).flatMap(tokenText) : nil))
                }
                let childDepth = kind == nil ? depth : depth + 1
                let available = max(0, workLimit - pending.count)
                if children.count > available { limited = true }
                for child in children.prefix(available).reversed() {
                    pending.append(.enter(child.id, childDepth, ambiguous && child.kind == .packed))
                }
            }
        }
        rows = result
        truncated = limited
    }
}
