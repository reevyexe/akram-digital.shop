import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

function luminance(hex) {
  const values = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255);
  const linear = values.map(v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}
function contrast(a, b) {
  const [lighter, darker] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (lighter + 0.05) / (darker + 0.05);
}
const source = readFileSync("index.html", "utf8");
const pairs = [...source.matchAll(/--accent:\s*(#[0-9A-Fa-f]{6});\s*--accent-ink:\s*(#[0-9A-Fa-f]{6})/g)];
assert.equal(pairs.length, 3, "Expected default, system-dark and explicit-dark accent pairs");
for (const [, accent, ink] of pairs) {
  assert.ok(contrast(accent, ink) >= 4.5, `Accent text contrast below WCAG AA: ${accent} on ${ink}`);
}
console.log("Primary accent text contrast meets WCAG AA in all theme declarations.");
