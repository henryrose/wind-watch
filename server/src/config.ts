// Compile-time constants for the default location (DESIGN §2.1) and KV layout.

import type { ShortModel } from "./openmeteo.js";
import type { Location } from "./types.js";

/** Default location request coordinates; Open-Meteo snaps them to the sea cell. */
export const DEFAULT_LOCATION: Location = {
  name: "Port Townsend Bay",
  lat: 48.09,
  lon: -122.76,
  tz: "America/Los_Angeles",
  cell: "sea",
};

/**
 * KV layout: one value per model, so a bake costs one write (KV's free tier allows 1,000 a day).
 * The value is the payload body; its KV metadata (`StoredMeta`) carries the ETag and the run
 * availability times the bake was made from. HRRR keeps its original `default:body` key.
 */
export const KV_BODY_KEYS = {
  hrrr: "default:body",
  rrfs: "rrfs:body",
  nbm: "nbm:body",
} as const satisfies Record<ShortModel, string>;

/** KV metadata stored beside a bake's body. */
export interface StoredMeta {
  /** `"sha256-<first 16 hex of SHA-256(body)>"` (DESIGN §4.4). */
  etag: string;
  /** `last_run_availability_time` of the model meta.json the bake was made from, decimal string. */
  meta: string;
  /**
   * NBM `last_run_availability_time` the bake's `extended` was fetched from, or null when NBM
   * failed (so the next cron retries) and for the NBM bake itself (no tail).
   */
  nbmMeta: string | null;
}

/** KV key of a model's default-location bake. */
export function kvKey(model: ShortModel): string {
  return KV_BODY_KEYS[model];
}

/** Custom-location responses are cached under this synthetic origin (DESIGN §7). */
export const CUSTOM_CACHE_ORIGIN = "https://wind-watch.cache";

/** How long a custom-location bake is served from the Cache API, seconds. */
export const CUSTOM_CACHE_TTL = 600;

export const USER_AGENT = "wind-watch/1 (personal, non-commercial)";

// ---------------------------------------------------------------------------
// text2sail proxy (docs/capabilities/t2s-endpoints.md §4.2, DESIGN §4.2c)

/** Default upstream when `env.T2S_ORIGIN` is unset (wrangler `[vars]` sets it; `.dev.vars` may point at localhost). */
export const T2S_DEFAULT_ORIGIN = "https://text2sail.fly.dev";
/** A KV copy younger than this is served without asking text2sail, seconds. */
export const T2S_FRESH_S = 60;
/** When text2sail fails, a copy younger than this is served with `X-WW-Stale`, seconds. */
export const T2S_STALE_MAX_S = 86400;
/** Upstream fetch timeout, ms. */
export const T2S_UPSTREAM_TIMEOUT_MS = 4000;
/** Public site origin; the proxy rewrites replay media paths onto it. */
export const SITE_ORIGIN = "https://wind.watch";
