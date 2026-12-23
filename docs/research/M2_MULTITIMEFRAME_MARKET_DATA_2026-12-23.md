# M2 multi-timeframe market-data engine

Research and implementation record — 2026-12-23 (Africa/Nairobi project context).

## Objective and scope

Provide a reusable MQL5 data component for the PULSE75 EA across W1, D1, H4, H1, and M15. The component reads bounded closed-bar history, caches the latest bars, detects independent timeframe progress, catches up available closed bars, and reports explicit series/data states. It does not calculate structure, AMD, entries, risk, or trades.

## Source register

Accessed 2026-12-23. Platform claims below follow the platform references; academic sources inform data interpretation rather than MQL5 behavior.

| Source | Relevant finding | Limit |
|---|---|---|
| MetaQuotes, [CopyRates](https://www.mql5.com/en/docs/series/copyrates) | Positional `CopyRates(..., start_pos=1, ...)` begins with the most recently closed bar; copied data is physically oldest-first regardless of array series flag. `-1` can mean history is not ready and the request has initiated loading. Date/count requests include bars whose open time is at or before the date. | Returned availability is terminal history at request time, not proof of complete server history. |
| MetaQuotes, [SeriesInfoInteger](https://www.mql5.com/en/docs/series/seriesinfointeger) and [history properties](https://www.mql5.com/en/docs/constants/tradingconstants/enum_series_info_integer) | `SERIES_SYNCHRONIZED` and `SERIES_BARS_COUNT` provide separate synchronization and series-count observations. `SERIES_FIRSTDATE` is timeframe-specific; server/terminal first dates are symbol-wide. | These values can change as history loads and do not certify broker-wide completeness. |
| MetaQuotes, [iTime](https://www.mql5.com/en/docs/series/itime) | A bar open time can be queried by shift; shift 1 denotes the latest closed bar and zero indicates an unsuccessful request. | It is a query, not an event queue or history completeness check. |
| MetaQuotes, [event handling](https://www.mql5.com/en/docs/basis/function/events) and [program running](https://www.mql5.com/en/docs/runtime/running) | EAs receive chart events; NewTick events and timer events are coalesced when an event is already queued or executing. Timers must be stopped on deinitialization. | Polling must remain short; polling does not make every intermediate callback observable. |
| MetaQuotes, [Strategy Tester real and generated ticks](https://www.metatrader5.com/en/terminal/help/algotrading/tick_generation) | Tester bars/ticks may be real or generated from minute data; a missing tick series can cause generated tester ticks. | A tester pass is not evidence about live terminal history provenance. |
| Y. Aït-Sahalia, J. Fan, D. Xiu, “High-Frequency Covariance Estimates With Noisy and Asynchronous Financial Data” (2010), [paper](https://fan.princeton.edu/sites/g/files/toruqf5476/files/documents/HighFreqVol.pdf) | Asynchronous observations and microstructure noise affect high-frequency estimation; synchronization methods involve assumptions and information trade-offs. | The study concerns multivariate financial covariance and does not prescribe synchronization for a single MT5 synthetic-index candle series. |
| Y. Kong, Y. Liu, Y. Wu, “Data Synchronization at High Frequencies” (2025 preprint), [arXiv](https://arxiv.org/abs/2507.12220) | Asynchronous high-frequency data and stale values can affect downstream inference; synchronization is a modeling decision. | A preprint and a different multi-asset setting; used as a caution, not as validated V75 evidence. |
| D. H. Bailey, J. Borwein, M. López de Prado, Q. J. Zhu, “The Probability of Backtest Overfitting” (2017), [eScholarship record](https://escholarship.org/uc/item/4w1110bb) | Repeated strategy selection on finite samples can make ordinary holdout estimates misleading; chronological validation and search accounting matter downstream. | This is a later validation concern, not a market-data engine algorithm. |

## Evidence and terminology

- **Platform fact:** MQL5 shift 0 is the currently forming bar; this engine requests from shift 1 and labels all cached/updated candles as closed-bar observations.
- **Platform fact:** physical `CopyRates` order is oldest to newest. The engine verifies strict timestamp increase before reading or caching any returned page.
- **Platform fact:** a failed request can coincide with history synchronization. A zero result is called `EMPTY` only when the series reports synchronized and zero bars; otherwise the state remains `SYNCING` or `ERROR`.
- **Data policy:** all candle times remain native `datetime` values in MT5 broker-server representation. No UTC conversion or cross-timeframe timestamp alignment is applied.
- **Data policy:** an absent timestamp is not filled, forward-carried, or treated as a fabricated candle. Bars MT5 actually returns are the only bars cached.
- **Research caution:** asynchronous series must not be silently aligned by carrying a stale value into another timeframe. Strategy modules must choose an explicit as-of rule later and use only bars closed by the decision timestamp.
- ICT/SMC and AMD are out of scope; their interpretation is not needed to specify data acquisition.

## Specification and chosen design

`MQL5/Include/PULSE75/MarketData.mqh` owns a `CMarketDataEngine`. The EA owns one engine instance and polls it from both `OnTick` and a one-second timer. Polls are quick: each of five series first checks `iTime(symbol, timeframe, 1)`; unchanged series do not call `CopyRates`.

On initialization and when history first becomes available, the engine loads at most 256 closed bars for each timeframe. Once a series advances, it copies the newest bounded 256 closed bars, finds the last processed timestamp, and publishes each strictly newer bar once, oldest-first. A prior cursor outside that window produces `HISTORY_WINDOW_EXCEEDED`; the engine does not silently jump its cursor. The fixed window bounds memory and work, but it also defines the catch-up limit.

Each candle carries symbol, timeframe, timestamp, OHLC, tick volume, spread, real volume, and a validity boolean. Validation checks positive finite OHLC, high/low containment, nonnegative volume/spread, positive timestamp, and strict order. Each series reports `UNAVAILABLE`, `SYNCING`, `EMPTY`, `READY`, `ERROR`, `INVALID_DATA`, or `HISTORY_WINDOW_EXCEEDED`.

The engine exposes the historical cache, last processed time, status, and newly published bars. The EA currently logs new closed bars and does not feed them to a strategy. W1/D1/H4/H1/M15 state is independent; no common clock, interpolation, bar fabrication, or assumption of equal candle timestamps is introduced.

## Edge cases and tests

| Case | Expected handling |
|---|---|
| Symbol cannot be selected | `UNAVAILABLE`; no price data is claimed. |
| CopyRates returns -1 while series is unsynchronized | `SYNCING`; timer polls again. |
| Synchronized series has no closed bars (`SERIES_BARS_COUNT <= 1`) | `EMPTY`, distinct from unavailable or still loading. |
| CopyRates returns zero while count/sync do not prove empty | Keep `SYNCING`; do not call it valid empty history. |
| Oldest-first ordering fails | `ERROR`; reject the copied window. |
| Invalid OHLC, timestamp, volume, or spread | `INVALID_DATA`; reject the seed/update batch. |
| Several bars form while callbacks are coalesced | Publish all bars after the prior cursor in the bounded returned window, oldest-first. |
| Same closed bar is seen by both timer and tick polls | Timestamp cursor prevents duplicate publication. |
| Cursor falls outside the 256-bar catch-up window | `HISTORY_WINDOW_EXCEEDED`; no silent cursor advance. |
| Time gap or missing nominal interval | Preserve the returned bars and their timestamps; do not synthesize a candle. |
| Timeframes close at different times | Update independently; no forced alignment. |
| Current forming candle | Excluded by shift 1. |

`MQL5/Scripts/PULSE75_TestMarketData.mq5` is a deterministic MQL5 self-test for timeframe slots, OHLC validation, physical ordering, duplicate timestamps, cursor lookup within and beyond 256 bars, closed timestamp progression, and synchronization/empty/error classification. It uses the same pure helper functions used by the engine. Both the EA and this self-test compile in MetaEditor with 0 errors and 0 warnings. The self-test has not yet been run in MT5. The user reports that the EA initialized and detected new candles on an M5 chart; that is chart-level runtime evidence only and does not verify all five caches, their states, or the new engine's duplicate/catch-up behavior. M2 remains in progress until the self-test is run and active MT5 logs demonstrate per-timeframe initialization, closed-bar updates, and recovery behavior.

## Known limitations and acceptance gate

- Active MT5 history can be incomplete even when synchronized; this module is a reader, not a coverage certification tool.
- The 256-bar cache/catch-up window is bounded. A longer absence of processing requires explicit recovery and is surfaced as `HISTORY_WINDOW_EXCEEDED`.
- A `READY` status means usable returned data was read; it does not mean the series is contiguous or complete.
- A synchronized positive CopyRates result is accepted only when the timeframe also reports `SERIES_SYNCHRONIZED`; partial results during series construction stay `SYNCING`.
- The engine uses a timer fallback but cannot promise exact event delivery timing. Terminal/UI delay and history download timing remain observable runtime dependencies.
- Runtime testing must cover all five timeframe states, next-closed-bar updates, an empty/unavailable distinction, gaps, repeat polling, and bounded-catch-up failure. Until then, M2 is not complete.
- The EA remains signal-only. No strategy rules or order APIs were added.
