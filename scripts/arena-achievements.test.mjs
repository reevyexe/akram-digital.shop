import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const page = readFileSync("tournament/achievements.html", "utf8");
const smoke = readFileSync("scripts/arena-live-browser-smoke.mjs", "utf8");

const definitions = [...page.matchAll(/\['([^']*)','([^']*)','([^']*)'(?:,(\d+))?\]/g)];
assert.ok(definitions.length >= 80, `Expected at least 80 achievement definitions; found ${definitions.length}.`);
const missingThresholds = definitions.filter(([, , , , target]) => target === undefined);
assert.deepEqual(missingThresholds, [], "Every achievement must have an explicit numeric unlock threshold.");

assert.match(page, /\['First Arrival','Register an Arena account','registered',1\]/);
assert.match(page, /\['Profile Complete','Complete your Arena profile','profile',1\]/);
assert.match(page, /\['First Draw','Record your first verified draw','draws',1\]/);
assert.match(page, /\['First Rival',[^\]]*'distinct_rivals',1\]/);
assert.match(page, /\['First Rematch',[^\]]*'repeat',2\]/);
assert.match(page, /profile:p\.display_name&&p\.club_id\?1:0/, "Profile completion must not depend on an optional Instagram link.");
assert.match(page, /distinct_rivals:distinctRivals/, "First Rival must count distinct opponents.");
assert.match(page, /repeat:repeatOpponentCount/, "Rematch progress must use the actual repeat-opponent match count.");
assert.match(page, /rivalry=Math\.max\(0,\.\.\.Object\.values\(friendlyRivalCounts\)\)/, "Friendly rivalry badges must count Friendly matches only.");
assert.match(page, /toLocaleDateString\('en-CA',\{timeZone:'Africa\/Algiers'\}\)/, "Different-day achievements must use Algeria's local calendar date.");
assert.match(page, /season_matches:official\?\.filter\(m=>p\.tournament_id&&m\.tournament_id===p\.tournament_id\)/, "Season match progress must not combine separate tournaments.");
assert.match(page, /m\.score_1!=null&&m\.score_2!=null/, "Missing scores must not be counted as a draw.");
assert.match(page, /String\(a\.id\)\.localeCompare\(String\(b\.id\)\)/, "Match ordering needs a deterministic tie-breaker.");
assert.match(page, /friendlyUnavailable\?/, "A failed Friendly data read must be visible instead of silently appearing as zero progress.");
assert.match(page, /Coming later: verified Championship\/community records are not available yet/, "Unsupported badges must be labelled honestly.");

assert.equal((smoke.match(/"\/tournament\/achievements\.html"/g) || []).length, 2,
  "Achievements must appear exactly once in browser routes and once in consent-gated routes.");
console.log(`Validated ${definitions.length} Arena achievement definitions and regression rules.`);
