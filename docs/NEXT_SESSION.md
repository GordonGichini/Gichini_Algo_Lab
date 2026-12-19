# Next session

## First action

Launch the retained MT5 installation and verify **File → Open Data Folder**. Compile the new exporter in its MetaEditor, then deploy source and binary to the verified Data Folder's `MQL5/Scripts/PULSE75/`. Run the bounded pagination test in [Testing](TESTING.md) and retain Experts logs, page/state files, metadata, and outputs.

## After bounded pagination passes

Resume from an intentionally interrupted run with identical settings; then change a retrieval setting and confirm incompatible checkpoint rejection. Next, run an expanded V75 history collection and validate the datasets. Compare `SERIES_FIRSTDATE`, `SERIES_SERVER_FIRSTDATE`, `SERIES_TERMINAL_FIRSTDATE`, `SERIES_BARS_COUNT`, and the exported time range without treating symbol-wide dates as timeframe coverage. Update the [M0 research report](research/M0_V75_EXPORT_2026-12-19.md) only from the new evidence.

## Source delivery

The authenticated account is `RichGor-hub`; no exact `PULSE75` repository exists under it. Confirm repository visibility, then create the intended repository, set origin, commit the local feature branch, push, and open a pull request after MT5 runtime tests are verified. Jira issue G1CH1N1-38 also needs an evidence update; do not close M0.

## Constraints

- Preserve the EA source and signal-only behavior.
- Do not start AMD implementation.
- Keep compiled binaries, secrets, logs, and raw market data out of Git.
- No server-history completeness claim without verified coverage evidence.
