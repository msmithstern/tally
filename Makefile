# Tally — build, test and check.
#
#   make           install #lang tally (linked package) and compile it
#   make test      compile, then run every test (tests/run-tests.rkt)
#   make check     check Racket, Z3 and that static checks run
#   make lean      build the Lean model and check its proofs (needs Lean 4.36.0;
#                  not part of `make`)
#   make clean     remove compiled files
#   make uninstall remove the tally package
#
# Needs Racket 9.3 (with Rhombus) and Z3 on PATH (or TALLY_Z3=/path/to/z3).

RACKET ?= racket
RACO   ?= raco

.PHONY: all setup build test check lean clean uninstall

# lake from PATH, else elan's default location.
LAKE ?= $(shell command -v lake 2>/dev/null || echo $(HOME)/.elan/bin/lake)

all: setup build

setup:
	$(RACKET) tools/install.rkt

build: setup
	$(RACO) make -v tally/*.rkt tally/*.rhm tools/*.rkt tests/run-tests.rkt

test: build
	$(RACKET) tests/run-tests.rkt

check: setup
	$(RACKET) tools/check-setup.rkt

lean:
	cd lean && $(LAKE) build

clean:
	find tally tests tools -type d -name compiled -prune -exec rm -rf {} +
	rm -rf lean/.lake

uninstall:
	$(RACO) pkg remove tally
