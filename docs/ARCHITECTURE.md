# Architecture

## Current implementation

`MQL5/Experts/Pulse75.mq5` is the signal-only EA entry point. It integrates M2 through M6 descriptive analysis modules. M6 remains under active implementation validation; no module submits broker orders or modifies positions. The exporter remains a separate script.

## M2 market-data engine — complete

`MQL5/Include/PULSE75/MarketData.mqh` defines `CMarketDataEngine` and `P75Candle`. It supports W1, D1, H4, H1, and M15 independently. Initialization primes up to 256 closed bars per series; polling first checks each series' latest closed bar and copies a bounded window only after that timestamp advances. A per-timeframe timestamp cursor prevents the same closed bar from being published twice. `OnTick` and a one-second `OnTimer` call the same short polling path because MT5 can coalesce both event types.

The API exposes per-series state, the bounded historical cache, and newly published bars. It validates returned oldest-first ordering and candle fields, separates unavailable/synchronizing/empty/error/invalid/catch-up-window-exceeded states, and preserves native MT5 server-time values. No missing candles are synthesized and no timeframe is forward-filled to align it with another. An oversized catch-up is surfaced as `HISTORY_WINDOW_EXCEEDED` rather than advancing the cursor silently.

The EA logs published closed bars. M2 was accepted on the recorded user-reported 27/27 MT5 self-test and M5-chart candle-event evidence; the detailed evidence is in [M2 market data](research/M2_MULTITIMEFRAME_MARKET_DATA_2026-12-23.md).

## M0 MT5 history exporter v1.1

`MQL5/Scripts/PULSE75_ExportHistory.mq5` is a separate script for W1, D1, H4, H1, M15, and diagnostic M1. It defaults to the chart symbol and can take a symbol override. Default inputs are:

| Input | Default | Bound/meaning |
|---|---:|---|
| `InpRequestedBars` | 5,000 | Initial/latest page size |
| `InpBatchSize` | 1,000 | Each older page size |
| `InpMaxPagesPerTimeframe` | 20 | Includes the initial page; maximum 100 |
| `InpRetryCount` | 3 | Attempts per page; maximum effective value 10 |
| `InpRetryDelayMs` | 1,000 | Delay between attempts; maximum effective value 10,000 ms |
| `InpIncludeCurrentBar` | false | First request starts at bar position 1 by default |
| `InpEnablePagination` | true | Set false for a single initial page |
| `InpMaxTotalBars` | 20,000 | Per-timeframe cap; hard maximum 100,000 |
| `InpResumeExisting` | true | Resume only an exact matching checkpoint |

