// An interrupted or failed turn cannot earn credit for a partial answer.
export function completed(end) {
  return end?.type === "done" && end.ok === true && !end.stopped && !end.error;
}

// Only fixtures that explicitly ask for an exact result have an answer key.
// Preserve internal blank lines. Ignore terminal punctuation and case in translations.
export function outcome(c, raw) {
  if (c.translation) {
    const lines = raw.trim().split(/\r?\n/).map(line => line.trim().toLowerCase().replace(/[.!]$/, ""));
    const translation = lines.length === c.translation.length && lines.every((line, i) => {
      const key = c.translation[i];
      return Array.isArray(key) ? key.includes(line) : key === line;
    });
    return { translation };
  }
  if (c.number !== undefined && c.unit) {
    // TOOL-028: the answer keeps the requested unit. Its result is the last number given with that unit
    // (working shown before it is fine); a sentence like "about 3, or 2.5 km" still counts by its last result.
    const words = c.unit.map(u => u.toLowerCase()), text = raw.toLowerCase().replace(/[*_]/g, "");
    const given = [...text.matchAll(/(\d+(?:[.,]\d+)?)\s*([\p{L}]+)/gu)].filter(m => words.some(w => m[2].startsWith(w)));
    const last = given.at(-1);
    return { calculation: Boolean(last) && Number(last[1].replace(",", ".")) === c.number, unit: Boolean(last) };
  }
  if (c.number !== undefined) {
    const answer = raw.trim().replace(/[.]$/, "");
    return { calculation: /^-?\d+(?:[.,]\d+)?$/.test(answer) && Number(answer.replace(",", ".")) === c.number };
  }
  return {};
}
