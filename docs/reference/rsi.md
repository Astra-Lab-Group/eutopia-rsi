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

**The ledger holds conclusions, not raw observations.** An entry records the pattern that
triggered it, the change it produced, and the verdict; the observations behind it are
summarised there. A segment is where observations wait until one of them matters — a later
cycle reads the ledger, not the failures.

## What the ledger holds

An entry records three things: the pattern that triggered it, the change it produced, and
how that change was judged.

**The trigger** is the signature, how often it appeared, and the request it came from, so a
reader can tell which failure the entry answers.

**The change** names the component and the version it reached — a commit and a channel pin —
and what was altered. The ledger records where the change lives; the commit is the diff.

**The evidence** is the validation set together with the digest it was pinned with, and the
four objectives before and after. Where no run exists, it is the form of the change and the
review standing behind it instead.

**The verdict** is `adopted` or `rejected`, and a rejection lists every breach.

**An entry is never edited.** A component measured at a later version is a later entry, so
"how good was this component at that version" is answered by what the ledger already holds.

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

**The window is configuration as well.** The count and the ratio are measured over a window
and against the one before it, and how long that window is belongs to `config` beside the
floors.

## What a request carries, and where it goes

A request names the signature it came from and the statistics that crossed the gates: the
count in the window, the count in the one before it, when the pattern was first and last
seen, and how many samples travel with it. It carries the instance that observed it, a
time, and an id that is the request's identity — the same request sent twice opens one
case, not two.

**A request carries no patch.** It may carry a hypothesis and a suggestion as text, because
an observer's reading of its own failure is evidence. The change itself is produced by the
improvement layer, the party able to verify it.

**Where it goes follows who is there to act on it.** An instance serving a user sends it
where the user will see it. An instance whose user is not present — an executor, or a
superior agent nobody is at the interface of — sends it to its own superior. A receiver
that cannot act on it refuses it by name, so a request is never lost in silence.

**A refusal is recorded too.** A signature whose request was refused is recorded with the
reason, so the same pattern does not come back next window unchanged.

## What the improvement layer does not do

**It modifies no component.** It produces a candidate and its evidence and hands them to
the judge. The change reaches the running system by a commit and a channel pin, never by
the improvement layer writing to a working tree it does not own.

**It does not decide whether a change is one.** The judge does, and the judge is a separate
process the proposer cannot reach. A rule the proposer promises to respect is not a
boundary; a check the proposer can edit is not a boundary either.

**A candidate does not reach security configuration on its own.** How an instance
authenticates, what it may reach, and what confines it change when a person permits it,
not when a threshold is crossed.

## What an evaluation can decide, and what it cannot

The four objectives measure an executable candidate by running it. Three kinds of change
have no executable candidate, and each fails for a different reason:

| Kind | Example | Why no run decides it |
|:--|:--|:--|
| A skill | How to create a repository | A one-time action; done correctly it leaves no failure to count |
| A project's own settings | Where a repository stores its credentials | Every project differs, so there is no shared validation set to run against |
| The prompt itself | Which sections the assembler arranges | It shapes every request at once, so its effect is diffuse rather than measurable per case |

**None of the three has an external anchor.** A test asserts something written independently
of the code it tests. These changes have nothing outside themselves to be checked against —
a model's own judgement of whether a skill reads better is the same class of judgement as
the change it is judging.

**What is available instead is a programmatic check and a review.** A programmatic check
answers whether the change is well formed — the skill follows its format, the settings file
parses, the sections are declared. A review answers whether it is any good. Neither is a
measurement, and neither produces a number the judge can compare against a baseline.

**So there is no one-shot adoption for these changes, and that is the design rather than a
gap.** An improvement that cannot be measured once is measured over time: the change is
made, its form is checked, a person or a model reads it, and the effect is watched in the
use that follows. The cycle repeats because the first observation is never the whole story.

**The judge's role changes with the evidence.** Where a measurement exists, it decides
whether the change achieved it. Where none exists, it decides whether the evidence is
sufficient — that the change is well formed and that a review stands behind it. A judge
that demanded a measurement here would be demanding something that does not exist.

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
