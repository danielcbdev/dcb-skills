#!/usr/bin/env python3
"""Draw the animated images of README.md and README.pt-BR.md.

Usage: python3 docs/assets/readme/build.py [OUTPUT_DIR]

Developer tool only: no skill uses it. Standard library, no network. It writes one SVG per image,
language and theme (map-en-light.svg, ...) next to this file, or in OUTPUT_DIR. The ticket has its
own paper, so one file (ticket-en.svg) serves both themes. The images hold
no script and no external file, because GitHub shows them through <img>.

Each image is complete without motion: a reader who asks for reduced motion, or a viewer that
does not animate SVG, sees the finished drawing.
"""
import math
import os
import sys
from html import escape

SANS = "'Helvetica Neue',Helvetica,Arial,'Liberation Sans',sans-serif"
MONO = "ui-monospace,SFMono-Regular,Menlo,Consolas,'Liberation Mono',monospace"

THEMES = {
    "light": dict(ink="#12171f", soft="#566170", paper="#ffffff", unit="#0a5bd3", open="#e39a00",
                  trunk="#aab3bf"),
    "dark": dict(ink="#eef2f7", soft="#9aa6b5", paper="#0d1117", unit="#4c9bff", open="#ffc23d",
                 trunk="#56616f"),
}

TEXT = {
    "en": dict(
        map_title="Map of the eight dcb-skills, drawn as two transit lines",
        map_desc="The unit line leaves develop at dcb-ai-setup, stops at dcb-decide, dcb-handoff, "
                 "dcb-resume and dcb-ship, and returns to develop after your approval. The open line "
                 "has dcb-architect, dcb-learn and dcb-creative-web and works in any project.",
        tag1="Agent skills for Claude Code, Codex and Cursor.",
        tag2="Work that can be saved, resumed and approved.",
        setup="set up once", decide="keep the reason", handoff="save the session",
        resume="pick it up again", ship="verify, then ask", session="new session, any agent",
        approve="you approve", open1="Any project,", open2="no setup",
        architect="design a system", learn="understand the code", web="build a website",
        board_title="The status board of a project, changing over two days",
        board_desc="One unit of work goes from in-progress to awaiting-approval to done while the "
                   "person decides, stops for the day, continues, ships and approves.",
        cols=("BRANCH", "STATE", "NEXT STEP"),
        clocks=("MON 14:10", "MON 17:52", "TUE 09:04", "TUE 11:30", "TUE 11:38"),
        steps=("choose the retry limit", "test the third failure", "test the third failure",
               "owner approval", "-"),
        other=("write the spec", "-"),
        say="You say",
        says=("Stop after three retries.", "I\u2019m done for today.", "Continue.", "Ship it.",
              "Approved, merge it."),
        does=("records the decision and its reason", "commits the work with its next step",
              "checks the record against Git", "runs the checks, then waits for you",
              "merges the unit into develop"),
        ticket_title="A setup proposal that is written only after you say apply",
        ticket_desc="The proposal lists the files. The word apply is stamped on it, and only then "
                    "each file is marked as written, on its own branch.",
        proposal="Proposal", before="Nothing written yet", after="Written on its own branch",
        reply="Your reply", stamp="apply",
    ),
    "pt-BR": dict(
        map_title="Mapa das oito dcb-skills, desenhado como duas linhas de metrô",
        map_desc="A linha da unidade sai da develop em dcb-ai-setup, para em dcb-decide, dcb-handoff, "
                 "dcb-resume e dcb-ship, e volta para a develop depois da sua aprovação. A linha "
                 "aberta tem dcb-architect, dcb-learn e dcb-creative-web e serve a qualquer projeto.",
        tag1="Skills de agente para Claude Code, Codex e Cursor.",
        tag2="Trabalho que dá para salvar, retomar e aprovar.",
        setup="configure uma vez", decide="guarda o motivo", handoff="salva a sessão",
        resume="retoma o trabalho", ship="confere e espera", session="nova sessão, qualquer agente",
        approve="você aprova", open1="Todo projeto,", open2="sem setup",
        architect="projeta um sistema", learn="entende o código", web="cria um site",
        board_title="O painel de um projeto, mudando ao longo de dois dias",
        board_desc="Uma unidade de trabalho vai de in-progress para awaiting-approval e done enquanto "
                   "a pessoa decide, encerra o dia, continua, entrega e aprova.",
        cols=("BRANCH", "ESTADO", "PRÓXIMO PASSO"),
        clocks=("SEG 14:10", "SEG 17:52", "TER 09:04", "TER 11:30", "TER 11:38"),
        steps=("definir as tentativas", "testar a 3ª falha", "testar a 3ª falha",
               "aprovação do dono", "-"),
        other=("escrever a spec", "-"),
        say="Você diz",
        says=("Pare depois de três tentativas.", "Por hoje é só.", "Continue.", "Pode entregar.",
              "Aprovado, faça o merge."),
        does=("registra a decisão e o motivo", "faz commit com o próximo passo",
              "confere o registro com o Git", "roda as verificações e espera você",
              "faz o merge da unidade na develop"),
        ticket_title="Uma proposta de setup que só é gravada depois que você responde aplicar",
        ticket_desc="A proposta lista os arquivos. A palavra aplicar é carimbada nela, e só então cada "
                    "arquivo é marcado como gravado, em uma branch própria.",
        proposal="Proposta", before="Nada gravado ainda", after="Gravado em branch própria",
        reply="Sua resposta", stamp="aplicar",
    ),
}


