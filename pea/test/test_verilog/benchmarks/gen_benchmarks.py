#!/usr/bin/env python3
"""Generate the PEA / PEA+ benchmark workload tests.

Creates one test directory per (design, workload):

    test_pea/design_{1,2}/test_bench_{stream,scalar}
    test_pea_plus/design_{1,2}/test_bench_{stream,scalar,mixed}

Each directory gets the workload program (commands.txt), its golden output
(correct-output.txt, from the exact-integer model below), the benchmark
testbench for that design (from tb/), and the usual dlv test scripts, copied
from an existing test of the same design. Running a test writes bench.txt
with the cycle counts; summarize_benchmarks.py collects them into a table.

The workloads are generated from a fixed seed, so rerunning this script
reproduces them exactly. Constraints that hold for both designs: A in 0..7,
N <= 10, b in 1..31, CCV index i <= N of that CV. Coefficients and x values
are kept small enough that no result can overflow 32 bits, so every
expected status is 0.
"""

import os
import random
import shutil
import stat

HERE = os.path.dirname(os.path.abspath(__file__))
TEST_VERILOG = os.path.dirname(HERE)

# (isa, design) -> (existing test to copy scripts from, tb template, PEA+?)
DESIGNS = {
    ("pea", 1):      ("test_pea/design_1/test_cycles",      "tb_bench_d1.v", False),
    ("pea", 2):      ("test_pea/design_2/test_cycles",      "tb_bench_d2.v", False),
    ("pea_plus", 1): ("test_pea_plus/design_1/test_cycles", "tb_bench_d1.v", True),
    ("pea_plus", 2): ("test_pea_plus/design_2/test_basic",  "tb_bench_d2.v", True),
}
COPIED_SCRIPTS = ["README.txt", "assembler_driver.c", "makeme", "runme",
                  "simulate-do", "run.tcl"]

COEF = (-3, 3)   # coefficient range
XVAL = (-4, 4)   # x range: |p(x)| <= 3 * (4^11 - 1) / 3 < 2^22


# ---------------------------------------------------------------------------
# Workloads. Each returns a list of instructions as tuples:
#   ("STP", A, coeffs) ("EVP", A, x) ("EVB", A, xs) ("RST",)
#   ("CCV", A, i, value) ("SMU", A, s, x)
# ---------------------------------------------------------------------------

def coeffs(rng, n):
    return [rng.randint(*COEF) for _ in range(n + 1)]


def xs(rng, b):
    return [rng.randint(*XVAL) for _ in range(b)]


def workload_stream(rng):
    """Block evaluation: one polynomial for every N from 0 to 10, in order,
    each evaluated on two full blocks (b = 31, the largest allowed). Only 8
    addresses, so two rounds: N = 0..7 at A = 0..7, RST, then N = 8..10 at
    A = 0..2, RST."""
    prog = []
    degrees = list(range(11))
    for rnd in range(2):
        for a, n in enumerate(degrees[8 * rnd: 8 * rnd + 8]):
            prog.append(("STP", a, coeffs(rng, n)))
            for _ in range(2):
                prog.append(("EVB", a, xs(rng, 31)))
        prog.append(("RST",))
    return prog


def workload_scalar(rng):
    """Point queries: many polynomials, a few single-point evaluations each
    (STP- and EVP-heavy). One polynomial for every N from 0 to 10, in order.
    There are only 8 addresses, so this runs as two rounds: N = 0..7 at
    A = 0..7, RST, then N = 8..10 at A = 0..2, RST. Mean N is 5."""
    prog = []
    degrees = list(range(11))
    for rnd in range(2):
        for a, n in enumerate(degrees[8 * rnd: 8 * rnd + 8]):
            prog.append(("STP", a, coeffs(rng, n)))
            for _ in range(3):
                prog.append(("EVP", a, rng.randint(*XVAL)))
        prog.append(("RST",))
    return prog


def workload_mixed(rng):
    """PEA+ only. Adaptive use: load four polynomials, then repeatedly patch
    coefficients in place (CCV), evaluate a block (EVB), and take scaled and
    plain single-point evaluations (SMU, EVP)."""
    prog = []
    degree = {0: 4, 1: 6, 2: 8, 3: 10}
    for a, n in degree.items():
        prog.append(("STP", a, coeffs(rng, n)))
    for it in range(6):
        a = it % 4
        for _ in range(2):
            prog.append(("CCV", a, rng.randint(0, degree[a]), rng.randint(*COEF)))
        prog.append(("EVB", a, xs(rng, 16)))
        prog.append(("SMU", a, rng.choice([s for s in range(-8, 9) if s]),
                     rng.randint(*XVAL)))
        prog.append(("EVP", a, rng.randint(*XVAL)))
    prog.append(("RST",))
    return prog


