import { execFileSync } from "node:child_process";
import {
  unlinkSync,
  openSync,
  readSync,
  closeSync,
  fstatSync,
  renameSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";

export class PendingFrame extends Error {}

// 48 kHz, two channels, 16 bit: what the movie holds. Written here because a pipe into ffmpeg hung for good on a busy Mac.
export function wavFile(pcm) {
  const head = Buffer.alloc(44);
  head.write("RIFF", 0);
  head.writeUInt32LE(36 + pcm.length, 4);
  head.write("WAVEfmt ", 8);
  head.writeUInt32LE(16, 16);
  head.writeUInt16LE(1, 20);
  head.writeUInt16LE(2, 22);
  head.writeUInt32LE(48000, 24);
  head.writeUInt32LE(48000 * 4, 28);
  head.writeUInt16LE(4, 32);
  head.writeUInt16LE(16, 34);
  head.write("data", 36);
  head.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([head, pcm]);
}

export async function pictures(out, cursor) {
  for (let retry = 0; ; retry++) {
    try {
      return frames(out, cursor);
    } catch (err) {
      if (!(err instanceof PendingFrame) || retry === 5) throw err;
      if (!retry) console.warn("Waiting for the movie writer. Retrying the picture.");
      await sleep(50);
    }
  }
}

// quirk: Godot's open AVI has no index yet, and stdio may still hold the tail of the last picture or sound packet, so its offset is kept.
export function frames(out, cursor = {}) {
  const fd = openSync(path.join(out, "play.avi"), "r");
  try {
    const end = fstatSync(fd).size;
    const read = (pos, n) => {
      const buf = Buffer.alloc(n);
      if (readSync(fd, buf, 0, n, pos) !== n)
        throw new PendingFrame("The movie is still being written.");
      return buf;
    };
    const header = read(0, 332);
    const start = header.indexOf("movi");
    if (start < 0 || header.readUInt16LE(318) !== 16 || header.readUInt32LE(308) !== 48000)
      throw new Error("Expected Godot 48 kHz stereo AVI");
    let pos = cursor.pos ?? start + 4;
    const offsets = [],
      audio = [];
    while (pos + 8 <= end) {
      const chunk = read(pos, 8);
      const id = chunk.toString("ascii", 0, 4);
      const n = chunk.readUInt32LE(4);
      if ((id !== "01wb" && id !== "00db") || pos + 8 + n > end) break;
      if (id === "01wb") audio.push(read(pos + 8, n));
      else offsets.push([pos + 8, n]);
      pos += 8 + n + (n % 2);
    }
    if (!offsets.length || (cursor.played != null && cursor.total + offsets.length < cursor.played))
      throw new PendingFrame("The latest picture is still being written.");
    const next = offsets.at(-1);
    const tail = next[0] + next[1] + (next[1] % 2);
    const frame = (i) => read(...offsets[i]);
    const count = offsets.length;
    const total = (cursor.total ?? 0) + count;
    const prefix = path.join(out, String(total).padStart(6, "0"));
    const final = prefix + ".jpg";
    writeFileSync(final, frame(count - 1));
    const size = cursor.size ?? "1600x900";
    if (size !== "1600x900") {
      const match = /^(\d+)x(\d+)$/.exec(size);
      if (!match) throw new Error("Invalid size: " + size);
      const tmp = final + ".tmp.jpg";
      execFileSync("ffmpeg", [
        "-loglevel",
        "error",
        "-y",
        "-i",
        final,
        "-vf",
        `scale=${match[1]}:${match[2]}`,
        "-q:v",
        "2",
        tmp,
      ]);
      renameSync(tmp, final);
    }
    const result = { pos: tail, total, final, size };
    if (cursor.pos) {
      const strip = prefix + "-strip.jpg";
      const wav = prefix + ".wav";
      const samples = Math.min(9, Math.ceil(count / 10));
      const files = [];
      for (let i = 1; i <= samples; i++) {
        const j = Math.ceil((i * count) / samples) - 1;
        const file = prefix + "-" + i + ".jpg";
        writeFileSync(file, frame(j));
        files.push(file);
      }
      const rows = Math.ceil(samples / 3);
      try {
        execFileSync("ffmpeg", [
          "-loglevel",
          "error",
          "-y",
          "-framerate",
          "1",
          "-start_number",
          "1",
          "-i",
          prefix + "-%d.jpg",
          "-frames:v",
          String(samples),
          "-vf",
          `scale=360:204,tile=3x${rows}:padding=2:margin=2:color=0x181818`,
          "-q:v",
          "2",
          strip,
        ]);
      } finally {
        files.forEach((file) => {
          try {
            unlinkSync(file);
          } catch {}
        });
      }
      writeFileSync(wav, wavFile(Buffer.concat(audio.slice(0, count))));
      Object.assign(result, { strip, wav });
    }
    return result;
  } finally {
    closeSync(fd);
  }
}
