// The deploy id on local script and stylesheet URLs in HTML: used by tools/version-assets.mjs on the static pages and by
// _worker.js for the pages it renders, so both ask for the same files.

// <script src="…js">, <link href="…css">: a local path (not http:, sms:, //cdn), not already versioned
const HTML_REF = /(\b(?:src|href)=")((?![a-z][\w+.-]*:|\/\/)[^"?#]+?\.(?:js|css))(")/g;

export function versionHTML(html, v) {
  return html.replace(HTML_REF, (m, a, url, z) => `${a}${url}?v=${v}${z}`);
}