def text(x, y, body, size, fill, **attrs):
    extra = "".join(' %s="%s"' % (k.rstrip("_").replace("_", "-"), v) for k, v in attrs.items())
    return '<text x="%g" y="%g" font-size="%g" fill="%s"%s>%s</text>' % (
        x, y, size, fill, extra, escape(body, quote=False))


def document(w, h, title, desc, css, body):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" '
        'role="img" aria-labelledby="t d" font-family="%s">\n'
        '<title id="t">%s</title>\n<desc id="d">%s</desc>\n<style>\n%s\n'
        '@media (prefers-reduced-motion:reduce){*{animation:none!important}.moving{display:none}}\n'
        '</style>\n%s\n</svg>\n'
    ) % (w, h, w, h, SANS, escape(title), escape(desc), css.strip(), "\n".join(body))


# Map ------------------------------------------------------------------------------------------

class Route:
    """A path of straight lines and rounded corners whose positions are known by length."""

    def __init__(self, points, radius=26):
        self.d = "M%g %g" % points[0]
        self.samples = [points[0]]
        for a, b, c in zip(points, points[1:], points[2:]):
            p = self._towards(b, a, radius)
            q = self._towards(b, c, radius)
            self.d += " L%.1f %.1f Q%g %g %.1f %.1f" % (p + b + q)
            for n in range(25):
                t = n / 24
                self.samples.append(tuple(
                    (1 - t) ** 2 * p[k] + 2 * t * (1 - t) * b[k] + t * t * q[k] for k in (0, 1)))
        self.d += " L%g %g" % points[-1]
        self.samples.append(points[-1])
        self.length = sum(math.dist(a, b) for a, b in zip(self.samples, self.samples[1:]))

    @staticmethod
    def _towards(a, b, r):
        k = r / math.dist(a, b)
        return (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k)

    def at_x(self, x):
        """Fraction of the length at which the route, which only goes right, reaches x."""
        done = 0
        for a, b in zip(self.samples, self.samples[1:]):
            step = math.dist(a, b)
            if a[0] <= x <= b[0] and b[0] > a[0]:
                return (done + step * (x - a[0]) / (b[0] - a[0])) / self.length
            done += step
        raise ValueError("x=%g is not on the route" % x)


def train(route, seconds, seen, plan, fill, window, stroke):
    """seen: (from, to) in 0..1. plan: (moment, x); two moments with the same x are a stop."""
    plan = [(0, plan[0][1])] + plan + [(1, plan[-1][1])]
    times = ";".join("%g" % t for t, _ in plan)
    points = ";".join("%.4f" % route.at_x(x) for _, x in plan)
    eases = ";".join("0 0 1 1" if a[1] == b[1] else ".45 0 .3 1" for a, b in zip(plan, plan[1:]))
    windows = "".join('<rect x="%g" y="-4" width="8" height="8" rx="1.5" fill="%s"/>' % (x, window)
                      for x in (-16, -4, 8))
    return (
        '<g class="moving" opacity="0"><rect x="-24" y="-11" width="48" height="22" rx="9" fill="%s" '
        'stroke="%s" stroke-width="3"/>%s'
        '<animateMotion dur="%gs" repeatCount="indefinite" rotate="auto" calcMode="spline" '
        'keyTimes="%s" keyPoints="%s" keySplines="%s" path="%s"/>'
        '<animate attributeName="opacity" dur="%gs" repeatCount="indefinite" values="0;0;1;1;0;0" '
        'keyTimes="0;%g;%g;%g;%g;1"/></g>'
    ) % (fill, stroke, windows, seconds, times, points, eases, route.d, seconds,
         seen[0], seen[0] + .015, seen[1] - .015, seen[1])


