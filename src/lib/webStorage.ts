import type { Favorite, HistoryEntry } from "./types";

const database = "vextessera.library";
const version = 1;
function open() {
  return new Promise<IDBDatabase>((resolve, reject) => {
    const request = indexedDB.open(database, 2);
    let blocked = false;
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains("records")) {
        db.createObjectStore("favorites", { keyPath: "result.id" });
        db.createObjectStore("records");
      }
      const store = request.transaction!.objectStore("favorites");
      store.createIndex("position", "position", { unique: true });
      store.createIndex("source", ["result.source_id", "result.source_name"]);
    };
    request.onblocked = () => { blocked = true; reject(Error("Close older Vextessera tabs and retry.")); };
    request.onerror = () => reject(request.error);
    request.onsuccess = () => blocked ? request.result.close() : resolve(request.result);
  });
}

function transaction<T>(db: IDBDatabase, mode: IDBTransactionMode,
  run: (records: IDBObjectStore, favorites: IDBObjectStore) => IDBRequest<T>) {
  return new Promise<T>((resolve, reject) => {
    const tx = db.transaction(["records", "favorites"], mode);
    tx.onabort = () => reject(tx.error ?? Error("Storage transaction aborted"));
    try {
      const request = run(tx.objectStore("records"), tx.objectStore("favorites"));
      tx.oncomplete = () => resolve(request.result);
    } catch (error) { tx.abort(); reject(error); }
  });
}

async function locked<T>(key: string, fn: (db: IDBDatabase) => Promise<T>) {
  try {
    return await navigator.locks.request(database + ":" + key, async () => {
      const db = await open();
      try { return await fn(db); } finally { db.close(); }
    });
  } catch (error) {
    if (error instanceof DOMException && error.name === "QuotaExceededError")
      throw Error("Browser storage full. Changes were not saved.");
    throw error;
  }
}

function verify(actual: unknown, expected: unknown) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) throw Error("Storage verification failed. Original retained.");
}

interface Ordered extends Favorite { position: number }
export interface FavoriteWindow {
  ids: string[];
  sources: Map<string, string>;
  rows: Favorite[];
}

// Only keys and source labels span the whole library. Materialize and check
// every displayed row. Filters and the public exchange API still read all rows.
async function firstWindow(db: IDBDatabase, valid: (v: unknown) => boolean): Promise<FavoriteWindow> {
  const sources = new Map<string, string>();
  const tx = db.transaction("favorites");
  const store = tx.objectStore("favorites");
  const count = store.count();
  const keys = store.index("position").getAllKeys();
  const labels = store.index("source").openKeyCursor(null, "nextunique");
  labels.onsuccess = () => {
    const cursor = labels.result;
    if (!cursor) return;
    const [id, name] = cursor.key as string[];
    sources.set(id, name);
    cursor.continue();
  };
  const requests: IDBRequest<Ordered>[] = [];
  let ids: string[] = [];
  keys.onsuccess = () => {
    ids = (keys.result as string[]).reverse();
    for (const id of ids.slice(0, 32)) requests.push(store.get(id));
  };
  await new Promise<void>((resolve, reject) => {
    tx.oncomplete = () => resolve();
    tx.onabort = () => reject(tx.error ?? Error("Favorite window interrupted"));
  });
  if (ids.length !== count.result || ids.some(id => typeof id !== "string"))
    throw Error("Damaged favorite index");
  return { sources, ids, rows: requests.map(request => {
    const row = request.result;
    if (!intact(row, valid)) throw Error("Damaged favorite");
    return { result: row.result, created_at: row.created_at };
  }) };
}

function intact(row: Ordered, valid: (v: unknown) => boolean) {
  return Number.isSafeInteger(row?.position) && row.position > 0 &&
    Number.isFinite(row.created_at) && valid(row.result);
}

