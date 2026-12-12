// Wind Watch web config. The only place an API base lives.
// apiBase "" = fixture mode: the page loads ../fixtures/payload-reference.json
// relative to itself. Set to the deployed Worker origin for live mode, e.g.
//   window.WW_CONFIG = { apiBase: "https://wind-watch.<account>.workers.dev" };
// sailsBase: where /v1/replays (the text2sail proxy) lives for the Sail Replays pages. "" = this site's origin
// (wind.watch routes /v1/* to the Worker); null = static sails only (lib/sails-source.js).
window.WW_CONFIG = { apiBase: "https://wind-watch.wind-watch-server.workers.dev", sailsBase: "" };
