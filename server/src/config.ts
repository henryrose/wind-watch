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

/** KV keys for the default-location bake. */
export const KV_KEYS = {
  body: "default:body",
  etag: "default:etag",
  /** `last_run_availability_time` of the meta.json the bake was made from, as a decimal string. */
  meta: "default:meta",
  /**
   * NBM `last_run_availability_time` the bake's `extended` was fetched from. Deleted when
   * an NBM fetch fails, so the next cron retries.
   */
  nbmMeta: "default:nbm_meta",
} as const;

/** RRFS bake of the default location: same layout as KV_KEYS under an `rrfs:` prefix. */
export const RRFS_KV_KEYS = {
  body: "rrfs:body",
  etag: "rrfs:etag",
  meta: "rrfs:meta",
  nbmMeta: "rrfs:nbm_meta",
} as const;

/** NBM hourly bake of the default location (`?model=nbm`); `nbmMeta` is unused (no NBM tail). */
export const NBM_KV_KEYS = {
  body: "nbm:body",
  etag: "nbm:etag",
  meta: "nbm:meta",
  nbmMeta: "nbm:nbm_meta",
} as const;

/** KV keys of a model's default-location bake. HRRR keeps its original `default:` keys. */
export function kvKeys(model: ShortModel): { body: string; etag: string; meta: string; nbmMeta: string } {
  if (model === "rrfs") return RRFS_KV_KEYS;
  if (model === "nbm") return NBM_KV_KEYS;
  return KV_KEYS;
}

/** Custom-location responses are cached under this synthetic origin (DESIGN §7). */
export const CUSTOM_CACHE_ORIGIN = "https://wind-watch.cache";

/** How long a custom-location bake is served from the Cache API, seconds. */
export const CUSTOM_CACHE_TTL = 600;

export const USER_AGENT = "wind-watch/1 (personal, non-commercial)";
