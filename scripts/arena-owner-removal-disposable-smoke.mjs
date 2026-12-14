import { chromium } from "playwright";

const base = process.env.ARENA_BASE_URL || "";
const enabled = process.env.ARENA_RUN_DISPOSABLE_OWNER_REMOVAL === "true";
const email = process.env.ARENA_OWNER_TEST_EMAIL;
const password = process.env.ARENA_OWNER_TEST_PASSWORD;
const targetName = process.env.ARENA_DISPOSABLE_TARGET_NAME;
const expectedSupabaseUrl = process.env.ARENA_STAGING_SUPABASE_URL;

if (!enabled) {
  console.log("SKIP: destructive owner-removal test requires an explicit workflow_dispatch opt-in.");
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
  throw new Error("Opted-in owner-removal test requires owner test credentials and the exact disposable target name in GitHub Actions secrets.");
}
if (!targetName.startsWith("ARENA QA DISPOSABLE ")) {
  throw new Error("Refusing destructive test: target name must begin with the exact safety prefix 'ARENA QA DISPOSABLE '.");
}

const browser = await chromium.launch({ headless: true });
const context = await browser.newContext({ viewport: { width: 1280, height: 800 } });
const page = await context.newPage();
const pageErrors = [];
let promptCount = 0;
let confirmCount = 0;
page.on("pageerror", error => pageErrors.push(error.message));
page.on("dialog", async dialog => {
  if (dialog.type() === "confirm") {
    confirmCount++;
    await dialog.accept();
    return;
  }
  if (dialog.type() === "prompt") {
    promptCount++;
    if (promptCount === 1) await dialog.accept(targetName);
    else if (promptCount === 2) await dialog.accept(password);
    else await dialog.dismiss();
    return;
  }
  await dialog.dismiss();
});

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
    return result.data.user?.email || null;
  });
  if (!identity || identity.toLowerCase() !== email.toLowerCase()) {
    throw new Error("Authenticated browser identity did not match the configured owner test account.");
  }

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
  const removeButton = targetCard.getByRole("button", { name: "Remove profile", exact: true });
  if (!(await removeButton.isVisible())) {
    throw new Error("Owner-only Remove profile action was not visible for the configured target.");
  }

  await removeButton.click();
  await page.getByText("Player account removed.", { exact: true }).waitFor({ state: "visible", timeout: 45000 });
  if (confirmCount !== 1 || promptCount !== 2) {
    throw new Error(`Expected one confirmation and two prompts; received ${confirmCount} confirmation(s) and ${promptCount} prompt(s).`);
  }

  await page.reload({ waitUntil: "domcontentloaded" });
  await page.locator("#players").waitFor({ state: "visible", timeout: 30000 });
  const remainingNames = await page.locator("article.player-card h3").allInnerTexts();
  if (remainingNames.some(name => name.trim() === targetName)) {
    throw new Error("Disposable target remained visible after reload; removal did not persist.");
  }
  if (pageErrors.length) throw new Error(`Uncaught page errors: ${pageErrors.join(" | ")}`);

  console.log("PASS: owner authenticated, exact disposable target removed, and target remained absent after reload.");
} finally {
  await page.evaluate(async () => {
    if (window.arenaSupabase?.auth) await window.arenaSupabase.auth.signOut();
  }).catch(() => {});
  await context.close();
  await browser.close();
}
