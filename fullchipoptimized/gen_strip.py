"""Dense single-strip CMOS cell generator (Magic Tcl), for EEC 116 core blocks.

A cell is one n diffusion row and one p diffusion row sharing vertical poly
gates.  Between gates, each row has a contact (net / supply S) or nothing
(series node).  Non-supply nets are joined on horizontal metal1 tracks in the
middle; diffusion contacts reach their track through a metal2 stub (stacked
diffusion-m1-m2 contact + m2c junction).  Input pins get an m2c pad inside a
widened diffusion break.

usage: python gen_strip.py <cell> > cell.tcl
"""
import sys
from collections import defaultdict

S = "S"


# ------------------------------------------------------------ primitives
# item: ("c", pnet, nnet)  or ("g", net)
_SAME = object()


def C(p, n=_SAME):
    return ("c", p, p if n is _SAME else n)


def INV(a, o):
    return [C(S), ("g", a), C(o)]


def INVN(a, o, k):
    """k parallel fingers."""
    seq = [C(S)]
    for i in range(k):
        seq += [("g", a), C(o if i % 2 == 0 else S)]
    return seq


def NAND2(a, b, o):
    return [C(S), ("g", a), C(o, None), ("g", b), C(S, o)]


def NOR2(a, b, o):
    return [C(S), ("g", a), C(None, o), ("g", b), C(o, S)]


def NOR4(a, b, c, d, o):
    return [C(S), ("g", a), C(None, o), ("g", b), C(None, S), ("g", c),
            C(None, o), ("g", d), C(o, S)]


def AOI21S(a, b, cob, sb, u):
    """sb = ~((a + b) . cob)"""
    zn = "zn_" + u
    return [C(sb, zn), ("g", b), C(None, S), ("g", a), C(S, zn), ("g", cob), C(sb)]


def MCARRY(a, b, c, cob, u):
    xp, xn = "xp_" + u, "xn_" + u
    return [C(S), ("g", a), C(None), ("g", b), C(cob), ("g", c), C(xp, xn),
            ("g", a), C(S), ("g", b), C(xp, xn)]


def MSUM(a, b, c, cob, sb, u):
    zp, zn = "zp_" + u, "zn_" + u
    return [C(sb), ("g", cob), C(zp, zn), ("g", a), C(S), ("g", b), C(zp, zn),
            ("g", c), C(S), ("g", a), C(None), ("g", b), C(None), ("g", c), C(sb)]


def AOI22(x1, y1, y2, x2, o, u):
    """o = ~(x1.y1 + x2.y2)"""
    q = "q_" + u
    return [C(q, S), ("g", x1), C(S, None), ("g", y1), C(q, o), ("g", y2),
            C(o, None), ("g", x2), C(q, S)]


def rev(seq):
    return list(reversed(seq))


# ------------------------------------------------------------ cells
# Drop-in replacements for the class blocks; pin names match the old cells.
def cell_add8():
    """S = A + B (8 bit), S8 = carry out.  Ripple mirror adder."""
    p = [NAND2("A0", "B0", "cob1"), AOI21S("A0", "B0", "cob1", "sb0", "h0"),
         INV("sb0", "S0"), INV("cob1", "c1")]
    for i in range(1, 8):
        a, b, c, cob = "A%d" % i, "B%d" % i, "c%d" % i, "cob%d" % (i + 1)
        p += [MCARRY(a, b, c, cob, "c%d" % i), MSUM(a, b, c, cob, "sb%d" % i, "s%d" % i),
              INV("sb%d" % i, "S%d" % i), INV(cob, "c%d" % (i + 1) if i < 7 else "S8")]
    return p, ["A%d" % i for i in range(8)] + ["B%d" % i for i in range(8)], \
        ["S%d" % i for i in range(9)], {}


def cell_sub9():
    """D = A - B as 9-bit two's complement (A, B unsigned 8 bit); D8 = sign."""
    p = [INV("B0", "nb0"), NOR2("A0", "nb0", "cob1"), INV("cob1", "c1"),
         NAND2("A0", "B0", "hb0"), AOI21S("A0", "B0", "hb0", "db0", "h0"), INV("db0", "D0")]
    for i in range(1, 8):
        a, nb, c, cob = "A%d" % i, "nb%d" % i, "c%d" % i, "cob%d" % (i + 1)
        p += [INV("B%d" % i, nb), MCARRY(a, nb, c, cob, "c%d" % i),
              MSUM(a, nb, c, cob, "db%d" % i, "s%d" % i), INV("db%d" % i, "D%d" % i)]
        if i < 7:
            p.append(INV(cob, "c%d" % (i + 1)))
    p.append(INV("cob8", "c8"))
    p.append(INV("c8", "D8"))                # D8 = ~c8
    return p, ["A%d" % i for i in range(8)] + ["B%d" % i for i in range(8)], \
        ["D%d" % i for i in range(9)], {}


