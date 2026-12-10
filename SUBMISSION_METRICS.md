# EEC 116 final project: submission v3 (smallest core)

Process SCMOS_DEEP, lambda = 0.09 um. Files to upload are in `submission/`
(also holds the original course tbtest.cmd v1.2 and 1clk.cmd used for the checks):
the 14 .mag files listed below plus `mysetup.cmd` (stepsize 3.94).

| Metric | Value |
|---|---|
| core.mag box | 1655 x 559 lambda = 925,145 lambda^2 = 148.95 x 50.31 um = **7,494 um^2** |
| top.mag minimum stepsize (no pending events) | **3.94 ns** with the magic116 (Magic 7.5) lab extraction; 3.93 ns: 7 failed asserts, pending events. (Magic 8.3 extraction on snake: 3.04 ns.) |
| Max clock frequency | 1 / 3.94 ns = **254 MHz** |
| core area x delay | 7,494 um^2 x 3.94 ns = **29,526 um^2*ns** |
| chip.mag box | 35,304 x 17,602 lambda = 621,421,008 lambda^2 = 3177.36 x 1584.18 um = 5,033,510 um^2 |
| Transistors | core 686 n + 686 p; top 5109 n + 5109 p |
| Clock load C_L | 142.7 fF (26 FF CLK gates 111.2 + wire 31.5); driver stages 1, 3, 9, 27 x P12/N6 |

Earlier versions: v1 (`final-submission` branch) 24,136 um^2 / 3.40 ns / 82,062;
v2 15,718 um^2 / 2.70 ns / 42,439.

## Checks run (on snake, Magic 8.3 + course ext2sim/irsim)
- Every new cell: Magic DRC 0, unit test against a Python model (adder 66, subtractor 71,
  max select 48, acc clear 40, zero 31 vectors; clock driver polarity): 0 failed.
- core.mag: DRC 0, tbtest.cmd 0 failed asserts.
- chip.mag and top.mag build: DRC 0 each.
- TA flow from a fresh unzip of the 14 .mag + mysetup.cmd, with the original course tbtest.cmd (v1.2, 91 asserts): extract top, ext2sim, tbtest at 3.04 ns: 0 failed asserts, no pending events. At 3.03 ns: 9 failed asserts.
- magic116 (Magic 7.5) lab extraction of top.mag: same 5109 n + 5109 p transistors, about 2x the extracted wire/pad capacitance. Original tbtest.cmd on that netlist: 0 failed asserts and no pending events at 3.94, 4.0, 4.3, 4.6, 5 and 10 ns; failures at 3.93 ns and below. 3.94 ns is the reported minimum.

## Cells
| Cell | Size (lambda) | Role |
|---|---|---|
| dff_tiny | 123 pitch x 106 | 24T static positive-edge DFF (26 instances) |
| sub9_tiny | 1468 x 106 | 9-bit in - max, D0..D8 (D8 = sign) |
| add8_tiny | 1289 x 106 | 8-bit in + acc, S0..S8 (mirror adders) |
| max_next_tiny | 747 x 106 | next = clear ? 0 : (D8 ? max : in) |
| acc_clear_tiny | 425 x 106 | next = clear ? 0 : S |
| zero_tiny | 262 x 106 | zero = (in == 0) |
| clkdrv_tiny | 383 x 106 | 4-stage clock driver 1/3/9/27 units |
| input_pad_buffered_v2, output_pad_buffered_v3, chip_power_pad, ninepF | unchanged | pads and 9 pF load |

Generators: `fullchipoptimized/gen_strip.py` (logic cells), `gen_dff.py` (DFF), `core_build3.py` (core place and route).
