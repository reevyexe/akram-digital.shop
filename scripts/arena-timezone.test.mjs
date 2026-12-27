import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const checks = [
  ["tournament/fixtures.html", "new Date(report.submitted_at).toLocaleString(undefined,{dateStyle:'medium',timeStyle:'short',timeZone:'Africa/Algiers'})"],
  ["tournament/archive.html", "new Date(t.completed_at).toLocaleDateString(undefined,{timeZone:'Africa/Algiers'})"],
  ["tournament/hub.html", "timeZone:'Africa/Algiers'"],
  ["tournament/notifications.html", "timeZone:'Africa/Algiers'"],
  ["tournament/official.html", "timeZone:'Africa/Algiers'"],
  ["tournament/admin.html", "timeZone:'Africa/Algiers'"],
  ["tournament/profile.html", "timeZone:'Africa/Algiers'"],
];
for (const [file, reference] of checks) {
  assert.ok(readFileSync(file, "utf8").includes(reference), `${file}: timestamps must use Africa/Algiers`);
}
console.log("Arena timestamp timezone checks passed.");
