# Project status

Last audited: 2026-12-17 (Africa/Nairobi project context).

## Repository baseline

- Canonical repository: `~/Projects/PULSE75`.
- Branch: `main`; repository had no commits at inspection.
- Initial tracked baseline is being prepared from the EA source and project documentation.
- `MQL5/Experts/Pulse75.mq5` SHA-256 matches the source under the active MT5 installation (`~/.wine/drive_c/Program Files/MetaTrader 5/MQL5/Experts/Pulse75.mq5`): `af3798eb0b1c6e85e28c374cda0f0ec777be9b266e6a9b810c167bb4efb21860`.
- No EA source changes were made during this audit.

## M1 — signal-only EA foundation

Verified from existing MT5 logs and source inspection:

- PULSE75 appears in the active MT5 Experts location / Navigator.
- MT5 recorded the expert loaded on `Volatility 75 Index` at `D1`.
- The EA logged `PULSE75 INITIALIZED SUCCESSFULLY`.
- It logged symbol specifications: digits 2; point 0.01; tick size 0.01; tick value 0.0001; min volume 0.01; max volume 15.0; volume step 0.001.
- Source inspection found no broker order submission calls. The EA currently only reports operating mode, chart/symbol information and candle changes.

Still outstanding:

- Independently compile the repository source in MetaEditor and preserve the compile result.
- Deploy that tested build to the active MT5 Experts directory.
- Attach it to a V75 M15 chart and retain initialization evidence for that chart/timeframe.
- Observe a new M15 candle and verify `New candle detected` in the Experts log.

M1 is not complete until these acceptance checks have evidence. The prior D1 initialization does not prove M15 candle logging.

## M0 — historical data foundation

- Exact observed MT5 symbol name: `Volatility 75 Index`.
- Historical coverage by W1, D1, H4, H1, and M15: not evaluated.
- OHLC export: not implemented.
- Deriv API ingestion: not implemented.
- Instrument metadata and data-quality report: not yet created.

## Other milestones

M2–M9 and strategy/contract phases remain unimplemented. Do not mark them complete based on architecture or documentation alone.