def draw_map(s, c):
    loop = 18
    top, trunk, low = 304, 414, 534
    stops = [("dcb-decide", 325, "decide", .17), ("dcb-handoff", 475, "handoff", .30),
             ("dcb-resume", 625, "resume", .48), ("dcb-ship", 775, "ship", .62)]
    unit = Route([(88, trunk), (150, trunk), (258, top), (828, top), (928, trunk), (976, trunk)])
    free = Route([(178, low), (900, low)])

    css = """
.line{stroke-dasharray:1;animation:draw 1.8s cubic-bezier(.6,0,.2,1) backwards}
@keyframes draw{from{stroke-dashoffset:1}}
.stop{animation:rise .5s cubic-bezier(.2,.8,.2,1) backwards}
@keyframes rise{from{opacity:0;transform:translateY(10px)}}
.ring{opacity:0;transform-box:fill-box;transform-origin:center;animation:ring %ds linear infinite}
@keyframes ring{0%%{opacity:.75;transform:scale(1)}7%%,100%%{opacity:0;transform:scale(2.7)}}
.red{animation:red %ds step-end infinite}
.green{opacity:.18;animation:green %ds step-end infinite}
@keyframes red{0%%{opacity:1}84%%{opacity:.18}98%%{opacity:1}}
@keyframes green{0%%{opacity:.18}84%%{opacity:1}98%%{opacity:.18}}
""" % (loop, loop, loop)

    out = [text(25, 104, "dcb-skills", 92, c["ink"], font_weight=700, letter_spacing=-4),
           text(30, 150, s["tag1"], 23, c["ink"]), text(30, 181, s["tag2"], 23, c["soft"])]

    def line(d, colour, delay):
        return ('<path class="line" pathLength="1" d="%s" fill="none" stroke="%s" stroke-width="12" '
                'stroke-linejoin="round" style="animation-delay:%gs"/>' % (d, colour, delay))

    def mark(x, y, ring=None):
        pulse = "" if ring is None else (
            '<circle class="ring" cx="%d" cy="%d" r="12" fill="none" stroke="%s" stroke-width="4" '
            'style="animation-delay:%.2fs"/>' % (x, y, c["ink"], ring))
        return pulse + '<circle cx="%d" cy="%d" r="11" fill="%s" stroke="%s" stroke-width="5"/>' % (
            x, y, c["paper"], c["ink"])

    def stop(x, y, name, note, delay, ring=None):
        return '<g class="stop" style="animation-delay:%gs">%s%s%s</g>' % (
            delay, mark(x, y, ring),
            text(x, y - 26, name, 21, c["ink"], font_weight=700, text_anchor="middle"),
            text(x, y + 38, note, 16, c["soft"], text_anchor="middle"))

    out.append(line("M30 %d H976" % trunk, c["trunk"], 0))
    out.append(line(unit.d, c["unit"], .3))
    out.append(line(free.d, c["open"], .7))

    # The night between two sessions.
    out.append('<path d="M550 %d V%d" stroke="%s" stroke-width="2" stroke-dasharray="2 7" '
               'stroke-linecap="round"/>' % (top - 58, top + 50, c["soft"]))
    out.append(text(550, top - 70, s["session"], 16, c["soft"], text_anchor="middle"))

    for i, (name, x, key, moment) in enumerate(stops):
        out.append(stop(x, top, name, s[key], .7 + i * .15, moment * loop))
    out.append('<g class="stop" style="animation-delay:.4s">%s%s%s</g>' % (
        mark(88, trunk, .3),
        text(30, trunk + 40, "dcb-ai-setup", 21, c["ink"], font_weight=700),
        text(30, trunk + 62, s["setup"], 16, c["soft"])))
    out.append(text(550, trunk + 32, "develop", 18, c["soft"], text_anchor="middle"))

    # The signal is red until the person approves.
    out.append('<g class="stop" style="animation-delay:1.5s">'
               '<path d="M928 314 V364" stroke="%s" stroke-width="4"/>'
               '<rect x="912" y="264" width="32" height="58" rx="10" fill="#1b222c"/>'
               '<circle class="red" cx="928" cy="280" r="8.5" fill="#ff5c4d"/>'
               '<circle class="green" cx="928" cy="305" r="8.5" fill="#3ecf7e"/>%s</g>' % (
                   c["soft"],
                   text(928, 248, s["approve"], 19, c["ink"], font_weight=700, text_anchor="middle")))

    out.append(text(30, low - 2, s["open1"], 18, c["ink"], font_weight=700))
    out.append(text(30, low + 20, s["open2"], 18, c["ink"], font_weight=700))
    for i, (name, x, key) in enumerate((("dcb-architect", 275, "architect"), ("dcb-learn", 525, "learn"),
                                        ("dcb-creative-web", 785, "web"))):
        out.append(stop(x, low, name, s[key], 1.1 + i * .15))

    # The first agent saves the session; another one, in a train of the opposite colour, goes on.
    out.append(train(unit, loop, (.01, .39),
                     [(.05, 88), (.17, 325), (.22, 325), (.30, 475)], c["ink"], c["paper"], c["ink"]))
    out.append(train(unit, loop, (.40, .98),
                     [(.42, 550), (.48, 625), (.54, 625), (.62, 775), (.67, 775), (.74, 872), (.85, 872),
                      (.94, 950)], c["paper"], c["ink"], c["ink"]))
    out.append(train(free, loop + 4, (.01, .97),
                     [(.04, 204), (.16, 275), (.24, 275), (.42, 525), (.50, 525), (.68, 785), (.76, 785),
                      (.88, 874)], c["ink"], c["paper"], c["ink"]))
    return document(1000, 588, s["map_title"], s["map_desc"], css, out)


