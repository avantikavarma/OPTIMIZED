stepsize 100
ana CLK D Q Q_bar

h Vdd
l Gnd
l CLK D
s

# Rising edge captures D=0.
h CLK
s
assert Q 0
assert Q_bar 1

# D changes while CLK is high. Q holds.
h D
s
assert Q 0
assert Q_bar 1

# Falling edge. Q still holds.
l CLK
s
assert Q 0
assert Q_bar 1

# Rising edge captures D=1.
h CLK
s
assert Q 1
assert Q_bar 0

# D changes while CLK is high. Q holds.
l D
s
assert Q 1
assert Q_bar 0

# Falling edge. Q still holds.
l CLK
s
assert Q 1
assert Q_bar 0

# Rising edge captures D=0 again.
h CLK
s
assert Q 0
assert Q_bar 1
