# Third-party code and models

Buddy's own code, its instructions and the characters that ship with it (the octopus and the alpaca) are under the MIT licence in `LICENSE`. These parts come from others.

## In this repository

| What | Where | From | Licence |
|---|---|---|---|
| Obsidian skills: Markdown, Bases, Canvas, the command line (changed; each folder's `UPSTREAM.md` says how) | `assistant/plugins/obsidian/skills/` | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills), Steph Ango | MIT, `LICENSE` in each skill's folder |
| Supertonic's Node helper (unchanged) | `tts/vendor/supertonic-helper.mjs` | [supertone-inc/supertonic](https://github.com/supertone-inc/supertonic), Supertone Inc. | MIT, `tts/vendor/LICENSE-supertonic` |
| HolosTTS's runtime, ported | `tts/holos/holos.mjs` | HolosTTS, Serhiy Stetskovych | MIT, `tts/holos/LICENSE-holos` |
| Ukrainian phonemes | `tts/holos/ipa-uk.mjs` | ipa-uk, lang-uk | MIT, `tts/holos/LICENSE-ipa-uk` |
| Ukrainian stress | `tts/holos/stress-uk.mjs` | ukrainian-word-stress, lang-uk; ukrainian-accentor, Yehor Smoliakov and Bohdan Mykhailenko | MIT, `tts/holos/LICENSE-ukrainian-word-stress`, `tts/holos/LICENSE-ukrainian-accentor` |
| Saturn photo in the README's demo GIFs | `tools/demo-saturn.png` | [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Saturn_global_view_from_Cassini,_rings_open_Better_Colour.png): NASA / JPL-Caltech / SSI, colour composite by Gordan Ugarkovic | Public domain |

## Installed by npm

| Package | Licence |
|---|---|
| `@anthropic-ai/claude-agent-sdk` | Anthropic's terms (see its README) |
| `zod` | MIT |
| `kokoro-js` | Apache 2.0 |
| `phonemizer` (English words in Ukrainian speech, also used by `kokoro-js`) | Apache 2.0; the eSpeak NG it contains is GPL 3.0 |

Their own dependencies come with their licences in `node_modules`.

## Downloaded by `setup.sh`, only if you choose them

| Model | Licence | Note |
|---|---|---|
| Kokoro 82M (English voice) | Apache 2.0 | |
| Supertonic 3 (Ukrainian voice) | BigScience Open RAIL-M | Restricts some uses: read its model card first |
| HolosTTS, the compact model (Ukrainian voices) | MIT | Its preset voices were made from recordings used without their owners' consent: for your own use only |
| Whisper large-v3-turbo (whisper.cpp) | MIT | |

## Other software it uses

Claude Code (installed by you, under Anthropic's terms), Node.js, and optionally Homebrew's whisper.cpp, Ollama, the Obsidian app and its command line, and TypeSafe's Jev API (a paid service with its own terms).
