import { history, links, prefs } from "./store.js";
import { loadIndex, Source } from "./source.js";
import { Player } from "./player.js";
import { parseLink, PLATFORM_NAMES } from "./links.js";

const $ = (sel) => document.querySelector(sel);
const feed = $("#feed");
const host = $("#player-host");
const tpl = $("#slide-tpl");

const app = {
  index: null,
  seen: new Set(),
  source: null,
  items: [],      // feed items, parallel to slide elements
  slides: [],
  active: -1,
  loading: false,
  seenTimer: 0,
};

/* ---------------- player ---------------- */
const player = new Player($("#player"), {
  onPlaying(id) {
    const slide = app.slides[app.active];
    if (!slide || app.items[app.active]?.id !== id) return;
    host.classList.add("visible");
    slide.classList.remove("paused");
  },
  onPaused() {
    app.slides[app.active]?.classList.add("paused");
  },
  onEnded() {
    player.replay(); // loop, like shorts
  },
  onError(id) {
    if (app.items[app.active]?.id !== id) return;
    markSeen(app.items[app.active]);
    toast("هذا المقطع غير متاح، ننتقل للتالي");
    setTimeout(() => goTo(app.active + 1), 900);
  },
  onBlocked() {
    $("#unmute").hidden = false;
  },
});

$("#unmute").addEventListener("click", () => {
  player.unmute();
  $("#unmute").hidden = true;
});

/* ---------------- slides ---------------- */
function makeSlide(item) {
  const el = tpl.content.firstElementChild.cloneNode(true);
  const thumb = el.querySelector(".thumb");
  if (item.kind === "yt") {
    thumb.src = `https://i.ytimg.com/vi/${item.id}/hqdefault.jpg`;
    thumb.loading = "lazy";
    el.querySelector(".yt-link").href = `https://www.youtube.com/watch?v=${item.id}`;
  } else {
    el.classList.add("link");
    thumb.remove();
    el.querySelector(".yt-link").remove();
    el.querySelector(".progress").remove();
  }
  el.querySelector(".title").textContent = item.title || "";
  el.querySelector(".scholar").textContent = item.scholar || PLATFORM_NAMES[item.platform] || "";
  el.querySelector(".channel").textContent = item.kind === "yt" ? item.channel : "مقطع أضفته";
  el.querySelector(".tap").addEventListener("click", () => {
    if (item.kind === "yt") player.toggle();
  });
  return el;
}

async function appendMore(n = 6) {
  if (app.loading || app.source.exhausted) return;
  app.loading = true;
  try {
    const more = await app.source.next(n);
    for (const item of more) {
      const el = makeSlide(item);
      el.dataset.i = app.items.length;
      app.items.push(item);
      app.slides.push(el);
      feed.append(el);
      observer.observe(el);
    }
    if (app.source.exhausted) feed.append(endSlide());
  } catch (err) {
    console.error(err);
    if (!app.items.length) showState("load-failed");
    else toast("تعذّر تحميل مقاطع إضافية. تحقق من الاتصال.");
  } finally {
    app.loading = false;
  }
  if (!app.items.length && app.source.exhausted) showState("exhausted");
}

function endSlide() {
  const el = document.createElement("section");
  el.className = "slide";
  el.innerHTML = `<div class="state" style="position:absolute">
    <p>شاهدت كل المقاطع المتاحة لهذا الاختيار. تُضاف مقاطع جديدة كل يوم.</p>
    <div class="state-actions">
      <button class="btn primary" data-act="filter">اختيار مشايخ آخرين</button>
    </div></div>`;
  el.querySelector("[data-act=filter]").addEventListener("click", openFilter);
  return el;
}

/* ---------------- activation ---------------- */
const observer = new IntersectionObserver(
  (entries) => {
    for (const e of entries) if (e.isIntersecting) setActive(Number(e.target.dataset.i));
  },
  { root: feed, threshold: 0.6 },
);

