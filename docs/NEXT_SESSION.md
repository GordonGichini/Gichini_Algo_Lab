# Next session

## First action

Finish M5 acceptance on `feat/m5-amd-state-machine`, based on accepted M4 commit `6fefe87`. This checkout has no retained MetaEditor or MT5 executable under Wine, so the next single action is to open the repository source in the active terminal's MetaEditor, compile `MQL5/Experts/Pulse75.mq5` and `MQL5/Scripts/PULSE75_TestAMD.mq5`, then run the AMD self-test on `Volatility 75 Index` and retain the Experts log. The source currently has 35 named deterministic checks, including a real M2/M4 startup integration check. Report actual compiler/runtime output before calling M5 accepted.

## M5 acceptance checklist

- Compile EA and AMD self-test; record exact errors/warnings.
- Deploy the repository `.mq5` sources and compiled `.ex5` files only to the verified active MT5 Data Folder.
- Run `PULSE75_TestAMD.mq5`; verify all named synthetic checks and the H4 M2/M4 integration result. No orders should be submitted.
- Attach the EA to V75, observe H4 closed-candle processing and descriptive AMD transition logs, and confirm no signal/order behavior was added.
- Scan source for order submission and position modification calls; review final diff and run the automated checks.

The earlier M4 commit is the base accepted for this M5 branch per the user brief. Its base-commit documents retain a previous 79-check/10-failure report and do not include a corrected MT5 transcript; keep those evidence limits visible.

## Later work

- Do not start M6 before M5 compile, deterministic MQL self-test, and live EA integration acceptance pass.
- M0 core export and controlled checkpoint/resume are complete. H1/M15/M1 expansion beyond 20,000 bars remains a separate history-coverage task; broker-wide completeness has not been established.
- Keep M5's AMD labels as price-pattern hypotheses. Sensitivity and out-of-sample evaluation remain necessary before strategy use.
- Keep compiled binaries, secrets, account details, logs, and raw market datasets out of Git.
