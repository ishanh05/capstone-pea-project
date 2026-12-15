#!/usr/bin/env python3
"""Collect the bench.txt results of every benchmark test into one table.

Run the test_bench_* tests first (their runme writes bench.txt), then:

    python3 summarize_benchmarks.py
    python3 summarize_benchmarks.py --fmax pea_d1=120 pea_d2=135 \\
                                    pea_plus_d1=110 pea_plus_d2=128

bench.txt holds the simulated start time (first invoke), end time (last
firing complete) and testbench clock period. From them:
    cycles = (end - start) / clock
--fmax takes each design's Fmax in MHz (from the post-implementation timing
report: Fmax = 1000 / (clock period in ns - WNS)) and adds execution time,
cycles / Fmax, which is the performance number for the Pareto plot.
--csv writes the table as CSV instead.
"""

import argparse
import glob
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
TEST_VERILOG = os.path.dirname(HERE)
FIELD = {
    "start": re.compile(r"^start time\s+([\d.]+) ns", re.M),
    "end":   re.compile(r"^end time\s+([\d.]+) ns", re.M),
    "clock": re.compile(r"^testbench clock\s+([\d.]+) ns", re.M),
}


def read_bench(path):
    if not os.path.exists(path):
        return None
    text = open(path).read()
    vals = {}
    for k, rx in FIELD.items():
        m = rx.search(text)
        if not m:
            return None
        vals[k] = float(m.group(1))
    return vals


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--fmax", nargs="*", default=[], metavar="DESIGN=MHZ")
    ap.add_argument("--csv", action="store_true")
    args = ap.parse_args()
    fmax = {k: float(v) for k, v in (a.split("=", 1) for a in args.fmax)}

    rows, missing = [], []
    for d in sorted(glob.glob(os.path.join(TEST_VERILOG, "test_pea*", "design_*",
                                           "test_bench_*"))):
        rel = os.path.relpath(d, TEST_VERILOG)
        isa, design, test = rel.split(os.sep)                 # test_pea, design_1, test_bench_x
        name = isa[len("test_"):] + "_d" + design[len("design_"):]
        workload = test[len("test_bench_"):]
        b = read_bench(os.path.join(d, "bench.txt"))
        if b is None:
            missing.append(rel)
            continue
        cycles = int(round((b["end"] - b["start"]) / b["clock"]))
        outputs = sum(1 for _ in open(os.path.join(d, "correct-output.txt")))
        t_us = cycles / fmax[name] if name in fmax else None
        rows.append((workload, name, b["start"], b["end"], b["clock"], cycles,
                     cycles / outputs if outputs else 0.0, fmax.get(name), t_us))

    rows.sort(key=lambda r: (r[0], r[1]))
    head = ["workload", "design", "start_ns", "end_ns", "clock_ns", "cycles",
            "cycles_per_output", "fmax_mhz", "time_us"]
    if args.csv:
        print(",".join(head))
        for r in rows:
            print(",".join("" if v is None else
                           ("%g" % v if isinstance(v, float) else str(v)) for v in r))
    else:
        fmt = "%-8s %-12s %9s %9s %9s %8s %8s %9s %9s"
        print(fmt % ("workload", "design", "start ns", "end ns", "clock ns",
                     "cycles", "cyc/out", "Fmax MHz", "time us"))
        for r in rows:
            print(fmt % (r[0], r[1], "%g" % r[2], "%g" % r[3], "%g" % r[4], r[5],
                         "%.2f" % r[6],
                         "-" if r[7] is None else "%.1f" % r[7],
                         "-" if r[8] is None else "%.3f" % r[8]))
    for m in missing:
        print("no bench.txt (or old format) yet:", m)


if __name__ == "__main__":
    main()
