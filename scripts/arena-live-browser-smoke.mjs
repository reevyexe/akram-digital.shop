import { chromium } from "playwright";

const base = process.env.ARENA_BASE_URL || "https://reevyexe.store";
const isolatedPreview = ["127.0.0.1", "localhost"].includes(new URL(base).hostname);
const routes = [
  "/",
  "/legal.html",
  "/discover/",
  "/redotpay/",
  "/services/",
  "/partners/",
  "/compare/",
  "/journal/",
  "/members/",
  "/tournament/",
  "/tournament/rules.html",
  "/tournament/login.html",
  "/tournament/register.html",
  "/tournament/community.html",
  "/tournament/friends.html",
  "/tournament/hub.html",
  "/tournament/fixtures.html",
  "/tournament/friendly.html",
  "/tournament/achievements.html",
  "/tournament/reset-password.html",
  "/tournament/profile.html",
  "/tournament/archive.html",
  "/tournament/notifications.html",
  "/tournament/official.html",
  "/tournament/stats.html",
  "/tournament/admin.html",
];

const consentGatedArenaRoutes = ["/tournament/", "/tournament/rules.html", "/tournament/community.html", "/tournament/friends.html", "/tournament/hub.html", "/tournament/fixtures.html", "/tournament/friendly.html", "/tournament/achievements.html", "/tournament/profile.html", "/tournament/archive.html", "/tournament/official.html", "/tournament/stats.html"];
const trackerFreeArenaRoutes = ["/tournament/admin.html", "/tournament/login.html", "/tournament/notifications.html", "/tournament/register.html", "/tournament/reset-password.html"];

