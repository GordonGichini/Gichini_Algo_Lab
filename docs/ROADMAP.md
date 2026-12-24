# Roadmap

Development proceeds in dependency order. A milestone is complete only with working functionality, relevant tests, observed evidence, documentation, known limitations, and acceptance criteria met.

## Phase 1 — data infrastructure

1. **M0 — Export and validate V75 historical data**: inspect history coverage for W1, D1, H4, H1, M15; export reproducible OHLC; report gaps and quality; design Deriv API ingestion.
2. Preserve source data and metadata, use consistent UTC timestamps, and handle gaps, duplicates, malformed rows, and out-of-order observations.

## Phase 2 — market intelligence

3. **M1 — Clean signal-only EA foundation**: confirm compile, initialization, symbol properties, candle detection, and absence of order submission.
4. **M2 — Independent multi-timeframe data contexts**: complete at `d6e6ed3`; user-reported MT5 self-test passed 27/27 checks and the EA initialized/detected candle events on M5.
5. **M3 — Hypothetical risk engine**: complete with user-reported 2026-12-24 MT5 evidence (43/43 checks); no broker execution.
6. **M4 — Market structure foundation**: accepted base commit `6fefe87` for M5. The retained M4 docs still record an earlier failed runtime run, and the corrected-run transcript is not present in this checkout; preserve that evidence distinction.
7. **M5 — AMD state machine**: source-complete at parent release commit `e03d77a`; user-supplied evidence records standalone H4 self-test 35/35, successful production EA compilation, H4 initialization/MTF logs, and separate M15 candle processing. No confirmed AMD setup is evidenced.
8. **M6 — Liquidity sweeps, FVGs, and CE**: implementation remains in progress on `feat/m6-liquidity-fvg-ce`; Python suite passes 69 tests, the corrected standalone MQL self-test passed 52/52 on V75 H4, and retained MetaEditor compiled the EA/test with 0 errors/warnings. Production initialization is demonstrated on V75 M15, but five-timeframe candle processing remains unconfirmed.
9. **M7 — Explainable signal generation and validation**.
10. **M8 — Virtual trade tracking**.

## Phase 3 — contract intelligence

Build independent evaluators for Rise/Fall, Higher/Lower, Touch/No Touch, Matches/Differs, and Accumulators from verified contract mechanics and actual quotes.

## Phase 4 — quantitative validation

Add replay/backtesting, walk-forward and out-of-sample evaluation, sensitivity analysis, and realistic execution assumptions. Prevent look-ahead bias and report expectancy, drawdown, risk, and uncertainty.

## Phase 5 — risk and execution

Develop hypothetical exposure and simulated execution controls. Keep binary-style stake calculations distinct from MT5 volume calculations. Live orders remain disabled pending validation and separate explicit authorization.

## Phase 6 — product development

Only after analytical validation, consider dashboards, signal reporting, portfolio monitoring, MT5 integration, and productization.

## Current gate

M0 core historical-data infrastructure and checkpoint/resume validation are complete: the 2026-12-23 six-timeframe export passed structural validation and the H4 checkpoint resumed successfully. Expand H1/M15/M1 beyond the 20,000-bar limit where history is available and assess coverage as a separate task. W1/D1/H4 reached the available terminal boundary, which does not establish broker-wide completeness. The M1 tick-gap investigation is complete but does not establish whether the broker generated ticks during those intervals.

M4 commit `6fefe87` is the accepted base for M5 per the user brief. Existing M4 documentation preserves the earlier 79-check/10-failure report. M5 release source is complete at `e03d77a` with user-supplied compile and runtime evidence. M6's 69-test Python suite, 52/0 standalone MQL test, and retained MetaEditor compilation are documented in the M6 report. Production initialization has been demonstrated on M15, but complete five-timeframe processing remains outstanding.
