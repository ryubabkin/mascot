// Test-only metering. SDK result.usage is per turn, including when the CLI resumes.
// modelUsage and total_cost_usd can include previous turns. Never add them up.
import { query as sdkQuery } from "@anthropic-ai/claude-agent-sdk";

const count = n => Number.isSafeInteger(n) && n >= 0 ? n : 0;
export function usageRow(usage) {
  return {
    missing: Number(!Number.isSafeInteger(usage?.input_tokens) || !Number.isSafeInteger(usage?.output_tokens)),
    input: count(usage?.input_tokens), writes: count(usage?.cache_creation_input_tokens),
    reads: count(usage?.cache_read_input_tokens), output: count(usage?.output_tokens)
  };
}

// The conversation, looks and writer all consume the same async iterator API.
// Forward controls with the original receiver. A result is counted before a
// reader can stop, even on an error. No prompt, content, session id or paths.
export function measured(open, record) {
  return options => {
    const q = open(options);
    return new Proxy(q, {
      get(target, key) {
        if (key === Symbol.asyncIterator) return async function* () {
          for await (const message of target) {
            if (message.type === "result") record(usageRow(message.usage));
            yield message;
          }
        };
        const value = target[key];
        return typeof value === "function" ? value.bind(target) : value;
      }
    });
  };
}

export const query = measured(sdkQuery, row => console.error("CLOUD_USAGE", JSON.stringify(row)));

export function totals(text) {
  const sum = { results: 0, missing: 0, input: 0, writes: 0, reads: 0, output: 0 };
  for (const line of text.split("\n")) {
    // The bridge timestamps stderr. Standalone SDK tests write unprefixed rows.
    const match = /^(?:\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z )?CLOUD_USAGE (.*)$/.exec(line);
    if (!match) continue;
    let row;
    try { row = JSON.parse(match[1]); } catch { sum.missing++; continue; }
    sum.results++;
    if (row?.missing !== 0) sum.missing++;
    for (const field of ["input", "writes", "reads", "output"]) sum[field] += count(row?.[field]);
  }
  return sum;
}

import { fileURLToPath } from "node:url";
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { readFileSync } = await import("node:fs");
  const { basename } = await import("node:path");
  const all = {};
  for (const file of process.argv.slice(2)) {
    const row = totals(readFileSync(file, "utf8"));
    for (const field in row) all[field] = (all[field] ?? 0) + row[field];
    console.log("USAGE", basename(file, ".log"), JSON.stringify(row));
  }
  console.log("USAGE reported main-loop tokens only", JSON.stringify(all));
}

// A silent answer has no first delta. Keep that separate from an immediate reply.
export function caseTiming({ first, tool, ms }) {
  const time = n => Number.isSafeInteger(n) && n >= 0 ? n : null;
  return { first: time(first), tool: time(tool), total: time(ms) };
}
