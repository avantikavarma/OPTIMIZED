#!/usr/bin/env python3
"""Compact place-and-route for core.mag (EEC 116 final project).

Strategy
  * Rows abut and mirror so neighbouring rows share one Vdd or Gnd rail.
  * No routing channels: every signal is routed over the cells on a 10-lambda
    grid, metal4 (horizontal) and metal5 (vertical).  The clock is routed on
    metal5 + metal6, 8 lambda wide.
  * Each pin is lifted from metal2 to metal4 with one stacked m234 contact.
  * Power: rails abut; a Vdd strap (metal1) runs up the left edge and a Gnd
    strap up the right edge, so the two never cross.

usage: python3 core_build.py <out_cell_name>
Reads the cell .mag files and core_route_endpoints.tsv from the current dir.
"""
import heapq
import os
import random
import sys
import time
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maglib2 import Mag, metals, is_cut   # noqa: E402

G = 10                      # routing grid pitch
CELLS = {
    "sff": "dff_tiny", "add": "add8_tiny",
    "sub": "sub9_tiny", "acc_clear": "acc_clear_tiny",
    "max_next": "max_next_tiny", "zero": "zero_tiny", "clkdrv": "clkdrv_tiny",
}
SFFS = (["u_acc_ff%d" % i for i in range(8)] + ["u_max_ff%d" % i for i in range(8)] +
        ["u_reg_in%d" % i for i in range(8)] + ["u_reg_clear", "u_reg_zero"])
NR2 = int(os.environ.get("NR2", "5"))
PORTSP = int(os.environ.get("PORTSP", "20"))
BLOCK_ALIGN = 6             # block dx % 10, puts their pin columns on the grid


# --------------------------------------------------------------- geometry
def touch(a, b):
    """Rects share area or an edge (not just a corner)."""
    ox = min(a[2], b[2]) - max(a[0], b[0])
    oy = min(a[3], b[3]) - max(a[1], b[1])
    return ox >= 0 and oy >= 0 and (ox > 0 or oy > 0)


def near(a, b, gap):
    return (a[0] < b[2] + gap and b[0] < a[2] + gap and
            a[1] < b[3] + gap and b[1] < a[3] + gap)


