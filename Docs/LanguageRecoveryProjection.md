# CST and recovery projection ownership

`Parser.LanguageRecoveryProjection` owns the language-neutral projection from
parser actions to concrete terminals and recovery events. It does not parse a
second time, mutate source, or choose a repair.

- Authored tokens retain identities, spelling, ranges and positions.
- Deleted tokens remain visible as skipped terminals; EOF is not a terminal.
- Missing terminals have zero-width ranges. Repairs at one boundary retain
  action order and precede authored terminals at that boundary.
- Events retain action order and associate expectations and diagnostic IDs at
  the action's source offset. Lookup tables avoid scanning every diagnostic for
  every repair.

Kits supply missing-terminal identities, insertion positions, event identities
and repair costs through closures. This avoids another provider protocol and
allows reuse of existing source maps and identity policies. Positions within
trivia cannot be reconstructed accurately from token starts alone; the shared
projection deliberately does not invent a source map.

PL/0 delegates to these initializers. Its identity spelling, unit repair cost,
display labels and token-based insertion-position compatibility policy remain
in the kit. Parsing, semantic binding, compilation and repair choices are
unchanged. A caller with a complete source map can supply exact insertion
positions without changing the shared projection.

LL-Parsing continues to own rule-region caching, relocation and recovery replay.
Projection belongs in Parser because LL, LR and generalized engines can publish
these products without depending on an LL implementation.

`LanguageRecoveryProjectionTests` uses integer identities and a non-PL/0 token
kind to check ordering, EOF exclusion, missing/skipped ranges, position forwarding,
expectation/diagnostic association and configurable costs.
