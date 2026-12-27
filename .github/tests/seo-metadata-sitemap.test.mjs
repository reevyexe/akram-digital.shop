import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";

const ORIGIN = "https://reevyexe.store";
const SHOP_PAGES = [
  { file: "index.html", url: "/", lang: "ar" },
  { file: "legal.html", url: "/legal.html", lang: "ar" },
  { file: "services/index.html", url: "/services/", lang: "ar" },
  { file: "redotpay/index.html", url: "/redotpay/", lang: "ar" },
  { file: "discover/index.html", url: "/discover/", lang: "en" },
  { file: "journal/index.html", url: "/journal/", lang: "en" },
  { file: "partners/index.html", url: "/partners/", lang: "en" },
  { file: "members/index.html", url: "/members/", lang: "en" },
  { file: "compare/index.html", url: "/compare/", lang: "en" },
];
const EXPECTED_PUBLIC_URLS = [
  "/", "/legal.html", "/services/", "/redotpay/", "/discover/",
  "/journal/", "/partners/", "/members/", "/compare/",
  "/tournament/", "/tournament/rules.html", "/tournament/fixtures.html",
  "/tournament/community.html", "/tournament/hub.html",
  "/tournament/archive.html", "/tournament/stats.html",
  "/tournament/official.html",
];
const ARENA_HOME_LINK_PAGES = [
  "tournament/fixtures.html",
  "tournament/friendly.html",
  "tournament/hub.html",
  "tournament/archive.html",
  "tournament/stats.html",
  "tournament/official.html",
];
const PRIVATE_ARENA_PATH = /\/tournament\/(?:admin|friends|friendly|login|notifications|profile|register|reset-password)(?:\/|\.html|$)/i;

function read(path) {
  return readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");
}
function match(html, regex) {
  const found = html.match(regex);
  return found ? found[1].replace(/&amp;/g, "&").trim() : "";
}
function sitemapUrls() {
  return [...read("sitemap.xml").matchAll(/<loc>\s*(.*?)\s*<\/loc>/g)].map((m) => m[1]);
}
function fileForPath(pathname) {
  if (pathname === "/") return "index.html";
  if (pathname.endsWith("/")) return `${pathname.slice(1)}index.html`;
  return pathname.slice(1);
}

test("all nine public shop pages have accurate, complete metadata and canonical language", () => {
  const titles = [];
  for (const page of SHOP_PAGES) {
    const html = read(page.file);
    const title = match(html, /<title>\s*([\s\S]*?)\s*<\/title>/i);
    const description = match(html, /<meta\s+name=["']description["']\s+content=["']([^"']*)["']/i);
    const canonical = match(html, /<link\s+rel=["']canonical["']\s+href=["']([^"']*)["']/i);
    const language = match(html, /<html[^>]*\blang=["']([^"']*)["']/i);
    assert.ok(title.length >= 10, `${page.file}: missing or weak title`);
    assert.ok(description.length >= 40, `${page.file}: missing or weak description`);
    assert.equal(canonical, `${ORIGIN}${page.url}`, `${page.file}: canonical mismatch`);
    assert.equal(language, page.lang, `${page.file}: primary language mismatch`);
    titles.push(title.toLowerCase());
  }
  assert.equal(new Set(titles).size, titles.length, "shop page titles must be unique");
});

test("privacy-policy URL does not load analytics or advertising tags", () => {
  const privacyPage = read("legal.html");
  for (const tag of ["assets/analytics.js", "gtag/js", "adsbygoogle.js", "fundingchoices"]) assert.equal(privacyPage.includes(tag), false, `privacy page includes ${tag}`);
});


test("privacy-page navigation links to the canonical homepage", () => {
  const privacyPage = read("legal.html");
  assert.equal(privacyPage.includes('href="index.html"'), false);
  assert.equal(privacyPage.includes("href='index.html'"), false);
  assert.ok(privacyPage.split('href="/"').length - 1 >= 2);
});

test("public Arena navigation uses the canonical tournament home URL", () => {
  for (const path of ARENA_HOME_LINK_PAGES) {
    const html = read(path);
    assert.equal(html.includes('href="index.html"'), false, `${path}: stale relative Arena index link`);
    assert.ok(html.includes('href="/tournament/"'), `${path}: canonical Arena home link missing`);
  }
});

test("sitemap is valid, same-origin, and contains no duplicate URLs", () => {
  const xml = read("sitemap.xml");
  assert.match(xml, /<urlset\b[^>]*xmlns=["']http:\/\/www\.sitemaps\.org\/schemas\/sitemap\/0\.9["']/i);
  const urls = sitemapUrls();
  assert.ok(urls.length > 0, "sitemap must contain URLs");
  assert.equal(new Set(urls).size, urls.length, "sitemap contains duplicate URLs");
  for (const url of urls) {
    assert.equal(new URL(url).origin, ORIGIN, `unexpected sitemap origin: ${url}`);
  }
});

test("every sitemap URL resolves to a tracked HTML file", () => {
  for (const url of sitemapUrls()) {
    const pathname = new URL(url).pathname;
    const file = fileForPath(pathname);
    assert.ok(existsSync(new URL(`../../${file}`, import.meta.url)), `sitemap URL has no file: ${url} -> ${file}`);
  }
});

test("sitemap includes every intended public shop and Arena page", () => {
  const actual = new Set(sitemapUrls().map((url) => new URL(url).pathname));
  for (const path of EXPECTED_PUBLIC_URLS) {
    assert.ok(actual.has(path), `missing public sitemap URL: ${path}`);
  }
});

test("private Arena routes are excluded from the public sitemap", () => {
  for (const url of sitemapUrls()) {
    assert.equal(PRIVATE_ARENA_PATH.test(new URL(url).pathname), false, `private route listed: ${url}`);
  }
});

test("Friendly Matches is a noindex member-only Arena route", () => {
  const friendly = read("tournament/friendly.html");
  assert.match(friendly, /<meta\\s+name=["']robots["']\\s+content=["']noindex,nofollow["']/i);
  assert.equal(sitemapUrls().includes(`${ORIGIN}/tournament/friendly.html`), false);
});

test("robots.txt allows public crawling, excludes Cloudflare internals, and points to the sitemap", () => {
  const robots = read("robots.txt");
  assert.ok(robots.includes("User-agent: *"));
  assert.ok(robots.includes("Allow: /"));
  assert.ok(robots.includes("Disallow: /cdn-cgi/"));
  assert.ok(robots.includes("Sitemap: https://reevyexe.store/sitemap.xml"));
});
