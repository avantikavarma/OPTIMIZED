"""Write the measured results onto the EEC 116 Key Results Summary Sheet."""
import io
import sys
from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from pypdf import PdfReader, PdfWriter

pdfmetrics.registerFont(TTFont("Arial", "C:/Windows/Fonts/arial.ttf"))
src, out = sys.argv[1], sys.argv[2]
H = 792
A = [  # (x0, bottom of the answer line measured from page top, x1, text lines)
 (169, 168, 415, ["Works (26 rising-edge flip-flops: in, clear, acc, max, zero)"]),
 (174, 202, 420, ["Works (9-bit in \u2212 max with sign bit; unit test 71/71 vectors)"]),
 (174, 236, 420, ["Works (max select + clear; unit test 48/48 vectors)"]),
 (174, 270, 420, ["Works (unit test 31/31 vectors)"]),
 (174, 303, 420, ["Works (adder 66/66 + acc clear 40/40; all acc asserts pass)"]),
 (174, 337, 420, ["Works (all max asserts in tbtest.cmd pass)"]),
 (158, 371, 420, ["Works \u2014 tbtest.cmd: 0 failed asserts"]),
 (158, 405, 420, ["Works \u2014 tbtest.cmd: 0 failed asserts (at stepsize 3.94 ns)"]),
 (247, 475, 419, ["X = 1655 \u03bb, Y = 559 \u03bb, area = 925,145 \u03bb\u00b2",
                  "148.95 \u00b5m \u00d7 50.31 \u00b5m = 7,494 \u00b5m\u00b2"]),
 (174, 509, 420, ["3.94 ns  (3.93 ns gives pending events and failed asserts)"]),
 (136, 543, 420, ["1 / 3.94 ns \u2248 254 MHz"]),
 (216, 579, 420, ["7,494 \u00b5m\u00b2 \u00d7 3.94 ns \u2248 29,526 \u00b5m\u00b2\u00b7ns"]),
 (247, 637, 419, ["X = 35,304 \u03bb, Y = 17,602 \u03bb, area = 621,421,008 \u03bb\u00b2",
                  "3177.36 \u00b5m \u00d7 1584.18 \u00b5m = 5,033,510 \u00b5m\u00b2 (5.03 mm\u00b2)"]),
]
buf = io.BytesIO()
c = canvas.Canvas(buf, pagesize=(612, H))
c.setFillColorRGB(0.05, 0.15, 0.55)
for x0, bot, x1, lines in A:
    for i, t in enumerate(lines):
        size = 8.5
        while pdfmetrics.stringWidth(t, "Arial", size) > (x1 - x0 + 150) and size > 6:
            size -= 0.25
        c.setFont("Arial", size)
        c.drawString(x0 + 2, H - bot + 3 - i * 11, t)
c.save()
w = PdfWriter(clone_from=src)
w.pages[0].merge_page(PdfReader(io.BytesIO(buf.getvalue())).pages[0])
w.write(out)
print("wrote", out)