const browser = await chromium.launch({ headless: true });
const failures = [];
try {
  for (const route of routes) {
    const url = new URL(route, base).toString();
    const profiles = [
      { name: "desktop", viewport: { width: 1280, height: 900 } },
      { name: "tablet", viewport: { width: 1024, height: 900 } },
      { name: "mobile", viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true },
    ];
    for (const profile of profiles) {
      const context = await browser.newContext({
        viewport: profile.viewport,
        isMobile: Boolean(profile.isMobile),
        hasTouch: Boolean(profile.hasTouch),
      });
      const page = await context.newPage();
      const navigationUrl = route === "/tournament/" && profile.name === "desktop"
        ? url + "?fbclid=synthetic-test"
        : url;
      if (route === "/tournament/" && profile.name === "desktop") {
        await page.setExtraHTTPHeaders({
          referer: new URL("/campaign?fbclid=synthetic-referrer", base).toString(),
        });
      }
      // PR previews must never query the live Supabase project. Public pages can
      // still be smoke-tested with their static fallback states in this mode.
      if (isolatedPreview) {
        await page.addInitScript(() => {
          const originalSetItem = Storage.prototype.setItem;
          Storage.prototype.setItem = function (key, value) {
            if (key === "reevyexe_privacy_choices_v1") throw new DOMException("Simulated localStorage write failure", "QuotaExceededError");
            return originalSetItem.call(this, key, value);
          };
        });
        await page.route("**://**.supabase.co/**", route => route.abort());
        await page.route("https://www.googletagmanager.com/**", route => route.abort());
        await page.route("https://utt.impactcdn.com/**", route => route.abort());
      }
      const pageErrors = [];
      page.on("pageerror", error => pageErrors.push(error.message));
      try {
        const response = await page.goto(navigationUrl, { waitUntil: "domcontentloaded", timeout: 45000 });
        if (!response) throw new Error("Navigation returned no HTTP response");
        if (response.status() < 200 || response.status() >= 400) {
          throw new Error(`HTTP ${response.status()}`);
        }
        await page.locator("body").waitFor({ state: "visible", timeout: 10000 });
        if (route.startsWith("/tournament/") && profile.name === "desktop") {
          const layout = await page.locator(".nav").evaluate(nav => {
            const shell = nav.getBoundingClientRect();
            const links = [...nav.querySelectorAll(".nav-links a")].map(link => {
              const rect = link.getBoundingClientRect();
              return { top: Math.round(rect.top), right: rect.right };
            });
            const tops = links.map(link => link.top);
            return { shellRight: shell.right, topSpread: Math.max(0, ...tops) - Math.min(...tops), lastRight: Math.max(0, ...links.map(link => link.right)) };
          });
          if (layout.topSpread > 8 || layout.lastRight > layout.shellRight + 2) {
            throw new Error("Arena desktop navigation wraps or overflows at 1280px: " + JSON.stringify(layout));
          }
          console.log("PASS 1280px " + route + " keeps the full navigation on one line.");
        }
        if (route.startsWith("/tournament/") && profile.name === "tablet") {
          const menu = page.locator(".nav-toggle");
          await menu.waitFor({ state: "visible", timeout: 10000 });
          if (await menu.getAttribute("aria-expanded") !== "false") {
            throw new Error("Arena tablet navigation must start collapsed.");
          }
          await menu.click();
          await page.locator(".nav-links.is-open").waitFor({ state: "visible", timeout: 5000 });
          if (await menu.getAttribute("aria-expanded") !== "true") {
            throw new Error("Arena tablet Menu control did not update aria-expanded.");
          }
          console.log("PASS tablet " + route + " exposes a working Menu control.");
        }
        if (route === "/" ) {
          await page.waitForSelector(".rx-scroll-progress[role='progressbar']", { state: "attached", timeout: 10000 });
          const initialMotion = await page.evaluate(() => ({
            progressLabel: document.querySelector(".rx-scroll-progress")?.getAttribute("aria-label"),
            progressValue: document.querySelector(".rx-scroll-progress")?.getAttribute("aria-valuenow"),
            storyPinned: Boolean(document.querySelector(".efootball-topup-head")?.classList.contains("rx-story-pin")),
          }));
          if (initialMotion.progressLabel !== "Page reading progress" || !/^\d+(?:\.\d+)?$/.test(initialMotion.progressValue || "")) {
            throw new Error("Storefront scroll progress indicator is missing accessible progress semantics.");
          }
          if (initialMotion.storyPinned !== (profile.name === "desktop")) {
            throw new Error("Storefront storytelling pin does not match the desktop/mobile breakpoint.");
          }
          const heroBackground = await page.locator(".hero").evaluate(el => getComputedStyle(el).backgroundImage);
          if (!heroBackground.includes("reevyexe-cinematic.svg")) {
            throw new Error("The cinematic hero image is missing from the computed background; parallax would be invisible.");
          }
          const progressResize = await page.evaluate(async () => {
            const html = document.documentElement;
            const oldScrollBehavior = html.style.scrollBehavior;
            html.style.scrollBehavior = "auto";
            const grid = document.getElementById("grid");
            const spacer = document.createElement("div");
            spacer.id = "rx-progress-resize-probe";
            spacer.style.cssText = "grid-column:1/-1;height:800px";
            grid.appendChild(spacer);
            await new Promise(resolve => setTimeout(resolve, 60));
            window.scrollTo(0, 240);
            await new Promise(resolve => setTimeout(resolve, 60));
            const heightBefore = document.documentElement.scrollHeight;
            const before = Number(document.querySelector(".rx-scroll-progress")?.getAttribute("aria-valuenow"));
            const extra = document.createElement("div");
            extra.id = "rx-progress-resize-extra";
            extra.style.cssText = "grid-column:1/-1;height:1800px";
            grid.appendChild(extra);
            await new Promise(resolve => setTimeout(resolve, 140));
            const heightAfter = document.documentElement.scrollHeight;
            const after = Number(document.querySelector(".rx-scroll-progress")?.getAttribute("aria-valuenow"));
            spacer.remove();
            extra.remove();
            html.style.scrollBehavior = oldScrollBehavior;
            window.scrollTo(0, 0);
            return { before, after, heightBefore, heightAfter };
          });
          if (!Number.isFinite(progressResize.before) || !Number.isFinite(progressResize.after) ||
              progressResize.heightAfter <= progressResize.heightBefore || progressResize.after >= progressResize.before) {
            throw new Error("Scroll progress did not update after a catalogue content-height change without a scroll or resize event: " + JSON.stringify(progressResize));
          }
          await page.emulateMedia({ reducedMotion: "reduce" });
          await page.waitForTimeout(1200);
          const reducedMotionClasses = await page.evaluate(() => ({
            mediaMatches: window.matchMedia("(prefers-reduced-motion: reduce)").matches,
            motionReady: document.documentElement.classList.contains("rx-motion-ready"),
            storyPinned: Boolean(document.querySelector(".efootball-topup-head")?.classList.contains("rx-story-pin")),
          }));
          if (!reducedMotionClasses.mediaMatches || reducedMotionClasses.motionReady || reducedMotionClasses.storyPinned) {
            throw new Error("Reduced-motion preference change did not disable reveals and the storytelling pin: " + JSON.stringify(reducedMotionClasses));
          }
          const reducedMotionState = await page.evaluate(async () => {
            window.scrollTo(0, 240);
            await new Promise(resolve => setTimeout(resolve, 60));
            const progress = document.querySelector(".rx-scroll-progress");
            const value = Number(progress?.getAttribute("aria-valuenow"));
            const transform = progress?.querySelector("span") ? getComputedStyle(progress.querySelector("span")).transform : "none";
            const scale = transform === "none" ? 1 : new DOMMatrixReadOnly(transform).a;
            return {
              progressExists: Boolean(progress),
              progressValue: value,
              progressScale: scale,
              heroParallax: document.querySelector(".hero")?.style.getPropertyValue("--rx-parallax-y") || "",
              hiddenRevealCount: [...document.querySelectorAll(".reveal")].filter(el => getComputedStyle(el).opacity === "0").length,
            };
          });
          if (!reducedMotionState.progressExists || reducedMotionState.heroParallax || reducedMotionState.hiddenRevealCount) {
            throw new Error("Storefront reduced-motion mode leaves animated, hidden, or parallax content active.");
          }
          if (reducedMotionState.progressValue <= 0 || Math.abs(reducedMotionState.progressScale - reducedMotionState.progressValue / 100) > 0.015) {
            throw new Error("Reduced-motion mode does not preserve the visible scroll-progress value: " + JSON.stringify(reducedMotionState));
          }
          await page.emulateMedia({ reducedMotion: "no-preference" });
          await page.waitForTimeout(1200);
          const restoredMotion = await page.evaluate(() => document.documentElement.classList.contains("rx-motion-ready"));
          if (!restoredMotion) throw new Error("Storefront did not restore motion after the reduced-motion preference was removed.");
          const restoredPin = await page.locator(".efootball-topup-head").evaluate(el => el.classList.contains("rx-story-pin"));
          if (restoredPin !== (profile.name === "desktop")) {
            throw new Error("Storefront did not restore the correct storytelling pin after reduced-motion preference changed.");
          }
        }
        if (route === "/tournament/friendly.html" && profile.name === "tablet") {
          const menuToggle = page.locator(".nav-toggle");
          await menuToggle.waitFor({ state: "visible", timeout: 10000 });
          await menuToggle.click();
          if (!(await page.locator(".nav-links.is-open").count())) {
            throw new Error("Friendly Matches tablet navigation menu did not open.");
          }
        }
        if (consentGatedArenaRoutes.includes(route)) {
          await page.locator("#rx-consent-title").waitFor({ state: "visible", timeout: 15000 });
          if (await page.locator('script[src*="analytics.js"],script[data-rx-tracker],script[src*="googletagmanager"],script[src*="impactcdn"]').count()) {
            throw new Error("Arena optional tracking loaded before a privacy choice.");
          }
          if (profile.name === "desktop") {
            await page.locator(".rx-consent-panel .rx-consent-actions").first().locator("button").first().click();
            await page.waitForFunction(() => Boolean(document.querySelector('script[data-rx-tracker="ga4"]')) && Boolean(document.querySelector('script[data-rx-tracker="impact"]')), { timeout: 10000 });
            if (route === "/tournament/") {
              await page.waitForFunction(() => (window.dataLayer || []).some(args => args && args[0] === "set" && args[1] === "page_location"), { timeout: 10000 });
              const cleanLocations = await page.evaluate(() => (window.dataLayer || []).filter(args => args && args[0] === "set" && (args[1] === "page_location" || args[1] === "page_referrer")).map(args => ({ key: args[1], value: args[2] })));
              if (!cleanLocations.some(item => item.key === "page_location" && item.value === new URL(navigationUrl).origin + new URL(navigationUrl).pathname) ||
                  !cleanLocations.some(item => item.key === "page_referrer" && item.value === new URL(navigationUrl).origin + "/campaign") ||
                  cleanLocations.some(item => item.value.includes("?"))) {
                throw new Error("GA4 global page_location/page_referrer settings did not strip synthetic query parameters.");
              }
              console.log("PASS desktop Arena GA4 global page_location and page_referrer strip query strings.");
            }
            console.log("PASS desktop " + route + " loads GA4 and Impact only after explicit opt-in.");
          } else {
            await page.locator(".rx-consent-panel .rx-consent-actions").first().locator("button").nth(1).click();
            await page.waitForFunction(() => document.querySelector("#rx-consent-panel")?.hidden === true, { timeout: 5000 });
            if (await page.locator('script[data-rx-tracker],script[src*="googletagmanager"],script[src*="impactcdn"]').count()) {
              throw new Error("Rejecting optional tracking did not keep Arena trackers blocked.");
            }
            console.log("PASS mobile " + route + " keeps GA4 and Impact blocked after rejection.");
          }
        }
        if (trackerFreeArenaRoutes.includes(route)) {
          if (await page.locator('script[data-rx-tracker],script[src*="analytics.js"],script[src*="googletagmanager"],script[src*="impactcdn"]').count()) {
            throw new Error("A tracker-free Arena page unexpectedly loaded optional tracking.");
          }
          console.log("PASS " + profile.name + " " + route + " has no optional analytics or affiliate tracker.");
        }
        const consentRoutes = ["/", "/legal.html", "/discover/", "/redotpay/", "/services/", "/partners/", "/compare/", "/journal/", "/members/"];
        if (consentRoutes.includes(route)) {
          await page.locator("#rx-consent-title").waitFor({ state: "visible", timeout: 15000 });
          if (await page.locator('script[src*="analytics.js"],script[data-rx-tracker]').count()) {
            throw new Error("Optional analytics or affiliate tracking loaded before a privacy choice.");
          }
          if (route === "/redotpay/" && profile.name === "desktop") {
            await page.locator(".rx-consent-panel .rx-consent-actions").first().locator("button").first().click();
            await page.waitForTimeout(500);
            const redotpayConsentState = await page.evaluate(() => ({
              panelHidden: document.querySelector("#rx-consent-panel")?.hidden,
              choice: localStorage.getItem("reevyexe_privacy_choices_v1"),
              gaDisable: window["ga-disable-G-M27L5GF8SM"],
              trackers: [...document.scripts].filter(s => /analytics\.js|impactcdn/.test(s.src)).map(s => ({
                src: s.src,
                tracker: s.getAttribute("data-rx-tracker"),
              })),
            }));
            console.log("RedotPay consent diagnostic: " + JSON.stringify(redotpayConsentState));
            await page.waitForFunction(() => Boolean(document.querySelector('script[data-rx-tracker="ga4"]')), { timeout: 10000 });
            await page.route("https://url.hk/**", route => route.abort());
            await page.locator('a[href="https://url.hk/a/ywy6fk"][data-product="redotpay-referral"]').click();
            await page.waitForFunction(() => (window.dataLayer || []).some(args =>
              args && args[0] === "event" && args[1] === "referral_click" &&
              args[2] && args[2].partner === "redotpay" && args[2].product_id === "redotpay-referral"
            ), { timeout: 5000 });
            console.log("PASS desktop RedotPay referral CTA emits referral_click after affiliate-attribution consent.");
          }
          if (route === "/") {
            const initialReject = page.locator(".rx-consent-panel .rx-consent-actions").first().locator("button").nth(1);
            await initialReject.click();
            await page.waitForFunction(() => document.querySelector("#rx-consent-panel")?.hidden === true, { timeout: 5000 });
          }
        }
        if (route === "/legal.html") {
          let currentLanguage = await page.locator("html").getAttribute("lang");
          if (currentLanguage !== "ar") await page.locator("#lang").click();
          const arabicDirection = await page.locator("html").getAttribute("dir");
          const arabicText = await page.locator("#privacy [data-l='ar']").innerText();
          if (await page.locator("html").getAttribute("lang") !== "ar" || arabicDirection !== "rtl" || !arabicText.includes("رابط Instagram المطلوب")) {
            throw new Error("Arabic legal/privacy content or RTL direction is incorrect.");
          }
          await page.locator("#lang").click();
          if (await page.locator("html").getAttribute("lang") !== "en" || await page.locator("html").getAttribute("dir") !== "ltr") {
            throw new Error("English legal content did not switch to LTR correctly.");
          }
          await page.waitForFunction(() => document.querySelector("#rx-consent-title")?.textContent === "Privacy settings", { timeout: 5000 });
          console.log("PASS " + profile.name + " legal page switches language and updates privacy controls.");
        }
        if (route === "/") {
          await page.locator("article.card.partner").first().waitFor({ state: "visible", timeout: 15000 });
          const cardCount = await page.locator("article.card.partner").count();
          const disclosureCount = await page.locator("article.card.partner .partner-disclosure").count();
          if (!cardCount || disclosureCount !== cardCount) {
            throw new Error(`Expected one individual disclosure per partner card; found ${disclosureCount} for ${cardCount} cards.`);
          }
          if (await page.locator("html").getAttribute("lang") !== "en") await page.locator("#lang-btn").click();
          const englishDisclosure = await page.locator('article.card.partner[data-product="vpn"] .partner-disclosure').innerText();
          if (!/Affiliate link/i.test(englishDisclosure)) throw new Error("The English affiliate disclosure is not visible beside the Surfshark offer.");
          await page.locator("#lang-btn").click();
          const arabicDisclosure = await page.locator('article.card.partner[data-product="vpn"] .partner-disclosure').innerText();
          if (!/رابط تسويق بالعمولة/.test(arabicDisclosure)) throw new Error("The Arabic affiliate disclosure is not visible beside the offer.");
          console.log("PASS " + profile.name + " every partner offer has a visible bilingual disclosure.");
          const redotpayOffer = page.locator('article.card.partner[data-product="redotpay-referral"]');
          if (await redotpayOffer.count() !== 1 || await redotpayOffer.locator("a[href]").getAttribute("href") !== "/redotpay/" || await redotpayOffer.locator("a[href]").getAttribute("target") === "_blank" || (await redotpayOffer.locator("a[href]").getAttribute("rel") || "").includes("sponsored")) {
            throw new Error("The homepage RedotPay offer must route through its landing page.");
          }
          {
            const ldshopProductCard = page.locator('article.card.partner[data-product="ldshop-efootball-gp"]');
            await ldshopProductCard.waitFor({ state: "visible", timeout: 15000 });
            await page.waitForFunction(() => {
              const card = document.querySelector('article.card.partner[data-product="ldshop-efootball-gp"] .product-wordmark');
              return card && card.textContent.trim() === "LDShop";
            }, { timeout: 15000 });
            if (await ldshopProductCard.count() !== 1 || (await ldshopProductCard.locator(".product-wordmark").innerText()) !== "LDShop") {
              throw new Error("The LDShop storefront product card must show the correct partner identity after live products load.");
            }
          }
          if (!isolatedPreview) {
            await page.waitForFunction(() => document.querySelectorAll("article.card.partner").length >= 9, { timeout: 15000 });
          }
          const gamingTab = page.locator('.tab[data-v="gaming"]');
          if (await gamingTab.count() !== 1) throw new Error("The storefront Gaming category filter is missing.");
          await gamingTab.click();
          await page.waitForFunction(() => {
            const tab = document.querySelector('.tab[data-v="gaming"]');
            const cards = Array.from(document.querySelectorAll("article.card.partner"));
            return tab?.getAttribute("aria-pressed") === "true" && cards.length === 1 && cards[0].getAttribute("data-product") === "ldshop-efootball-gp";
          }, { timeout: 10000 });
          const gamingProducts = page.locator('article.card.partner[data-product="ldshop-efootball-gp"]');
          await gamingProducts.waitFor({ state: "visible", timeout: 10000 });
          await page.locator('.tab[data-v="all"]').click();
          const ldshopCard = page.locator('a[data-brand="ldshop"][data-product="ldshop-efootball-gp"]');
          if (await ldshopCard.count() !== 1 || !(await ldshopCard.getAttribute("href"))?.includes("aff_short=reevyexe")) {
            throw new Error("The LDShop eFootball affiliate card or its tracked destination is missing.");
          }
          if (await page.locator('#efootball-topup a[data-product="ldshop-efootball-gp"]').count() !== 2) {
            throw new Error("The eFootball top-up section must contain exactly two attributed purchase links.");
          }
          const regionNote = page.locator("#efootball-topup .topup-choice-static");
          if (await regionNote.count() !== 1 || await regionNote.locator("a").count() !== 0) {
            throw new Error("The regional availability card must remain informational, not a duplicate affiliate CTA.");
          }
          await page.waitForFunction(() => {
            const p = document.querySelector("#rx-consent-panel");
            return p?.hidden === true && !document.querySelector('script[data-rx-tracker="ga4"]') && !document.querySelector('script[data-rx-tracker="impact"]');
          }, { timeout: 5000 });
          const savedChoice = await page.evaluate(() => { const item = document.cookie.split(";").map(v => v.trim()).find(v => v.startsWith("reevyexe_privacy_choices_v1=")); return item ? JSON.parse(decodeURIComponent(item.slice("reevyexe_privacy_choices_v1=".length))) : null; });
          if (!savedChoice || savedChoice.analytics !== false || savedChoice.affiliate !== false) {
            throw new Error("Rejecting optional tracking did not persist both opt-outs.");
          }
          if (isolatedPreview) {
            await page.locator(".rx-consent-launcher").click();
            await page.locator('[data-choice="analytics"]').check();
            await page.locator('[data-choice="affiliate"]').uncheck();
            await page.locator(".rx-consent-panel .rx-consent-actions").nth(1).locator("button").last().click();
            await page.waitForFunction(() => Boolean(document.querySelector('script[data-rx-tracker="ga4"]')) && typeof window.gtag === "function", { timeout: 10000 });
            if (await page.locator('script[data-rx-tracker="impact"]').count()) throw new Error("Impact loaded without affiliate-attribution consent.");
            const clickWithoutAffiliateConsent = await page.evaluate(() => {
              const link = document.querySelector('a[data-brand="ldshop"][data-product="ldshop-efootball-gp"]');
              if (!link) return { missing: true, events: [] };
              const prevent = event => { if (event.target.closest && event.target.closest("a[href]") === link) event.preventDefault(); };
              document.addEventListener("click", prevent, true);
              link.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }));
              document.removeEventListener("click", prevent, true);
              return { missing: false, events: (window.dataLayer || []).filter(args => args && args[0] === "event" && args[1] === "affiliate_click") };
            });
            if (clickWithoutAffiliateConsent.missing || clickWithoutAffiliateConsent.events.length) {
              throw new Error("GA4 recorded an affiliate click without affiliate-attribution consent.");
            }
            await page.locator(".rx-consent-launcher").click();
            await page.locator('[data-choice="affiliate"]').check();
            await page.locator(".rx-consent-panel .rx-consent-actions").nth(1).locator("button").last().click();
            await page.waitForFunction(() => Boolean(document.querySelector('script[data-rx-tracker="impact"]')), { timeout: 10000 });
            const clickWithAffiliateConsent = await page.evaluate(() => {
              const link = document.querySelector('a[data-brand="ldshop"][data-product="ldshop-efootball-gp"]');
              if (!link) return { missing: true, events: [] };
              const prevent = event => { if (event.target.closest && event.target.closest("a[href]") === link) event.preventDefault(); };
              document.addEventListener("click", prevent, true);
              link.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }));
              document.removeEventListener("click", prevent, true);
              return { missing: false, events: (window.dataLayer || []).filter(args => args && args[0] === "event" && args[1] === "affiliate_click").map(args => args[2]) };
            });
            if (clickWithAffiliateConsent.missing || !clickWithAffiliateConsent.events.some(params => params && params.product_id === "ldshop-efootball-gp")) {
              throw new Error("GA4 did not record the product-level affiliate click after both consent choices were enabled.");
            }
            await page.locator(".rx-consent-launcher").click();
            await page.locator('[data-choice="analytics"]').uncheck();
            const analyticsReload = page.waitForEvent("load", { timeout: 10000 });
            await page.locator(".rx-consent-panel .rx-consent-actions").nth(1).locator("button").last().click();
            await analyticsReload;
            await page.locator(".rx-consent-launcher").waitFor({ state: "visible", timeout: 10000 });
            await page.waitForFunction(() => !document.querySelector('script[data-rx-tracker="ga4"]') && Boolean(document.querySelector('script[data-rx-tracker="impact"]')), { timeout: 10000 });
            await page.locator(".rx-consent-launcher").click();
            await page.locator('[data-choice="affiliate"]').uncheck();
            const impactReload = page.waitForEvent("load", { timeout: 10000 });
            await page.locator(".rx-consent-panel .rx-consent-actions").nth(1).locator("button").last().click();
            await impactReload;
            await page.locator(".rx-consent-launcher").waitFor({ state: "visible", timeout: 10000 });
            await page.waitForFunction(() => !document.querySelector('script[data-rx-tracker="impact"]'), { timeout: 10000 });
            console.log("PASS " + profile.name + " independent analytics/affiliate consent, product attribution and withdrawal.");
          } else {
            console.log("PASS " + profile.name + " visitors can reject optional tracking without loading trackers.");
          }
        }
        if (route === "/partners/") {
          const inquiry = page.locator('a[href^="mailto:reevy2024@gmail.com"]');
          if (await inquiry.count() !== 1) throw new Error("The partner/sponsorship inquiry path is missing.");
          if (!isolatedPreview) {
            await page.locator("[data-cards] .card").first().waitFor({ state: "visible", timeout: 15000 });
            const partnerNames = await page.locator("[data-cards]").innerText();
            if (!partnerNames.includes("LDShop")) throw new Error("LDShop is not visible in the published partner directory.");
          }
        }
        if (route === "/discover/" && !isolatedPreview) {
          const ldshop = page.locator('[data-cards] [data-product="ldshop-efootball-gp"]');
          await ldshop.waitFor({ state: "visible", timeout: 15000 });
          const href = await ldshop.locator("a[href]").getAttribute("href");
          if (!href?.includes("aff_short=reevyexe")) throw new Error("LDShop Discover offer is missing its affiliate destination.");
          const redotpay = page.locator('[data-cards] [data-product="redotpay-referral"]');
          await redotpay.waitFor({ state: "visible", timeout: 15000 });
          if (await redotpay.locator("a[href]").getAttribute("href") !== "/redotpay/") {
            throw new Error("RedotPay Discover offer must route through the Reevyexe landing page.");
          }
        }
        if (route === "/compare/" && !isolatedPreview) {
          const redotpayRow = page.locator('tr[data-product="redotpay-referral"]');
          await redotpayRow.waitFor({ state: "visible", timeout: 15000 });
          if (await redotpayRow.locator("a[href]").getAttribute("href") !== "/redotpay/") {
            throw new Error("RedotPay comparison link must route through the Reevyexe landing page.");
          }
        }
        if (route === "/redotpay/" && !isolatedPreview) {
          const referral = page.locator('a[data-product="redotpay-referral"]');
          if (await referral.count() !== 1 || !(await referral.getAttribute("href"))?.includes("url.hk/a/ywy6fk")) {
            throw new Error("The RedotPay landing page is missing the confirmed customer referral link.");
          }
        }
        if (route === "/tournament/rules.html") {
          const ageRule = await page.locator("#eligibility").innerText();
          const appealRule = await page.locator("#appeals").innerText();
          if (!ageRule.includes("19 years old") || !appealRule.includes("48 hours")) {
            throw new Error("Arena age eligibility or appeal procedure is missing from the rulebook.");
          }
          console.log(`PASS ${profile.name} Arena age and appeal rules are present.`);
        }
        if (new URL(url).pathname.endsWith("/tournament/register.html")) {
          const eligibilityText = await page.locator("label.rules-acceptance").innerText();
          if (!/minimum age requirement/i.test(eligibilityText)) {
            throw new Error("Registration does not require confirmation of the minimum age rule.");
          }
          console.log(`PASS ${profile.name} registration requires minimum-age confirmation.`);
        }
        if (route === "/tournament/profile.html" && !isolatedPreview) {
          const playerId = await page.evaluate(async () => {
            const db = window.arenaSupabase;
            if (!db) throw new Error("The Arena Supabase client was not initialized.");
            const { data, error } = await db.from("arena_player_directory").select("id").limit(1).maybeSingle();
            if (error) throw new Error("Could not find a public player profile for the smoke test: " + error.message);
            return data?.id || null;
          });
          if (playerId) {
            const profileUrl = new URL("/tournament/profile.html", base);
            profileUrl.searchParams.set("id", playerId);
            const profileResponse = await page.goto(profileUrl.toString(), { waitUntil: "domcontentloaded", timeout: 45000 });
            if (!profileResponse || profileResponse.status() < 200 || profileResponse.status() >= 400) {
              throw new Error("A valid public player profile did not return a successful response.");
            }
            await page.waitForFunction(() => {
              const name = document.querySelector("#player-name")?.textContent?.trim() || "";
              return name && name !== "Loading player…" && name !== "Player profile unavailable";
            }, { timeout: 15000 });
            console.log(`PASS ${profile.name} valid public player profile loads.`);
          } else {
            console.log(`SKIP ${profile.name} valid player profile: no public player is registered.`);
          }
        }
        if (route === "/tournament/profile.html" && isolatedPreview) {
          console.log(`SKIP ${profile.name} live player lookup: Supabase requests are blocked in the isolated PR preview.`);
        }
        if (route === "/tournament/admin.html") {
          await page.waitForFunction(() => {
            const denied = document.querySelector("#admin-denied");
            const app = document.querySelector("#admin-app");
            return Boolean((denied && !denied.hidden) || (app && !app.hidden));
          }, { timeout: 15000 });
          const deniedVisible = await page.locator("#admin-denied").isVisible();
          const appVisible = await page.locator("#admin-app").isVisible();
          if (!deniedVisible || appVisible) {
            throw new Error("An unauthenticated visitor was not kept out of the owner-only admin screen.");
          }
          const deniedText = await page.locator("#admin-denied").innerText();
          if (!deniedText.includes("Site owner access only")) {
            throw new Error("The restricted admin message was not displayed.");
          }
        }
        if (route === "/tournament/") {
          await page.waitForFunction(() => {
            const value = document.querySelectorAll(".stats .stat")[2]?.querySelector("strong")?.textContent || "";
            return /^(Open ·|Full ·|Registration closed|No open event|Status temporarily unavailable)/.test(value);
          }, { timeout: 15000 });
          const registrationStatus = await page.locator(".stats .stat").nth(2).locator("strong").innerText();
          if (isolatedPreview) {
            if (registrationStatus !== "Status temporarily unavailable") {
              throw new Error(`Expected an explicit unavailable status with Supabase blocked; received: ${registrationStatus}`);
            }
            const unavailableCountdown = await page.locator("#countdown").innerText();
            if (!unavailableCountdown.includes("REGISTRATION STATUS UNAVAILABLE")) {
              throw new Error("Supabase failure did not produce an explicit countdown error state.");
            }
            console.log(`PASS ${profile.name} isolated preview renders an explicit Supabase-unavailable state.`);
          }
          if (registrationStatus.startsWith("Open ·")) {
            await page.waitForFunction(() => {
              const notice = document.querySelector(".register .notice")?.textContent || "";
              return notice.includes("ANNOUNCED WHEN 16 PLAYERS CONFIRM")
                && document.documentElement.dataset.eventDate === "";
            }, { timeout: 15000 });
            const liveScript = await page.locator('script[src*="tournament-live.js"]').getAttribute("src");
            if (!liveScript || !liveScript.includes("v=20261223-statefix")) {
              throw new Error("The updated versioned live tournament status script was not loaded.");
            }
            const startNotice = await page.locator(".register .notice").innerText();
            const eventDate = await page.locator("html").getAttribute("data-event-date");
            const countdown = await page.locator("#countdown").innerText();
            if (!startNotice.includes("ANNOUNCED WHEN 16 PLAYERS CONFIRM")) {
              throw new Error("Registration is open but the page displays a scheduled start date before the player quota is reached.");
            }
            if (eventDate) throw new Error("Registration is open but a countdown target is exposed before the quota is reached.");
            if (!/\b\d+\s*\/\s*16\s+REGISTERED\b/.test(countdown) || !countdown.includes("PLACES LEFT")) {
              throw new Error("Registration is open but the live registered/capacity count or remaining-place label is missing.");
            }
            console.log(`PASS ${profile.name} open registration hides the start date until the 16-player quota.`);
          }
        }
        const title = await page.title();
        if (!title.trim()) throw new Error("Document title is empty");
        const dimensions = await page.evaluate(() => ({
          viewport: window.innerWidth,
          document: document.documentElement.scrollWidth,
          body: document.body.scrollWidth,
        }));
        if (dimensions.document > dimensions.viewport + 2) {
          throw new Error(`Horizontal overflow: ${JSON.stringify(dimensions)}`);
        }
        if (pageErrors.length) throw new Error(`Uncaught page errors: ${pageErrors.join(" | ")}`);
        console.log(`PASS ${profile.name} ${route} [${response.status()}] ${title}`);
      } catch (error) {
        failures.push({ route, profile: profile.name, error: String(error) });
        console.error(`FAIL ${profile.name} ${route}: ${String(error)}`);
      } finally {
        await context.close();
      }
    }
  }
} finally {
  await browser.close();
}

if (failures.length) {
  console.error(JSON.stringify(failures, null, 2));
  process.exitCode = 1;
} else {
  console.log(`PASS: ${routes.length * 3} browser checks across desktop, tablet and mobile${isolatedPreview ? " (isolated PR preview; Supabase network blocked)" : " (live public site; read-only checks)"}.`);
}
