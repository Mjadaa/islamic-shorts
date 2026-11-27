// Reads the published feed (index.json + shards) and hands out unwatched clips in random order.
import { prefs } from "./store.js";

// ?feed=<url> overrides the feed for local testing in a desktop browser.
export const FEED_BASE =
  new URLSearchParams(location.search).get("feed") || "https://mjadaa.github.io/islamic-shorts/v1/";

export async function loadIndex() {
  try {
    const res = await fetch(FEED_BASE + "index.json", { cache: "no-cache" });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const index = await res.json();
    prefs.set("index-cache", index);
    return index;
  } catch (err) {
    const cached = prefs.get("index-cache", null);
    if (cached) return cached;
    throw err;
  }
}

function shuffle(arr) {
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [arr[i], arr[j]] = [arr[j], arr[i]];
  }
  return arr;
}

/** A manual link as a feed item. YouTube links play in the shared player like any other clip. */
function linkItem(link) {
  if (link.platform === "youtube") {
    return { kind: "yt", key: link.url, id: link.ytId, title: "", channel: "يوتيوب", scholar: "مقطع أضفته" };
  }
  return { kind: "link", key: link.url, ...link };
}

export class Source {
  /**
   * @param index    parsed index.json
   * @param seen     Set of watched IDs (shared, updated by the app)
   * @param scholars Set of selected scholar indexes (empty = all)
   * @param manual   manual TikTok/Instagram links not yet watched
   */
  constructor(index, seen, scholars, manual = []) {
    this.index = index;
    this.seen = seen;
    this.scholars = scholars.size ? scholars : new Set(index.scholars.map((_, i) => i));
    this.manual = shuffle(manual.filter((l) => !seen.has(l.url)));
    this.queued = new Set();
    this.buffer = [];
    this.usedShards = new Set();
    this.exhausted = false;
  }

  shardWeight(shard) {
    let n = 0;
    for (const [s, count] of Object.entries(shard.scholars)) if (this.scholars.has(Number(s))) n += count;
    return n;
  }

  pickShard() {
    const open = this.index.shards
      .map((s, i) => ({ i, w: this.usedShards.has(i) ? 0 : this.shardWeight(s) }))
      .filter((s) => s.w > 0);
    if (!open.length) return -1;
    let r = Math.random() * open.reduce((a, s) => a + s.w, 0);
    for (const s of open) if ((r -= s.w) <= 0) return s.i;
    return open[open.length - 1].i;
  }

  async fillBuffer() {
    while (this.buffer.length < 10) {
      const i = this.pickShard();
      if (i < 0) break;
      this.usedShards.add(i);
      const res = await fetch(FEED_BASE + this.index.shards[i].file);
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const rows = await res.json();
      const fresh = [];
      for (const [id, ci, seconds, title] of rows) {
        const ch = this.index.channels[ci];
        if (!ch || !this.scholars.has(ch.scholar) || this.seen.has(id) || this.queued.has(id)) continue;
        fresh.push({
          kind: "yt", key: id, id, seconds, title,
          channel: ch.name,
          scholar: this.index.scholars[ch.scholar].name,
        });
      }
      this.buffer.push(...shuffle(fresh));
    }
  }

  /** Next `n` clips, or fewer when everything has been watched. */
  async next(n) {
    const out = [];
    while (out.length < n) {
      if (this.manual.length && Math.random() < 0.25) {
        out.push(linkItem(this.manual.shift()));
        continue;
      }
      if (!this.buffer.length) await this.fillBuffer();
      const item = this.buffer.shift() || (this.manual.length ? linkItem(this.manual.shift()) : null);
      if (!item) {
        this.exhausted = true;
        break;
      }
      if (this.seen.has(item.key)) continue;
      this.queued.add(item.key);
      out.push(item);
    }
    return out;
  }
}