function setActive(i) {
  if (i === app.active || Number.isNaN(i)) return;
  const prev = app.slides[app.active];
  if (prev) {
    prev.classList.remove("paused");
    prev.querySelector(".embed")?.replaceChildren(); // stop TikTok/Instagram embeds
  }
  app.active = i;
  const item = app.items[i];
  const slide = app.slides[i];
  host.classList.remove("visible");
  host.style.top = `${slide.offsetTop}px`;

  if (item.kind === "yt") {
    player.play(item.id);
  } else {
    player.stop();
    const frame = document.createElement("iframe");
    frame.src = item.embed;
    frame.allow = "autoplay; encrypted-media; picture-in-picture";
    frame.referrerPolicy = "strict-origin-when-cross-origin";
    slide.querySelector(".embed").append(frame);
  }

  clearTimeout(app.seenTimer);
  app.seenTimer = setTimeout(() => app.active === i && markSeen(item), 1000);
  if (i >= app.items.length - 3) appendMore();
}

function goTo(i) {
  const slide = app.slides[i];
  if (slide) feed.scrollTo({ top: slide.offsetTop, behavior: "smooth" });
}

function markSeen(item) {
  if (app.seen.has(item.key)) return;
  app.seen.add(item.key);
  history.add(item.key).catch(console.error);
}

// keep the player over the active slide when the viewport changes size
new ResizeObserver(() => {
  const s = app.slides[app.active];
  if (s) host.style.top = `${s.offsetTop}px`;
}).observe(feed);

// progress line
setInterval(() => {
  const bar = app.slides[app.active]?.querySelector(".progress span");
  if (bar) bar.style.width = `${(player.progress() * 100).toFixed(1)}%`;
}, 250);

/* ---------------- state screens ---------------- */
function showState(kind) {
  const box = $("#state");
  const actions = $("#state-actions");
  actions.replaceChildren();
  const button = (label, cls, fn) => {
    const b = document.createElement("button");
    b.className = `btn ${cls}`;
    b.textContent = label;
    b.addEventListener("click", fn);
    actions.append(b);
  };
  if (kind === "loading") {
    $("#state-text").textContent = "جارٍ تحميل المقاطع…";
  } else if (kind === "load-failed") {
    $("#state-text").textContent = "تعذّر تحميل المقاطع. تحقق من اتصالك بالإنترنت ثم أعد المحاولة.";
    button("إعادة المحاولة", "primary", start);
  } else if (kind === "exhausted") {
    $("#state-text").textContent = "شاهدت كل المقاطع المتاحة لهذا الاختيار. تُضاف مقاطع جديدة كل يوم.";
    button("اختيار مشايخ آخرين", "primary", openFilter);
    button("مسح سجل المشاهدة", "quiet", clearHistory);
  }
  box.hidden = false;
}

function hideState() {
  $("#state").hidden = true;
}

let toastTimer = 0;
function toast(text) {
  const t = $("#toast");
  t.textContent = text;
  t.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (t.hidden = true), 2600);
}

/* ---------------- feed lifecycle ---------------- */
function selectedScholars() {
  return new Set(prefs.get("scholars", []).filter((i) => i < (app.index?.scholars.length ?? 0)));
}

function updateFilterLabel() {
  const sel = selectedScholars();
  const names = app.index.scholars;
  $("#filter-label").textContent =
    !sel.size || sel.size === names.length ? "كل المشايخ"
    : sel.size === 1 ? names[[...sel][0]].name
    : `${sel.size} مشايخ`;
}

async function resetFeed() {
  player.stop();
  host.classList.remove("visible");
  for (const s of app.slides) observer.unobserve(s);
  feed.querySelectorAll(".slide").forEach((s) => s.remove());
  app.items = [];
  app.slides = [];
  app.active = -1;
  feed.scrollTop = 0;
  const manual = await links.all().catch(() => []);
  app.source = new Source(app.index, app.seen, selectedScholars(), manual);
  updateFilterLabel();
  await appendMore(6);
  if (app.items.length) hideState();
}

async function start() {
  showState("loading");
  try {
    [app.index, app.seen] = await Promise.all([loadIndex(), history.all()]);
  } catch (err) {
    console.error(err);
    showState("load-failed");
    return;
  }
  player.init().catch(() => toast("تعذّر تحميل مشغّل يوتيوب. تحقق من الاتصال."));
  await resetFeed();
}

