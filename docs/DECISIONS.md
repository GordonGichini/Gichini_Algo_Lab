# Decisions and assumptions

## 2026-12-24 — M6 invalidation test event scope

- **Finding:** the 40-check active-terminal test had one failure in the bearish invalidation assertion. Production FVG processing correctly invalidated the target without overlap, but the candle also formed a separate bullish FVG. The global `ArraySize(events)==1` assertion counted both objects.
- **Decision:** assert lifecycle events by stable target FVG object ID. Keep legitimate same-candle formation events visible; do not alter production FVG calculations.
- **Coverage:** add mirrored bullish/bearish tests for gap-open invalidation without zone entry, invalidation after mitigation, full traversal then invalidation, and repeated-candle rejection. Expected full-traversal event order remains `MITIGATED`, `CE_REACHED`, `FILLED`, `INVALIDATED`.
- **Consequence:** corrected MQL self-test contains 52 checks, compiles with 0 errors/warnings, and passed the user-reported active MT5 rerun with 0 failures at 2026-12-24 13:16:25 on V75 H4. Production five-timeframe processing remains pending.

## 2026-12-24 — M4 confirmed pivot and break conventions

- **Decision:** use strict two-left/two-right confirmed pivots, with half-tick tolerance for ties; dual outside-bar pivots are ambiguous and discarded. Store pivot and confirmation candle timestamps separately.
- **Decision:** label highs and lows only against the prior confirmed swing of the same direction. Bias is bullish only on HH+HL, bearish only on LH+LL; all incomplete or conflicting pairs remain UNKNOWN.
- **Decision:** require a closed-candle close beyond an eligible confirmed reference by more than half a tick. BOS is with existing bias through the latest unbroken HH/LL. CHoCH is against bias through its protected HL/LH; it invalidates that swing and moves bias to UNKNOWN until the opposite pair confirms.
- **Context:** MQL5 fractals provide a familiar two-right-bar confirmation pattern, but SMC/ICT BOS/CHoCH conventions differ. These are testable PULSE75 conventions, not universal terms or predictive claims.
- **Consequence:** M4 is causal and non-repainting after confirmation, but incurs two closed-bar confirmation delay. ATR/ZigZag significance filtering is deferred; the engine describes pivots without claiming significance.
- **Fixture correction:** the 2026-12-24 self-test's intended bullish HL (95 at index 8) was not a pivot because index 6 had low 93; the mirrored bearish LH (105 at index 8) was not a pivot because index 6 had high 107. Corrected those neighboring fixture values without changing pivot rules or expected outcomes. The original 10 failures remain part of the research record pending corrected MT5 rerun.
- **Integration:** initialize each timeframe when M2 marks it ready, replay cached candles before any pending update tail, and preserve existing state on repeated initialization. This supports asynchronous history readiness without losing queued closed-bar events.

## 2026-12-23 — M3 risk reference capital

- **Decision:** calculate the locked 1% per-setup hypothetical risk budget from `ACCOUNT_EQUITY`.
- **Context:** equity responds to floating gains and losses; balance only changes when P/L is realized. The user selected equity for M3.
- **Consequence:** floating drawdown reduces the next setup's monetary budget. This does not establish that 1% is optimal or prevent losses beyond a stop estimate. The M3 calculator remains advisory and submits no orders.

## 2026-12-23 — M3 instrument P/L and volume policy

- **Decision:** call MT5 `OrderCalcProfit()` at supplied hypothetical entry/stop/target prices; capture live symbol properties as context, not as a generic Forex tick-value formula.
- **Decision:** floor volume to the broker-reported grid, reject if minimum volume exceeds the risk budget, and cap at the largest allowed grid volume when calculated volume exceeds maximum.
- **Consequence:** outputs are current-condition account-currency estimates, not guaranteed fills. Caller-supplied adverse price buffers and extra round-trip cost can model assumptions; zero cost means costs were not supplied.
- **Decision:** capacity accepts a new initial virtual setup only while active count is below three. Lifecycle/slot tracking remains for M8.

## 2026-12-23 — M2 market-data boundary

- **Decision:** keep the engine in `MQL5/Include/PULSE75/MarketData.mqh`; the EA polls it and later strategy modules consume its cache/update interface.
- **Decision:** support W1, D1, H4, H1, and M15 independently. Read shift 1 closed candles only; preserve native MT5 broker-server `datetime` and never forward-fill or synthesize a missing candle.
- **Decision:** bound each series cache and catch-up window to 256 bars. If the last processed timestamp falls outside the returned window, report `HISTORY_WINDOW_EXCEEDED` and require recovery rather than silently jumping forward.
- **Consequence:** synchronization, synchronized-empty, invalid data, and request error states remain distinct. `READY` means usable returned data, not complete history or contiguous candles. Runtime acceptance is pending.

