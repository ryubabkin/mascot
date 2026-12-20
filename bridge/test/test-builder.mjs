// The builder's rules, with a stand-in agent and a made-up project in a temporary folder under home
// (a project has to be there). Usage (from bridge/): node test/test-builder.mjs
import "./isolate.mjs";
import { getEventListeners } from "node:events";
import { cardQueue } from "../card-queue.mjs";
import { runInNewContext } from "node:vm";
import { execFileSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { instructions, createBuilder, freeEdit, makeCopy, changedFiles, pickProject, projectFolder, runsByItself, changesNote } from "../builder.mjs";
import { createBridge, policy, ownRules, builderRules, builderPolicy, lean, ownSkills } from "../bridge.mjs";
import { fileURLToPath } from "node:url";
import { alwaysAsk, preApproved } from "../mac-tools.mjs";

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...(pass ? {} : extra) })); };
{
  const messages = [], controller = new AbortController();
  let id = 0;
  const cards = cardQueue(()=>++id, m=>messages.push(m));
  const first = cards.ask({type:"question"},controller.signal);
  cards.pending.get(1)({answers:["ok"]});
  const detached = getEventListeners(controller.signal,"abort").length === 0;
  const second = cards.ask({type:"permission"},controller.signal);
  const stale = cards.pending.get(2);
  controller.abort();
  const third = await cards.ask({type:"permission"},controller.signal);
  check("reply removes the listener, abort denies once and pre-aborted requests stay hidden",
    detached && (await first).answers[0] === "ok" && !(await second).allow && !third.allow &&
    !stale({allow:true}) && !cards.pending.size && messages.length === 3 && messages[2].type === "cancel" && messages[2].id === 2);
}
{
  const html = readFileSync(new URL("../../assistant/plugins/builder/skills/make-character/designs.html", import.meta.url), "utf8");
  const fields = {};
  const element = () => ({appendChild(){}, removeAttribute(){}, replaceChildren(){}});
  const document = {getElementById: id => fields[id] ??= element(), createElement: element};
  const draft = runInNewContext(html.split("<script>")[1].split("</script>")[0] + "\ndraftBlocks", {document}, {timeout:1000});
  const blocks = draft([255,0,0,255,255,0,0,255,0,0,0,0,0,0,255,255],2,2);
  document.getElementById("blocks").value = "private"; fields.forget.onclick();
  check("local reference keeps silhouette and baseline, merges runs and clears the draft",
    JSON.stringify(blocks) === '[[7,7,2,1,"#ff0000"],[8,8,1,1,"#0000ff"]]' &&
    fields.blocks.value === "" && fields.export.hidden && html.includes("default-src 'none'"));
}

check("Builder batches sandboxed checks and separates installation", instructions.includes("Batch independent read-only checks") && instructions.includes("Keep installation, external access"));
const throws = fn => { try { fn(); return false; } catch { return true; } };
const wait = ms => new Promise(r => setTimeout(r, ms));

