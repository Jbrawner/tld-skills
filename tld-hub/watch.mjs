#!/usr/bin/env node
// Watches a hub's lanes and pull requests with no model use, and exits when the hub is needed.
// The hub runs it as a background command, so the exit is what wakes the hub.
//
//   node watch.mjs --dir <state folder>          watch until something needs the hub
//   node watch.mjs --dir <state folder> --once   print what changed now, and count it as read
//
// Reads <dir>/watch.json (tld-hub/SKILL.md, "The watcher", lists its settings). Writes only
// watch-seen.json (what the hub has been told) and watch.pid in that folder.
// Output: one change per line, "<EVENT>\t<lane or PR>\t<detail>".
// Exit code: 0 something to read, 2 bad settings, 3 already running.
import { execFile, execFileSync } from "node:child_process";
import { closeSync, fstatSync, openSync, readFileSync, readSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { promisify } from "node:util";

const run = promisify(execFile);
const SECOND = 1000;
const MINUTE = 60 * SECOND;
const DEFAULTS = { settleSeconds: 120, pollSeconds: 30, backupMinutes: 120, githubOutageMinutes: 15, ignorePrs: [], deadline: null };
const REQUIRED = ["repo", "lanes", "requiredChecks", "stallMinutes", "safetyPattern"];
const LOOPING_TURNS = 3;
// The wordings the app uses when it starts background work or moves work there.
const STARTED = [
  /^Command running in background with ID: (\w+)/m,
  /^Monitor started \(task (\w+)/m,
  /^Async agent launched[\s\S]*?^agentId: (\w+)/m,
  /^(?:Command|MCP tool) .*moved to the background (?:\(ID: |as task )(\w+)/m,
];

const args = process.argv.slice(2);
const dir = args[args.indexOf("--dir") + 1];
if (!args.includes("--dir") || !dir) fail("usage: node watch.mjs --dir <state folder> [--once]");
const once = args.includes("--once");
const seenPath = join(dir, "watch-seen.json");
const pidPath = join(dir, "watch.pid");

function fail(message) {
  console.error(message);
  process.exit(2);
}

function readSettings() {
  const settings = { ...DEFAULTS, ...JSON.parse(readFileSync(join(dir, "watch.json"), "utf8")) };
  const missing = REQUIRED.filter((key) => settings[key] === undefined || settings[key] === "");
  if (missing.length) throw new Error(`watch.json: missing ${missing.join(", ")}`);
  settings.safety = new RegExp(settings.safetyPattern);
  return settings;
}

// --- what the hub has already been told -----------------------------------

function readSeen() {
  try {
    return JSON.parse(readFileSync(seenPath, "utf8"));
  } catch (e) {
    if (e.code === "ENOENT") return { told: {}, safetyFrom: {}, prs: [] };
    throw e;
  }
}

function writeSeen(seen) {
  writeFileSync(`${seenPath}.${process.pid}`, JSON.stringify(seen));
  renameSync(`${seenPath}.${process.pid}`, seenPath); // a reader never sees half a file
}

// --- lanes ----------------------------------------------------------------

const short = (text, max = 300) => {
  const flat = String(text ?? "").replace(/\s+/g, " ").trim();
  return flat.length > max ? `…${flat.slice(-max)}` : flat;
};
const textOf = (content) =>
  typeof content === "string" ? content : (content ?? []).map((x) => x.text ?? textOf(x.content)).join("\n");

// Follows one transcript: reads only what was added since the last pass.
class Lane {
  offset = 0;
  rest = Buffer.alloc(0);
  lastActivity = 0;
  ended = false;
  question = null; // { id, text }
  background = new Set();
  emptyTurns = new Set(); // reply ids since the lane last did any work
  emptySince = null;
  lastText = "";
  commands = []; // { time, command }

  read(path) {
    const file = openSync(path, "r");
    try {
      const { size } = fstatSync(file);
      const chunk = Buffer.alloc(8 * 1024 * 1024);
      while (this.offset < size) {
        const got = readSync(file, chunk, 0, chunk.length, this.offset);
        if (!got) break;
        this.offset += got;
        this.rest = Buffer.concat([this.rest, chunk.subarray(0, got)]);
        const end = this.rest.lastIndexOf(10) + 1;
        const lines = this.rest.subarray(0, end).toString("utf8").split("\n");
        this.rest = Buffer.from(this.rest.subarray(end));
        for (const line of lines) this.take(line);
      }
    } finally {
      closeSync(file);
    }
  }

  take(line) {
    if (!/"type":"(user|assistant)"/.test(line) && !line.includes("<task-id>")) return;
    let entry;
    try {
      entry = JSON.parse(line);
    } catch {
      return;
    }
    if (entry.isSidechain) return;
    // The app also notes a finished background task outside the conversation.
    if (entry.type === "queue-operation") return this.finishBackground(entry.content);
    if (entry.type === "attachment") return this.finishBackground(entry.attachment?.prompt);
    if (entry.type !== "user" && entry.type !== "assistant") return;

    const time = Date.parse(entry.timestamp) || 0;
    this.lastActivity = Math.max(this.lastActivity, time);
    const message = entry.message ?? {};
    const parts = Array.isArray(message.content) ? message.content : [];
    if (entry.type === "user") this.takeUser(entry, message, parts);
    else this.takeAssistant(message, parts, time);
  }

  takeUser(entry, message, parts) {
    const text = textOf(message.content);
    this.ended = text.startsWith("[Request interrupted");
    this.finishBackground(text);
    if (entry.origin?.kind === "human") this.worked();
    for (const part of parts) {
      if (part.type !== "tool_result") continue;
      if (part.tool_use_id === this.question?.id) this.question = null;
      const output = textOf(part.content);
      for (const wording of STARTED) {
        const started = output.match(wording);
        if (started) this.background.add(started[1]);
      }
    }
  }

  takeAssistant(message, parts, time) {
    this.ended = message.stop_reason === "end_turn" || message.stop_reason === "stop_sequence";
    for (const part of parts) {
      if (part.type === "text") this.lastText = part.text;
      if (part.type !== "tool_use") continue;
      this.worked();
      if (part.name === "AskUserQuestion") {
        this.question = { id: part.id, text: (part.input?.questions ?? []).map((q) => q.question).join(" / ") };
      }
      if (part.name === "TaskStop") this.background.delete(part.input?.task_id);
      if (part.name === "Bash") this.commands.push({ time, command: part.input?.command ?? "" });
    }
    if (this.ended) {
      this.emptySince ??= time;
      this.emptyTurns.add(message.id);
    }
  }

  worked() {
    this.emptyTurns.clear();
    this.emptySince = null;
  }

  finishBackground(text) {
    if (typeof text !== "string" || !/<status>|<note>/.test(text)) return;
    for (const [, id] of text.matchAll(/<task-id>(\w+)<\/task-id>/g)) this.background.delete(id);
  }
}

// --- pull requests ----------------------------------------------------------

const PR_FIELDS = "number,title,headRefOid,mergeable,mergeStateStatus,autoMergeRequest,statusCheckRollup";

async function gh(settings, ...rest) {
  const { stdout } = await run("gh", rest, { cwd: settings.repo, timeout: 30 * SECOND, maxBuffer: 32 * 1024 * 1024 });
  return JSON.parse(stdout);
}

// Newest run of each check, as "pass", "fail", "cancelled" or "running".
function checksOf(pr) {
  const newest = new Map();
  for (const check of pr.statusCheckRollup ?? []) {
    const name = check.name ?? check.context;
    const started = check.startedAt ?? "";
    if (newest.has(name) && newest.get(name).started >= started) continue;
    const word = check.state ?? (check.status === "COMPLETED" ? check.conclusion : "PENDING");
    const result = ["SUCCESS", "NEUTRAL", "SKIPPED"].includes(word) ? "pass"
      : word === "CANCELLED" ? "cancelled"
      : ["PENDING", "EXPECTED", "QUEUED", "IN_PROGRESS"].includes(word) ? "running" : "fail";
    newest.set(name, { started, result, word });
  }
  return newest;
}

function prState(pr, required) {
  const checks = checksOf(pr);
  const named = (result) => [...checks].filter(([, c]) => c.result === result).map(([name]) => name);
  const running = named("running").length > 0;
  // A cancelled run is normal while its replacement runs, and a failure when nothing replaces it.
  const failed = [...named("fail"), ...(running ? [] : named("cancelled"))];
  if (pr.mergeable === "CONFLICTING") return { event: "CONFLICT", detail: "conflicts with main, so its checks do not run" };
  if (failed.length) return { event: "RED", detail: `failed: ${failed.join(", ")}` };
  if (pr.mergeStateStatus === "BEHIND") return { event: "BEHIND", detail: "main has moved on" };
  const passed = required.every((name) => checks.get(name)?.word === "SUCCESS");
  if (passed && pr.mergeable === "MERGEABLE") {
    if (pr.mergeStateStatus === "CLEAN") return pr.autoMergeRequest ? {} : { event: "GREEN", detail: "every required check passed" };
    if (pr.mergeStateStatus === "BLOCKED" && !running) return { event: "BLOCKED", detail: "checks passed, but GitHub refuses the merge" };
  }
  return { running };
}

// --- one pass -----------------------------------------------------------------

const lanes = new Map();

// Returns what the hub has not been told yet, and whether anything is still in motion.
// `settle` is how long an ended turn must stay ended; `awakeSince` discounts time asleep.
async function pass(settings, seen, { settle, awakeSince }) {
  const now = Date.now();
  const events = [];
  let inMotion = false;
  const tell = (key, mark, event, who, detail) => {
    if (seen.told[key] === mark) return;
    seen.told[key] = mark;
    events.push([event, who, short(detail)].join("\t"));
  };

  for (const { name, transcript, waiting } of settings.lanes) {
    if (!lanes.has(transcript)) lanes.set(transcript, new Lane());
    const lane = lanes.get(transcript);
    try {
      lane.read(transcript);
    } catch (e) {
      tell(`${name}:missing`, transcript, "MISSING", name, `cannot read its transcript (${e.code ?? e.message})`);
      continue;
    }
    const quiet = now - Math.max(lane.lastActivity, awakeSince);
    const minutes = Math.round((now - lane.lastActivity) / MINUTE);
    const stalled = quiet >= settings.stallMinutes * MINUTE;
    const background = [...lane.background];

    const from = (seen.safetyFrom[name] ??= now);
    const matches = lane.commands.filter((c) => c.time > from && settings.safety.test(c.command));
    lane.commands = [];
    for (const { time, command } of matches) {
      const start = Math.max(0, command.search(settings.safety) - 60);
      events.push(["SAFETY", name, short(command.slice(start, start + 300))].join("\t"));
      seen.safetyFrom[name] = Math.max(seen.safetyFrom[name], time);
    }

    if (lane.emptyTurns.size >= LOOPING_TURNS) {
      tell(`${name}:looping`, lane.emptySince, "LOOPING", name, `${lane.emptyTurns.size} turns in a row with no work: ${lane.lastText}`);
    }
    if (lane.question) {
      tell(`${name}:asks`, lane.question.id, "ASKS", name, lane.question.text);
    } else if (lane.ended && !background.length) {
      if (quiet >= settle) tell(`${name}:ended`, lane.lastActivity, "ENDED", name, lane.lastText);
      else inMotion = true;
    } else {
      if (!waiting) inMotion = true;
      if (stalled && !waiting) {
        const why = background.length ? `waiting on background work ${background.join(", ")}` : "in the middle of a turn";
        tell(`${name}:stalled`, lane.lastActivity, "STALLED", name, `no activity for ${minutes} min, ${why}`);
      }
    }
  }

  try {
    const open = (await gh(settings, "pr", "list", "--state", "open", "--limit", "100", "--json", PR_FIELDS))
      .filter((pr) => !settings.ignorePrs.includes(pr.number));
    for (const pr of open) {
      const who = `PR ${pr.number}`;
      if (!seen.prs.includes(pr.number)) {
        seen.prs.push(pr.number);
        events.push(["OPENED", who, short(pr.title)].join("\t"));
      }
      const { event, detail, running } = prState(pr, settings.requiredChecks);
      if (event) tell(`${who}:${event}`, pr.headRefOid, event, who, detail);
      if (running) inMotion = true;
    }
    for (const number of seen.prs.filter((n) => !open.some((pr) => pr.number === n))) {
      if (!settings.ignorePrs.includes(number)) {
        const { state } = await gh(settings, "pr", "view", String(number), "--json", "state");
        if (state === "OPEN") continue;
        events.push([state, `PR ${number}`, state === "MERGED" ? "merged, not deployed" : "closed without merging"].join("\t"));
      }
      seen.prs = seen.prs.filter((n) => n !== number);
    }
    delete seen.githubDownSince;
    delete seen.told.github;
  } catch (e) {
    seen.githubDownSince ??= now;
    if (now - seen.githubDownSince >= settings.githubOutageMinutes * MINUTE) {
      tell("github", "down", "GITHUB", "gh", `no answer since ${new Date(seen.githubDownSince).toLocaleTimeString()}: ${e.stderr || e.message}`);
    }
  }

  if (settings.deadline && now >= Date.parse(settings.deadline)) {
    tell("deadline", settings.deadline, "DEADLINE", "hub", settings.deadline);
  }
  return { events, inMotion };
}

// --- run ------------------------------------------------------------------------

function runningWatcher() {
  try {
    const pid = Number(readFileSync(pidPath, "utf8"));
    const command = execFileSync("ps", ["-p", String(pid), "-o", "command="], { encoding: "utf8" });
    return command.includes("watch.mjs") ? pid : null;
  } catch {
    return null;
  }
}

async function watch(settings) {
  const pid = runningWatcher();
  if (pid) {
    console.log(`ALREADY RUNNING\tpid ${pid}`);
    process.exit(3);
  }
  writeFileSync(pidPath, String(process.pid));
  process.on("exit", () => rmSync(pidPath, { force: true }));

  let awakeSince = 0;
  let stillSince = Date.now(); // when things last stood still, or the watch began
  let lastPass = Date.now();
  for (;;) {
    try {
      settings = readSettings();
    } catch {
      // The hub is part way through writing the file: keep the last good settings.
    }
    // A long gap between passes means the Mac slept, so no lane could work either.
    if (Date.now() - lastPass > settings.pollSeconds * SECOND + 3 * MINUTE) awakeSince = Date.now();
    lastPass = Date.now();

    const seen = readSeen(); // read again each pass: the hub may have read a change itself
    const before = JSON.stringify(seen);
    const { events, inMotion } = await pass(settings, seen, { settle: settings.settleSeconds * SECOND, awakeSince });
    if (JSON.stringify(seen) !== before) writeSeen(seen);
    if (events.length) return events;
    if (!inMotion) stillSince = Date.now();
    if (Date.now() - stillSince >= settings.backupMinutes * MINUTE) {
      return [`BACKUP\thub\tnothing changed in ${settings.backupMinutes} min, and work is still in motion`];
    }
    await new Promise((done) => setTimeout(done, settings.pollSeconds * SECOND));
  }
}

let settings;
try {
  settings = readSettings();
} catch (e) {
  fail(e.message);
}
if (once) {
  const seen = readSeen();
  const { events } = await pass(settings, seen, { settle: 0, awakeSince: 0 });
  writeSeen(seen);
  console.log(events.length ? events.join("\n") : "NOTHING NEW");
  // The hub starts a watcher only when none runs: a second one exits at once and would wake it.
  console.log(`WATCHER\t${runningWatcher() ? "running" : "not running"}`);
} else {
  console.log((await watch(settings)).join("\n"));
}
