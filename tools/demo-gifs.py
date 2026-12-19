# --short renders the three README examples. The default renders two longer character demos: each character says hello in its speech card, is asked how many tasks there are
# today and answers with a short list, dances, looks Saturn up and shows its photo (spoken and in its card), then is
# asked to draw an XOR diagram on the screen: it runs there and draws it line by line with its pencil, then runs back;
# last it plays hide and seek: it hides behind a window, a little of it showing, and is found by a click on that part.
# The creature is drawn by the app's own player (tools/demo-frames.mjs); the cards and the marks are drawn here in
# the app's style (a rounded card in SF Rounded; screen marks as red rounded strokes). The photo is NASA's Cassini
# view of Saturn (public domain, tools/demo-saturn.png), as look_up shows it from Wikipedia.
# python3 tools/demo-gifs.py [folder]   (default docs/; needs Pillow) — writes demo-octopus.gif and demo-alpaca.gif.
import argparse, math, subprocess, tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description="Render Buddy examples with the character player and sample data.")
parser.add_argument("folder", nargs="?", type=Path, default=ROOT / "docs")
parser.add_argument("--short", action="store_true", help="Render the three individual README examples")
args = parser.parse_args()
OUT = args.folder
OUT.mkdir(parents=True, exist_ok=True)
FONT = "/System/Library/Fonts/SFNSRounded.ttf"
BG, INK, SOFT, EDGE, MARK = (238, 238, 238), (34, 34, 38), (120, 120, 128), (214, 214, 220), (229, 72, 77)
W, TOP, SCALE, FPS = 560, 190, 6, 15     # the canvas, the room above the creature, pixels per grid unit, frames a second
HOME = 40                                # where the creature stands (its picture's left edge)
SATURN = Image.open(ROOT / "tools/demo-saturn.png").convert("RGB")

HELLO = ("card", ["Hi, I'm Buddy!"], [])
TASKS_Q = ("asked", "How many tasks do I have today?")
TASKS_A = ("card", ["You have 3 tasks today:"], [("box", "Design review · 11:00"), ("box", "Send the invoice"), ("box", "Call the bank")])
LOOK_Q = ("asked", "What does Saturn look like?")
LOOK_A = ("picture", "Saturn", "Sixth planet from the Sun, ringed with ice", "Photo and summary: Wikipedia")
XOR_Q = ("asked", "Draw me an XOR diagram on the screen")
GAME_Q = ("asked", "Let's play hide and seek!")
COUNT = ("card", ["Close your eyes and count to ten!"], [])
FOUND = ("card", ["You found me! Again?"], [])

# scene, seconds, what shows above it, how it moves: None stays, "go" runs to the drawing, "draw" draws, "back" runs home,
# "hide" runs behind the window, "hidden" waits there while the pointer looks for it, "found" comes out and home
def show(head, top, pen):
    return {"head": head, "top": top, "pen": pen, "scenes": [
        ("appearing", 2, None), ("talking", 3, HELLO), ("listening", 2.5, TASKS_Q), ("thinking", 1.2, TASKS_Q), ("talking", 4.5, TASKS_A),
        ("dancing", 3, None), ("listening", 2.5, LOOK_Q), ("searching", 2, LOOK_Q), ("talking", 5, LOOK_A),
        ("listening", 2.5, XOR_Q), ("thinking", 1, XOR_Q),
        ("running", 1.2, None, "go"), ("penning", 7, None, "draw"), ("running", 1.2, None, "back"), ("celebrating", 2.2, None),
        ("listening", 2, GAME_Q), ("talking", 2.8, COUNT), ("running", 1.4, None, "hide"), ("idle", 3.5, None, "hidden"),
        ("running", 1.2, None, "found"), ("celebrating", 3, FOUND)]}
# pen: where the pencil's point is in the penning picture (pixels), so its point is on the line being drawn
SHOWS = {"octopus": show(8, -0.5, (148, 86)), "alpaca": show(11.5, -6, (134, 63))}
WINDOW = (360, 46, W - 10, TOP + 22 * SCALE)       # the window it hides behind
HIDE = (WINDOW[0] - 104, TOP)                     # behind its left edge, a little of it showing

