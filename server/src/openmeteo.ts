// Open-Meteo URL building and fetching. The only place upstream URLs exist.

import { USER_AGENT } from "./config.js";
import type { OpenMeteoForecast, OpenMeteoMeta } from "./types.js";

const API = "https://api.open-meteo.com";

/** The short-range models a client can pick with `?model=` (DESIGN §4.2b). */
export type ShortModel = "hrrr" | "rrfs" | "nbm";
export const SHORT_MODELS: readonly ShortModel[] = ["hrrr", "rrfs", "nbm"];

export interface ModelSpec {
  /** Open-Meteo model id, also the payload's `model`. */
  id: "ncep_hrrr_conus" | "ncep_rrfs_conus" | "ncep_nbm_conus";
  /** `forecast_hours` asked for; past the model's last hour Open-Meteo returns nulls. */
  forecastHours: number;
  /**
   * Length of the long runs Open-Meteo splices onto the newest run (HRRR: 48 h runs at
   * 00/06/12/18Z behind hourly 18 h runs), or null when every run has the same length
   * and nothing is spliced (RRFS: one run every 6 h, ~84 h each, checked 2026-11-11).
   */
  longRunHours: number | null;
  /** True when NBM 3-hour blocks are appended after the horizon (§4.2a); false for NBM itself. */
  nbmTail: boolean;
}

export const MODELS: Record<ShortModel, ModelSpec> = {
  hrrr: { id: "ncep_hrrr_conus", forecastHours: 50, longRunHours: 48, nbmTail: true },
  rrfs: { id: "ncep_rrfs_conus", forecastHours: 90, longRunHours: null, nbmTail: true },
  // NBM hourly over the same 90 h as RRFS, for the web comparison page. NBM is natively
  // hourly to ~36 h and 3-hourly after; Open-Meteo interpolates the hours in between.
  nbm: { id: "ncep_nbm_conus", forecastHours: 90, longRunHours: null, nbmTail: false },
};

/** HRRR's Open-Meteo id; kept for callers that predate RRFS. */
export const MODEL = MODELS.hrrr.id;
/** National Blend of Models: the 3-hour tail after the short-range horizon (DESIGN §4.2a), and `?model=nbm`. */
export const NBM_MODEL = "ncep_nbm_conus";

/** A model's run metadata; not rate-limited per Open-Meteo (DESIGN §2.2). */
export function metaURLFor(model: ShortModel): string {
  return `${API}/data/${MODELS[model].id}/static/meta.json`;
}
/** HRRR run metadata. */
export const metaURL = metaURLFor("hrrr");
/** NBM run metadata, same shape. */
export const nbmMetaURL = `${API}/data/${NBM_MODEL}/static/meta.json`;

/** Every hourly series either model is asked for. */
const HOURLY = "wind_speed_10m,wind_direction_10m,wind_gusts_10m,temperature_2m,cloud_cover,precipitation";

export interface ForecastURLOptions {
  lat: number;
  lon: number;
  /** "sea" for the default location, "nearest" for custom ones (DESIGN §2.1, §7). */
  cell: "sea" | "nearest";
  /** "GMT" for the default bake, "auto" for custom locations (the response then carries the tz). */
  timezone: "GMT" | "auto";
  /** Short-range model; HRRR when omitted. */
  model?: ShortModel;
}

export function forecastURL(opts: ForecastURLOptions): string {
  const q = new URLSearchParams({
    latitude: String(opts.lat),
    longitude: String(opts.lon),
    hourly: HOURLY,
    wind_speed_unit: "kn",
    timeformat: "unixtime",
    timezone: opts.timezone,
    forecast_hours: String(MODELS[opts.model ?? "hrrr"].forecastHours),
    models: MODELS[opts.model ?? "hrrr"].id,
    cell_selection: opts.cell,
  });
  return `${API}/v1/forecast?${q.toString()}`;
}

export interface NbmURLOptions {
  lat: number;
  lon: number;
  cell: "sea" | "nearest";
  /** Unix seconds of the first hour wanted (the HRRR horizon). */
  first: number;
  /** Unix seconds of the last hour wanted, inclusive. */
  last: number;
}

/**
 * NBM for exactly the hours [first, last]. `start_hour`/`end_hour` are ISO local times in
 * the request's `timezone`; with `timezone=GMT` they are UTC and `end_hour` is inclusive
 * (checked against the live API 2026-10-26: 13:00Z → 15:00Z five days on gave 123 hours).
 * Always GMT, even for custom locations: only unix times are read from this response.
 */
export function nbmURL(opts: NbmURLOptions): string {
  const q = new URLSearchParams({
    latitude: String(opts.lat),
    longitude: String(opts.lon),
    hourly: HOURLY,
    wind_speed_unit: "kn",
    timeformat: "unixtime",
    timezone: "GMT",
    start_hour: isoHour(opts.first),
    end_hour: isoHour(opts.last),
    models: NBM_MODEL,
    cell_selection: opts.cell,
  });
  return `${API}/v1/forecast?${q.toString()}`;
}

/** `2026-10-28T13:00` for a unix time, UTC. */
function isoHour(t: number): string {
  return new Date(t * 1000).toISOString().slice(0, 16);
}

export class UpstreamError extends Error {
  constructor(
    message: string,
    readonly status?: number,
    /** Open-Meteo's `reason` from an error body, e.g. "No data is available for this location". */
    readonly reason?: string,
  ) {
    super(message);
    this.name = "UpstreamError";
  }
}

/** Fetch JSON with a 10 s timeout and our User-Agent. Throws UpstreamError on non-2xx or bad JSON. */
export async function fetchJSON<T>(url: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers);
  headers.set("User-Agent", USER_AGENT);
  headers.set("Accept", "application/json");
  let res: Response;
  try {
    res = await fetch(url, { ...init, headers, signal: AbortSignal.timeout(10_000) });
  } catch (e) {
    throw new UpstreamError(`fetch failed: ${e instanceof Error ? e.message : String(e)}`);
  }
  if (!res.ok) {
    let reason: string | undefined;
    try {
      const body = (await res.json()) as { reason?: unknown };
      if (typeof body.reason === "string") reason = body.reason;
    } catch {
      // Not JSON; the status is enough.
    }
    throw new UpstreamError(`upstream ${res.status} for ${new URL(url).pathname}${reason ? `: ${reason}` : ""}`, res.status, reason);
  }
  try {
    return (await res.json()) as T;
  } catch (e) {
    throw new UpstreamError(`bad JSON: ${e instanceof Error ? e.message : String(e)}`);
  }
}

/** True when Open-Meteo refused a point because it is outside the model's grid (400 + "No data is available"). */
export function isOutsideCoverage(e: unknown): boolean {
  return e instanceof UpstreamError && e.status === 400 && /no data is available/i.test(e.reason ?? "");
}

export function fetchMeta(model: ShortModel = "hrrr"): Promise<OpenMeteoMeta> {
  return fetchJSON<OpenMeteoMeta>(metaURLFor(model));
}

export function fetchForecast(opts: ForecastURLOptions): Promise<OpenMeteoForecast> {
  return fetchJSON<OpenMeteoForecast>(forecastURL(opts));
}

export function fetchNbmMeta(): Promise<OpenMeteoMeta> {
  return fetchJSON<OpenMeteoMeta>(nbmMetaURL);
}

export function fetchNbm(opts: NbmURLOptions): Promise<OpenMeteoForecast> {
  return fetchJSON<OpenMeteoForecast>(nbmURL(opts));
}
