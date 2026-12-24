# M6 liquidity, FVG and Consequent Encroachment engine

Research and implementation contract — 2026-12-24 (Africa/Nairobi)

## Status and scope

This is the M6 specification and implementation record for `feat/m6-liquidity-fvg-ce`, based on complete M5 commit `e03d77a`. M6 source and independent Python references are present. The user-reported 40-check active-terminal test had 39 passes and one failure caused by an overbroad assertion. The corrected 52-check test passed in active MT5 on V75 H4 on 2026-12-24 at 13:16:25, with no signals or orders submitted. Retained MetaEditor compiled the current EA and corrected 52-check test with 0 errors and 0 warnings each. Production initialization is demonstrated on V75 M15; full five-timeframe candle processing remains unconfirmed. M6 classifies chart-price levels and gaps; it does not assert that orders are present at a level, that an actor intended a sweep, or that any pattern predicts returns. It creates no signal, order, or virtual position.

## Implementation and current evidence

- `MQL5/Include/PULSE75/M6Types.mqh` defines M6 configuration, level/FVG/event records and stable identifiers.
- `LiquidityEngine.mqh` accepts confirmed swings, applies bounded same-side cluster membership, evaluates closed-candle penetration/reclaim, and marks active state unavailable on a timestamp discontinuity.
- `FVGEngine.mqh` detects contiguous three-candle gaps, validates tick-grid boundaries and minimum width, retains full-precision CE, applies directional lifecycle ordering, and marks active zones unavailable across a data gap.
- `LiquidityFVGEngine.mqh` owns independent W1/D1/H4/H1/M15 instances. It replays only the M2 cache prefix before any queued update tail, processes M4-confirmed swings after evaluating the same candle, and carries the M5 AMD state only as a read-only H4 event annotation.
- `Pulse75.mq5` attempts idempotent M6 initialization during `OnInit()` and each `PollMarketData()` call. The coordinator reports readiness independently for each timeframe using M2 series and M4 structure gates. For an update, the call order is `OnTick()`/`OnTimer()` → `PollMarketData()` → `CMarketStructureEngine::ProcessCandle()` → optional H4 AMD update → `CM6Engine::ProcessCandle()`; M6 runs only after M4 accepts that closed candle. Configurable inputs match the documented defaults and capacities.
- Initialization diagnostics are emitted per timeframe when status changes. They include symbol, timeframe, ready flag, status/reason, startup replay count, last processed closed-candle timestamp, and retained liquidity/FVG counts.
- Each accepted or rejected M6 call after M4 processes a new closed candle emits one compact summary with result/reason, timeframe cursor, record counts, new liquidity event count, FVG transition count, capacity/data-gap warning counts, and an explicit timestamp-gap flag. The flag is reported even when no active records require invalidation. Startup replay events remain suppressed; a processed candle with zero events still has a summary.
- The MQL self-test defines `PULSE75_M6_TESTING` and calls a test-only coordinator adapter that enters the same `FeedCore` used by production. The seam accepts synthetic candle/swing records, allowing deterministic replay-order, duplicate-cursor, and timeframe-isolation tests without a parallel detection implementation. It does not replace testing the real M2/M4 adapters or MT5 runtime. The corrected script contains 52 checks.
- Python suite after focused invalidation regressions: **69 passed**, including 24 M6 reference tests. Python syntax compilation passed. `git diff --check` passed after the source and documentation updates.
- Static checks: recursive MQL include audit found 17 reachable files and 0 missing includes. Broker order-submission and position-modification API scan found no prohibited calls.
- Retained MetaEditor compile results for current `Pulse75.mq5` and corrected `PULSE75_TestLiquidityFVG.mq5`: **0 errors, 0 warnings** for each. This verifies compilation of the checked-out sources, not active-terminal deployment or runtime integration.
- User-provided standalone MQL5 runtime evidence on V75 H4 (2026-12-24 11:31:31.370): `checks=17 failures=0`; the line states no signals or orders submitted. This applies to the older 17-check version only.
- User-provided active-terminal run on 2026-12-24 at 12:54:42.140–42.141: the 40-check version reported 39 passes and 1 failure, `bearish invalidation can occur without false mitigation or fill`.
- User-provided active-terminal run on V75 H4 on 2026-12-24 at 13:16:25: corrected test reported `checks=52 failures=0; no signals or orders submitted`.

