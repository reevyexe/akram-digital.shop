import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const files = ["assets/public-pages.js", "assets/storefront-live-data.js"];
const origin = "https://reevyexe.store";
const slash = String.fromCharCode(92);
const cases = [
  ["https://surfshark.com/deal", "https://surfshark.com/deal"],
  ["https://reevyexe.store/redotpay/", "https://reevyexe.store/redotpay/"],
  ["/redotpay/?src=shop", "/redotpay/?src=shop"],
  ["#disclosure", "#disclosure"],
  ["/./redotpay/", "/redotpay/"],
  ["http://surfshark.com/deal", ""],
  ["//evil.example/path", ""],
  ["/" + slash + "evil.example", ""],
  ["/" + slash + slash + "evil.example", ""],
  [slash + slash + "evil.example" + slash + "path", ""],
  ["javascript:alert(1)", ""],
  ["data:text/html,hello", ""],
  ["https://user:pass@evil.example/path", ""],
  ["https://evil.example/" + String.fromCharCode(10) + "@reevyexe.store", ""],
  ["relative/path", ""],
  ["?next=https://evil.example", ""],
  [null, ""],
  [42, ""],
];

for (const file of files) {
  const source = readFileSync(file, "utf8");
  const match = source.match(/function safeHref\(value\)\s*\{[\s\S]*?\n\}/);
  assert.ok(match, `${file}: safeHref function must exist`);
  const safeHref = vm.runInNewContext(`(${match[0]})`, {
    URL,
    location: { origin },
  });
  for (const [input, expected] of cases) {
    assert.equal(safeHref(input), expected, `${file}: URL ${JSON.stringify(input)}`);
  }
}

for (const [file, reference] of [
  ["index.html", "assets/storefront-live-data.js?v=20261227-link-safety"],
  ["discover/index.html", "/assets/public-pages.js?v=20261227-link-safety"],
  ["compare/index.html", "/assets/public-pages.js?v=20261227-link-safety"],
  ["partners/index.html", "/assets/public-pages.js?v=20261227-link-safety"],
  ["members/index.html", "/assets/public-pages.js?v=20261227-link-safety"],
]) {
  assert.ok(readFileSync(file, "utf8").includes(reference), `${file}: cache-busted safe renderer reference must be deployed`);
}
const timezoneChecks = [
  ["tournament/fixtures.html", "new Date(report.submitted_at).toLocaleString(undefined,{dateStyle:'medium',timeStyle:'short',timeZone:'Africa/Algiers'})"],
  ["tournament/archive.html", "new Date(t.completed_at).toLocaleDateString(undefined,{timeZone:'Africa/Algiers'})"],
  ["tournament/hub.html", "timeZone:'Africa/Algiers'"],
  ["tournament/notifications.html", "timeZone:'Africa/Algiers'"],
  ["tournament/official.html", "timeZone:'Africa/Algiers'"],
  ["tournament/admin.html", "timeZone:'Africa/Algiers'"],
  ["tournament/profile.html", "timeZone:'Africa/Algiers'"],
];
for (const [file, reference] of timezoneChecks) {
  assert.ok(readFileSync(file, "utf8").includes(reference), `${file}: timestamps must use Africa/Algiers`);
}
console.log("Published URL sanitizer tests passed for both renderers.");
