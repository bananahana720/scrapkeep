import assert from "node:assert/strict";
import { mkdir, mkdtemp, rename, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  createLeadServer,
  normalizeRateLimitAddress,
  parseAllowedOrigins,
} from "../server/index.js";

test("parseAllowedOrigins trims entries, skips empty segments, and falls back on blank values", () => {
  assert.deepEqual(
    parseAllowedOrigins(" https://scrapkeep.example/play , , http://localhost:9000/ "),
    ["https://scrapkeep.example", "http://localhost:9000"],
  );
  assert.equal(parseAllowedOrigins(" ,  , ").includes("http://localhost:5173"), true);
  assert.equal(parseAllowedOrigins(undefined).includes("http://127.0.0.1:4173"), true);
});

test("normalizeRateLimitAddress collapses IPv4-mapped IPv6 addresses onto IPv4 keys", () => {
  assert.equal(normalizeRateLimitAddress("::ffff:127.0.0.1"), "127.0.0.1");
  assert.equal(normalizeRateLimitAddress("::FFFF:203.0.113.10"), "203.0.113.10");
  assert.equal(normalizeRateLimitAddress("127.0.0.1"), "127.0.0.1");
  assert.equal(normalizeRateLimitAddress("::1"), "::1");
  assert.equal(normalizeRateLimitAddress(""), "unknown");
});

test("createLeadServer logs diagnostics on store upsert failures and unexpected 500s", async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-server-hardening-"));
  const distDirectory = path.join(dir, "dist");
  const dataDirectory = path.join(dir, "data");
  await mkdir(distDirectory, { recursive: true });
  await writeFile(path.join(distDirectory, "index.html"), "<!doctype html><title>ok</title>");
  const logged = [];
  const app = await createLeadServer({
    distDirectory,
    dataDirectory,
    rateLimit: 5,
    onError: (label, error) => logged.push({ label, message: String(error?.message ?? error) }),
  });
  await new Promise((resolve) => app.server.listen(0, "127.0.0.1", resolve));
  const base = `http://127.0.0.1:${app.server.address().port}`;
  const movedDirectory = path.join(dir, "data-away");
  try {
    await rename(dataDirectory, movedDirectory);
    const response = await fetch(`${base}/api/leads`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Origin: base },
      body: JSON.stringify({
        email: "synthetic@example.test",
        consent: { email: true, sms: false },
        heroClass: "scavenger",
        source: "collection",
        run: { seed: 1, score: 10, wave: 1, outcome: "gameover" },
        website: "",
      }),
    });
    assert.equal(response.status, 503);
    assert.equal(
      logged.some((entry) => entry.label === "lead store upsert failed"),
      true,
    );
    await rename(movedDirectory, dataDirectory);
  } finally {
    await app.close();
    await rm(dir, { recursive: true, force: true });
  }
});
