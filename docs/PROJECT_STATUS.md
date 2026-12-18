# Project status

Last updated: 2026-12-18 (Africa/Nairobi project context).

## Repository baseline

- Canonical repository: `~/Projects/PULSE75`.
- Branch: `main`; an initial local baseline commit exists. No remote was created or pushed.
- `MQL5/Experts/Pulse75.mq5` SHA-256 matches the source under the active MT5 installation (`~/.wine/drive_c/Program Files/MetaTrader 5/MQL5/Experts/Pulse75.mq5`): `af3798eb0b1c6e85e28c374cda0f0ec777be9b266e6a9b810c167bb4efb21860`.
- No EA source changes were made during this audit.

## M1 — signal-only EA foundation — passed per user-provided smoke-test evidence

The user reports fresh repository-source compilation, deployment to the active terminal, attachment to `Volatility 75 Index` M15, successful initialization, symbol-specification retrieval, and an observed new-candle log. Detailed log artifacts were not attached in this task. The EA remains signal-only and its source was not modified for M0.

## M0 — historical data foundation

- Exact observed MT5 symbol name: `Volatility 75 Index`.
- Exporter v0.1 is implemented for W1, D1, H4, H1, M15, and diagnostic M1.
- Offline CSV validator and fixture tests are implemented.
- MetaEditor compile: passed, 0 errors and 0 warnings (active terminal MetaEditor; 2026-12-18).
- Python fixture tests: 4 passed.
- Actual MT5 exports/validation: pending; no MT5 terminal process was running during this implementation, and no dataset was created.
- Historical coverage by timeframe: not yet evaluated; no complete-history claim.
- Current Deriv public API researched and queried: `active_symbols` matched exact name `Volatility 75 Index` to API identifier `R_75` (pip size 0.0001). A small `ticks_history` request returned 10/10, a second older page returned 10/10 with no overlap when `end` was set to one second before the prior page's oldest epoch, and a `ticks` subscription returned a tick for `R_75`. These are interface smoke checks, not historical coverage evidence or an API ingestor.
- Jira G1CH1N1-38 remains in progress; no Jira operation was performed.

M0 remains incomplete until exporter compilation, real exports, validator results, and coverage evidence are recorded.

## Other milestones

M2–M9 and strategy/contract phases remain unimplemented. Do not mark them complete based on architecture or documentation alone.
