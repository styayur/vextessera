// SPDX-License-Identifier: AGPL-3.0-only
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { chromium } from "playwright";

assert.equal(process.env.RUNNER_ENVIRONMENT, "github-hosted");
const folder = process.env.WEBVIEW2_USER_DATA_FOLDER;
assert.ok(folder && process.env.RUNNER_TEMP && folder.startsWith(join(process.env.RUNNER_TEMP, "vextessera-lifecycle-")));
const scenario = process.argv[2];
assert.ok(["write", "read", "check"].includes(scenario));

// Use only the port published by this launch in its new profile. Never follow
// a host or URL from the file. Keep the connection on the loopback interface.
async function activePort() {
  for (const dir of [folder, join(folder, "EBWebView")]) {
    try {
      const value = await readFile(join(dir, "DevToolsActivePort"), "utf8");
      const port = Number(value.split("\n")[0]);
      if (Number.isInteger(port) && port >= 1024 && port <= 65535) return port;
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
    }
  }
  throw new Error("The isolated WebView has not published its test port");
}

const deadline = Date.now() + 60000;
let browser, lastFailure;
while (!browser && Date.now() < deadline) {
  try {
    const port = await activePort();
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
assert.ok(browser, "Cannot attach to the packaged WebView. " + lastFailure);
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
  if (scenario === "write") {
    await invoke("add_history", { query, resultCount: 1 });
  }
  if (scenario !== "check") {
    const history = await invoke("list_history");
    assert.equal(history.filter((entry) => entry.query === query).length, 1);
  }
  console.log(`Real Windows WebView lifecycle check passed (${scenario}).`);
} finally {
  await browser.close();
}
