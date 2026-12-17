// Used only by --selftest-selection. Exercise the production bridge, substituting
// a deterministic streaming model at the SDK boundary. No model service is used.
import "./isolate.mjs";
import { createInterface } from "node:readline";
import { createBridge } from "../bridge.mjs";

const passage = JSON.stringify("Kyiv 🌻\nSecond line.");
function query({ prompt }) {
  return {
    async *[Symbol.asyncIterator]() {
      for await (const request of prompt) {
        const text = request.message.content;
        const correct = typeof text === "string" && text.includes("translate this into Ukrainian")
          && text.split(passage).length === 2 && !text.includes("different selection");
        const pieces = correct ? ["Київ 🌻", "\nДругий рядок."] : ["Unexpected input"];
        for (const part of ['<stage scene="none"/>\n', ...pieces]) {
          yield { type: "stream_event", event: { type: "content_block_delta", delta: { type: "text_delta", text: part } } };
        }
        yield { type: "result", subtype: "success", is_error: false, result: pieces.join(""), usage: {} };
      }
    },
    async getContextUsage() { return {}; },
    async mcpServerStatus() { return []; },
    close() {},
  };
}

const handle = createBridge(message => console.log(JSON.stringify(message)), {
  query, connectorChecks: [], instructions: "Synthetic translation fixture",
});
for await (const line of createInterface({ input: process.stdin })) {
  const request = JSON.parse(line);
  if (request.type !== "user" || !request.private || request.overheard !== false) process.exit(1);
  await handle(request);
}
process.exit(0);
