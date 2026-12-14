import { chromium } from "playwright";

const base = process.env.ARENA_BASE_URL || "";
const enabled = process.env.ARENA_RUN_ORDINARY_REMOVAL_DENIAL === "true";
const email = process.env.ARENA_ORDINARY_TEST_EMAIL;
const password = process.env.ARENA_ORDINARY_TEST_PASSWORD;
const targetName = process.env.ARENA_DISPOSABLE_TARGET_NAME;
const expectedSupabaseUrl = process.env.ARENA_STAGING_SUPABASE_URL;

if (!enabled) {
  console.log("SKIP: ordinary-account denial test requires an explicit workflow_dispatch opt-in.");
  process.exit(0);
}
if (!base) {
  throw new Error("Refusing authenticated test without an explicit staging URL.");
}
const parsedBase = new URL(base);
if (parsedBase.protocol !== "https:" || ["reevyexe.store", "www.reevyexe.store"].includes(parsedBase.hostname.toLowerCase())) {
  throw new Error("Refusing authenticated test against the production Reevyexe domain; supply an HTTPS staging site wired to a staging Supabase project.");
}
if (!email || !password || !targetName || !expectedSupabaseUrl) {
  throw new Error("Opted-in ordinary-account test requires ordinary test credentials and the exact disposable target name in GitHub Actions secrets.");
}
if (!targetName.startsWith("ARENA QA DISPOSABLE ")) {
  throw new Error("Refusing test: target name must begin with the exact safety prefix 'ARENA QA DISPOSABLE '.");
}

const browser = await chromium.launch({ headless: true });
const context = await browser.newContext({ viewport: { width: 1280, height: 800 } });
const page = await context.newPage();
const pageErrors = [];
page.on("pageerror", error => pageErrors.push(error.message));

try {
  const loginResponse = await page.goto(new URL("/tournament/login.html", base).toString(), {
    waitUntil: "domcontentloaded",
    timeout: 45000,
  });
  if (!loginResponse || loginResponse.status() < 200 || loginResponse.status() >= 400) {
    throw new Error(`Login page returned HTTP ${loginResponse?.status() ?? "no response"}`);
  }
  const actualSupabaseUrl = await page.evaluate(() => window.arenaSupabase?.supabaseUrl || null);
  if (!actualSupabaseUrl || new URL(actualSupabaseUrl).origin !== new URL(expectedSupabaseUrl).origin) {
    throw new Error("Refusing authenticated test: the site is not connected to the configured staging Supabase project.");
  }
  await page.locator("#signin-email").fill(email);
  await page.locator("#signin-password").fill(password);
  await page.locator("#signin-form button[type=submit]").click();
  await page.waitForURL(url => /\/tournament\/profile\.html$/.test(url.pathname), { timeout: 30000 });

  const identity = await page.evaluate(async () => {
    const result = await window.arenaSupabase.auth.getUser();
    return { id: result.data.user?.id || null, email: result.data.user?.email || null };
  });
  if (!identity.id || !identity.email || identity.email.toLowerCase() !== email.toLowerCase()) {
    throw new Error("Authenticated browser identity did not match the configured ordinary test account.");
  }

  const adminRole = await page.evaluate(async () => {
    const user = (await window.arenaSupabase.auth.getUser()).data.user;
    const { data, error } = await window.arenaSupabase
      .from("tournament_admins")
      .select("role")
      .eq("user_id", user.id)
      .maybeSingle();
    return { role: data?.role || null, error: error?.message || null };
  });
  if (adminRole.error) throw new Error("Could not verify ordinary test account role: " + adminRole.error);
  if (adminRole.role === "owner") throw new Error("Refusing test: configured ordinary account has the owner role.");

  await page.goto(new URL("/tournament/community.html", base).toString(), {
    waitUntil: "domcontentloaded",
    timeout: 45000,
  });
  await page.locator("#players").waitFor({ state: "visible", timeout: 30000 });

  const cards = await page.locator("article.player-card").all();
  let targetCard = null;
  for (const card of cards) {
    const heading = (await card.locator("h3").innerText()).trim();
    if (heading === targetName) {
      targetCard = card;
      break;
    }
  }
  if (!targetCard) throw new Error("The exact disposable target player was not found in Community.");
  if (await targetCard.getByRole("button", { name: "Remove profile", exact: true }).count()) {
    throw new Error("Ordinary account incorrectly received the owner-only Remove profile control.");
  }

  const href = await targetCard.locator('a[href^="profile.html?id="]').getAttribute("href");
  if (!href) throw new Error("Could not resolve the disposable target profile link.");
  const targetId = new URL(href, page.url()).searchParams.get("id");
  if (!targetId || targetId === identity.id) {
    throw new Error("Target must be a different disposable player, not the signed-in ordinary test account.");
  }

  const attempt = await page.evaluate(async ({ targetId, targetName }) => {
    const { data, error } = await window.arenaSupabase.functions.invoke("arena-admin", {
      body: {
        action: "player_action",
        player_id: targetId,
        decision: "delete",
        confirm_display_name: targetName,
        reason: "QA ordinary-account authorization denial check",
      },
    });
    return {
      hasError: Boolean(error),
      status: error?.context?.status ?? null,
      success: data?.success ?? null,
      message: error?.message ?? data?.error ?? null,
    };
  }, { targetId, targetName });

  if (!attempt.hasError || attempt.status !== 403) {
    throw new Error(`Expected HTTP 403 for ordinary account; received status ${attempt.status} and success ${attempt.success}.`);
  }

  await page.reload({ waitUntil: "domcontentloaded" });
  await page.locator("#players").waitFor({ state: "visible", timeout: 30000 });
  const remainingNames = await page.locator("article.player-card h3").allInnerTexts();
  if (!remainingNames.some(name => name.trim() === targetName)) {
    throw new Error("Disposable target disappeared after a denied request; investigate unexpected side effects.");
  }
  if (pageErrors.length) throw new Error(`Uncaught page errors: ${pageErrors.join(" | ")}`);

  console.log("PASS: ordinary account has no owner-only control, direct admin deletion receives HTTP 403, and target remains present.");
} finally {
  await page.evaluate(async () => {
    if (window.arenaSupabase?.auth) await window.arenaSupabase.auth.signOut();
  }).catch(() => {});
  await context.close();
  await browser.close();
}