def cell_acc_clear8():
    """next_i = S_i & ~clear."""
    p = []
    for i in range(8):
        p += [INV("S%d" % i, "sum_bar%d" % i), NOR2("sum_bar%d" % i, "clear", "next%d" % i)]
    return p, ["S%d" % i for i in range(8)] + ["clear"], ["next%d" % i for i in range(8)], {}


def cell_max_next8():
    """next_i = ~clear & (D8 ? max_i : in_i)."""
    p = [INV("D8", "sign_bar")]
    for i in range(8):
        p += [AOI22("max%d" % i, "D8", "sign_bar", "in%d" % i, "sel_bar%d" % i, "m%d" % i),
              NOR2("sel_bar%d" % i, "clear", "next%d" % i)]
    return p, ["in%d" % i for i in range(8)] + ["max%d" % i for i in range(8)] + ["D8", "clear"], \
        ["next%d" % i for i in range(8)], {}


def cell_zero8():
    """zero = (in == 0): NOR2 pairs, NAND2 pairs, NOR2."""
    p = [NOR2("in0", "in1", "z01"), NOR2("in2", "in3", "z23"), NAND2("z01", "z23", "n_lo"),
         NOR2("in4", "in5", "z45"), NOR2("in6", "in7", "z67"), NAND2("z45", "z67", "n_hi"),
         NOR2("n_lo", "n_hi", "zero")]
    return p, ["in%d" % i for i in range(8)], ["zero"], {}


def cell_clkdrv():
    """4-stage clock driver, stage sizes 1, 3, 9, 27 x (P 12 / N 6), L = 2."""
    p = [INVN("clk_in", "clk_stage_1", 1), INVN("clk_stage_1", "clk_stage_2", 3),
         INVN("clk_stage_2", "clk_stage_3", 9), INVN("clk_stage_3", "clk_out", 27)]
    return p, ["clk_in"], ["clk_out"], {"ND_W": 6, "PD_W": 12}


CELLS = {"add8_tiny": cell_add8, "sub9_tiny": cell_sub9, "acc_clear_tiny": cell_acc_clear8,
         "max_next_tiny": cell_max_next8, "zero_tiny": cell_zero8, "clkdrv_tiny": cell_clkdrv}
HFORCE = 106     # every cell is as tall as dff_tiny (rails 0..8 and 98..106)


# ------------------------------------------------------------ layout
def concat(prims, nomerge=()):
    seq = []
    for j, p in enumerate(prims):
        if seq and j in nomerge:
            seq.append(("b",))
            seq += p
            continue
        if seq:
            # orient p to share a supply contact with the previous end
            if p[0] == C(S) and seq[-1] == C(S):
                seq += p[1:]
                continue
            if p[-1] == C(S) and seq[-1] == C(S):
                seq += rev(p)[1:]
                continue
            seq.append(("b",))
        seq += p
    return seq


def place_x(seq, pin_breaks, margin=2):
    x = margin
    out = []
    prev = None
    for k, it in enumerate(seq):
        if it[0] == "b":
            w = 13 if k in pin_breaks else 4
            out.append(("b", x, k))
            x += w
            prev = "b"
            continue
        if it[0] == "g":
            if prev == "g":
                x += 5          # pure series gap
            elif prev == "c":
                x += 1
            out.append(("g", x, it[1]))
            x += 2
            prev = "g"
        else:
            _, pn, nn = it
            w = max(cw(pn), cw(nn))
            if w == 0:
                # series node with no contact: handled as a gate-gate gap
                prev = "g"
                x += 0
                continue
            if prev == "g":
                x += 1
            out.append(("c", x, pn, nn, w))
            x += w
            prev = "c"
            # a following gate adds its own 1
    return out, x + margin


def cw(t):
    if t is None:
        return 0
    return 4 if t == S else 5


