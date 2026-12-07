# Working agreement

Read this before changing anything in this repository. It states what must stay true, not how to
do a task.

## What this repository is

`eutopia-rsi` — self-improvement: what an instance records, what it decides to change, and
the judge that decides whether the change is one. Two executables, one address space each:
the agent-side component and `eutopia-judge`.

The design this implements is [Eutopia's architecture](https://github.com/Astra-Lab-Group/eutopia).

## Hard rules

1. **The judge is not in the harness's address space.** A rule the proposer promises to
   respect is not a boundary, and a check the proposer can edit is not a boundary either.
   The judge's source is installed by the deployer, its credentials differ from the
   harness's, it shares no file descriptors, and the harness has no write permission on its
   directory. A writable copy of its source breaks the boundary as completely as a writable
   original would.
2. **Exiting is an answer.** An unparseable request does not default to adoption: the judge
   exits, the harness records the request as failed, and silence is not consent.
3. **The improvement layer modifies no component.** A change reaches the running system by
   a commit and a channel pin, never by writing a working tree the layer does not own.
4. **A segment may be discarded; the ledger may not.** A segment is a runtime buffer. The
   ledger is the source of truth.
5. **The second gate is the design.** A signature never seen before has a baseline of zero,
   so its growth ratio is infinite: a new problem outranks a chronic one.
6. **Three kinds of change have no run that decides them** — a skill, a project's own
   settings, and the prompt itself. For those the judge rules on whether the evidence is
   sufficient, not on whether an effect was achieved. There is no one-shot adoption, and
   that is the design.
7. **`master` receives nothing but merges.** Work on `feature/<topic>`, merge into
   `development`, reach `master` through a pull request.
8. **No private topology in committed content.**

## Document rules

- Type first: reference states *what*, explanation states *why*, how-to states *steps*.
- Each document has a scope section stating what it fixes and at what granularity.
- Links, never copies. Mermaid for diagrams.

## Commits

- Signed; the identity is in `AGENTS.local.md`.
