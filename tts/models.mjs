// Where the voice models are: voices/ in the app's data folder, outside the project, so moving or deleting the
// project folder keeps them (setup.sh downloads them there). The app passes CA_VOICES (Speaker.voicesFolder); run
// by hand, the default data folder is used.
import { homedir } from "node:os";
import { join } from "node:path";
import { existsSync } from "node:fs";

const support = join(homedir(), "Library/Application Support/Buddy");
export const models = process.env.CA_VOICES || join(support, existsSync(join(support, ".storage-v1")) ? "Models/voices" : "voices");
export const voicePath = (...parts) => join(models, ...parts);