def build(name):
    nm = set()
    ins = []
    while True:
        INS[:] = ins
        try:
            return build1(name, nm)
        except NeedBreak as e:
            prims = CELLS[name]()[0]
            cand = [j for j in range(1, len(prims)) if j not in nm and
                    any(t[0] == "g" and t[1] == e.net for t in prims[j - 1] + prims[j])]
            if not cand:
                # all boundaries are breaks already: add an empty pin slot
                js = [j for j in range(len(prims) + 1)
                      if any(t[0] == "g" and t[1] == e.net
                             for t in (prims[j - 1] if j else []) + (prims[j] if j < len(prims) else []))]
                ins.append(js[len(js) // 2] + 0.5 * len(ins) / 1000.0)
                continue
            nm.add(cand[len(cand) // 2])


INS = []


class NeedBreak(Exception):
    def __init__(self, net):
        self.net = net


def build1(name, nomerge):
    prims, pins_in, pins_out, opt = CELLS[name]()
    for j in sorted(INS, reverse=True):
        prims.insert(int(j), [])
    nomerge = set(range(len(prims)))  if INS else nomerge
    ND_W = opt.get("ND_W", 5)
    PD_W = opt.get("PD_W", 6)
    seq = concat(prims, nomerge)

    # pass 1: positions with narrow breaks, choose pin breaks
    items, W = place_x(seq, set())
    pads = defaultdict(list)
    for it in items:
        if it[0] == "g":
            pads[it[2]].append(it[1] + 1)
        elif it[0] == "c":
            for t in (it[2], it[3]):
                if t not in (None, S):
                    pads[t].append(it[1] + 2)
    breaks = [(it[1], it[2]) for it in items if it[0] == "b"]
    pin_breaks = {}
    used = set()
    for net in sorted(pins_in, key=lambda n: (max(pads[n]) - min(pads[n]))):
        cen = sum(pads[net]) / len(pads[net])
        best = None
        for bx, k in breaks:
            if k in used:
                continue
            lo, hi = min(pads[net]), max(pads[net])
            d = 0 if lo <= bx <= hi else min(abs(bx - lo), abs(bx - hi)) * 3
            d += abs(bx - cen) * 0.01
            if best is None or d < best[0]:
                best = (d, k)
        if best is None:
            raise NeedBreak(net)
        used.add(best[1])
        pin_breaks[best[1]] = net

    items, W = place_x(seq, set(pin_breaks))

    # nets: pads (x1, x2, kind)
    netpads = defaultdict(list)       # net -> list of (x1, x2)
    cols = []                         # contact columns
    for it in items:
        if it[0] == "g":
            gx = it[1]
            netpads[it[2]].append((gx - 1, gx + 3))
        elif it[0] == "c":
            _, x, pn, nn, w = it
            cols.append((x, pn, nn, w))
            for t in (pn, nn):
                if t not in (None, S):
                    netpads[t].append((x, x + 5))
        else:
            _, bx, k = it
            if k in pin_breaks:
                netpads[pin_breaks[k]].append((bx + 4, bx + 9))
    # nets needing a track: more than one distinct column, or any gate/pin pad
    direct = set()
    tracked = {}
    for net, ps in netpads.items():
        xs = set(p[0] for p in ps)
        if len(xs) == 1 and all(p[1] - p[0] == 5 for p in ps) and net not in pins_in:
            direct.add(net)
        else:
            tracked[net] = (min(p[0] for p in ps), max(p[1] for p in ps))
    # ordering constraints: n-net below p-net in a shared column
    below = defaultdict(set)     # net -> nets that must be below it
    for (x, pn, nn, w) in cols:
        if pn in tracked and nn in tracked and pn != nn:
            below[pn].add(nn)
    # greedy track assignment with constraints
    order = sorted(tracked, key=lambda n: tracked[n][0])
    track = {}
    for it in range(50):
        changed = False
        occ = defaultdict(list)
        for n in order:
            lb = 0
            for m in below[n]:
                if m in track:
                    lb = max(lb, track[m] + 1)
            a, b = tracked[n]
            t = lb
            while any(not (b + 4 <= a2 or b2 + 4 <= a) for (a2, b2) in occ[t]):
                t += 1
            if track.get(n) != t:
                changed = True
            track[n] = t
            occ[t].append((a, b))
        if not changed:
            break
    for n in track:
        for m in below[n]:
            if track[m] >= track[n]:
                raise SystemExit("track order cycle %s over %s" % (n, m))
    T = max(track.values()) + 1 if track else 1

    ND0 = 12
    ND1 = ND0 + ND_W
    TR0 = ND1 + 3
    ty = lambda k: TR0 + 9 * k
    PD0 = max(ty(T - 1) + 5 + 3, ND1 + 12)
    WB = ND0 + 12          # same well boundary in every cell
    PD0 = max(PD0, WB + 6)
    if HFORCE:
        if PD0 > HFORCE - 11 - PD_W:
            raise SystemExit("%s needs %d tracks, too tall for H %d" % (name, T, HFORCE))
        PD0 = HFORCE - 11 - PD_W
    PD1 = PD0 + PD_W
    VR = PD1 + 3
    H = VR + 8

    out = []

    def rect(layer, x1, y1, x2, y2):
        out.append("box %d %d %d %d" % (x1, y1, x2, y2))
        out.append("paint %s" % layer)

    rect("pwell", -4, -6, W + 4, WB)
    rect("nwell", -4, WB, W + 4, H + 6)
    # diffusion segments
    seg = None
    for it in items:
        if it[0] == "b":
            if seg is not None:
                rect("ndiffusion", seg[0], ND0, seg[1], ND1)
                rect("pdiffusion", seg[0], PD0, seg[1], PD1)
            seg = None
            continue
        x1 = it[1]
        x2 = it[1] + (2 if it[0] == "g" else it[4])
        seg = (x1 if seg is None else seg[0], x2)
    if seg is not None:
        rect("ndiffusion", seg[0], ND0, seg[1], ND1)
        rect("pdiffusion", seg[0], PD0, seg[1], PD1)
    rect("metal1", 0, 0, W, 8)
    rect("metal1", 0, VR, W, H)

    labels = {}
    for it in items:
        if it[0] == "g":
            gx, net = it[1], it[2]
            rect("poly", gx, ND0 - 3, gx + 2, PD1 + 3)
            y = ty(track[net])
            rect("polycontact", gx - 1, y, gx + 3, y + 4)
        elif it[0] == "c":
            _, x, pn, nn, w = it
            # n row
            if nn == S:
                rect("ndcontact", x, ND0 + 1, x + 4, ND0 + 5)
                rect("metal1", x, 0, x + 4, ND0 + 5)
                rect("psubstratepcontact", x, 2, x + 4, 6)
            elif nn is not None:
                rect("ndm12contact", x, ND0, x + 5, ND0 + 5)
            if pn == S:
                rect("pdcontact", x, PD0 + 2, x + 4, PD0 + 6)
                rect("metal1", x, PD0 + 2, x + 4, H)
                rect("nsubstratencontact", x, VR + 2, x + 4, VR + 6)
            elif pn is not None:
                rect("pdm12contact", x, PD0 + 1, x + 5, PD0 + 6)
            # stubs
            if nn not in (None, S):
                if nn in direct and pn == nn:
                    rect("metal2", x, ND0, x + 5, PD0 + 6)
                    labels.setdefault(nn, (x + 2, (ND0 + PD0) // 2))
                elif nn in direct:
                    labels.setdefault(nn, (x + 2, ND0 + 2))
                else:
                    y = ty(track[nn])
                    rect("metal2", x, ND0, x + 5, y + 5)
                    rect("m2contact", x, y, x + 5, y + 5)
                    labels.setdefault(nn, (x + 2, y + 2))
            if pn not in (None, S) and not (pn in direct and pn == nn):
                if pn in direct:
                    labels.setdefault(pn, (x + 2, PD0 + 3))
                else:
                    y = ty(track[pn])
                    rect("metal2", x, y, x + 5, PD0 + 6)
                    rect("m2contact", x, y, x + 5, y + 5)
                    labels.setdefault(pn, (x + 2, y + 2))
        else:
            _, bx, k = it
            if k in pin_breaks:
                net = pin_breaks[k]
                y = ty(track[net])
                rect("m2contact", bx + 4, y, bx + 9, y + 5)
                labels[net] = (bx + 6, y + 2)
    for net, (a, b) in tracked.items():
        y = ty(track[net])
        rect("metal1", a, y + 1, b, y + 4)

    tcl = ["load %s" % name, "select top cell", "erase *", "snap internal", "tech unlock *"]
    tcl += out
    for net in pins_in + pins_out:
        x, y = labels[net]
        tcl.append("box %d %d %d %d" % (x, y, x, y))
        tcl.append("label %s c metal2" % net)
    tcl.append("box 2 4 2 4\nlabel Gnd c metal1")
    tcl.append("box 2 %d 2 %d\nlabel Vdd c metal1" % (VR + 4, VR + 4))
    tcl.append("save %s" % name)
    tcl.append('puts "CELL %s W %d H %d tracks %d fets %d"' % (
        name, W, H, T, 2 * sum(1 for it in items if it[0] == "g")))
    tcl.append("drc check\ndrc catchup")
    tcl.append('set n 0\nforeach {msg boxes} [drc listall why] { puts "  [llength $boxes] x $msg"; foreach b [lrange $boxes 0 4] { puts "     at $b" }; incr n [llength $boxes] }')
    tcl.append('puts "DRC_TOTAL %s $n"' % name)
    tcl.append("extract all\nquit -noprompt")
    return "\n".join(tcl)


if __name__ == "__main__":
    print(build(sys.argv[1]))