# Board ----------------------------------------------------------------------------------------

def draw_board(s, c):
    phases, seconds = 5, 21
    share = 100 / phases
    cw, ch = 15, 28
    left, first_row, row_step = 42, 122, 46
    offsets, widths = (0, 20, 39), (18, 17, 22)
    amber, green, white, dim = "#ffc23d", "#3ecf7e", "#f3f5f8", "#a9b2bf"

    css = [".cell{font-family:%s;text-anchor:middle}" % MONO]
    for i in range(phases):
        a, b = i * share, (i + 1) * share
        gone, edge, full = "opacity:0;transform:scaleY(.05)", "opacity:1;transform:scaleY(.05)", \
            "opacity:1;transform:none"
        # A flap falls in one hundredth of the loop, about a fifth of a second.
        frames = [("0%%,%.2f%%" % (a - .01), gone)] if i else []
        frames += [("%.2f%%" % a, edge), ("%.2f%%,%.2f%%" % (a + 1, b - .6), full)]
        frames += [("%.2f%%" % (b - .01), edge), ("%.2f%%,100%%" % b, gone)] if b < 100 else [("100%", edge)]
        css.append("@keyframes p%d{%s}" % (i, "".join("%s{%s}" % f for f in frames)))
        css.append("@keyframes s%d{%s%.2f%%{opacity:0;transform:translateY(12px)}%.2f%%,%.2f%%"
                   "{opacity:1;transform:none}%.2f%%,100%%{opacity:0;transform:translateY(-8px)}}" % (
                       i, "0%," if i else "", a, a + 2.5, b - 1.5, b - .01))
        hidden = "opacity:0;" if i < phases - 1 else ""
        css.append(".p%d{%sanimation:p%d %ds linear infinite both}" % (i, hidden, i, seconds))
        css.append(".s%d{%sanimation:s%d %ds cubic-bezier(.2,.8,.2,1) infinite both}" % (i, hidden, i, seconds))

    out = ['<rect x="1" y="1" width="998" height="290" rx="18" fill="#12161c" stroke="#2c3440" '
           'stroke-width="2"/>',
           text(left, 54, "docs/ai/STATUS.md", 21, white, font_weight=700)]

    def cells(x, y, width, values, tones):
        """One row of flaps. values: one string, or one string per phase (then one tone each)."""
        rows = [values] if isinstance(values, str) else values
        for i in range(width):
            out.append('<rect x="%g" y="%g" width="%g" height="%d" rx="2" fill="#1f2630"/>' % (
                x + i * cw + .5, y, cw - 1, ch))
        out.append('<path d="M%g %g h%g" stroke="#12161c" stroke-width="1.5"/>' % (x, y + ch / 2, width * cw))
        for i in range(width):
            cx, cy = x + i * cw + cw / 2, y + ch / 2
            faces = [(r.ljust(width)[i], tones[p]) for p, r in enumerate(rows)]
            if len(set(faces)) == 1:
                faces = faces[:1]
            for p, (letter, tone) in enumerate(faces):
                if letter == " ":
                    continue
                flap = {} if len(faces) == 1 else dict(
                    style="transform-origin:%gpx %gpx;animation-delay:%dms" % (cx, cy, i * 22))
                out.append(text(cx, cy + 7, letter, 21, tone,
                                class_="cell" if len(faces) == 1 else "cell p%d" % p, **flap))

    clock = len(s["clocks"][0])
    cells(left + 61 * cw - clock * cw, 32, clock, s["clocks"], [white] * phases)
    for name, off in zip(s["cols"], offsets):
        out.append(text(left + off * cw, 107, name, 15, dim, letter_spacing=1))

    states = ("in-progress", "in-progress", "in-progress", "awaiting-approval", "done")
    for r, (branch, state, step, tones) in enumerate((
            ("feat/retry-upload", states, s["steps"], (white, white, white, amber, green)),
            ("feat/search-index", "planned", s["other"][0], (dim,)),
            ("fix/login-redirect", "done", s["other"][1], (dim,)))):
        y = first_row + r * row_step
        plain = [white if r == 0 else dim] * phases
        cells(left + offsets[0] * cw, y, widths[0], branch, plain)
        cells(left + offsets[1] * cw, y, widths[1], state, tones)
        cells(left + offsets[2] * cw, y, widths[2], step, plain)

    # What the person says, and which skill answers.
    skills = ("dcb-decide", "dcb-handoff", "dcb-resume", "dcb-ship", "dcb-ship")
    out.append(text(left, 332, s["say"], 17, c["soft"]))
    for i in range(phases):
        out.append('<g class="s%d">%s%s%s</g>' % (
            i, text(left, 366, "\u201c%s\u201d" % s["says"][i], 27, c["ink"], font_weight=700),
            text(560, 332, skills[i], 22, c["unit"], font_weight=700),
            text(560, 365, s["does"][i], 21, c["ink"])))
        bar = '<rect%s x="%d" y="392" width="32" height="5" rx="2.5" fill="%s"/>'
        out.append(bar % ("", left + i * 40, c["trunk"]))
        out.append(bar % (' class="s%d"' % i, left + i * 40, c["unit"]))
    return document(1000, 406, s["board_title"], s["board_desc"], "\n".join(css), out)


