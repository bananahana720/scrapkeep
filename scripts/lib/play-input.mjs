// Contacts are judged at 60 pictures a second: set SCRAPKEEP_PLAY_FPS=60 for start and for every act.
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

export function parseInputs(text) {
  const steps = [];
  for (const part of text.split(";")) {
    const words = part.trim().split(/\s+/);
    const [op, x, y, over, duration, whileKey, chord] = words;
    const verb = op.toLowerCase();
    const frames = Math.round(Number(verb === "look" ? duration : x) * fps);
    if (
      (verb === "tap" && words.length === 2) ||
      (verb === "click" && words.length === 3 && [x, y].every((v) => /^\d+$/.test(v)))
    ) {
      steps.push(
        verb === "tap"
          ? { keys: keys(x), frames: 3 }
          : { keys: ["LMB"], click: [+x, +y], frames: 3 },
        { keys: [], frames: 1 },
      );
    } else if (frames > 0 && Number.isSafeInteger(frames) && words.length === 2) {
      steps.push({ keys: verb === "wait" ? [] : keys(op), frames });
    } else if (
      verb === "look" &&
      frames > 0 &&
      Number.isSafeInteger(frames) &&
      [x, y].every((v) => Number.isFinite(+v)) &&
      over === "over" &&
      (words.length === 5 || (words.length === 7 && whileKey === "while"))
    ) {
      steps.push({ keys: chord ? keys(chord) : [], look: [+x, +y], frames });
    } else throw new Error("Bad input: " + part);
  }
  return steps;
}
