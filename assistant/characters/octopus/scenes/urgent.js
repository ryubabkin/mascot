// Urgent: it jumps on the spot and waves both arms high in turn, eyes wide and mouth open, under a big red "!" that flashes above its head.
scene = {
  seconds: 4,
  loop: true,
  about: "Something urgent: it jumps and waves both arms high, eyes wide, under a flashing red exclamation mark.",
  covers: ["hand"],
  occasions: "only something the user must know at once: the Mac overheating, the battery about to run out",
  draw(t, k, d, creature, given) {
    const beat = Math.floor(t * 4) % 2;
    const hop = [0, 0.6, 0.9, 0.6][Math.floor(t * 8) % 4];
    creature({
      legs: "cheer",
      hop: hop,
      jumpTop: 1,
      leftArm: beat === 0 ? 0 : 1.6,
      rightArm: beat === 0 ? 1.6 : 0,
      eyes: "wide",
      mouth: "open"
    });
    const shown = Math.floor(t * 3) % 3 === 2 ? 0.55 : 1;
    const red = "#ff3b30";
    d.px(7.55, -7.4 - hop, 0.9, 2.3, red, shown);
    d.px(7.55, -4.7 - hop, 0.9, 0.8, red, shown);
  }
};
