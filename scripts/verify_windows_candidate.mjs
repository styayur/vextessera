// SPDX-License-Identifier: AGPL-3.0-only
import assert from "node:assert/strict";
import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { chromium } from "playwright";

assert.equal(process.env.RUNNER_ENVIRONMENT, "github-hosted");
const [scenario, root, port] = process.argv.slice(2);
assert.ok(root.startsWith(join(process.env.RUNNER_TEMP, "vextessera-lifecycle-")));
assert.ok(["write", "read", "modify", "check"].includes(scenario));
assert.ok(["9222", "9223"].includes(port));
const proof = join(root, "expected.json");
const deadline = Date.now() + 60000;
let browser, lastFailure;
while (!browser && Date.now() < deadline) {
  try {
    browser = await chromium.connectOverCDP("http://127.0.0.1:" + port, {
      timeout: 5000,
      noDefaults: true,
    });
  } catch (error) {
    // Keep only the transport error, never the debugger URL or browser profile.
    lastFailure = error.message.split("\n")[0].replace(/wss?:\/\/[^ ]+/g, "<endpoint>");
    await delay(500);
  }
}
assert.ok(browser, "Cannot attach to the isolated WebView. " + lastFailure);
try {
  const context = browser.contexts()[0];
  assert.ok(context, "The native WebView has no browser context");
  const page = context.pages()[0] ?? await context.waitForEvent("page", { timeout: 15000 });
  await page.locator("#search-input").waitFor({ timeout: 30000 });
  const invoke = (command, args = {}) => page.evaluate(
    ({ command, args }) => window.__TAURI_INTERNALS__.invoke(command, args),
    { command, args },
  );
  assert.equal(await invoke("plugin:app|identifier"), "org.stemvisualexplorer.app");
  assert.equal((await invoke("providers_info")).length, 7);
  const query = "vextessera-synthetic-upgrade-fixture";
  const sample = {
    id: "upgrade-01", source_id: "fixture", source_name: "Local fixture",
    title: "Oscillation 振动", description: "A synthetic pendulum", tags: ["period", "swing"],
    url: "https://example.org/oscillation", result_type: "article", score: 0.75,
    thumbnail: null, concept_ids: [], concept_evidence: {}, subject: [], language: "en",
    description_source: null,
  };
  const snapshot = async () => ({
    favorites: await invoke("list_favorites"), history: await invoke("list_history"),
  });
  const old = scenario === "write" ? null : JSON.parse(await readFile(proof, "utf8"));
  if (old) assert.deepEqual(await snapshot(), old.records);
  else {
    assert.deepEqual(await snapshot(), {favorites: [], history: []});
    await invoke("add_favorite", {result: sample});
    await invoke("add_history", {query, resultCount: 1});
  }
  if (scenario === "modify") {
    const other = {...sample, id: "disposable"};
    await invoke("add_favorite", {result: other});
    assert.equal((await invoke("list_favorites")).length, 2);
    await invoke("remove_favorite", {id: other.id});
    await invoke("add_favorite", {result: {...sample, title: "Updated 振动"}});
    await invoke("add_history", {query, resultCount: 2});
    await invoke("add_history", {query: "new search", resultCount: 3});
  }
  const records = await snapshot();
  const updated = scenario === "modify" || old?.updated === true;
  assert.equal(records.favorites.length, 1);
  assert.deepEqual(records.favorites[0].result, updated ? {...sample, title: "Updated 振动"} : sample);
  assert.equal(records.history.filter((entry) => entry.query === query).length, 1);
  assert.equal(records.history.find(entry => entry.query === query).result_count, updated ? 2 : 1);
  if (updated) assert.equal(records.history.find(entry => entry.query === "new search").result_count, 3);
  const urls = [sample.url];
  console.log("SQLite IPC snapshot verified", scenario, JSON.stringify(records));
  const [workspace, label] = await Promise.all([
    context.waitForEvent("page", { timeout: 20000 }),
    invoke("open_workspace", {urls, resources: [sample]}),
  ]);
  const note = workspace.locator("textarea:enabled");
  await note.waitFor({timeout: 20000});
  assert.deepEqual(await invoke("get_workspace_items",{label}), urls);
  if (old) assert.equal(await note.inputValue(), old.note);
  const expectedNote = updated ? "updated 笔记" : "old note 历史";
  if (!old || scenario === "modify") await note.fill(expectedNote);
  assert.equal(await note.inputValue(), expectedNote);
  await invoke("close_window", {label});
  if (!old || scenario === "modify") await writeFile(proof, JSON.stringify({records, note: expectedNote, updated}));
  console.log(JSON.stringify({scenario, records, note: expectedNote, engine: browser.version()}));
  console.log(`Real Windows WebView lifecycle check passed (${scenario}).`);
} finally {
  await browser.close();
}
