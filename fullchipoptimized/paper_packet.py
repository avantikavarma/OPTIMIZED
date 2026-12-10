"""Build the printable paper hand-in: (a) clock driver, (b) output pad driver,
(c) core floorplan, then the filled Key Results sheet.
Usage: python paper_packet.py <summary_sheet.pdf> <out.pdf>"""
import io, sys
from reportlab.lib.pagesizes import letter, landscape
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from pypdf import PdfReader, PdfWriter

pdfmetrics.registerFont(TTFont("A", "C:/Windows/Fonts/arial.ttf"))
pdfmetrics.registerFont(TTFont("AB", "C:/Windows/Fonts/arialbd.ttf"))
LAM = 0.09  # um per lambda


def text(c, x, y, s, size=10, bold=False, anchor="l"):
    c.setFont("AB" if bold else "A", size)
    {"l": c.drawString, "c": c.drawCentredString, "r": c.drawRightString}[anchor](x, y, s)


def table(c, x, y, rows, widths, size=9.5, rh=15):
    for i, r in enumerate(rows):
        cx = x
        for j, cell in enumerate(r):
            text(c, cx + 3, y - i * rh - 11, str(cell), size, bold=(i == 0))
            cx += widths[j]
    c.setLineWidth(0.5)
    tw = sum(widths)
    for i in range(len(rows) + 1):
        c.line(x, y - i * rh, x + tw, y - i * rh)
    cx = x
    for w in widths + [0]:
        c.line(cx, y, cx, y - len(rows) * rh)
        cx += w
    return y - len(rows) * rh


def inverter(c, x, yv, yg, yin, P, N, tag):
    """Transistor-level CMOS inverter. x = channel line, rails at yv/yg, gate at yin.
    Returns output x."""
    c.setLineWidth(1)
    pt, pb = yin + 50, yin + 20   # pMOS channel span
    nt, nb = yin - 20, yin - 50   # nMOS channel span
    gx = x - 7
    # channels (thick) and gate plates
    c.setLineWidth(2.2); c.line(x, pb, x, pt); c.line(x, nb, x, nt); c.setLineWidth(1)
    c.line(gx, pb, gx, pt); c.line(gx, nb, gx, nt)
    # pMOS gate bubble
    c.circle(gx - 4, (pb + pt) / 2, 3.5, stroke=1, fill=0)
    # gate wiring: input -> both gates
    gin = x - 30
    c.line(gin, (pb + pt) / 2, gx - 7.5, (pb + pt) / 2)
    c.line(gin, (nb + nt) / 2, gx, (nb + nt) / 2)
    c.line(gin, (pb + pt) / 2, gin, (nb + nt) / 2)
    c.circle(gin, yin, 1.8, stroke=1, fill=1)
    # source/drain stubs
    ox = x + 22
    c.line(x, pt, ox, pt); c.line(ox, pt, ox, yv)            # pMOS source to Vdd
    c.line(x, pb, ox + 18, pb)                                # pMOS drain
    c.line(x, nt, ox + 18, nt)                                # nMOS drain
    c.line(x, nb, ox, nb); c.line(ox, nb, ox, yg)             # nMOS source to Gnd
    c.line(ox + 18, pb, ox + 18, nt)                          # output node
    c.circle(ox + 18, yin, 1.8, stroke=1, fill=1)
    # labels
    text(c, x + 4, pt + 4 - 34, "", 8)
    text(c, x - 12, pt + 6, "P %s/2" % P, 8.5, anchor="r")
    text(c, x - 12, nb - 13, "N %s/2" % N, 8.5, anchor="r")
    text(c, x + 6, yin + 2, tag, 8, bold=True)
    return ox + 18, gin


