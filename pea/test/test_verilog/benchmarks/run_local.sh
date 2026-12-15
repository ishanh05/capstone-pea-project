#!/usr/bin/env bash
#
# Run Verilog tests locally with Icarus Verilog (iverilog) instead of the
# dlv/Vivado flow, and print their cycle counts in the terminal.
#
# Usage (from anywhere in the repo):
#   test/test_verilog/benchmarks/run_local.sh              # every test_bench_* test, then a summary table
#   test/test_verilog/benchmarks/run_local.sh <test dir>... # just these tests (test_bench_*, test_cycles, ...)
#
# Each test is built and run in a temporary directory, so no build files end
# up in the repo. The test's testbench, commands.txt and design come from its
# dlvconfig, exactly as dlvrunme would use them. out.txt is compared with
# correct-output.txt, and bench.txt / cycles.txt are copied back into the test
# directory so summarize_benchmarks.py can read them.
#
# Needs: iverilog + vvp (brew install icarus-verilog), gcc, python3.

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_VERILOG="$(dirname "$HERE")"
ROOT="$(cd "$TEST_VERILOG/../.." && pwd)"

# Homebrew's bin folder is not on every shell's PATH (e.g. some editor
# terminals), so look in its standard locations too.
for d in /opt/homebrew/bin /usr/local/bin; do
    if ! command -v iverilog > /dev/null && [ -x "$d/iverilog" ]; then
        PATH="$d:$PATH"
    fi
done
command -v iverilog > /dev/null && command -v vvp > /dev/null || {
    echo "iverilog/vvp not found. On a Mac: brew install icarus-verilog"
    echo "(This script is for running locally; in the lab use makeme/runme or dxtest.)"
    exit 1
}

if [ $# -gt 0 ]; then
    tests=("$@")
    summary=0
else
    tests=("$TEST_VERILOG"/test_pea*/design_*/test_bench_*)
    summary=1
fi

fail=0
for t in "${tests[@]}"; do
    t="$(cd "$t" && pwd)"
    rel="${t#$TEST_VERILOG/}"
    tb="$(sed -n 's/^dlvtestbench="\(.*\)"/\1/p' "$t/dlvconfig")"
    bindir="$(sed -n 's/^dlvbindir="\(.*\)"/\1/p' "$t/dlvconfig")"   # ../../../../../bin/verilog/<isa>/design_N
    srcdir="$ROOT/src/verilog/${bindir#*bin/verilog/}"

    w="$(mktemp -d)"
    cp "$t/commands.txt" "$t/$tb.v" "$w/"
    sed 's|#include ".*assembler_pea.h"|#include "'"$ROOT"'/src/assembler/assembler_pea.h"|' \
        "$t/assembler_driver.c" > "$w/assembler_driver.c"

    (
        cd "$w" &&
        gcc -w -o asm.exe assembler_driver.c "$ROOT/src/assembler/assembler_pea.c" &&
        ./asm.exe commands.txt assembler_output.txt > /dev/null &&
        iverilog -g2012 -o sim -s "$tb" "$tb.v" "$srcdir"/*.v &&
        vvp -n sim > transcript.txt
    ) 2> "$w/err.txt"

    if [ ! -f "$w/out.txt" ]; then
        echo "ERROR  $rel"; sed 's/^/       /' "$w/err.txt"; fail=1
    elif diff -q "$w/out.txt" "$t/correct-output.txt" > /dev/null; then
        echo "PASS   $rel"
    else
        echo "FAIL   $rel  ($(diff "$w/out.txt" "$t/correct-output.txt" | grep -c '^<') wrong output lines)"; fail=1
    fi

    for f in bench.txt cycles.txt; do
        if [ -f "$w/$f" ]; then
            cp "$w/$f" "$t/$f"
            # single runs: show the full report; full runs: the summary table covers it
            [ $summary -eq 0 ] && { sed 's/^/       /' "$w/$f"; echo; }
        fi
    done
    rm -rf "$w"
done

if [ $summary -eq 1 ]; then
    echo
    python3 "$HERE/summarize_benchmarks.py"
fi
exit $fail
