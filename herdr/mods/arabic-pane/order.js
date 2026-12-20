import { groups } from "./weights.js";

// Some command-line renderers arrange the cells in visual order themselves.
// Core Text needs logical order. Score both orders using only local spelling
// statistics. Never change terminal text or send a phrase anywhere.
const weights = new Map();
for (const [strength, parts] of groups) {
  for (let i = 0; i < parts.length; i += 3) {
    const key = parts.slice(i, i + 3);
    weights.set(key, strength);
    weights.set(key[2] + key[1] + key[0], -strength);
  }
}

export function directionScore(text) {
  const plain = text.normalize("NFKC").replace(/[\p{M}ـ\u200c\u200d]/gu, "");
  let score = 0;
  for (const word of plain.match(/[ء-غف-ي]{2,}/gu) ?? []) {
    const padded = " " + word + " ";
    for (let i = 0; i < word.length; i++) {
      score += weights.get(padded.slice(i, i + 3)) ?? 0;
    }
  }
  return score;
}

// A vowel sign belongs to the letter before it. A whole number, including
// its decimal separator, retains the same internal order in both directions.
export function flip(text) {
  const units = text.match(/\p{Nd}+(?:[.,٫٬:/-]\p{Nd}+)*|.\p{M}*/gu) ?? [];
  return units.reverse().join("");
}

export function forDisplay(text, alternate = false) {
  const score = directionScore(text);
  const visual = score < -6;
  const ordered = visual !== alternate ? flip(text) : text;
  // Expand previously shaped glyphs only after restoring their order.
  return ordered.replace(/[\uFB50-\uFDFF\uFE70-\uFEFC]/gu, ch => ch.normalize("NFKC"));
}
