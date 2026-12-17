# Architecture

## Current implementation

`MQL5/Experts/Pulse75.mq5` is a single signal-only EA foundation. `OnInit` logs chart context and selected symbol properties, stores the current chart bar time, and reports successful initialization. `OnTick` compares the current chart bar time with the stored time and logs a new candle. The code does not yet implement signal rules, risk calculations, virtual positions, multi-timeframe contexts, or order submission.

## Initial data export design (M0)

Implement an MQL5 script or other small exporter only after selecting a reproducible MT5 history source and validating its behavior. Keep the first export path independent from EA signal logic.

For each of W1, D1, H4, H1, and M15, request rates for the exact broker symbol `Volatility 75 Index`, check the copy result and series ordering, and write a separate CSV plus a metadata/coverage report. Proposed CSV columns:

`symbol,timeframe,candle_time_utc,open,high,low,close,tick_volume,spread,real_volume`

The timestamp should be ISO 8601 UTC. MT5 bar times and the terminal's broker/server time basis must be verified and documented before conversion; retain the original timestamp/timezone basis in export metadata so UTC conversion is auditable. Use invariant decimal formatting, explicit UTF-8 encoding, stable column order, and deterministic sorting. Do not silently replace prior exports; include a generation timestamp and source/build metadata or use versioned output names.

Keep raw exports outside Git (for example `data/raw/`) and keep transformations separate (`data/processed/`). Store symbol, timeframe, requested/returned range, row count, terminal/build, export version, timestamp convention, and any limitations in a sidecar manifest.

## Validation design

- **Malformed records:** enforce the exact schema, parse every timestamp and numeric field, reject non-finite values, and require `low <= min(open,close) <= max(open,close) <= high`; volume/spread must parse and be nonnegative where semantics allow.
- **Duplicate timestamps:** require one row per `(symbol,timeframe,candle_time)`; report and fail validation on duplicates rather than silently deduplicating.
- **Ordering:** require strictly increasing timestamps after export; compare source ordering and report any repairs rather than hiding them.
- **Missing candles:** compare timestamp steps with the nominal timeframe calendar and report candidate gaps. Treat W1 boundaries and any broker/session conventions explicitly. A gap is an observation to investigate, not proof of missing data; do not synthesize candles.
- **Coverage:** report first and last timestamps, row count, requested range, expected calendar range, candidate gaps, and percentage coverage under a documented calendar rule. Do not call history complete solely because MT5 returned rows.
- **Reproducibility:** retain a content hash, exporter version, symbol/timeframe, source terminal, and generation metadata; compare repeat exports for stable rows while accounting for history revisions.

## Later components

Potential later modules include data normalization, market structure, liquidity, AMD, FVG/CE, signals, risk, and virtual trade tracking. Create these only when their behavior is ready to implement and validate. Strategy contexts must request their own timeframes instead of depending on the visible chart period.
