// jumpRope: the octopus skips on the spot, tucking its legs in each hop (0.6 s a beat), arms at 3.2, while a purple rope turns round it. The back half of the turn is drawn behind the body and the front half in front.

scene = {
  seconds: 7.2,      // twelve whole turns
  loop: false,
  about: "The octopus jumps rope: a hop every 0.6 s with a purple rope turning over its head, in front and under its feet.",
  covers: ["hand"],
  looksAround: true,     // it doesn't watch the rope: its eyes may follow the pointer
  occasions: "energy to spare; back from a break; lively music; a quick burst between tasks",
  draw(t, k, d, creature, given) {
    const beat = 0.6;
    const kk = (t % beat) / beat;
    const hop = Math.sin(kk * Math.PI) * 0.9;
    const angle = kk * 2 * Math.PI;
    const front = Math.sin(angle) >= 0;
    const hands = 4;
    const middle = 3.3 - 6.05 * Math.cos(angle);      // clear over the head, then along the ground under the feet
    const ropeColour = "#8c59bf";
    const rope = () => {
      const y0 = hands - hop;
      const cy = 2 * middle - hands;
      const pts = [];
      for (let i = 0; i <= 16; i++) {
        const s = i / 16;
        const a = (1 - s) * (1 - s), b = 2 * (1 - s) * s, c = s * s;
        pts.push([a * 1 + b * 8 + c * 15, a * y0 + b * cy + c * y0]);
      }
      d.line(pts, ropeColour, 0.22);
    };
    if (!front) rope();
    creature({
      legs: "jump",
      jumpTop: 0.9,
      hop: hop,
      leftArm: 3.2,
      rightArm: 3.2
    });
    if (front) rope();
  }
};