export function favorites(key: string, valid: (value: unknown) => boolean,
  change?: { add: Favorite } | { remove: string }, window?: (page: FavoriteWindow) => void) {
  return locked(key, async db => {
    const read = async () => {
      const rows: Ordered[] = await transaction(db, "readonly", (_, store) => store.getAll());
      if (rows.some(row => !intact(row, valid))) throw Error("Damaged favorite");
      return rows.sort((a, b) => b.position - a.position).map(({ result, created_at }) => ({ result, created_at }));
    };
    let position: unknown = await transaction(db, "readonly", records => records.get(key));
    if (position === undefined || position === "prepared") {
      const old: Favorite[] = JSON.parse(localStorage.getItem(key) ?? "[]");
      if (!Array.isArray(old) || old.some(item => !valid(item?.result) || !Number.isFinite(item.created_at)))
        throw Error("Invalid favorite. Original retained.");
      if (position === undefined) await transaction(db, "readwrite", (records, store) => {
        old.forEach((item, index) => store.add({ ...item, position: old.length - index }));
        return records.add("prepared", key);
      });
      verify(await read(), old.map(({ result, created_at }) => ({ result, created_at })));
      await transaction(db, "readwrite", records => records.put(old.length, key));
      position = old.length;
    }
    if (typeof position !== "number" || !Number.isSafeInteger(position)) throw Error("Invalid favorite sequence");
    if (window) {
      window(await firstWindow(db, valid));
      return [];
    }
    if (!change) return read();
    const id = "add" in change ? change.add.result.id : change.remove;
    const current: Ordered | undefined = await transaction(db, "readonly", (_, store) => store.get(id));
    if (current !== undefined && !intact(current, valid)) throw Error("Damaged favorite");
    const next = position + 1;
    const row = "add" in change ? { ...change.add, position: next } : undefined;
    if (row && !intact(row, valid)) throw Error("Invalid favorite");
    await transaction(db, "readwrite", (records, store) => {
      if (row) store.put(row);
      else store.delete(id);
      return records.put(next, key);
    });
    verify(await transaction(db, "readonly", (_, store) => store.get(id)), row);
    libraryChannel?.postMessage("favorites");
    return [];
  });
}

export const libraryChannel = typeof BroadcastChannel === "undefined" || typeof document === "undefined"
  ? undefined : new BroadcastChannel("vextessera.library");

// History is capped at 200. Notes use one record per sorted URL set.
function record<T>(key: string, legacy: () => T, validate: (value: T) => boolean, update?: (value: T) => T) {
  return locked(key, async db => {
    const read = (): Promise<{ version: number; value: T; prepared?: boolean } | undefined> =>
      transaction(db, "readonly", store => store.get(key));
    const write = async (value: T) => {
      if (!validate(value)) throw Error("Invalid " + key + ". Original retained.");
      const row = { version, value };
      await transaction(db, "readwrite", store => store.put(row, key));
      verify(await read(), row);
      return value;
    };
    const row = await read();
    if (row !== undefined && (row?.version !== version || !validate(row.value))) throw Error("Damaged " + key);
    if (row?.prepared !== undefined && row.prepared !== true) throw Error("Invalid migration marker");
    let value: T;
    if (!row || row.prepared) {
      value = legacy();
      if (!validate(value)) throw Error("Invalid " + key + ". Original retained.");
      const candidate = { version, value, prepared: true };
      if (!row) await transaction(db, "readwrite", store => store.add(candidate, key));
      verify(await read(), candidate);
      await write(value);
    } else value = row.value;
    return update ? write(update(value)) : value;
  });
}

export function historyEntries(key: string, update?: (entries: HistoryEntry[]) => HistoryEntry[]) {
  return record<HistoryEntry[]>(key, () => JSON.parse(localStorage.getItem(key) ?? "[]"),
    rows => Array.isArray(rows) && rows.every(h => typeof h?.query === "string" && Number.isFinite(h.created_at)), update);
}

export function workspaceNote(key: string, value?: string, expected?: string) {
  return record(key, () => localStorage.getItem(key) ?? localStorage.getItem("sve-workspace-notes") ?? "",
    note => typeof note === "string", value === undefined ? undefined : current => {
      if (expected !== undefined && current !== expected && current !== value)
        throw Error("Notes changed in another tab. Copy your draft before reloading.");
      return value;
    });
}