## Bearish invalidation failure investigation

The failing fixture formed a bearish FVG with `lower=99.98`, `upper=100.00`, and `CE=99.99`. Its invalidation candle was O=100.02, H=100.03, L=100.01, C=100.02. The close was beyond the bearish invalidation boundary (`upper + half tick`), while the full candle range remained above the zone (`low > upper`), so the target FVG correctly emitted only `FVG_INVALIDATED`; it did not emit mitigation, CE or fill.

The engine's rolling three-candle window also recognized a distinct bullish one-tick FVG from the prior middle candle and the invalidation candle. `CFVGEngine::Process()` appends events for existing FVG lifecycle updates and then for newly formed FVGs into the same event array. The test's `ArraySize(events)==1` assertion therefore failed on the valid second object's `FVG_FORMED` event. The original assertion was scoped to the whole array rather than the target FVG ID. No production calculation defect was found, so no FVG lifecycle logic was changed.

The revised MQL test filters event sequences by target FVG ID. It checks both directions for:

- Gap-open invalidation with the entire high/low range beyond the zone: target sequence is exactly `INVALIDATED`.
- Prior mitigation without full traversal, followed by a gap beyond invalidation: `MITIGATED → INVALIDATED`.
- Actual same-candle traversal followed by a close beyond the invalidation boundary: `MITIGATED → CE_REACHED → FILLED → INVALIDATED`.
- Reprocessing the same invalidation candle: no new events and the target remains terminal `INVALIDATED`.

The updated MQL source has 52 checks, compiles with 0 errors and 0 warnings, and passed its user-reported active-terminal run with 0 failures.
- Production EA M6 initialization has been demonstrated on V75 M15. Five-timeframe closed-candle processing diagnostics have not yet been fully confirmed.
- No live sweep or FVG event is evidenced.

Python reference tests, MetaEditor compilation, the standalone MQL runtime, and production EA integration are separate evidence. The first three have the results above. Production coordinator initialization is demonstrated on V75 M15, but full five-timeframe closed-candle processing remains unconfirmed.

## Research register

Accessed 2026-12-24. Methodology sources define their own terminology; they do not independently validate a V75 trading edge.

