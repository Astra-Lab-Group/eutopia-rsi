# The judge

The process that decides whether a change really is a change: how it is started, what it
accepts, what it returns, and why the proposer cannot reach it.

**The judge is not in the harness's address space.** A rule the proposer promises to
respect is not a boundary; a check the proposer can edit is not a boundary either. The
boundary that holds against an agent genuinely trying to improve itself is one the proposer
cannot reach.

The judge is the second of the two executables this repository ships; the component is
`eutopia-rsi`.

## Scope

This document fixes the judge process's interface and boundary: what it is, what constrains
it, what it reads, and what it answers. It does not define how the four objectives are
computed — that is the judge's implementation — and it does not restate the ledger rules in
the [RSI contract](rsi.md).

## Why it is a process

The judge is a separate process with four properties:

| Property | Meaning |
|:--|:--|
| Own source | Its code is not on a path the harness can load |
| Own credentials | The credentials it holds at run time differ from the harness's |
| Own namespace | It does not appear in the harness's process list and shares no file descriptors |
| One-way channel | The harness can send observations and read nothing back |

**The judge is started with no environment.** A variable the harness carries is a credential
it can hand over, so none of them are passed; the program is named by an absolute path, so
nothing here needs `PATH`.

**The harness has no write permission on the judge's source directory.** The judge's source
is installed by the deployer and the harness runs as a different user.

**A writable copy breaks the boundary equally.** If the harness can write a copy of the
judge's source and execute that, the boundary is gone even while the original directory
stays read-only.

## Isolation

The judge runs in a constrained process:

| Constraint | Value |
|:--|:--|
| Filesystem | Only its own source and a read-only validation set |
| Network | None |
| Process | Separate namespace |
| Input | Standard input |
| Output | Standard output |

**The validation set is read-only for the judge too.** It is pinned at proposal time, and
the judge checks the hash of the set it is given against the one it holds.

## Interface

The judge reads one request from standard input and writes one answer to standard output.

A request names a candidate, a validation set with a hash, and the four objectives before
and after. An answer is either `adopted`, or `rejected` with every breach listed.

**A candidate is a tree, not a string.** An interface that can only carry text leaves the
judge unable to check the candidate's structure, only its bytes.

## Pinning the validation set

The request carries the validation set together with its digest. **The judge checks the
digest against the set it holds**, and a mismatch is refused rather than scored.

**The validation set is frozen at proposal time.** An improver cannot change the judge's
scoring logic; changing what counts as passing has the same effect, so that definition is
pinned too.

**The validation set changes on its own, never with the change it judges.** A suite edit is
a separate change with its own review, because an improvement arriving together with the
test it must pass has already decided its own verdict.

## What the judge decides depends on the evidence

A measurement and a review are not the same kind of evidence, and the judge does not treat
them as one.

| Evidence available | What the judge decides |
|:--|:--|
| A measurement — a candidate run against a validation set | Whether the change **achieved** it |
| No measurement — a skill, a settings file, the prompt | Whether the evidence is **sufficient** |

**Where a measurement exists, the verdict is about the change.** The four objectives are
compared before and after, and a breach is a reason to reject.

**The limits those objectives are compared against are configuration.** A breach names the
objective and how far it went. A deployment that tolerates a slower run says so in its
config, not in the judge.

**Where none exists, the verdict is about the evidence.** The judge checks that the change
is well formed — the skill follows its format, the settings file parses, the sections are
declared — and that a review stands behind it. It does not ask whether the change made
anything better, because nothing was measured and nothing outside the change can say so.

**A judge that demanded a measurement here would be demanding something that does not
exist.** An improvement with no external anchor cannot be scored; it can only be examined
and then watched in the use that follows, which is why the cycle repeats.

## Exiting is an answer

An unparseable request does not default to adoption. The judge exits without an answer, the
harness sees a non-zero exit, records the request as failed, and keeps the observation.

**A judge that cannot read its input does not adopt anything.** Silence is not consent.

## Composition

`judge` is named in the composition alongside `rsi`, so a deployment that improves nothing
— one that pins its channels and stops — runs no judge either.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can be told whether a change is
one. `judge` ships with the harness, and it has no "disabled" configuration — a deployment
that improves nothing runs no judge, rather than switching the component off.
