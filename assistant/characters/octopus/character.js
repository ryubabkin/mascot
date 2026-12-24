// The octopus as a drawing script: how it looks and what it can do. Every animation of it is made by
// posing it through the controls below; it always draws itself in crisp grid rectangles and never turns
// or stretches. Ported from the app's own drawing (app/Character/Mascot.swift), so the look is the same.
// Grid: x 0..16 across the creature, y 0 at the top of its body, the ground at y 9; nothing of it is drawn below the ground.
// A costume's colour (the coat control, design A, 2026-12-10): "#rrggbb" for the body, a darker one for what hangs from it.
const coatOf = v => (typeof v === "string" && /^#[0-9a-fA-F]{6}$/.test(v) ? v : null);
const darker = (hex, f) => "#" + [1, 3, 5].map(i => Math.min(255, Math.round(parseInt(hex.slice(i, i + 2), 16) * f)).toString(16).padStart(2, "0")).join("");
const OWN_BODY = "#F07D6B", OWN_LIMB = "#BF5440", DARK = "#1f1714", SHADE = "#884a40", TONGUE = "#E06B6B";
const ROWS = [3.6, 5, 5.7, 6, 6, 6, 5.9], TOP = -1, LEGS = [2.8, 4.7, 6.6, 8.5, 10.4, 12.3], LEGTOP = 5.6, SHOULDER = 4.2, GROUND = 9;
const curlPeriod = [2.3, 2.9, 2.6, 3.1, 2.4, 2.8], twitchPeriod = [3.7, 5.3, 4.1, 6.2, 2.9, 4.9], twitchStart = [0.4, 2.1, 3.3, 1.2, 4.4, 0.8];
const rarePeriod = [7.3, 10.1, 5.9, 8.7, 11.3, 6.6], rareStart = [1.1, 4.7, 2.9, 0.3, 6.2, 3.8];
const RING = [[0, 0], [0.7, 0], [1.4, 0], [1.4, 0.7], [1.4, 1.4], [0.7, 1.4], [0, 1.4], [0, 0.7]];
const CROSS = [[0, 0], [1.4, 0], [0.7, 0.7], [0, 1.4], [1.4, 1.4]];
const rnd = v => Math.sign(v) * Math.round(Math.abs(v));                 // rounding half away from zero, as Swift does
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const pix = v => rnd(v / 0.1) * 0.1;
const twitchAt = (i, t) => (t + twitchStart[i % 6]) % twitchPeriod[i % 6] < 0.35 ? [-0.3, 0.3] : [0, 0];
// A standing leg's own life: [length change, outward foot change] for leg n (0..5, left to right) at time t.
function legOffset(kind, n, t) {
  const d = n, i = n % 6;
  switch (kind) {
    case "twitch": return twitchAt(n, t);
    case "wave": { const j = Math.trunc(t / 4) % 2 === 0 ? d : 5 - d, p = t % 4; return p >= 0.15 * j && p < 0.15 * j + 0.3 ? [-0.3, 0.2] : [0, 0]; }
    case "curl": return [0, pix(0.3 * Math.sin(2 * Math.PI * t / curlPeriod[i] + d * 1.7))];
    case "seaweed": return [0, pix(0.3 * Math.sin(2 * Math.PI * (t / 2.5 - d / 6)))];
    case "still": {
      if ((t + rareStart[i]) % rarePeriod[i] < 0.35) return [-0.3, 0.3];
      const p = t % 9; return p >= 0.15 * d && p < 0.15 * d + 0.3 ? [-0.2, 0.2] : [0, 0];
    }
    default: { const a = twitchAt(n, t * 0.6); return [a[0], a[1] + pix(0.2 * Math.sin(2 * Math.PI * t / curlPeriod[i] + d * 1.7))]; }   // curlTwitch
  }
}
character = {
  name: "Octopus",
  about: "A small coral octopus, quick and dry-witted, warm underneath.",
  controls: `It stands on six short tentacle legs and has two thin tentacle arms, one at each side. Every control may be left out; it then takes its resting value.

BODY
- coat (rest its own coral): a colour "#rrggbb" for its body, with its legs and arms a shade darker, for a costume (a red Santa coat, a green elf); its face stays as it is.
- hop 0..3 (rest 0): units the whole creature is up off the ground. With legs "stand" any hop > 0 makes the legs jump (as legs "jump").
- bob 0..1 (rest 0): units the body, arms and face rise while the legs stay planted (talking, dancing, running).
- drop 0..1.8 (rest 0): units the body, arms and face sink; standing legs get shorter to match.
- sway -1..1 (rest 0): units the body, arms, face (and seated legs) move sideways; standing legs stay where they are.
- sink 0..1 (rest 0): sunk into the ground: everything moves down round(sink * 11) whole units and is cut at the ground line (y 9). 0 is fully out, 1 is gone.

LEGS
- legs (rest "stand"):
  "stand": on all six legs, alive on their own (see legMotion);
  "walk" (or "run"): running steps, three legs up while three are down, changing nine times a second; the raised feet point toward dir;
  "jump": legs tucked a little in the air, lifted with hop; how far they tuck is hop / jumpTop;
  "cheer": the jump for joy: tucks more, feet spread wider and kick about;
  "sit": all six legs out in front, the outer ones farthest, kicking in turns (use with drop 1.8);
  "none": no legs at all (it floats on something the scene draws).
- legMotion (rest "curlTwitch"), for legs "stand": "twitch" (each leg on its own clock now and then lifts and curls), "wave" (every 4 s a ripple runs across, one way and then back), "curl" (tips drift in and out, never lifting), "seaweed" (a slow sway travelling along the legs), "still" (a rare single twitch and a gentle wave every 9 s), "curlTwitch" (curling tips with a rare twitch). All move in steps of a quarter second.
- dir -1..1 (rest 1), for "walk": -1 running left, 1 running right, 0 on the spot.
- jumpTop (rest 1), for "jump" and "cheer": the hop at which the legs are fully tucked (1 celebrating, 1.4 puddle, 0.9 jump rope).
- kick (rest: by itself, changing 2.5 times a second), for "sit": 0 lifts legs 1, 3, 5; 1 lifts legs 2, 4, 6; "none" keeps all down.

ARMS
- leftArm, rightArm (rest 3): the height of the hand: 0 raised highest, 4.5 hanging low (2.5..3 all hang as 3). With no hold or reach, the left tip is at x -0.1 and the right at x 16.1. With inward hold h and no reach, their centres are x 0.65+h and 15.35-h before sway. Use the returned points for contact. The arms cannot reach in front of the face or across the body, except with hold.
- hold 0, or 2 to 3.7 (rest 0): both arm tips curl inward under the body's front by that many units, to carry a thing held against the belly, drawn by the scene at about x 5 to 11, y 4.5 to 7 (3.3 a book, 3 a laptop, 3.2 knitting).
- holdLeft, holdRight (rest: hold): the same for one arm only (the coffee sip: rightArm 3.7, holdRight 3.7).
- reach 0..1 (rest 0): both arms stretch that far outward from the body (running: 0.9 and 0.2 in turn).

FACE
- eyes (rest "open"):
  "open": looking along look; blinks by itself (see blink, blinkStyle);
  "left", "right", "up", "down": open eyes turned that way (look ±0.7 across or ±0.8 up and down), blinking with blinkStyle "top";
  "alert": tall listening eyes (they do not blink); "closed" (also "sleeping"): two shut lines; "yawning": shut lines a little higher, squeezed;
  "happy": little arches; "wide": big round eyes; "startled": wide in shock, a little wider still; "wink": left shut, right open;
  "sad": drooping eyes under brows raised in the middle; "squint"; "cross" (also "error"): two x eyes;
  "dizzy": eyes going round and round, the two turning opposite ways, by themselves; "tired": heavy half-shut eyes under grey lids, blinking;
  "gaze": eyes looking up high at the sky, turned across by look's first number, blinking.
- look [dx, dy] (rest [0, 0]): turns open, alert and gaze eyes, dx -0.9..0.9 across, dy -1..0.9 down.
- watch [x, y] (rest none): eyes "open" turned toward that grid point (look = [(x - 8) / 8 within ±0.8, (y - 2) / 5 within -1..0.9]); a blink then follows the look (blinkStyle "follow").
- blink (rest: by itself, 0.15 s every 4.5 s): true shuts open, gaze and tired eyes now; false keeps them open.
- blinkStyle (rest "rest"): where an "open" eye shuts: "rest" low in the eye whatever the look (moods), "follow" low and moved with the look (watching), "top" at the top of the looking eye (expressions).
- mouth (rest "none"): "smile", "grin" (a wide one), "open", "o", "frown", "gasp" (a shocked open mouth), "yawn" (a wide yawn, see yawn).
- yawn 0..1 (rest 0.5): how far through the yawn, for mouth "yawn": the mouth opens to its widest at 0.5, showing the tongue, and closes again.

draw returns left and right {x, y} (the top middle of each arm tip, where a held thing sits), top {x, y} (the middle of the top of its head) and mouth {x, y}, all where they are drawn now.

MOODS (the creature's part). t time, a seconds since the mood began, p = a / the pastime's length, s = floor(t*3), SIT = drop 0.9 with legs "stand" while p < 0.08 or p > 0.92, otherwise drop 1.8 with legs "sit" (kick from a). Not named: rest values.
idle: rest.
sleeping: drop t%3 < 1.5 ? 0.25 : 0, leftArm 4, rightArm 4, eyes "closed", legMotion "curl".
listening: leftArm 2, rightArm 2, eyes "alert", legMotion "curl".
thinking: look [floor(s/3)%2==0 ? 0.5 : -0.5, -0.8], legMotion "twitch".
talking: bob s%2==0 ? 1/3 : 0, legMotion "seaweed".
asking: rightArm s%2==0 ? 0 : 1, legMotion "wave".
error: eyes "cross", legMotion "twitch".
working: leftArm s%2==0 ? 3 : 4, rightArm s%2==0 ? 4 : 3, legMotion "still".
reading: leftArm 4, rightArm 4, hold 3.3, look across each line from its own left to its right (0.8 to -0.8), 0.45 down, legMotion "still".
searching: rightArm 2.5, legMotion "still".
writing: leftArm 4+(s%2==0 ? 0.5 : 0), rightArm 4+(s%2==0 ? 0 : 0.5), hold 3, look [0, 0.3], legMotion "still".
browsing: legs "none", drop 1 and the cloud's drift.
celebrating: legs "cheer", hop [0, 0.7, 1, 0.7][floor(t*8)%4], leftArm 1, rightArm 1, eyes "happy".
appearing: sink max(0, 1-a/0.7), legMotion "still"; from a 0.7 rightArm floor(a*8)%2==0 ? 0 : 1.5.
leaving: legMotion "still"; while a < 0.6 rightArm floor(a*8)%2==0 ? 0 : 1.5; sink clamp((a-0.6)/0.5, 0, 1).
hiding: sink min(1, a/0.8), legMotion "still".
running (look -1 left, 1 right; k = floor(t*9)%2==0): legs "walk", dir look, bob k ? 0.5 : 0, reach k ? 0.9 : 0.2, leftArm k ? 2 : 4, rightArm k ? 4 : 2, look [look*0.9, 0], blink false.
butterfly: watch the butterfly's point, mouth "smile" while it sits on its head, legMotion "seaweed".
sitting: SIT, leftArm 4.5, rightArm 4.5, legMotion "still".
exercising (squat = floor(a*2)%2==1): squat ? drop 1, leftArm 4, rightArm 4 : leftArm 0.5, rightArm 0.5; legMotion "twitch".
coffee (sip = floor(a/1.6)%2==1): sip ? rightArm 3.7, holdRight 5.2, eyes "closed" : rightArm 4.2; legMotion "curlTwitch".
juggling: each arm 2.4, 3 as a ball lands in it, watch [8+sin(a*4.2)*4, -3], legMotion "twitch".
fishing: drop 0.6, rightArm p > 0.78 ? 1 : 3.5, watch [17, 8], and from p 0.78 eyes "happy", mouth "smile"; legMotion "twitch".
paperPlane: rightArm p < 0.12 ? 1 : p < 0.2 ? 2.8 : p < 0.3 or p > 0.88 ? 1 : 3, watch the plane's point ([-2, -6] once it is gone), legMotion "seaweed".
book: SIT, rightArm 4.3, leftArm while a page turns ? 3.3 : 4.3, hold 3.3, watch along each line from its own left to its right ([13, 7] to [3, 7]), then the turning page, legMotion "still".
bubbles: leftArm and mouth a%1.75 < 0.7 ? 2.2 and "o" : 3 and "none", watch [6, -3], legMotion "seaweed".
knitting: SIT, leftArm 4.2+(floor(a*4)%2==0 ? 0.3 : 0), rightArm 4.2+(floor(a*4)%2==0 ? 0 : 0.3), hold 3.2, eyes floor(a/3)%3==2 ? "closed" : "open", legMotion "still".
stargazing: SIT, leftArm 4.4, rightArm 0.62 < p < 0.8 ? 0.6 : 4.4, eyes "gaze", look after the shooting star, legMotion "still".
tower: rightArm at the height of the stack while it carries a block, else 3, watch the top of the stack, legMotion "twitch"; toppled: eyes "startled", mouth "o".
drawing: leftArm p > 0.75 ? 0.8 : 4, rightArm p > 0.75 ? 0.8 : 3.6+(floor(a*6)%2==0 ? 0.3 : 0), watch p > 0.75 ? [8, -2] : [6, 7], legMotion "curl".
snowman: leftArm p > 0.85 ? 1 : 3, rightArm floor(a*2)%2==0 ? 3.6 : 4.2, watch [16, 5], from p 0.85 eyes "happy", mouth "smile"; legMotion "twitch".
kite: leftArm 0.8+sin(a*2.1)*0.3, watch [1, -6], legMotion "seaweed".
glasses: rightArm (p < 0.15 or p > 0.85) ? 1.4 : 3.2+(p > 0.35 ? sin(a*10)*0.4 : 0), leftArm 0.35 < p < 0.85 ? 3.2 : 3, mouth 0.2 < p < 0.35 ? "o" : "none", legMotion "curl".
tea: rightArm dunking ? 4.5 : 3.3, watch the cup, legMotion "curlTwitch"; while 0.62 < p < 0.8 eyes "startled", mouth "gasp".
gardening: rightArm p < 0.35 ? 3.6+(floor(a*4)%2==0 ? 0.6 : 0) : p < 0.45 ? 3.6 : 3, watch [16, 7], from p 0.85 eyes "happy", mouth "smile"; legMotion "twitch".
puddle: legs "jump", jumpTop 1.4, hop sin(k*PI)*1.4 with k = (a%0.9)/0.9, leftArm 2, rightArm 2.
sandcastle: rightArm floor(a*2.5)%2==0 ? 3.8 : 4.4, watch [16, 6], from p 0.9 rightArm 1.4, eyes "happy", mouth "smile"; legMotion "twitch".
yoyo: rightArm a%1.4 < 0.15 ? 2.2 : 2.6, watch [15.6, 2+abs(sin(a*PI/1.4))*5], legMotion "seaweed".
jumpRope: legs "jump", jumpTop 0.9, hop sin(k*PI)*0.9 with k = (a%0.6)/0.6, leftArm 3.2, rightArm 3.2.
yawning: leftArm and rightArm 0.8 < a < 2.6 ? 0.5 : 3, eyes "yawning", mouth "yawn", yawn a / the yawn's length, legMotion "curl".
tired: drop 0.7, leftArm 4.5, rightArm 4.5, eyes "tired", legMotion "still".
dancing (b = floor(t*4)%4): bob b%2==0 ? 0.55 : 0, sway [-0.7, 0, 0.7, 0][b], leftArm b < 2 ? 0.8 : 4, rightArm b < 2 ? 4 : 0.8, eyes "happy", legMotion "seaweed".
petted: drop s%2==0 ? 0.3 : 0, leftArm 2.5, rightArm 2.5, eyes "happy", legMotion "seaweed".
dizzy: sway round(sin(t*5)*0.9)*0.6, leftArm 2+sin(t*9), rightArm 2-sin(t*9), eyes "dizzy", legMotion "twitch".
urgent (beat = floor(t*4)%2): legs "cheer", hop [0, 0.6, 0.9, 0.6][floor(t*8)%4], jumpTop 1, leftArm beat==0 ? 0 : 1.6, rightArm beat==0 ? 1.6 : 0, eyes "wide", mouth "open".
performing: whatever its own scene sets.
coding (burst = t%6 < 4.6, key = floor(t*8)%2==0): drop 0.9, leftArm 4.2+(burst and key ? 0.6 : 0), rightArm 4.2+(burst and not key ? 0.6 : 0), hold 3, look [0, burst ? 0.3 : -0.8], legMotion "still".
penning: leftArm 3.5, rightArm t%1.8 < 1.4 ? 2.3+0.45*sin(t*16) : 2.1, legMotion "still".
with its umbrella (idle, talking, yawning, tired, dancing, petted): rightArm 2.
an expression (in idle, talking, thinking): its eyes by name ("open" with blinkStyle "top"; "left", "right", "up", "down" as they are) and its mouth by name, over the mood's own.`,
  poses: {
    rest: {}, wave: { rightArm: 0.5, eyes: "happy" }, armsLow: { leftArm: 4.5, rightArm: 4.5 }, hold: { hold: 3.3 }, hop: { hop: 2, eyes: "happy", mouth: "open" },
    sit: { legs: "sit", drop: 1.8 }, sitKick: { legs: "sit", drop: 1.8, kick: 1, leftArm: 4.5, rightArm: 4.5 }, sway: { sway: 1, look: [0.7, 0] }, wide: { eyes: "wide", mouth: "o" },
    talk: { bob: 1 / 3, legMotion: "seaweed", eyes: "right", mouth: "smile" }, sink: { sink: 0.4 }, gone: { sink: 1 },
    run: { legs: "walk", dir: -1, bob: 0.5, reach: 0.9, leftArm: 2, rightArm: 4, look: [-0.9, 0], blink: false },
    cheer: { legs: "cheer", hop: 1, leftArm: 1, rightArm: 1, eyes: "happy" }, puddle: { legs: "jump", jumpTop: 1.4, hop: 1.2, leftArm: 2, rightArm: 2 },
    rope: { legs: "jump", jumpTop: 0.9, hop: 0.6, leftArm: 3.2, rightArm: 3.2 }, cloud: { legs: "none" },
    twitch: { legMotion: "twitch" }, rippling: { legMotion: "wave" }, curl: { legMotion: "curl" }, seaweed: { legMotion: "seaweed" }, still: { legMotion: "still" },
    sip: { rightArm: 3.7, holdRight: 3.7, eyes: "closed" }, read: { leftArm: 4, rightArm: 4, hold: 3.3, look: [0.15, 0.3] }, knitHold: { holdLeft: 3.2, leftArm: 4.5 },
    listen: { leftArm: 2, rightArm: 2, eyes: "alert" }, think: { look: [0.5, -0.8], blink: true }, watch: { watch: [16, 5], blink: true },
    sad: { eyes: "sad", mouth: "frown" }, grin: { eyes: "squint", mouth: "grin" }, wink: { eyes: "wink", mouth: "smile" }, error: { eyes: "cross" },
    dizzy: { eyes: "dizzy", sway: 0.6, leftArm: 2.8, rightArm: 1.2 }, tired: { eyes: "tired", drop: 0.7, leftArm: 4.5, rightArm: 4.5 },
    sleeping: { eyes: "closed", leftArm: 4, rightArm: 4 }, yawn: { eyes: "yawning", mouth: "yawn", yawn: 0.5, leftArm: 0.5, rightArm: 0.5 },
    startled: { eyes: "startled", mouth: "gasp" }, gaze: { eyes: "gaze", look: [0.6, 0] }, glanceUp: { eyes: "up", blink: true, blinkStyle: "top" },
    lookDown: { look: [0, 0.8], blink: true, blinkStyle: "follow" }
  },
  draw(d, t, c) {
    c = c || {};
    const coat = coatOf(c.coat), BODY = coat ?? OWN_BODY, LIMB = coat ? darker(coat, 0.78) : OWN_LIMB;
    if (c.sink) d.shadow(1 - Math.min(1, c.sink));          // its shadow shrinks as it sinks into the ground
    const hop = c.hop ?? 0, bob = c.bob ?? 0, drop = c.drop ?? 0, sway = c.sway ?? 0, lift = hop + bob - drop;   // body offset upward, in units
    const gap = Math.max(0, drop), shift = rnd(clamp(c.sink ?? 0, 0, 1) * 11);
    const put = (x, y, w, h, col) => { y += shift; if (y + h > GROUND + 1e-9) h = GROUND - y; if (w > 0 && h > 1e-9) d.px(x, y, w, h, col); };   // cut at the ground
    const px = (x, y, w, h, col, up = lift) => put(x + sway, y - up, w, h, col);          // body, arms, face: sway and lift
    const fx = (x, y, w, h, col, up = 0) => put(x, y - up, w, h, col);                    // standing legs: they do not sway
    // legs
    let legs = c.legs ?? "stand";
    if (legs === "run") legs = "walk";
    if (legs === "stand" && hop > 0) legs = "jump";
    const motion = c.legMotion ?? "curlTwitch", dir = c.dir ?? 1, jumpTop = c.jumpTop ?? 1;
    if (legs !== "sit" && legs !== "none") LEGS.forEach((x, i) => {
      const out = i < 3 ? -1 : 1; let length = Math.max(0.4, 9 - LEGTOP - gap), foot = out * 0.35, up = 0;
      if (legs === "walk") { const raised = (Math.trunc(t * 9) + i) % 2 === 0; length = raised ? 2.7 : 3.55; foot = raised ? dir * 0.8 + out * 0.1 : -dir * 0.4 + out * 0.1; }
      else if (legs === "jump" || legs === "cheer") {
        const soft = legs === "jump", air = Math.min(1, hop / jumpTop);
        length = Math.max(0.9, 3.4 - (soft ? 0.5 : 1.5) * air);
        foot = out * (0.35 + (soft ? 0.2 : 0.5) * air) + (soft ? 0 : ((i + Math.trunc(t * 8)) % 2 === 0 ? 0 : 0.3 * (i % 2 === 1 ? 1 : -1)));
        up = hop;
      } else { const o = legOffset(motion, i, Math.floor(t * 4) / 4); length += o[0]; foot += out * o[1]; }
      const stem = Math.max(0.3, length - 0.8), top = LEGTOP + gap;
      fx(x, top, 1, stem, LIMB, up); fx(Math.min(x, x + foot), top + stem, 1 + Math.abs(foot), 0.8, LIMB, up);   // the foot reaches out from the stem
    });
    // the body, row by row; rows overlap a hair, so no seam shows
    ROWS.forEach((half, r) => px(8 - half, TOP + r, 2 * half, 1.02, BODY));
    // arms: a thin tentacle out from the shoulder, up or down to the hand, with a bend; held ones curl their tips inward over the body
    const hold = c.hold ?? 0, reach = c.reach ?? 0, hands = {};
    [[-1, c.leftArm ?? 3, c.holdLeft ?? hold], [1, c.rightArm ?? 3, c.holdRight ?? hold]].forEach(([side, hand, inward]) => {
      const thick = 0.9; let a = hand, sh = SHOULDER;           // a hanging hand stays under the shoulder; a raised one lifts it
      if (a >= 2.5) a = Math.max(a, sh - 1.2); else sh = Math.min(sh, a + 1.2);
      const xe = side < 0 ? -0.1 - reach : 15.2 + reach;
      px(side < 0 ? xe : 13.6, sh - thick / 2, 2.5 + reach, thick, LIMB);
      const upper = Math.min(sh - thick / 2, a), lower = Math.max(sh + thick / 2, a + 2), bend = inward > 0 && a + 1 > sh ? 0.3 : 0;
      px(xe, upper, thick, lower - upper - bend, LIMB);
      const tip = a + 1 > sh ? lower - thick : upper;
      // Draw and report the same fingertip, including the inward curl.
      const curled = inward > 0;
      if (curled) px(side < 0 ? xe + 0.3 : xe - inward + 0.3, tip, thick + inward - 0.6, thick, LIMB);
      const x = curled ? (side < 0 ? xe + thick + inward - 0.3 : xe - inward) : xe + side * 0.45;
      const y = curled ? tip + 0.25 : tip, width = curled ? 0.3 : thick;
      px(x, y, width, curled ? thick - 0.5 : thick, LIMB);
      hands[side < 0 ? "left" : "right"] = { x: x + width / 2 + sway, y: y - lift + shift };
    });
    // seated: all six legs lie out in front, the outer ones farthest, kicking in turn: 1-3-5, then 2-4-6
    if (legs === "sit") {
      const lie = [2.4, 1.5, 0.7], k = c.kick === "none" ? -1 : c.kick ?? Math.trunc(t * 2.5) % 2;
      LEGS.forEach((x, i) => {
        const r = i < 3 ? lie[i] : lie[5 - i], kick = k === i % 2 ? -0.6 : 0;
        px(i < 3 ? x - r : x, 8.1 + kick, r + 1, 0.9, LIMB, 0); px(i < 3 ? x - r : x + r, 7.5 + kick, 1, 0.8, LIMB, 0);
      });
    }
    // eyes
    const E = (x, y, w, h) => px(x, y, w, h, DARK);
    let eyes = c.eyes ?? "open", look = c.look ?? [0, 0], style = c.blinkStyle ?? "rest";
    if (c.watch) { look = [clamp((c.watch[0] - 8) / 8, -0.8, 0.8), clamp((c.watch[1] - 2) / 5, -1, 0.9)]; style = c.blinkStyle ?? "follow"; eyes = "open"; }
    const turned = { left: [-0.7, 0], right: [0.7, 0], up: [0, -0.8], down: [0, 0.8] };
    if (turned[eyes]) { look = turned[eyes]; eyes = "open"; style = c.blinkStyle ?? "top"; }
    if (eyes === "error") eyes = "cross";
    if (eyes === "sleeping") eyes = "closed";
    const shut = c.blink ?? ((t % 4.5) + 4.5) % 4.5 < 0.15, dx = clamp(look[0] ?? 0, -0.9, 0.9), dy = clamp(look[1] ?? 0, -1, 0.9);
    if (eyes === "dizzy") [4, 11].forEach((x, i) => {
      const turn = Math.trunc(t * 12) * (i === 0 ? 1 : -1);
      for (let k = 0; k < 6; k++) { const p = RING[((turn + k) % 8 + 8) % 8]; E(x - 0.5 + p[0], 1.8 + p[1], 0.7, 0.7); }
    });
    else for (const x of [4, 11]) {
      switch (eyes) {
        case "closed": E(x - 0.5, 3, 2, 0.5); break;
        case "yawning": E(x - 0.5, 2.8, 2, 0.5); break;
        case "happy": E(x - 0.5, 3, 0.7, 0.7); E(x + 0.15, 2.35, 0.7, 0.7); E(x + 0.8, 3, 0.7, 0.7); break;
        case "wide": E(x - 0.2, 1.4, 1.4, 2.8); break;
        case "startled": E(x - 0.4, 1.5, 1.6, 2.6); break;
        case "wink": if (x === 4) E(x - 0.5, 3, 2, 0.5); else E(x, 2, 1, 2); break;
        case "sad": { const o = x === 4 ? -1 : 1; E(x, 2.6, 1, 1.4); E(x + 0.15 - 0.55 * o, 1.35, 0.7, 0.4); E(x + 0.15 + 0.15 * o, 1.75, 0.7, 0.4); break; }
        case "squint": E(x - 0.3, 2.8, 1.6, 0.6); break;
        case "cross": for (const [a, b] of CROSS) E(x - 0.5 + a, 1.6 + b, 0.7, 0.7); break;
        case "alert": E(x + dx, 1.6, 1, 2.6); break;
        case "tired": E(x, shut ? 3.4 : 3, 1, shut ? 0.4 : 0.9); px(x - 0.4, 2.5, 1.8, 0.35, SHADE); break;
        case "gaze": E(x + dx, shut ? 1.6 : 1, 1, shut ? 0.4 : 1.6); break;
        default: {
          const y = !shut ? 2 + dy : style === "follow" ? 2.8 + dy : style === "top" ? 2 + dy : 2.8;
          E(x + dx, y, 1, shut ? 0.4 : 2);
        }
      }
    }
    // mouth: inside the body, whose lower edge is y 6
    const m = c.mouth ?? "none";
    if (m === "smile") { E(6.5, 4.2, 0.6, 0.6); E(7.1, 4.7, 1.8, 0.6); E(8.9, 4.2, 0.6, 0.6); }
    if (m === "grin") { E(5.6, 4.2, 0.6, 0.6); E(6.2, 4.7, 3.6, 0.8); E(9.8, 4.2, 0.6, 0.6); }
    if (m === "open") E(7, 3.8, 2, 1.7);
    if (m === "o") E(7.4, 4.0, 1.2, 1.2);
    if (m === "frown") { E(6.5, 5.0, 0.6, 0.6); E(7.1, 4.4, 1.8, 0.6); E(8.9, 5.0, 0.6, 0.6); }
    if (m === "gasp") E(7.3, 4.2, 1.4, 1.2);
    if (m === "yawn") {
      const open = Math.max(0.3, Math.sin(clamp(c.yawn ?? 0.5, 0, 1) * Math.PI) * 2.2);
      E(6.9, 3.4, 2.2, open);
      if (open > 1.5) px(7.4, 3.4 + open - 0.7, 1.2, 0.6, TONGUE);
    }
    hands.top = { x: 8 + sway, y: TOP - lift + shift };            // the middle of the top of its head
    hands.mouth = { x: 8 + sway, y: 4.5 - lift + shift };
    return hands;
  }
};