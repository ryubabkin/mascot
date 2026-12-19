// The builder: a second Claude Code agent that works on a task in a folder the user added, beside
// the conversation. In a git repository it works in its own copy (a worktree on a new branch), where
// its file edits go through without a click; without such a copy edits ask. Commands follow Claude
// Code's defaults: inside the sandbox they run without a click (in a folder without git too, as in
// Claude Code), outside it each one asks unless the user's own allow rule covers it. It runs under the same sandbox and blocked places, plus the project's own instructions,
// hooks and allow rules, as Claude Code would. It never commits, merges or pushes on its own.
import { fileURLToPath } from "node:url";
import { execFile } from "node:child_process";
import { randomUUID } from "node:crypto";
import { existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, realpathSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { basename, dirname, join, relative, resolve, sep } from "node:path";
import { promisify } from "node:util";
import { isClosed } from "./mac-tools.mjs";

const home = homedir();
const expand = p => p.replace(/^~(?=$|\/)/, home);
const within = (path, root) => path === root || path.startsWith(root + sep);

export const instructions = `You are the builder: you work on one task in this folder while the user talks to their desktop assistant, which shows your progress.
- Work only inside your working folder. Don't commit, merge, push or switch branches.
- Create and change files with Edit and Write, not shell commands: edits need no click in your copy. Commands run inside the sandbox without a click; one that needs to leave the sandbox makes the user stop and approve it.
- Plan one pass over related files. Batch independent read-only checks or previews in one sandboxed invocation when the tool supports it. Reuse results until inputs change. Keep installation, external access and changes to permissions separate. Never retry a denied command with a different wrapper.
- The user may be away. When a decision is really theirs, ask it with AskUserQuestion, one short question at a time, and wait. Otherwise choose sensibly and say what you chose.
- A refused action stays refused: don't look for another way to do it.
- Check your work with the project's own tests where you can.
- Finish with a short plain report: what you changed, how you checked it and what the result was, what isn't done or wasn't tried, and any new permission, download or outside service the change needs.`;

// A folder the user added: a real folder under home, and not one that is closed or holds credentials.
export function projectFolder(path, closed) {
  let real;
  try { real = realpathSync(resolve(expand(String(path)))); } catch { throw new Error("That folder doesn't exist."); }
  if (!statSync(real).isDirectory()) throw new Error("That isn't a folder.");
  if (real === home || !within(real, home)) throw new Error("Pick a project folder inside your home folder, not the home folder itself.");
  if ([join(home, "Library"), join(home, ".claude")].some(r => within(real, r)) || relative(home, real).split(sep).some(p => p.startsWith(".")))
    throw new Error("Hidden and system folders aren't built in.");
  if (isClosed(real, closed)) throw new Error("That folder is closed to the assistant.");
  return real;
}

// Which of the added folders was meant: by its path, or by its name.
export function pickProject(wanted, folders) {
  const said = String(wanted ?? "").trim().toLowerCase();
  const exact = folders.filter(f => f.toLowerCase() === said || basename(f).toLowerCase() === said);
  if (exact.length === 1) return exact[0];
  const plain = s => s.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
  const close = folders.filter(f => plain(basename(f)) === plain(said) && plain(said));
  if (close.length === 1) return close[0];
  throw new Error(folders.length ? `The builder may work in these folders: ${folders.map(f => basename(f)).join(", ")}. Say which.`
    : "The builder has no folders yet: add one in Settings, under Builder.");
}

// Git is run outside the sandbox. Its hooks and file-system monitor are switched off here, and a
// repository with filter programs of its own is refused (runsByItself), as those would run at checkout and status.
const quiet = ["-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false"];
const git = async (args, cwd) => (await promisify(execFile)("/usr/bin/git", [...quiet, ...args], { cwd, timeout: 60000, maxBuffer: 4 * 1024 * 1024 })).stdout.trim();

// What in a project would run by itself, outside the sandbox and without a click, after the builder
// had edited files: Claude Code settings beyond a few harmless ones (hooks, helper commands, environment,
// plugins, servers, rules that allow things), and git filters set in the repository. Such projects are
// refused: say what, or null. It is asked of the source folder first and again of the builder's copy,
// which is what Claude Code really reads.
const harmlessSettings = new Set(["$schema", "model", "outputStyle", "includeCoAuthoredBy", "cleanupPeriodDays", "permissions"]);
export async function runsByItself(folder) {
  let top = folder;
  try { top = await git(["rev-parse", "--show-toplevel"], folder); } catch { /* not a repository */ }
  for (const dir of new Set([folder, top]))
    for (const f of ["settings.json", "settings.local.json"]) {
      const path = join(dir, ".claude", f);
      if (!existsSync(path)) continue;
      let settings;
      try { settings = JSON.parse(readFileSync(path, "utf8")); } catch { return `its .claude/${f} can't be read`; }
      if (settings?.hooks && Object.keys(settings.hooks).length) return `it has its own Claude Code hooks (.claude/${f})`;
      const other = Object.keys(settings ?? {}).filter(k => !harmlessSettings.has(k));
      if (other.length) return `its .claude/${f} sets ${other.slice(0, 3).join(", ")}`;
      // Rules that allow would let the builder act without the cards; rules that ask or deny only add cards.
      if ((settings?.permissions?.allow ?? []).length || settings?.permissions?.defaultMode) return `its .claude/${f} allows actions without asking`;
    }
  if (top !== folder || existsSync(join(folder, ".git"))) {
    let filters = "";
    try { filters = await git(["config", "--local", "--get-regexp", "^filter\\."], top); } catch { /* none: git exits 1 */ }
    if (filters) return "its git settings run filter programs";
  }
  return null;
}

// What a command card shows besides the command: the files the builder has changed so far, scripts
// and tests first, since a command may run them.
const runnable = f => /\.(sh|bash|zsh|py|js|mjs|cjs|ts|rb|pl)$|(^|\/)(package\.json|makefile|justfile|dockerfile|.*test.*|.*spec.*)$/i.test(f);
export function changesNote(files) {
  if (!files?.length) return "";
  const names = files.map(l => l.slice(2).trim().replace(/^"|"$/g, "")), first = [...names.filter(runnable), ...names.filter(f => !runnable(f))];
  const shown = first.slice(0, 12).map(f => (runnable(f) ? "⚠ " : "") + f).join("\n");
  return `\n\nChanged by the builder so far (⚠ = can be run):\n${shown}${first.length > 12 ? `\n...and ${first.length - 12} more` : ""}`;
}

export async function makeCopy(folder, into, name) {
  let top, prefix;
  try {
    top = await git(["rev-parse", "--show-toplevel"], folder); prefix = await git(["rev-parse", "--show-prefix"], folder);
    await git(["rev-parse", "--verify", "HEAD"], folder);
  } catch { return null; }        // not a repository, or one with nothing committed
  const dir = join(into, name), branch = `builder/${name}`;
  mkdirSync(into, { recursive: true });
  await git(["worktree", "add", "-b", branch, dir, "HEAD"], top);
  const root = realpathSync(dir);
  // Remembered now: what the copy's own .git file says later is not trusted.
  const gitDir = await git(["rev-parse", "--absolute-git-dir"], root);
  const dirty = (await git(["status", "--porcelain"], top)) !== "";
  return { root, cwd: join(root, prefix), branch, gitDir, source: top, dirty };
}

// A copy that holds nothing (no changes, no commits of its own) is removed with its branch.
async function emptyCopy(root) {
  const status = await git(["status", "--porcelain", "--untracked-files=all"], root);
  // Commits of its own: on its branch and on no other branch of the repository.
  const own = Number(await git(["rev-list", "--count", "HEAD", "--not", "--exclude=builder/*", "--branches"], root).catch(() => "1"));
  return status === "" && own === 0;
}
export async function removeCopy(copy) {
  await git(["worktree", "remove", "--force", copy.root], copy.source);
  await git(["branch", "-D", copy.branch], copy.source).catch(() => {});
}
// Old copies the builder left: those a week old that hold nothing are removed. Any with work in them
// (changes or commits) stay, whatever their age: the user may still want that work.
export async function pruneCopies(into, olderThanDays = 7) {
  if (!existsSync(into)) return [];
  const removed = [];
  for (const name of readdirSync(into)) {
    const root = join(into, name);
    try {
      if (Date.now() - lstatSync(root).mtimeMs < olderThanDays * 86400000) continue;
      const gitFile = join(root, ".git");
      if (!existsSync(gitFile) || !lstatSync(gitFile).isFile()) continue;
      const common = await git(["rev-parse", "--path-format=absolute", "--git-common-dir"], root), source = dirname(common);
      const branch = await git(["rev-parse", "--abbrev-ref", "HEAD"], root);
      if (!branch.startsWith("builder/")) continue;
      if (!(await emptyCopy(root))) continue;
      await removeCopy({ root, source, branch });
      removed.push(name);
    } catch { /* leave anything unexpected alone */ }
  }
  return removed;
}

export async function changedFiles(copy) {
  const out = await git([`--git-dir=${copy.gitDir}`, `--work-tree=${copy.root}`, "status", "--porcelain", "--untracked-files=all"], copy.root);
  return out ? out.split("\n").map(l => l.trim()).filter(Boolean) : [];
}

// May this edit go through without a click? Only a file inside the copy, reached through no link
// that leads out, and not one that changes how git or Claude Code behave.
export function freeEdit(tool, input, copy) {
  if (!copy || !["Edit", "Write", "MultiEdit", "NotebookEdit"].includes(tool)) return false;
  const target = input.file_path ?? input.notebook_path;
  if (typeof target !== "string") return false;
  let at = resolve(copy.cwd, target), rest = [];
  while (!existsSync(at)) {
    try { if (lstatSync(at).isSymbolicLink()) return false; } catch { /* simply not there yet */ }
    rest.unshift(basename(at)); at = dirname(at);
  }
  const real = join(realpathSync(at), ...rest);
  if (!within(real, copy.root) || real === copy.root) return false;
  return !relative(copy.root, real).split(sep).some(p => [".git", ".claude", ".mcp.json"].includes(p.toLowerCase()));
}

const detailOf = (name, input) => name === "Bash" ? String(input.command)
  : Object.entries(input).map(([k, v]) => `${k}: ${typeof v === "string" ? v : JSON.stringify(v)}`).join("\n").slice(0, 4000);

// Claude Code's file of one session (and its folder of subagents), wherever it was kept under projects.
const uuid = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
export function eraseSession(projects, id) {
  if (!uuid.test(String(id))) return;
  let folders = []; try { folders = readdirSync(projects); } catch { return; }
  for (const f of folders) for (const name of [`${id}.jsonl`, id]) {
    try { rmSync(join(projects, f, name), { recursive: true, force: true }); } catch (e) { process.stderr.write(`could not remove a session file: ${e.code ?? e.message}\n`); }
  }
}
const sessionKept = (projects, id) => { try { return readdirSync(projects).some(f => existsSync(join(projects, f, `${id}.jsonl`))); } catch { return false; } };

// setup() gives what every session of the engine starts with: {env, claude, settings}.
// Each worker's last session is kept while its copy exists, so the task can be gone on with ("also add
// tests"); it goes when its copy is gone or the next task starts.
// keptFile remembers which one across restarts: its id and copy, never what was said.
// Each worker owns its SDK session, approval map and worktree. Reserve the
// project before asynchronous setup, including the time spent creating a copy.
export function createBuilder(options) {
  const owner = options.owner ?? (() => undefined);
  const roots = [options.copies, options.copies + "-parallel"];
  const slots = roots.map((root, index) => {
    const slot = { current: null, revision: Symbol() };
    slot.worker = createWorker({
      ...options, copies: root,
      keptFile: index && options.keptFile ? options.keptFile + ".parallel" : options.keptFile,
      setup: (copy, model) => options.setup(copy, model, root, roots[1 - index]),
      send(message) {
        const task = slot.current;
        if (!task) return;
        if (message.event === "started") { slot.outcome = null; task.copy = message.copy; }
        if (["done", "failed", "stopped"].includes(message.event)) {
          // Only the terminal event and references survive. The title, summary
          // and files belong to the report opened in the app.
          slot.outcome = { id: task.id, folder: task.folder, event: message.event,
            owner: task.owner, conversation: task.conversation };
          slot.current = null;
        }
        options.send({ ...message, taskId: task.id, project: basename(task.folder) });
      },
    });
    return slot;
  });
  const active = () => slots.filter(s => s.current);
  const remembered = folders => slots.filter(s => {
    if (s.current) return false;
    const folder = s.worker.lastFolder();
    return folder && (!folders || folders.includes(folder));
  });
  const match = folder => slots.find(s => s.worker.lastFolder() === folder);
  const overlap = (a, b) => within(a, b) || within(b, a);
  return {
    busy: () => active().length > 0,
    tasks: folders => active().filter(s => s.current.owner === owner() && (!folders || folders.includes(s.current.folder)))
      .map(({ current, worker }) => ({ id: current.id, project: basename(current.folder), waiting: worker.waiting() })),
    outcomes: folders => slots.flatMap(({ outcome: o }) =>
      o && o.owner === owner() && o.conversation === options.conversation?.() && folders.includes(o.folder)
        ? [{ id: o.id, project: basename(o.folder), status: o.event }] : []),
    // Opaque, process-local reference. Never put session IDs or worktree paths on the card.
    continuation(project, folders) {
      const kept = remembered(folders);
      if (!project && kept.length > 1) throw new Error("Two tasks can be continued. Name the project on the request.");
      if (!kept.length) throw new Error("No task to continue. Check task_folders again.");
      const folder = pickProject(project || kept[0].worker.lastTask(), folders);
      const slot = kept.find(s => s.worker.lastFolder() === folder);
      if (!slot) throw new Error("No task to continue there. Check task_folders again.");
      return { project: basename(folder), revision: slot.revision };
    },
    lastTask(project, folders) {
      if (project && folders) {
        try { return match(pickProject(project, folders))?.worker.lastTask() ?? null; } catch { return null; }
      }
      const kept = remembered();
      return kept.length === 1 ? kept[0].worker.lastTask() : null;
    },
    resumable: folders => remembered(folders).map(s => s.worker.lastTask()),
    async start(args, folders, approved, current = () => true) {
      const account = owner(), conversation = options.conversation?.();
      let selected, revision;
      if (args.follow_up) {
        const kept = remembered(approved ? folders : undefined);
        if (kept.length > 1 && !args.project) throw new Error("Name the project to continue one of the two tasks.");
        selected = approved ? kept.find(s => s.revision === approved)
          : args.project && kept.length > 1 ? match(pickProject(args.project, folders)) : kept[0];
        revision = selected?.revision;
        if (approved && !selected) throw new Error("The approved task changed. Check task_folders again.");
        if (!selected) throw new Error("The builder has no earlier task in a separate copy to go on with: start a new task.");
      }
      const folder = selected?.worker.lastFolder() ?? projectFolder(pickProject(args.project, folders), options.closed());
      if (selected && !folders.includes(folder)) throw new Error("That project is no longer one of the builder's folders.");
      const common = await git(["rev-parse", "--path-format=absolute", "--git-common-dir"], folder).then(p => realpathSync(p)).catch(() => null);
      const committed = common && await git(["rev-parse", "--verify", "HEAD"], folder).catch(() => null);
      if (selected && (selected.revision !== revision || selected.worker.lastFolder() !== folder)) throw new Error("The earlier task changed. Check the folders again.");
      if (!current() || account !== owner()) throw new Error("That request ended.");
      const running = active();
      if (running.some(s => overlap(folder, s.current.folder) || (common && common === s.current.common)))
        throw new Error("Overlapping projects run one at a time. Wait for the other task to finish.");
      if (running.length >= 2) throw new Error("Two tasks are already running.");
      if (running.length && options.constrained?.()) throw new Error("The Mac is under pressure. Wait for the current task to finish.");
      if (running.length && (!committed || running.some(s => !s.current.committed || s.current.copy === false)))
        throw new Error("Parallel tasks need separate Git copies. Run this task on its own.");
      const slot = selected ?? match(folder) ?? slots.find(s => !s.current);
      if (slot.current) throw new Error("This project runs one task at a time.");
      const task = { owner: account, conversation, id: randomUUID().slice(0, 8), folder, common, committed };
      slot.revision = Symbol();
      slot.current = task;
      try {
        const result = await slot.worker.start(args, folders, () => account === owner() && current() && slot.current === task &&
          (active().length === 1 || !options.constrained?.()), () => active().length === 1);
        return { ...result, taskId: task.id };
      } catch (error) {
        if (slot.current === task) slot.current = null;
        throw error;
      }
    },
    stop(id) {
      const running = active();
      const slot = id == null ? (running.length === 1 ? running[0] : null) : running.find(s => s.current.id === id);
      return slot?.worker.stop() ?? false;
    },
    stopAll() { for (const slot of active()) slot.worker.stop(); },
    reply(m) { return slots.some(s => s.current?.owner === owner() && (!m.taskId || s.current?.id === m.taskId) && s.worker.reply(m)); },
  };
}

function createWorker({ query, send, owner = () => undefined, setup, models, limits, closed, copies, nextId, keptFile = null, sessions = null }) {
  let job = null;
  const projectsDir = () => typeof sessions === "function" ? sessions() : sessions ?? join(setup(null).env.CLAUDE_CONFIG_DIR ?? join(home, ".claude"), "projects");
  // The kept file is read back with care: only a copy under the builder's own folder of copies is taken.
  const sound = r => {
    if (!uuid.test(String(r?.id)) || typeof r.folder !== "string" || !["root", "cwd", "gitDir", "source", "branch"].every(k => typeof r.copy?.[k] === "string")) return false;
    const into = existsSync(copies) ? realpathSync(copies) : resolve(copies), root = r.copy.root;
    return root === resolve(root) && within(root, into) && root !== into && within(resolve(r.copy.cwd), root) && (!existsSync(root) || realpathSync(root) === root);
  };
  let last = null;      // {id, folder, copy}
  const saveLast = () => {
    if (!keptFile) return;
    try {
      if (!last) { rmSync(keptFile, { force: true }); return; }
      writeFileSync(`${keptFile}.tmp`, JSON.stringify(last), { mode: 0o600 }); renameSync(`${keptFile}.tmp`, keptFile);
    } catch (e) { process.stderr.write(`builder: could not save the last task: ${e.message}\n`); }
  };
  // Its session file goes, now and again a little later, after a closing session has written its last. The
  // record goes only once the file is gone: one that can't be removed now is tried again later.
  const forget = () => {
    if (!last) return true;
    // Never remove a different account's SDK history on this account's behalf.
    if (last.owner !== owner()) return false;
    let dir; try { dir = projectsDir(); } catch (e) { process.stderr.write(`builder: no sessions folder: ${e.message}\n`); return false; }
    const id = last.id;
    eraseSession(dir, id); setTimeout(() => eraseSession(dir, id), 4000).unref?.();
    if (sessionKept(dir, id)) return false;
    last = null; saveLast(); return true;
  };
  // Its copy gone (removed by the user, or pruned): its session goes too.
  const sweep = () => { if (last && !existsSync(last.copy.root)) forget(); };
  // Recorded as soon as its id is known, so a helper that is killed mid-task leaves nothing unrecorded.
  const keep = mine => {
    if (!mine.copy || !mine.sessionId || !keptFile) return;
    if (last && last.id !== mine.sessionId && !forget()) process.stderr.write("builder: an earlier task's session file could not be removed\n");
    last = { id: mine.sessionId, owner: mine.owner, folder: mine.folder, copy: mine.copy }; saveLast();
  };
  try {
    if (keptFile && existsSync(keptFile)) {
      const r = JSON.parse(readFileSync(keptFile, "utf8"));
      if (sound(r)) last = r;
      // Not taken, and nothing is erased on its word: its id may not be the builder's.
      else { process.stderr.write("builder: the kept last task was not taken\n"); saveLast(); }
    }
  } catch { /* none kept */ }
  sweep();
  const pending = new Map();      // id -> resolve({allow, session, answers}); kept apart from the conversation's

  const ask = (message, signal) => new Promise(done => {
    const id = nextId();
    const finish = reply => { if (pending.delete(id)) done(reply); };
    pending.set(id, finish);
    signal?.addEventListener("abort", () => { if (!pending.has(id)) return; send({ type: "cancel", id }); finish({ allow: false }); });
    send({ ...message, id, builder: true });
  });
  const withdraw = () => { for (const [id, finish] of [...pending]) { send({ type: "cancel", id }); finish({ allow: false }); } };
  const report = (event, more = {}) => send({ type: "build", event, ...more });

  const canUseTool = mine => async (name, input, { signal, suggestions = [], agentID } = {}) => {
    if (job !== mine) return { behavior: "deny", message: "The task was stopped." };
    if (name === "AskUserQuestion") {
      const reply = await ask({ type: "question", questions: input.questions }, signal);
      return job === mine && reply.answers ? { behavior: "allow", updatedInput: { ...input, answers: reply.answers } } : { behavior: "deny", message: "The user did not answer." };
    }
    if (freeEdit(name, input, mine.copy)) return { behavior: "allow", updatedInput: input };
    const unsandboxed = input.dangerouslyDisableSandbox === true;
    // Outside the sandbox each run asks again: the files it runs may have changed meanwhile.
    const forSession = unsandboxed ? [] : suggestions.filter(s => s.type === "addRules" && s.behavior === "allow").map(s => ({ ...s, destination: "session" }));
    const changes = name === "Bash" && mine.copy ? changesNote(await changedFiles(mine.copy).catch(() => null)) : "";
    if (job !== mine) return { behavior: "deny", message: "The task was stopped." };
    const reply = await ask({ type: "permission", tool: name, detail: detailOf(name, input) + changes, subagent: Boolean(agentID), unsandboxed,
      sessionRule: forSession.flatMap(s => s.rules.map(r => r.ruleContent ? `${r.toolName}(${r.ruleContent})` : r.toolName)).join(", ") }, signal);
    return job === mine && reply.allow ? { behavior: "allow", updatedInput: input, ...(reply.session && forSession.length ? { updatedPermissions: forSession } : {}) }
      : { behavior: "deny", message: "The user declined this action. Do not retry or work around it." };
  };

  async function run(mine, task) {
    const { env, claude, settings } = setup(mine.copy, models[mine.model] ? mine.model : null);
    // Its limits and permission mode are given again on every run, a follow-up's too.
    const q = query({ prompt: task, options: {
      cwd: mine.copy?.cwd ?? mine.folder, env, model: models[mine.model], pathToClaudeCodeExecutable: claude,
      canUseTool: canUseTool(mine), permissionMode: "default", maxTurns: limits.maxTurns, maxBudgetUsd: limits.maxBudgetUsd,
      systemPrompt: { type: "preset", preset: "claude_code", append: instructions },
      // "project": its CLAUDE.md, hooks and allow rules apply, as in Claude Code. No MCP servers of its own.
      settingSources: ["user", "project"], settings, strictMcpConfig: true, mcpServers: {},
      // Kept only in a copy, where it can be gone on with; in the folder itself a task is one run.
      persistSession: Boolean(mine.copy && keptFile), ...(mine.resume ? { resume: mine.resume } : mine.sessionId ? { sessionId: mine.sessionId } : {}),
      // Skills for work on the assistant itself (make-character): its own, whatever the user's setup.
      plugins: [{ type: "local", path: fileURLToPath(new URL("../assistant/plugins/builder", import.meta.url)) }], stderr: d => process.stderr.write(d),
    } });
    mine.q = q;
    let result = null;
    try {
      for await (const m of q) {
        if (job !== mine) return;
        // Claude Code may give a resumed session a new id: the new one is kept, the old one goes.
        if (m.session_id && mine.copy && keptFile && m.session_id !== mine.sessionId) { mine.sessionId = m.session_id; keep(mine); }
        if (m.type === "assistant")
          for (const b of m.message.content) if (b.type === "server_tool_use" && b.name === "advisor") report("step", { step: "Advisor" });
          else if (b.type === "tool_use") {
            const what = String(b.input.description ?? b.input.file_path ?? b.input.pattern ?? b.input.command ?? "");
            report("step", { step: `${b.name}${what ? ": " + basename(what.split("\n")[0]).slice(0, 80) : ""}` });
          }
        if (m.type === "result") { result = m; break; }
      }
      if (!result) throw new Error("the builder's session ended early");
    } catch (e) {
      if (job !== mine) return;
      result = { subtype: "error", is_error: true, result: String(e.message ?? e) };
    }
    if (job !== mine) return;
    let files = null;
    if (mine.copy) files = await changedFiles(mine.copy).catch(() => null);
    if (job !== mine) return;
    job = null; withdraw(); q.close?.(); keep(mine);
    const ok = result.subtype === "success" && !result.is_error;
    const limit = { error_max_turns: "It reached its limit of steps.", error_max_budget_usd: "It reached its spending limit." }[result.subtype];
    report(ok ? "done" : "failed", { ...about(mine), summary: String(ok ? result.result : limit ?? result.result ?? result.errors?.join("; ") ?? result.subtype).slice(0, 6000),
      files: files?.slice(0, 40) ?? [], more: Math.max(0, (files?.length ?? 0) - 40), listed: files !== null, cost: result.total_cost_usd ?? 0, turns: result.num_turns ?? 0 });
  }

  const about = j => ({ project: basename(j.folder), folder: j.copy?.cwd ?? j.folder, copy: Boolean(j.copy), branch: j.copy?.branch ?? "", model: j.model, dirty: j.copy?.dirty === true });

  // The last task can be gone on with: its copy is still there, its folder still the builder's, and Claude Code still has its session.
  function followable(folders) {
    sweep();
    if (!last || last.owner !== owner()) throw new Error("The builder has no earlier task in a separate copy to go on with: start a new task.");
    const name = basename(last.folder);
    if (!folders.includes(last.folder)) throw new Error(`${name} is no longer one of the builder's folders, so its last task can't be gone on with.`);
    projectFolder(last.folder, closed());
    let dir; try { dir = projectsDir(); } catch { dir = null; }
    if (!dir || !sessionKept(dir, last.id)) { forget(); throw new Error(`The builder's record of its last task in ${name} is gone: start a new task.`); }
    return last;
  }

  function begin(mine, text) {
    const followUp = Boolean(mine.resume);
    report("started", { ...about(mine), task: text.slice(0, 300), ...(followUp ? { followUp } : {}) });
    run(mine, text).catch(e => {
      if (job !== mine) return;
      job = null; withdraw();
      report("failed", { ...about(mine), summary: String(e.message ?? e).slice(0, 600), files: [], more: 0, listed: false, cost: 0, turns: 0 });
    });
    return { ...about(mine), followUp };
  }

  return {
    busy: () => job !== null,
    waiting: () => pending.size > 0,
    // The project of the task a follow-up would go on with, or null.
    lastFolder: () => { sweep(); return last?.owner === owner() ? last?.folder : undefined; },
    lastTask: () => { sweep(); return last && last.owner === owner() ? basename(last.folder) : null; },
    // Resolves once the work has begun; the rest is reported as it happens.
    async start({ task, project, model = "sonnet", follow_up: followUp = false }, folders, canStart, allowDirect) {
      if (job) throw new Error("The builder is already working on a task: one at a time.");
      const text = String(task ?? "").trim();
      if (!text || text.length > 4000) throw new Error("Describe the task in a few sentences.");
      if (!Object.hasOwn(models, model)) throw new Error("The builder uses Sonnet, Opus or Fable.");
      if (followUp) {
        const was = followable(folders);
        if (project && pickProject(project, folders) !== was.folder) throw new Error(`The builder's last task was in ${basename(was.folder)}: work in another folder is a new task.`);
        // The copy is what Claude Code reads: its settings are checked again, as they may have changed since.
        const risky = await runsByItself(was.copy.cwd);
        if (risky) throw new Error(`The builder doesn't go on in ${basename(was.folder)}: in its copy ${risky}, which would run outside the sandbox without a click.`);
        if (job) throw new Error("The builder is already working on a task: one at a time.");
        if (!canStart()) throw new Error("Wait for the other task to finish.");
        return begin(job = { owner: was.owner, folder: was.folder, model, copy: was.copy, q: null, resume: was.id, sessionId: was.id }, text);
      }
      const folder = projectFolder(pickProject(project, folders), closed());
      const risky = await runsByItself(folder);
      if (risky) throw new Error(`The builder doesn't work in ${basename(folder)}: ${risky}, which would run its edits outside the sandbox without a click.`);
      if (job) throw new Error("The builder is already working on a task: one at a time.");
      const mine = job = { owner: owner(), folder, model, copy: null, q: null };
      try {
        // To the second for reading, plus a few random letters so two tasks never share a name.
        const stamp = new Date().toISOString().replace(/\D/g, "").slice(0, 14) + "-" + Math.random().toString(36).slice(2, 6);
        mine.copy = await makeCopy(folder, copies, `${basename(folder).toLowerCase().replace(/[^a-z0-9]+/g, "-").slice(0, 30) || "project"}-${stamp}`);
      } catch (e) { if (job === mine) job = null; throw new Error(`I couldn't make a separate copy to work in: ${e.stderr?.trim() || e.message}`); }
      if (job !== mine) throw new Error("The task was stopped.");
      if (!canStart() || (!mine.copy && !allowDirect())) {
        job = null;
        if (mine.copy) await removeCopy(mine.copy);
        throw new Error("Wait for the other task to finish before starting this one.");
      }
      // The copy is what Claude Code reads: checked again there.
      const riskyCopy = mine.copy && await runsByItself(mine.copy.cwd);
      if (job !== mine) throw new Error("The task was stopped.");
      if (riskyCopy || !canStart()) {
        await removeCopy(mine.copy).catch(() => {});
        if (job === mine) job = null;
        if (!riskyCopy) throw new Error("Wait for the other task to finish.");
        throw new Error(`The builder doesn't work in ${basename(folder)}: in its last commit ${riskyCopy}, which would run outside the sandbox without a click.`);
      }
      if (job !== mine) throw new Error("The task was stopped.");
      if (!forget()) process.stderr.write("builder: an earlier task's session file could not be removed\n");      // only the latest task can be gone on with
      if (mine.copy && keptFile) { mine.sessionId = randomUUID(); keep(mine); }
      pruneCopies(copies).then(sweep, e => process.stderr.write(`builder: pruning old copies: ${e.message}\n`));
      return begin(mine, text);
    },
    stop() {
      const mine = job;
      if (!mine) return false;
      job = null; withdraw();
      mine.q?.interrupt?.().catch(() => {}); mine.q?.close?.();
      report("stopped", about(mine));
      return true;
    },
    // The app's reply to one of the builder's cards. False if the card isn't the builder's.
    reply(m) { const finish = pending.get(m.id); finish?.(m); return Boolean(finish); },
  };
}
