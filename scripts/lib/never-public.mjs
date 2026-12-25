import { createHash } from "node:crypto";
import { gitLines } from "./git.mjs";

// quirk: each commit stands here as the sha256 of its full id, because this file is public.
// quirk: a new one is made with: printf %s FULL_COMMIT_ID | sha256sum
export const NEVER_PUBLIC = new Set([
  "39b7082b6f8ffe53d5762d24d3a80738c35fc39dda5933f80f6723cf17cb2c2b",
  "f634bb7a5d3f92d6228a088dab6fb77ae7760e21c0b177e8cbd79e6da92d50da",
  "6af0361232332f7b0d56b9cb0414ae6f2cd6602cf063e8a6e16d99a489bb9869",
]);

export const fingerprint = (sha) => createHash("sha256").update(sha).digest("hex");

export function holdsNeverPublic(tips, { cwd, list = NEVER_PUBLIC } = {}) {
  if (!tips.length) return false;
  return gitLines(["rev-list", ...tips], { cwd }).some((sha) => list.has(fingerprint(sha)));
}
