# Master test script for 116 final project, Fall 2026
#
# Version 1.2
#
# An *original* copy of this file will be used for your checkoff!
# This testbench is for testing the top-level (top.mag) final project chip.
#
# 2026/12/03        Written (DL)
# 2026/12/05        Fix zer0 assert values (DC)
# 2026/12/05 16:55  Update 0d numbers to binary (DC)
#--- Some setup commands
h Vdd
l GND
#--- Your setup commands to set stepsize and analyzer
@ mysetup.cmd
#--- Clear out pipeline with zeros and clear stored values
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     1
#--- START TESTING --------------------------#
assert      acc     00000000
assert      max     00000000
assert      zer0    1
#--- Test "clear" input. 2 cycles from in > zero
#--- Set input to 3 for one cycle, then clear
setvector   ina     00000011
setvector   clr     0
@ 1clk.cmd
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
assert      acc     00000011
assert      max     00000011
@ 1clk.cmd
assert      acc     00000000
assert      max     00000000
#--- Clear out pipeline with zeros and clear stored values
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
#--- Test "zero" output. 2 cycles from in > zero
#--- Set seqeunce of input values, check "zero" output based on sequence
setvector   ina     00000000
@ 1clk.cmd
setvector   ina     00000000
@ 1clk.cmd
assert      zer0    1
setvector   ina     00001111
@ 1clk.cmd
assert      zer0    1
setvector   ina     11110000
@ 1clk.cmd
assert      zer0    0
setvector   ina     11110000
@ 1clk.cmd
assert      zer0    0
setvector   ina     00000000
@ 1clk.cmd
assert      zer0    0
setvector   ina     00000001
@ 1clk.cmd
assert      zer0    1
setvector   ina     10000000
@ 1clk.cmd
assert      zer0    0
@ 1clk.cmd
assert      zer0    0
#--- Clear out pipeline with zeros and clear stored values
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
#--- Test "max" output. 2 cycles from in > zero
#--- Send a sequence of values, rolling assert maximum value to be output of "max"
# Sequence: 10 20 30 40
setvector   ina     00001010
@ 1clk.cmd
assert      max     00000000
setvector   ina     00010100
@ 1clk.cmd
assert      max     00001010
setvector   ina     00011110
@ 1clk.cmd
assert      max     00010100
setvector   ina     00101000
@ 1clk.cmd
assert      max     00011110
@ 1clk.cmd
assert      max     00101000
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 45 35 25 15
setvector   ina     00101101
@ 1clk.cmd
assert      max     00000000
setvector   ina     00100011
@ 1clk.cmd
assert      max     00101101
setvector   ina     00011001
@ 1clk.cmd
assert      max     00101101
setvector   ina     00001111
@ 1clk.cmd
assert      max     00101101
@ 1clk.cmd
assert      max     00101101
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 10 10 10
setvector   ina     00001010
@ 1clk.cmd
assert      max     00000000
setvector   ina     00001010
@ 1clk.cmd
assert      max     00001010
setvector   ina     00001010
@ 1clk.cmd
assert      max     00001010
@ 1clk.cmd
assert      max     00001010
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 0 255
setvector   ina     00000000
@ 1clk.cmd
assert      max     00000000
setvector   ina     11111111
@ 1clk.cmd
assert      max     00000000
@ 1clk.cmd
assert      max     11111111
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 255 0
setvector   ina     11111111
@ 1clk.cmd
assert      max     00000000
setvector   ina     00000000
@ 1clk.cmd
assert      max     11111111
@ 1clk.cmd
assert      max     11111111
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 127 128
setvector   ina     01111111
@ 1clk.cmd
assert      max     00000000
setvector   ina     10000000
@ 1clk.cmd
assert      max     01111111
@ 1clk.cmd
assert      max     10000000
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 255 254
setvector   ina     11111111
@ 1clk.cmd
assert      max     00000000
setvector   ina     11111110
@ 1clk.cmd
assert      max     11111111
@ 1clk.cmd
assert      max     11111111
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 50 200
setvector   ina     00110010
@ 1clk.cmd
assert      max     00000000
setvector   ina     11001000
@ 1clk.cmd
assert      max     00110010
@ 1clk.cmd
assert      max     11001000
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Large sequence
# Sequence: 197 65 3 172 234 29 152 252 133 85
setvector   ina     11000101
@ 1clk.cmd
assert      max     00000000
setvector   ina     01000001
@ 1clk.cmd
assert      max     11000101
setvector   ina     00000011
@ 1clk.cmd
assert      max     11000101
setvector   ina     10101100
@ 1clk.cmd
assert      max     11000101
setvector   ina     11101010
@ 1clk.cmd
assert      max     11000101
setvector   ina     00011101
@ 1clk.cmd
assert      max     11101010
setvector   ina     10011000
@ 1clk.cmd
assert      max     11101010
setvector   ina     11111100
@ 1clk.cmd
assert      max     11101010
setvector   ina     10000101
@ 1clk.cmd
assert      max     11111100
setvector   ina     01010101
@ 1clk.cmd
assert      max     11111100
@ 1clk.cmd
assert      max     11111100
#--- Clear out pipeline with zeros and clear stored values
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
#--- Test "acc" output. 2 cycles from in > zero
#--- Send a sequence of values, rolling assert output to be sum sequence
# Sequence: 10 20 30 40
setvector   ina     00001010
@ 1clk.cmd
assert      acc     00000000
setvector   ina     00010100
@ 1clk.cmd
assert      acc     00001010
setvector   ina     00011110
@ 1clk.cmd
assert      acc     00011110
setvector   ina     00101000
@ 1clk.cmd
assert      acc     00111100
@ 1clk.cmd
assert      acc     01100100
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 5 4 3 2 1
setvector   ina     00000101
@ 1clk.cmd
assert      acc     00000000
setvector   ina     00000100
@ 1clk.cmd
assert      acc     00000101
setvector   ina     00000011
@ 1clk.cmd
assert      acc     00001001
setvector   ina     00000010
@ 1clk.cmd
assert      acc     00001100
setvector   ina     00000001
@ 1clk.cmd
assert      acc     00001110
@ 1clk.cmd
assert      acc     00001111
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 50 50 50 50 55
setvector   ina     00110010
@ 1clk.cmd
assert      acc     00000000
setvector   ina     00110010
@ 1clk.cmd
assert      acc     00110010
setvector   ina     00110010
@ 1clk.cmd
assert      acc     01100100
setvector   ina     00110010
@ 1clk.cmd
assert      acc     10010110
setvector   ina     00110111
@ 1clk.cmd
assert      acc     11001000
@ 1clk.cmd
assert      acc     11111111
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 255 0 0
setvector   ina     11111111
@ 1clk.cmd
assert      acc     00000000
setvector   ina     00000000
@ 1clk.cmd
assert      acc     11111111
setvector   ina     00000000
@ 1clk.cmd
assert      acc     11111111
@ 1clk.cmd
assert      acc     11111111
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 0 0 254
setvector   ina     00000000
@ 1clk.cmd
assert      acc     00000000
setvector   ina     00000000
@ 1clk.cmd
assert      acc     00000000
setvector   ina     11111110
@ 1clk.cmd
assert      acc     00000000
@ 1clk.cmd
assert      acc     11111110
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
# Sequence: 13 10 65 1 0 39 17 27 74 9
setvector   ina     00001101
@ 1clk.cmd
assert      acc     00000000
setvector   ina     00001010
@ 1clk.cmd
assert      acc     00001101
setvector   ina     01000001
@ 1clk.cmd
assert      acc     00010111
setvector   ina     00000001
@ 1clk.cmd
assert      acc     01011000
setvector   ina     00000000
@ 1clk.cmd
assert      acc     01011001
setvector   ina     00100111
@ 1clk.cmd
assert      acc     01011001
setvector   ina     00010001
@ 1clk.cmd
assert      acc     10000000
setvector   ina     00011011
@ 1clk.cmd
assert      acc     10010001
setvector   ina     01001010
@ 1clk.cmd
assert      acc     10101100
setvector   ina     00001001
@ 1clk.cmd
assert      acc     11110110
@ 1clk.cmd
assert      acc     11111111
#--- Clear out pipeline with zeros and clear stored values
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
#--- Critical Path exercising for max clock frequency tests. Output overflows.
setvector ina 11111111
@ 1clk.cmd
setvector ina 00000001
@ 1clk.cmd
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
setvector ina 00000001
@ 1clk.cmd
setvector ina 11111111
@ 1clk.cmd
setvector ina 11111111
@ 1clk.cmd
setvector ina 00000001
@ 1clk.cmd
#--- Clear out pipeline with zeros and clear stored values
setvector   ina     00000000
setvector   clr     1
@ 1clk.cmd
@ 1clk.cmd
setvector   clr     0
#--- From a prior version, not sure if it still works
# 'printp' lists all pending events (if any). Calling this after every 'c'
# command is a handy way to see where the slow paths are in your circuit.
printp
# 'path [node]' shows the most recent transitions of the critical path of
# the specified node. Call this command on the slow paths to see where the
# slowest transitions are.
#
path max7
path acc7
path zero