def chain(c, x0, y, stages, src, dst, dst2):
    yv, yg = y + 85, y - 85
    c.setLineWidth(1.4)
    c.line(x0 - 50, yv, x0 + 4 * 150 + 10, yv); c.line(x0 - 50, yg, x0 + 4 * 150 + 10, yg)
    text(c, x0 - 52, yv + 4, "Vdd", 9, True); text(c, x0 - 52, yg - 12, "Gnd", 9, True)
    prev = None
    for i, (P, N) in enumerate(stages):
        out, gin = inverter(c, x0 + 40 + i * 150, yv, yg, y, P, N, "S%d" % (i + 1))
        if prev is None:
            c.line(x0 - 50, y, gin, y); text(c, x0 - 50, y + 5, src, 9, True)
        else:
            c.line(prev, y, gin, y)
        prev = out
    c.line(prev, y, prev + 40, y)
    # load box
    c.rect(prev + 40, y - 22, 70, 44)
    text(c, prev + 75, y + 4, dst, 9, True, "c"); text(c, prev + 75, y - 10, dst2, 8.5, anchor="c")


def page_clock(c):
    W, H = landscape(letter)
    text(c, 36, H - 44, "(a) Clock tree driver: clkdrv_tiny (instance u_clkdrv in core.mag)", 15, True)
    text(c, 36, H - 62, "Widths in lambda (lambda = 0.09 um), L = 2 lambda for every transistor. Unit inverter = P 12 / N 6 = 7 fF input (course value). Stage k is 3^(k-1) unit fingers in parallel.", 9.5)
    chain(c, 90, H - 175, [(12, 6), (36, 18), (108, 54), (324, 162)], "clk (from pad)", "clock net", "142.7 fF, 26 FFs")
    y = H - 290
    text(c, 36, y, "Stage sizes and fanout", 11, True)
    y = table(c, 36, y - 6, [
        ["Stage", "Net in -> out", "Units", "P W (lambda / um)", "N W (lambda / um)", "C_in (fF)", "Load (fF)", "Fanout"],
        ["1", "clk_in -> clk_stage_1", "1", "12 / 1.08", "6 / 0.54", "7", "21", "3.00"],
        ["2", "clk_stage_1 -> clk_stage_2", "3", "36 / 3.24", "18 / 1.62", "21", "63", "3.00"],
        ["3", "clk_stage_2 -> clk_stage_3", "9", "108 / 9.72", "54 / 4.86", "63", "189", "3.00"],
        ["4", "clk_stage_3 -> clk_out", "27", "324 / 29.16", "162 / 14.58", "189", "142.7", "0.76"],
    ], [40, 160, 40, 105, 105, 60, 60, 50])
    y -= 22
    text(c, 36, y, "Clock load C_L (measured from the extracted core.mag clock net)", 11, True)
    y = table(c, 36, y - 6, [
        ["Part", "Geometry", "Calculation", "C (fF)"],
        ["26 flip-flop CLK inputs", "52 gates on the clock net (N 5/2 + P 6/2 per FF)", "26 x 22 lambda^2 x 7 fF / 36 lambda^2", "111.2"],
        ["clock wiring (metal5/metal6 tree + local)", "extracted with ext2sim -c 1", "sum of node capacitances on the net", "31.5"],
        ["Total C_L", "", "", "142.7"],
    ], [180, 230, 210, 60])
    y -= 22
    for s_ in [
        "Requirement: the driver starts with a 12/6 inverter (stage 1 = 1 unit)  -> met.",
        "Requirement: no stage drives a fanout above 6. Stage fanouts are 3, 3, 3 and 142.7 / 189 = 0.76  -> met.",
        "Path effort F = C_L / C_in = 142.7 / 7 = 20.4. Each stage is 3x the previous one, so the stage effort stays at 3, close to the",
        "optimum of about 4, and the large last stage gives all 26 flip-flops sharp clock edges.",
    ]:
        text(c, 36, y, s_, 9.5); y -= 14


