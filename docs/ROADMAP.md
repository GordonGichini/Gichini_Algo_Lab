# Roadmap

Development proceeds in dependency order. A milestone is complete only with working functionality, relevant tests, observed evidence, documentation, known limitations, and acceptance criteria met.

## Phase 1 — data infrastructure

1. **M0 — Export and validate V75 historical data**: inspect history coverage for W1, D1, H4, H1, M15; export reproducible OHLC; report gaps and quality; design Deriv API ingestion.
2. Preserve source data and metadata, use consistent UTC timestamps, and handle gaps, duplicates, malformed rows, and out-of-order observations.

## Phase 2 — market intelligence

3. **M1 — Clean signal-only EA foundation**: confirm compile, initialization, symbol properties, candle detection, and absence of order submission.
4. **M2 — Independent multi-timeframe data contexts**: complete at `d6e6ed3`; user-reported MT5 self-test passed 27/27 checks and the EA initialized/detected candle events on M5.
5. **M4 — Market structure foundation**: current; liquidity logic remains out of scope.
6. **M5 — AMD state machine**, only after its inputs and definitions are sufficiently specified.
7. **M6 — Liquidity sweeps, FVGs, and CE** with lifecycle and expiry rules.
8. **M7 — Explainable signal generation and validation**.
9. **M3 — Hypothetical risk calculator** (runtime-accepted 2026-12-24; no live execution).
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

M0 core historical-data infrastructure and checkpoint/resume validation are complete: the 2026-12-23 six-timeframe export passed structural validation and the H4 checkpoint resumed successfully. Expand H1/M15/M1 beyond the 20,000-bar limit where history is available and assess coverage as a separate task. W1/D1/H4 reached the available terminal boundary, which does not establish broker-wide completeness. The M1 tick-gap investigation is complete but does not establish whether the broker generated ticks during those intervals. Do not start AMD implementation before data readiness and explicit rule definitions.

M0–M3 are complete. M4 is in progress on `fix/m4-market-structure-state-machine`. The 2026-12-24 79-check MT5 run reported 10 failures caused by two test fixtures that did not produce their intended HL/LH pivots. The fixtures are corrected and regression-tested in Python; MetaEditor compilation and a new active-terminal self-test remain required before acceptance. Do not start M5. Retain the M0 coverage limitations above.
