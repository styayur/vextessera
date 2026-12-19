# Web library and recovery

Baseline 44c37f120fc954b2594f5e93ac6c01d4a63290ec follows v0.6.0-alpha.3. Changes since the tag concern dependencies, generated data, artifacts and guides. Desktop commands still use Tauri and sve.db, files and the original notes path. Studio stores a project directory hint in panostem.project-path. Portable projects use the existing archive protocol. No web project database, cookie, credential store, WASM SQLite or OPFS was found.

src/lib/commands.ts delegates only web calls to webStorage.ts. First access migrates sve.favorites and sve.history to vextessera.library v2. Each favorite is keyed by result.id with a sequence for display order. records holds the sequence, up to 200 history entries as a unit and one note per sorted URL set. A workspace lazily reads its original sve-workspace-notes suffix or global fallback. Each migration verifies committed data before returning. Web Locks serialize changes per key on HTTPS or localhost. Original keys are retained. A failed or invalid migration is reported. Close older tabs and reload after a blocked upgrade. Copy notes to a file before leaving if a write failed. Wait for pending saves to finish before closing.

sve.settings stays small. The workbench uses sessionStorage. Translation results use memory and the bounded 600-entry sve.tr. cache. Published indexes use memory and disposable sve.webIndex.v2 entries. No origin-wide clear. Storage estimates and eviction policy are shared by all paths, so estimates cannot reserve quota and the app does not request whole-origin persistence. Same-origin code can read notes and search history. Keep independent copies of notes and favorite URLs. Project archives do not include the library. Downgrading sees only legacy snapshots and cannot merge later writes.

## Evidence

Run npm run test:web and scripts/migration_browser_test.py with Vite as configured in CI. Keep the historical fixtures ahead of the first application load. Windows Chromium 1260 single-run ms using 550-character synthetic descriptions. Old values include JSON set/get. New values use the webStorage module with a minimal ID predicate, migration including verification, one favorite upsert, and a full reread.

|Rows|Old write / read|Migration|Upsert / full read|
|---|---|---|---|
|100|0.4 / <0.1|11.3|1.0 / 2.5|
|5000|20.2 / 2.9|373.4|2.3 / 119.3|
|10000|QuotaExceededError at 7297781 bytes|outside legacy capacity|not measured|

Full reads and first load are slower due to record cloning, validation and ordering. The original alpha.3 development UI refreshed the list after changes. See the follow-up below. The 5000-row browser regression includes an injected quota failure after delete, concurrent history edits, scoped notes, reload and unrelated-key checks. No installed-client or physical power-loss certification.

## Indexed views and recovery in alpha.4

Schema 2 adds a unique position index and source labels in place. A first migration writes a prepared marker, reads the committed data independently, compares it with the original, then activates it. Interrupted migrations repeat the comparison. Preserve the original profile and export before changing version. A previous v1 database reader cannot open v2. An older LocalStorage reader sees its own snapshot. After returning to v2, local legacy edits are never merged over an active library. Save both sets of links and notes separately and reconcile them manually. There is no automatic two-way downgrade.

The first view reads ordered IDs, source names and 32 validated rows under a Web Lock. Bad positions, sequence gaps affecting index coverage and invalid displayed rows fail the read. Offscreen values are checked when loaded, including a complete validation on search, expansion and full API calls. The list renders in batches. Writes recheck the affected record. Other tabs refresh through BroadcastChannel. Desktop IPC, SQLite and project archives are unchanged.

Workspace input immediately starts a write and coalesces later input behind it. Another writer's changes are checked under the same lock. A conflicting draft stays visible for copying. Before leaving, wait for the busy state to clear. Closing a process can lose uncommitted keystrokes. Browsers can suppress navigation prompts.

### Interaction measurements

Windows Chromium, production React with observation hooks only, 1300 × 800, one warm-up and seven timed samples per size. Each pair is P50 / P95 in milliseconds using nearest rank. Paint includes two animation frames after the first row is measurable. Click includes the removal, store update, layout and two frames. Full API reads include validation and ordering.

|Rows|Original paint|Indexed paint|Original click|Indexed click|Original full read|Indexed full read|
|---|---|---|---|---|---|---|
|100|25.6 / 37|25 / 27.2|32.6 / 34|32.7 / 35|3.4 / 3.9|3.6 / 4.2|
|1000|157.5 / 183.1|29.3 / 41.3|91.1 / 99.1|33 / 33.9|28.8 / 34.8|28 / 38.5|
|5000|830.1 / 929.8|37.9 / 59.4|397.2 / 428.4|33 / 33.4|122.5 / 130.8|122.9 / 151.6|
|10000|1876 / 2121.8|48.4 / 69.3|842.1 / 1028.9|34.5 / 50.6|244.2 / 284.5|253 / 257.2|

At 5000 rows the first forced layout took 14.4 / 39.8 ms. The 50 ms paint target was missed at P95. A full API read still clones thousands of values. The 5000-row median includes 111.9 ms of IndexedDB request time. Direct single removal issued zero full record reads in all measured runs. The UI test also verifies 5001 ordered IDs, a remote tab mutation, rapid input, draft conflict and reload.

## Windows evidence boundary

On the hosted runner the same WebView2 runtime loaded three isolated profiles. DOM, localStorage and in-process Browser.getVersion worked in each. Inherited environment arguments left the language at en-US and no listener. Explicit environment options changed language to fr and exposed the loopback endpoint. This identifies an argument-delivery failure in that host, without proving which policy or process identity caused it. See [minimal control experiment](https://github.com/styayur/vextessera/actions/runs/50463991160).

The candidate job starts untouched installed and portable executables. It also builds disposable archives of the exact tagged predecessor and selected source. Only test windows receive matching WebView options. No test command is added to the app. The driver checks the command API, real workspace textarea and every SQLite business field. Both installed and portable variants intentionally use the same app identifier and per-user data. Uninstall tests use the default preserve-data path. Do not opt into deleting app data. Keep closed-profile and project backups before rollback.
