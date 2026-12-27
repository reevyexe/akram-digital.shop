import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const legal = readFileSync("legal.html", "utf8");
assert.match(legal, /The LDShop eFootball GP link is also an affiliate link/);
assert.match(legal, /روابط Surfshark وAdGuard تسويق بالعمولة[^<]*رابط LDShop لشحن GP في eFootball رابط تسويق بالعمولة/);
assert.match(legal, /Last updated: 2026-12-27/);
console.log("Legal affiliate disclosure checks passed.");
