// Drawing (8 s): it sketches a heart on a sheet on its knees with a pencil, then holds the picture up.
// Until 75% the sheet rests low, the right hand scribbles and the eyes watch the paper, and the heart is drawn row by row.
// After 75% both arms go up, the sheet is held above its head with the finished heart, and it looks up at it.
scene = {
  seconds: 8,
  loop: false,
  about: "Draws a heart on a sheet with a pencil, then holds the picture up.",
  covers: ["hand"],
  occasions: "the user drawing or designing; after thanks or a stroke; a free weekend hour",
  draw(t, k, d, creature, given) {
    const up = k >= 0.75, lift = Math.min(1, Math.max(0, (k - 0.75) * 12));
    const sx = 3 + 1.8 * lift, sy = 4.6 - 9.1 * lift;
    const dots = [[1,0],[0,1],[0,2],[1,2],[1,1],[2,1],[3,1],[3,0],[4,1],[4,2],[3,2],[3,3],[2,2],[1,3],[2,3],[2,4]];
    const count = Math.min(dots.length, Math.floor(k / 0.75 * dots.length) + 1);
    const [col,row] = dots[count-1], x = sx + 2 + col*0.6, y = sy + 1 + row*0.55;
    const hands = creature({
      leftArm: up ? 3.6 - 2.8 * lift : 3.4 + row * 0.25, holdLeft: up ? 3.4 : 2 + col * 0.45,
      rightArm: 3.6 - 2.8 * lift, holdRight: 3.4, watch: [x,y], legMotion: "curl"
    });
    d.px(sx, sy, 6.4, 4, "#faf5e6");
    d.box(sx, sy, 6.4, 4, "#332926", 0.2);
    for (const [c,r] of dots.slice(0,count)) d.px(sx + 1.7 + c*0.6, sy + 0.725 + r*0.55, 0.6, 0.55, "#ff3b30");
    if (!up) {
      d.line([[hands.left.x - 0.5,hands.left.y],[x,y]], "#fac740", 0.45);
      d.px(hands.left.x - 0.3,hands.left.y,0.65,0.7,"#bf5440");
      d.px(x - 0.18,y - 0.18,0.36,0.36,"#332926");
    } else {
      for (const [hand,edge] of [[hands.left,sx],[hands.right,sx+6.4]]) {
        d.line([[hand.x,hand.y],[edge,sy+3]],"#bf5440",0.7);
      }
    }
  }
};