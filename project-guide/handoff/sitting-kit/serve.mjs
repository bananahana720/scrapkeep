import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { createServer } from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..", "..", "..");
export const VERDICT_FILE = path.join(repo, "artifacts", "local", "sitting-kit", "verdicts.json");
export const MAX_BODY = 256 * 1024;
export const HOST = "127.0.0.1";
const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".md": "text/markdown; charset=utf-8",
  ".svg": "image/svg+xml",
};
const SERVED = new Set(["index.html", "areas.js", "README.md"]);

export function readBuild(cwd = repo) {
  const git = (...args) =>
    execFileSync("git", ["-C", cwd, ...args], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  try {
    return {
      sha: git("rev-parse", "HEAD"),
      short: git("rev-parse", "--short=8", "HEAD"),
      subject: git("log", "-1", "--format=%s"),
      dirty: git("status", "--porcelain").length > 0,
    };
  } catch {
    return { sha: "", short: "unknown", subject: "", dirty: false };
  }
}

export function readVerdicts(file = VERDICT_FILE) {
  if (!existsSync(file)) {
    return {};
  }
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return {};
  }
}

export function writeVerdicts(value, file = VERDICT_FILE) {
  const target = path.resolve(file);
  mkdirSync(path.dirname(target), { recursive: true });
  const temp = `${target}.${process.pid}.${randomUUID().slice(0, 8)}.tmp`;
  try {
    writeFileSync(temp, `${JSON.stringify(value, null, 2)}\n`);
    renameSync(temp, target);
  } catch (error) {
    rmSync(temp, { force: true });
    throw error;
  }
}

function send(res, status, body, type = "application/json; charset=utf-8") {
  res.writeHead(status, {
    "content-type": type,
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
  });
  res.end(typeof body === "string" || Buffer.isBuffer(body) ? body : JSON.stringify(body));
}

function readBody(req, limit) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let refused = false;
    req.on("data", (chunk) => {
      size += chunk.length;
      if (size > limit) {
        if (!refused) {
          refused = true;
          chunks.length = 0;
          reject(new Error("too large"));
        }
      } else if (!refused) {
        chunks.push(chunk);
      }
    });
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    req.on("error", reject);
  });
}

export function sameOrigin(req) {
  const origin = req.headers.origin;
  if (origin === undefined) {
    return true;
  }
  const port = req.socket.localPort;
  return (
    origin === `http://localhost:${port}` ||
    origin === `http://${HOST}:${port}` ||
    origin === `http://[::1]:${port}`
  );
}

export function localHost(req) {
  const raw = String(req.headers.host ?? "")
    .trim()
    .toLowerCase();
  if (!raw) return false;
  if (raw === "::1") return true;
  if (raw.startsWith("[")) {
    const match = /^\[([^\]]+)\](?::(\d+))?$/.exec(raw);
    return Boolean(match && match[1] === "::1");
  }
  const host = raw.replace(/:\d+$/, "");
  return host === "localhost" || host === HOST;
}

export function parseKitArgs(argv = process.argv.slice(2)) {
  let port = 8765;
  let verdictFile = VERDICT_FILE;
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--port") {
      const next = argv[++i];
      if (next === undefined || !/^\d+$/.test(next)) {
        throw new Error(
          `--port requires an integer between 0 and 65535 (got ${next ?? "missing"})`,
        );
      }
      port = Number(next);
      if (!Number.isInteger(port) || port < 0 || port > 65535) {
        throw new Error(`--port must be between 0 and 65535 (got ${next})`);
      }
    } else if (arg === "--verdicts") {
      const next = argv[++i];
      if (!next) {
        throw new Error("--verdicts requires a file path");
      }
      verdictFile = path.resolve(next);
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  return { port, verdictFile };
}

export function createKitServer({
  port = 8765,
  verdictFile = VERDICT_FILE,
  buildOf = readBuild,
} = {}) {
  return createServer(async (req, res) => {
    try {
      await handle(req, res);
    } catch (error) {
      send(res, 500, { error: String(error.message) });
    }
  });

  async function handle(req, res) {
    if (!localHost(req)) {
      send(res, 403, { error: "host not allowed" });
      return;
    }
    let url;
    try {
      url = new URL(req.url ?? "/", `http://${HOST}:${port}`);
    } catch {
      send(res, 400, { error: "bad request target" });
      return;
    }
    if (url.pathname === "/api/build" && req.method === "GET") {
      send(res, 200, buildOf());
    } else if (url.pathname === "/api/verdicts" && req.method === "GET") {
      send(res, 200, readVerdicts(verdictFile));
    } else if (url.pathname === "/api/verdicts" && req.method === "POST") {
      if (!sameOrigin(req)) {
        send(res, 403, { error: "cross-origin write refused" });
        return;
      }
      let parsed;
      try {
        parsed = JSON.parse(await readBody(req, MAX_BODY));
      } catch (error) {
        send(res, error.message === "too large" ? 413 : 400, { error: String(error.message) });
        return;
      }
      if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
        send(res, 400, { error: "body must be a JSON object" });
      } else {
        writeVerdicts(parsed, verdictFile);
        send(res, 200, { ok: true, saved: new Date().toISOString() });
      }
    } else if (req.method === "GET") {
      const name = url.pathname === "/" ? "index.html" : url.pathname.slice(1);
      if (!SERVED.has(name) || !existsSync(path.join(here, name))) {
        send(res, 404, "not found", "text/plain; charset=utf-8");
      } else {
        send(
          res,
          200,
          readFileSync(path.join(here, name)),
          TYPES[path.extname(name)] ?? "application/octet-stream",
        );
      }
    } else {
      send(res, 405, { error: "method not allowed" });
    }
  }
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  const { port, verdictFile } = parseKitArgs();
  const server = createKitServer({ port, verdictFile });
  server.listen(port, HOST, () => {
    console.log(`Sitting Kit on http://localhost:${port}/  (verdicts: ${verdictFile})`);
  });
}
