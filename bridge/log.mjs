// The helper's log (stderr, which the app keeps as bridge.log).

// Each line in the log starts with the time.
export function stampLog() {
  const write = process.stderr.write.bind(process.stderr);
  let lineStart = true;
  process.stderr.write = (chunk, ...rest) => {
    const text = String(chunk), now = new Date().toISOString();
    const stamped = (lineStart ? `${now} ` : "") + text.replace(/\n(?=.)/g, `\n${now} `);
    lineStart = text.endsWith("\n");
    return write(stamped, ...rest);
  };
}
