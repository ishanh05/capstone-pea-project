Benchmark workloads for the PEA / PEA+ Pareto analysis
=====================================================

These measure the performance axis: how many clock cycles each design takes
to run a whole workload program. Execution time = end-to-end cycles / Fmax.

Workloads (identical program on every design; PEA+ also runs "mixed"):
  stream  one polynomial per N = 0..10 in order, two EVB b=31 each. Block evaluation.
  scalar  one polynomial per N = 0..10 in order, 3 EVP each. Point queries.
  mixed   PEA+ only. 4 polynomials, then rounds of CCV, EVB b=16, SMU, EVP.

Files
  gen_benchmarks.py        writes the test_bench_* directories under
                           test_pea{,_plus}/design_{1,2}/ (program, golden
                           output, testbench, dlv scripts). Rerun it after
                           editing a workload or a testbench template.
  tb/tb_bench_d1.v         benchmark testbench, design_1 (PEA and PEA+)
  tb/tb_bench_d2.v         benchmark testbench, design_2 (PEA and PEA+)
  summarize_benchmarks.py  collects every bench.txt into one table; give it
                           each design's Fmax to get execution time.
  run_local.sh             runs tests on your own machine with iverilog (no
                           dlv/Vivado needed) and prints the cycle counts.

Running locally (iverilog)
  test/test_verilog/benchmarks/run_local.sh            all benchmarks + table
  test/test_verilog/benchmarks/run_local.sh <dir>...   chosen tests, full report
  Works for test_cycles directories too.

Running in the lab (dlv)
  In each test_bench_* directory: ./makeme, ./runme as for any other test.
  out.txt is checked against correct-output.txt, and bench.txt holds the
  cycle counts. Then:
      python3 summarize_benchmarks.py --fmax pea_d1=<MHz> pea_d2=<MHz> ...

What is measured
  Both testbenches use the same scheduler (preload all FIFOs, then
  enable -> invoke -> firing complete -> next mode, no extra waits) so the
  numbers compare across designs.
  bench.txt    start time, end time and testbench clock; cycles =
               (end - start) / clock. Full report is in the transcript.
  busy cycles  sum of invoke -> firing complete over all firings
  e2e cycles   first invoke -> last firing complete; adds the scheduler gap
               between firings, so a design that needs more firings for the
               same work (design_1 fires once per EVB x value) pays for it.
  Use e2e cycles for the Pareto plot.
