# Decisions and assumptions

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
