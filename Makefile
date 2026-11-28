# FizzBuzz Formal Methods Edition
# Every target records its results in reports/latest/results.tsv;
# `make report` turns them into reports/latest/REPORT.md.

.PHONY: setup build test prove model-check verify-impl verify mutation-test mutation-quick mutants-auto report clean fresh

setup:            ## install pinned toolchains into .tools/
	scripts/setup.sh

fresh:            ## start a new results file (keeps mutation results)
	rm -rf reports/latest/results.tsv reports/latest/results.json reports/latest/REPORT.md \
	  reports/latest/logs reports/latest/axiom_audit.txt
	mkdir -p reports/latest

build:            ## fmt, warnings-as-errors build, clippy, no unsafe
	scripts/stage.sh build

test:             ## unit/CLI tests, Proptest, Quint Connect model-based tests
	scripts/stage.sh test

prove:            ## Lean proofs, axiom audit, Aeneas extraction drift check
	scripts/stage.sh prove

model-check:      ## Quint typecheck + simulation, Apalache, TLC
	scripts/stage.sh model-check

verify-impl:      ## Verus and Kani on the Rust implementation
	scripts/stage.sh verify-impl

# All required verification. Each stage runs even if an earlier one failed,
# then the report decides: overall PASS only if every check passed.
verify: fresh
	-scripts/stage.sh build
	-scripts/stage.sh test
	-scripts/stage.sh prove
	-scripts/stage.sh model-check
	-scripts/stage.sh verify-impl
	scripts/report.py

# Mutation runs are resumable: rerunning continues from
# reports/latest/mutation/results.jsonl. Add ARGS=--fresh to start over.
MUTATION_JOBS ?= 2

mutation-test:    ## all hand-written mutants vs every verification method
	python3 tests/mutation/run.py --mode full --jobs $(MUTATION_JOBS) $(ARGS)

mutation-quick:   ## one mutant per detection pattern, plus the equivalent-mutant control
	python3 tests/mutation/run.py --mode quick --jobs $(MUTATION_JOBS) $(ARGS)

mutants-auto:     ## cargo-mutants: generated mutants vs the test suites
	scripts/cargo_mutants.sh

report:
	scripts/report.py

clean:
	cargo clean
	rm -rf reports/latest spec/quint/_apalache-out
