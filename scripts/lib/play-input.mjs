export const fps = Number(process.env.SCRAPKEEP_PLAY_FPS) || 30;

function keys(text) {
  const values = text.toUpperCase().split("+");
  for (const key of values) {
    if (
      !/^(?:[A-Z0-9]|SPACE|ESCAPE|TAB|SHIFT|CTRL|ALT|ENTER|BACKSPACE|LEFT|RIGHT|UP|DOWN|LMB|RMB|MMB)$/.test(
        key,
      )
    )
      throw new Error("Unknown key " + key);
  }
  return [...new Set(values)];
}

export function parseInputs(text, rate = fps) {
  const steps = [];
  for (const part of text.split(";")) {
    const words = part.trim().split(/\s+/);
    const [op, x, y, over, duration, whileKey, chord] = words;
    const verb = op.toLowerCase();
    const turns = verb === "look" || verb === "aim";
    const frames = Math.round(Number(turns ? duration : x) * rate);
    if (
      (verb === "tap" && words.length === 2) ||
      (verb === "click" && words.length === 3 && [x, y].every((v) => /^\d+$/.test(v)))
    ) {
      steps.push(
        verb === "tap"
          ? { keys: keys(x), frames: rate / 10 }
          : { keys: ["LMB"], click: [+x, +y], frames: rate / 10 },
        { keys: [], frames: 1 },
      );
    } else if (frames > 0 && Number.isSafeInteger(frames) && words.length === 2) {
      steps.push({ keys: verb === "wait" ? [] : keys(op), frames });
    } else if (
      turns &&
      frames > 0 &&
      Number.isSafeInteger(frames) &&
      [x, y].every((v) => Number.isFinite(+v)) &&
      over === "over" &&
      (words.length === 5 || (words.length === 7 && whileKey === "while"))
    ) {
      steps.push({ keys: chord ? keys(chord) : [], [verb]: [+x, +y], frames });
    } else throw new Error("Bad input: " + part);
  }
  return steps;
}

// "x,z,heading,speed" as the game wants it: the height in between is left to the ground there.
export function placed(text) {
  const parts = text.split(",");
  const [x, z, heading = 0, speed = 0] = parts.map(Number);
  if (parts.length < 2 || parts.length > 4 || ![x, z, heading, speed].every(Number.isFinite))
    throw new Error("Use --at=x,z,heading,speed");
  return [x, z, heading, null, speed];
}
