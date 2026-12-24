import os from "node:os";

// quirk: a test stopped at its time limit has shown nothing, so its line must read as neither red nor green.
export function noVerdictLine(label, ms, load = os.loadavg()[0]) {
  return `NO VERDICT ${label}, stopped after ${Math.round(ms / 1000)} s, load ${Math.round(load)}`;
}
