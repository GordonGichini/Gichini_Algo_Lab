# Next session

## First action

M0 core export, structural validation, and the H4 checkpoint/resume runtime test are complete. The H4 run saved two pages/6,000 bars, resumed successfully, and finished at the available terminal boundary with 14 pages/17,456 bars. The separate M1 tick-gap investigation is also complete; its evidence and limits are in [the diagnostic report](research/M0_M1_TICK_GAP_DIAGNOSTIC_2026-12-19.md).

## Remaining M0 coverage work

Expand H1/M15/M1 beyond the 20,000-bar configured limit where MT5 history permits, then validate the datasets and report coverage. W1/D1/H4 reached the available terminal boundary; that does not prove broker-wide completeness. Compare `SERIES_FIRSTDATE`, `SERIES_SERVER_FIRSTDATE`, `SERIES_TERMINAL_FIRSTDATE`, `SERIES_BARS_COUNT`, and exported ranges without treating symbol-wide dates as timeframe coverage. Update the [M0 export report](research/M0_V75_EXPORT_2026-12-19.md) from new runtime evidence. Keep the two tick gaps classified as missing from the MT5-returned tick history; do not claim broker-side tick generation has been disproved.

## Source delivery

The M0 exporter and M2 implementation are committed on `feat/m0-historical-pagination`; the M2 implementation commit is `d6e6ed3` and its remote ref matched during this audit. PR #1 is open against `main`. Do not merge it. Update Jira issue G1CH1N1-38 to record completed M0 core work and track H1/M15/M1 coverage expansion separately.

## Next milestone: M3 risk engine

M2 is complete at `d6e6ed3`; the user reports 27/27 MQL5 self-test checks passed and M5 initialization/candle events were observed. M3 is the next milestone. Use Account Equity for the locked 1% per-setup risk basis. Keep the math independent of order execution, source contract economics from MT5 runtime properties and `OrderCalcProfit`, and report account-currency estimates with their cost/precision limitations.

## Constraints

- Preserve the EA source and signal-only behavior.
- Do not start AMD implementation.
- Keep compiled binaries, secrets, logs, and raw market data out of Git.
- No server-history completeness claim without verified coverage evidence.
- Keep all market-data processing closed-bar only, preserve MT5 server-time representation, and do not synthesize bars.
- Keep v0.1 signal-only; do not introduce order submission or position modification.
