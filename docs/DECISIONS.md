# Decisions and assumptions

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

## Open decisions

- Select exporter implementation and output root after confirming MT5 script workflow and path access.
- Verify broker/server timestamps and conversion procedure before writing UTC data.
- Define timeframe calendar rules, especially weekly candle boundaries, for candidate-gap reporting.
- Finalize explicit AMD, accumulation, sweep, reclaim, displacement, structure, FVG, invalidation, and expiry rules before strategy implementation.
