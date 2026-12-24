# Next session

## First action

Complete M5 release review on `feat/m5-amd-state-machine`, based on accepted M4 commit `6fefe87`. Supplied evidence includes the standalone 35/0 H4 self-test, user-reported successful EA MetaEditor compilation, H4 production startup/MTF snapshots with AMD UNKNOWN, and separate M15 closed-candle processing logs. No later H4 AMD transition or confirmed setup is evidenced. The compile transcript/counts were not supplied; this checkout has no retained MetaEditor or terminal executable under Wine for independent reproduction.

## M5 acceptance checklist

- In the active MT5 terminal choose **File → Open Data Folder**. Copy `MQL5/Experts/Pulse75.mq5` and all files under this repository's `MQL5/Include/PULSE75/` to the matching Data Folder paths. Copy `MQL5/Scripts/PULSE75_TestAMD.mq5` into `MQL5/Scripts/`.
- Production EA compilation is user-reported successful. Preserve its distinction from the standalone test and request/record the exact compiler transcript and warning/error counts if available. Compile `PULSE75_TestAMD.mq5` separately with F7 if that source has changed since the reported 35/0 run.
- Run `PULSE75_TestAMD` on `Volatility 75 Index` H4. A 35/0 run was supplied earlier; retain the fresh Experts log for this exact working-tree source.
- The supplied M15 logs show a closed candle loaded at 07:15 and a new 07:30 candle detected at 10:30:00.183. Do not describe this as a confirmed AMD setup. Capture later H4 AMD processing only if additional state-transition evidence is required.
- Scan source for order submission and position modification calls; review final diff and run the automated checks.

The earlier M4 commit is the base accepted for this M5 branch per the user brief. Its base-commit documents retain a previous 79-check/10-failure report and do not include a corrected MT5 transcript; keep those evidence limits visible.

## Later work

- Do not start M6 before production EA compilation and M15 runtime integration are evidenced and the seven omitted M5 source/test/research files are reviewed for staging.
- M0 core export and controlled checkpoint/resume are complete. H1/M15/M1 expansion beyond 20,000 bars remains a separate history-coverage task; broker-wide completeness has not been established.
- Keep M5's AMD labels as price-pattern hypotheses. Sensitivity and out-of-sample evaluation remain necessary before strategy use.
- Keep compiled binaries, secrets, account details, logs, and raw market datasets out of Git.
