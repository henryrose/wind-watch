import { describe, expect, it } from "vitest";
import toml from "../wrangler.toml?raw";

describe("wrangler.toml", () => {
  it("keeps workers.dev on: the shipped clients fetch from it, and `routes` alone turns it off", () => {
    // Top-level keys only: a key after the first [table] would belong to that table.
    const topLevel = toml.split(/^\[/m)[0] ?? "";
    expect(topLevel).toMatch(/^workers_dev = true$/m);
  });
});
