// Where the voice models are: voices/ in the app's data folder, outside the project, so moving or deleting the
// project folder keeps them (setup.sh downloads them there). The app passes CA_VOICES (Speaker.voicesFolder); run
// by hand, the default data folder is used.
import { homedir } from "node:os";
import { join } from "node:path";

export const models = process.env.CA_VOICES || join(homedir(), "Library/Application Support/Buddy/voices");
export const voicePath = (...parts) => join(models, ...parts);
