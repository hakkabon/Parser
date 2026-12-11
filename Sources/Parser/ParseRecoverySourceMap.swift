import IncrementalParsing

/// Original-source coordinates for a repaired token stream. Repair positions
/// refer to the evolving stream, not the original input. Replay that convention
/// once here so engines and language kits cannot each interpret it differently.
public struct ParseRecoverySourceMap: Equatable, Sendable {
    public struct Token: Equatable, Sendable {
        /// Nil means the parser inserted this token. It has an anchor but no
        /// source identity; clients must not manufacture declarations from it.
        public let originalTokenIndex: Int?
        public let range: SourceRange
    }
    public enum MappingError: Error, Equatable, Sendable {
        case invalidOriginalRanges
        case invalidEditIndex(Int)
    }
    public let tokens: [Token]
    /// One original-source range per edit, in replay order, including deletions.
    public let editRanges: [SourceRange]
    public let endOfInputOffset: Int

    public init(originalTokenRanges: [SourceRange], endOfInputOffset: Int,
                edits: [RecoveryEdit] = []) throws {
        guard endOfInputOffset >= 0 else { throw MappingError.invalidOriginalRanges }
        var boundary = 0
        for range in originalTokenRanges {
            guard range.location >= boundary, range.upperBound <= endOfInputOffset else {
                throw MappingError.invalidOriginalRanges
            }
            boundary = range.upperBound
        }
        var mapped = originalTokenRanges.enumerated().map {
            Token(originalTokenIndex: $0.offset, range: $0.element)
        }
        var ranges: [SourceRange] = []
        for edit in edits {
            switch edit {
            case .insert(_, let index):
                guard index >= 0, index <= mapped.count else { throw MappingError.invalidEditIndex(index) }
                let offset = index < mapped.count ? mapped[index].range.location : endOfInputOffset
                let range = SourceRange(location: offset, length: 0)
                mapped.insert(.init(originalTokenIndex: nil, range: range), at: index)
                ranges.append(range)
            case .delete(_, let index):
                guard mapped.indices.contains(index) else { throw MappingError.invalidEditIndex(index) }
                ranges.append(mapped.remove(at: index).range)
            case .skip(let terminals, let index):
                guard index >= 0, index <= mapped.count, terminals.count <= mapped.count - index else {
                    throw MappingError.invalidEditIndex(index)
                }
                let upper = index + terminals.count
                let start = index < mapped.count ? mapped[index].range.location : endOfInputOffset
                let end = upper > index ? mapped[upper - 1].range.upperBound : start
                ranges.append(.init(start, end))
                mapped.removeSubrange(index..<upper)
            }
        }
        tokens = mapped
        editRanges = ranges
        self.endOfInputOffset = endOfInputOffset
    }

    public func originalTokenIndex(at repairedIndex: Int) -> Int? {
        guard tokens.indices.contains(repairedIndex) else { return nil }
        return tokens[repairedIndex].originalTokenIndex
    }

    /// Envelope of surviving original token indices. Inserted tokens have no
    /// identity and an all-inserted extent returns nil. Deleted indices inside
    /// the envelope are not restored; this is a boundary, not a token replay.
    public func originalTokenExtent(leftExtent: Int, rightExtent: Int) -> Range<Int>? {
        guard leftExtent >= 0, rightExtent >= leftExtent, rightExtent <= tokens.count else { return nil }
        let extent = tokens[leftExtent..<rightExtent]
        guard let first = extent.lazy.compactMap(\.originalTokenIndex).first,
              let last = extent.reversed().lazy.compactMap(\.originalTokenIndex).first else { return nil }
        return first..<(last + 1)
    }

    /// Maps a forest's half-open token extent to a source envelope. Deleted
    /// text inside the envelope remains source text; this does not claim that
    /// the span is unchanged. Individual inserted tokens have zero-width anchors.
    public func sourceRange(leftExtent: Int, rightExtent: Int) -> SourceRange? {
        guard leftExtent >= 0, rightExtent >= leftExtent, rightExtent <= tokens.count else { return nil }
        let start = leftExtent < tokens.count ? tokens[leftExtent].range.location : endOfInputOffset
        let end = rightExtent > leftExtent ? tokens[rightExtent - 1].range.upperBound : start
        return .init(start, end)
    }
}