def font(size, bold=False):
    f = ImageFont.truetype(FONT, size)
    try: f.set_variation_by_axes([700 if bold else 400])
    except Exception: pass
    return f

def bubble(draw, head_x, bottom, width, height, tick):
    x0 = max(8, min(W - 8 - width, head_x - width * 0.55)); y1 = bottom; y0 = y1 - height
    draw.rounded_rectangle([x0 + 1, y0 + 2, x0 + width + 1, y1 + 2], 18, fill=(222, 222, 226))          # a soft shadow
    draw.rounded_rectangle([x0, y0, x0 + width, y1], 18, fill=(255, 255, 255), outline=EDGE)
    draw.polygon([(head_x - 9, y1 - 1), (head_x + 9, y1 - 1), (head_x + 2, y1 + 12)], fill=(255, 255, 255))
    draw.line([(head_x - 9, y1), (head_x + 2, y1 + 12), (head_x + 9, y1)], fill=EDGE)
    sx, sy = x0 + width - 34, y0 + 14                                                          # it says it aloud too
    draw.polygon([(sx, sy + 4), (sx + 4, sy + 4), (sx + 9, sy), (sx + 9, sy + 14), (sx + 4, sy + 10), (sx, sy + 10)], fill=SOFT)
    for w in range(1 + tick // 4 % 3): draw.arc([sx + 6 - 4 * w, sy + 1 - 4 * w, sx + 16 + 4 * w, sy + 13 + 4 * w], -50, 50, fill=SOFT, width=2)
    return x0, y0

def card(draw, head_x, bottom, lines, rows, tick):
    title, body = font(16, True), font(14)
    width = max([draw.textlength(t, font=title) for t in lines] + [draw.textlength(r, font=body) + 22 for _, r in rows]) + 60
    x0, y = bubble(draw, head_x, bottom, width, 16 + 22 * len(lines) + 22 * len(rows) + 12, tick); y += 12
    for t in lines: draw.text((x0 + 16, y), t, font=title, fill=INK); y += 22
    for kind, r in rows:
        if kind == "box": draw.rounded_rectangle([x0 + 16, y + 4, x0 + 27, y + 15], 3, outline=SOFT, width=2)
        draw.text((x0 + 36, y), r, font=body, fill=INK); y += 22

def picture(canvas, draw, head_x, bottom, title, caption, note, tick):
    width = 272; pw = width - 32; ph = round(SATURN.height * pw / SATURN.width)
    x0, y = bubble(draw, head_x, bottom, width, 14 + 22 + ph + 8 + 20 + 18 + 10, tick); y += 12
    draw.text((x0 + 16, y), title, font=font(16, True), fill=INK); y += 24
    photo = SATURN.resize((pw, ph), Image.LANCZOS); mask = Image.new("L", photo.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, pw - 1, ph - 1], 10, fill=255)
    canvas.paste(photo, (round(x0 + 16), round(y)), mask); y += ph + 6
    draw.text((x0 + 16, y), caption, font=font(13), fill=SOFT); y += 20
    draw.text((x0 + 16, y), note, font=font(11), fill=SOFT)

def window(draw):
    x0, y0, x1, y1 = WINDOW
    draw.rounded_rectangle([x0 + 2, y0 + 3, x1 + 2, y1 + 12], 12, fill=(218, 218, 222))                 # a shadow
    draw.rounded_rectangle([x0, y0, x1, y1 + 10], 12, fill=(255, 255, 255), outline=EDGE)
    draw.rectangle([x0 + 1, y0 + 28, x1 - 1, y0 + 28], fill=EDGE)
    for n, c in enumerate([(255, 95, 87), (254, 188, 46), (40, 200, 64)]): draw.ellipse([x0 + 12 + 18 * n, y0 + 9, x0 + 23 + 18 * n, y0 + 20], fill=c)
    draw.text((x0 + 76, y0 + 7), "Notes", font=font(13, True), fill=SOFT)
    for n, w in enumerate([150, 120, 160, 90, 140, 110, 150, 70]): draw.rounded_rectangle([x0 + 18, y0 + 46 + 22 * n, x0 + 18 + w, y0 + 54 + 22 * n], 4, fill=(232, 232, 236))

