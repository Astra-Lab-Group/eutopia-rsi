# Working agreement

Read this before changing anything in this repository. It states what must stay true, not how to
do a task.

## What this repository is

Two components, two directions: who reaches an instance, and what the harness carries out
with. Neither is a policy about what an agent may do — that is permission and approval, in
the execution layer.

The design this implements is [Eutopia's architecture](https://github.com/Astra-Lab-Group/eutopia).

## Hard rules

1. **`access` owns the whole admission decision.** The account store, the login page, the
   rate limiter and the locality rule are one component because they answer one question.
   A rule patched in front of another component's gate makes that gate's own rule
   unreachable from outside it — which is how a caller-supplied `Host` header came to be
   trusted.
2. **Locality comes from the peer address, never from a header.** A caller writes its own
   headers; it does not write the address it connected from.
3. **The harness domain is read by the harness alone.** No component that runs on behalf of
   a model reads `keyring`. An agent that needs a credential asks `tool-credential`.
4. **Credentials have three domains, and they are paths rather than databases.** A
   deployment may keep them in one store or in three; a store that does so is warned at
   load rather than refused, because the choice is the deployment's. What is recommended is
   separation.
5. **A store declares what it can do per domain; a component declares what it needs.** The
   two are checked when the composition loads, so an incapable store fails with both named
   rather than with an empty value at the moment of the write.
6. **`master` receives nothing but merges.** Work on `feature/<topic>`, merge into
   `development`, reach `master` through a pull request.
7. **No private topology in committed content.**

## Document rules

- Type first: reference states *what*, explanation states *why*, how-to states *steps*.
- Each document has a scope section stating what it fixes and at what granularity.
- Links, never copies. Mermaid for diagrams.

## Commits

- Signed; the identity is in `AGENTS.local.md`.
