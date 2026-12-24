import {
  existsSync,
  linkSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";

export const PUSH_PLACES = 3;
const LOOK_MS = 1000;
const MAX_WAIT_MS = 30 * 60 * 1000;

function alive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    return error.code === "EPERM";
  }
}

const pause = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);

function holder(file) {
  try {
    return Number(readFileSync(file, "utf8"));
  } catch {
    return null;
  }
}

function ticketsAhead(folder, mine) {
  const tickets = readdirSync(folder)
    .filter((name) => /^wait-\d+-\d+$/.test(name))
    .sort();
  for (const name of tickets) {
    if (!alive(Number(name.split("-")[2]))) rmSync(path.join(folder, name), { force: true });
  }
  return tickets.filter((name) => name < mine && existsSync(path.join(folder, name))).length;
}

export function tryPlace(folder, ticket, { places = PUSH_PLACES } = {}) {
  for (let n = 1; n <= places; n++) {
    const place = path.join(folder, `place-${n}`);
    const pid = holder(place);
    if (pid !== null && !alive(pid)) rmSync(place, { force: true });
    try {
      linkSync(ticket, place);
      return place;
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
    }
  }
  return null;
}

// quirk: a wait without end would hold a push for ever, so after half an hour it goes on without a place.
export function takePlace(
  folder,
  {
    places = PUSH_PLACES,
    pid = process.pid,
    log = console.error,
    sleep = pause,
    now = Date.now,
  } = {},
) {
  mkdirSync(folder, { recursive: true });
  const started = now();
  const name = `wait-${String(started).padStart(15, "0")}-${pid}`;
  const ticket = path.join(folder, name);
  writeFileSync(ticket, String(pid));
  let said = null;
  let place = null;
  try {
    while (now() - started < MAX_WAIT_MS) {
      const ahead = ticketsAhead(folder, name);
      if (ahead < places) place = tryPlace(folder, ticket, { places });
      if (place) break;
      if (said !== ahead) log(`pre-push: waiting for a place, ${ahead} ahead, ${places} running`);
      said = ahead;
      sleep(LOOK_MS);
    }
  } finally {
    rmSync(ticket, { force: true });
  }
  return {
    place,
    waitedMs: now() - started,
    release: () => {
      if (place && holder(place) === pid) rmSync(place, { force: true });
    },
  };
}