/* ---------------- sheets ---------------- */
function openSheet(dialog) {
  dialog.showModal();
}
// Android back button: close the open sheet first, otherwise leave the app.
window.Capacitor?.Plugins?.App?.addListener("backButton", () => {
  const open = document.querySelector("dialog[open]");
  if (open) open.close();
  else window.Capacitor.Plugins.App.exitApp();
});
document.querySelectorAll("dialog").forEach((d) => {
  d.addEventListener("click", (e) => { if (e.target === d) d.close(); }); // tap on backdrop
  d.querySelectorAll("[data-close]").forEach((b) => b.addEventListener("click", () => d.close()));
});

function openFilter() {
  if (!app.index) return;
  const sel = selectedScholars();
  const list = $("#scholar-list");
  list.replaceChildren(
    ...app.index.scholars.map((s, i) => {
      const li = document.createElement("li");
      li.innerHTML = `<label><input type="checkbox" value="${i}"><span class="name"></span><span class="count"></span></label>`;
      li.querySelector("input").checked = !sel.size || sel.has(i);
      li.querySelector(".name").textContent = s.name;
      li.querySelector(".count").textContent = `${s.count.toLocaleString("ar")} مقطع`;
      return li;
    }),
  );
  openSheet($("#filter-sheet"));
}

$("#filter-btn").addEventListener("click", openFilter);
$("#filter-all").addEventListener("click", () => {
  const boxes = [...document.querySelectorAll("#scholar-list input")];
  const all = boxes.every((b) => b.checked);
  boxes.forEach((b) => (b.checked = !all));
});
$("#filter-sheet").addEventListener("close", async () => {
  if ($("#filter-sheet").returnValue !== "apply") return;
  $("#filter-sheet").returnValue = "";
  const chosen = [...document.querySelectorAll("#scholar-list input:checked")].map((b) => Number(b.value));
  if (!chosen.length) {
    toast("اختر شيخًا واحدًا على الأقل");
    return;
  }
  prefs.set("scholars", chosen.length === app.index.scholars.length ? [] : chosen);
  await resetFeed();
});

$("#menu-btn").addEventListener("click", () => {
  if (app.index) {
    const d = new Date(app.index.updated);
    $("#feed-info").textContent =
      `${app.index.total.toLocaleString("ar")} مقطع، آخر تحديث ${d.toLocaleDateString("ar", { day: "numeric", month: "long" })}. شاهدت منها ${app.seen.size.toLocaleString("ar")}.`;
  }
  openSheet($("#menu-sheet"));
});

async function clearHistory() {
  if (!confirm("سيُمسح سجل المشاهدة، وقد تظهر لك مقاطع شاهدتها من قبل. هل تريد المتابعة؟")) return;
  await history.clear();
  app.seen.clear();
  $("#menu-sheet").close();
  toast("تم مسح سجل المشاهدة");
  await resetFeed();
}
$("#clear-history").addEventListener("click", clearHistory);

/* ---------------- manual links ---------------- */
async function renderLinks() {
  const all = await links.all();
  const list = $("#link-list");
  list.replaceChildren(
    ...all.map((l) => {
      const li = document.createElement("li");
      li.innerHTML = `<span class="url"></span><span class="status"></span><button type="button">حذف</button>`;
      li.querySelector(".url").textContent = l.url;
      li.querySelector(".status").textContent = app.seen.has(l.url) ? "شوهد" : PLATFORM_NAMES[l.platform];
      li.querySelector("button").addEventListener("click", async () => {
        await links.remove(l.url);
        renderLinks();
      });
      return li;
    }),
  );
}

$("#open-links").addEventListener("click", async () => {
  $("#menu-sheet").close();
  await renderLinks();
  openSheet($("#links-sheet"));
});

$("#link-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const input = $("#link-input");
  const parsed = parseLink(input.value);
  const err = $("#link-error");
  if (parsed.error) {
    err.textContent = parsed.error;
    err.hidden = false;
    return;
  }
  err.hidden = true;
  await links.put({ ...parsed, added: Date.now() });
  input.value = "";
  await renderLinks();
  app.source?.manual.unshift(parsed);
  toast("أُضيف الرابط، وسيظهر بين المقاطع");
});

start();
