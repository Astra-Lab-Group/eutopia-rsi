# What an instance records, and what it decides to change

Observation, thresholds, requests, ledger: how an instance records its own failures,
decides that one is worth improving, and keeps the conclusion. The improvement layer
produces a candidate and its evidence and hands them to the judge; it modifies no component.

`eutopia-rsi` ships two executables. They share a repository because they share the
ledger's data shapes; they do not share an address space, because the judge must be
unreachable from the process that proposes a change.

`eutopia-rsi` is one of the two components this repository ships.

## Scope

This document fixes the data shapes and decision rules: observation and ledger structure,
the three gates, and what the improvement layer does with a candidate. It does not define
how the judge scores — that is [the judge](judge.md) — and it does not describe an
implementation. It does not cover what a component is changed *to*; a candidate is a
commit and a channel pin, and reaching the running system that way is not this component's
work.

## One failure is one observation

An observation carries an idempotency key, a timestamp, a failure signature, and optionally
a duration, a session reference and a single-line note. Re-sending the same record does not
double-count: the key is the record's identity, not a hint.

**A signature is a triple** of stage, category and subject — a stage such as `tool-call`,
a category such as `timeout`, a subject such as `tool:terminal`.

**The signature must be coarse enough to aggregate and fine enough to separate.** Finer
hides two causes in one bucket; coarser makes the count meaningless.

## A segment is a buffer, not the ledger

Observations are written per hour, each segment capped by a count; a full segment closes
and a new one opens.

**The ledger is the source of truth.** A segment may be compacted, archived or discarded.
The ledger may not.

## Three gates, and which one is the design

A signature produces a request only when three conditions hold together:

| Gate | Condition | A refusal means |
|:--|:--|:--|
| Count | Occurrences in the window reach the floor | Sporadic, not worth it |
| Growth | Ratio against the preceding window reaches the floor | **Chronic**, not new |
| Cooldown | The cooldown since the last request for this signature has elapsed | Already being handled |

**The second gate is the core of the design.** A signature never seen before has a baseline
of zero, so its growth ratio is infinite: a new problem outranks an old one. A failure that
always happens is not a regression, however often it happens.

**The gates are configuration.** The floors and the cooldown are values of `config`; a
deployment that wants a request sooner lowers a floor rather than replacing this component.

## What the improvement layer does not do

**It modifies no component.** It produces a candidate and its evidence and hands them to
the judge. The change reaches the running system by a commit and a channel pin, never by
the improvement layer writing to a working tree it does not own.

**It does not decide whether a change is one.** The judge does, and the judge is a separate
process the proposer cannot reach. A rule the proposer promises to respect is not a
boundary; a check the proposer can edit is not a boundary either.

## The four objectives presuppose a run that has not been placed

`pass`, `tokens`, `latency-ms` and `violations` are measured by executing the candidate
against the validation set, and every case starts an agent and calls a model. The judge
holds neither, so the run belongs to a component outside this contract, and the answer it
returns must still reach the judge without the judge gaining a way to reach it.

## Composition

`rsi` is named in the composition alongside the improvement layer it belongs to, so a
deployment that improves nothing — one that pins its channels and stops — carries no
observation, no ledger and no request.

## The obligation it carries

The layer this belongs to is necessary: a complete agent records its own failures. `rsi`
ships with the harness, and it has no "disabled" configuration — a deployment that improves
nothing records nothing, rather than switching the component off.
