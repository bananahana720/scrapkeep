// Draws what is printed on the instruments: the dial's card. Usage: node art.mjs <out dir>
import { writeFileSync } from "node:fs";
import path from "node:path";

const out = process.argv[2];
const at = (r, deg) => {
  const a = ((deg - 90) * Math.PI) / 180;
  return [1024 + Math.cos(a) * r * 1024, 1024 + Math.sin(a) * r * 1024].map((v) => v.toFixed(1));
};
const cream = "#e9dcbb";
const [a, b] = [at(0.80, -135), at(0.80, -67.5)];
const heart = "M0 34C-52-6-50-44-24-48C-10-50 0-40 0-30C0-40 10-50 24-48C50-44 52-6 0 34Z";
writeFileSync(
  path.join(out, "dial.svg"),
  `<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="2048"><rect width="2048" height="2048" fill="#15181a"/>
<path d="M${a} A${0.80 * 1024} ${0.80 * 1024} 0 0 1 ${b}" fill="none" stroke="#b84a30" stroke-width="22"/>
<path transform="translate(1024 1575) scale(2.9)" d="${heart}" fill="${cream}"/></svg>`,
);
