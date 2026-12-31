import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const read = path => readFileSync(path, "utf8");
const shared = read("tournament/assets/tournament-supabase.js");
const helperSource = shared.slice(shared.indexOf("// Shared helpers for Arena pages."));
const sandbox = { window: {}, Response };
vm.runInNewContext(helperSource, sandbox);

const rows = [
  { id: "old-open", status: "registration_open", created_at: "2026-12-20T00:00:00Z" },
  { id: "new-live", status: "in_progress", created_at: "2026-12-26T00:00:00Z" },
  { id: "new-open", status: "registration_open", created_at: "2026-12-25T00:00:00Z" },
  ...Array.from({ length: 30 }, (_, index) => ({
    id: "cancelled-" + index, status: "cancelled",
    created_at: new Date(Date.UTC(2026, 11, 31, 0, index)).toISOString()
  }))
];
const calls = [];
const db = { from(table) {
  assert.equal(table, "tournaments");
  let status = "";
  let limit = 0;
  const query = {
    select(value) { this.columns = value; return this; },
    eq(column, value) { assert.equal(column, "status"); status = value; return this; },
    order(column, options) { assert.equal(column, "created_at"); assert.equal(options.ascending, false); return this; },
    limit(value) { limit = value; return this; },
    async maybeSingle() {
      calls.push({ status, limit });
      return { data: rows.filter(row => row.status === status).sort((a,b) => b.created_at.localeCompare(a.created_at))[0] || null, error: null };
    }
  };
  return query;
} };
const chosen = await sandbox.window.arenaCurrentTournament(db, "id,name,status,max_players", ["in_progress", "registration_open"]);
assert.equal(chosen.id, "new-live", "status priority must be applied before lower-priority rows can crowd out candidates");
const newestOpen = await sandbox.window.arenaCurrentTournament(db, "id,name,max_players", ["registration_open"]);
assert.equal(newestOpen.id, "new-open", "same-status selection must choose the newest tournament");
assert.deepEqual(calls.slice(0, 2).map(call => call.status), ["in_progress", "registration_open"]);

const edgeError = await sandbox.window.arenaFunctionMessage(
  { context: new Response(JSON.stringify({ error: "Registration is closed." }), { status: 409 }) },
  "Generic failure"
);
assert.equal(edgeError, "Registration is closed.", "Edge Function response message should be surfaced");

const registration = read("supabase/functions/register-player/index.ts");
assert.ok(registration.includes('"register-player-attempt", 20, 600'), "raw request ceiling missing");
assert.ok(registration.includes('"register-player", 3, 600'), "validated registration ceiling missing");
const clubGuard = registration.indexOf("if (!club) return");
const existingGuard = registration.indexOf("if (existing) return");
const validatedQuota = registration.indexOf('"register-player", 3, 600');
assert.ok(clubGuard >= 0, "invalid club guard must exist");
assert.ok(existingGuard >= 0, "duplicate-account guard must exist");
assert.ok(validatedQuota >= 0, "validated registration quota must exist");
assert.ok(clubGuard < validatedQuota, "invalid club selection must not consume validated quota");
assert.ok(existingGuard < validatedQuota, "duplicate accounts must not consume validated quota");
assert.ok(registration.indexOf('"register-player", 3, 600') < registration.indexOf("register_arena_player_atomic"), "strict quota must run before atomic registration");
const registerPage = read("tournament/register.html");
assert.ok(registerPage.includes('window.arenaCurrentTournament('), "registration UI must use the shared tournament selector");
assert.ok(registerPage.includes('["registration_open", "registration_closed"]'), "registration UI must prioritize the same open tournament and use the pre-draw waiting-list fallback");
assert.ok(registration.includes('.eq("status", "registration_open").order("created_at", { ascending: false })'), "server must select the newest open tournament, matching the UI");
assert.ok(registration.includes('.eq("status", "registration_closed").order("created_at", { ascending: false })'), "server must select the newest closed tournament for the waiting list");
const workflow = read(".github/workflows/frontend-syntax-check.yml");
for (const extension of ["**/*.mjs", "**/*.ts", "**/*.css", "**/*.sql"]) {
  assert.ok(workflow.includes(extension), `workflow must run Arena regression guards when ${extension} files change`);
}

const css = read("tournament/assets/tournament.css");
const navScript = read("tournament/assets/tournament-auth-nav.js");
assert.ok(css.includes("@media(min-width:761px) and (max-width:1279px)"), "tablet navigation breakpoint missing");
assert.ok(navScript.includes('toggle.className = "nav-toggle"'), "shared navigation must inject its toggle");
const htmlPages = ["admin","archive","community","fixtures","friends","hub","index","login","notifications","official","profile","register","reset-password","rules","stats"];
for (const page of htmlPages) {
  const html = read(`tournament/${page}.html`);
  if (html.includes('class="nav-links"')) assert.ok(html.includes("tournament-auth-nav.js"), `${page}.html has nav but does not load shared toggle helper`);
}

const migration = read("tournament/migrations/20261218152145_arena_fixture_reminder_email_notifications.sql");
const worker = read("supabase/functions/arena-draw-worker/index.ts");
assert.ok(migration.includes("WHERE p.id=NEW.user_id AND p.email_verified IS TRUE"), "fixture email must resolve only the notification owner's verified email");
assert.ok(migration.includes("VALUES(fixture.tournament_id,NEW.user_id,recipient,NEW.event_type,NEW.reference_id"), "fixture email outbox must contain one recipient per notification");
assert.ok(worker.includes("to: [mail.recipient_email]"), "email worker must send each outbox row to one recipient");
console.log("Arena regression guards passed: tournament selection, rate limits, Edge Function errors, tablet navigation, and per-recipient fixture email.");
