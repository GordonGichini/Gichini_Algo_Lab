# Next session

## Objective

Compile and run the M0 exporter in active MT5, then record actual history coverage and validation evidence.

## First action

The exporter compiled with 0 errors and 0 warnings. Deploy the source and compiled binary into the active terminal's `MQL5/Scripts`, run on `Volatility 75 Index` with a modest bar count, validate all generated CSVs, and retain Experts log, metadata, and validator JSON.

## After the first export

Inspect coverage and candidate gaps for W1, D1, H4, H1, M15, and diagnostic M1. Verify the timestamp basis. The official public API lookup returned `R_75` for `Volatility 75 Index`; begin a separate ingestion design only after the MT5 coverage report is captured. Keep MT5/API datasets separate pending reconciliation.

## Constraints

- Preserve the current EA source and keep it signal-only.
- Do not start AMD implementation.
- Do not commit `.ex5`, secrets, logs, or market datasets.
- Do not create a remote or push without explicit approval.
