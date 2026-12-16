import { once } from "node:events";

// A blocked local listener must fail the suite. Let unrelated cases run as well.
export async function listen(server, check) {
  try {
    const ready = once(server, "listening");
    server.listen(0, "127.0.0.1");
    await ready;
    return true;
  } catch (error) {
    if (!["EACCES", "EPERM"].includes(error.code)) throw error;
    check("loopback server required for this group", false, { code: error.code });
    return false;
  }
}
