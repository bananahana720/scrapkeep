// Draws what is printed on the instruments: the dial's card. Usage: node art.mjs <out dir>
import { writeFileSync } from "node:fs";
import path from "node:path";

const out = process.argv[2];
const at = (r, deg) => {
  const a = ((deg - 90) * Math.PI) / 180;
  return [1024 + Math.cos(a) * r * 1024, 1024 + Math.sin(a) * r * 1024].map((v) => v.toFixed(1));
};
const line = (r0, r1, deg, w, c) => {
  const [a, b] = [at(r0, deg), at(r1, deg)];
  return `<line x1="${a[0]}" y1="${a[1]}" x2="${b[0]}" y2="${b[1]}" stroke="${c}" stroke-width="${w}"/>`;
};
const cream = "#e9dcbb";
let marks = "";
for (let i = 0; i <= 20; i++) {
  const deg = -135 + (270 * i) / 20;
  marks += line(i % 5 ? 0.485 : 0.43, 0.522, deg, i % 5 ? 9 : 24, cream);
}
const [a, b] = [at(0.775, -135), at(0.775, -67.5)];
const heart = "M0 34C-52-6-50-44-24-48C-10-50 0-40 0-30C0-40 10-50 24-48C50-44 52-6 0 34Z";
writeFileSync(
  path.join(out, "dial.svg"),
  `<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="2048"><rect width="2048" height="2048" fill="#15181a"/>
<path d="M${a} A${0.775 * 1024} ${0.775 * 1024} 0 0 1 ${b}" fill="none" stroke="#b84a30" stroke-width="22"/>
<circle cx="1024" cy="1024" r="${0.522 * 1024}" fill="none" stroke="${cream}" stroke-width="5" opacity=".55"/>
${marks}<path transform="translate(1024 1535) scale(3.1)" d="${heart}" fill="${cream}"/></svg>`,
);
