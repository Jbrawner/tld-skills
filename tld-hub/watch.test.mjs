// Run with: node --test tld-hub/
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { appendFileSync, chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname, delimiter } from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "watch.mjs");
const MIN = 60_000;

// --- transcript lines, shaped like the desktop app's .jsonl -------------

let n = 0;
const at = (minutesAgo) => new Date(Date.now() - minutesAgo * MIN).toISOString();
const line = (type, message, ago, extra = {}) => ({ type, uuid: `u${++n}`, timestamp: at(ago), message, ...extra });
const human = (text, ago = 0) => line("user", { role: "user", content: text }, ago, { origin: { kind: "human" } });
const hook = (ago = 0) => line("user", { role: "user", content: "Stop hook feedback:\nkeep going" }, ago, { isMeta: true });
const say = (text, ago = 0) =>
  line("assistant", { id: `m${++n}`, role: "assistant", stop_reason: "end_turn", content: [{ type: "text", text }] }, ago);
const call = (name, input, ago = 0, id = `t${++n}`) =>
  line("assistant", { id: `m${++n}`, role: "assistant", stop_reason: "tool_use", content: [{ type: "tool_use", id, name, input }] }, ago);
const result = (id, content, ago = 0) =>
  line("user", { role: "user", content: [{ type: "tool_result", tool_use_id: id, content }] }, ago);
const bookkeeping = () => ({ type: "custom-title", customTitle: "Lane 1" });
const inBackground = (id, ago) => [
  call("Bash", { command: "npm test", run_in_background: true }, ago, `call-${id}`),
  result(`call-${id}`, `Command running in background with ID: ${id}. Output is being written to: /tmp/x`, ago),
];
const finished = (id, ago = 0) =>
  line("user", { role: "user", content: `<task-notification>\n<task-id>${id}</task-id>\n<status>completed</status>\n</task-notification>` }, ago);

// --- a hub state folder, with a stand-in gh on the PATH ------------------

const check = (name, conclusion = "SUCCESS", status = "COMPLETED") => ({ __typename: "CheckRun", name, conclusion, status });
const pr = (number, over = {}) => ({
  number, title: `PR ${number}`, headRefOid: `sha${number}`, headRefName: `b${number}`, mergeable: "MERGEABLE",
  mergeStateStatus: "BLOCKED", autoMergeRequest: null, statusCheckRollup: [check("build", "", "IN_PROGRESS")], ...over,
});
const green = { mergeStateStatus: "CLEAN", statusCheckRollup: [check("build")] };

function hub(t, { lanes = {}, prs = [], ...config } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "hub-watch-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const path = (name) => join(dir, `${name}.jsonl`);
  const add = (name, ...lines) => appendFileSync(path(name), lines.flat().map((l) => JSON.stringify(l) + "\n").join(""));
  for (const [name, lines] of Object.entries(lanes)) add(name, ...lines);
  const settings = {
    repo: dir, requiredChecks: ["build"], stallMinutes: 20, safetyPattern: "supabase db reset|git tag",
    settleSeconds: 0.2, pollSeconds: 0.1, backupMinutes: 120, githubOutageMinutes: 15,
    lanes: Object.keys(lanes).map((name) => ({ name, transcript: path(name) })), ...config,
  };
  const configure = (over) => writeFileSync(join(dir, "watch.json"), JSON.stringify(Object.assign(settings, over)));
  const github = (list, views = {}) => writeFileSync(join(dir, "gh.json"), JSON.stringify({ list, views }));
  configure({});
  github(prs);
  const gh = join(dir, "gh");
  writeFileSync(gh, `#!/usr/bin/env node
const d = JSON.parse(require("fs").readFileSync(${JSON.stringify(join(dir, "gh.json"))}, "utf8"));
if (d.list === "down") { console.error("no network"); process.exit(1); }
const a = process.argv.slice(2);
if (a[1] === "list") console.log(JSON.stringify(d.list));
else if (d.views[a[2]]) console.log(JSON.stringify({ state: d.views[a[2]] }));
else process.exit(1);
`);
  chmodSync(gh, 0o755);
  const env = { ...process.env, PATH: dir + delimiter + process.env.PATH };
  const once = () => {
    const r = spawnSync(process.execPath, [SCRIPT, "--dir", dir, "--once"], { encoding: "utf8", env });
    assert.equal(r.status, 0, r.stderr);
    return r.stdout;
  };
  const watch = () => {
    const child = spawn(process.execPath, [SCRIPT, "--dir", dir], { env });
    t.after(() => child.kill("SIGKILL"));
    let out = "", err = "";
    child.stdout.on("data", (d) => (out += d));
    child.stderr.on("data", (d) => (err += d));
    const exit = new Promise((done) => child.on("exit", (code) => done({ code, out, err })));
    return {
      child,
      wake: async () => {
        const r = await Promise.race([exit, sleep(8000).then(() => null)]);
        assert.ok(r, "the watcher never woke the hub");
        assert.equal(r.code, 0, r.err);
        return r.out;
      },
      quiet: async (ms = 1200) => {
        const r = await Promise.race([exit, sleep(ms).then(() => null)]);
        assert.equal(r, null, `woke the hub: ${r?.out}${r?.err}`);
      },
    };
  };
  return { dir, add, configure, github, once, watch };
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// --- lanes ---------------------------------------------------------------

test("a lane that ends its turn wakes the hub, with its last words", async (t) => {
  const h = hub(t, { lanes: { "Lane 1": [human("go", 5), call("Read", {}, 4)] } });
  const w = h.watch();
  await w.quiet(500);
  h.add("Lane 1", say("AS-1 is verified and committed."));
  assert.match(await w.wake(), /^ENDED\tLane 1\t.*AS-1 is verified/m);
});

test("a goal that starts the next turn at once does not wake the hub", async (t) => {
  const h = hub(t, { settleSeconds: 2, lanes: { "Lane 1": [human("go", 5), call("Read", {}, 4)] } });
  const w = h.watch();
  h.add("Lane 1", say("group done"));
  await sleep(400);
  h.add("Lane 1", hook(), call("Read", {}));
  await w.quiet(2500);
});

test("a question to the user is reported as a question, until it is answered", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [call("AskUserQuestion", { questions: [{ question: "Which tile?" }] }, 1, "q1")] } });
  assert.match(h.once(), /^ASKS\tLane 1\t.*Which tile\?/m);
  h.add("Lane 1", result("q1", "the blue one"));
  assert.match(h.once(), /^NOTHING NEW/);
});

