import { chromium } from "playwright";

const base = process.env.ARENA_BASE_URL || "https://reevyexe.store";
const email = process.env.ARENA_TEST_EMAIL;
const password = process.env.ARENA_TEST_PASSWORD;

if (!email || !password) {
  console.log("SKIP: Set ARENA_TEST_EMAIL and ARENA_TEST_PASSWORD GitHub Actions secrets to enable authenticated login testing.");
  process.exit(0);
}

const browser = await chromium.launch({ headless: true });
const failures = [];
try {
  const context = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const page = await context.newPage();
  const pageErrors = [];
  page.on("pageerror", error => pageErrors.push(error.message));
  try {
    const response = await page.goto(new URL("/tournament/login.html", base).toString(), {
      waitUntil: "domcontentloaded",
      timeout: 45000,
    });
    if (!response || response.status() < 200 || response.status() >= 400) {
      throw new Error(`Login page returned HTTP ${response?.status() ?? "no response"}`);
    }

    await page.locator("#signin-email").fill(email);
    await page.locator("#signin-password").fill(password);
    await page.locator("#signin-form button[type=submit]").click();

    await page.waitForURL(url => /\/tournament\/profile\.html$/.test(url.pathname), {
      timeout: 30000,
    });

    const sessionKey = await page.evaluate(() =>
      Object.keys(localStorage).find(key => key.startsWith("sb-") && key.endsWith("-auth-token"))
    );
    if (!sessionKey) throw new Error("Login redirected to profile but no Supabase auth session was stored.");

    const status = await page.locator("#login-status").textContent().catch(() => "");
    if (status?.toLowerCase().includes("error")) throw new Error(`Login status reported an error: ${status}`);
    if (pageErrors.length) throw new Error(`Uncaught page errors: ${pageErrors.join(" | ")}`);

    console.log("PASS: dedicated test account authenticated and reached its player profile.");
  } catch (error) {
    failures.push(String(error));
    console.error(`FAIL: authenticated login: ${String(error)}`);
    const status = await page.locator("#login-status").textContent().catch(() => "");
    if (status) console.error(`Login page status: ${status}`);
  } finally {
    await context.close();
  }
} finally {
  await browser.close();
}

if (failures.length) process.exitCode = 1;
