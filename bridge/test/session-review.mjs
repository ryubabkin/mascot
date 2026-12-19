// Preserve the strict result. Flag creative choices for separate human review.
export function sceneOnly(ok) {
  return ok.form === true && ok.scene === false &&
    Object.entries(ok).every(([key, value]) => key === "scene" || value === true);
}

// Keep the original yardstick for score comparisons while recognising the
// actual name of the shipped gesture in current evaluations.
const legacy = { cheer: ["celebrating"], dance: ["dancing"], nod: [], none: ["none"] };
export function matchesScene(allowed, scene, historical = false) {
  const got = (scene || "none").toLowerCase();
  return allowed.some(a => (!historical && a === "nod" && got === "nodding") || (legacy[a] ?? [a]).includes(got));
}

// A simulated preceding reply belongs to conversation history. Quoting it
// inside the microphone transcript changes who the model thinks is speaking.
export function withLastReply(options, before) {
  if (!before) return options;
  return { ...options, systemPrompt: { ...options.systemPrompt,
    append: options.systemPrompt.append + "\n\nYour last words to the user were " + JSON.stringify(before) + "." } };
}
