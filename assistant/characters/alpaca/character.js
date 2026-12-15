// The alpaca as a drawing script: how it looks and what it can do. Every animation of it is made by posing it
// through the controls below; it always draws itself in crisp grid rectangles and never turns or stretches.
// The look is design 2, "White, flat" (experiments/llama/samples.html): a white fleece body seen from the side with a
// hair-thin grey contour, a grey shade on its far side, a hood of fleece round a tan face, two small ears, a tail tuft and two tan feet.
// Grid: x 0..15 across the creature (it faces right; facing -1 mirrors it), the ground at y 9; its head reaches up
// to y -7, higher than the others. Nothing of it is drawn below the ground.
// A costume's colour (the coat control): "#rrggbb" for the fleece, a darker one for its shade and its thin contour; face and feet stay.
const coatOf = v => (typeof v === "string" && /^#[0-9a-fA-F]{6}$/.test(v) ? v : null);
const darker = (hex, f) => "#" + [1, 3, 5].map(i => Math.min(255, Math.round(parseInt(hex.slice(i, i + 2), 16) * f)).toString(16).padStart(2, "0")).join("");
const OWN_WOOL = "#ffffff", OWN_SHADE = "#d9d6d0", FACE = "#d8b48c", FEET = "#d8b48c", LID = "#b08a62", DARK = "#1f1714", TONGUE = "#E06B6B";
const GROUND = 9, SPAN = 15, DEEP = 17, EDGE = 1 / 9;   // 15 wide and 16 tall: sunk all the way is 17 units down; the contour is one screen pixel wide
const EYES = [10.4, 12.6], EY = -2.8;                  // the left edge of each eye, and their top
const RING = [[0, 0], [0.4, 0], [0.8, 0], [0.8, 0.4], [0.8, 0.8], [0.4, 0.8], [0, 0.8], [0, 0.4]];
const CROSS = [[0, 0], [0.8, 0], [0.4, 0.4], [0, 0.8], [0.8, 0.8]];
const rnd = v => Math.sign(v) * Math.round(Math.abs(v));
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
character = {
  name: "Alpaca",
  about: "A small white alpaca seen from the side: a fluffy fleece body, a hood of wool round a tan face, two small ears and two dark eyes. Calm and unhurried, with a quiet stubborn streak.",
  controls: `A white alpaca seen from the side, facing right: a round fleece body on two tan feet, a tall hood of fleece (head and neck in one) at the front with a tan face in it, two small ears on top and a tuft of a tail at the back. It has no arms: it does things with its head and neck, and carries things in its mouth. It is tall: its ears reach y -7, its face is at about x 9.6 to 14, y -3.8 to 0.2. Every control may be left out; it then takes its resting value.

BODY
- coat (rest its own white): a colour "#rrggbb" for its fleece, with its shade and its hair-thin contour a little darker, for a costume (a red Santa coat, a green elf); its face and feet stay as they are.
- facing 1 or -1 (rest 1): 1 faces right, -1 faces left (the whole alpaca mirrored, its head at the left). Legs "walk" face dir by themselves.
- hop 0..3 (rest 0): units the whole alpaca is up off the ground. With legs "stand" any hop > 0 lifts the feet with it (as legs "jump").
- bob 0..1 (rest 0): units the body and head rise while the feet stay planted, the legs stretching (talking, dancing, running).
- drop 0..1.8 (rest 0): units the body and head sink; the feet get shorter; at 1.8 it lies on the ground.
- sway -1..1 (rest 0): units the body and head move sideways; standing feet stay where they are.
- sink 0..1 (rest 0): sunk into the ground: everything moves down round(sink * 17) whole units and is cut at the ground line (y 9). 0 is fully out, 1 is gone.

HEAD AND NECK (what it has instead of arms)
- neck -1.5..2 (rest 0): its head on its neck: below 0 it stretches up tall (-1.5 highest: alert, proud, looking far), above 0 it bows down (1 a nod, 2 nose low over something in front of it: reading, grazing, a laptop); bowing, the head also comes forward 0.6 of a unit for each unit down.
- ears (rest "up"): "up" two small ears; "perk" taller, pricked (listening, surprise); "down" flat out to the sides (sad, tired, sorry, asleep). Up, each ear on its own slow clock now and then turns back for a moment and comes up again, by itself.
- tail 0..1 (rest 0): the tuft at its back lifts (1 high: joy, play); every eight seconds or so it gives a slow, lazy swish by itself.
- chew (rest false): true chews slowly, the jaw going side to side twice a second, as alpacas do at rest; with any mouth set it does not chew.

LEGS
- legs (rest "stand"):
  "stand": on its two feet;
  "walk" (or "run"): trotting steps, one foot up while the other is down, changing nine times a second; the raised foot steps toward dir, and it faces dir;
  "jump": feet tucked a little in the air, lifted with hop; how far they tuck is hop / jumpTop;
  "cheer": the jump for joy: feet kick out front and back in turns;
  "sit": lying down with its legs folded under (use with drop 1.8), the two front hooves peeking out in front, one lifting in turn (see kick);
  "none": no legs at all (it floats on something the scene draws).
- dir -1..1 (rest 1), for "walk": -1 trotting left, 1 right, 0 on the spot.
- jumpTop (rest 1), for "jump" and "cheer": the hop at which the feet are fully tucked.
- kick (rest: by itself, changing 2.5 times a second), for "sit": 0 lifts the back hoof, 1 the front; "none" keeps both down.
- legMotion: taken and ignored (its feet have no life of their own).
- leftArm, rightArm, hold, holdLeft, holdRight, reach: taken and ignored (it has no arms; it holds things in its mouth, or a scene stands them on the ground in front of it).

FACE
- eyes (rest "open"):
  "open": looking along look; blinks by itself (see blink, blinkStyle);
  "left", "right", "up", "down": open eyes turned that way, blinking with blinkStyle "top";
  "alert": tall listening eyes (they do not blink); "closed" (also "sleeping"): two shut lines; "yawning": shut lines a little higher;
  "happy": little arches; "wide": big round eyes; "startled": wide in shock, a little wider still; "wink": the back eye shut, the front one open;
  "sad": drooping eyes under brows raised in the middle; "squint"; "cross" (also "error"): two x eyes;
  "dizzy": eyes going round and round, the two turning opposite ways, by themselves; "tired": heavy half-shut eyes under tan lids, blinking;
  "gaze": eyes looking up high at the sky, turned across by look's first number, blinking.
- look [dx, dy] (rest [0, 0]): turns open, alert and gaze eyes on the screen, dx -0.9..0.9 across (-1 left, whichever way it faces), dy -1..0.9 down.
- watch [x, y] (rest none): eyes "open" turned toward that grid point; a blink then follows the look (blinkStyle "follow").
- blink (rest: by itself, 0.15 s every 4.5 s): true shuts open, gaze and tired eyes now; false keeps them open.
- blinkStyle (rest "rest"): where an "open" eye shuts: "rest" low in the eye, "follow" low and moved with the look, "top" at the top of the looking eye.
- mouth (rest "none"): "smile", "grin" (a wide one), "open", "o", "frown", "gasp" (a shocked open mouth), "yawn" (a wide yawn, see yawn). The mouth is small, low on the face.
- yawn 0..1 (rest 0.5): how far through the yawn, for mouth "yawn": the mouth opens to its widest at 0.5, showing the tongue, and closes again.

draw returns, all where they are drawn now: top {x, y} (the middle of the top of its head, between the ears, where a hat sits), mouth {x, y} (where it holds a thing: a pencil, a flower, a cup's handle), chin {x, y} (under the face, where a held thing hangs), eyes {x, y} (between its eyes, for glasses), nape {x, y} (the back of its head), back {x, y} (the middle of the top of its back, where something can sit or ride), tail {x, y} (the tip of its tuft), front {x, y} (on the ground just in front of its nose, where a thing it works on stands). With facing -1 all of them are mirrored.

HOW IT DOES THINGS
- Greets: perks its ears and nods (neck 1, then 0), tail up.
- Holds a thing up: carries it in its mouth (at mouth), neck -1 to lift it.
- Works on a thing beside it: the thing stands on the ground at front; it bows its head over it (neck 1.5 to 2) and nods to work.
- Rests: lies down (legs "sit", drop 1.8), chewing, ears down to sleep.
- Shows joy: hops with legs "cheer", tail up, ears perked, happy eyes.
- Travels: trots (legs "walk") with a small bob, facing where it goes.`,
  draw(d, t, c) {
    c = c || {};
    const coat = coatOf(c.coat), WOOL = coat ?? OWN_WOOL, SHADE = coat ? darker(coat, 0.85) : OWN_SHADE, LINE = darker(WOOL, 0.72);
    if (c.sink) d.shadow(1 - Math.min(1, c.sink));
    let legs = c.legs ?? "stand";
    if (legs === "run") legs = "walk";
    const hop = c.hop ?? 0, bob = c.bob ?? 0, drop = c.drop ?? 0, sway = c.sway ?? 0, lift = hop + bob - drop;
    const dir = c.dir ?? 1, facing = legs === "walk" && dir !== 0 ? Math.sign(dir) : c.facing === -1 ? -1 : 1;
    const shift = rnd(clamp(c.sink ?? 0, 0, 1) * DEEP);
    const hy = clamp(c.neck ?? 0, -1.5, 2), fwd = rnd(Math.max(0, hy) * 6) / 10;   // the head's own offset: down, and forward as it bows
    const mx = (x, w) => (facing < 0 ? SPAN - x - w : x);   // mirrored when it faces left
    const put = (x, y, w, h, col) => { x = mx(x, w); y += shift; if (y + h > GROUND + 1e-9) h = GROUND - y; if (w > 0 && h > 1e-9) d.px(x, y, w, h, col); };
    const px = (x, y, w, h, col) => put(x + facing * sway, y - lift, w, h, col);     // body and head: sway and lift
    const hx = (x, y, w, h, col) => px(x + fwd, y + hy, w, h, col);                   // the head: with the neck too
    const fx = (x, y, w, h, col) => put(x, y, w, h, col);                             // feet on the ground: they do not sway
    const at = (x, y, head) => { x += head ? fwd : 0; return { x: (facing < 0 ? SPAN - x : x) + sway, y: y - lift + shift + (head ? hy : 0) }; };

    // feet: two tan blocks, under the back and the front
    const jumpTop = c.jumpTop ?? 1;
    if (legs === "stand" && hop > 0) legs = "jump";
    if (legs === "stand") for (const x of [3, 9]) { const top = 7.4 - Math.max(0, bob) + Math.max(0, drop); fx(x + facing * 0, top, 2, Math.max(0.3, GROUND - top), FEET); }
    else if (legs === "walk") [3, 9].forEach((x, i) => {
      const up = (Math.trunc(t * 9) + i) % 2 === 0, top = 7.4 - Math.max(0, bob);
      fx(x + (up ? 0.6 * Math.abs(dir) : 0), top, 2, up ? 1.1 + Math.max(0, bob) : GROUND - top, FEET);
    });
    else if (legs === "jump" || legs === "cheer") {
      const air = Math.min(1, hop / jumpTop), out = legs === "cheer" ? (Math.trunc(t * 8) % 2 === 0 ? 0.8 : 0.3) * air : 0;
      [3, 9].forEach((x, i) => fx(x + (i === 0 ? -out : out), 7.4 - hop, 2, Math.max(0.8, 1.6 - 0.6 * air), FEET));
    }

    // the tail tuft at the back: lifted by tail, and now and then a slow swish of its own, in steps of 0.3 s
    const swish = [0.2, 0.4, 0.6, 0.4, 0.6, 0.4, 0.2], si = Math.trunc(((t + 3.1) % 8.3) / 0.3);
    const tl = clamp(c.tail ?? 0, 0, 1) * 1.2 + (si < swish.length ? swish[si] : 0), tb = si < swish.length && si % 2 === 1 ? 0.2 : 0;
    // the fleece: a hair-thin grey contour round it first, so it never melts into a white screen, then the wool
    const fleece = [[px, -tb, 1.6 - tl, 1.6, 2.2], [px, 0.6 - tb, 1 - tl, 0.8, 0.8],                       // the tail tuft
      [px, 2, 2, 9, 1], [px, 1, 3, 12, 4], [px, 2, 7, 10, 0.6],                                            // the body, rounded at its corners
      [hx, 8, -5, 7, 8 - hy], [hx, 8.6, -5.8, 5.8, 0.8]];                                                  // the hood: head and neck in one; its foot stays on the body (y 3)
    // ears: up, an ear now and then turns back and comes up again: half way for 0.4 s, back for a second, half way again
    const ears = c.ears ?? "up", turn = (p, start, out) => { const a = (t + start) % p; return a < 0.4 || (a >= 1.4 && a < 1.8) ? out * 0.5 : a < 1.4 ? out : 0; };
    if (ears === "perk") fleece.push([hx, 8.6, -7.6, 1.2, 1.8], [hx, 13.2, -7.6, 1.2, 1.8]);
    else if (ears === "down") fleece.push([hx, 7.0, -5.0, 1.4, 0.7], [hx, 14.6, -5.0, 1.4, 0.7]);
    else {
      const back = turn(9.7, 5.2, 1), front = turn(7.3, 1.0, 1);
      fleece.push([hx, 8.6 - 0.3 * back, -7 + 0.3 * back, 1.2, 1.2 - 0.3 * back], [hx, 13.2 + 0.3 * front, -7 + 0.3 * front, 1.2, 1.2 - 0.3 * front]);
    }
    for (const [f, x, y, w, h] of fleece) f(x - EDGE, y - EDGE, w + 2 * EDGE, h + 2 * EDGE, LINE);
    for (const [f, x, y, w, h] of fleece) f(x, y, w, h, WOOL);
    px(11, 5.8, 2, 1.2, SHADE); px(3, 6.6, 8.5, 0.6, SHADE); hx(13.6, -2, 1.4, 5 - hy, SHADE);
    // the face
    hx(9.6, -3.8, 4.4, 4, FACE);

    // eyes
    const E = (x, y, w, h) => hx(x, y, w, h, DARK);
    let eyes = c.eyes ?? "open", look = c.look ?? [0, 0], style = c.blinkStyle ?? "rest";
    const mid = at(11.95, -2.15, true);
    if (c.watch) { look = [clamp((c.watch[0] - mid.x) / 8, -0.8, 0.8), clamp((c.watch[1] - mid.y) / 5, -1, 0.9)]; style = c.blinkStyle ?? "follow"; eyes = "open"; }
    const turned = { left: [-0.7, 0], right: [0.7, 0], up: [0, -0.8], down: [0, 0.8] };
    if (turned[eyes]) { look = turned[eyes]; eyes = "open"; style = c.blinkStyle ?? "top"; }
    if (eyes === "error") eyes = "cross";
    if (eyes === "sleeping") eyes = "closed";
    const shut = c.blink ?? ((t % 4.5) + 4.5) % 4.5 < 0.15;
    const dx = rnd(clamp(look[0] ?? 0, -0.9, 0.9) * facing * 4) / 10, dy = rnd(clamp(look[1] ?? 0, -1, 0.9) * 4) / 10;   // on its small face, up to 0.4 a way
    if (eyes === "dizzy") EYES.forEach((x, i) => {
      const turn = Math.trunc(t * 12) * (i === 0 ? 1 : -1);
      for (let k = 0; k < 6; k++) { const p = RING[((turn + k) % 8 + 8) % 8]; E(x - 0.15 + p[0], -2.75 + p[1], 0.4, 0.4); }
    });
    else EYES.forEach((x, i) => {
      switch (eyes) {
        case "closed": E(x - 0.15, -1.9, 1.2, 0.35); break;
        case "yawning": E(x - 0.15, -2.2, 1.2, 0.35); break;
        case "happy": E(x - 0.2, -2.0, 0.4, 0.45); E(x + 0.25, -2.4, 0.4, 0.45); E(x + 0.7, -2.0, 0.4, 0.45); break;
        case "wide": E(x - 0.1, -3.2, 1.1, 1.8); break;
        case "startled": E(x - 0.2, -3.4, 1.3, 2.0); break;
        case "wink": if (i === 0) E(x - 0.15, -1.9, 1.2, 0.35); else E(x, EY, 0.9, 1.3); break;
        case "sad": { const inner = i === 0 ? 1 : -1; E(x, -2.4, 0.9, 0.9); E(x + 0.25 + 0.35 * inner, -3.55, 0.45, 0.3); E(x + 0.25 - 0.15 * inner, -3.25, 0.45, 0.3); break; }
        case "squint": E(x - 0.1, -2.2, 1.1, 0.45); break;
        case "cross": for (const [a, b] of CROSS) E(x - 0.15 + a, -2.75 + b, 0.4, 0.4); break;
        case "alert": E(x + dx, -3.3, 0.9, 1.9); break;
        case "tired": E(x, shut ? -1.8 : -2.1, 0.9, shut ? 0.3 : 0.6); hx(x - 0.15, -2.55, 1.2, 0.45, LID); break;
        case "gaze": E(x + dx, shut ? -3.1 : -3.5, 0.9, shut ? 0.3 : 1.1); break;
        default: {
          const y = !shut ? EY + dy : style === "follow" ? -1.85 + dy : style === "top" ? EY + dy : -1.85;
          E(x + dx, y, 0.9, shut ? 0.35 : 1.3);
        }
      }
    });
    // mouth: small and low on the face
    const m = c.mouth ?? "none";
    if (m === "smile") { E(11.0, -0.95, 0.4, 0.4); E(11.4, -0.6, 1.0, 0.4); E(12.4, -0.95, 0.4, 0.4); }
    else if (m === "grin") { E(10.7, -1.0, 0.4, 0.4); E(11.1, -0.65, 1.6, 0.5); E(12.7, -1.0, 0.4, 0.4); }
    else if (m === "open") E(11.3, -1.15, 1.0, 1.0);
    else if (m === "o") E(11.5, -0.95, 0.6, 0.6);
    else if (m === "frown") { E(11.0, -0.5, 0.4, 0.4); E(11.4, -0.85, 1.0, 0.4); E(12.4, -0.5, 0.4, 0.4); }
    else if (m === "gasp") E(11.4, -1.05, 0.8, 0.8);
    else if (m === "yawn") {
      const open = Math.max(0.3, Math.sin(clamp(c.yawn ?? 0.5, 0, 1) * Math.PI) * 1.5);
      E(11.2, -1.3, 1.2, open);
      if (open > 1.1) hx(11.45, -1.3 + open - 0.45, 0.7, 0.4, TONGUE);
    }
    else if (c.chew) { const side = Math.trunc(t * 4) % 2 === 0 ? 0 : 0.3; E(11.3 + side, -0.6, 0.8, 0.3); }

    // seated: lying with its legs folded under, the two front hooves peeking out in front, one lifting in turn
    if (legs === "sit") {
      const k = c.kick === "none" ? -1 : c.kick ?? Math.trunc(t * 2.5) % 2;
      [11.6, 13.2].forEach((x, i) => put(x + facing * sway, 8.2 - (k === i ? 0.5 : 0), 1.6, 0.8, FEET));
    }

    return {
      top: at(11.5, -5.8, true), mouth: at(11.8, -0.7, true), chin: at(11.8, 0.2, true), eyes: mid, nape: at(8, -3, true),
      back: at(6.5, 2, false), tail: at(0.8, 1 - tl, false), front: { x: (facing < 0 ? SPAN - 16 : 16) + sway, y: GROUND }
    };
  }
};
