export const MAX_BONES = 74;

export const MORE_BONES = {
  // quirk: the hive's hull. Each cell opens, glows and breaks off by itself. One of it stands in a fight.
  "models/warden_swarm.glb": 173,
};

// quirk: who may have finger bones: those seen close up, and those whose hand is the weapon.
export const FINGERS = [
  /^models\/pilot_[a-z]+_(anim|anim_tripo|craft)\.glb$/,
  /^models\/warden_mind\.glb$/,
  /^models\/world_three\/mn_glove\.glb$/,
];

const DIGIT = new Set(["finger", "fingers", "thumb", "thumbs", "pinky", "pinkie", "knuckle"]);
// quirk: words that also name other parts (a ring of cells), so they count only beside a word of a hand or a side.
const UNSURE = new Set(["middle", "ring"]);
const OF_A_HAND = new Set(["hand", "f", "l", "r", "left", "right"]);

export function isFinger(bone) {
  const words = bone
    .replace(/([a-z])([A-Z])/g, "$1 $2")
    .replace(/([A-Z])([A-Z][a-z])/g, "$1 $2")
    .toLowerCase()
    .split(/[^a-z]+/)
    .filter(Boolean);
  if (words.some((word) => DIGIT.has(word))) return true;
  if (words.includes("index") && /\d/.test(bone)) return true;
  return words.some((word) => UNSURE.has(word)) && words.some((word) => OF_A_HAND.has(word));
}

export function rigFaults(doc, file) {
  const faults = [];
  const skins = (doc.skins ?? []).map((skin) => skin.joints);
  const most = Math.max(0, ...skins.map((joints) => joints.length));
  const allowed = MORE_BONES[file] ?? MAX_BONES;
  if (most > allowed) faults.push(`${file}: ${most} bones, at most ${allowed}`);
  if (file in MORE_BONES && most <= MAX_BONES)
    faults.push(`${file}: ${most} bones, take its row out of MORE_BONES`);
  if (!FINGERS.some((who) => who.test(file))) {
    const names = [...new Set(skins.flat())].map((joint) => doc.nodes[joint].name ?? "");
    const fingers = names.filter(isFinger);
    if (fingers.length) faults.push(`${file}: finger bones ${fingers.join(", ")}`);
  }
  return faults;
}