# Ticket ---------------------------------------------------------------------------------------

def draw_ticket(s, _):
    seconds = 11
    ink, paper, faint, red = "#17130a", "#ffc93f", "#6b5310", "#b81f14"
    files = ("AGENTS.md", "docs/ai/policy.conf", "docs/ai/STATUS.md", ".claude/settings.json",
             ".githooks/pre-commit")

    def pct(moment):
        return "%.2f%%" % (100 * moment / seconds)

    torn = "transform:translateX(16px) rotate(2.5deg)"
    css = [
        ".run{animation:%ds linear infinite both}" % seconds,
        ".before{opacity:0;animation-name:before}",
        "@keyframes before{0%%,%s{opacity:1}%s,100%%{opacity:0}}" % (pct(4.1), pct(4.3)),
        ".after{animation-name:after}",
        "@keyframes after{0%%,%s{opacity:0}%s,100%%{opacity:1}}" % (pct(4.3), pct(4.6)),
        ".stamp{animation-name:stamp;transform-origin:848px 154px}",
        "@keyframes stamp{0%%,%s{opacity:0;transform:scale(2.4)}%s{opacity:1;transform:scale(1.8);"
        "animation-timing-function:cubic-bezier(.7,0,1,1)}%s{opacity:1;transform:scale(.94)}"
        "%s,100%%{opacity:1;transform:none}}" % (pct(3.6), pct(3.75), pct(4.0), pct(4.2)),
        ".stub{animation-name:stub;transform-origin:720px 280px;%s}" % torn,
        "@keyframes stub{0%%,%s{transform:none}%s{transform:translateY(4px)}%s{transform:none;"
        "animation-timing-function:cubic-bezier(.3,0,.2,1)}%s,100%%{%s}}" % (
            pct(4.0), pct(4.08), pct(4.3), pct(5.0), torn),
        ".all{animation-name:all}",
        "@keyframes all{0%%{opacity:0;transform:translateY(16px);animation-timing-function:"
        "cubic-bezier(.2,.8,.2,1)}%s,%s{opacity:1;transform:none}100%%{opacity:0;transform:none}}"
        % (pct(.6), pct(10.6)),
    ]
    for i in range(len(files)):
        a, t = .8 + i * .4, 5.0 + i * .28
        css.append(".l%d{animation-name:l%d}@keyframes l%d{0%%,%s{clip-path:inset(0 100%% 0 0)}"
                   "%s,100%%{clip-path:inset(0 0 0 0)}}" % (i, i, i, pct(a), pct(a + .35)))
        css.append(".t%d{animation-name:t%d}@keyframes t%d{0%%,%s{stroke-dashoffset:1;opacity:0}"
                   "%s{opacity:1}%s,100%%{stroke-dashoffset:0;opacity:1}}" % (
                       i, i, i, pct(t), pct(t + .02), pct(t + .25)))

    out = ['<g class="run all">',
           '<path d="M44 20 H720 V280 H44 A14 14 0 0 1 30 266 V176 A26 26 0 0 0 30 124 V34 '
           'A14 14 0 0 1 44 20Z" fill="%s"/>' % paper,
           text(84, 66, s["proposal"], 30, ink, font_weight=700),
           text(690, 65, s["before"], 20, faint, text_anchor="end", class_="run before"),
           text(690, 65, s["after"], 20, ink, text_anchor="end", font_weight=700, class_="run after"),
           '<path d="M84 84 H690" stroke="%s" stroke-width="2"/>' % ink]
    for i, name in enumerate(files):
        y = 120 + i * 34
        out.append(text(122, y, name, 21, ink, font_family=MONO, class_="run l%d" % i))
        out.append('<rect x="85" y="%d" width="20" height="20" rx="4" fill="none" stroke="%s" '
                   'stroke-width="2"/>' % (y - 16, ink))
        out.append('<path class="run t%d" pathLength="1" stroke-dasharray="1" d="M89 %d l5 6 l13 -16" '
                   'fill="none" stroke="%s" stroke-width="4"/>' % (i, y - 7, ink))
    out += ['<g class="run stub">',
            '<path d="M720 20 H956 A14 14 0 0 1 970 34 V124 A26 26 0 0 0 970 176 V266 A14 14 0 0 1 '
            '956 280 H720Z" fill="%s"/>' % paper,
            '<path d="M720 28 V276" stroke="%s" stroke-width="3" stroke-dasharray="3 9" '
            'stroke-linecap="round"/>' % ink,
            text(838, 62, s["reply"], 20, faint, text_anchor="middle"),
            '<g transform="rotate(-9 838 154)"><g class="run stamp">'
            '<rect x="748" y="116" width="180" height="76" rx="10" fill="none" stroke="%s" '
            'stroke-width="6"/>%s</g></g>' % (red, text(
                838, 168, s["stamp"], 42, red, font_weight=700, text_anchor="middle")),
            '</g></g>']
    return document(1000, 304, s["ticket_title"], s["ticket_desc"], "\n".join(css), out)


def main():
    target = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    for name, draw in (("map", draw_map), ("board", draw_board), ("ticket", draw_ticket)):
        for lang, strings in TEXT.items():
            for theme, colours in THEMES.items():
                if name == "ticket":
                    if theme != "light":
                        continue
                    path = os.path.join(target, "ticket-%s.svg" % lang)
                else:
                    path = os.path.join(target, "%s-%s-%s.svg" % (name, lang, theme))
                with open(path, "w", encoding="utf-8", newline="\n") as f:
                    f.write(draw(strings, colours))


if __name__ == "__main__":
    main()