def pointer(draw, p, clicked):
    x, y = p
    if clicked: draw.ellipse([x - 14, y - 14, x + 14, y + 14], outline=(0, 122, 255), width=3)          # the click
    arrow = [(0, 0), (0, 20), (5, 15), (9, 24), (12, 23), (8, 14), (15, 14)]
    draw.polygon([(x + a, y + b) for a, b in arrow], fill=(0, 0, 0), outline=(255, 255, 255))

def asked(draw, text):
    f = font(14); width = draw.textlength(text, font=f) + 44
    x1 = W - 12; x0 = x1 - width; y0 = 14
    draw.rounded_rectangle([x0, y0, x1, y0 + 30], 15, fill=(0, 122, 255))                              # the user's words
    draw.ellipse([x0 + 12, y0 + 10, x0 + 22, y0 + 20], fill=(255, 255, 255))                         # a microphone dot
    draw.text((x0 + 30, y0 + 6), text, font=f, fill=(255, 255, 255))

# The XOR gate as the strokes the assistant would draw (inputs, the gate's curves, its output), then its labels.
def curve(a, c, b, n=16): return [((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * c[0] + t * t * b[0], (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * c[1] + t * t * b[1]) for t in (i / n for i in range(n + 1))]
GX, GY = W - 185, TOP - 70
STROKES = [
    [(GX - 40, GY + 24), (GX + 17, GY + 24)], [(GX - 40, GY + 66), (GX + 17, GY + 66)],          # inputs A and B
    curve((GX, GY), (GX + 22, GY + 45), (GX, GY + 90)),                                         # the extra curve that makes it XOR
    curve((GX + 12, GY), (GX + 34, GY + 45), (GX + 12, GY + 90)),                               # the gate's back
    curve((GX + 12, GY), (GX + 82, GY), (GX + 120, GY + 45)), curve((GX + 12, GY + 90), (GX + 82, GY + 90), (GX + 120, GY + 45)),
    [(GX + 120, GY + 45), (GX + 165, GY + 45)],                                                 # the output
]
LABELS = [((GX - 62, GY + 12), "A"), ((GX - 62, GY + 54), "B"), ((GX + 128, GY + 14), "A ⊕ B"), ((GX + 4, GY + 100), "1 when A ≠ B")]
LENGTH = sum(sum(math.dist(s[i], s[i + 1]) for i in range(len(s) - 1)) for s in STROKES)
GAP = 40                                   # the pencil's way from one stroke or label to the next, in drawn pixels
WAY = LENGTH + GAP * (len(STROKES) - 1) + GAP * len(LABELS)

def toward(a, b, k): return (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k)

# The marks drawn so far, `share` of the way through; returns where the pencil's point is now.
def drawing(draw, share):
    left, tip = share * WAY, STROKES[0][0]
    for n, s in enumerate(STROKES):
        if n:
            if left < GAP: return toward(tip, s[0], left / GAP)
            left -= GAP
        for i in range(len(s) - 1):
            seg = math.dist(s[i], s[i + 1]); tip = toward(s[i], s[i + 1], min(1, left / seg))
            draw.line([s[i], tip], fill=MARK, width=5)
            for p in (s[i], tip): draw.ellipse([p[0] - 2.5, p[1] - 2.5, p[0] + 2.5, p[1] + 2.5], fill=MARK)   # round caps
            left -= seg
            if left <= 0: return tip
    f = font(18, True)
    for (x, y), text in LABELS:
        box = draw.textbbox((x, y), text, font=f); spot = (box[0], (box[1] + box[3]) / 2)
        if left < GAP: return toward(tip, spot, left / GAP)
        left -= GAP
        draw.rounded_rectangle([box[0] - 5, box[1] - 3, box[2] + 5, box[3] + 3], 6, fill=(250, 250, 250))
        draw.text((x, y), text, font=f, fill=MARK); tip = (box[2], spot[1])
    return tip

def make(character, plan, name=None):
    scenes, pen = plan["scenes"], plan["pen"]
    home = (HOME, TOP)
    start = (STROKES[0][0][0] - pen[0], STROKES[0][0][1] - pen[1])                   # its pencil on the first line
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["node", str(ROOT / "tools/demo-frames.mjs"), tmp, character]
                       + [f"{s[0]}:{s[1]}" + {"go": ":1", "back": ":-1", "hide": ":1", "found": ":-1"}.get(s[3] if len(s) > 3 else None, "") for s in scenes], check=True)
        files = sorted(Path(tmp).glob("*.png"))
        counts = {}
        for f in files: counts[int(f.name[:2])] = counts.get(int(f.name[:2]), 0) + 1
        frames, durations, last, drawn, at, ended, game = [], [], None, False, home, start, False
        bottom = TOP + (plan["top"] + 11) * SCALE - 18                                             # the tail ends just over its head
        for file in files:
            n, i = int(file.name[:2]), int(file.name[3:7]); s = scenes[n]; k = i / max(1, counts[n] - 1)
            above, move = s[2], s[3] if len(s) > 3 else None
            canvas = Image.new("RGB", (W, TOP + 22 * SCALE), BG)
            draw = ImageDraw.Draw(canvas)
            if above == GAME_Q: game, drawn = True, False                                            # a window comes to the front: the marks go
            if move == "draw" or drawn:                                                            # the marks stay on the screen
                tip = drawing(draw, min(1, k / 0.92) if move == "draw" else 1); drawn = True
                if move == "draw": at = ended = (tip[0] - pen[0], tip[1] - pen[1])
            if move == "go": at = toward(home, start, k)
            if move == "back": at = toward(ended, home, k)
            if move == "hide": at = toward(home, HIDE, k)
            if move == "hidden": at = HIDE
            if move == "found": at = toward(HIDE, home, k)
            if move is None: at = home
            creature = Image.open(file).convert("RGB"); mask = Image.eval(creature.convert("L"), lambda v: 0 if v == 238 else 255)
            canvas.paste(creature, (round(at[0]), round(at[1])), mask)
            if game: window(draw)
            if move == "hidden":                                                                    # the seeker's pointer finds the part that shows
                spot = (HIDE[0] + 70, HIDE[1] + 72)
                pointer(draw, toward((WINDOW[0] + 120, 120), spot, min(1, k / 0.8) ** 0.7), k > 0.85)
            head_x = home[0] + (plan["head"] + 8) * SCALE
            if above and above[0] == "card": card(draw, head_x, bottom, above[1], above[2], i)
            if above and above[0] == "picture": picture(canvas, draw, head_x, bottom, *above[1:], i)
            if above and above[0] == "asked": asked(draw, above[1])
            if last is not None and canvas.tobytes() == last: durations[-1] += 1000 / FPS; continue
            last = canvas.tobytes(); frames.append(canvas); durations.append(1000 / FPS)
    paletted = [f.quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE) for f in frames]
    out = OUT / f"demo-{name or character}.gif"
    paletted[0].save(out, save_all=True, append_images=paletted[1:], duration=[round(d) for d in durations], loop=0, optimize=True, disposal=1)
    print(out, len(frames), "pictures")

if args.short:
    def clip(name, character, scenes):
        make(character, {**SHOWS[character], "scenes": scenes}, name)

    clip("briefing", "alpaca", [
        ("talking", 2.6, ("card", ["You have 3 open stickers.", "One is due today."], [])),
        ("listening", 1.7, ("asked", "Which one?")),
        ("thinking", 0.5, None),
        ("talking", 2.5, ("card", ["“Send the invoice” is due today."], [])),
    ])
    clip("draw", "octopus", [
        ("listening", 1.6, ("asked", "Draw an XOR gate.")),
        ("running", 0.9, None, "go"), ("penning", 5, None, "draw"),
        ("running", 0.8, None, "back"), ("celebrating", 1.3, None),
    ])
    clip("hide", "alpaca", [
        ("listening", 1.6, GAME_Q), ("running", 1.1, None, "hide"),
        ("idle", 2.4, None, "hidden"), ("running", 1.1, None, "found"),
        ("celebrating", 1.7, FOUND),
    ])
else:
    for character, plan in SHOWS.items(): make(character, plan)
