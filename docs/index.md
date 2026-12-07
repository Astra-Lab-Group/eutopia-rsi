# Eutopia RSI

Self-improvement: what an instance records, what it decides to change, and the judge that
decides whether the change is one.

| Component | Responsibility |
|:--|:--|
| [`eutopia-rsi`](reference/rsi.md) | Observation, thresholds, requests, ledger |
| [`eutopia-judge`](reference/judge.md) | Decides whether a change is a change, from a process the proposer cannot reach |

Each component has its own contract in [Reference](reference/), in English and Chinese,
with a record that keeps the two sides in step.

## The boundary is a process, not a rule

A rule the proposer promises to respect is not a boundary; a check the proposer can edit is
not a boundary either. The judge's source is installed by the deployer, its credentials
differ from the harness's, it shares no file descriptors, and the harness has no write
permission on its directory — a writable copy breaks the boundary as completely as a
writable original would.