def page_pad(c):
    W, H = landscape(letter)
    text(c, 36, H - 44, "(b) Output pad driver: output_pad_buffered_v3 (one per output, 17 in chip.mag)", 15, True)
    text(c, 36, H - 62, "Widths in lambda (lambda = 0.09 um), L = 2 lambda for every transistor. Unit inverter = P 12 / N 6 = 7 fF input.", 9.5)
    chain(c, 90, H - 175, [(12, 6), (72, 36), (432, 216), (2592, 1296)], "CORE_OUT", "PAD", "9 pF load")
    y = H - 290
    text(c, 36, y, "Stage sizes and fanout", 11, True)
    y = table(c, 36, y - 6, [
        ["Stage", "Net in -> out", "Units", "P W (lambda / um)", "N W (lambda / um)", "C_in (fF)", "Load (fF)", "Fanout"],
        ["1", "CORE_OUT -> a_10175", "1", "12 / 1.08", "6 / 0.54", "7", "42", "6.00"],
        ["2", "a_10175 -> a_8695", "6", "72 / 6.48", "36 / 3.24", "42", "252", "6.00"],
        ["3", "a_8695 -> a_15", "36", "432 / 38.88", "216 / 19.44", "252", "1512", "6.00"],
        ["4", "a_15 -> PAD", "216", "2592 / 233.28", "1296 / 116.64", "1512", "9000", "5.95"],
    ], [40, 160, 40, 105, 105, 60, 60, 50])
    y -= 22
    text(c, 36, y, "Calculation", 11, True); y -= 16
    for s in [
        "Load C_L = 9 pF = 9000 fF (the ninepF cell in top.mag).  First stage input C_in = 7 fF (12/6 inverter).",
        "Path effort F = C_L / C_in = 9000 / 7 = 1286.",
        "Best number of stages for stage effort ~4: N = ln(1286) / ln(4) = 5.2; with 4 stages the optimal stage effort is 1286^(1/4) = 5.99.",
        "Chosen: 4 stages, each 6x the previous one (1, 6, 36, 216 units). Last stage fanout = 9000 / 1512 = 5.95.",
        "Requirement: no stage fanout above 6  -> met (6, 6, 6, 5.95).",
        "Even number of inverters (4), so PAD has the same polarity as CORE_OUT.",
    ]:
        text(c, 36, y, s, 9.5); y -= 14
    y -= 8
    text(c, 36, y, "Layout checks on the final stage", 11, True); y -= 16
    for s in [
        "Spacing between the final nMOS and pMOS rows: 119 lambda (rule: at least 100 lambda)  -> met.",
        "p+ guard-ring contacts surround the nMOS row on all four sides; n+ guard-ring contacts surround the pMOS row on all four sides.",
        "Pad metal 623 x 623 lambda (56 um) on metal1-metal6, glass opening 511 lambda (46 um), pad pitch 778 lambda (70 um).",
    ]:
        text(c, 36, y, s, 9.5); y -= 14


# Rail-to-rail block boxes in core.mag (lambda); every row is 106 tall.
BLOCKS = [("subtractor", "sub9_tiny", 0, 0, 1468, 106),
          ("adder", "add8_tiny", 0, 106, 1289, 212),
          ("zero detect", "zero_tiny", 1293, 106, 1559, 212),
          ("max select", "max_next_tiny", 0, 212, 747, 318),
          ("acc clear", "acc_clear_tiny", 751, 212, 1180, 318),
          ("clock driver", "clkdrv_tiny", 1184, 212, 1571, 318)]
FF_ROWS = [(318, ["max0", "max1", "acc1", "max4", "max5", "max6", "max7", "acc3", "acc5", "acc7", "in3", "in6", "zero"]),
           (424, ["acc0", "in0", "max2", "max3", "acc2", "in4", "clear", "acc4", "acc6", "in2", "in1", "in5", "in7"])]


