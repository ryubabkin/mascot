// Preserve the strict result. Flag creative choices for separate human review.
export function sceneOnly(ok) {
  return ok.form === true && ok.scene === false &&
    Object.entries(ok).every(([key, value]) => key === "scene" || value === true);
}