WORKLOADS = {
    "stream": (workload_stream, False,
               "Benchmark workload 'stream' (block evaluation): one polynomial "
               "for every N from 0 to 10 in order, each followed by two EVB "
               "with b = 31. Runs as N = 0..7 at A = 0..7, RST, then N = 8..10 "
               "at A = 0..2, RST. 682 evaluations."),
    "scalar": (workload_scalar, False,
               "Benchmark workload 'scalar' (point queries): one polynomial "
               "for every N from 0 to 10 in order, each loaded with STP and "
               "queried with 3 EVP. Runs as N = 0..7 at A = 0..7, RST, then "
               "N = 8..10 at A = 0..2, RST. 33 evaluations, STP/EVP heavy."),
    "mixed":  (workload_mixed, True,
               "Benchmark workload 'mixed' (PEA+ only, adaptive use): 4 "
               "polynomials (N = 4, 6, 8, 10), then 6 rounds of 2x CCV, EVB "
               "with b = 16, SMU and EVP, then RST. 108 outputs."),
}


# ---------------------------------------------------------------------------
# Assembly text and golden model
# ---------------------------------------------------------------------------

def to_text(prog):
    lines = []
    for ins in prog:
        op = ins[0]
        if op == "STP":
            _, a, c = ins
            args = [a, len(c) - 1] + c
        elif op == "EVP":
            _, a, x = ins
            args = [a, x]
        elif op == "EVB":
            _, a, x = ins
            args = [a, len(x)] + x
        elif op == "CCV":
            _, a, i, v = ins
            args = [a, i, v]
        elif op == "SMU":
            _, a, s, x = ins
            args = [a, s, x]
        else:
            args = []
        lines.append(op + (" " + ", ".join(str(v) for v in args) if args else ""))
    return "\n".join(lines) + "\n"


def golden(prog):
    cv = {}
    out = []

    def ev(a, x):
        r = sum(c * x ** k for k, c in enumerate(cv[a]))
        assert -2**31 <= r < 2**31
        return r

    for ins in prog:
        op = ins[0]
        if op == "STP":
            cv[ins[1]] = list(ins[2])
        elif op == "EVP":
            out.append(ev(ins[1], ins[2]))
        elif op == "EVB":
            out.extend(ev(ins[1], x) for x in ins[2])
        elif op == "CCV":
            _, a, i, v = ins
            assert a in cv and i < len(cv[a])
            cv[a][i] = v
        elif op == "SMU":
            _, a, s, x = ins
            r = s * ev(a, x)
            assert -2**31 <= r < 2**31
            out.append(r)
        elif op == "RST":
            cv.clear()
    return "".join("result: %d status: 0\n" % r for r in out)


# ---------------------------------------------------------------------------
# Test directories
# ---------------------------------------------------------------------------

DLVCONFIG = """#!/usr/bin/env bash
dlvincludepath="./"
dlvverbose=""
dlvext=".v"
dlvbindir="../../../../../bin/verilog/{isa}/design_{d}"
dlvdest="./xsim.dir/work"

# The right hand side of the following assignment statement needs to
# be filled in with the testbench file name without the filename extension.
dlvtestbench="tb_bench"
"""


def make_cleanme(src_dir):
    text = open(os.path.join(src_dir, "cleanme")).read()
    if "rm -f bench.txt" not in text:
        text = text.rstrip("\n") + "\nrm -f bench.txt\n"
    return text


def make_tb(template, plus, isa):
    text = open(os.path.join(HERE, "tb", template)).read()
    if plus:
        text = text.replace("parameter PLUS              = 0;",
                            "parameter PLUS              = 1;")
        if template == "tb_bench_d2.v":
            text = text.replace("    pea_enable #(", "    pea_plus_enable #(")
            text = text.replace("    pea_invoke_top_module_1 #(",
                                "    pea_plus_invoke_top_module_1 #(")
    return text


def write(path, text, executable=False):
    with open(path, "w") as f:
        f.write(text)
    if executable:
        os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def main():
    progs = {}
    for name, (fn, _, _) in WORKLOADS.items():
        # one seed per workload, so every design runs the identical program
        progs[name] = fn(random.Random("enee408c-bench-" + name))

    for (isa, d), (src_rel, template, plus) in DESIGNS.items():
        src_dir = os.path.join(TEST_VERILOG, src_rel)
        for name, (_, plus_only, desc) in WORKLOADS.items():
            if plus_only and not plus:
                continue
            dst = os.path.join(TEST_VERILOG, "test_" + isa, "design_%d" % d,
                               "test_bench_" + name)
            os.makedirs(dst, exist_ok=True)
            for f in COPIED_SCRIPTS:
                shutil.copy2(os.path.join(src_dir, f), os.path.join(dst, f))
            write(os.path.join(dst, "cleanme"), make_cleanme(src_dir), True)
            write(os.path.join(dst, "dlvconfig"), DLVCONFIG.format(isa=isa, d=d))
            write(os.path.join(dst, "tb_bench.v"), make_tb(template, plus, isa))
            write(os.path.join(dst, "commands.txt"), to_text(progs[name]))
            write(os.path.join(dst, "correct-output.txt"), golden(progs[name]))
            write(os.path.join(dst, "expected-errors.txt"), "")
            write(os.path.join(dst, "test-desc.txt"),
                  desc + " Cycle counts are written to bench.txt; results go "
                  "to out.txt as usual.\n")
            print("wrote", os.path.relpath(dst, TEST_VERILOG))


if __name__ == "__main__":
    main()
