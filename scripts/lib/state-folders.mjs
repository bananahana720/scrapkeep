import { spawnSync } from "node:child_process";
import {
  existsSync,
  lstatSync,
  readdirSync,
  readFileSync,
  readlinkSync,
  realpathSync,
} from "node:fs";
import path from "node:path";

const STATE_NAME = /^(state|home|state-.+|.+-state)$/;
const SHAPES = [
  ["data/godot"],
  ["data/Library"],
  ["godot/app_userdata"],
  ["Library/Application Support/godot"],
  ["data", "config"],
  ["data", "cache"],
];

const shaped = (dir) =>
  SHAPES.some((parts) => parts.every((part) => existsSync(path.join(dir, part))));

export function statesDir(root) {
  const local = path.join(root, "artifacts/local");
  if (!existsSync(local)) return null;
  const real = realpathSync(local);
  if (!real.startsWith(realpathSync(root) + path.sep))
    throw new Error(`artifacts/local of ${root} leads outside the checkout, to ${real}`);
  return real;
}

function entries(dir) {
  try {
    return readdirSync(dir, { withFileTypes: true });
  } catch {
    return [];
  }
}

// quirk: a GPU baseline view holds its four folders beside its results, so only those four may go.
const VIEW_FOLDERS = ["home", "config", "state", "data"];

export function* findStates(dir, parent = "") {
  const list = entries(dir);
  if (list.some((entry) => entry.name === ".git")) return;
  const name = path.basename(dir);
  if ((STATE_NAME.test(name) || STATE_NAME.test(parent)) && shaped(dir)) {
    yield { at: dir, parts: [dir] };
    return;
  }
  const view = ["data/godot", "data/Library"].some((part) => existsSync(path.join(dir, part)));
  if (view && existsSync(path.join(dir, "target.json"))) {
    const parts = VIEW_FOLDERS.map((part) => path.join(dir, part)).filter((at) => existsSync(at));
    yield { at: dir, parts };
    return;
  }
  for (const entry of list) {
    if (entry.isDirectory() && entry.name !== "node_modules")
      yield* findStates(path.join(dir, entry.name), name);
  }
}

export function measureState(parts, deadline = Infinity) {
  let bytes = 0;
  let newest = 0;
  const todo = [...parts];
  while (todo.length && Date.now() < deadline) {
    const at = todo.pop();
    let stat;
    try {
      stat = lstatSync(at);
    } catch {
      continue;
    }
    bytes += stat.blocks * 512;
    newest = Math.max(newest, stat.mtimeMs);
    if (stat.isDirectory()) for (const entry of entries(at)) todo.push(path.join(at, entry.name));
  }
  return { bytes, newest };
}

export const gigabytes = (bytes) => `${(bytes / 1e9).toFixed(bytes < 1e8 ? 3 : 1)} GB`;

const within = (at, dir) => at === dir || at.startsWith(dir + path.sep);

function read(get) {
  try {
    return get();
  } catch {
    return null;
  }
}

function procUsers() {
  const pids = readdirSync("/proc").filter((name) => /^\d+$/.test(name) && +name !== process.pid);
  return pids.map((pid) => {
    const at = `/proc/${pid}`;
    const cwd = read(() => readlinkSync(`${at}/cwd`));
    const open = (read(() => readdirSync(`${at}/fd`)) ?? [])
      .map((fd) => read(() => readlinkSync(`${at}/fd/${fd}`)))
      .filter(Boolean);
    const words = (file) =>
      (read(() => readFileSync(`${at}/${file}`, "utf8")) ?? "").split("\0").filter(Boolean);
    const named = [
      ...words("cmdline"),
      ...words("environ").filter((pair) => !/^(PWD|OLDPWD)=/.test(pair)),
    ].map((word) => path.resolve(cwd ?? "/", word.slice(word.indexOf("=") + 1)));
    return { inside: [cwd, ...open].filter(Boolean), named };
  });
}

function listed(command, args) {
  const ran = spawnSync(command, args, { encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
  if (ran.error || !ran.stdout)
    throw new Error(`${command} listed no process, so nothing is known to be unused`);
  return ran.stdout.split("\n");
}

// quirk: macOS has no /proc, so lsof gives working folders and open files and ps -E the words and environment.
function macUsers() {
  let pid = "";
  const inside = [];
  for (const line of listed("lsof", ["-nP", "-u", String(process.getuid()), "-Fpn"])) {
    if (line.startsWith("p")) pid = line.slice(1);
    else if (line.startsWith("n/") && +pid !== process.pid) inside.push(line.slice(1));
  }
  const commands = listed("ps", ["-axwwE", "-o", "pid=,command="])
    .filter((line) => Number.parseInt(line, 10) !== process.pid)
    .map((line) => ({
      line: `${line} `,
      inside: [],
      named: line.split(/[\s=]+/).filter((word) => word.startsWith("/")),
    }));
  return [{ inside, named: [] }, ...commands];
}

export function inUse(local, platform = process.platform) {
  const seen = new Map();
  // quirk: a process may name a folder through a link, as every macOS path under /var does.
  const real = (ref) => {
    if (!seen.has(ref)) seen.set(ref, read(() => realpathSync(ref)) ?? ref);
    return seen.get(ref);
  };
  const users = (platform === "linux" ? procUsers() : macUsers()).map((user) => ({
    ...user,
    named: user.named.map(real),
  }));
  const holds = (dir, { inside, named, line }) =>
    Boolean(line?.includes(`${dir}/`)) ||
    [...inside, ...named].some((ref) => within(ref, dir)) ||
    named.some((ref) => ref !== local && within(ref, local) && within(dir, ref));
  return (dir) => users.some((user) => holds(dir, user));
}
