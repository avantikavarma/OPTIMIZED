"""Generate dff_tiny: a 24-transistor positive-edge static D flip-flop with
shared diffusion, as a Magic Tcl script.

Topology (same function as sff_compact, without the unused Q_bar inverter):
  CLK -> I1 -> CB -> I2 -> C
  master: clocked inverter D -> X   (on while CLK = 0: p gate C, n gate CB)
          I4 X -> M
          clocked inverter M -> X   (on while CLK = 1: p gate CB, n gate C)
  slave:  clocked inverter M -> Y   (on while CLK = 1)
          I7 Y -> Q
          clocked inverter Q -> Y   (on while CLK = 0)

Layout: one n strip (y 30..35, W 5) and one p strip (y 70..76, W 6).
Clock gates have split poly; p halves reach m2 tracks above the p strip,
n halves reach m2 tracks below the n strip.  Full gates get poly contacts
on four m1 tracks in the middle; outputs join p and n through m2 straps.
Rails: Gnd m1 y 0..8, Vdd m1 y 98..106 (same as sff_compact).

usage: python gen_dff.py dff_tiny > dff_tiny.tcl
"""
import sys

CELL = sys.argv[1] if len(sys.argv) > 1 else "dff_tiny"

# (kind, ...):  c = diffusion contact (net, width), g = gate (pnet, nnet),
# x = extra space, b = diffusion break
E = [
    ("c", "M", 5), ("g", "X", "X"), ("c", "S", 4), ("g", "CLK", "CLK"), ("x", 5), ("c", "CB", 5),
    ("b",),
    ("c", "C", 5), ("g", "CB", "CB"), ("c", "S", 4),
    ("g", "D", "D"), ("g", "C", "CB"), ("c", "X", 5), ("g", "CB", "C"), ("g", "M", "M"),
    ("c", "S", 4),
    ("g", "M", "M"), ("g", "CB", "C"), ("c", "Y", 5), ("g", "C", "CB"), ("g", "Q", "Q"),
    ("c", "S", 4), ("g", "Y", "Y"), ("c", "Q", 5), ("g", "Y", "Y"), ("c", "S", 4),
]

ND = (30, 35)        # n diffusion y
PD = (70, 76)        # p diffusion y
GATE_Y = (27, 79)    # full gate poly
N_TOP, P_BOT = 38, 67
MID = {"X": 38, "M": 46, "Q": 54, "CLK": 54, "CB": 62, "D": 54, "Y": 62}   # pad bottom y
BOT = {"CB": 12, "C": 21}   # n clock gates: pm12c bottom y
TOP = {"C": 80, "CB": 89}   # p clock gates: pm12c bottom y
PINS = {"D", "CLK"}
MARGIN = 2

out = []


def rect(layer, x1, y1, x2, y2):
    out.append("box %d %d %d %d" % (x1, y1, x2, y2))
    out.append("paint %s" % layer)


# ---- x placement
x = MARGIN
prev = None
items = []          # (kind, x, ...)
segs = []
seg_start = x
for e in E:
    k = e[0]
    if k == "x":
        x += e[1]
        continue
    if k == "b":
        segs.append((seg_start, x))
        x += 4
        seg_start = x
        prev = None
        continue
    if prev is not None:
        x += 4 if (prev == "g" and k == "g") else 1
    if k == "c":
        items.append(("c", x, e[1], e[2]))
        x += e[2]
    else:
        items.append(("g", x, e[1], e[2]))
        x += 2
    prev = k
segs.append((seg_start, x))
W = x + MARGIN

# ---- wells and rails
rect("pwell", -4, -6, W + 4, 52)
rect("nwell", -4, 52, W + 4, 112)
for a, b in segs:
    rect("ndiffusion", a, ND[0], b, ND[1])
    rect("pdiffusion", a, PD[0], b, PD[1])
rect("metal1", 0, 0, W, 8)
rect("metal1", 0, 98, W, 106)

mid_x = {}      # net -> list of (x1, x2) pads on its middle track
top_x = {}      # net -> list of x centres on its top m2 track
bot_x = {}
strap_x = {}
pin_at = {}