| Source | Use in this specification | Limitation |
|---|---|---|
| The Inner Circle Trader, [“ICT Theory: Master the Institutional Mindset by Understanding the FVG”](https://www.youtube.com/watch?v=nh9T268PwA4), official ICT channel, 2025 | Primary ICT source for the three-candle FVG vocabulary, CE as the 50% reference, and distinctions between rebalance and inversion. | A methodology lesson, not a formal standard or independent empirical validation. Its algorithmic/participant explanations cannot be inferred from OHLC bars. |
| Wyckoff Stock Market Institute, [“Wyckoff Method — Step Four”](https://wyckoffstockmarketinstitute.com/Archives/Wyckoff-Method-Step4.pdf) | A penetration of a prior trading-range boundary is treated as a potential spring/upthrust; response and later tests are part of confirmation. | Wyckoff uses market-specific price/volume interpretation. M6 uses price only and does not import its volume claims. |
| Wyckoff Stock Market Institute, [“Springs & Upthrust — What’s Going On?”](https://wyckoffsmi.com/springs-upthrust-whats-going-on/) | Illustrates that a slight penetration alone may fail to qualify; subsequent market action is needed. | Practitioner exposition, not a universal sweep formula. |
| Hadal Instruments, [“Equal Highs and Lows”](https://hadalinstruments.com/glossary/equal-highs-and-lows/) | Secondary operational framing of EQH/EQL as two or more swing extrema within a declared tolerance. | The assumed resting orders above/below the cluster are not observable from candles and are not adopted as fact. |
| Andrew W. Lo, Harry Mamaysky, and Jiang Wang, [“Foundations of Technical Analysis”](https://business.columbia.edu/sites/default/files-efs/pubfiles/19268/Lo-Mamaysky_wang_foundations.pdf), 2000 | Supports turning chart-pattern descriptions into explicit algorithms and evaluating them statistically. | Their U.S. equity study does not validate ICT FVGs, M6 lifecycle rules, or V75. |
| Carol L. Osler, [“Stop-Loss Orders and Price Cascades in Currency Markets”](https://www.newyorkfed.org/research/staff_reports/sr150.html), 2002 | Shows that clustered stop orders can matter in a studied FX market when order data are available. | Evidence is from FX dealer/order data, not Deriv synthetic indices; it cannot establish liquidity at M6 chart levels. |
| Deriv, [“Synthetic Indices”](https://deriv.com/markets/derived-indices/synthetic-indices) | Deriv states synthetic indices have no order book and cautions that historical patterns can be coincidental. | Product description, not an independent audit of the generator or a test of this classifier. |
| MetaQuotes, [MQL5 `SymbolInfoDouble`](https://www.mql5.com/en/docs/marketinformation/symbolinfodouble) and [symbol properties](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants) | Use `SYMBOL_TRADE_TICK_SIZE` as the symbol-specific price increment for tolerance and tick-size measurements. | Terminal/broker specifications must be read at runtime; `_Point` is not assumed to equal tick size. |

## Terminology and evidence boundary

- **Potential BSL:** a confirmed M4 swing-high price that chart terminology places on the buy side of that high. **Potential SSL:** a confirmed swing-low price placed on the sell side of that low. These are chart labels, not measured order-book liquidity.
- **EQH/EQL pool:** at least two confirmed same-timeframe swing highs/lows whose total price span fits a declared tick-size tolerance. A cluster represents a hypothesized common reference, not proof of stop placement.
- **Sweep candidate:** a later closed candle penetrates a known level by the configured tick distance. **Confirmed sweep:** a same-bar or permitted later close reclaims the level to its original side. A penetration without reclaim is not a confirmed sweep.
- **FVG:** a deterministic three-consecutive-closed-candle non-overlap pattern. It is not a claim that no trades occurred inside the zone, nor a measurement of fundamental fair value.
- **CE:** the unrounded arithmetic midpoint of the stored FVG boundaries. It is a reference price only.

## Data and architecture contract

M2 remains the only candle source. M6 consumes valid `P75Candle` records published from the M2 closed-bar cache; it must not call `CopyRates`, build a second cache, or inspect the current forming candle. M4 remains the only swing detector. M6 consumes confirmed `P75Swing` records and the same-candle confirmed swing events after M4 processes that candle. M5 is a read-only H4 context source; it cannot change level or FVG calculations.

Each of W1, D1, H4, H1, and M15 owns an independent series state. Candle triples, swing levels, sweep candidates, FVG states, IDs, and cursors never mix across timeframes. The only permitted cross-engine annotation is an optional M5 AMD sequence/state reference on H4 M6 events; that annotation does not filter, create, or mutate M6 evidence. No M5 context is attached to other timeframe events.

At startup, replay only the M2 cache window (maximum 256 closed bars per series) in chronological order and M4 swings whose confirmation times fall inside that window. Process a candle's existing levels/gaps first, then add swings confirmed on that candle. This makes a newly confirmed level eligible starting on the next closed candle. Swings confirmed before the retained cache window are omitted because their sweep lifecycle cannot be reconstructed safely. Startup replay reconstructs current state without publishing historical transition events. If data are not READY, empty, timestamp-misaligned, or have a gap, remain unavailable or invalidate only the affected bounded state as specified below.

## Parameters and defaults

All distances are in multiples of runtime `SYMBOL_TRADE_TICK_SIZE = τ`; reject initialization if `τ` is non-finite or non-positive. Defaults are transparent project conventions, not empirically optimized values.

| Parameter | Default | Meaning |
|---|---:|---|
| `equal_tolerance_ticks` | 1 | Maximum total high/low cluster span. Candidate membership is based on the combined min/max span, not transitive pair chaining. |
| `minimum_cluster_members` | 2 | Confirmed same-side swings required for EQH/EQL. |
| `minimum_sweep_penetration_ticks` | 1 | Required wick penetration beyond the pool's outer boundary. |
| `reclaim_window_bars` | 1 | Number of later closed candles allowed after the sweep candle; zero means same candle only. |
| `minimum_fvg_ticks` | 1 | Minimum non-overlap width; gap must also be strictly positive. |
| `level_capacity_per_timeframe` | 128 | Bounded level/pool records; evict oldest terminal records only. If all are active/pending, reject new levels and report capacity exhaustion. |
| `fvg_capacity_per_timeframe` | 256 | Bounded FVG records; evict oldest terminal records only. If no terminal slot is available, reject a new record and report exhaustion. |

These thresholds require sensitivity tests and out-of-sample evaluation before strategy use.

## Liquidity mapping and clusters

1. Accept only valid confirmed M4 swings with matching symbol/timeframe, non-empty ID, finite price and positive confirmation timestamp. Swing pivot time and M4 confirmation time remain separate.
2. A high becomes a potential BSL single-level record; a low becomes a potential SSL record. Its first eligible sweep candle must have timestamp strictly greater than `known_at` (the swing confirmation time).
3. A new same-side swing joins one active single/cluster only when the combined cluster span `max(price)-min(price) <= equal_tolerance_ticks * τ`. If multiple clusters qualify, choose the one with the smallest combined span; break ties by stable level ID. Do not merge two existing clusters and do not use transitive chains whose total span exceeds tolerance.
4. When a second member joins an active single, convert that record to EQH/EQL, retaining the first level ID and storing member swing IDs, count, min/max prices and the latest confirmation timestamp. Further qualifying confirmed swings update that cluster. Swept/broken/unavailable levels cannot be enlarged.
5. The sweep boundary for a single high/low is its price. For EQH it is the cluster maximum; for EQL it is the cluster minimum. The single record is replaced when a cluster forms, so members do not create duplicate sweep events.
6. Storage is bounded. Evict the oldest `SWEPT`, `BROKEN`, or `UNAVAILABLE` record when necessary. Never evict an active or pending level to silently make room; signal capacity exhaustion instead.

Level lifecycle:

```text
ACTIVE -> SWEEP_PENDING -> SWEPT
                     \-> ACTIVE (candidate expired without a close break)
                     \-> BROKEN (candidate expired and close remains beyond)
ACTIVE ----------------> BROKEN (same-bar penetration with no reclaim and no reclaim window)
ACTIVE / SWEEP_PENDING -> UNAVAILABLE (timestamp gap or unreconstructable history)
```

## Sweep and reclaim rules

An upper BSL/EQH is penetrated when `candle.high >= boundary + minimum_sweep_penetration_ticks * τ`. A lower SSL/EQL is penetrated when `candle.low <= boundary - minimum_sweep_penetration_ticks * τ`. Comparisons use a small floating-point arithmetic epsilon only to absorb representation error; the configured threshold remains the exact tick multiple.

For an upper level, reclaim is a closed-candle close strictly below `boundary - τ/2`; for a lower level it is strictly above `boundary + τ/2`. A same-candle reclaim confirms immediately. Otherwise a candidate waits up to `reclaim_window_bars` subsequent closed candles. The first qualifying reclaim emits one confirmation and moves the level to `SWEPT`. If the window ends without reclaim, a close remaining more than half a tick beyond the boundary moves the level to `BROKEN`; otherwise the candidate is cancelled and the level returns to `ACTIVE`. Expiration/cancellation emits a distinct event and never masquerades as a confirmed sweep. A data discontinuity makes active/pending levels `UNAVAILABLE` because the missing interval could contain a sweep.

Process existing levels before ingesting same-candle M4 swing confirmations. Therefore, even if a swing pivot lies earlier in the chart, its liquidity level cannot be swept on the candle that first confirms it. A later candle may sweep it. This is the no-look-ahead rule.

## Three-candle FVG rules

Let the chronological closed candles be `C1`, `C2`, `C3`, where each timestamp delta equals `PeriodSeconds(timeframe)` and all OHLC values are valid.

- Bullish: `Low(C3) > High(C1)`. `lower = High(C1)`, `upper = Low(C3)`.
- Bearish: `High(C3) < Low(C1)`. `lower = High(C3)`, `upper = Low(C1)`.
- Width is `upper-lower`, must be positive and at least `minimum_fvg_ticks * τ` (with representation epsilon). Both boundaries must be valid prices on the symbol tick grid within epsilon.
- `CE = lower + (upper-lower)/2` (equivalent to `(lower+upper)/2`); retain full double precision. Do not round to digits or tick grid at detection.
- ID is deterministic from symbol, timeframe, direction and the three candle timestamps. Repeated processing of C3 is rejected by the series cursor and ID.
- Reject patterns crossing a timestamp gap, invalid OHLC, zero/negative width, or insufficient tick width. Repeated touches do not create duplicate FVGs.

## FVG lifecycle and same-candle ordering

An FVG becomes `ACTIVE` only after C3 is closed. Its own formation candle is not a mitigation candle. Only later candles update it.

| Direction | Mitigated when candle range overlaps zone | CE reached when | Full traversal when | Close invalidation when |
|---|---|---|---|---|
| Bullish | `candle.high >= lower` and `candle.low <= upper` | `candle.low <= CE` | `candle.low <= lower` | `candle.close < lower - τ/2` |
| Bearish | `candle.high >= lower` and `candle.low <= upper` | `candle.high >= CE` | `candle.high >= upper` | `candle.close > upper + τ/2` |

The lifecycle is monotone: `ACTIVE -> MITIGATED -> CE_REACHED -> FILLED`; `INVALIDATED` is terminal. For a candle that overlaps and traverses multiple boundaries, publish any newly observed touch milestones in that fixed order, all with the same candle timestamp, then apply close invalidation. If the same candle closes through the far boundary, the event stream may show `MITIGATED`, `CE_REACHED`, `FILLED`, `INVALIDATED` in that deterministic order, with final record state `INVALIDATED`. This order records boundary facts, not an inferred intrabar path. If a candle opens/jumps beyond the zone and its high/low never overlaps the zone, close invalidation may occur directly without a false mitigation/fill. `open` alone does not establish a traversal: the high/low range must overlap the zone. A previously terminal `FILLED` or `INVALIDATED` record does not change on later candles.

If a timeframe gap occurs while FVGs are active, transition those records to `UNAVAILABLE` with reason `DATA_GAP`, clear the rolling two-candle formation window, and do not infer what happened inside missing bars. Already `FILLED`/`INVALIDATED` records remain terminal. New FVG detection resumes after three contiguous closed candles are again available.

## Proposed records and interfaces

- `P75M6Config`: validated tick-based thresholds and bounded capacities.
- `P75LiquidityLevel`: stable ID; symbol; source timeframe; type BSL/SSL/EQH/EQL; boundary and cluster min/max; member swing IDs/count; `known_at`; state; pending sweep timestamp/extreme/age; confirm/broken/unavailable timestamp and reason.
- `P75LiquidityEvent`: stable event ID; level ID; candidate/confirmed/cancelled/broken/unavailable kind; sweep source candle; event and confirmation times; penetration ticks; price-pattern hypothesis flag.
- `P75FVGRecord`: stable ID; symbol/timeframe; direction; lower/upper/CE; width price/ticks; C1/C2/C3 timestamps; confirmation time; lifecycle state; mitigation/CE/fill/invalidation timestamps; reason.
- `P75M6Event`: transition ID, source timeframe/candle, object ID, previous/current state, price, evidence timestamps, reason; optional matching H4 M5 sequence/state annotation only.
- `CM6Engine`: owns one isolated series engine for each supported timeframe, uses M2 caches/updates and M4 swing APIs, exposes snapshots and transition events. M5 snapshot is read-only and only associated on H4. No change to M2/M4/M5 algorithms or interfaces is planned.

## Test plan before implementation

Python tests will independently encode tick arithmetic, cluster membership, no-look-ahead ordering, sweep/reclaim timing and FVG lifecycle. MQL self-test fixtures will use synthetic symbol/timeframe records with tick sizes 0.01 and 0.25 to avoid V75-only assumptions. Both directions, exact threshold cases, candidate expiration, timestamp gaps, replay determinism, repeated candles, single-candle multi-stage traversal, capacity handling, startup replay and independent timeframes will be checked. The Python oracle does not execute MQL.

MQL5 self-test execution, MetaEditor compilation and production EA runtime integration are separate acceptance gates. M6 remains unaccepted until each has actual evidence. Broker order/position APIs are prohibited.

## Known limitations

- Chart swing levels are not measured order-book depth; equal extrema do not prove stops exist at the level. Deriv's own synthetic-index description says there is no order book and warns chart patterns may be coincidental.
- OHLC cannot resolve intrabar order. Same-candle stage event ordering is a deterministic report convention only.
- Startup reconstruction is limited to the 256-bar M2 cache and M4's retained swing window. Earlier levels are omitted rather than falsely labelled active.
- A gap in retained data makes affected active state unavailable; this may discard otherwise useful zones conservatively.
- Default tick thresholds are transparent engineering defaults, not optimized values. Predictive value, sensitivity, and out-of-sample behavior have not been established.
- No M6 FVG/liquidity result implies an entry, direction forecast, profitability, or broker action.
