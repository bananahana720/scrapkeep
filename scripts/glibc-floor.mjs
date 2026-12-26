import { readFileSync } from "node:fs";
import path from "node:path";
import { walkFiles } from "./lib/fs-walk.mjs";

export const GLIBC_FLOOR = "2.31";
const LIBRARY_FOLDERS = ["addons", "native"];
const LOAD = 1;
const DYNAMIC = 2;
const STRTAB = 5n;
const VERNEED = 0x6ffffffen;
const VERNEEDNUM = 0x6fffffffn;

const numbers = (version) => version.split(".").map(Number);

function newer(a, b) {
  const [left, right] = [numbers(a), numbers(b)];
  for (let i = 0; i < Math.max(left.length, right.length); i++) {
    const gap = (left[i] ?? 0) - (right[i] ?? 0);
    if (gap !== 0) return gap > 0;
  }
  return false;
}

function segments(elf) {
  const at = Number(elf.readBigUInt64LE(32));
  const size = elf.readUInt16LE(54);
  return Array.from({ length: elf.readUInt16LE(56) }, (_, i) => {
    const row = at + i * size;
    return {
      type: elf.readUInt32LE(row),
      offset: Number(elf.readBigUInt64LE(row + 8)),
      address: Number(elf.readBigUInt64LE(row + 16)),
      bytes: Number(elf.readBigUInt64LE(row + 32)),
    };
  });
}

export function neededVersions(elf) {
  if (elf.length < 64 || elf.readUInt32BE(0) !== 0x7f454c46 || elf[4] !== 2 || elf[5] !== 1)
    throw new Error("not a 64-bit little-endian ELF library");
  const parts = segments(elf);
  const dynamic = parts.find((part) => part.type === DYNAMIC);
  if (!dynamic) throw new Error("no dynamic section");
  const tags = new Map();
  for (let at = dynamic.offset; at < dynamic.offset + dynamic.bytes; at += 16)
    tags.set(elf.readBigInt64LE(at), Number(elf.readBigUInt64LE(at + 8)));
  const fileOffset = (address) => {
    const home = parts.find(
      (part) =>
        part.type === LOAD && address >= part.address && address < part.address + part.bytes,
    );
    if (!home) throw new Error(`address ${address} is in no loaded part`);
    return address - home.address + home.offset;
  };
  if (!tags.has(VERNEED)) return [];
  const strings = fileOffset(tags.get(STRTAB));
  const text = (at) => elf.toString("latin1", strings + at, elf.indexOf(0, strings + at));
  const names = new Set();
  let library = fileOffset(tags.get(VERNEED));
  for (let i = 0; i < tags.get(VERNEEDNUM); i++) {
    let entry = library + elf.readUInt32LE(library + 8);
    for (let j = 0; j < elf.readUInt16LE(library + 2); j++) {
      names.add(text(elf.readUInt32LE(entry + 8)));
      entry += elf.readUInt32LE(entry + 12);
    }
    library += elf.readUInt32LE(library + 12);
  }
  return [...names];
}

export function tooNew(names, floor = GLIBC_FLOOR) {
  return names
    .filter((name) => name.startsWith("GLIBC_"))
    .filter((name) => {
      const version = name.slice("GLIBC_".length);
      return !/^\d+(\.\d+)*$/.test(version) || newer(version, floor);
    })
    .sort((a, b) => a.localeCompare(b, "en", { numeric: true }));
}

export function glibcFindings(sketchDir) {
  const libraries = LIBRARY_FOLDERS.flatMap((folder) =>
    walkFiles(path.join(sketchDir, folder), {
      baseDir: sketchDir,
      extensions: new Set([".so"]),
      skipHidden: true,
    }),
  );
  return libraries.flatMap(({ rel, full }) => {
    try {
      const names = tooNew(neededVersions(readFileSync(full)));
      return names.length === 0
        ? []
        : [
            {
              file: rel,
              message: `this library asks for ${names.join(", ")}, so it does not load on a Linux with glibc ${GLIBC_FLOOR}: build it against ${GLIBC_FLOOR} (native/horde_stepper/SConstruct does it with Zig)`,
            },
          ];
    } catch (error) {
      return [
        {
          file: rel,
          message: `could not read which glibc it asks for: ${error.message}`,
        },
      ];
    }
  });
}
