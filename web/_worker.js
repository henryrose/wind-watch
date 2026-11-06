// Cloudflare Pages advanced-mode worker: one canonical host.
// The old address and www both 301 to https://wind.watch with the path and query kept,
// so old links, the old QR (/ios) and the app's privacy link keep working.
// Everything else (wind.watch, *.pages.dev previews, localhost) is served as static assets,
// and _redirects still applies to those.
// Only the default export is allowed here (workerd rejects other named exports).

const CANONICAL_HOST = "wind.watch";
const REDIRECT_HOSTS = new Set(["windwatch.wilder-roses.com", "www.wind.watch"]);

export default {
  async fetch(request, env) {
    const u = new URL(request.url);
    if (REDIRECT_HOSTS.has(u.hostname)) {
      return Response.redirect(`https://${CANONICAL_HOST}${u.pathname}${u.search}`, 301);
    }
    return env.ASSETS.fetch(request);
  },
};
