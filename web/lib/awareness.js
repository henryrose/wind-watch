// Web → iOS app awareness (docs/design/web-app-awareness/HANDOFF.md).
// Pure: platform checks and the strip's show rule. No DOM.

export const APP_STORE_URL = 'https://apps.apple.com/us/app/wind-watch-sailing/id6825620891';
export const STRIP_KEY = 'appStripDismissed';
export const STRIP_SNOOZE_MS = 30 * 24 * 60 * 60 * 1000;

// --- Platform -------------------------------------------------------------

// Phones, the devices an sms: link works on. Not iPads, and not Android tablets (no "Mobile" in theirs).
export const PHONE_UA = /iPhone|iPod|Android.*Mobile/;
export const isPhoneUA = (ua) => PHONE_UA.test(ua);

// iPhone / iPod / iPad, including iPadOS which reports itself as a Mac.
export function isIOS(ua, maxTouchPoints = 0) {
  if (/iPhone|iPod|iPad/.test(ua)) return true;
  return /Macintosh/.test(ua) && maxTouchPoints > 1;
}

// Safari proper, the one browser that draws the Smart App Banner. Other iOS
// browsers add their own token (CriOS, FxiOS, EdgiOS…); in-app browsers
// (Slack, Facebook, Instagram, Gmail…) either add a token or drop "Safari/".
const NOT_SAFARI = /CriOS|FxiOS|EdgiOS|OPiOS|OPT\/|DuckDuckGo|YaBrowser|GSA\/|FBAN|FBAV|FB_IAB|Instagram|LinkedInApp|Line\/|Twitter|Slack|Snapchat|Pinterest|GoogleApp|Gmail|Messenger/;
export function isIOSSafari(ua, maxTouchPoints = 0) {
  return isIOS(ua, maxTouchPoints) && /Safari\//.test(ua) && !NOT_SAFARI.test(ua);
}

// §1.4: iOS, not Safari, and not dismissed within the last 30 days.
export function shouldShowStrip({ ua, maxTouchPoints = 0, dismissedAt = null, now = Date.now() }) {
  if (!isIOS(ua, maxTouchPoints) || isIOSSafari(ua, maxTouchPoints)) return false;
  const t = Number(dismissedAt);
  if (dismissedAt != null && Number.isFinite(t) && now - t < STRIP_SNOOZE_MS) return false;
  return true;
}
