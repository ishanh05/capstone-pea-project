## Timing constraints for the PEA+ (design_2).
## 10 ns = 100 MHz target. Tighten or relax this to probe the max clock speed;
## check WNS in reports/pea_timing_synth.rpt and
## reports/pea_timing_summary_routed.rpt.
create_clock -name clk -period 10.000 [get_ports clk]

## No PACKAGE_PIN assignments: the PEA's ports are not tied to board
## switches/LEDs, so Vivado is left to place the I/O itself. That is fine for
## synthesis, place and route, and the utilization/timing/power reports.
## (Generating a bitstream would require pin assignments.)
