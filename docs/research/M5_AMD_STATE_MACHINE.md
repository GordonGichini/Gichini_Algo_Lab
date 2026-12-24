# M5 AMD state machine

Research and v0.1 specification — 2026-12-24 (Africa/Nairobi)

## Scope and status

M5 is a deterministic, closed-bar price-pattern classifier for H4. It describes evidence consistent with an accumulation-range, a sweep-and-reclaim, and a later directional expansion. It cannot observe participant intent, resting liquidity, or actual inventory accumulation. `ACCUMULATION` and `MANIPULATION` are therefore model labels for observed price sequences, not claims about who traded or why. No signal or broker execution is part of M5.

This document records the research and formal contract that preceded the first state-machine implementation. Initial MQL5 modules and EA integration are now present on `feat/m5-amd-state-machine`, but remain uncompiled and not runtime-accepted. This is a hypothesis specification, not evidence of predictive value.

## Research register

Accessed 2026-12-24. Sources are separated by what they can support: primary methodology sources define their own vocabulary; quantitative research supports measurable time-series treatment or cautions about inference; Deriv's own product description constrains what can be claimed about V75.

| Source | Finding used | Limitation |
|---|---|---|
| The Inner Circle Trader, [“ICT Forex - Accumulation - Manipulation - Distribution”](https://www.youtube.com/watch?v=dIT4HTFYGGo), official ICT channel, 2017 | Primary ICT teaching presents AMD as a three-phase price-delivery narrative. It is the primary source for ICT terminology in this register. | A teaching framework, not a formal event-detection algorithm or independent test of predictive value. Interpretive concepts such as engineered liquidity cannot be inferred from OHLC alone. |
| Richard D. Wyckoff, [*The Day Trader's Bible*](https://wyckoffsmi.com/wp-content/uploads/2022/06/Day-Traders-Bible-My-Secrets-to-Trading-In-Stocks-1919.pdf), 1919 | Describes accumulation, marking up, and distribution as parts of a campaign, with activity and tape behavior used as evidence. | Equity/tape context predates synthetic indices and modern electronic markets; it is not the ICT AMD model. |
| Richard D. Wyckoff, [*The Richard D. Wyckoff Method of Trading and Investing in Stocks*](https://nexusfi.com/attachments/35099d1301239167#page=1), course copyrighted 1931–1937 | Frames interpretation around price, volume/intensity, time, and preparation before a move. | Digitized copy is hosted by a third party; concepts are partly discretionary and developed for securities with traded volume. |
| Wyckoff Stock Market Institute, [Step Four of the Wyckoff Method](https://www.wyckoffstockmarketinstitute.com/Archives/Wyckoff-Method-Step4.pdf) | Describes springs and upthrusts as penetrations of established support/resistance and emphasizes the response and subsequent test, not penetration alone. | Institutional exposition of Wyckoff, not the original text and not a universal threshold specification. It discusses volume that M5 cannot interpret as exchange volume on V75. |
| Wyckoff Analytics, [Wyckoff Schematics: Visual Templates for Market Timing Decisions](https://www.wyckoffanalytics.com/wp-content/uploads/2019/09/WyckoffSchematics-VisualTemplatesForMarketTimingDecisions.pdf) | Shows false breakouts, tests, follow-through, and failed breakouts as distinct evidence; a break with no follow-through can fail. | Illustrative schematics and practitioner interpretation; it does not specify a fixed bar count or prove that the same patterns transfer to V75. |
| Deriv, [Synthetic Indices](https://deriv.com/markets/derived-indices/synthetic-indices) | Deriv describes synthetic indices as generated and says there is no order book; its FAQ cautions that historical patterns may be coincidental. | Product description, not an independent audit of the random generator or a statistical evaluation of M5. |
| Andrew W. Lo, Harry Mamaysky, and Jiang Wang, [“Foundations of Technical Analysis”](https://business.columbia.edu/sites/default/files-efs/pubfiles/19268/Lo-Mamaysky_wang_foundations.pdf), 2000 | Shows how subjective chart patterns can be converted into computational definitions and statistically evaluated. | Their methods and U.S. equity sample do not validate AMD or a V75 classifier. |
| Rama Cont, [“Empirical properties of asset returns: stylized facts and statistical issues”](https://doi.org/10.1080/713665670), *Quantitative Finance*, 2001 | Reviews volatility clustering, heavy tails, and statistical issues that make fixed volatility assumptions fragile. | Broad review across asset classes; it does not supply M5 thresholds or establish a V75 regime model. |
| Carol L. Osler, [“Stop-Loss Orders and Price Cascades in Currency Markets”](https://www.newyorkfed.org/research/staff_reports/sr150.html), Federal Reserve Bank of New York Staff Report 150, 2002 | Finds evidence that clustered stop-loss orders can contribute to rapid FX price cascades around documented levels. | The evidence concerns dealer FX order data, which M5 does not have; it cannot be used to claim V75 stop orders or liquidity pools exist. |
| William Brock, Josef Lakonishok, and Blake LeBaron, [“Simple Technical Trading Rules and the Stochastic Properties of Stock Returns”](https://onlinelibrary.wiley.com/doi/10.1111/j.1540-6261.1992.tb04681.x), *Journal of Finance*, 1992 | Empirically tests moving-average and trading-range break rules on historical DJIA data. | A different market and old sample; an empirical result for simple break rules is not evidence for AMD or synthetic indices. |
| Jushan Bai and Pierre Perron, [“Computation and analysis of multiple structural change models”](https://doi.org/10.1002/jae.659), *Journal of Applied Econometrics*, 2003 | Provides formal methods for estimating structural breaks and highlights segmentation as a statistical problem with assumptions and uncertainty. | Regression-break estimation is not a direct price-range or AMD detector. |

### Method comparison

| Concept | ICT / AMD | Wyckoff | Quantifiable M5 evidence | M5 treatment |
|---|---|---|---|---|
| Range before expansion | Accumulation phase in Power of Three | Trading range / accumulation or distribution phase | Repeated confirmed M4 swing highs/lows, close containment, duration, width and ATR-normalized width | Call it an `ACCUMULATION` price-pattern hypothesis only after structural and containment evidence; do not infer inventory building. |
| Boundary penetration | Manipulation / liquidity raid narrative | Spring below support or upthrust above resistance | H4 high/low crosses an already confirmed range boundary by at least one tradable tick | Record `SWEEP_CANDIDATE`; do not infer intent or actual stop orders. |
| Reversal / reclaim | False move before intended direction | Spring/upthrust response and later test | Closed H4 price returns inside the range on the sweep bar or next H4 bar | Confirm a price-pattern `MANIPULATION` state only after reclaim; a wick alone is insufficient. |
| Expansion | Distribution phase | Markup/markdown after the trading range | Close beyond the opposite boundary, aligned M4 BOS, followed by a second H4 close outside | Confirm distribution only after follow-through. A plain breakout without prior reclaim is not AMD distribution. |
| Volume / effort | Often interpreted as activity or institutional flow | Volume and spread help assess supply/demand and tests | M2 exposes tick volume and spread; neither is exchange-wide executed volume or order-book depth here | Store as diagnostics only; do not use as accumulation/intent proof or a mandatory gate. |
| Sessions | ICT examples often use time-of-day context | Not central to range definition | H4 bar timestamps exist, but V75 is a synthetic product with no regular underlying cash-market open | No session gate in v0.1. Session variants require separate validation. |
| Evidence | Methodological narrative | Supply/demand chart-reading framework | OHLC event sequence | All states remain descriptive hypotheses. No profitability or causal claim follows. |

## Specification decisions

### Timeframe and data contract

- H4 is the only state-machine timeframe in v0.1. Each instance is keyed by symbol and timeframe; other frames cannot mutate H4 state.
- Consume only valid, closed `P75Candle` objects from M2 and confirmed M4 events/snapshots. M4 remains the sole swing detector.
- Event order for each H4 candle: update M4 first; then give M5 the same closed candle, resulting M4 events, and H4 snapshot. A pivot is available only at its M4 `confirmation_candle_timestamp`.
- Preserve native MT5 `datetime`. Never use the current forming H4 bar. Equal or older candle timestamps are rejected without state transition.
- If H4 timestamps show a discontinuity relative to `PeriodSeconds(PERIOD_H4)`, do not bridge it or count it as containment. Mark the active sequence insufficient/invalidated with `DATA_GAP`; a later range needs fresh evidence. This is conservative and may reject legitimate terminal gaps or scheduled downtime.
- No M15/M5 entry rules and no FVG or M6 liquidity subsystem are included.

### Units and reusable measurements

Let tick size be `τ > 0`, taken from the symbol specification. M4 uses half-tick (`τ/2`) comparison tolerance. A strict outside-range close is beyond a boundary by more than `τ/2`; a sweep must penetrate by at least one full tradable tick (`τ`).

For confirmed H4 candles `i`, compute true range as `TR_i = max(H_i-L_i, |H_i-C_{i-1}|, |L_i-C_{i-1}|)`. Compute Wilder ATR(14) after a full warm-up and record `range_width_atr = (range_high-range_low)/ATR14`. Fourteen is a conventional descriptive period, not an optimized V75 parameter. ATR is diagnostic in v0.1 and does not gate the states. If warm-up data are missing, record the metric unavailable.

Range duration is the count of H4 closed candles from the earliest pivot candle in the range to the H4 candle that confirms the range. The expiry horizon reuses this observed formation duration; it is a scale-relative project convention, not a literature-derived constant, and requires sensitivity testing before strategy use.

### State model

```text
UNKNOWN
  -> RANGE_CANDIDATE
  -> ACCUMULATION
  -> SWEEP_CANDIDATE
  -> MANIPULATION
  -> DISTRIBUTION_CANDIDATE
  -> DISTRIBUTION

Any active state -> INVALIDATED or EXPIRED
Terminal records are retained; a later independent range starts a new sequence ID.
```

`ACCUMULATION`, `MANIPULATION`, and `DISTRIBUTION` are names for the defined price-pattern evidence. The record's interpretation flag must say `PRICE_PATTERN_HYPOTHESIS`; no state asserts an actor's intent.

| State | Entry condition | Exit / terminal behavior |
|---|---|---|
| `UNKNOWN` | Startup, no usable evidence, or after a terminal sequence | Enter `RANGE_CANDIDATE` when the M4 swing evidence below is available. |
| `RANGE_CANDIDATE` | Latest four confirmed H4 M4 swings alternate direction and contain two highs and two lows; current M4 bias is UNKNOWN and not transition-pending | Confirm `ACCUMULATION` when all H4 closes from the earliest pivot through the fourth swing's confirmation remain within the derived envelope. A close outside before confirmation invalidates this candidate. |
| `ACCUMULATION` | Range confirmation conditions pass on a closed H4 candle | A one-tick high/low penetration enters `SWEEP_CANDIDATE`. A close beyond a boundary without a prior qualifying sweep invalidates the sequence as `BREAKOUT_WITHOUT_MANIPULATION`. Expire if no sweep occurs within the range-formation bar count after confirmation. |
| `SWEEP_CANDIDATE` | High reaches `range_high+τ` or low reaches `range_low-τ` after accumulation | Reclaim inside on this or the next H4 close confirms `MANIPULATION`. No reclaim by the next H4 close, a data gap, or an ambiguous sweep of both sides invalidates it. |
| `MANIPULATION` | A one-sided sweep has a closed-bar reclaim inside the frozen range | Direction hypothesis is opposite the swept side: downside sweep implies bullish; upside sweep implies bearish. A close through the same swept boundary, or expiry without aligned expansion, invalidates the sequence. |
| `DISTRIBUTION_CANDIDATE` | After reclaim, first close beyond the opposite range boundary by `τ/2` and an M4 BOS in that direction has occurred since reclaim | A second consecutive H4 close beyond that boundary confirms `DISTRIBUTION`. A close back inside or across the boundary fails expansion and invalidates the sequence. |
| `DISTRIBUTION` | Follow-through condition above passes | Historical sequence is complete and immutable. Later price retracement does not erase the confirmed event. |
| `INVALIDATED` | Explicit failed range, sweep, reclaim, expansion, ordering, or data-continuity condition | Terminal for that sequence; preserve reason and timestamp. New evidence may start a new sequence. |
| `EXPIRED` | No sweep or distribution within the stated derived expiry horizon | Terminal for that sequence; preserve reason and timestamp. |

### Range / accumulation hypothesis

1. Take the latest four **confirmed** M4 swings for H4, in confirmation order. They must alternate high/low and include exactly two swing highs and two swing lows. This is the minimum repeated-boundary evidence (two observations at each side), not a claim of institutional accumulation.
2. Define `range_high = max(high_1, high_2)` and `range_low = min(low_1, low_2)`. Require `range_high-range_low > τ/2`.
3. Require M4 H4 bias `UNKNOWN` and `transition_pending=false` at confirmation. Directionally established HH/HL or LH/LL structure does not qualify as accumulation in v0.1.
4. Require every H4 close from the earliest pivot candle through the fourth pivot's confirmation candle to lie inside `[range_low-τ/2, range_high+τ/2]`. A missing H4 interval breaks this test; do not forward-fill.
5. Confirm `ACCUMULATION` only when the fourth pivot is confirmed and the current H4 close still satisfies containment. Freeze the range boundaries and record all four M4 swing IDs.
6. Record duration, range width, ATR(14), normalized width, tick volume, spread, and containment evidence. Tick volume/spread do not decide the state.

This rejects a directional M4 trend and a single two-point pause, but it does not statistically prove that every surviving range is accumulation. The name is a declared hypothesis. Range-width/ATR distributions should be measured on training data before adding compression gates; no percentile or fitted cut-off is chosen without that study.

### Sweep, reclaim, and manipulation hypothesis

- A downside sweep occurs when a closed H4 candle's low is at or below `range_low-τ`; an upside sweep occurs when its high is at or above `range_high+τ`.
- A candle that sweeps both sides is ambiguous and invalidates that sequence.
- Reclaim is a closed H4 close strictly back inside the frozen envelope by more than `τ/2`. Reclaim can occur in the sweep candle or the immediately following H4 candle. A wick-only touch with close outside is `SWEEP_CANDIDATE`, never confirmed manipulation.
- After a downside sweep and reclaim, direction hypothesis is bullish; after an upside sweep and reclaim it is bearish. Record the sweep extreme/time and the reclaim time separately. Do not say the market intentionally hunted orders.

### Distribution and false breakout

- Bullish distribution requires an active bullish hypothesis after downside sweep/reclaim. First, an H4 close must exceed `range_high+τ/2` and a bullish M4 BOS must have been confirmed after reclaim and no later than that close. This enters `DISTRIBUTION_CANDIDATE`.
- Bearish distribution mirrors this with an H4 close below `range_low-τ/2` and a bearish M4 BOS after reclaim.
- Confirm distribution only when the next consecutive H4 candle also closes beyond the same boundary by more than `τ/2`. Record first breakout time separately from follow-through confirmation time.
- A breakout with no confirmed prior sweep/reclaim is a plain range breakout and invalidates the AMD sequence with `BREAKOUT_WITHOUT_MANIPULATION`; it is never called distribution.
- A first breakout without aligned M4 BOS remains unclassified/invalidated for AMD, not a confirmed distribution. M4 BOS swing ID and event time are retained as evidence.

The two-close follow-through is a project convention motivated by the distinction between a break and a move that persists; it is not a Wyckoff constant. It must be tested for false positives/latency and can be changed only as a versioned rule.

### Expiry and invalidation

- At range confirmation, set `expiry_bars` to the measured `range_duration_bars`. If no qualifying sweep occurs by that many later closed H4 candles, transition to `EXPIRED`.
- After manipulation confirmation, use the same original expiry horizon measured from range confirmation. If aligned distribution is not confirmed before it, transition to `EXPIRED`.
- If the first distribution close is not followed by the second consecutive outside close, transition to `INVALIDATED` (`FAILED_FOLLOW_THROUGH`).
- A failed sweep/reclaim, close breakout without prior manipulation, a new close through the wrong side, ambiguous double sweep, missing bar interval, or out-of-order input is never silently repaired or relabeled. Store a reason code and timestamps.
- Repeated events with the same sequence ID, state, and confirmation candle do not publish twice.

### Structured sequence and event records

Every sequence stores: deterministic ID; symbol/timeframe; current/prior state; direction hypothesis; frozen high/low; first pivot and range-start timestamps; range confirmation; duration in bars; ATR and normalized range width when available; high/low M4 swing IDs; sweep side, extreme and candle time; reclaim time; M4 BOS event/swing ID; first distribution close; distribution confirmation; expiry horizon; invalidation/expiry time; evidence flags; reason code; and `PRICE_PATTERN_HYPOTHESIS` interpretation status.

Pivot time, M4 confirmation time, sweep time, reclaim time, breakout time, and final confirmation time are separate. Sequence IDs derive from symbol, timeframe, range-start pivot timestamp, and a deterministic sequence ordinal for a repeated start. Event IDs derive from sequence ID, state transition and confirmation timestamp.

## Integration design

- `AMDTypes.mqh`: enum/state, evidence, sequence and event records.
- `AMDRangeDetector.mqh`: consumes confirmed M4 swing records and H4 closes to form/freeze range evidence. It must not redetect swings.
- `AMDStateMachine.mqh`: owns transition, expiry, reset and duplicate guards.
- `AMDEngine.mqh`: one independent H4 state instance, accepts M2 H4 candle, M4 event list and M4 snapshot.
- EA order: `CMarketDataEngine` publishes closed candle; `CMarketStructureEngine` processes it; on H4 only, pass that same candle plus M4 events/snapshot into M5; log M5 transition events. No signals or orders.
- M4 `CMarketStructureEngine` now exposes read-only `SwingCount(timeframe)` and `GetSwing(timeframe,index,...)` accessors delegating to its existing per-series repository. This additive interface does not alter M4 calculations.
- On startup, seed an M5 range candidate from recent confirmed M4 swing records only when all required records and H4 candles are inside the M2 cache, then confirm no earlier than a current closed H4 candle with M4 bias UNKNOWN. Otherwise emit insufficient-history diagnostics and wait for new evidence.
- Supporting W1/D1/H1 structure may be logged as context in a later revision; it cannot overwrite the H4 AMD state. M15/M5 are out of scope.

## Deterministic acceptance plan

Use synthetic candles and M4 swing/event fixtures with explicit timestamps. Test both directions and each transition above; malformed records; equal/out-of-order timestamps; duplicate events; range widths and ATR availability; sweep exactly one tick; wick without reclaim; reclaim on same/next candle; reclaim failure; ambiguous both-side sweep; normal breakout without manipulation; absent M4 BOS; correct/incorrect BOS direction; first distribution break followed by return; two-close confirmation; expiry; missing H4 interval; late M2 readiness; startup with insufficient cache; and two independent timeframe instances. For every emitted event assert pivot/sweep/break/confirmation timestamps separately and that no output appears before the confirming closed candle.

The Python oracle must independently encode the declared math and state transitions. It does not execute MQL5. MQL self-test plus active MT5 EA integration remain required for acceptance. No M6 work starts before those gates pass.

## Limitations and open validation

- Deriv says synthetic indices have no order book; M5 cannot verify actual liquidity pools, stop clusters, participant accumulation, or manipulation intent.
- Tick volume is not exchange-wide executed volume. Wyckoff volume-based confirmation cannot be carried over as if it were the same measurement.
- Range boundaries from confirmed swings and the two-close follow-through are transparent project conventions, not universal definitions.
- M0 H4 history was exported to the available terminal boundary, but the available terminal series is not broker-wide completeness. Statistical calibration and a time-ordered train/validation/test split remain necessary.
- `AMDTypes.mqh`, `AMDRangeDetector.mqh`, `AMDStateMachine.mqh`, and `AMDEngine.mqh` implement the initial classifier and M2/M4 H4 integration. `Pulse75.mq5` consumes only new closed H4 candles after M4 processing and logs state transitions; it adds no signal or order behavior.
- **Standalone MQL5 runtime:** user-supplied active-terminal log dated 2026-12-24 09:16:38 on `Volatility 75 Index,H4`: `PULSE75 M5 SELF-TEST PASSED; no signals or orders submitted`; `checks=35 failures=0`. The source contains 35 named checks. The supplied summary does not provide individual check output or the M2/M4 startup assertion result.
- **Production EA compile:** the user reports successful compilation of the production EA in active MT5 MetaEditor. No compiler transcript or error/warning counts were provided. This is separate from the standalone test result.
- **Production EA H4 startup / MTF runtime:** user-supplied logs at 2026-12-24 10:36:29.436 show risk context ready in USD; structure snapshots for W1, D1, H4, H1, and M15; H4 M4 bias `BULLISH`; AMD `UNKNOWN` with empty sequence ID, range bounds `0.0`, duration `0`, and `volatility_available=false`; followed by `PULSE75 INITIALIZED SUCCESSFULLY`. This is production startup evidence, not a confirmed AMD setup.
- **Production EA M15 candle runtime:** user-supplied logs at 2026-12-24 10:30:00.183 show a closed M15 candle loaded at 2026-12-24 07:15 and a new M15 candle detected at 07:30. This demonstrates M15 candle processing, not an AMD transition.
- No later H4 AMD transition or confirmed setup is present in the supplied logs.
- Independent Python reference suite: 16 AMD tests. Full Python suite in this review: 45 tests passed; Python syntax compilation passed. These checks do not execute the MQL5 implementation.
- The environment has no retained `MetaEditor*.exe` or `terminal64.exe` under Wine, so the reported compile cannot be independently reproduced here. The observed H4 startup and M15 candle processing are recorded separately; neither is evidence of a confirmed AMD setup.
- The M4 source's documentation at the base commit still reports a 79-check run with 10 fixture failures and says a corrected MT5 rerun was pending. M4 is treated as the user-accepted base for this branch, but this M5 report does not claim a missing corrected M4 transcript.
