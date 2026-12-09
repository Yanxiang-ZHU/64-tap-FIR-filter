#!/usr/bin/env python3
"""Generate the Report #1 figures as editable .drawio sources.

Style: monochrome scientific, Times New Roman, white fills, no gradients, no
shadows, English labels only -- the figures drop straight into an IEEE
two-column paper.  Everything is hand-placed on a 10 px grid.

Run:  python3 scripts/make_figures.py
Out:  report1/figures/src/*.drawio
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "report1", "figures", "src")

INK = "#1a1a1a"
GREY = "#6b6b6b"
FILL = "#ffffff"
FILL_MEM = "#eef1f5"
FILL_DAT = "#fafafa"
FILL_CTL = "#ffffff"
FILL_HL = "#dfe6ee"

FONT = "fontFamily=Times New Roman;"


def st(fill=FILL, dashed=0, bold=0, fs=11, stroke=INK, align="center"):
    s = ("html=1;whiteSpace=wrap;rounded=0;strokeWidth=1;strokeColor=%s;"
         % stroke + FONT + "fontSize=%d;align=%s;verticalAlign=middle;" % (fs, align))
    s += "fillColor=%s;" % fill
    if dashed:
        s += "dashed=1;"
    if bold:
        s += "fontStyle=1;"
    return s


def esc(s):
    """XML-escape a label, then re-introduce drawio's line-break entity.

    The labels carry inline HTML (<sub>, <i>, <b>) which drawio renders when
    html=1, so the angle brackets must be entity-encoded or the XML parser
    silently drops every following cell.
    """
    s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return s.replace("\n", "&#xa;")


class Diagram:
    def __init__(self, name, w, h):
        self.name = name
        self.w, self.h = w, h
        self.cells = []
        self.n = 2

    def _id(self):
        i = "c%d" % self.n
        self.n += 1
        return i

    def box(self, x, y, w, h, label, style=None):
        cid = self._id()
        style = style or st()
        self.cells.append(
            '<mxCell id="%s" value="%s" style="%s" vertex="1" parent="1">'
            '<mxGeometry x="%d" y="%d" width="%d" height="%d" as="geometry"/>'
            '</mxCell>' % (cid, esc(label), style, x, y, w, h))
        return cid

    def text(self, x, y, w, h, label, fs=10, align="left", italic=0, bold=0):
        s = ("text;html=1;strokeColor=none;fillColor=none;align=%s;"
             "verticalAlign=middle;%sfontSize=%d;" % (align, FONT, fs))
        if italic:
            s += "fontStyle=2;"
        if bold:
            s += "fontStyle=1;"
        return self.box(x, y, w, h, label, s)

    def _edge(self, style, label, cell_src=None, cell_tgt=None, pts=None,
              geo_src=None, geo_tgt=None):
        cid = self._id()
        geo = '<mxGeometry relative="1" as="geometry">'
        if pts:
            geo += '<Array as="points">' + "".join(
                '<mxPoint x="%d" y="%d"/>' % p for p in pts) + '</Array>'
        geo += '</mxGeometry>'
        if cell_src:
            return self.box_edge(cid, style, label, cell_src, cell_tgt, geo)
        attrs = ""
        if geo_src:
            attrs += '<mxPoint x="%d" y="%d" as="sourcePoint"/>' % geo_src
        if geo_tgt:
            attrs += '<mxPoint x="%d" y="%d" as="targetPoint"/>' % geo_tgt
        self.cells.append(
            '<mxCell id="%s" value="%s" style="%s" edge="1" parent="1">'
            '%s</mxCell>' % (cid, esc(label), style,
                             geo.replace('<mxGeometry relative="1" as="geometry">',
                                         '<mxGeometry relative="1" as="geometry">' + attrs)))
        return cid

    def box_edge(self, cid, style, label, src, tgt, geo):
        self.cells.append(
            '<mxCell id="%s" value="%s" style="%s" edge="1" parent="1" '
            'source="%s" target="%s">%s</mxCell>'
            % (cid, esc(label), style, src, tgt, geo))
        return cid

    def line(self, x1, y1, x2, y2, label="", pts=None, dashed=0, arrow="block",
             fs=9, loff=(4, -14)):
        s = ("edgeStyle=orthogonalEdgeStyle;rounded=0;orthogonalLoop=1;"
             "jettySize=auto;html=1;strokeColor=%s;strokeWidth=1;"
             "labelBackgroundColor=#ffffff;"
             % INK + FONT + "fontSize=%d;" % fs)
        s += ("endArrow=none;" if arrow == "none" else
              "endArrow=open;endFill=0;endSize=6;" if arrow == "open" else
              "endArrow=block;endFill=1;endSize=6;")
        if dashed:
            s += "dashed=1;"
        cid = self._id()
        geo = '<mxGeometry relative="1" as="geometry">'
        geo += '<mxPoint x="%d" y="%d" as="sourcePoint"/>' % (x1, y1)
        geo += '<mxPoint x="%d" y="%d" as="targetPoint"/>' % (x2, y2)
        if pts:
            geo += '<Array as="points">' + "".join(
                '<mxPoint x="%d" y="%d"/>' % p for p in pts) + '</Array>'
        geo += '</mxGeometry>'
        self.cells.append(
            '<mxCell id="%s" value="%s" style="%s" edge="1" parent="1">%s'
            '</mxCell>' % (cid, esc(label), s, geo))
        return cid

    def dump(self):
        body = "".join(self.cells)
        return ('<?xml version="1.0" encoding="UTF-8"?>\n'
                '<mxfile host="drawio" version="26.0.0">\n'
                '  <diagram name="%s">\n'
                '    <mxGraphModel dx="1400" dy="900" grid="0" gridSize="10" '
                'guides="1" page="1" pageWidth="%d" pageHeight="%d" '
                'background="#ffffff">\n'
                '      <root>\n'
                '        <mxCell id="0"/>\n'
                '        <mxCell id="1" parent="0"/>\n'
                '        %s\n'
                '      </root>\n'
                '    </mxGraphModel>\n'
                '  </diagram>\n'
                '</mxfile>\n' % (self.name, self.w + 60, self.h + 60, body))


# ===========================================================================
# Figure 1 -- datapath block diagram
#
#   Drawn at final print size: 700 px == 7.0 in at 96 dpi, i.e. a two-column
#   figure.  Keeping the drawing at this size means a 9 pt label stays 9 pt
#   after \includegraphics[width=\textwidth].
# ===========================================================================
def fig_block():
    d = Diagram("dut-block", 700, 330)

    FS = 8
    # ---- clock-domain divider: it passes through the FIFO, which is the only
    # ---- block that genuinely spans both domains
    d.line(88, 36, 88, 254, dashed=1, arrow="none")
    d.text(36, 4, 50, 12, "clk1", fs=8, italic=1)
    d.text(92, 4, 50, 12, "clk2", fs=8, italic=1)
    d.text(22, 20, 132, 14, "FIFO 16 \u00d7 8", fs=7.5, align="center")

    # ---- row of blocks ----------------------------------------------------
    d.box(44, 40, 44, 64, "wr\nclk1", st(FILL_MEM, fs=FS))
    d.box(88, 40, 44, 64, "rd\nclk2", st(FILL_MEM, fs=FS))
    d.box(148, 40, 60, 64, "Prefetch\n1 \u00d7 16", st(FILL_CTL, fs=FS))
    d.box(224, 34, 76, 72, "Window\n8 \u00d7 8 \u00d7 16", st(FILL_MEM, fs=FS))
    d.box(316, 34, 64, 72, "MAC \u00d7 8\nQ2.18", st(FILL_DAT, fs=FS))
    d.box(386, 38, 10, 64, "", st(fill=INK, stroke=INK))     # pipeline register
    d.box(402, 34, 50, 72, "\u03a3 tree", st(FILL_DAT, fs=FS))
    d.box(462, 58, 22, 22, "\u03a3", st(FILL_DAT, fs=9))
    d.box(494, 34, 50, 72, "ACC\n32 b", st(FILL_DAT, fs=FS))
    d.box(558, 34, 52, 72, "Round\n+ sat", st(FILL_DAT, fs=FS))

    # coefficient memory sits under the multipliers: it feeds MAC, not Window
    d.box(316, 140, 76, 50, "CMEM\n8 \u00d7 8 \u00d7 16", st(FILL_MEM, fs=FS))

    d.box(388, 216, 84, 44, "FSM\nK = 8", st(FILL_CTL, fs=FS))

    d.text(626, 64, 58, 12, "dout", fs=FS)
    d.text(626, 82, 66, 12, "dout_valid", fs=7, italic=1)

    # ---- datapath ---------------------------------------------------------
    d.line(40, 54, 44, 54)                       # din
    d.line(40, 88, 44, 88)                       # din_valid
    d.line(132, 72, 148, 72)                     # FIFO -> prefetch
    # prefetch -> window, over the top so the left channel stays free
    d.line(178, 40, 178, 18, arrow="none")
    d.line(178, 18, 240, 18, arrow="none")
    d.line(240, 18, 240, 34)
    d.line(300, 70, 316, 70)                     # window -> MAC
    d.line(354, 140, 354, 106)                   # CMEM -> MAC
    d.line(380, 70, 386, 70)
    d.line(396, 70, 402, 70)
    d.line(452, 70, 462, 70)                     # tree -> sum
    d.line(484, 70, 494, 70)                     # sum -> ACC
    d.line(544, 70, 558, 70)                     # ACC -> round
    d.line(610, 70, 626, 70)                     # round -> dout
    d.line(610, 88, 626, 88)                     # round -> dout_valid
    # THE feedback path: ACC output is one of the two inputs of the summing node
    d.line(519, 34, 519, 16, arrow="none")
    d.line(519, 16, 473, 16, arrow="none")
    d.line(473, 16, 473, 58)

    # ---- coefficient write port: external, enters CMEM from the right ------
    d.line(452, 152, 392, 152)
    d.text(398, 160, 112, 24,
           "cin / caddr / cload\n<i>sampled on clk2</i>",
           fs=7, align="left")

    # ---- control rail ------------------------------------------------------
    d.line(240, 208, 584, 208, arrow="none")
    d.line(430, 216, 430, 208, arrow="none")
    d.text(526, 190, 44, 11, "control", fs=7, italic=1)
    d.line(240, 208, 240, 106)                   # gidx / we / rot into Window
    d.text(186, 150, 52, 12, "gidx, we, rot", fs=6.5, align="right")
    d.line(340, 208, 340, 190)                   # gidx into CMEM
    d.text(300, 192, 34, 11, "gidx", fs=7, italic=1)
    d.line(519, 208, 519, 106, label="start / last", fs=7, loff=(2, -13))
    d.line(584, 208, 584, 106, label="emit", fs=7, loff=(-26, -13))
    # the prefetched-sample flag is what S0 tests, not the FIFO empty flag
    d.line(178, 104, 178, 236, arrow="none", dashed=1)
    d.line(178, 236, 388, 236, label="hold_v", fs=7, dashed=1, loff=(80, -13))

    # ---- in-figure notes ---------------------------------------------------
    d.box(16, 268, 336, 54,
          "<b>ALU is two stages</b> &mdash; the filled bar is the register "
          "boundary<br>"
          "stage 1 &nbsp;multiply 16\u00d716, round Q2.30 \u2192 Q2.18, latch<br>"
          "stage 2 &nbsp;3-level \u03a3 tree, \u03a3, ACC, round \u2192 Q7.9",
          "rounded=0;dashed=1;whiteSpace=wrap;html=1;strokeWidth=1;"
          "strokeColor=%s;fillColor=none;%sfontSize=7.5;align=left;"
          "verticalAlign=top;spacingLeft=6;spacingTop=3;" % (GREY, FONT))

    d.box(368, 268, 316, 54,
          "<b>ACC is controlled, not free running</b><br>"
          "start = 1 &nbsp;ACC = \u03a3 of G<sub>0</sub> &nbsp;(loaded, not added)<br>"
          "last = 1 &nbsp;ACC = ACC + \u03a3 of G<sub>7</sub>, emit, then clear",
          "rounded=0;dashed=1;whiteSpace=wrap;html=1;strokeWidth=1;"
          "strokeColor=%s;fillColor=none;%sfontSize=7.5;align=left;"
          "verticalAlign=top;spacingLeft=6;spacingTop=3;" % (GREY, FONT))

    d.text(2, 44, 38, 12, "din", fs=7, italic=1)
    d.text(2, 94, 38, 12, "din_valid", fs=7, italic=1)
    return d


# ===========================================================================
# Figure 2 -- ASM chart  (two-column figure, 672 px == 7.0 in)
#
#   Notation rules that are load-bearing:
#   * "=" is assignment, never "<-": the chart is read as a register-transfer
#     specification, so the operator should look like one.
#   * actions inside a state box are Moore outputs, asserted on EVERY cycle the
#     state is active.  S0 is also the wait state, so the accept actions go in a
#     conditional output box (rounded) on the "sample ready" branch.
#   * there is no preload state: cin / caddr / cload are DUT inputs.
#   * the output word is not a state output: the ALU is two-stage and free
#     running, so it completes G7 during S0 and emits y from its own flag.
#
#   All explanatory text lives in labelled panels INSIDE the drawing.
# ===========================================================================
def fig_asm():
    d = Diagram("asm-chart", 672, 308)

    H = 46
    Y = 64                                   # centre row for the flow

    d.box(24, Y, 80, H, "<b>IDLE</b>", st(fill=FILL, fs=10))
    d.box(128, Y, 84, H, "<b>S<sub>0</sub></b>", st(fill=FILL, fs=10))

    d.box(236, Y - 8, 104, 62, "sample<br>ready ?",
          "rhombus;whiteSpace=wrap;html=1;fillColor=%s;strokeColor=%s;"
          "strokeWidth=1;%sfontSize=9;" % (FILL, INK, FONT))

    # conditional output box (rounded): fires only on the "ready" branch
    d.box(364, Y - 10, 136, 66,
          "<b>ACCEPT</b><br>we = 1, rot = rot − 1<br>"
          "gidx = 0, start = 1<br><i>issue G<sub>0</sub></i>",
          "rounded=1;arcSize=16;whiteSpace=wrap;html=1;strokeWidth=1;"
          "strokeColor=%s;fillColor=%s;%sfontSize=9;verticalAlign=middle;"
          % (INK, FILL_MEM, FONT))

    d.box(524, Y - 6, 118, 58,
          "<b>S<sub>j</sub>, j = 1 … 7</b><br>gidx = j<br><i>issue G<sub>j</sub></i>",
          st(fill=FILL, fs=9))

    d.box(546, Y + 84, 92, 56, "j = 7 ?",
          "rhombus;whiteSpace=wrap;html=1;fillColor=%s;strokeColor=%s;"
          "strokeWidth=1;%sfontSize=9;" % (FILL, INK, FONT))

    # ---- flow ------------------------------------------------------------
    d.line(104, Y + H // 2, 128, Y + H // 2)
    d.line(212, Y + H // 2, 236, Y + H // 2)
    d.line(340, Y + H // 2, 364, Y + H // 2, label="yes", loff=(4, -12))
    d.line(500, Y + H // 2, 524, Y + H // 2)
    d.line(583, Y + 52, 583, Y + 84)

    # d1 "no" -> up and back into S0
    d.line(288, Y - 8, 170, Y, pts=[(288, 26), (170, 26)],
           label="no", loff=(-16, -12))

    # d2 "no" -> right, up, back into Sj
    d.line(638, Y + 112, 642, Y + 23,
           pts=[(656, Y + 112), (656, Y + 23)],
           label="no", loff=(6, -12))

    # d2 "yes" -> from the bottom vertex, down, left, back into S0
    d.line(592, Y + 140, 170, Y + H,
           pts=[(592, 210), (170, 210)],
           label="yes", loff=(-30, 6))

    # ---- panel: ALU pipeline ---------------------------------------------
    d.box(24, 222, 322, 82,
          "<b>ALU</b> — two-stage, runs independently of the FSM<br>"
          "group j issued in cycle j, accumulated in cycle j+1<br>"
          "R = Σ<sub>p</sub> x<sub>p</sub>·c<sub>p</sub> for G<sub>0</sub>,   "
          "R = R + Σ<sub>p</sub> x<sub>p</sub>·c<sub>p</sub> after<br>"
          "G<sub>7</sub> lands during S<sub>0</sub> of the next sample, even "
          "if that S<sub>0</sub> stalls:<br>"
          "dout = sat(round(R<sub>final</sub>)),  dout_valid = 1",
          "rounded=0;dashed=1;whiteSpace=wrap;html=1;strokeWidth=1;"
          "strokeColor=%s;fillColor=%s;%sfontSize=8;align=left;"
          "verticalAlign=top;spacingLeft=6;spacingTop=2;" % (GREY, "none", FONT))

    # ---- panel: CMEM -----------------------------------------------------
    d.box(364, 222, 284, 82,
          "<b>CMEM</b> — external write port, not an FSM state<br>"
          "C[caddr] = cin   when cload<br>"
          "64 writes complete before streaming starts<br>"
          "prefetched sample: <i>hold_v</i> is what S<sub>0</sub> tests,<br>"
          "not the raw FIFO empty flag",
          "rounded=0;dashed=1;whiteSpace=wrap;html=1;strokeWidth=1;"
          "strokeColor=%s;fillColor=%s;%sfontSize=8;align=left;"
          "verticalAlign=top;spacingLeft=6;spacingTop=2;" % (GREY, "none", FONT))
    return d


# ===========================================================================
# Figure 3 -- tap to bank / entry mapping (single column, 3.4 in)
# ===========================================================================
def fig_map():
    d = Diagram("tap-map", 336, 300)

    CW, CH = 32, 26
    X0, Y0 = 62, 44

    for j in range(8):
        d.text(X0 + j * CW, Y0 - 22, CW, 14, "%d" % j, fs=7, align="center")
    d.text(X0 - 60, Y0 - 22, 56, 14, "j  =", fs=7, align="right", italic=1)

    for p in range(8):
        d.text(X0 - 40, Y0 + p * CH, 36, CH, "b%d" % p, fs=7, align="right")
        for j in range(8):
            hl = (p == 0)
            d.box(X0 + j * CW, Y0 + p * CH, CW, CH, "%d" % (p + 8 * j),
                  st(FILL_HL if hl else FILL, fs=8, bold=1 if hl else 0))

    d.text(X0 - 40, Y0 + 8 * CH + 6, 200, 14,
           "bank (tap group p)", fs=7, align="left", italic=1)
    d.text(X0 - 62, Y0 + 8 * CH + 24, 300, 40,
           "cell = tap index i = p + 8j.\nAt step j every bank reads only\n"
           "its own entry j, so one read\nport per bank is enough.",
           fs=7, align="left")
    return d


def main():
    os.makedirs(SRC, exist_ok=True)
    for fn in (fig_block, fig_asm, fig_map):
        d = fn()
        path = os.path.join(SRC, d.name + ".drawio")
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(d.dump())
        print("wrote", path)


if __name__ == "__main__":
    main()
