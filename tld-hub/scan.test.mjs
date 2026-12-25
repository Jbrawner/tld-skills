// Run with: node --test tld-hub/
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { appendFileSync, mkdtempSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "scan.py");
const commit = (name) =>
  JSON.stringify({
    type: "assistant", timestamp: "T",
    message: { content: [{ type: "tool_use", name: "Bash", input: { command: `git commit -m ${name}` } }] },
  }) + "\n";

function lane(t) {
  const dir = mkdtempSync(join(tmpdir(), "hub-scan-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const path = join(dir, "lane.jsonl");
  writeFileSync(path, "");
  return {
    size: () => statSync(path).size,
    add: (text) => appendFileSync(path, text),
    read(offset) {
      const run = spawnSync("python3", [SCRIPT, path, String(offset), "no such command"], { encoding: "utf8" });
      assert.equal(run.status, 0, run.stderr);
      return {
        commits: [...run.stdout.matchAll(/^COMMIT T git commit -m (\w+)$/gm)].map((m) => m[1]),
        end: Number(run.stdout.match(/^END (\d+)$/m)[1]),
      };
    },
  };
}

test("each new line is read once, the first one included", (t) => {
  const l = lane(t);
  l.add(commit("one"));
  const first = l.read(0);
  assert.deepEqual(first, { commits: ["one"], end: l.size() });
  l.add(commit("two") + commit("three"));
  const second = l.read(first.end);
  assert.deepEqual(second, { commits: ["two", "three"], end: l.size() });
  assert.deepEqual(l.read(second.end), { commits: [], end: l.size() });
});

test("a line still being written is left for the next read", (t) => {
  const l = lane(t);
  const two = commit("two");
  l.add(commit("one"));
  const whole = l.size();
  l.add(two.slice(0, 40));
  const first = l.read(0);
  assert.deepEqual(first, { commits: ["one"], end: whole });
  l.add(two.slice(40));
  assert.deepEqual(l.read(first.end).commits, ["two"]);
});

test("a half-written line alone, or no new line, keeps the offset", (t) => {
  const l = lane(t);
  l.add(commit("one"));
  const { end } = l.read(0);
  l.add(commit("two").slice(0, 40));
  assert.deepEqual(l.read(end), { commits: [], end });
});

test("an offset in the middle of a line drops that line only", (t) => {
  const l = lane(t);
  l.add(commit("one") + commit("two"));
  assert.deepEqual(l.read(10).commits, ["two"]);
});
