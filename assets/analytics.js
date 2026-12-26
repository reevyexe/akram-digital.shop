/* Reevyexe GA4 tracking. Do not send query strings, account identifiers, or form data. */
/* The consent manager can suspend this handler and reinitialize GA4 after a later opt-in. */
(function () {
  "use strict";
  var measurementId = "G-M27L5GF8SM";
  var pageLocation = window.location.origin + window.location.pathname;
  var pageReferrer = "";
  try {
    if (document.referrer) {
      var referrerUrl = new URL(document.referrer);
      pageReferrer = referrerUrl.origin + referrerUrl.pathname;
    }
  } catch (_) {}

  window.dataLayer = window.dataLayer || [];
  window.gtag = window.gtag || function () { window.dataLayer.push(arguments); };
  // Set these globally before Google tag initialization so automatically
  // collected events use clean URLs too, not only our manual page_view event.
  window.gtag("set", "page_location", pageLocation);
  if (pageReferrer) window.gtag("set", "page_referrer", pageReferrer);
  window.gtag("js", new Date());
  window.gtag("config", measurementId, {
    send_page_view: false,
    page_location: pageLocation
  });

  var tag = document.createElement("script");
  tag.async = true;
  tag.src = "https://www.googletagmanager.com/gtag/js?id=" + measurementId;
  document.head.appendChild(tag);

  window.gtag("event", "page_view", {
    page_title: document.title,
    page_location: pageLocation,
    page_path: window.location.pathname
  });

  document.addEventListener("click", function (event) {
    if (typeof window.gtag !== "function") return;
    var link = event.target && event.target.closest ? event.target.closest("a[href]") : null;
    if (!link) return;

    var destination;
    try { destination = new URL(link.href, window.location.href); } catch (_) { return; }
    if (destination.origin === window.location.origin) return;

    var host = destination.hostname.toLowerCase();
    var productCard = link.closest("[data-product]");
    var productId = productCard ? productCard.getAttribute("data-product") : "";
    var partner = host.indexOf("surfshark") !== -1 ? "surfshark" :
      host.indexOf("adguard") !== -1 ? "adguard" :
      (host.indexOf("redotpay") !== -1 || productId === "redotpay-referral") ? "redotpay" :
      (host === "chain.ldshop.gg" || productId === "ldshop-efootball-gp") ? "ldshop" : "";

    var choices = null, cookieChoice = null;
    try { choices = JSON.parse(localStorage.getItem("reevyexe_privacy_choices_v1") || "null"); } catch (_) {}
    try {
      var savedCookie = document.cookie.split(";").map(function (value) { return value.trim(); }).filter(function (value) { return value.indexOf("reevyexe_privacy_choices_v1=") === 0; })[0];
      if (savedCookie) cookieChoice = JSON.parse(decodeURIComponent(savedCookie.slice("reevyexe_privacy_choices_v1=".length)));
    } catch (_) {}
    function validChoice(value) { return value && value.version === 1 && typeof value.analytics === "boolean" && typeof value.affiliate === "boolean"; }
    if (!validChoice(choices)) choices = null;
    if (validChoice(cookieChoice) && (!choices || String(cookieChoice.updatedAt || "") > String(choices.updatedAt || ""))) choices = cookieChoice;
    var affiliateConsent = Boolean(choices && choices.affiliate === true);
    if (partner && !affiliateConsent) return;

    var eventParams = {
      partner: partner || "other",
      link_domain: host,
      page_path: window.location.pathname
    };
    if (productId && affiliateConsent) eventParams.product_id = productId;
    window.gtag("event", productId === "redotpay-referral" ? "referral_click" : (partner ? "affiliate_click" : "outbound_click"), eventParams);
  }, true);
})();
