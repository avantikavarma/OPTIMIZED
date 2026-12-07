stepsize 100

vector A A7 A6 A5 A4 A3 A2 A1 A0
vector B B7 B6 B5 B4 B3 B2 B1 B0
vector SUM S8 S7 S6 S5 S4 S3 S2 S1 S0

ana A B SUM S8

h Vdd
l Gnd

# 0 + 0 = 0
setvector A 00000000
setvector B 00000000
s
assert SUM 000000000

# 1 + 0 = 1
setvector A 00000001
s
assert SUM 000000001

# 0 + 1 = 1
setvector A 00000000
setvector B 00000001
s
assert SUM 000000001

# 1 + 1 = 2
setvector A 00000001
s
assert SUM 000000010

# 127 + 1 = 128
setvector A 01111111
s
assert SUM 010000000

# 255 + 1 = 256
setvector A 11111111
s
assert SUM 100000000

# 85 + 170 = 255
setvector A 01010101
setvector B 10101010
s
assert SUM 011111111

# 255 + 255 = 510
setvector A 11111111
setvector B 11111111
s
assert SUM 111111110
