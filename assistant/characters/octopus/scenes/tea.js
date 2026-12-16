// Tea (8 s pastime): a cup stands on the ground at the right. The octopus dunks a biscuit in it with its left arm (30-62%). The biscuit breaks and half stays in the cup. It looks startled with a gasp and an orange "!" (62-80%), then calms down.
scene = {
  seconds: 8,
  loop: false,
  about: "Dunks a biscuit in a cup of tea, the biscuit breaks, and the octopus gasps with a startled '!'.",
  covers: ["hand"],
  occasions: "mid-afternoon; a short break; a small slip or funny surprise",
  draw(t, k, d, creature, given) {
    const p = Math.min(1, Math.max(0, k));
    const startled = p > 0.62 && p < 0.8;
    const dunked = p > 0.3 && p < 0.62;

    creature({
      rightArm: 4.2,
      leftArm: dunked ? 3.4 : 2.6,
      legMotion: "curlTwitch",
      eyes: startled ? "startled" : "open",
      mouth: startled ? "gasp" : "none"
    });

    const paper = "#faf5e6", frame = "#332927";
    d.px(13.6, 6.4, 2.4, 2, paper);
    d.box(13.6, 6.4, 2.4, 2, frame, 0.25);
    d.px(13.85, 6.65, 1.9, 0.4, "#996633");

    const long = p > 0.62 ? 0.8 : 1.8;
    d.px(dunked ? 14.4 : -0.2, dunked ? 5.2 : 1.6, 1, long, "#d69e52");

    if (startled) {
      d.px(14.4, -2.4, 0.55, 1.6, "#ff9500");
      d.px(14.4, -0.5, 0.55, 0.45, "#ff9500");
    }
  }
};