test("three turns in a row with no work are reported as looping", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [call("Read", {}, 3), say("blocked", 2), hook(2), say("blocked", 1), hook(1), say("blocked"), hook()] } });
  assert.match(h.once(), /^LOOPING\tLane 1/m);
  h.add("Lane 1", say("blocked"), hook());
  assert.match(h.once(), /^NOTHING NEW/);
});

test("one reply written as several transcript lines counts as one turn", (t) => {
  const reply = say("still blocked");
  const h = hub(t, { lanes: { "Lane 1": [call("Read", {}, 3), reply, { ...reply, uuid: "b" }, { ...reply, uuid: "c" }, hook()] } });
  assert.doesNotMatch(h.once(), /LOOPING/);
});

test("a working lane with no activity past the limit is stalled, whatever the app writes meanwhile", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [human("go", 40), call("Bash", { command: "npm test" }, 30), bookkeeping()] } });
  assert.match(h.once(), /^STALLED\tLane 1\t.*30 min/m);
});

test("a lane waiting on its own background work is quiet until the stall limit", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [...inBackground("b1", 10), say("Waiting on the suite.", 10)], "Lane 2": [...inBackground("b2", 25), say("Waiting.", 25)] } });
  const out = h.once();
  assert.doesNotMatch(out, /Lane 1/);
  assert.match(out, /^STALLED\tLane 2\t.*b2/m);
});

test("every way the app starts background work counts as background work", (t) => {
  const started = [
    "Async agent launched successfully. (Internal metadata.)\nagentId: a1 (internal ID)",
    "Monitor started (task a1, expires in 30m unless the source ends first)",
    "Command did not complete within its 120s timeout and was moved to the background (ID: a1). Output is being written to: /tmp/x",
    "16:36:17\nCommand was moved to the background (ID: a1) so that a message can reach you",
    'MCP tool "Browser" was moved to the background as task a1 so that a message can reach you',
  ];
  const lanes = Object.fromEntries(started.map((text, i) => [`Lane ${i}`, [call("Any", {}, 10, `c${i}`), result(`c${i}`, text, 10), say("Waiting.", 9)]]));
  const h = hub(t, { lanes });
  assert.match(h.once(), /^NOTHING NEW/);
  for (const name of Object.keys(lanes)) h.add(name, finished("a1", 2), say("Done.", 1));
  assert.equal(h.once().match(/^ENDED/gm)?.length, started.length);
});

test("background work left behind in the conversation this one was copied from is not waited for", (t) => {
  const note = "<task-notification>\n<task-id>b1</task-id>\n<note>This conversation is a copy.</note>\n</task-notification>";
  const h = hub(t, { lanes: { "Lane 1": [...inBackground("b1", 10), human(note, 9), say("Ready.", 8)] } });
  assert.match(h.once(), /^ENDED\tLane 1/m);
});