The first page uses the positional `CopyRates` overload to retrieve the most recent closed bars. Older pages use the date-and-count overload with a cursor one second earlier than the accumulated earliest candle. MQL5 documents that this overload returns bars with open times less than or equal to the supplied start date, and that copied data is laid out oldest-first in physical array memory. After each page, the exporter checks synchronization, validates strict page chronology and OHLC fields, rejects overlapping/non-progressing pages, and checkpoints the page before advancing the cursor. [CopyRates reference](https://www.mql5.com/en/docs/series/copyrates)

A short page does not automatically mean the broker boundary. The exporter retries while synchronization/history loading remains unresolved. It marks an available boundary only when a synchronized page remains at the timeframe-specific `SERIES_FIRSTDATE` across repeated observations. An empty request just before an observed local first date is also retried. `SERIES_SERVER_FIRSTDATE` and `SERIES_TERMINAL_FIRSTDATE` are symbol-wide dates, not per-timeframe coverage evidence; `SERIES_FIRSTDATE` is the timeframe-specific local series boundary. [SeriesInfoInteger reference](https://www.mql5.com/en/docs/series/SeriesInfoInteger), [series property definitions](https://www.mql5.com/en/docs/constants/tradingconstants/enum_series_info_integer)

### Resume and finalization

Completed pages are stored under `MQL5/Files/PULSE75/exports/resume/`, separately by symbol, timeframe, and page number. A key/value state file records exporter version, symbol/timeframe, all retrieval-affecting settings, page count, total rows, cursor, synchronization, attempts, retries, page boundaries, and errors. On resume, the exporter checks the configuration, each page file's schema/values/order, page count, accumulated rows, and exact cursor. Incompatible state returns `RESUME_STATE_INCOMPATIBLE` without silently mixing data. Orphan page files not referenced by the state are ignored and can be overwritten by the next attempt.

Final CSVs are written to a temporary file and renamed only after a configured cap or the observed terminal-series boundary is reached. Unresolved, empty, no-progress, or data-warning runs write `.partial.csv` and retain checkpoint files. Final statuses distinguish `COMPLETE_TO_AVAILABLE_BOUNDARY`, `COMPLETE_TO_CONFIGURED_LIMIT`, `PARTIAL_HISTORY_SYNCHRONIZED`, `SYNC_UNRESOLVED`, `NO_PROGRESS`, `PARTIAL_WITH_DATA_WARNINGS`, `RESUME_STATE_INCOMPATIBLE`, and `FAILED`. Configured-limit completion is not a claim of complete history. Available-boundary completion is limited to the currently available terminal series, not a guarantee of all broker-server history.

Per-timeframe metadata includes requested/actual bars, page count, average/maximum page size, page boundary summary, retry/error data, synchronization before/after, timeframe/server/terminal first dates, series bar count, last bar date, current-bar configuration, boundary scope, termination reason, quality checks, and warnings.

Output header:

`symbol,timeframe,timestamp_epoch,timestamp_server,open,high,low,close,tick_volume,spread,real_volume`

Prices use symbol digits. Timestamp text remains MT5 broker-server time. `timestamp_epoch` preserves the MT5 datetime integer representation; no UTC conversion is applied or implied. `real_volume=0` is preserved where supplied.

The implementation compiles with MetaEditor at 0 errors and 0 warnings. The 2026-12-23 paginated MT5 export completed for W1/D1/H4 at the available terminal boundary and for H1/M15/M1 at the configured 20,000-bar limit; all six exported CSVs passed structural validation. Controlled H4 interruption and checkpoint recovery were verified: two saved pages resumed and the final 14-page/17,456-bar export reached the available terminal boundary. The available terminal boundary is not a broker-wide history completeness claim. Expansion beyond the H1/M15/M1 configured cap remains outstanding.

## Offline validation

`tools/validate_export.py` checks exact CSV schema, finite positive prices, OHLC invariants, nonnegative volume/spread, symbol/timeframe consistency, epoch/text encoding, duplicate timestamps, order, and candidate gaps. `validate_pages` checks per-page structure, newest-to-oldest ordering, progress, overlaps, candidate gaps across boundaries, short pages, and empty pages. `validate_resume_state` checks required checkpoint keys, configuration compatibility, page count, page-file validity, accumulated row count, and cursor alignment.

Structural validity, retrieval status, and historical coverage are separate outputs. A candidate gap is a timestamp jump greater than the nominal period; it may reflect market/session behavior and is not automatically a missing candle. Zero candidate gaps do not prove completeness. A `COMPLETE_TO_CONFIGURED_LIMIT` result is complete only to a configured cap; an observed terminal-series boundary is not necessarily the broker's full history boundary.

## Deriv API research

The public `active_symbols` smoke test matched `Volatility 75 Index` to API symbol `R_75`. Two 10-tick `ticks_history` calls advanced the `end` cursor without overlap. This is not a production ingestion pipeline or a continuity/completeness proof. Keep Deriv API and MT5 adapters separate until timestamp basis and instrument data are reconciled. See official [active symbols](https://developers.deriv.com/docs/data/active-symbols/), [ticks history](https://developers.deriv.com/docs/data/ticks-history/), [ticks](https://developers.deriv.com/docs/data/ticks/), and [API comparison](https://developers.deriv.com/comparison/ticks-history/).

## M6 liquidity, FVG and CE — implementation in progress

`M6Types.mqh` defines bounded record/event types. `LiquidityEngine.mqh` accepts confirmed M4 swings, clusters equal highs/lows within configured tick tolerance, and runs penetration/reclaim state. `FVGEngine.mqh` detects three contiguous closed-candle gaps, calculates the unrounded midpoint, and advances the directional lifecycle. `LiquidityFVGEngine.mqh` coordinates independent W1/D1/H4/H1/M15 instances from M2 cache/update records. M4 processes a candle before M6; M6 evaluates prior levels first and then admits same-candle M4 confirmations, so new levels cannot be swept on their confirmation bar. H4 events can carry the M5 AMD state as a read-only annotation.

EA inputs expose equal-level tolerance, minimum cluster members, minimum sweep ticks, reclaim window, minimum FVG ticks, and bounded per-timeframe capacities. Defaults are one tick, two members, one tick, one subsequent closed candle, one tick, 128 levels and 256 FVGs. A timestamp discontinuity makes active/pending liquidity and active FVG state unavailable; no candles are synthesized. Terminal records are evicted oldest-first only when storage is full; if no terminal slot is available, a capacity event is emitted. Computations and events remain descriptive price-pattern hypotheses, not signal or execution instructions.

The EA emits a status record for every supported timeframe when its M6 status changes, with readiness/reason, replayed bar count, last M6 cursor, and retained record counts. For each M2 closed-candle update accepted by M4 it emits one M6 summary with processing result, record counts, liquidity events, FVG transitions and capacity/data-gap warnings. The summary is not an event signal; zero events is a valid processed result. Startup replay remains silent as live event publication.

`PULSE75_TestLiquidityFVG.mq5` exercises the production coordinator's shared feed core using a compile-time-only synthetic record seam (`PULSE75_M6_TESTING`). It does not maintain a second detector implementation. It contains 52 assertions; the user reports 52/0 execution on V75 H4 in active MT5 on 2026-12-24 at 13:16:25, with no signals or orders submitted. The previous 40-check run failed because one assertion counted an independent FVG formation as part of the target bearish FVG lifecycle; object-ID filtering corrected the test without changing production calculations. `tests/test_liquidity_fvg_reference.py` remains an independent Python oracle; the current Python suite passes 69 tests. Retained MetaEditor compiled the current EA and 52-check test with 0 errors and 0 warnings. Production initialization has been demonstrated on V75 M15, but complete five-timeframe closed-candle processing remains unconfirmed. Per-candle summaries include a timestamp-gap flag even when no active records require invalidation. See [M6 research](research/M6_LIQUIDITY_FVG_CE.md).

## Later components

Market structure, liquidity, AMD, FVG/CE, signals, and virtual trade tracking should be added only after data behavior is verified and each module has a testable contract.

# M3 hypothetical risk layer

`RiskTypes.mqh` defines input, instrument-context and result structures. `RiskCalculator.mqh` owns deterministic validation, buffered hypothetical prices, a 1% budget, volume-grid flooring, and setup-capacity decisions. `InstrumentRiskContext.mqh` reads live symbol/account properties and calls `OrderCalcProfit()` at one lot and then at the selected volume. Final results distinguish gross buffered-target reward, explicit modeled costs, net reward, selected-volume stop loss, actual risk percentage, and R:R. It contains no order submission or modification calls. The EA currently loads/logs the risk context at initialization; a future signal module can request a calculation when it has a complete hypothetical setup.

The initial risk reference is `ACCOUNT_EQUITY`. The three-slot function only checks a supplied active count; it does not maintain setup state. `OrderCalcMargin()` is intentionally separate from stop-loss risk and is not used to derive position size. Price buffers and explicit extra cost assumptions must be supplied by a caller; zero extra cost means costs are omitted.

## M4 market structure layer

`SwingDetector.mqh` accepts only M2 closed `P75Candle` inputs and confirms a strict two-left/two-right pivot after the second right bar closes. `MarketStructure.mqh` silently replays each timeframe cache when that M2 series becomes ready, then processes its queued and future M2 updates. Replay stops before the pending update tail so those closed bars are still published once. Repeated initialization preserves existing state. Each `CMarketStructureSeries` has an independent detector, bounded swing store, bias, protected reference and duplicate-break state. `StructureTypes.mqh` defines IDs and event records. The EA logs confirmed swings and structure events outside the core state machine. M4 contains no signal or broker execution logic.

The implementation labels equal swings separately and leaves incomplete/conflicting pairs as `UNKNOWN`. BOS continues only an established bias through an unbroken HH/LL; CHoCH close-breaks the protected HL/LH, invalidates that reference and leaves bias `UNKNOWN` pending an opposite confirmed pair. Wicks do not trigger structural breaks.

## M5 AMD state machine — implementation pending runtime acceptance

`AMDTypes.mqh` defines price-pattern sequence and transition records. `AMDRangeDetector.mqh` builds a frozen H4 envelope from four alternating, confirmed M4 swings and measures close containment plus diagnostic Wilder ATR(14). `AMDStateMachine.mqh` requires a one-tick range sweep, same/next-bar close reclaim, aligned post-reclaim M4 BOS, and two consecutive closes outside the opposite boundary before confirming distribution. Gaps and failed sequences remain explicit; completed distribution records are immutable. The rules are documented in [the M5 research specification](research/M5_AMD_STATE_MACHINE.md).

`AMDEngine.mqh` owns an independent H4 stream and reuses M2 closed candles and M4 confirmed structure. Read-only `SwingCount`/`GetSwing` accessors expose existing M4 history; they do not alter M4 calculations. The EA processes M4 first and then passes the same H4 candle, structure snapshot, and events into M5. It logs state transitions only; M5 adds no signal or broker execution. Current Python reference tests pass, while MetaEditor and active MT5 acceptance remain pending.
