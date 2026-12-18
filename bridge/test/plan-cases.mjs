import { planSample, planWatch } from "../plan-watch.mjs";

export async function planCases(check, createBridge) {
  const reset = Date.now() + 90_000, account = { email: "test@example.invalid" };
  const usage = { rate_limits_available: true, rate_limits: { five_hour: { utilization: 95, resets_at: new Date(reset).toISOString() } } };
  const sample = planSample(usage, account);
  check("plan reads used percent and hides the account", sample?.reset === reset/1000 && sample.used === 95 &&
    !JSON.stringify(sample).includes(account.email) && sample.scope !== planSample(usage, { ...account, organization: "other" }).scope);
  check("plan ignores expired or unsupported reports", !planSample(usage, account, reset) && !planSample(usage, {}) && !planSample(usage, { email: " " }) &&
    !planSample({ ...usage, rate_limits_available: false }, account));
  for (const utilization of [-1, 101, NaN, "90", null]) {
    check("plan rejects " + utilization, !planSample({ ...usage, rate_limits: { five_hour: { ...usage.rate_limits.five_hour, utilization } } }, account));
  }
  let calls = 0, closes = 0, prompts = 0, options;
  const fake = { accountInfo: async () => account, close() { closes++; },
    async usage_EXPERIMENTAL_MAY_CHANGE_DO_NOT_RELY_ON_THIS_API_YET(opts) { if (opts.skipBehaviors) calls++; return usage; } };
  const w = planWatch(() => { throw Error("unexpected cold start"); }, 20);
  const [first, overlap] = await Promise.all([w.sample(fake), w.sample(fake)]);
  check("plan reuses the live query and coalesces with manual usage", first?.used === 95 && overlap === undefined && await w.read(fake) === usage && calls === 1);
  const late = w.sample(fake); w.release();
  check("plan forgets old replies without closing live conversation", await late === undefined && !closes);
  check("plan timeout is unknown", await w.sample({ ...fake, accountInfo: () => new Promise(() => {}) }) === null);
  const got = [];
  const b = createBridge(m => got.push(m), { instructions: "test", connectorChecks: [], query(args) {
    options = args.options;
    (async () => { for await (const _ of args.prompt) prompts++; })();
    return fake;
  } });
  await b({ type: "plan_check", id: "a" });
  await b({ type: "plan_check", id: "b" });
  check("plan idle probe has no tools or session file", !options?.persistSession && options?.tools.length === 0 &&
    got.some(m => m.type === "plan_sample" && m.id === "b" && m.used === 95));
  let busy = false, stops = 0, owner, identity = account;
  const scoped = createBridge(() => {}, { instructions: "test", connectorChecks: [],
    createBuilder: options => {
      owner = options.owner;
      return { busy: () => busy, stopAll: () => { stops++; busy = false; } };
    },
    query: () => ({ ...fake, close() {}, accountInfo: async () => identity }) });
  const tick = () => scoped({ type: "plan_check", id: "scope" });
  await tick();
  const initial = owner();
  busy = true;
  await tick();
  identity = {};
  await tick();
  check("unchanged and unavailable plan samples leave tasks alone", owner() === initial && stops === 0 && initial === sample.scope);
  identity = { ...account, organization: "another" };
  await tick();
  check("a verified account change retires both workers and their cards", stops === 1 && owner() !== initial);
  await b({ type: "engine", engine: "local" });
  await b({ type: "plan_check", id: "c" });
  check("local mode drops idle probe, no prompts", closes === 1 && !prompts && !got.some(m => m.id === "c"));
}
