"""Small helpers for reading and writing Magic .mag files (rects + labels)."""
import time
from collections import defaultdict


class Mag:
    def __init__(self):
        self.tech = "scmos"
        self.timestamp = 0
        self.rects = defaultdict(list)   # layer -> [(x1,y1,x2,y2)]
        self.labels = []                 # (layer, x1,y1,x2,y2, pos, text)
        self.uses = []                   # raw use blocks (list of lines)
        self.order = []                  # layer order as first seen

    @classmethod
    def read(cls, path):
        m = cls()
        layer = None
        use = None
        for raw in open(path):
            line = raw.rstrip("\r\n")
            if line.startswith("tech "):
                m.tech = line.split()[1]
            elif line.startswith("timestamp ") and use is None and layer is None:
                m.timestamp = int(line.split()[1])
            elif line.startswith("use "):
                use = [line]
                m.uses.append(use)
                continue
            elif use is not None and line.split()[:1] and line.split()[0] in (
                    "timestamp", "transform", "box", "array"):
                use.append(line)
                continue
            use = None
            if line.startswith("<<"):
                layer = line.strip("<> ").strip()
                if layer not in ("end", "labels", "checkpaint") and layer not in m.order:
                    m.order.append(layer)
            elif line.startswith("rect ") and layer not in ("checkpaint",):
                x1, y1, x2, y2 = map(int, line.split()[1:5])
                m.rects[layer].append((x1, y1, x2, y2))
            elif line.startswith("rlabel "):
                p = line.split()
                m.labels.append((p[1], int(p[2]), int(p[3]), int(p[4]), int(p[5]),
                                 int(p[6]), " ".join(p[7:])))
        return m

    def write(self, path, timestamp=None):
        if timestamp is None:
            timestamp = int(time.time())
        self.timestamp = timestamp
        out = ["magic", "tech %s" % self.tech, "timestamp %d" % timestamp]
        layers = list(self.order) + [l for l in self.rects if l not in self.order]
        for layer in layers:
            rs = self.rects.get(layer)
            if not rs:
                continue
            out.append("<< %s >>" % layer)
            for r in sorted(set(rs), key=lambda r: (r[1], r[0], r[3], r[2])):
                out.append("rect %d %d %d %d" % r)
        for use in self.uses:
            out.extend(use)
        if self.labels:
            out.append("<< labels >>")
            for (l, x1, y1, x2, y2, pos, text) in self.labels:
                out.append("rlabel %s %d %d %d %d %d %s" % (l, x1, y1, x2, y2, pos, text))
        out.append("<< end >>")
        with open(path, "w", newline="\n") as f:
            f.write("\n".join(out) + "\n")

    def bbox(self, skip=("checkpaint",)):
        xs1, ys1, xs2, ys2 = [], [], [], []
        for l, rs in self.rects.items():
            if l in skip:
                continue
            for r in rs:
                xs1.append(r[0]); ys1.append(r[1]); xs2.append(r[2]); ys2.append(r[3])
        return min(xs1), min(ys1), max(xs2), max(ys2)


def overlap(a, b, gap=0):
    """True if rects a and b are closer than gap (gap=0: share area)."""
    return (a[0] < b[2] + gap and b[0] < a[2] + gap and
            a[1] < b[3] + gap and b[1] < a[3] + gap)


_METALS = {
    "metal1": (1,), "metal2": (2,), "metal3": (3,), "metal4": (4,),
    "metal5": (5,), "metal6": (6,),
    "m2contact": (1, 2), "m3contact": (2, 3), "m4contact": (3, 4),
    "m5contact": (4, 5), "m6contact": (5, 6),
    "m123contact": (1, 2, 3), "m234contact": (2, 3, 4),
    "m345contact": (3, 4, 5), "m456contact": (4, 5, 6),
    "ndcontact": (1,), "pdcontact": (1,), "polycontact": (1,),
    "psubstratepcontact": (1,), "nsubstratencontact": (1,),
    "pm12contact": (1, 2), "pdm12contact": (1, 2), "ndm12contact": (1, 2),
    "psm12contact": (1, 2), "nsm12contact": (1, 2),
}


def metals(layer):
    """Metal levels a Magic layer occupies."""
    return _METALS.get(layer, ())


def is_cut(layer):
    return "contact" in layer
