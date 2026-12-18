# Architecture

## Current implementation

`MQL5/Experts/Pulse75.mq5` is a single signal-only EA foundation. `OnInit` logs chart context and selected symbol properties, stores the current chart bar time, and reports successful initialization. `OnTick` compares the current chart bar time with the stored time and logs a new candle. The code does not yet implement signal rules, risk calculations, virtual positions, multi-timeframe contexts, or order submission.

## M0 MT5 history exporter v0.1

`MQL5/Scripts/PULSE75_ExportHistory.mq5` is independent from the EA. It defaults to the chart symbol, supports an explicit symbol override, and processes W1, D1, H4, H1, M15, and diagnostic M1 independently. Requested bars are configurable and capped at 100,000 per timeframe. Retry count/delay are bounded. The default positional start is 1, excluding the unfinished current candle.

The script checks series synchronization and calls `CopyRates`. MT5 places the oldest copied bar at the start of physical memory; the exporter writes that order after validating timestamps and OHLC. One timeframe failure does not stop the remaining exports. Each deterministic file is overwritten per symbol/timeframe. CSV header:

`symbol,timeframe,timestamp_epoch,timestamp_server,open,high,low,close,tick_volume,spread,real_volume`

Prices use actual symbol digits. The epoch is the MT5 datetime count in seconds; the accompanying `timestamp_server` string is kept in the platform's broker-server basis. No UTC conversion is applied or implied. Files are written in the MT5 sandbox at `MQL5/Files/PULSE75/exports/`; a consistent three-column metadata CSV records symbol properties, account properties, execution time, requested/returned/exported counts, endpoints, quality counters, completion status, and warnings. Unavailable properties are explicitly labeled.

`real_volume` is copied from the MT5 rate record without inference; zero is preserved when the source provides no real-volume value.

The script flags intervals longer than a nominal period as candidate gaps for investigation; it does not decide whether a gap is a closure or missing history. A bounded request is a sample, not proof of full history. Partial copies and synchronization issues are surfaced in metadata and the Experts log.

`tools/validate_export.py` checks schema, parseability, OHLC invariants, positive finite prices, nonnegative volume/spread fields, symbol/timeframe consistency, duplicate timestamps, chronological ordering, and candidate gaps. Duplicate timestamps and non-increasing order fail validation. Candidate gaps are reported for review and do not fail validation. It does not infer market closures.

## Validation design

- **Malformed records:** enforce the exact schema, parse every timestamp and numeric field, reject non-finite values, and require `low <= min(open,close) <= max(open,close) <= high`; volume/spread must parse and be nonnegative where semantics allow.
- **Duplicate timestamps:** require one row per `(symbol,timeframe,candle_time)`; report and fail validation on duplicates rather than silently deduplicating.
- **Ordering:** require strictly increasing timestamps after export; compare source ordering and report any repairs rather than hiding them.
- **Missing candles:** compare timestamp steps with the nominal timeframe calendar and report candidate gaps. Treat W1 boundaries and any broker/session conventions explicitly. A gap is an observation to investigate, not proof of missing data; do not synthesize candles.
- **Coverage:** report first and last timestamps, requested/returned/exported counts, candidate gaps, and status. Do not call history complete solely because MT5 returned rows.
- **Reproducibility:** retain a content hash, exporter version, symbol/timeframe, source terminal, and generation metadata; compare repeat exports for stable rows while accounting for history revisions.

## Later components

Potential later modules include data normalization, market structure, liquidity, AMD, FVG/CE, signals, risk, and virtual trade tracking. Create these only when their behavior is ready to implement and validate. Strategy contexts must request their own timeframes instead of depending on the visible chart period.

## Deriv public market-data API research (2026-12-18)

- The official docs identify `active_symbols` as a no-auth data call. New response fields are `underlying_symbol` (short identifier) and `underlying_symbol_name` (display name). A live public call on 2026-12-18 returned `underlying_symbol=R_75`, `underlying_symbol_name=Volatility 75 Index`, `pip_size=0.0001`, `market=synthetic_index`, and `submarket=random_index`.
- `ticks` takes a short symbol from `active_symbols`; `subscribe: 1` requests updates.
- `ticks_history` requires a symbol and `end`; it accepts optional `start`, `count`, and `style`. The new API default `count` is 1000 (legacy was 5000), so always send `count`. The server may return fewer ticks than requested. A live smoke query with `count=10` returned 10; a second page using `end=oldest_epoch-1` returned an older set of 10 with zero overlap. This verifies one cursor example only; production pagination must handle fewer rows, duplicates, and no progress with bounded loops.
- The official market-data workflow documents the public endpoint `wss://api.derivws.com/trading/v1/options/ws/public`. A live `ticks` subscription also returned a tick with symbol `R_75` and a subscription ID; the subscription was explicitly forgotten after the smoke check.
- Keep API and MT5 exports separate until instrument identity, precision, timestamp basis, and coverage are reconciled.

References: [active_symbols](https://developers.deriv.com/docs/data/active-symbols/), [ticks_history](https://developers.deriv.com/docs/data/ticks-history/), [ticks](https://developers.deriv.com/docs/data/ticks/), [ticks_history API comparison](https://developers.deriv.com/comparison/ticks-history/), [market-data workflow](https://developers.deriv.com/docs/workflows/).

MQL5 behavior references: [CopyRates](https://www.mql5.com/en/docs/series/copyrates), [SeriesInfoInteger](https://www.mql5.com/en/docs/series/SeriesInfoInteger), [FolderCreate](https://www.mql5.com/en/docs/files/foldercreate), [FileOpen](https://www.mql5.com/en/docs/files/fileopen).