Record material decisions here with date, context, decision, and consequences. Proposed strategy rules remain hypotheses until specified and tested.

## 2026-12-17 — canonical repository

- **Decision:** `~/Projects/PULSE75` is the canonical development repository.
- **Context:** the earlier generated workspace was empty and not a Git repository.
- **Consequence:** do not create another project or duplicate the EA unnecessarily.

## 2026-12-17 — v0.1 remains signal-only

- **Decision:** no broker order submission in the initial EA.
- **Context:** the verified source logs market/chart context and new candles only.
- **Consequence:** keep signal detection separate from execution. Any future live execution needs validation and separate explicit authorization.

## 2026-12-17 — initial instrument and timeframes

- **Decision:** begin with observed symbol `Volatility 75 Index`; M0 coverage/export scope is W1, D1, H4, H1, M15.
- **Context:** the existing initialization log records this symbol on D1. Data coverage is not yet known.
- **Consequence:** verify the terminal's time basis and history before interpreting gap checks or exporting a research dataset.

## 2026-12-24 — M5 AMD price-pattern rules

- **Decision:** make H4 the sole v0.1 AMD timeframe and use the existing M2 closed-candle stream and confirmed M4 swings/events. Expose the M4 swing repository through read-only engine accessors instead of adding a second pivot detector.
- **Decision:** require the latest four alternating confirmed swings (two highs, two lows), UNKNOWN/non-pending M4 bias, and close containment from the earliest pivot through the fourth swing confirmation before labeling the range an `ACCUMULATION` price-pattern hypothesis.
- **Decision:** require at least one full tick beyond a frozen boundary, then a close reclaim inside on that candle or the next one, before labeling `MANIPULATION`. A wick by itself is only a candidate.
- **Decision:** require an aligned M4 BOS confirmed since reclaim, a first close beyond the opposite range boundary, and a second consecutive close outside before labeling `DISTRIBUTION`.
- **Decision:** derive expiry from observed range-formation duration; keep ATR(14), tick volume, spread, and normalized range width descriptive rather than fitted gates. Reject gaps, ambiguous sweeps, wrong-side breaks, and failed follow-through explicitly.
- **Context:** these are transparent, testable project conventions informed by ICT/Wyckoff narratives and price-series research. Deriv describes V75 as having no order book; OHLC cannot establish participant intent or actual liquidity. No profitability claim follows.
- **Consequence:** the classifier can remain UNKNOWN and never emits a trading signal or order. MQL compile/runtime acceptance is still required; see [M5 research](research/M5_AMD_STATE_MACHINE.md).

## Open decisions

- Select exporter implementation and output root after confirming MT5 script workflow and path access.
- Verify broker/server timestamps and conversion procedure before writing UTC data.
- Define timeframe calendar rules, especially weekly candle boundaries, for candidate-gap reporting.
- Sensitivity-test M5 range and expiry conventions on properly separated historical samples before any strategy use; do not fit rules to the current test fixtures.
- Keep M6 liquidity/FVG models and M7 entry signals outside M5.

## 2026-12-24 — M6 price-pattern definitions and integration

- **Decision:** implement BSL/SSL as labels for confirmed same-timeframe M4 swing highs/lows; label an EQH/EQL only when the configured cluster member minimum is met and total price span stays within tolerance. Use the outer cluster boundary for sweep tests.
- **Decision:** require closed-candle penetration by configured tick count and a close reclaim to confirm a sweep. Allow a configured number of subsequent closed candles; distinguish candidate, confirmed, cancelled, broken, and unavailable outcomes.
- **Decision:** detect bullish/bearish three-candle non-overlap zones only across exactly contiguous closed candles. Store the midpoint without rounding. Apply directional mitigation, CE, full traversal and close invalidation in deterministic milestone order.
- **Decision:** consume M2 candles and M4 confirmed swings only; evaluate existing levels before ingesting same-candle swing confirmations. Use M5 only as a read-only H4 event annotation. Keep separate W1/D1/H4/H1/M15 state and bounded storage.
- **Context:** ICT/Wyckoff vocabulary supplies chart terminology; these definitions are project conventions. Deriv describes synthetic indices as having no order book. OHLC cannot prove stop orders, intent, manipulation, or predictive value.
- **Consequence:** M6 emits descriptive events only. Defaults are exposed as EA inputs and require sensitivity/out-of-sample evaluation. Python tests, exact-source MetaEditor compilation, and standalone MQL tests pass on supplied evidence; full production five-timeframe candle-processing validation remains pending.
