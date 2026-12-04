# Tally — build, test and check.
#
#   make           install #lang tally (linked package) and compile it
#   make test      compile, then run every test (tests/run-tests.rkt)
#   make check     check Racket, Z3 and that static checks run
#   make clean     remove compiled files
#   make uninstall remove the tally package
#
# Needs Racket 9.3 (with Rhombus) and Z3 on PATH (or TALLY_Z3=/path/to/z3).

RACKET ?= racket
RACO   ?= raco

.PHONY: all setup build test check clean uninstall

all: setup build

setup:
	$(RACKET) tools/install.rkt

build: setup
	$(RACO) make -v tally/*.rkt tally/*.rhm tools/*.rkt tests/run-tests.rkt

test: build
	$(RACKET) tests/run-tests.rkt

check: setup
	$(RACKET) tools/check-setup.rkt

clean:
	find tally tests tools -type d -name compiled -prune -exec rm -rf {} +

uninstall:
	$(RACO) pkg remove tally
