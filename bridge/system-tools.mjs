// How the Mac is doing: battery, memory, disk, heat, the processor and graphics, and which apps use
// the most of them, read without admin rights. The parsing is kept apart from the reading so the
// tests can feed it made-up output. Quitting is the app's job (it can ask an app to quit politely);
// what may be quit at all is decided here and checked again when it happens.
import { execFile } from "node:child_process";
import { totalmem, uptime } from "node:os";
import { basename } from "node:path";
import { promisify } from "node:util";

const exec = promisify(execFile);
const out = (cmd, args, timeout = 8000) => exec(cmd, args, { timeout, maxBuffer: 16e6 }).then(r => r.stdout, () => "");

// ---- Parsing

// "896M", "7504K+", "1.2G" (top's memory column) in bytes.
export function bytes(s) {
  const m = /^([\d.]+)([BKMGT])?/i.exec(String(s).trim());
  if (!m) return 0;
  return Math.round(Number(m[1]) * 1024 ** "BKMGT".indexOf((m[2] ?? "B").toUpperCase()));
}

export function size(n) {
  if (n >= 1024 ** 3) return `${(n / 1024 ** 3).toFixed(n >= 10 * 1024 ** 3 ? 0 : 1)} GB`;
  return `${Math.round(n / 1024 ** 2)} MB`;
}

// top -l 2 -stats pid,cpu,mem,power: the second sample is the one measured over the interval.
export function parseTop(text) {
  const parts = text.split(/^PID\s.*$/m), last = parts[parts.length - 1] ?? "", rows = new Map();
  for (const line of last.split("\n")) {
    const m = /^\s*(\d+)\s+([\d.]+)\s+(\S+)\s+([\d.]+)\s*$/.exec(line);
    if (m) rows.set(Number(m[1]), { cpu: Number(m[2]), memory: bytes(m[3]), energy: Number(m[4]) });
  }
  return rows;
}

// ps -Ao pid=,ppid=,uid=,rss=,comm=: the command is the full path and may hold spaces.
export function parsePs(text) {
  const rows = [];
  for (const line of text.split("\n")) {
    const m = /^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(.+?)\s*$/.exec(line);
    if (m) rows.push({ pid: Number(m[1]), ppid: Number(m[2]), uid: Number(m[3]), rss: Number(m[4]) * 1024, path: m[5] });
  }
  return rows;
}

// ioreg's graphics clients: each names its process and how much GPU time it has used (nanoseconds).
export function parseGpu(text) {
  const used = new Map();
  let pid = null;
  for (const line of text.split("\n")) {
    const creator = /"IOUserClientCreator" = "pid (\d+),/.exec(line);
    if (creator) { pid = Number(creator[1]); continue; }
    if (pid !== null && /"AppUsage"/.test(line))
      for (const m of line.matchAll(/"accumulatedGPUTime"=(\d+)/g)) used.set(pid, (used.get(pid) ?? 0) + Number(m[1]));
  }
  return used;
}

// The outermost app a process belongs to: Chrome's helpers count as Chrome.
export function appOf(path) {
  const m = /^(.*?\/([^/]+)\.app)(?:\/|$)/.exec(path);
  return m ? { key: m[1], name: m[2], bundle: m[1] } : { key: path, name: basename(path), bundle: null };
}