for i, it in enumerate(items):
    if it[0] == "g":
        _, gx, pn, nn = it
        left_g = i > 0 and items[i - 1][0] == "g"
        sh = 1 if left_g else -2     # pad x0 = gx + sh - 1 ... width 5
        if pn == nn:
            rect("poly", gx, GATE_Y[0], gx + 2, GATE_Y[1])
            yb = MID[pn]
            if pn in PINS:
                o = 0
                rect("pm12contact", gx + o - 1, yb, gx + o + 4, yb + 5)
                mid_x.setdefault(pn, []).append((gx + o - 1, gx + o + 4))
                pin_at[pn] = gx + o + 1
            else:
                rect("polycontact", gx - 1, yb, gx + 3, yb + 4)
                mid_x.setdefault(pn, []).append((gx - 1, gx + 3))
        else:
            yb = BOT[nn]
            rect("poly", gx, yb, gx + 2, N_TOP)
            rect("pm12contact", gx + sh - 1, yb, gx + sh + 4, yb + 5)
            bot_x.setdefault(nn, []).append(gx + sh)
            yt = TOP[pn]
            rect("poly", gx, P_BOT, gx + 2, yt + 5)
            rect("pm12contact", gx + sh - 1, yt, gx + sh + 4, yt + 5)
            top_x.setdefault(pn, []).append(gx + sh)
    else:
        _, cx, net, w = it
        if net == "S":
            rect("ndcontact", cx, ND[0] + 1, cx + 4, ND[1])
            rect("pdcontact", cx, PD[0] + 2, cx + 4, PD[1])
            rect("metal1", cx, 0, cx + 4, ND[1])
            rect("metal1", cx, PD[0] + 2, cx + 4, 106)
            rect("psubstratepcontact", cx, 2, cx + 4, 6)
            rect("nsubstratencontact", cx, 100, cx + 4, 104)
        else:
            rect("ndm12contact", cx, ND[0], cx + 5, ND[1])
            rect("pdm12contact", cx, PD[0] + 1, cx + 5, PD[1])
            lo, hi = ND[0], PD[1]
            if net == "CB":
                lo, hi = BOT["CB"] + 1, TOP["CB"] + 4
            elif net == "C":
                lo, hi = BOT["C"] + 1, TOP["C"] + 4
            rect("metal2", cx, lo, cx + 5, hi)
            strap_x[net] = cx
            if net in MID:
                yb = MID[net]
                rect("m2contact", cx, yb, cx + 5, yb + 5)
                mid_x.setdefault(net, []).append((cx, cx + 5))

# ---- middle m1 tracks
for net, pads in mid_x.items():
    if len(pads) < 2:
        continue
    yb = MID[net]
    a = min(p[0] for p in pads)
    b = max(p[1] for p in pads)
    rect("metal1", a, yb + 1, b, yb + 4)

# ---- clock m2 tracks (from the generator strap to the last gate)
for tracks, ys in ((top_x, TOP), (bot_x, BOT)):
    for net, xs in tracks.items():
        sx = strap_x[net]
        yb = ys[net]
        a = min([sx] + [g - 1 for g in xs])
        b = max([sx + 5] + [g + 4 for g in xs])
        rect("metal2", a, yb + 1, b, yb + 4)

# ---- labels
def label(name, layer, x0, y0):
    out.append("box %d %d %d %d" % (x0, y0, x0, y0))
    out.append("label %s c %s" % (name, layer))

for pn, px in pin_at.items():
    label(pn, "metal2", px, MID[pn] + 2)
label("Q", "metal2", strap_x["Q"] + 2, 50)
label("Gnd", "metal1", 2, 4)
label("Vdd", "metal1", 2, 102)

print("load %s" % CELL)
print("select top cell\nerase *")
print("snap internal")
print("tech unlock *")
print("\n".join(out))
print("save %s" % CELL)
print("select top cell")
print('puts "CELL %s width %d bbox [box values]"' % (CELL, W))
print("drc check\ndrc catchup")
print('set n 0\nforeach {msg boxes} [drc listall why] { puts "  [llength $boxes] x $msg"; foreach b $boxes { puts "     at $b" }; incr n [llength $boxes] }')
print('puts "DRC_TOTAL %s $n"' % CELL)
print("extract all\nquit -noprompt")