class Index:
    """Bucketed rect index per key (metal level or 'cut')."""

    def __init__(self, bucket=40):
        self.b = bucket
        self.data = defaultdict(list)

    def _keys(self, key, r, gap=0):
        b = self.b
        for bx in range((r[0] - gap) // b, (r[2] + gap) // b + 1):
            for by in range((r[1] - gap) // b, (r[3] + gap) // b + 1):
                yield (key, bx, by)

    def add(self, key, r, owner):
        for k in self._keys(key, r):
            self.data[k].append((r, owner))

    def hits(self, key, r, gap, skip=()):
        seen = set()
        for k in self._keys(key, r, gap):
            for (s, owner) in self.data.get(k, ()):
                if owner in skip or (s, owner) in seen:
                    continue
                seen.add((s, owner))
                if near(r, s, gap):
                    yield s, owner


# --------------------------------------------------------------- cells
class Cell:
    def __init__(self, name):
        self.name = name
        self.mag = Mag.read(name + ".mag")
        self.bbox = self.mag.bbox()
        x1, y1, x2, y2 = self.bbox
        rails = [r for r in self.mag.rects["metal1"] if r[2] - r[0] > 0.8 * (x2 - x1)]
        # Gnd rail is at the bottom (y 0..8); Vdd rail is the top-most rail.
        top = max(r[3] for r in rails)
        self.gnd = (0, 8)
        self.vdd = (top - 8, top)
        # Real x extent of each rail (some cells stop their rails short of
        # the bbox, so extensions must start where the metal really ends).
        def span(lo, hi):
            rs = [r for r in self.mag.rects["metal1"]
                  if r[1] < hi and r[3] > lo and r[2] - r[0] > 0.5 * (x2 - x1)]
            if not rs:
                return (x1, x2)
            return (min(r[0] for r in rs), max(r[2] for r in rs))
        self.gnd_x = span(*self.gnd)
        self.vdd_x = span(*self.vdd)
        self.pins = {}
        for (l, a, b, c, d, pos, text) in self.mag.labels:
            self.pins.setdefault(text, (l, a, b, c, d))


class Inst:
    def __init__(self, name, cell, dx, dy, mirror):
        self.name, self.cell, self.dx, self.dy, self.mirror = name, cell, dx, dy, mirror

    def tf(self, r):
        x1, y1, x2, y2 = r
        if self.mirror:
            return (x1 + self.dx, self.dy - y2, x2 + self.dx, self.dy - y1)
        return (x1 + self.dx, y1 + self.dy, x2 + self.dx, y2 + self.dy)

    def gbox(self):
        return self.tf(self.cell.bbox)

    def rail(self, which):
        lo, hi = self.cell.vdd if which == "vdd" else self.cell.gnd
        xa, xb = self.cell.vdd_x if which == "vdd" else self.cell.gnd_x
        r = self.tf((xa, lo, xb, hi))
        return r

    def pin_point(self, pin):
        l, a, b, c, d = self.cell.pins[pin]
        r = self.tf((a, b, c, d))
        return l, r

    def transform_line(self):
        if self.mirror:
            return "transform 1 0 %d 0 -1 %d" % (self.dx, self.dy)
        return "transform 1 0 %d 0 1 %d" % (self.dx, self.dy)


# --------------------------------------------------------------- nets
def read_nets():
    nets = defaultdict(list)
    for i, line in enumerate(open("core_route_endpoints.tsv")):
        p = line.rstrip("\r\n").split("\t")
        if i == 0 or len(p) < 2:
            continue
        net, ep = p[0], p[1]
        if net in ("Vdd", "Gnd"):
            continue
        if net.startswith("in") and net[2:].isdigit() or net == "clear":
            net += "_r"
        elif net == "zero":
            net = "zero_comb"
        nets[net].append(ep)
    for k in range(8):
        nets["in%d" % k].append("u_reg_in%d/D" % k)
        nets["in%d_r" % k].append("u_reg_in%d/Q" % k)
    nets["clear"].append("u_reg_clear/D")
    nets["clear_r"].append("u_reg_clear/Q")
    nets["zero_comb"].append("u_reg_zero/D")
    nets["zero"] = ["u_reg_zero/Q"]
    nets["clk"] = ["u_clkdrv/clk_in"]
    clk = ["u_clkdrv/clk_out"] + ["%s/CLK" % s for s in SFFS]
    nets["buffered_clk"] = clk
    return dict(nets)


PORTS = (["in%d" % k for k in range(8)] + ["acc%d" % k for k in range(8)] +
         ["max%d" % k for k in range(8)] + ["clear", "clk", "zero"])
PORT_PIN = {}   # filled after placement: port -> endpoint used for its label


# --------------------------------------------------------------- placement
def place(cells):
    """Return {inst: Inst} for the fixed row plan (bottom to top)."""
    insts = {}

    def row(items, dy, mirror, x0=0):
        x = x0
        prev = None
        for name, key in items:
            c = cells[key]
            if key == "sff":
                # Pitch by the rails; wells overhang 4 and merge.
                if prev not in (None, "sff"):
                    x += 6
                dx = x - c.vdd_x[0]
                insts[name] = Inst(name, c, dx, dy, mirror)
                x = dx + c.vdd_x[1]
            else:
                if prev == "sff":
                    x += 6
                dx = x - c.bbox[0]
                while dx % 10 != BLOCK_ALIGN and prev == "sff":
                    dx += 1
                insts[name] = Inst(name, c, dx, dy, mirror)
                x = dx + c.bbox[2]
            prev = key
        return x

    sff = cells["sff"]
    PER = int(os.environ.get("PER", "13"))           # flip-flops per row
    order = os.environ.get("ROWS", "sub|add,zero|max_next,acc_clear,clkdrv").split("|")
    # Logic rows (all cells 106 tall, same rails as dff_tiny), alternating
    # normal / mirrored so neighbouring rows meet rail to rail.
    y = 0
    mirror = False
    for k, r in enumerate(order):
        keys = r.split(",")
        dy = y + (sff.vdd[1] if mirror else 0)
        row([("u_" + key, key) for key in keys], dy, mirror)
        y += sff.vdd[1]
        mirror = not mirror
    slots = []
    left = len(SFFS)
    k = 0
    while left:
        n = min(PER, left)
        names = [("slot_%d_%d" % (k, j), "sff") for j in range(n)]
        dy = y + (sff.vdd[1] if mirror else 0)
        row(names, dy, mirror, x0=4)
        slots += [nm for nm, _ in names]
        y += sff.vdd[1]
        mirror = not mirror
        left -= n
        k += 1
    return insts, slots


def assign_sffs(insts, slots, nets):
    """Swap FFs between slots to cut weighted half-perimeter wire length."""
    weight = {}
    for n in nets:
        weight[n] = 0 if n == "buffered_clk" else (
            3 if n.startswith(("max", "acc", "compare")) else 1)
    where = dict(zip(SFFS, slots))

    def pin_xy(ep):
        inst, pin = ep.split("/")
        if inst in where:
            i = insts[where[inst]]
        else:
            i = insts[inst]
        _, r = i.pin_point(pin)
        return r[0], r[1]

    def cost(subset=None):
        total = 0
        for n, eps in nets.items():
            if not weight[n] or (subset is not None and n not in subset):
                continue
            pts = [pin_xy(e) for e in eps]
            xs = [p[0] for p in pts]
            ys = [p[1] for p in pts]
            total += weight[n] * (max(xs) - min(xs) + max(ys) - min(ys))
        return total

    nets_of = defaultdict(set)
    for n, eps in nets.items():
        for e in eps:
            nets_of[e.split("/")[0]].add(n)
    rng = random.Random(116)
    best = cost()
    start = best
    for it in range(30000):
        a, b = rng.sample(SFFS, 2)
        touched = nets_of[a] | nets_of[b]
        before = cost(touched)
        where[a], where[b] = where[b], where[a]
        after = cost(touched)
        if after <= before:
            best += after - before
        else:
            where[a], where[b] = where[b], where[a]
    # Rename slot instances to their FF names.
    out = {k: v for k, v in insts.items() if not k.startswith("slot_")}
    for ff, slot in where.items():
        i = insts[slot]
        out[ff] = Inst(ff, i.cell, i.dx, i.dy, i.mirror)
    print("FF placement: weighted HPWL %d -> %d" % (start, best))
    return out


# --------------------------------------------------------------- flatten
def flatten(insts):
    idx = Index()
    per_inst = {}
    for name, inst in insts.items():
        shapes = defaultdict(list)
        for layer, rects in inst.cell.mag.rects.items():
            ms = metals(layer)
            cut = is_cut(layer)
            for r in rects:
                g = inst.tf(r)
                for m in ms:
                    shapes[m].append(g)
                    idx.add(m, g, (name, m, len(shapes[m]) - 1))
                if cut:
                    idx.add("cut", g, (name, "cut", layer, g))
        per_inst[name] = shapes
    return idx, per_inst


# --------------------------------------------------------------- pin access
def pin_access(insts, idx, per_inst, ep, placed_m4):
    """Choose a stacked m234 contact on the pin's metal2. Returns
    (via_rect, grid_node(x,y), stub_rects)."""
    inst_name, pin = ep.split("/")
    inst = insts[inst_name]
    layer, lr = inst.pin_point(pin)
    m2 = per_inst[inst_name][2]
    lx, ly = (lr[0] + lr[2]) / 2.0, (lr[1] + lr[3]) / 2.0
    pt = (lr[0], lr[1], lr[2], lr[3])
    comp = set(i for i, r in enumerate(m2) if touch(r, pt) or near(r, pt, 1))
    if not comp:
        raise SystemExit("pin %s: label is not on metal2" % ep)
    queue = list(comp)
    while queue:
        i = queue.pop()
        for j, r in enumerate(m2):
            if j not in comp and touch(r, m2[i]):
                comp.add(j)
                queue.append(j)
    skip = set((inst_name, 2, i) for i in comp)

    def legal(cx, cy, jog):
        v = (cx - 2, cy - 2, cx + 3, cy + 3)
        if next(idx.hits(2, v, 4, skip), None):
            return None
        if next(idx.hits(3, v, 4), None):
            return None
        if next(idx.hits("cut", v, 2), None):
            return None
        if next(placed_m4.hits(4, v, 4), None) or next(placed_m4.hits(2, v, 4), None):
            return None
        if jog is not None:
            if next(idx.hits(2, jog, 4, skip), None) or next(placed_m4.hits(2, jog, 4), None):
                return None
        return v

    # Candidates: contact centred on the pin's metal2, or reached by a short
    # straight metal2 jog when the pin itself is covered (e.g. by metal3).
    cands = {}
    JOG = 30
    def fits(c, lo, hi):
        # via edges c-2..c+3 inside [lo, hi] or covering it: no notches
        return (c - 2 >= lo and c + 3 <= hi) or (c - 2 <= lo and c + 3 >= hi)

    for i in comp:
        x1, y1, x2, y2 = m2[i]
        for cx in range(x1 - 3, x2 + 3):
            for cy in range(y1 - 3, y2 + 3):
                if fits(cx, x1, x2) and fits(cy, y1, y2):
                    cands[(cx, cy)] = None
        for cy in range(y1 - 3, y2 + 3):
            if not (cy - 2 >= y1 and cy + 3 <= y2):
                continue
            for cx in range(x1 - JOG, x1):
                cands.setdefault((cx, cy), (cx, cy - 2, x1 + 1, cy + 3))
            for cx in range(x2 + 1, x2 + JOG + 1):
                cands.setdefault((cx, cy), (x2 - 1, cy - 2, cx, cy + 3))
        for cx in range(x1 - 3, x2 + 3):
            if not (cx - 2 >= x1 and cx + 3 <= x2):
                continue
            for cy in range(y1 - JOG, y1):
                cands.setdefault((cx, cy), (cx - 2, cy, cx + 3, y1 + 1))
            for cy in range(y2 + 1, y2 + JOG + 1):
                cands.setdefault((cx, cy), (cx - 2, y2 - 1, cx + 3, cy))

    def score(c):
        jog = cands[c]
        jl = 0 if jog is None else max(jog[2] - jog[0], jog[3] - jog[1])
        on = (c[0] % G == 0) + (c[1] % G == 0)
        return (jl > 0, -on, jl, abs(c[0] - lx) + abs(c[1] - ly))

    for cx, cy in sorted(cands, key=score):
        jog = cands[(cx, cy)]
        v = legal(cx, cy, jog)
        if v is None:
            continue
        gx, gy = G * round(cx / G), G * round(cy / G)
        stubs = []
        if (gx, gy) != (cx, cy):
            # 5 wide, flush with the contact, so no 1-lambda notches.
            stubs.append((min(cx, gx) - 2, cy - 2, max(cx, gx) + 3, cy + 3))
            stubs.append((gx - 2, min(cy, gy) - 2, gx + 3, max(cy, gy) + 3))
            if any(next(placed_m4.hits(4, s, 4), None) for s in stubs):
                continue
        return v, (gx, gy), stubs, jog
    raise SystemExit("No legal m234 contact for pin %s" % ep)


# --------------------------------------------------------------- router
class Router:
    LAYERS = ("metal4", "metal5", "metal6")

    def __init__(self, box):
        self.x0 = G * (box[0] // G) - 2 * G
        self.y0 = G * (box[1] // G) - 2 * G
        self.nx = (box[2] - self.x0) // G + 3
        self.ny = (box[3] - self.y0) // G + 3
        self.occ = {}            # (L, ix, iy) -> net
        self.via_at = {}         # (ix, iy) -> kind
        self.blocked_edge = {}   # (L, a, b) -> net that owns the blocker
        self.pin_node = {}       # (ix, iy) -> net (m4 node holding a pin contact)
        self.no_via = set()      # nodes where non-clock m4-m5 contacts are banned

    def node(self, x, y):
        return ((x - self.x0) // G, (y - self.y0) // G)

    def xy(self, ix, iy):
        return self.x0 + G * ix, self.y0 + G * iy

    def reserve_pin(self, net, node, stubs):
        k = (0,) + node
        if k in self.occ and self.occ[k] not in (net, "#blk"):
            raise SystemExit("pin node clash at %s" % (self.xy(*node),))
        self.occ[k] = net
        self.pin_node[node] = net
        # Off-grid stubs: check real m4 shapes (node: contact-sized square,
        # edge: 4-wide wire) against each stub.  Overlap/touch is fine for
        # the pin's own net only; a gap under 4 is illegal for every net
        # (Magic checks spacing without knowing nets).
        def classify(r, s):
            if r[0] <= s[2] and s[0] <= r[2] and r[1] <= s[3] and s[1] <= r[3]:
                return "touch"
            return "near" if near(r, s, 4) else None

        for s in stubs:
            for ix in range(node[0] - 2, node[0] + 3):
                for iy in range(node[1] - 2, node[1] + 3):
                    x, y = self.xy(ix, iy)
                    if (ix, iy) != node and (ix, iy) not in self.pin_node:
                        c = classify((x - 2, y - 2, x + 3, y + 3), s)
                        if c == "near":
                            self.occ[(0, ix, iy)] = "#blk"
                        elif c == "touch":
                            self.occ.setdefault((0, ix, iy), net)
                    for (jx, jy) in ((ix + 1, iy), (ix, iy + 1)):
                        x2, y2 = self.xy(jx, jy)
                        seg = (min(x, x2) - 2, min(y, y2) - 2, max(x, x2) + 2, max(y, y2) + 2)
                        c = classify(seg, s)
                        if c == "near":
                            self.blocked_edge[(0, (ix, iy), (jx, jy))] = "#blk"
                        elif c == "touch" and node not in ((ix, iy), (jx, jy)):
                            self.blocked_edge.setdefault((0, (ix, iy), (jx, jy)), net)

    def free(self, net, k):
        o = self.occ.get(k)
        return o is None or o == net

    def route(self, net, terminals, clock=False):
        """terminals: list of grid nodes (m4). Returns list of (kind, ...)."""
        tree = {(0,) + terminals[0]}
        edges, vias = [], []
        pins = set(terminals)
        near_pin = set()
        for (px, py) in terminals:
            for d in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                near_pin.add((px + d[0], py + d[1]))
        for t in terminals[1:]:
            goal = (0,) + t
            if goal in tree:
                continue
            path = self._astar(net, tree, goal, clock, near_pin, pins)
            if path is None:
                info = []
                for dy in (1, 0, -1):
                    row = []
                    for dx in (-1, 0, 1):
                        n2 = (t[0] + dx, t[1] + dy)
                        row.append("%s|%s|%s" % (
                            self.occ.get((0,) + n2, "."), self.occ.get((1,) + n2, "."),
                            "V" if n2 in self.no_via else "-"))
                    info.append("  ".join(row))
                self.last_fail = (net, self.xy(*t), info)
                return None
            for a, b in zip(path, path[1:]):
                if a[0] == b[0]:
                    edges.append((a[0], a[1:], b[1:]))
                else:
                    vias.append((a[1:], min(a[0], b[0])))
            for k in path:
                tree.add(k)
        for k in tree:
            self.occ[k] = net
        for (n, lo) in vias:
            self.via_at[n] = lo
        if clock:
            # 8-wide clock metal leaves only 3 lambda to a 5-wide contact on
            # the next grid point (contacts cannot be centred), so keep other
            # nets' m4-m5 contacts off the neighbours of clock m5/m6.
            for (L, ix, iy) in tree:
                if L >= 1:
                    for dx in (-1, 0, 1):
                        for dy in (-1, 0, 1):
                            self.no_via.add((ix + dx, iy + dy))
        return edges, vias, tree

    def _astar(self, net, sources, goal, clock, near_pin, pins):
        gx, gy = goal[1], goal[2]
        scale = 0.6 if clock else 1.0

        def h(k):
            return scale * (abs(k[1] - gx) + abs(k[2] - gy))

        openq = []
        best = {}
        prev = {}
        for s in sources:
            best[s] = 0
            heapq.heappush(openq, (h(s), 0, s))
        while openq:
            f, g, k = heapq.heappop(openq)
            if k == goal:
                path = [k]
                while path[-1] in prev:
                    path.append(prev[path[-1]])
                return path[::-1]
            if g > best.get(k, 1e18):
                continue
            L, ix, iy = k
            for nk, c in self._moves(net, L, ix, iy, clock, near_pin, pins, goal):
                ng = g + c
                if ng < best.get(nk, 1e18):
                    best[nk] = ng
                    prev[nk] = k
                    heapq.heappush(openq, (ng + h(nk), ng, nk))
        return None

    def near_other_pin(self, net, ix, iy):
        for d in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            o = self.pin_node.get((ix + d[0], iy + d[1]))
            if o is not None and o != net:
                return True
        return False

    def _moves(self, net, L, ix, iy, clock, near_pin, pins, goal):
        allowed = (1, 2) if clock else (0, 1)
        step = 2 if L == 2 else 1
        for dx, dy in ((step, 0), (-step, 0), (0, step), (0, -step)):
            jx, jy = ix + dx, iy + dy
            if not (0 <= jx < self.nx and 0 <= jy < self.ny):
                continue
            nk = (L, jx, jy)
            if not self.free(net, nk):
                continue
            if L == 0:
                if clock and (jx, jy) not in near_pin:
                    continue
                if (jx, jy) in self.pin_node and self.pin_node[(jx, jy)] != net:
                    continue
                a, b = sorted([(ix, iy), (jx, jy)])
                if self.blocked_edge.get((0, a, b), net) != net:
                    continue
                c = 1 if dy == 0 else 2.5
            elif L == 1:
                if clock and self.near_other_pin(net, jx, jy):
                    continue                   # keep pin escapes open
                c = 1 if dx == 0 else 2.5
            else:
                c = 1.2
            if clock and L == 0:
                c = 1
            yield nk, c
        # vias
        for nL in (L - 1, L + 1):
            if nL < 0 or nL > 2:
                continue
            if nL not in allowed and not (clock and nL == 0 and (ix, iy) in near_pin):
                continue
            lo = min(L, nL)
            if lo == 1 and (ix % 2 or iy % 2):
                continue                       # m6 only on the 20 grid
            if lo == 1 and (ix, iy) in near_pin:
                continue                       # never m5c and m6c on one spot
            if clock and self.near_other_pin(net, ix, iy):
                continue
            if lo == 0 and (ix, iy) in self.pin_node:
                continue                       # no m5 contact on a stacked contact
            if lo == 0 and not clock and (ix, iy) in self.no_via:
                continue
            v = self.via_at.get((ix, iy))
            if v is not None and v != lo:
                continue
            nk = (nL, ix, iy)
            if not self.free(net, nk) or not self.free(net, (L, ix, iy)):
                continue
            if lo == 0 and not self.free(net, (0, ix, iy)):
                continue
            yield nk, 3


# --------------------------------------------------------------- main
def main(out_name):
    t0 = time.time()
    cells = {k: Cell(v) for k, v in CELLS.items()}
    nets = read_nets()
    insts, slots = place(cells)
    insts = assign_sffs(insts, slots, nets)
    idx, per_inst = flatten(insts)

    xs1 = min(i.gbox()[0] for i in insts.values())
    ys1 = min(i.gbox()[1] for i in insts.values())
    xs2 = max(i.gbox()[2] for i in insts.values())
    ys2 = max(i.gbox()[3] for i in insts.values())

    paint = defaultdict(list)
    labels = []

    # Power straps and rail extensions (metal1).
    vx = (xs1 - 11, xs1 - 3)
    gx = (xs2 + 3, xs2 + 11)
    vdd_rails = [i.rail("vdd") for i in insts.values()]
    gnd_rails = [i.rail("gnd") for i in insts.values()]
    for n, i in insts.items():
        vr = i.rail("vdd")
        ext = (vx[0], vr[1], vr[0], vr[3])
        paint["metal1"].append(ext)
        gr = i.rail("gnd")
        paint["metal1"].append((gr[2], gr[1], gx[1], gr[3]))
    paint["metal1"].append((vx[0], min(r[1] for r in vdd_rails), vx[1],
                            max(r[3] for r in vdd_rails)))
    paint["metal1"].append((gx[0], min(r[1] for r in gnd_rails), gx[1],
                            max(r[3] for r in gnd_rails)))

    # Pin access.
    placed_m4 = Index()
    access = {}
    order = sorted(nets, key=lambda n: -len(nets[n]))
    for n in order:
        for ep in nets[n]:
            v, node, stubs, jog = pin_access(insts, idx, per_inst, ep, placed_m4)
            access[ep] = (v, node, stubs, jog)
            placed_m4.add(4, v, ep)
            placed_m4.add(2, v, ep)
            if jog is not None:
                placed_m4.add(2, jog, ep)
            for s in stubs:
                placed_m4.add(4, s, ep)

    core_box = (vx[0], ys1, gx[1], ys2)

    # ---- Edge ports for the chip router: every port is a metal6 tab on the
    # core's left/right edge (over the metal1 strap), plus Vdd/Gnd tabs fed
    # by an m1..m6 via chain on each strap.  All inside the strap columns.
    port_ep = {"clk": "u_clkdrv/clk_in", "clear": "u_reg_clear/D", "zero": "u_reg_zero/Q"}
    for k in range(8):
        port_ep["in%d" % k] = "u_reg_in%d/D" % k
        port_ep["acc%d" % k] = "u_acc_ff%d/Q" % k
        port_ep["max%d" % k] = "u_max_ff%d/Q" % k
    RSIDE = tuple(os.environ.get("RSIDE", "max,acc").split(","))
    side_of = {p: ("R" if p.startswith(RSIDE) else "L") for p in port_ep}
    # Port column: first grid column with the 8-wide m6c inside the core edge.
    xcol = {"L": G * -(-(vx[0] + 4) // G), "R": G * ((gx[1] - 4) // G)}
    strap = {"L": vx, "R": gx}
    mid = G * ((ys1 + ys2) // (2 * G))
    chain_y = {"L": mid - 30, "R": mid - 30}          # chain spans y0..y0+55
    R0 = Router(core_box)
    for n in order:
        for ep in nets[n]:
            R0.reserve_pin(n, R0.node(*access[ep][1]), access[ep][2])
    port_y = {}
    for sd in ("L", "R"):
        ps = sorted((p for p in port_ep if side_of[p] == sd),
                    key=lambda p: access[port_ep[p]][1][1])
        slots = [y for y in range(G * ((ys1 + 30) // G), ys2 - 40, G)
                 if not (chain_y[sd] - 40 <= y <= chain_y[sd] + 70)]
        used = []
        for p in ps:
            want = access[port_ep[p]][1][1]
            ok = []
            for y in slots:
                if any(abs(y - u) < PORTSP for u in used):
                    continue
                k = R0.node(xcol[sd], y)
                inner = (k[0] + (1 if sd == "L" else -1), k[1])
                if (0,) + k in R0.occ or (0,) + inner in R0.occ or k in R0.pin_node:
                    continue
                ok.append(y)
            if not ok:
                raise SystemExit("no edge slot for port %s" % p)
            y = min(ok, key=lambda y: abs(y - want))
            used.append(y)
            port_y[p] = y
    del R0

    def port_reserve(R):
        for p, y in port_y.items():
            sd = side_of[p]
            k = R.node(xcol[sd], y)
            net = p
            R.reserve_pin(net, k, [])
            for d in (0, 1):
                R.occ[(1, k[0], k[1] + d)] = net
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1, 2):
                    R.occ.setdefault((1, k[0] + dx, k[1] + dy), "#blk")
            for dx in range(-2, 3):
                for dy in range(-1, 4):
                    R.occ.setdefault((2, k[0] + dx, k[1] + dy), "#blk")
        for sd in ("L", "R"):
            c = (strap[sd][0] + strap[sd][1]) // 2
            for x in range(c - 20, c + 21, G):
                for y in range(chain_y[sd] - 20, chain_y[sd] + 76, G):
                    k = R.node(x, y)
                    for L in (0, 1, 2):
                        R.occ.setdefault((L,) + k, "#blk")

    for p in port_ep:
        nets.setdefault(p, [])

    def hpwl(n):
        pts = [access[e][1] for e in nets[n]]
        return max(p[0] for p in pts) - min(p[0] for p in pts) + \
            max(p[1] for p in pts) - min(p[1] for p in pts)

    # Route: clock first, then longest nets first.  If a net is boxed in,
    # rip everything up and retry with the failed nets promoted.
    route_order = ["buffered_clk"] + sorted((n for n in nets if n != "buffered_clk"),
                                            key=lambda n: -hpwl(n))
    for attempt in range(25):
        R = Router(core_box)
        for n in order:
            for ep in nets[n]:
                v, node, stubs, jog = access[ep]
                R.reserve_pin(n, R.node(*node), stubs)
        port_reserve(R)
        results = {}
        failed = []
        for n in route_order:
            terms = [R.node(*access[e][1]) for e in nets[n]]
            if n in port_y:
                terms.append(R.node(xcol[side_of[n]], port_y[n]))
            if n == "buffered_clk":
                d = terms[0]
                terms = [d] + sorted(terms[1:],
                                     key=lambda t: abs(t[0] - d[0]) + abs(t[1] - d[1]))
            res = R.route(n, terms, clock=(n == "buffered_clk"))
            if res is None:
                failed.append(n)
                if attempt == 0 or attempt == 24:
                    fn, fxy, info = R.last_fail
                    eps = [e for e in nets[n] if access[e][1] == fxy]
                    print("  %s stuck at %s %s (m4|m5|noVia around it):" % (fn, fxy, eps))
                    for line in info:
                        print("     ", line)
                continue
            results[n] = res
        print("routing attempt %d: %d failed %s" % (attempt + 1, len(failed), failed))
        if not failed:
            break
        rest = [n for n in route_order if n not in failed and n != "buffered_clk"]
        head = ["buffered_clk"] if "buffered_clk" not in failed else []
        route_order = failed + head + rest if "buffered_clk" in failed else \
            head + failed + rest

    # Emit geometry.
    wl = 0
    for n, (edges, vias, tree) in results.items():
        wide = 4 if n == "buffered_clk" else 2
        for (L, a, b) in edges:
            x1, y1 = R.xy(*a)
            x2, y2 = R.xy(*b)
            # Clock: 8 wide on m5/m6 (the tree); 4 wide for its short m4 hops.
            w = 4 if (L >= 1 and n == "buffered_clk") or L == 2 else 2
            paint[Router.LAYERS[L]].append((min(x1, x2) - w, min(y1, y2) - w,
                                            max(x1, x2) + w, max(y1, y2) + w))
            wl += abs(x1 - x2) + abs(y1 - y2)
        for (nd, lo) in vias:
            x, y = R.xy(*nd)
            if lo == 0:
                paint["m5contact"].append((x - 2, y - 2, x + 3, y + 3))
            else:
                paint["m6contact"].append((x - 4, y - 4, x + 4, y + 4))
        del wide
    jogs = 0
    for ep, (v, node, stubs, jog) in access.items():
        paint["m234contact"].append(v)
        for s in stubs:
            paint["metal4"].append(s)
        if jog is not None:
            paint["metal2"].append(jog)
            jogs += 1
    print("pins: %d, with metal2 jog: %d, off-grid: %d" % (
        len(access), jogs, sum(1 for a in access.values() if a[2])))
    # Edge port tabs: m4 terminal -> m5c -> m5 -> m6c -> m6 tab at the edge.
    for p, y in port_y.items():
        sd = side_of[p]
        x = xcol[sd]
        paint["m5contact"].append((x - 2, y - 2, x + 3, y + 3))
        paint["metal5"].append((x - 2, y - 2, x + 3, y + 14))
        paint["m6contact"].append((x - 4, y + 6, x + 4, y + 14))
        if sd == "L":
            tab = (min(strap[sd][0], x - 4), y + 6, max(x + 4, strap[sd][0] + 8), y + 14)
        else:
            tab = (min(x - 4, strap[sd][1] - 8), y + 6, max(strap[sd][1], x + 4), y + 14)
        paint["metal6"].append(tab)
        cx = (tab[0] + tab[2]) // 2
        labels.append(("metal6", cx, y + 10, cx, y + 10, 0, p))
    # Supply chains on the straps, all metals 8 wide.
    for sd, name in (("L", "Vdd"), ("R", "Gnd")):
        a, b = strap[sd]
        y0 = chain_y[sd]
        paint["m2contact"].append((a + 1, y0 + 1, a + 6, y0 + 6))
        paint["metal2"].append((a, y0, b, y0 + 20))
        paint["m3contact"].append((a + 1, y0 + 13, a + 6, y0 + 18))
        paint["metal3"].append((a, y0 + 11, b, y0 + 31))
        paint["m4contact"].append((a + 1, y0 + 24, a + 6, y0 + 29))
        paint["metal4"].append((a, y0 + 22, b, y0 + 42))
        paint["m5contact"].append((a + 1, y0 + 35, a + 6, y0 + 40))
        paint["metal5"].append((a, y0 + 33, b, y0 + 55))
        paint["m6contact"].append((a, y0 + 45, b, y0 + 53))
        paint["metal6"].append((a, y0 + 45, b, y0 + 53))
        labels.append(("metal6", (a + b) // 2, y0 + 49, (a + b) // 2, y0 + 49, 0, name))

    # Write the core cell.
    m = Mag()
    m.order = ["metal1", "metal2", "metal3", "metal4", "metal5", "metal6",
               "m2contact", "m3contact", "m4contact", "m234contact",
               "m5contact", "m6contact"]
    for l, rs in paint.items():
        m.rects[l].extend(rs)
    for n, i in sorted(insts.items()):
        b = i.cell.bbox
        m.uses.append(["use %s %s" % (i.cell.name, n),
                       "timestamp %d" % i.cell.mag.timestamp,
                       i.transform_line(),
                       "box %d %d %d %d" % b])
    m.labels = labels
    m.write(out_name + ".mag")

    bx = m.bbox()
    allx1 = min(bx[0], xs1)
    ally1 = min(bx[1], ys1)
    allx2 = max(bx[2], xs2)
    ally2 = max(bx[3], ys2)
    w, hgt = allx2 - allx1, ally2 - ally1
    print("core %s: %d x %d lambda = %.0f um^2" % (out_name, w, hgt, w * hgt * 0.0081))
    print("routed %d nets, failed %d %s, signal+clock wire %d lambda, %.1fs" % (
        len(results), len(failed), failed, wl, time.time() - t0))
    with open(out_name + ".place.txt", "w") as f:
        for n, i in sorted(insts.items()):
            f.write("%s %s %s %s\n" % (n, i.cell.name, i.transform_line(), i.gbox()))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "core_new"))
