// yoyo: the octopus stands with its right arm raised a little, watching a red yo-yo drop and climb on its grey string beside it. The arm gives a small flick each time the yo-yo comes back up.
scene = {
  seconds: 7,
  loop: false,
  about: "It plays with a yo-yo on the right: the red yo-yo runs down and up its string while the eyes follow it and the arm flicks at the top.",
  covers: ["hand"],
  occasions: "waiting a little for something to finish; a short lull between tasks",
  draw(t, k, d, creature, given) {
    const a = t;
    const flick = (a % 1.4) < 0.15;
    creature({
      rightArm: flick ? 2.2 : 2.6,
      watch: [15.6, 2 + Math.abs(Math.sin(a * Math.PI / 1.4)) * 5],
      legMotion: "seaweed"
    });
    const s = Math.abs(Math.sin(a * Math.PI / 1.4));
    const y = 2.8 + s * 5.2;
    d.px(15.4, 2.8, 0.15, y - 2.8, "#8e8e93");
    d.oval(14.9, y, 1.2, 1.2, "#ff3b30");
  }
};