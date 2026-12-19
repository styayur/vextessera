# Web library and recovery

Baseline 44c37f120fc954b2594f5e93ac6c01d4a63290ec follows v0.6.0-alpha.3. Changes since the tag concern dependencies, generated data, artifacts and guides. Desktop commands still use Tauri and sve.db, files and the original notes path. Studio stores a project directory hint in panostem.project-path. Portable projects use the existing archive protocol. No web project database, cookie, credential store, WASM SQLite or OPFS was found.

src/lib/commands.ts delegates only web calls to webStorage.ts. First access migrates sve.favorites and sve.history to vextessera.library v1. Each favorite is keyed by result.id with a sequence for display order. records holds the sequence, up to 200 history entries as a unit and one note per sorted URL set. A workspace lazily reads its original sve-workspace-notes suffix or global fallback. Each migration verifies committed data before returning. Web Locks serialize changes per key on HTTPS or localhost. Original keys are retained. A failed or invalid migration is reported. Close older tabs and reload after a blocked upgrade. Copy notes to a file before leaving if a write failed. Wait for pending saves to finish before closing.

sve.settings stays small. The workbench uses sessionStorage. Translation results use memory and the bounded 600-entry sve.tr. cache. Published indexes use memory and disposable sve.webIndex.v2 entries. No origin-wide clear. Storage estimates and eviction policy are shared by all paths, so estimates cannot reserve quota and the app does not request whole-origin persistence. Same-origin code can read notes and search history. Keep independent copies of notes and favorite URLs. Project archives do not include the library. Downgrading sees only legacy snapshots and cannot merge later writes.

## Evidence

Run npm run test:web and scripts/migration_browser_test.py with Vite as configured in CI. Keep the historical fixtures ahead of the first application load. Windows Chromium 1260 single-run ms using 550-character synthetic descriptions. Old values include JSON set/get. New values use the webStorage module with a minimal ID predicate, migration including verification, one favorite upsert, and a full reread.

|Rows|Old write / read|Migration|Upsert / full read|
|---|---|---|---|
|100|0.4 / <0.1|11.3|1.0 / 2.5|
|5000|20.2 / 2.9|373.4|2.3 / 119.3|
|10000|QuotaExceededError at 7297781 bytes|outside legacy capacity|not measured|

Full reads and first load are slower due to record cloning, validation and ordering. The UI still refreshes the list after changes. Notes write on input, with no autosave timer. The 5000-row browser regression includes an injected quota failure after delete, concurrent history edits, scoped notes, reload and unrelated-key checks. No installed-client or physical power-loss certification.
