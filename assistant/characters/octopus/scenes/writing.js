// Writing: the octopus holds a laptop (seen from behind, with an apple on the lid) against its belly and taps with its two low arms, one after the other, three times a second. Beside the laptop, three grey lines of text keep appearing and growing. Its eyes look slightly down at the screen.
scene = {
  seconds: 12,
  loop: true,
  about: "Octopus types on a laptop held at its belly while little lines of text appear beside it.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const step = Math.floor(t * 3);
    const even = step % 2 === 0;
    creature({
      leftArm: 4 + (even ? 0.5 : 0),
      rightArm: 4 + (even ? 0 : 0.5),
      hold: 3,
      look: [0, 0.3],
      legMotion: "still"
    });

    const frame = "#332926", blue = "#9eccff", light = "#e6e8ed";
    const metal = "#c7c9d1", shade = "#8c8f99";
    d.px(3.3, 5.3, 9.4, 0.25, blue, 0.55);
    d.px(3.5, 5.5, 9, 0.2, light);
    d.px(3.2, 5.7, 9.6, 2.75, metal);
    d.px(3.2, 8.25, 9.6, 0.2, shade);
    d.px(3.5, 8.45, 9, 0.3, frame);

    const apple = [".......##....", "......##.....", ".............", "..###...###..", ".###########.", "##########...", "#########....", "#########....",
      "##########...", "############.", ".###########.", "..#########..", "...###.###..."];
    const dot = 0.16;
    for (let row = 0; row < apple.length; row++) {
      for (let c = 0; c < apple[row].length; c++) {
        if (apple[row][c] === "#") {
          d.px(8 - 6.5 * dot + c * dot, 5.95 + row * dot, dot, dot, "#575963");
        }
      }
    }

    for (let i = 0; i < 3; i++) {
      if ((step + i) % 4 !== 0) {
        d.px(13.6, -0.4 + i * 0.9, 1 + ((step + i * 2) % 3) * 0.5, 0.35, "#8e8e93");
      }
    }
  }
};