test("once its background work is done, an ended turn is reported", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [...inBackground("b1", 10), say("Waiting.", 9), finished("b1", 2), say("Suite green.", 1)] } });
  assert.match(h.once(), /^ENDED\tLane 1\t.*Suite green/m);
});

test("a command matching the safety pattern is reported once, words in a message are not", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [call("Read", {}, 1)] } });
  h.once();
  h.add("Lane 1", human("never run supabase db reset"), call("Write", { content: "git tag" }), call("Bash", { command: "cat x" }));
  assert.match(h.once(), /^NOTHING NEW/);
  h.add("Lane 1", call("Bash", { command: "supabase db reset" }));
  assert.match(h.once(), /^SAFETY\tLane 1\t.*supabase db reset/m);
  assert.match(h.once(), /^NOTHING NEW/);
});

test("a long command is shown from the part that matched", (t) => {
  const h = hub(t, { lanes: { "Lane 1": [call("Read", {}, 1)] } });
  h.once();
  h.add("Lane 1", call("Bash", { command: `${"a ".repeat(400)}; git tag v1; ${"b ".repeat(400)}` }));
  assert.match(h.once(), /^SAFETY\tLane 1\t.*git tag v1/m);
});

test("a transcript that is gone is reported once", (t) => {
  const h = hub(t);
  h.configure({ lanes: [{ name: "Lane 1", transcript: join(h.dir, "gone.jsonl") }] });
  assert.match(h.once(), /^MISSING\tLane 1/m);
  assert.match(h.once(), /^NOTHING NEW/);
});

// --- pull requests ---------------------------------------------------------

test("a pull request is reported when it opens, then when it turns green", (t) => {
  const h = hub(t, { prs: [pr(7)] });
  assert.match(h.once(), /^OPENED\tPR 7/m);
  assert.match(h.once(), /^NOTHING NEW/);
  h.github([pr(7, green)]);
  assert.match(h.once(), /^GREEN\tPR 7/m);
  assert.match(h.once(), /^NOTHING NEW/);
});

test("green needs every required check and a clean merge state", (t) => {
  const h = hub(t, { requiredChecks: ["build", "lint"], prs: [pr(7, green), pr(8, { ...green, mergeStateStatus: "UNKNOWN", statusCheckRollup: [check("build"), check("lint")] })] });
  assert.doesNotMatch(h.once(), /GREEN/);
});

test("red, conflicting and behind are each reported, and a new push can be red again", (t) => {
  const red = { statusCheckRollup: [check("build", "FAILURE"), check("lint", "", "IN_PROGRESS")] };
  const h = hub(t, { prs: [pr(1, red), pr(2, { mergeable: "CONFLICTING", mergeStateStatus: "DIRTY" }), pr(3, { mergeStateStatus: "BEHIND", statusCheckRollup: [check("build")] })] });
  const out = h.once();
  assert.match(out, /^RED\tPR 1\t.*build/m);
  assert.match(out, /^CONFLICT\tPR 2/m);
  assert.match(out, /^BEHIND\tPR 3/m);
  h.github([pr(1, { ...red, headRefOid: "fixed" }), pr(2, { mergeable: "CONFLICTING" }), pr(3, { mergeStateStatus: "BEHIND" })]);
  assert.match(h.once(), /^RED\tPR 1/m);
});

test("the newest run of a check decides, not an older failed one", (t) => {
  const old = { ...check("build", "FAILURE"), startedAt: "2026-01-01T00:00:00Z" };
  const rerun = { ...check("build"), startedAt: "2026-01-01T01:00:00Z" };
  const h = hub(t, { prs: [pr(7, { mergeStateStatus: "CLEAN", statusCheckRollup: [rerun, old] })] });
  const out = h.once();
  assert.match(out, /^GREEN\tPR 7/m);
  assert.doesNotMatch(out, /RED/);
});

test("checks passed but the merge is blocked is reported", (t) => {
  const h = hub(t, { prs: [pr(7, { statusCheckRollup: [check("build")] })] });
  assert.match(h.once(), /^BLOCKED\tPR 7/m);
});

test("a green pull request GitHub will merge by itself wakes the hub only when merged", (t) => {
  const h = hub(t, { prs: [pr(7, { ...green, autoMergeRequest: { mergeMethod: "SQUASH" } })] });
  assert.doesNotMatch(h.once(), /GREEN/);
  h.github([], { 7: "MERGED" });
  assert.match(h.once(), /^MERGED\tPR 7/m);
  assert.match(h.once(), /^NOTHING NEW/);
});

