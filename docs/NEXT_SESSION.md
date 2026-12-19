# Next session

## First action

Launch the retained MT5 installation and verify **File → Open Data Folder**. Compile the new exporter in its MetaEditor, then deploy source and binary to the verified Data Folder's `MQL5/Scripts/PULSE75/`. Run the bounded pagination test in [Testing](TESTING.md) and retain Experts logs, page/state files, metadata, and outputs.

## After bounded pagination passes

Resume from an intentionally interrupted run with identical settings; then change a retrieval setting and confirm incompatible checkpoint rejection. Next, run an expanded V75 history collection and validate the datasets. Compare `SERIES_FIRSTDATE`, `SERIES_SERVER_FIRSTDATE`, `SERIES_TERMINAL_FIRSTDATE`, `SERIES_BARS_COUNT`, and the exported time range without treating symbol-wide dates as timeframe coverage. Update the [M0 research report](research/M0_V75_EXPORT_2026-12-19.md) only from the new evidence.

## Source delivery

Implementation commit `f6a31c9` is on `feat/m0-historical-pagination`, tracking `origin/feat/m0-historical-pagination`; PR #1 is open against `main`. Review any follow-up commit locally and do not push it until the user has reviewed the summary and confirmed. Do not merge PR #1. Jira issue G1CH1N1-38 also needs an evidence update; do not close M0.

## Constraints

- Preserve the EA source and signal-only behavior.
- Do not start AMD implementation.
- Keep compiled binaries, secrets, logs, and raw market data out of Git.
- No server-history completeness claim without verified coverage evidence.
