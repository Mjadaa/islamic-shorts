// Local persistence: watch history and manual links in IndexedDB, small prefs in localStorage.
const DB_NAME = "islamic-shorts";
const DB_VERSION = 1;

function open() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, DB_VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains("seen")) db.createObjectStore("seen");
      if (!db.objectStoreNames.contains("links")) db.createObjectStore("links", { keyPath: "url" });
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

const dbp = open();

async function tx(store, mode, fn) {
  const db = await dbp;
  return new Promise((resolve, reject) => {
    const t = db.transaction(store, mode);
    const result = fn(t.objectStore(store));
    t.oncomplete = () => resolve(result?.result ?? result);
    t.onerror = () => reject(t.error);
  });
}

export const history = {
  /** All watched IDs as a Set (YouTube IDs and link URLs). */
  async all() {
    const keys = await tx("seen", "readonly", (s) => s.getAllKeys());
    return new Set(keys);
  },
  add(key) {
    return tx("seen", "readwrite", (s) => s.put(Date.now(), key));
  },
  clear() {
    return tx("seen", "readwrite", (s) => s.clear());
  },
};

export const links = {
  all() {
    return tx("links", "readonly", (s) => s.getAll());
  },
  put(link) {
    return tx("links", "readwrite", (s) => s.put(link));
  },
  remove(url) {
    return tx("links", "readwrite", (s) => s.delete(url));
  },
};

export const prefs = {
  get(key, fallback) {
    try {
      const v = localStorage.getItem(key);
      return v === null ? fallback : JSON.parse(v);
    } catch {
      return fallback;
    }
  },
  set(key, value) {
    localStorage.setItem(key, JSON.stringify(value));
  },
};
