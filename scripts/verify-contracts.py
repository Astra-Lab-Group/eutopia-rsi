#!/usr/bin/env python3
"""Check that every component this repository ships has a contract document.

    python3 scripts/verify-contracts.py

Exit status: 0 every component is documented, 1 otherwise.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs" / "reference"

# The component this repository ships, and the contract documents it carries: its own,
# and the judge executable's. The judge is an executable of the component, not a second
# component — the harness repository's `architecture.md` lists one component here.
COMPONENTS = {
    "eutopia-rsi": ("rsi", "judge"),
}

PROVIDERS = ("spawn", "fork", "acp")
DOCUMENTS = sorted(doc for documents in COMPONENTS.values() for doc in documents)

failures: list[str] = []
passes = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passes
    if ok:
        passes += 1
        print(f"ok   {name}")
    else:
        failures.append(name)
        print(f"FAIL {name}" + (f"\n     {detail}" if detail else ""))


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_every_component_has_a_document() -> None:
    missing = []
    for component, documents in COMPONENTS.items():
        for doc in documents:
            path = DOCS / f"{doc}.md"
            if not path.exists():
                missing.append(f"{component}: no {doc}.md")
            elif component not in read(path) and component not in read(ROOT / "README.md"):
                missing.append(f"{component}: named in neither {doc}.md nor README")
    check("every component is named in a document", not missing, "; ".join(missing))


def test_every_document_has_a_scope() -> None:
    missing = [d for d in DOCUMENTS
               if not re.search(r"^#{2,4} (Scope|范围)$", read(DOCS / f"{d}.md"), re.M)]
    check("every document states its scope", not missing, ", ".join(missing))


def test_scope_states_what_it_excludes() -> None:
    vague = []
    for d in DOCUMENTS:
        text = read(DOCS / f"{d}.md")
        m = re.search(r"^#{2,4} (Scope|范围)\n\n(.*?)(?=\n#{1,4} )", text, re.S | re.M)
        if not m:
            continue
        body = re.sub(r"\s+", " ", m.group(2))
        if not re.search(r"(\bdoes not\b|\bdo not\b|不)", body, re.I):
            vague.append(d)
    check("every scope states what the document does not cover", not vague, ", ".join(vague))


def test_readme_lists_every_component() -> None:
    readme = read(ROOT / "README.md")
    missing = [c for c in COMPONENTS if c not in readme]
    check("the README names every component", not missing, ", ".join(missing))


def test_no_private_topology() -> None:
    pattern = re.compile(r"(astra-lab\.org|nb\.internal|10\.\d+\.\d+\.\d+|192\.168\.|\.kdbx|KeePass)")
    offenders = []
    for path in list(DOCS.glob("*.md")) + [ROOT / "README.md", ROOT / "AGENTS.md"]:
        for i, line in enumerate(read(path).splitlines(), 1):
            if pattern.search(line):
                offenders.append(f"{path.name}:{i}")
    check("committed content names no internal host or credential path",
          not offenders, ", ".join(offenders))




def test_no_capability_is_a_toggle() -> None:
    """The layer is necessary: each component says how a deployment does without it,
    rather than offering a flag that switches it off."""
    vague = []
    for d in DOCUMENTS:
        text = read(DOCS / f"{d}.md").lower()
        if not any(k in text for k in ('no "disabled" configuration', '没有「禁用」配置',
                                       'names no schedule', '不列调度',
                                       'names none', '不列')):
            vague.append(d)
    check("each component states it has no disabled configuration",
          not vague, ", ".join(vague))


def test_the_judge_is_a_separate_process() -> None:
    """The judge is not in the harness's address space; the proposer cannot reach it."""
    text = read(DOCS / "judge.md").lower()
    check("the judge is stated to be outside the harness's address space",
          "not in the harness" in text or "separate process" in text)


def test_a_writable_copy_breaks_the_boundary() -> None:
    """A writable copy of the judge's source removes the boundary as completely as a
    writable original would."""
    text = read(DOCS / "judge.md").lower()
    check("the judge contract states that a writable copy breaks the boundary",
          "writable copy" in text)


def test_values_are_in_the_composition() -> None:
    """A component's configuration is a value the composition carries, not a file
    the harness reads."""
    vague = []
    for d in DOCUMENTS:
        text = read(DOCS / f"{d}.md").lower()
        if "composition" not in text and "组合" not in text:
            vague.append(d)
    check("each component states its configuration is a value in the composition",
          not vague, ", ".join(vague))


def test_no_component_grants_what_the_composition_did_not() -> None:
    """A component cannot give a step a capability the composition did not."""
    vague = []
    for d in DOCUMENTS:
        text = read(DOCS / f"{d}.md").lower()
        if not any(k in text for k in ("composition", "组合", "the session", "会话", "permission", "keyring", "access")):
            vague.append(d)
    check("each component states what it does not decide",
          not vague, ", ".join(vague))


def test_each_component_says_what_it_is_not() -> None:
    """Each component names what it is not, so neighbouring components do not get
    mistaken for it."""
    vague = []
    for d in DOCUMENTS:
        text = read(DOCS / f"{d}.md").lower()
        if not any(k in text for k in ("is not", "does not do", "not a ", "不是")):
            vague.append(d)
    check("each component states what it is not", not vague, ", ".join(vague))

def main() -> int:
    tests = [v for k, v in sorted(globals().items()) if k.startswith("test_")]
    for t in tests:
        t()
    print(f"\npassed: {passes}  failed: {len(failures)}")
    if failures:
        print("\nfailures:")
        for f in failures:
            print(f"  {f}")
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
