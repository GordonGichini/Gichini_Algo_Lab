# M4 market structure engine

Research and implementation record — 2026-12-24 (Africa/Nairobi).

## Scope and status

M4 is a deterministic structural description layer over the M2 closed-candle stream. It identifies confirmed local pivots, classifies same-side swing progression, and emits close-confirmed BOS/CHoCH context. It does not generate entries, use AMD/FVG rules, predict outcomes, or place trades. The rules below are v0.1 conventions chosen for reproducibility; ICT/SMC terminology does not have one universally enforced mathematical definition.

## Research register

Accessed 2026-12-24. MQL5 documentation defines data delivery and array order; the remaining sources describe pattern conventions or research methods and do not prove predictive value.

| Source | Finding used | Limitation |
|---|---|---|
| MetaQuotes, [CopyRates](https://www.mql5.com/en/docs/series/copyrates) | Copies `MqlRates` for symbol/timeframe and a bar position/count or date range. It can start asynchronous history preparation. | A copied series is not proof that history is complete or gap-free. |
| MetaQuotes, [Indexing Direction in Arrays, Buffers and Timeseries](https://www.mql5.com/en/docs/series/bufferdirection) | Timeseries position 0 is the current bar; copied data are physically stored oldest-first even when timeseries indexing is requested. | Callers still need explicit ordering/cursor checks. |
| MetaQuotes, [MqlRates structure](https://www.mql5.com/en/docs/constants/structures/mqlrates) | A bar stores its period-start time and OHLC values. | Its timestamp is not the wall-clock instant the bar became available. |
| MetaQuotes, [Learn how to design a trading system by Fractals](https://www.mql5.com/en/articles/11620) | Describes Bill Williams' five-bar fractal: the central extreme is recognized after the two bars to its right close. | It covers a specific indicator/trading method; M4 uses the geometry, not its trade signals or Alligator filters. |
| Bill Williams, *Trading Chaos* (2nd ed.; [MQL5-hosted excerpt](https://c.mql5.com/3/133/Bill.Williams.Trading.Chaos.Applying.Expert.Techniques.To.Maximize.Your.Profits.pdf)) | Describes a five-or-more-bar fractal with two lower highs/higher lows on each side of the center. | The source's trading system does not define PULSE75's BOS/CHoCH policy. |
| The Inner Circle Traders, [ICT glossary](https://www.theinnercircletraders.com/ict-trading-tools/ict-glossary/) and [swing high/low discussion](https://www.theinnercircletraders.com/insights-on-some-ict-trading-concepts/) | ICT material distinguishes short/intermediate swings and relates structure to swing points. | Terminology and swing hierarchy are methodology-specific; equal-level and algorithmic tie rules are not fully formalized. |
| The Inner Circle Traders, [BOS and CHoCH discussion](https://www.theinnercircletraders.com/understanding-break-of-structure-and-change-of-character/) | Gives continuation BOS and opposite-direction protected-swing CHoCH as a common interpretation and uses candle close in examples. | Educational interpretation, not an exchange or broker standard; other ICT sources may use MSS/BMS differently. |
| MetaQuotes, [ZigZag indicator](https://www.mql5.com/en/code/56) and [MT5 ZigZag help](https://www.metatrader5.com/en/mobile-trading/android/help/chart/indicators/trend_indicators/zigzag) | Deviation/depth methods can filter small reversals but the newest leg can change as data arrive. | Useful for historical visualization; unsuitable as an immutable event stream unless confirmation is separately delayed. |
| Andrew W. Lo, Harry Mamaysky and Jiang Wang, [“Foundations of Technical Analysis”](https://business.columbia.edu/sites/default/files-efs/pubfiles/19268/Lo-Mamaysky_wang_foundations.pdf), 2000 | Shows how chart-pattern descriptions can be made computational and emphasizes subjectivity as a barrier to reproducible analysis. | Their statistical pattern method is not this pivot algorithm and does not validate an ICT/SMC edge. |
| QuantInsti, [Williams Fractals: settings and test](https://blog.quantinsti.com/alligator-indicator-williams-fractals/) | Demonstrates how marking a pivot on its center bar while acting before the two right bars exist creates look-ahead bias. | Its SPY example is illustrative and does not establish V75 performance. |
| TrendTitan Academy, [trend, range and structure](https://trendtitanacademy.com/learn/reading-price-charts/trend-range-and-structure) | Documents a close-based, confirmed-swing convention and shows that “CHoCH” may mean either the first opposing break or a later confirmed transition. | One educational convention; the disagreement confirms these labels need an explicit project rule. |

## Swing method comparison and selected rule

| Method | Confirmation and strengths | Limitations | M4 decision |
|---|---|---|---|
| Fixed left/right pivot | Deterministic, local, easy to replay and test. A right-side count gives an explicit no-look-ahead delay. | Sensitive to chosen width; small widths create many pivots. | Select two bars left and two right for v0.1. |
| Williams fractal | Standard five-bar special case of a 2/2 pivot; familiar and has a known two-closed-bar delay. | Strict fractal ties and simultaneous high/low pivots need explicit handling. | Use its centered geometry, with PULSE75 tie and dual-pivot rules below. |
| ATR/deviation-filtered pivot or ZigZag | Suppresses small reversals and adapts a minimum movement to volatility. | Threshold choice is instrument/regime-sensitive; ZigZag's last leg can move/repaint and adds state/latency. | Do not filter M4 swings by ATR in v0.1. Keep pivots literal; a future named variant must be separately specified/tested. |
| Stateful reversal confirmation | Waits for price to reverse by a threshold before confirming the extreme. | Confirmation time and reversal threshold change the swing meaning; current extreme remains provisional. | Not selected for v0.1. |

For five consecutive **closed** candles in oldest-first order, the center candle is a swing high iff its high exceeds each of the other four highs by more than half the symbol tick size. It is a swing low iff its low is below each of the other four lows by more than half a tick. Equality within half a tick is not a pivot. If a center candle qualifies as both high and low, reject both as `AMBIGUOUS_DUAL_PIVOT`; no ordering rule is invented for the outside bar. Two right-hand candles must be closed before the candidate can be emitted. The swing stores the center candle's timestamp as `pivot_timestamp` and the second-right candle's timestamp as `confirmation_candle_timestamp`; processing only happens after M2 provides that candle as closed.

Every swing ID is deterministic from symbol, timeframe, pivot timestamp and direction. Swing history is bounded in memory; IDs and timestamps remain stable within a symbol/timeframe stream. The engine never moves a confirmed pivot to a later candle or revises its price.

## Classification rules

Each high is compared with the latest earlier confirmed high; each low with the latest earlier confirmed low. The first swing of either kind is `UNCLASSIFIED`. A difference greater than half a tick is `HH`/`LH` for highs and `HL`/`LL` for lows. A difference within half a tick is `EQUAL_HIGH`/`EQUAL_LOW`. Equal swings are retained, but do not imply bullish or bearish direction. These labels describe pivot progression only.

Bias is `BULLISH` only when the latest high is HH and latest low is HL. It is `BEARISH` only when the latest high is LH and latest low is LL. Any incomplete or conflicting pair is `UNKNOWN`. Following CHoCH, bias remains unknown until the opposite pair is confirmed; this avoids turning an early warning into a confirmed trend label.

## BOS and CHoCH v0.1 rules

- **Break source:** only a swing that was already confirmed before the break candle began. Swings detected on the same candle are considered afterward and cannot be the reference broken by that candle.
- **Break confirmation:** a closed candle's close must exceed the reference by more than half a tick. A wick-only cross does not break structure. The break and confirmation candle timestamps are the same M2 bar-start timestamp; publication occurs only when M2 delivers that candle as closed.
- **Bullish BOS:** bias is bullish and the close crosses above the latest unbroken confirmed HH reference.
- **Bearish BOS:** bias is bearish and the close crosses below the latest unbroken confirmed LL reference.
- **Bearish CHoCH:** bias is bullish and the close crosses below the latest protected HL.
- **Bullish CHoCH:** bias is bearish and the close crosses above the latest protected LH.
- **Protected swing:** latest confirmed HL while bullish; latest confirmed LH while bearish. It remains protected until invalidated by a close-confirmed CHoCH or replaced by a newer qualifying swing of its class.
- **Post-CHoCH:** mark the broken protected swing invalidated and set bias to UNKNOWN. Do not publish a second event for the same swing. Re-establish directional bias only when the opposite HH/HL or LH/LL pair is confirmed.
- **Other breaks:** a break against UNKNOWN bias is not labelled BOS or CHoCH. The level may be logged as a price crossing only if a later module explicitly requests it; M4 does not label it.

The continuation-versus-opposition taxonomy is a PULSE75 convention drawn from common ICT/SMC educational descriptions. Other sources use CHoCH for an early break, MSS for the confirmed transition, or wick breaches for some events. M4 chooses close-confirmed breaks and records state transitions so the terms are testable rather than universal claims.

## M2 data and multi-timeframe contract

Use `CMarketDataEngine` only. It supplies valid, closed `P75Candle` updates for W1, D1, H4, H1 and M15 with native MT5 server-time bar timestamps. Replay a timeframe's retained cache silently when M2 marks that series ready; if updates are already queued, replay only the cache prefix and then process the update tail normally. Repeated initialization must preserve established state. Publish only new forward events. Each timeframe owns an independent 5-candle detector, swing store, cursor, protected swing and bias. Event ordering is: (1) evaluate the new closed candle against pre-existing confirmed references, (2) mark any break/transition, (3) evaluate/append a pivot that became confirmed on this candle, and (4) recompute bias/protection. Do not forward-fill absent bars or infer broker-wide history completeness.

## Architecture, tests and acceptance

- `StructureTypes.mqh`: swing/class/bias/event enums and records.
- `SwingDetector.mqh`: closed-bar 2/2 pivot detection and confirmation metadata.
- `MarketStructure.mqh`: per-timeframe swing repository, progression, protected references and event state machine.
- `PULSE75_TestMarketStructure.mq5`: deterministic bullish and bearish synthetic state-machine fixtures plus integration against actual M2 caches.
- EA integration consumes M2 updates and logs confirmed swings, classes, BOS, CHoCH and bias changes only once.

Deterministic coverage must include both pivot types/directions, confirmation delay, ties, dual pivot, HH/HL/LH/LL, incomplete/unknown sequences, close versus wick, all BOS/CHoCH directions, protected-level invalidation, duplicate breaks, bad ordering, and timeframe isolation. A test source passing is not terminal evidence. M4 is not accepted until MQL5 compile and active MT5 integration results are recorded. No trade execution or M5 work is part of M4.

## Runtime failure investigation — 2026-12-24

The user-reported active-terminal self-test ran 79 checks and reported 10 failures: five bullish fixture state assertions and their five bearish mirror assertions (bias confirmation, protected swing selection, BOS, CHoCH, and transition to UNKNOWN). Other deterministic checks passed. Live M2 integration reported W1 68 swings/UNKNOWN/transition pending; D1 65/UNKNOWN/not pending; H4 73/BULLISH/not pending; H1 58/UNKNOWN/not pending; and M15 65/BULLISH/not pending. Those snapshots demonstrate timeframe processing and swing retention but do not validate the failing fixture scenarios.

Source-level replay found the fixtures did not contain the intended second pivot. For the bullish fixture, the intended HL was low 95 at index 8 (pivot timestamp 27,200; confirmation timestamp 29,000). But index 6 had low 93, so the strict two-left/two-right detector correctly rejected index 8 as a swing low. Without an HL, `ComputeBias()` saw the latest high as HH and latest low as UNCLASSIFIED and returned UNKNOWN. The protected-HL lookup therefore found no protected swing. `EvaluateBreak()` returned before BOS selection because bias was not bullish; no protected reference existed for CHoCH; and transition pending stayed false. This accounts for the five bullish failures.

The bearish fixture had the mirror defect: intended LH high 105 at index 8 (pivot timestamp 27,200; confirmation timestamp 29,000), but index 6 had high 107. The detector correctly rejected index 8 as a swing high. Latest low was LL while latest high remained UNCLASSIFIED, so bias stayed UNKNOWN, no LH was protected, BOS/CHoCH processing had no eligible directional state/reference, and transition pending stayed false. This accounts for the five bearish failures. The confirmed swings in each fixture were: bullish low 90 at 21,800/23,600 (UNCLASSIFIED), high 100 at 24,500/26,300 (UNCLASSIFIED), high 110 at 29,900/31,700 (HH); bearish high 110 at 21,800/23,600 (UNCLASSIFIED), low 100 at 24,500/26,300 (UNCLASSIFIED), low 90 at 29,900/31,700 (LL). The missing index-8 pivots were the only missing sequence elements.

Correction: the bullish fixture's index-6 low is now 96, above intended index-8 low 95; the bearish fixture's index-6 high is now 104, below intended index-8 high 105. No engine condition or test expectation was weakened. The Python reference regression checks both full swing sequences, classes, pivot/confirmation timestamps, protected levels, and expected BOS/CHoCH classifications. That independent Python regression passes. The corrected MQL source has not yet been compiled or rerun in MT5, so the original terminal failures remain recorded and M4 acceptance is pending.