// Parts of macOS the user shouldn't quit from here, even when they run as the user.
const vital = new Set(["Finder", "Dock", "SystemUIServer", "ControlCenter", "loginwindow", "WindowServer", "NotificationCenter", "Spotlight", "launchd", "kernel_task"]);
export function protectedReason(group, { uid, own }) {
  if (group.processes.some(p => own.has(p.pid))) return "this is the assistant itself";
  if (group.processes.some(p => p.uid !== uid)) return "it belongs to macOS or another user";
  if (vital.has(group.name)) return "macOS needs it";
  if (/^\/(?:System|usr|bin|sbin|Library\/Apple)\//.test(group.key) || /^\/System\//.test(group.bundle ?? "")) return "it is part of macOS";
  return null;
}

// The assistant's own processes: the app, this helper and everything they started.
export function ownTree(rows, roots) {
  roots = roots.filter(r => r > 1);         // never launchd: everything descends from it
  const own = new Set(roots), children = new Map();
  for (const r of rows) children.set(r.ppid, [...(children.get(r.ppid) ?? []), r.pid]);
  const stack = [...roots];
  while (stack.length) for (const c of children.get(stack.pop()) ?? []) if (!own.has(c)) { own.add(c); stack.push(c); }
  return own;
}

// Processes put together by app, with their totals and whether the user may quit them.
export function groupProcesses(rows, top, gpu, { uid, own, gpuSeconds = 1 }) {
  const groups = new Map();
  for (const r of rows) {
    const app = appOf(r.path), t = top.get(r.pid);
    const g = groups.get(app.key) ?? { ...app, processes: [], cpu: 0, memory: 0, energy: 0, gpu: 0 };
    g.processes.push(r);
    g.cpu += t?.cpu ?? 0; g.memory += t?.memory ?? r.rss; g.energy += t?.energy ?? 0;
    g.gpu += (gpu.get(r.pid) ?? 0) / (gpuSeconds * 1e9) * 100;
    groups.set(app.key, g);
  }
  // An app is locked if any of its parts is. Same-named background processes are separate programs:
  // the group is locked only if all are, and each one keeps its own reason for a stop by pid.
  return [...groups.values()].map(g => {
    const processes = g.processes.map(p => ({ ...p, locked: protectedReason({ ...g, processes: [p] }, { uid, own }) }));
    const locked = g.bundle ? protectedReason(g, { uid, own }) : processes.every(p => p.locked) ? processes[0].locked : null;
    return { ...g, processes, cpu: Math.round(g.cpu), energy: Math.round(g.energy), gpu: Math.min(100, Math.round(g.gpu)), locked };
  });
}

export function parseBattery(text) {
  const m = /(\d+)%;\s*([^;]+);/.exec(text);
  if (!m) return null;
  return { percent: Number(m[1]), onPower: /AC Power/.test(text), state: m[2].trim(), remaining: /(\d+:\d+) remaining/.exec(text)?.[1] ?? null };
}

// ---- Reading

const pause = ms => new Promise(r => setTimeout(r, ms));
const gpuNow = () => out("/usr/sbin/ioreg", ["-r", "-d", "1", "-w", "0", "-c", "AGXDeviceUserClient"]).then(parseGpu);

export async function readProcesses({ roots = [process.pid, process.ppid], sample = true } = {}) {
  const mine = r => !(r.ppid === process.pid && /\/(?:top|ps|ioreg)$/.test(r.path));    // this reading's own commands
  if (!sample) {
    const rows = parsePs(await out("/bin/ps", ["-Ao", "pid=,ppid=,uid=,rss=,comm="])).filter(mine);
    return groupProcesses(rows, new Map(), new Map(), { uid: process.getuid(), own: ownTree(rows, roots) });
  }
  const gpuBefore = await gpuNow(), started = Date.now();
  const [topText, psText] = await Promise.all([
    out("/usr/bin/top", ["-l", "2", "-s", "1", "-o", "cpu", "-n", "2000", "-stats", "pid,cpu,mem,power"], 15000),
    out("/bin/ps", ["-Ao", "pid=,ppid=,uid=,rss=,comm="]),
  ]);
  const gpuAfter = await gpuNow(), seconds = Math.max(0.5, (Date.now() - started) / 1000);
  const gpu = new Map([...gpuAfter].map(([pid, t]) => [pid, Math.max(0, t - (gpuBefore.get(pid) ?? t))]));
  const rows = parsePs(psText).filter(mine);
  // top failed (or was too slow): processor and energy are unknown, not zero.
  if (!topText.trim()) return groupProcesses(rows, new Map(), gpu, { uid: process.getuid(), own: ownTree(rows, roots), gpuSeconds: seconds }).map(g => ({ ...g, unmeasured: true }));
  return groupProcesses(rows, parseTop(topText), gpu, { uid: process.getuid(), own: ownTree(rows, roots), gpuSeconds: seconds });
}

export async function readSystem() {
  const [batt, pressure, swap, df, therm, accel] = await Promise.all([
    out("/usr/bin/pmset", ["-g", "batt"]), out("/usr/bin/memory_pressure", ["-Q"]), out("/usr/sbin/sysctl", ["-n", "vm.swapusage"]),
    out("/bin/df", ["-k", "/System/Volumes/Data"]), out("/usr/bin/pmset", ["-g", "therm"]),
    out("/usr/sbin/ioreg", ["-r", "-d", "1", "-w", "0", "-c", "IOAccelerator"]),
  ]);
  const disk = df.trim().split("\n")[1]?.split(/\s+/) ?? [];
  const swapUsed = /used = ([\d.]+)M/.exec(swap)?.[1];
  return {
    battery: parseBattery(batt),
    memoryFree: Number(/free percentage: (\d+)%/.exec(pressure)?.[1] ?? NaN),
    memoryTotal: totalmem(),
    swapUsed: swapUsed ? Number(swapUsed) * 1024 ** 2 : null,
    diskFree: disk[3] ? Number(disk[3]) * 1024 : null, diskTotal: disk[1] ? Number(disk[1]) * 1024 : null,
    hot: Number(/CPU_Speed_Limit\s*=\s*(\d+)/.exec(therm)?.[1] ?? 100) < 100 || /warning level\s*=\s*[1-9]/i.test(therm),
    gpuBusy: Number(/"Device Utilization %"=(\d+)/.exec(accel)?.[1] ?? NaN),
    uptimeDays: uptime() / 86400,
  };
}

// ---- Describing

export const by = {
  cpu: (a, b) => b.cpu - a.cpu, memory: (a, b) => b.memory - a.memory, energy: (a, b) => b.energy - a.energy, gpu: (a, b) => b.gpu - a.gpu,
};

// The heaviest apps: the top few by each measure, so a memory hog that is idle still shows.
export function heaviest(groups, sort = "cpu", count = 12) {
  if (sort !== "all") return [...groups].sort(by[sort]).slice(0, count);
  const picked = new Set([...groups].sort(by.cpu).slice(0, 6).concat([...groups].sort(by.memory).slice(0, 6), [...groups].sort(by.energy).slice(0, 3), [...groups].sort(by.gpu).filter(g => g.gpu > 0).slice(0, 3)));
  return [...picked].sort((a, b) => b.cpu + b.memory / 2 ** 28 - (a.cpu + a.memory / 2 ** 28));
}

export function describeSystem(s) {
  const parts = [];
  if (s.battery) parts.push(`Battery ${s.battery.percent}%, ${s.battery.onPower ? `on the power adapter (${s.battery.state})` : "on battery"}.`);
  if (!Number.isNaN(s.memoryFree)) parts.push(`Memory: ${s.memoryFree}% free of ${size(s.memoryTotal)}${s.swapUsed !== null ? `, ${size(s.swapUsed)} swapped to disk` : ""}.`);
  if (s.diskFree !== null) parts.push(`Disk: ${size(s.diskFree)} free of ${size(s.diskTotal)}.`);
  parts.push(s.hot ? "The Mac is hot and slowing itself down." : "Temperature: normal.");
  if (!Number.isNaN(s.gpuBusy)) parts.push(`Graphics busy ${s.gpuBusy}%.`);
  parts.push(`Last restart ${s.uptimeDays < 1 ? "today" : `${Math.floor(s.uptimeDays)} days ago`}.`);
  return parts.join(" ");
}

export function describeGroup(g) {
  const many = g.processes.length > 1 ? ` (${g.processes.length} processes)` : ` (pid ${g.processes[0].pid})`;
  const use = g.unmeasured ? "processor and energy not measured (the reading failed)" : `processor ${g.cpu}% of one core`;
  return `${g.name}${many}: ${use}, memory ${size(g.memory)}${g.unmeasured ? "" : `, energy impact ${g.energy}`}${g.gpu ? `, graphics ${g.gpu}%` : ""}; ${g.locked ? `can't quit: ${g.locked}` : g.bundle ? "an app the user may quit" : "a background process the user may stop"}`;
}

// ---- Quitting: what the card shows, and the check made again just before it happens.

export function findGroup(groups, which) {
  const w = String(which).trim(), pid = /^\d+$/.test(w) ? Number(w) : null;
  if (pid !== null) {
    const g = groups.find(g => g.processes.some(p => p.pid === pid));
    // A pid inside an app stands for the whole app; a lone process for itself.
    if (!g || g.bundle) return g;
    const p = g.processes.find(p => p.pid === pid);
    return { ...g, processes: [p], locked: p.locked };
  }
  const low = w.toLowerCase().replace(/\.app$/, "");
  const same = groups.filter(g => g.name.toLowerCase() === low);
  if (same.length === 1) return same[0];
  if (same.length > 1) throw new Error(`Several processes are called ${w}: give the pid of the one to stop (${same.flatMap(g => g.processes.map(p => p.pid)).slice(0, 8).join(", ")}).`);
  throw new Error(`Nothing called ${w} is running.`);
}

export function quitPlan(groups, which, force) {
  const g = findGroup(groups, which);
  if (!g) throw new Error(`No process ${which} is running.`);
  if (g.locked) throw new Error(`${g.name} can't be quit from here: ${g.locked}.`);
  if (!g.bundle && g.processes.length > 1) throw new Error(`${g.processes.length} processes are called ${g.name}: give the pid of the one to stop (${g.processes.map(p => p.pid).slice(0, 8).join(", ")}).`);
  return { name: g.name, bundle: g.bundle, pids: g.processes.map(p => p.pid), paths: g.processes.map(p => p.path), force: Boolean(force),
    card: `${force ? "Force quit" : "Quit"} ${g.name}${g.bundle ? "" : ` (pid ${g.processes[0].pid})`}\nMemory ${size(g.memory)}\n${force ? "Unsaved work in it will be lost." : g.bundle ? "It may ask to save first." : "It is asked to stop."}` };
}

// When each process started: with its id, this tells a process from a later one that got the same id.
export async function startTimes(pids) {
  if (!pids.length) return {};
  const text = await out("/bin/ps", ["-o", "pid=,lstart=", "-p", pids.join(",")]);
  return Object.fromEntries(text.split("\n").map(l => /^\s*(\d+)\s+(.+?)\s*$/.exec(l)).filter(Boolean).map(m => [Number(m[1]), m[2]]));
}

// The processes the card showed are the ones about to be quit: the same ids, started at the same times.
export function samePlan(approved, now, nowStarts) {
  const ids = p => [...p].sort((a, b) => a - b).join();
  return Boolean(approved) && ids(approved.pids) === ids(now.pids) && now.pids.every(p => approved.starts[p] && approved.starts[p] === nowStarts[p]);
}
