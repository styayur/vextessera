import type { Favorite, HistoryEntry } from "./types";

const database = "vextessera.library";
const version = 1;
function open() {
  return new Promise<IDBDatabase>((resolve, reject) => {
    const request = indexedDB.open(database, version);
    let blocked = false;
    request.onupgradeneeded = () => {
      const db = request.result;
      db.createObjectStore("favorites", { keyPath: "result.id" });
      db.createObjectStore("records");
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
export function favorites(key: string, valid: (value: unknown) => boolean,
  change?: { add: Favorite } | { remove: string }) {
  return locked(key, async db => {
    const read = async () => {
      const rows: Ordered[] = await transaction(db, "readonly", (_, store) => store.getAll());
      if (rows.some(row => !Number.isSafeInteger(row.position) || !valid(row.result))) throw Error("Damaged favorite");
      return rows.sort((a, b) => b.position - a.position).map(({ result, created_at }) => ({ result, created_at }));
    };
    let position: unknown = await transaction(db, "readonly", records => records.get(key));
    if (position === undefined) {
      const old: Favorite[] = JSON.parse(localStorage.getItem(key) ?? "[]");
      if (!Array.isArray(old) || old.some(item => !valid(item?.result) || !Number.isFinite(item.created_at)))
        throw Error("Invalid favorite. Original retained.");
      await transaction(db, "readwrite", (records, store) => {
        old.forEach((item, index) => store.add({ ...item, position: old.length - index }));
        return records.add(old.length, key);
      });
      verify(await read(), old.map(({ result, created_at }) => ({ result, created_at })));
      position = old.length;
    }
    if (typeof position !== "number" || !Number.isSafeInteger(position)) throw Error("Invalid favorite sequence");
    if (!change) return read();
    const id = "add" in change ? change.add.result.id : change.remove;
    const current: Ordered | undefined = await transaction(db, "readonly", (_, store) => store.get(id));
    if (current !== undefined && (!valid(current.result) || !Number.isSafeInteger(current.position))) throw Error("Damaged favorite");
    const next = position + 1;
    const row = "add" in change ? { ...change.add, position: next } : undefined;
    if (row && !valid(row.result)) throw Error("Invalid favorite");
    await transaction(db, "readwrite", (records, store) => {
      if (row) store.put(row);
      else store.delete(id);
      return records.put(next, key);
    });
    verify(await transaction(db, "readonly", (_, store) => store.get(id)), row);
    return [];
  });
}

// History is capped at 200. Notes use one record per sorted URL set.
function record<T>(key: string, legacy: () => T, validate: (value: T) => boolean, update?: (value: T) => T) {
  return locked(key, async db => {
    const read = (): Promise<{ version: number; value: T } | undefined> =>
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
    const value = row === undefined ? await write(legacy()) : row.value;
    return update ? write(update(value)) : value;
  });
}

export function historyEntries(key: string, update?: (entries: HistoryEntry[]) => HistoryEntry[]) {
  return record<HistoryEntry[]>(key, () => JSON.parse(localStorage.getItem(key) ?? "[]"),
    rows => Array.isArray(rows) && rows.every(h => typeof h?.query === "string" && Number.isFinite(h.created_at)), update);
}

export function workspaceNote(key: string, value?: string) {
  return record(key, () => localStorage.getItem(key) ?? localStorage.getItem("sve-workspace-notes") ?? "",
    note => typeof note === "string", value === undefined ? undefined : () => value);
}