def page_floor(c):
    W, H = landscape(letter)
    text(c, 36, H - 44, "(c) Floorplan of core.mag: location of every block (to scale)", 15, True)
    text(c, 36, H - 62, "Magic coordinates in lambda (1 lambda = 0.09 um). Core box (-22, -6) to (1633, 553) = 1655 x 559 lambda = 148.95 x 50.31 um = 7,494 um^2.", 9.5)
    s = 0.40; ox, oy = 60, 175
    X = lambda v: ox + (v + 22) * s
    Y = lambda v: oy + (v + 6) * s
    c.setLineWidth(1.3); c.rect(X(-22), Y(-6), 1655 * s, 559 * s)
    c.setLineWidth(0.6)
    c.setFillGray(0.7); c.rect(X(-22), Y(0), 8 * s, 530 * s, fill=1); c.rect(X(1625), Y(0), 8 * s, 530 * s, fill=1); c.setFillGray(0)
    for name, cell, x1, y1, x2, y2 in BLOCKS:
        c.setFillGray(0.88 if name != "clock driver" else 0.75)
        c.rect(X(x1), Y(y1), (x2 - x1) * s, (y2 - y1) * s, fill=1); c.setFillGray(0)
        cx, cy = X((x1 + x2) / 2), Y((y1 + y2) / 2)
        text(c, cx, cy + 6, name, 9, True, "c")
        text(c, cx, cy - 5, "%s, %d x %d" % (cell, x2 - x1, y2 - y1), 6.5, anchor="c")
        text(c, cx, cy - 14, "(%d,%d)-(%d,%d)" % (x1, y1, x2, y2), 6.5, anchor="c")
    for y0, names in FF_ROWS:
        for i, n in enumerate(names):
            x0 = 4 + i * 123
            c.setFillGray(0.96); c.rect(X(x0), Y(y0), 123 * s, 106 * s, fill=1); c.setFillGray(0)
            text(c, X(x0 + 61), Y(y0 + 53) + 2, "FF", 7, anchor="c")
            text(c, X(x0 + 61), Y(y0 + 53) - 8, n, 7.5, True, "c")
    for v in (0, 106, 212, 318, 424, 530):
        c.line(X(-22) - 5, Y(v), X(-22), Y(v)); text(c, X(-22) - 8, Y(v) - 3, str(v), 7.5, anchor="r")
    for v in (0, 400, 800, 1200, 1600):
        c.line(X(v), Y(-6) - 5, X(v), Y(-6)); text(c, X(v), Y(-6) - 14, str(v), 7.5, anchor="c")
    text(c, X(805), Y(-6) - 30, "1655 lambda = 148.95 um", 10, True, "c")
    c.saveState(); c.translate(X(1633) + 16, Y(273)); c.rotate(90)
    text(c, 0, 0, "559 lambda = 50.31 um", 10, True, "c"); c.restoreState()
    y = 100
    for s_ in [
        "5 rows, 106 lambda each, neighbouring rows share rails. 26 flip-flops (dff_tiny, 24-transistor static DFF, 123 lambda pitch) in the top two rows:",
        "8 input registers + clear, 8 acc, 8 max, 1 zero. Logic blocks are single-strip CMOS cells (shared diffusion, metal1 tracks, metal2 straps).",
        "Data flow: input FFs -> adder (+acc) -> acc clear -> acc FFs;  input FFs -> subtractor (in - max, sign D8) -> max select -> max FFs;  input FFs -> zero detect -> zero FF.",
        "Power: Vdd metal1 strap on the left edge, Gnd metal1 strap on the right edge (8 lambda); signals routed on metal4/metal5, clock on metal5/metal6 from the clock driver.",
    ]:
        text(c, 36, y, s_, 8.5); y -= 13


def main(sheet, out):
    buf = io.BytesIO()
    c = canvas.Canvas(buf, pagesize=landscape(letter))
    for f in (page_clock, page_pad, page_floor):
        f(c); c.showPage()
    c.save(); buf.seek(0)
    w = PdfWriter()
    for p in PdfReader(buf).pages:
        w.add_page(p)
    for p in PdfReader(sheet).pages:
        w.add_page(p)
    with open(out, "wb") as fh:
        w.write(fh)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
