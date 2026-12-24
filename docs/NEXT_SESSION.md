# Next session

## First action

Validate M6 on `feat/m6-liquidity-fvg-ce`, based on M5 release source commit `e03d77a`. The current source adds independent timeframe engines in `M6Types.mqh`, `LiquidityEngine.mqh`, `FVGEngine.mqh`, and `LiquidityFVGEngine.mqh`, integrates them into `Pulse75.mq5`, and provides `PULSE75_TestLiquidityFVG.mq5` plus an independent Python oracle. Do not change M2–M5 calculation logic.

## M6 validation checklist

1. In active MetaEditor, compile the current `Pulse75.mq5`; retained MetaEditor has already compiled the checked-out EA with 0 errors and 0 warnings.
2. Attach the EA to `Volatility 75 Index` M15. Capture all five `PULSE75 M6 series status` lines, including each status/reason and replay count.
3. Capture a `PULSE75 M6 candle` summary for each timeframe after a closed candle is processed, including `timestamp_gap_detected`. A processed candle with zero events is valid evidence; do not claim a sweep/FVG unless an event line appears.
4. Keep the user-verified standalone 52/0 MQL self-test result distinct from production EA integration. Five-timeframe processing is not yet fully confirmed.
5. Keep logs and `.ex5` binaries outside Git. Re-run Python tests, syntax compilation, and `git diff --check` after any fixes.

Current evidence: Python suite passed 69 tests; syntax compilation passed. The user reports the corrected 52-check standalone MQL test passed with zero failures on V75 H4 in active MT5 on 2026-12-24 at 13:16:25. Production M6 initialization has been demonstrated on V75 M15; five-timeframe closed-candle processing remains unconfirmed.

## M6 interpretation limits

- BSL/SSL/EQH/EQL and sweeps are deterministic chart-price labels. They do not prove resting orders, stop runs, manipulation, or institutional intent.
- FVG and CE events describe OHLC patterns, not fair value, an entry, or predictive edge. Same-candle lifecycle ordering is a reporting convention because OHLC does not reveal intrabar order.
- All defaults are configurable engineering conventions, not optimized parameters. Sensitivity and out-of-sample validation remain necessary.
- M0 history expansion beyond configured H1/M15/M1 caps remains outstanding; no broker-wide historical completeness has been established.
- Do not start M7 until M6 has passed all automated, MetaEditor, MQL self-test and active-terminal integration gates.

## Runtime evidence still needed

- Capture explicit per-timeframe readiness evidence and closed-candle summaries, including M15.
- Capture at least one accepted closed candle per timeframe with the new M6 processing summary and record counts. A summary with zero events is evidence of processing; no summary remains insufficient evidence.
- Do not treat lack of event logs as evidence that no qualifying price pattern occurred, and do not claim a live sweep/FVG without the corresponding event record.
