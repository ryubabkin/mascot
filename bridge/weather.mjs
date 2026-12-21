// One registration for ordinary calls and read-only prefetch. Only the
// native host can offer and resolve the separate save-city card.
import { z } from "zod";

export function weatherTool(tool, viaApp) {
  return tool("local_weather", "Current weather and hourly chart, plus daily highs, lows, sky and precipitation chances for up to a week. Omit city for the saved default. Name a city for one-off forecasts and their follow-ups. Search the web beyond a week.",
      { city: z.string().max(100).optional().describe("The place, as on a map, with its region if it is small; never guessed"),
        offerSaveCity: z.boolean().optional().describe("Only on an explicit request to set the default city. Requires a separate click. Never for a lookup."),
        days: z.number().int().min(1).max(7).optional().describe("how many days, today first: 2 covers tomorrow") }, viaApp("local_weather"), { annotations: { readOnlyHint: true } });
}

export const weatherReads = {
  weather: { tool: "mcp__mac__local_weather", about: "today's weather here, where the user is", args: () => ({}) }
};
