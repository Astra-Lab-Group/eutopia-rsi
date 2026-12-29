# The automation entry point. CI calls `make check`; so does a contributor.
#
# Nothing here installs anything. The toolchain arrives from `guix shell -D -f guix.scm`.

SHELL := bash

.PHONY: check docs contract site clean test

# The documents themselves: they hold together, and they say what the
# architecture says about this repository. Nothing here needs an implementation.
docs: pairing contracts
test: contract acceptance

# The contracts as executable assertions, against the implementation. This is a
# different question from whether the documents are sound, and it cannot be
# answered until there is something to run it against.
contract: invariants brake

check: docs test

# Every bilingual pair was edited together.
pairing:
	python3 scripts/verify-pairing.py

# Every component this repository ships has a contract document.
contracts:
	python3 scripts/verify-contracts.py

# The contracts in docs/reference/, as executable assertions. The suite is written
# against the documents, so it runs before there is anything to run it against: with
# no implementation it fails loudly rather than passing by having nothing to check.
invariants:
	@if [ ! -f src/eutopia/rsi.scm ]; then \
	  echo "no implementation at src/eutopia/rsi.scm"; \
	  echo "the contract suite cannot run"; \
	  exit 1; \
	fi
# Guile caches compiled modules under ~/.cache/guile, not beside their source, so
# removing an in-tree `.go` clears nothing. Touching the importer is what forces
# it to be compiled again — a stale copy applies a name as a macro it never was.
	touch test/invariants.scm
	guile -L src test/invariants.scm

# The four paths by which the improving process could reach the judge. PLAN §0.2.0
# makes the brake the reason the project exists, so these assertions run with the
# contracts, not as an extra.
brake:
	touch test/brake.scm
	guile -L src test/brake.scm

# The milestone's Acceptance block, condition by condition, through the components
# rather than through a stub. A green suite is not a release: the suite asserts
# components, this asserts the join.
acceptance:
	touch test/acceptance.scm
	guile -L src test/acceptance.scm

site:
	mkdocs build --clean --strict

clean:
	rm -rf site