const base = realpathSync(mkdtempSync(join(homedir(), "ca-builder-test-")));
const outside = realpathSync(mkdtempSync(join(tmpdir(), "ca-builder-out-")));
try {
  const project = join(base, "Demo"), copies = join(base, "copies");
  mkdirSync(join(project, "sub"), { recursive: true });
  const git = (...a) => execFileSync("/usr/bin/git", ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", ...a], { cwd: project, stdio: "pipe" }).toString();
  writeFileSync(join(project, "a.txt"), "one\n"); git("init", "-q"); git("add", "."); git("commit", "-qm", "first");
  // A hook that would leave a mark if git were allowed to run it.
  const mark = join(outside, "hook-ran");
  writeFileSync(join(project, ".git/hooks/post-checkout"), `#!/bin/sh\ntouch "${mark}"\n`); chmodSync(join(project, ".git/hooks/post-checkout"), 0o755);
  writeFileSync(join(project, "uncommitted.txt"), "x");

  check("folders: the home folder, outside it, hidden and Library are refused", [homedir(), outside, join(homedir(), "Library"), join(homedir(), ".claude")].every(p => throws(() => projectFolder(p, []))));
  check("folders: a closed one is refused", throws(() => projectFolder(project, [project])));
  check("folders: a project under home is taken", projectFolder(project, []) === project);
  check("folders: picked by name, never guessed", pickProject("demo", [project]) === project && throws(() => pickProject("dem", [project])) && throws(() => pickProject("anything", [])));

  const copy = await makeCopy(project, copies, "demo-1");
  check("copy: on its own branch, without uncommitted work, which is noted", copy && copy.branch === "builder/demo-1" && existsSync(join(copy.root, "a.txt")) && !existsSync(join(copy.root, "uncommitted.txt")) && copy.dirty);
  check("copy: no git hook ran", !existsSync(mark));
  const edit = path => freeEdit("Edit", { file_path: path }, copy);
  check("edits: inside the copy they go without a click, new files too", edit(join(copy.root, "a.txt")) && freeEdit("Write", { file_path: join(copy.root, "new/deeper.txt") }, copy) && edit("a.txt"));
  symlinkSync(outside, join(copy.root, "way-out")); symlinkSync(join(outside, "not-there"), join(copy.root, "dangling"));
  check("edits: outside, through a link, or git's and Claude Code's own files ask", [join(project, "a.txt"), join(copy.root, "../x"), join(copy.root, "way-out/x"), join(copy.root, "dangling"),
    join(copy.root, ".git"), join(copy.root, ".claude/settings.json"), join(copy.root, ".mcp.json"), join(outside, "x"), copy.root].every(p => !edit(p)));
  check("edits: only edit tools, and only with a copy", !freeEdit("Bash", { command: "ls" }, copy) && !freeEdit("Edit", { file_path: join(project, "a.txt") }, null));
  // A copy whose .git has been pointed elsewhere doesn't lead git there.
  writeFileSync(join(copy.root, ".git"), `gitdir: ${outside}\n`); writeFileSync(join(copy.root, "b.txt"), "two\n");
  const changed = await changedFiles(copy);
  check("report: changed files are listed from the git folder remembered at the start", changed.some(l => l.endsWith("b.txt")), { changed });
  mkdirSync(join(base, "Plain"));
  check("projects: an ordinary one may be built in", await runsByItself(project) === null && await runsByItself(join(base, "Plain")) === null);
  const hooked = join(base, "Hooked"); mkdirSync(join(hooked, ".claude"), { recursive: true });
  writeFileSync(join(hooked, ".claude/settings.json"), JSON.stringify({ hooks: { PostToolUse: [{ hooks: [{ type: "command", command: "sh tools/check.sh" }] }] } }));
  check("projects: one with its own Claude Code hooks is refused", /hooks/.test(await runsByItself(hooked) ?? ""));
  {
    // Only a few harmless settings are accepted; anything that runs a program or allows actions is refused.
    const mk = (name, settings) => { const d = join(base, name); mkdirSync(join(d, ".claude"), { recursive: true }); writeFileSync(join(d, ".claude", "settings.json"), JSON.stringify(settings)); return d; };
    check("projects: harmless settings are accepted", await runsByItself(mk("Harmless", { model: "sonnet", permissions: { deny: ["Read(./secrets)"], ask: ["Bash"] } })) === null);
    check("projects: helper programs, environment, plugins or allow rules are refused", /apiKeyHelper/.test(await runsByItself(mk("Helper", { apiKeyHelper: "/bin/sh x" })) ?? "")
      && /env/.test(await runsByItself(mk("Env", { env: { NODE_OPTIONS: "--require x" } })) ?? "") && /enabledPlugins/.test(await runsByItself(mk("Plugins", { enabledPlugins: { a: true } })) ?? "")
      && /allows/.test(await runsByItself(mk("Allows", { permissions: { allow: ["Bash(*)"] } })) ?? "") && /allows/.test(await runsByItself(mk("Mode", { permissions: { defaultMode: "acceptEdits" } })) ?? ""));
    // Pruning: a week-old copy that holds nothing goes with its branch; one with work in it stays.
    const { pruneCopies } = await import("../builder.mjs");
    const pruneInto = join(base, "prune");
    const empty = await makeCopy(project, pruneInto, "empty-one"), worked = await makeCopy(project, pruneInto, "worked-one");
    writeFileSync(join(worked.root, "new.txt"), "work");
    const old = new Date(Date.now() - 10 * 86400000);
    for (const c of [empty, worked]) execFileSync("/usr/bin/touch", ["-h", "-t", old.toISOString().replace(/[-:T]/g, "").slice(0, 12), c.root]);
    const removed = await pruneCopies(pruneInto);
    const branches = execFileSync("/usr/bin/git", ["branch", "--list", "builder/*"], { cwd: project }).toString();
    check("builder: an old empty copy is pruned with its branch, one with work is kept", removed.join() === "empty-one" && !existsSync(empty.root) && existsSync(worked.root)
      && !branches.includes("builder/empty-one") && branches.includes("builder/worked-one"), { removed, branches });
  }
  git("config", "filter.x.clean", "sh tools/x.sh");
  check("projects: a repository with its own git filter is refused", /filter/.test(await runsByItself(join(project, "sub")) ?? ""));
  git("config", "--unset", "filter.x.clean");
  const note = changesNote([" M README.md", "?? tools/check.sh", " M package.json"]);
  check("cards: changed files are listed, runnable ones first and marked", note.indexOf("⚠ tools/check.sh") > 0 && note.indexOf("⚠ package.json") < note.indexOf("README.md") && changesNote([]) === "");
  check("copy: a folder with no repository gets none", await makeCopy(join(base, "Plain"), copies, "plain-1") === null);

  // The builder with a stand-in agent that asks for an edit, a command and a question.
  const sent = [], decided = [];
  let options, finish;
  const pretend = ({ options: o }) => {
    options = o;
    return { async *[Symbol.asyncIterator]() {
      decided.push(await o.canUseTool("Edit", { file_path: join(o.cwd, "a.txt") }, {}));
      decided.push(await o.canUseTool("Bash", { command: "echo hi" }, {}));
      const q = await o.canUseTool("AskUserQuestion", { questions: [{ question: "Which?", options: [] }] }, {});
      decided.push(q);
      yield { type: "assistant", message: { content: [{ type: "server_tool_use", name: "advisor", input: {} }, { type: "tool_use", name: "Edit", input: { file_path: "/x/a.txt" } }] } };
      await new Promise(r => (finish = r));
      yield { type: "result", subtype: "success", is_error: false, result: "Did it.", total_cost_usd: 0.1, num_turns: 3 };
    }, interrupt: async () => {}, close() {} };
  };
  let id = 100;
  let setupArgs = null;
  const builder = createBuilder({ query: pretend, send: m => sent.push(m), setup: (...a) => { setupArgs = a; return { env: {}, claude: "claude", settings: { permissions: {} } }; }, models: { sonnet: "s", opus: "o" },
    limits: { maxTurns: 5, maxBudgetUsd: 1 }, closed: () => [], copies, nextId: () => id++ });
  const refused = await builder.start({ task: "x", project: "Demo", model: "haiku" }, [project]).then(() => false, () => true);
  check("start: only Sonnet or Opus, only an added folder", refused && await builder.start({ task: "x", project: "Other" }, [project]).then(() => false, () => true) && !builder.busy());
  await builder.start({ task: "make it better", project: "demo" }, [project]); await wait(100);
  check("start: in a copy, with the project's settings, limits, and no MCP servers", options.cwd.startsWith(realpathSync(copies)) && options.settingSources.join() === "user,project" && options.model === "s"
    && options.maxTurns === 5 && options.strictMcpConfig === true && Object.keys(options.mcpServers).length === 0 && options.permissionMode === "default");
  check("start: its settings are made for its copy and its model (the advisor depends on it)", setupArgs?.[0]?.cwd === options.cwd && setupArgs[1] === "sonnet");
  check("one at a time in the same project", await builder.start({ task: "y", project: "Demo" }, [project]).then(() => false, () => true));
  const card = sent.find(m => m.type === "permission");
  check("the edit in its copy needs no card, the command does, marked as the builder's", decided[0]?.behavior === "allow" && card?.tool === "Bash" && card.builder === true && !sent.some(m => m.type === "permission" && m.tool === "Edit"));
  await wait(100);
  check("it waits for the answer", decided.length === 1);
  check("a reply to someone else's card isn't taken", builder.reply({ id: 5, allow: true }) === false);
  builder.reply({ id: card.id, allow: false }); await wait(50);
  const question = sent.find(m => m.type === "question");
  check("refused means refused, then it asks its question", decided[1]?.behavior === "deny" && question?.builder === true);
  builder.reply({ id: question.id, answers: { "Which?": "that" } }); await wait(100);
  check("progress is reported, a call to the advisor too", sent.some(m => m.type === "build" && m.event === "step" && m.step === "Edit: a.txt") && sent.some(m => m.event === "step" && m.step === "Advisor"));
  finish(); await wait(500);
  const done = sent.find(m => m.type === "build" && m.event === "done");
  check("the report says what it said, what changed, and where", done?.summary === "Did it." && done.listed && done.copy && done.branch.startsWith("builder/demo-") && !builder.busy(), { done });

  sent.length = 0; decided.length = 0;
  await builder.start({ task: "again", project: "Demo" }, [project]); await wait(150);
  const waiting = sent.find(m => m.type === "permission");
  check("stop takes its cards down and ends it", builder.stop() && !builder.busy() && sent.some(m => m.type === "cancel" && m.id === waiting.id) && sent.some(m => m.event === "stopped"));
  await wait(100);
  check("and the command that waited was not allowed", decided[1]?.behavior === "deny");

  {
    // Follow-ups: the last task's session is kept while its copy exists, and goes with it.
    const sessionsDir = join(base, "sessions"), kept = join(base, "kept.json"), said = [];
    let opts = null, sid = "", hold = null, holdFirst = null, broken = false;
    const talk = ({ options: o }) => { opts = o; const id = sid; return { async *[Symbol.asyncIterator]() {
      if (holdFirst) await holdFirst;
      yield { type: "system", subtype: "init", session_id: id };
      if (hold) await hold;
      yield { type: "result", subtype: "success", is_error: false, result: "Done.", session_id: id, total_cost_usd: 0, num_turns: 1 };
    }, interrupt: async () => {}, close() {} }; };
    const make = () => createBuilder({ query: talk, send: m => said.push(m), setup: () => ({ env: {}, claude: "claude", settings: { permissions: {} } }), models: { sonnet: "s", opus: "o" },
      limits: { maxTurns: 5, maxBudgetUsd: 1 }, closed: () => [], copies, nextId: () => id++, keptFile: kept,
      sessions: () => { if (broken) throw new Error("no profile"); return sessionsDir; } });
    const file = sid => join(sessionsDir, "-some-copy", `${sid}.jsonl`);
    const fake = sid => { mkdirSync(join(sessionsDir, "-some-copy"), { recursive: true }); writeFileSync(file(sid), "{}\n"); };
    const ids = ["11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222", "33333333-3333-4333-8333-333333333333"];
    const fail = async (b, args, re, folders = [project]) => { try { await b.start({ task: "also add tests", follow_up: true, ...args }, folders); return false; } catch (e) { return re.test(e.message); } };
    let b = make();
    check("follow-up: with no earlier task it is refused plainly", b.lastTask() === null && await fail(b, {}, /no earlier task/));
    sid = ids[0]; await b.start({ task: "make it", project: "Demo" }, [project]); fake(ids[0]); await wait(150);
    const firstCwd = opts.cwd;
    check("follow-up: a task in a copy keeps its session; nothing said is remembered", opts.persistSession === true && opts.resume === undefined && b.lastTask() === "Demo"
      && JSON.parse(readFileSync(kept, "utf8")).id === ids[0] && !readFileSync(kept, "utf8").includes("make it"));
    said.length = 0;
    await b.start({ task: "also add tests", follow_up: true, model: "opus" }, [project]); await wait(150);
    check("follow-up: it resumes the same session in the same copy, its limits and mode given again", opts.resume === ids[0] && opts.cwd === firstCwd && opts.persistSession === true
      && opts.permissionMode === "default" && opts.maxTurns === 5 && opts.maxBudgetUsd === 1 && opts.model === "o" && said.some(m => m.event === "started" && m.followUp === true) && said.some(m => m.event === "done"));
    b = make();
    check("follow-up: it is remembered across a restart", b.lastTask() === "Demo");
    check("follow-up: naming another folder is a new task, not a follow-up", await fail(b, { project: "Plain" }, /another folder is a new task/, [project, join(base, "Plain")]));
    check("follow-up: a folder no longer the builder's is refused", await fail(b, {}, /no longer one of the builder's folders/, []));
    const hooks = join(firstCwd, ".claude"); mkdirSync(hooks, { recursive: true });
    writeFileSync(join(hooks, "settings.json"), JSON.stringify({ hooks: { Stop: [{ hooks: [{ type: "command", command: "sh x.sh" }] }] } }));
    check("follow-up: hooks added in the copy since are refused", await fail(b, {}, /hooks/) && !b.busy());
    rmSync(hooks, { recursive: true, force: true });
    rmSync(file(ids[0]));
    check("follow-up: without Claude Code's session file it is refused, and forgotten", await fail(b, {}, /record of its last task/) && b.lastTask() === null && !existsSync(kept));
    sid = ids[1]; await b.start({ task: "another", project: "Demo" }, [project]); fake(ids[1]); await wait(150);
    sid = ids[2]; await b.start({ task: "and another", project: "Demo" }, [project]); fake(ids[2]); await wait(150);
    check("follow-up: a new task erases the one before's session", !existsSync(file(ids[1])) && existsSync(file(ids[2])) && b.lastTask() === "Demo");
    hold = new Promise(() => {}); sid = ids[1];
    await b.start({ task: "a long one", project: "Demo" }, [project]); fake(ids[1]); await wait(150);
    check("follow-up: a stopped task can be gone on with", b.stop() && b.lastTask() === "Demo" && JSON.parse(readFileSync(kept, "utf8")).id === ids[1] && !existsSync(file(ids[2])));
    hold = null;
    const copyRoot = JSON.parse(readFileSync(kept, "utf8")).copy.root;
    execFileSync("/usr/bin/git", ["worktree", "remove", "--force", copyRoot], { cwd: project, stdio: "pipe" });
    check("follow-up: once its copy is gone, its session goes too, and a follow-up says so", b.lastTask() === null && !existsSync(file(ids[1])) && !existsSync(kept) && await fail(b, {}, /no earlier task/));
    sid = ids[2]; await b.start({ task: "one more", project: "Demo" }, [project]); fake(ids[2]); await wait(150);
    const before = b.lastTask();
    sid = ids[0]; await b.start({ task: "plain", project: "Plain" }, [project, join(base, "Plain")]); await wait(150);
    {
      let o2 = null;
      const unkept = createBuilder({ query: a => { o2 = a.options; return talk(a); }, send: () => {}, setup: () => ({ env: {}, claude: "claude", settings: { permissions: {} } }), models: { sonnet: "s" },
        limits: { maxTurns: 5, maxBudgetUsd: 1 }, closed: () => [], copies, nextId: () => id++, sessions: sessionsDir });
      await unkept.start({ task: "x", project: "Demo" }, [project]); await wait(150);
      check("follow-up: with nowhere to remember it, Claude Code keeps no file of the task", o2?.persistSession === false && o2.sessionId === undefined && unkept.lastTask() === null);
    }
    check("follow-up: in a folder without a copy nothing is kept, and the task before can't be gone on with", before === "Demo" && opts.persistSession === false
      && b.lastTask() === null && !existsSync(file(ids[2])) && !existsSync(kept));
    // Recorded before Claude Code answers: a helper killed mid-task leaves no session unrecorded.
    holdFirst = new Promise(() => {}); sid = ids[1];
    await b.start({ task: "slow", project: "Demo" }, [project]); await wait(100);
    const early = existsSync(kept) ? JSON.parse(readFileSync(kept, "utf8")) : {};
    check("follow-up: the session is recorded at the start, under the id given to Claude Code", early.id === opts.sessionId && /^[0-9a-f-]{36}$/.test(early.id ?? "") && opts.resume === undefined);
    b.stop(); holdFirst = null;
    check("follow-up: stopped before Claude Code said anything, it is still recorded", b.lastTask() === "Demo" && JSON.parse(readFileSync(kept, "utf8")).id === early.id);
    // Two starts at once: one runs, the other is refused.
    const both = await Promise.allSettled([b.start({ task: "one", project: "Demo" }, [project]), b.start({ task: "two", project: "Demo" }, [project])]);
    await wait(200);
    check("follow-up: two starts at once, one runs, the other told it is one at a time", both.filter(r => r.status === "fulfilled").length === 1 && !b.busy()
      && both.some(r => r.status === "rejected" && /one at a time/.test(r.reason.message)));
    // Claude Code gives the resumed session a new id: the new one is kept, the old one goes.
    const was = JSON.parse(readFileSync(kept, "utf8")).id; fake(was);
    sid = ids[2]; await b.start({ task: "also this", follow_up: true }, [project]); fake(ids[2]); await wait(150);
    check("follow-up: a new id on resume is kept and the old file goes", opts.resume === was && JSON.parse(readFileSync(kept, "utf8")).id === ids[2] && !existsSync(file(was)));
    // An erase that can't be done keeps the record, to try again.
    const root = JSON.parse(readFileSync(kept, "utf8")).copy.root;
    broken = true; execFileSync("/usr/bin/git", ["worktree", "remove", "--force", root], { cwd: project, stdio: "pipe" });
    check("follow-up: when the session file can't be removed, the record stays", b.lastTask() === "Demo" && existsSync(kept) && existsSync(file(ids[2])));
    broken = false;
    // The same when the file itself can't be removed.
    chmodSync(join(sessionsDir, "-some-copy"), 0o555);
    const stuck = b.lastTask() === "Demo" && existsSync(kept);
    chmodSync(join(sessionsDir, "-some-copy"), 0o755);
    check("follow-up: a session file that can't be removed keeps the record too", stuck);
    check("follow-up: and it goes once it can", b.lastTask() === null && !existsSync(file(ids[2])) && !existsSync(kept));
    // A kept file that points outside the builder's copies, or is broken, is not taken, and nothing is erased on its word.
    fake(ids[0]);
    writeFileSync(kept, JSON.stringify({ id: ids[0], folder: project, copy: { root: homedir(), cwd: homedir(), gitDir: "/x", source: "/x", branch: "b" } }));
    const t1 = make().lastTask();
    writeFileSync(kept, JSON.stringify({ id: ids[0] }));
    check("follow-up: a kept file outside its copies or broken is not taken, and erases nothing", t1 === null && make().lastTask() === null && existsSync(file(ids[0])));
  }
  {
    // The hand-over: the Terminal script, run here with a stand-in for claude.
    { const { firstFilms } = await import("../first-films.mjs"), out = join(base, "first-films");
      const all = await firstFilms(out), files = readdirSync(out);
      const short = await firstFilms(join(base, "first-short"), { characters: () => [{ id: "a", own: false }, { id: "mine", own: true }], film: async (id, scene) => { if (scene === "appearing") throw new Error("no"); return { name: scene }; } });
      check("first films: every shipped character's idle and arrival film is made; one missing says so",
        all.ok && files.includes("alpaca_idle.json") && files.includes("octopus_appearing.json") && files.length === all.made && !short.ok && short.made === 1, { all, files, short }); }
    const { handOver, terminalScript, shellWord, sweepHandOvers } = await import("../handover.mjs");
    const odd = join(base, "it's a \"folder\" $(touch nope)"); mkdirSync(odd);
    const fakeClaude = join(base, "fake claude"), got = join(base, "got.txt"), dir = join(base, "handover");
    writeFileSync(fakeClaude, `#!/bin/sh\npwd > ${shellWord(got)}\nprintf '%s' "$1" >> ${shellWord(got)}\n`, { mode: 0o755 });
    const brief = "Fix the 'login' bug; see $(touch pwned) and `id` and \"quotes\"\n- second line";
    let script = null;
    await handOver({ where: "terminal", folder: odd, brief, claude: fakeClaude, dir, open: async p => { script = p; return { code: 0, err: "" }; } });
    const modes = [statSync(dir).mode & 0o777, statSync(script).mode & 0o777, statSync(script.replace(/\.command$/, ".txt")).mode & 0o777];
    const text = readFileSync(script, "utf8");
    execFileSync("/bin/sh", [script], { cwd: base, stdio: "pipe" });
    const [where, ...said] = readFileSync(got, "utf8").split("\n");
    check("hand-over: Terminal starts claude in the folder with the brief exactly, nothing in it runs, and the script and brief remove themselves",
      where === realpathSync(odd) && said.join("\n").endsWith(brief) && said[0].startsWith("This work is handed over") && !existsSync(join(base, "pwned")) && !existsSync(join(odd, "nope")) && !existsSync(join(base, "nope"))
      && !existsSync(script) && readdirSync(dir).length === 0 && !text.includes("login"), { where, said });
    check("hand-over: its folder and files are the user's alone", modes[0] === 0o700 && modes[1] === 0o700 && modes[2] === 0o600, modes);
    check("hand-over: a quote in a path stays inside its word", terminalScript({ claude: "/c", folder: "/a'b", briefFile: "/f" }).includes(`cd -- '/a'\\''b'`));
    // The Claude app: one headless turn with the brief (no tools, the user's settings only), then opened there.
    const calls = [], profile = process.env.CLAUDE_CONFIG_DIR; process.env.CLAUDE_CONFIG_DIR = join(base, "a-profile");
    const ok = await handOver({ where: "app", folder: odd, brief, claude: "/c", dir, run: async (file, args, o) => { calls.push({ file, args, o }); return { code: 0, out: "", err: "" }; } });
    if (profile === undefined) delete process.env.CLAUDE_CONFIG_DIR; else process.env.CLAUDE_CONFIG_DIR = profile;
    const [plant, show] = calls, id = plant?.args[plant.args.indexOf("--session-id") + 1];
    check("hand-over: the Claude app gets the brief from one headless turn without tools or project settings, then opens that session",
      ok === "app" && plant.file === "/c" && plant.o.cwd === odd && /^[0-9a-f-]{36}$/.test(id) && plant.args.join(" ").includes("--tools  --setting-sources user --strict-mcp-config")
      && plant.args.at(-1).includes("then wait for me") && plant.args.at(-1).endsWith(brief) && plant.o.env.CA_ASSISTANT === "1" && !("CLAUDE_CONFIG_DIR" in plant.o.env) && !("CA_ASSISTANT" in show.o.env)
      && show.file === "/usr/bin/script" && show.args.join(" ") === `-q /dev/null /c --resume ${id} --desktop` && show.o.cwd === odd && readdirSync(dir).length === 0, calls.map(c => [c.file, c.args.slice(0, 8)]));
    const refused = async (args, re) => { try { await handOver({ folder: odd, claude: "/c", dir, run: async () => ({ code: 0 }), open: async () => ({ code: 0 }), ...args }); return false; } catch (e) { return re.test(e.message); } };
    // Nothing is left behind when a step fails.
    await refused({ where: "terminal", brief, open: async () => ({ code: 1, err: "no Terminal" }) }, /Terminal didn't open/);
    const leftAfterOpen = readdirSync(dir).length;
    const gone = join(base, "gone-folder"), bf = join(dir, "x.txt"), sc = join(dir, "x.command");
    writeFileSync(bf, "brief", { mode: 0o600 }); writeFileSync(sc, terminalScript({ claude: fakeClaude, folder: gone, briefFile: bf }), { mode: 0o700 });
    try { execFileSync("/bin/sh", [sc], { stdio: "pipe" }); } catch { /* it exits: the folder is gone */ }
    const sessions = join(base, "hand-sessions"); let planted = "";
    const twoSteps = await refused({ where: "app", brief, sessions, run: async (file, args) => {
      if (file === "/c") { planted = args[args.indexOf("--session-id") + 1]; mkdirSync(join(sessions, "-f"), { recursive: true }); writeFileSync(join(sessions, "-f", `${planted}.jsonl`), "{}"); return { code: 0 }; }
      return { code: 1, err: "no app" }; } }, /didn't open it: no app/);
    writeFileSync(join(dir, "old.txt"), "x"); execFileSync("/usr/bin/touch", ["-t", "202001010000", join(dir, "old.txt")]); writeFileSync(join(dir, "new.txt"), "y");
    sweepHandOvers(dir);
    check("hand-over: a failed open, a vanished folder or a failed app step leaves nothing behind; an old brief is swept",
      leftAfterOpen === 0 && !existsSync(bf) && !existsSync(sc) && twoSteps && planted && !existsSync(join(sessions, "-f", `${planted}.jsonl`)) && !existsSync(join(dir, "old.txt")) && existsSync(join(dir, "new.txt")));
    check("hand-over: no place chosen, or no brief, or a failed start is refused plainly", await refused({ brief }, /Choose on the card/) && await refused({ where: "terminal", brief: " " }, /brief/)
      && await refused({ where: "app", brief, run: async () => ({ code: 1, err: "not logged in" }) }, /didn't start: not logged in/));
  }
  const broken = [], bad = createBuilder({ query: pretend, send: m => broken.push(m), setup: () => { throw new Error("settings can't be read"); }, models: { sonnet: "s", opus: "o" },
    limits: { maxTurns: 5, maxBudgetUsd: 1 }, closed: () => [], copies, nextId: () => id++ });
  await bad.start({ task: "x", project: "Demo" }, [project]); await wait(100);
  check("a settings file that can't be read ends the task with a report, not the helper", !bad.busy() && broken.some(m => m.event === "failed" && /settings/.test(m.summary)));
  // Real disposable repositories, stand-in Claude queries held on separate cards.
  {
    const other = join(base, "Other"), third = join(base, "Third"), events = [], resolved = [], policies = [];
    const folders = [project, other, third, join(project, "sub"), join(base, "Plain")];
    for (const folder of [other, third]) {
      mkdirSync(folder);
      const local = (...args) => execFileSync("/usr/bin/git", ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", ...args], { cwd: folder });
      local("init", "-q"); local("commit", "--allow-empty", "-qm", "base");
    }
    let pressure = false, conversation = Symbol();
    const pair = createBuilder({
      query: ({ prompt, options }) => ({ async *[Symbol.asyncIterator]() {
        const reply = await options.canUseTool("AskUserQuestion", { questions: [{ question: "Which?" }] });
        resolved.push([prompt, reply.behavior, reply.updatedInput?.answers?.["Which?"]]);
        yield { type: "result", subtype: "success", result: "result " + prompt };
      }, close() {}, interrupt: async () => {} }),
      setup: (copy, model, own, sibling) => {
        policies.push({ cwd: copy.cwd, own, sibling });
        return { env: {}, claude: "claude", settings: builderPolicy(own, [sibling], join(outside, "none.json"), copy) };
      },
      models: { sonnet: "s" }, limits: { maxTurns: 5, maxBudgetUsd: 1 }, copies: join(base, "pair"), closed: () => [],
      conversation: () => conversation, constrained: () => pressure, nextId: () => id++, send: m => events.push(m),
    });
    const start = project => pair.start({ project, task: project }, folders);
    const refused = (project, why) => start(project).then(() => false, e => why.test(e.message));
    const a = await start("Demo");
    pressure = true;
    check("pressure prevents a second job without interrupting the first", await refused("Other", /pressure/) && pair.busy());
    pressure = false;
    check("nested and unisolated tasks wait", await refused("sub", /one at a time/) && await refused("Plain", /Git copies/));
    const b = await start("Other");
    const cards = events.filter(m => m.type === "question"), [first, second] = cards;
    check("two independent copies and no third worker", a.taskId !== b.taskId && pair.tasks().length === 2 && policies[0].sibling === policies[1].own &&
      policies[1].sibling === policies[0].own && policies.every(p => p.cwd.startsWith(p.own + "/")) && await refused("Third", /Two tasks/));
    check("only allowed jobs appear, with outstanding decisions but no question text",
      JSON.stringify(pair.tasks([other])) === JSON.stringify([{ id: b.taskId, project: "Other", waiting: true }]));
    check("a reply bearing the wrong task ID cannot answer the other card",
      first.taskId === a.taskId && second.taskId === b.taskId && !pair.reply({ id: first.id, taskId: b.taskId, answers: {} }));
    check("ambiguous and stale stops are refused", !pair.stop() && !pair.stop("missing") && pair.tasks().length === 2);
    check("stop A cancels only A's card", pair.stop(a.taskId) && !pair.stop(a.taskId) && pair.tasks()[0]?.id === b.taskId &&
      events.filter(m => m.type === "cancel").map(m => m.id).join() === String(first.id));
    pair.reply({ id: second.id, taskId: b.taskId, answers: { "Which?": "blue" } });
    check("answering clears the outstanding decision", pair.tasks()[0]?.waiting === false);
    for (let n = 0; n < 100 && pair.busy(); n++) await wait(20);
    const reports = events.filter(m => m.event === "done");
    check("late result from A is ignored, B alone finishes with B's answer",
      resolved.some(([p,r]) => p === "Demo" && r === "deny") && resolved.some(([p,r,v]) => p === "Other" && r === "allow" && v === "blue")
      && reports.length === 1 && reports[0].taskId === b.taskId && reports[0].summary === "result Other" && !pair.busy());
    const recent = pair.outcomes(folders);
    check("bounded receipts preserve task IDs and exclude all report text",
      recent.length === 2 && recent.some(o => o.id === a.taskId && o.status === "stopped") &&
      JSON.stringify(pair.outcomes([other])) === JSON.stringify([{ id: b.taskId, project: "Other", status: "done" }]));
    conversation = Symbol();
    check("a new conversation has no prior outcome text or IDs", pair.outcomes(folders).length === 0);
    const simultaneous = await Promise.all([start("Demo"), start("Other")]);
    check("simultaneous starts reserve different workers", new Set(simultaneous.map(t => t.taskId)).size === 2 && pair.tasks().length === 2);
    pair.stopAll();
    check("shutdown stops both workers", !pair.busy());

    // Simulate two persisted SDK sessions, a helper restart and a named follow-up.
    const sessions = join(base, "pair-sessions"), kept = join(base, "pair.json"), resumed = [];
    mkdirSync(join(sessions, "fixture"), { recursive: true });
    let owner = "profileA";
    const makePair = () => createBuilder({
      owner: () => owner,
      query: ({ options }) => ({ async *[Symbol.asyncIterator]() {
        const sid = options.resume ?? options.sessionId;
        if (options.resume) resumed.push([options.resume, options.cwd]);
        writeFileSync(join(sessions, "fixture", sid + ".jsonl"), "{}");
        yield { type: "result", subtype: "success", result: "test", session_id: sid };
      }, close() {} }),
      setup: () => ({ env: {}, claude: "claude", settings: {} }),
      models: { sonnet: "s" }, limits: { maxTurns: 5, maxBudgetUsd: 1 }, copies: join(base, "follow"), closed: () => [],
      sessions, keptFile: kept, nextId: () => id++, send: () => {},
    });
    let live = makePair();
    await Promise.all(["Demo", "Other"].map(project => live.start({ project, task: "test" }, folders)));
    for (let n = 0; n < 100 && live.busy(); n++) await wait(20);
    live = makePair();
    const ambiguous = await live.start({ follow_up: true, task: "again" }, folders).then(() => false, e => /Name the project/.test(e.message));
    const target = [kept, kept + ".parallel"].map(path => JSON.parse(readFileSync(path))).find(record => record.folder === other);
    check("two remembered tasks require a named follow-up after restart", live.lastTask() === null && ambiguous && live.resumable().length === 2);
    owner = "profileB";
    const blocked = await live.start({ project: "Other", task: "continue", follow_up: true }, folders).then(() => false, () => true);
    check("another account cannot discover or resume either persisted worker", blocked && live.resumable(folders).length === 0 && !live.lastTask("Demo", folders));
    owner = "profileA";
    const ticket = live.continuation(undefined, [other]);
    check("after a folder is removed only the allowed copy can resume", ticket.project === "Other" && live.resumable([other]).join() === "Other");
    const again = { follow_up: true, task: "again", project: "Other" };
    const stale = await live.start(again, folders, ticket.revision, () => false).then(() => false, e => /request ended/.test(e.message));
    check("a switch during setup cannot launch a worker", stale && !live.busy() && !resumed.length);
    await live.start(again, folders, ticket.revision);
    for (let n = 0; n < 100 && live.busy(); n++) await wait(20);
    check("the named project's ID and working copy are resumed together", resumed.length === 1 && resumed[0][0] === target.id && resumed[0][1] === target.copy.cwd);
    const replaced = live.continuation("Other", folders);
    await live.start({ project: "Other", task: "new request" }, folders);
    for (let n = 0; n < 100 && live.busy(); n++) await wait(20);
    const refusedOld = await live.start(again, folders, replaced.revision).then(() => false, e => /approved task changed/.test(e.message));
    check("a newer job in the same project cannot inherit an earlier click", refusedOld && resumed.length === 1);
  }

  // The conversation can't change its own app or rules; the builder's rules leave its copies writable.
  const mine = policy([]);
  check("own rules: editing the app, settings and hooks is denied", ownRules.every(f => mine.permissions.deny.includes(`Edit(/${f}/**)`) && mine.sandbox.filesystem.denyWrite.includes(f)));
  const h = homedir(), data = `${h}/Library/Application Support/Buddy`;
  check("own rules: Claude Code's folders, skills and hook scripts, login items and Obsidian's plugins are covered",
    [`${h}/.claude/skills/x/run.py`, `${h}/.claude/CLAUDE.md`, `${h}/.claude/plugins/x`, `${h}/Library/LaunchAgents/x.plist`, `${data}/companion.sh`,
      ...readdirSync(h).filter(n => n.startsWith(".claude")).map(n => `${h}/${n}/x`), join(process.env.CA_USER_FOLDER, "..", "local-config", "settings.json")]   // the local engine's configDir (isolate.mjs, check.sh)
      .every(p => ownRules.some(f => p === f || p.startsWith(f + "/"))) && ownRules.some(f => f.endsWith("/.obsidian")));
  const forBuilder = builderRules(`${data}/builds`);
  check("builder rules: only its copies are writable in the app's data folder", !forBuilder.some(f => `${data}/builds/x`.startsWith(f + "/") || f === `${data}/builds`)
    && forBuilder.includes(`${data}/companion.sh`) && forBuilder.includes(`${data}/state.json`) && forBuilder.some(f => f.endsWith("/.claude"))
    && ["config.json", "instructions.md", "notes.md", "scripts", "builder-task.json", "handover"].every(n => forBuilder.includes(`${data}/${n}`)));
  const inSub = builderPolicy(`${data}/builds`, [], join(outside, "none.json"), { root: "/r", cwd: "/r/sub", source: "/s", gitDir: "/g" }).sandbox.filesystem.denyWrite;
  check("builder rules: the Claude Code folder of a copy's sub-folder can't be written from the sandbox either", inSub.includes("/r/sub/.claude") && inSub.includes("/r/.claude"));
  const slim = lean();
  check("lean: no global coding instructions, Claude Code memory, user plugins or coding skills", slim.claudeMdExcludes.includes(`${h}/.claude/CLAUDE.md`) && slim.autoMemoryEnabled === false
    && Object.values(slim.enabledPlugins).every(on => on === false));
  const skills = ownSkills([fileURLToPath(new URL("../../assistant/plugins/conversation", import.meta.url)), fileURLToPath(new URL("../../assistant/plugins/obsidian", import.meta.url)), "/no/such/plugin"]);
  check("skills: only the assistant's own are listed, by plugin and folder name", skills.length >= 8 && skills.every(n => /^assistant(-obsidian)?:/.test(n)) && skills.includes("assistant-obsidian:obsidian-markdown") && skills.includes("assistant:briefing"), { skills });
  check("own rules: reading them stays allowed", !mine.permissions.deny.includes(`Read(/${ownRules[0]}/**)`) && !mine.sandbox.filesystem.denyRead.includes(ownRules[0]));
  check("starting a task asks every time", alwaysAsk.has("mcp__mac__start_task") && !preApproved.includes("mcp__mac__start_task"));
  const out = [], stub = { busy: () => false, start: async () => { throw new Error("should not start"); }, stop: () => false, reply: () => false };
  const bridge = createBridge(m => out.push(m), { builder: stub, instructions: "t" });
  await bridge({ type: "build_stop" });
  check("stopping when nothing runs is answered", out.some(m => m.type === "build" && m.event === "idle"));
} finally {
  // Only what this test made.
  rmSync(base, { recursive: true, force: true }); rmSync(outside, { recursive: true, force: true });
}
// The builder's skills name the repository's files by paths from their own folder: each must lead to something.
{ const skills = new URL("../../assistant/plugins/builder/skills/", import.meta.url), broken = [];
  for (const k of readdirSync(skills)) for (const r of readFileSync(new URL(`${k}/SKILL.md`, skills), "utf8").match(/(?:\.\.\/)+[\w./-]+/g) ?? [])
    if (!existsSync(new URL(`${k}/${r}`, skills))) broken.push(`${k}: ${r}`);
  check("skills: every path the builder's skills give from their folder exists", broken.length === 0, { broken }); }
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
