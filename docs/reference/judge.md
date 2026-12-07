# The judge

The process that decides whether a change really is a change: how it is started, what it
accepts, what it returns, and why the proposer cannot reach it.

**The judge is not in the harness's address space.** A rule the proposer promises to
respect is not a boundary; a check the proposer can edit is not a boundary either. The
boundary that holds against an agent genuinely trying to improve itself is one the proposer
cannot reach.

`eutopia-judge` is one of the two components this repository ships.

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