test("a closed pull request is reported, and one on the ignore list never is", (t) => {
  const h = hub(t, { ignorePrs: [9], prs: [pr(7), pr(9)] });
  assert.doesNotMatch(h.once(), /PR 9/);
  h.github([], { 7: "CLOSED", 9: "CLOSED" });
  const out = h.once();
  assert.match(out, /^CLOSED\tPR 7/m);
  assert.doesNotMatch(out, /PR 9/);
});

// --- the watch itself ------------------------------------------------------

test("a change already reported does not wake a restarted watcher", async (t) => {
  const h = hub(t, { lanes: { "Lane 1": [say("done", 5)] }, prs: [pr(7, green)] });
  assert.match(await h.watch().wake(), /ENDED[\s\S]*GREEN/);
  await h.watch().quiet();
});

test("a change the hub read itself does not wake it through a running watcher", async (t) => {
  const h = hub(t, { settleSeconds: 2, lanes: { "Lane 1": [call("Read", {}, 1)] } });
  const w = h.watch();
  await w.quiet(300);
  h.add("Lane 1", say("done"));
  assert.match(h.once(), /ENDED/);
  await w.quiet(2600);
});

test("the backup wake comes while a lane works or CI runs", async (t) => {
  const lane = hub(t, { backupMinutes: 0.01, lanes: { "Lane 1": [call("Read", {}, 1)] } });
  assert.match(await lane.watch().wake(), /^BACKUP/m);
  const ci = hub(t, { backupMinutes: 0.01, prs: [pr(7)] });
  ci.once();
  assert.match(await ci.watch().wake(), /^BACKUP/m);
});

test("a stalled lane already reported still gets the backup wake, unless the hub marked it waiting", async (t) => {
  const h = hub(t, { backupMinutes: 0.01, lanes: { "Lane 1": [...inBackground("b1", 60), say("Waiting.", 60)] } });
  assert.match(h.once(), /STALLED/);
  assert.match(await h.watch().wake(), /^BACKUP/m);
  h.configure({ lanes: [{ name: "Lane 1", transcript: join(h.dir, "Lane 1.jsonl"), waiting: true }] });
  await h.watch().quiet();
});

test("there is no backup wake when everything waits on the user", async (t) => {
  const h = hub(t, { backupMinutes: 0.005, lanes: { "Lane 1": [say("Which one?", 5)] }, prs: [pr(7, green)] });
  h.once();
  await h.watch().quiet();
});

test("a failed GitHub call does not end the watch, a long outage is reported once", async (t) => {
  const h = hub(t, { prs: "down" });
  await h.watch().quiet(800);
  const second = hub(t, { prs: "down", githubOutageMinutes: 0.005 });
  assert.match(await second.watch().wake(), /^GITHUB/m);
  await second.watch().quiet();
});

test("the deadline wakes the hub once", async (t) => {
  const h = hub(t, { deadline: new Date(Date.now() + 500).toISOString() });
  assert.match(await h.watch().wake(), /^DEADLINE/m);
  await h.watch().quiet();
});

test("a lane added while the watcher runs is watched", async (t) => {
  const h = hub(t);
  const w = h.watch();
  await w.quiet(300);
  h.add("Lane 2", say("hello", 5));
  h.configure({ lanes: [{ name: "Lane 2", transcript: join(h.dir, "Lane 2.jsonl") }] });
  assert.match(await w.wake(), /^ENDED\tLane 2/m);
});

test("a second watcher on the same folder refuses to start", async (t) => {
  const h = hub(t);
  await h.watch().quiet(400);
  assert.match(h.once(), /^WATCHER\trunning/m);
  const r = spawnSync(process.execPath, [SCRIPT, "--dir", h.dir], { encoding: "utf8" });
  assert.equal(r.status, 3);
  assert.match(r.stdout, /ALREADY RUNNING/);
});

test("the hub is told when no watcher is running, also after one was killed", async (t) => {
  const h = hub(t);
  assert.match(h.once(), /^WATCHER\tnot running/m);
  const w = h.watch();
  await w.quiet(400);
  w.child.kill("SIGKILL");
  await sleep(200);
  assert.match(h.once(), /^WATCHER\tnot running/m);
});

test("a missing setting is named, never guessed", (t) => {
  const h = hub(t);
  const settings = JSON.parse(readFileSync(join(h.dir, "watch.json"), "utf8"));
  delete settings.safetyPattern;
  writeFileSync(join(h.dir, "watch.json"), JSON.stringify(settings));
  const r = spawnSync(process.execPath, [SCRIPT, "--dir", h.dir, "--once"], { encoding: "utf8" });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /safetyPattern/);
});
