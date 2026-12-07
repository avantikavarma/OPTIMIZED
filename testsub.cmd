stepsize 100

vector A A7 A6 A5 A4 A3 A2 A1 A0
vector B B7 B6 B5 B4 B3 B2 B1 B0
vector DIFF D8 D7 D6 D5 D4 D3 D2 D1 D0

ana A B DIFF D8

h Vdd
l Gnd

# 0 - 0 = 0
setvector A 00000000
setvector B 00000000
s
assert DIFF 000000000

# 1 - 0 = 1
setvector A 00000001
setvector B 00000000
s
assert DIFF 000000001

# 1 - 1 = 0
setvector A 00000001
setvector B 00000001
s
assert DIFF 000000000

# 0 - 1 = -1
setvector A 00000000
setvector B 00000001
s
assert DIFF 111111111

# 128 - 1 = 127
setvector A 10000000
setvector B 00000001
s
assert DIFF 001111111

# 255 - 0 = 255
setvector A 11111111
setvector B 00000000
s
assert DIFF 011111111

# 0 - 255 = -255
setvector A 00000000
setvector B 11111111
s
assert DIFF 100000001

# 255 - 255 = 0
setvector A 11111111
setvector B 11111111
s
assert DIFF 000000000
