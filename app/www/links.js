// Turns a pasted TikTok / Instagram / YouTube link into something the feed can embed.
// No scraping: only the platforms' own public embed players are used.

export function parseLink(raw) {
  let u;
  try {
    u = new URL(raw.trim());
  } catch {
    return { error: "هذا ليس رابطًا صحيحًا." };
  }
  const host = u.hostname.replace(/^(www\.|m\.)/, "");
  const path = u.pathname;

  if (host === "tiktok.com") {
    const m = path.match(/\/video\/(\d+)/);
    if (!m) return { error: "استخدم رابط المقطع الكامل من تيك توك (فيه ‎/video/‎ ورقم المقطع)، لا الرابط المختصر." };
    return { url: u.href, platform: "tiktok", embed: `https://www.tiktok.com/player/v1/${m[1]}?rel=0&description=0` };
  }
  if (host === "vm.tiktok.com" || host === "vt.tiktok.com") {
    return { error: "الرابط المختصر من تيك توك لا يعمل هنا. افتحه في المتصفح وانسخ الرابط الكامل." };
  }
  if (host === "instagram.com") {
    const m = path.match(/^\/(reel|reels|p|tv)\/([\w-]+)/);
    if (!m) return { error: "استخدم رابط منشور أو ريل من إنستغرام." };
    const kind = m[1] === "reels" ? "reel" : m[1];
    return { url: u.href, platform: "instagram", embed: `https://www.instagram.com/${kind}/${m[2]}/embed/` };
  }
  if (host === "youtube.com" || host === "youtu.be") {
    const id = host === "youtu.be" ? path.slice(1) : path.startsWith("/shorts/") ? path.split("/")[2] : u.searchParams.get("v");
    if (!id || !/^[\w-]{11}$/.test(id)) return { error: "لم أجد رقم المقطع في رابط يوتيوب." };
    return { url: u.href, platform: "youtube", ytId: id };
  }
  return { error: "الروابط المدعومة: تيك توك، إنستغرام، يوتيوب." };
}

export const PLATFORM_NAMES = { tiktok: "تيك توك", instagram: "إنستغرام", youtube: "يوتيوب" };
