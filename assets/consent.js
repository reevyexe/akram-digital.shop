/* Reevyexe consent gate for optional GA4 and Impact tracking.
   This does not control the AdSense tag or replace a Google-certified CMP. */
(function(){
"use strict";
var KEY="reevyexe_privacy_choices_v1";
var IMPACT_SRC="https://utt.impactcdn.com/P-A8468996-d4ff-46de-b04e-f1f6956407351.js";
var lang=(document.documentElement.lang||"en").toLowerCase().indexOf("ar")===0?"ar":"en";
var copy=lang==="ar"?{
title:"إعدادات الخصوصية",intro:"نستخدم تقنيات اختيارية لقياس استخدام الموقع وإسناد الإحالات. يمكنك قبولها أو رفضها أو تخصيص اختيارك. لا يؤثر اختيارك في الوظائف الأساسية للموقع.",
necessary:"ضرورية",necessaryDesc:"مطلوبة لتشغيل الموقع وحفظ اختيار الخصوصية.",analytics:"التحليلات",analyticsDesc:"تسمح بتحميل Google Analytics لقياس الزيارات والتفاعل العام.",affiliate:"إسناد الإحالات",affiliateDesc:"يسمح بتحميل Impact لتحويل الروابط وقياس الإحالات إلى الشركاء.",accept:"قبول الاختياري",reject:"رفض الاختياري",manage:"تخصيص",save:"حفظ الاختيارات",settings:"إعدادات الخصوصية",privacy:"سياسة الخصوصية",close:"إغلاق"
}:{title:"Privacy settings",intro:"We use optional technologies to measure site usage and attribute partner referrals. You can accept, reject or customize them. Your choice does not affect the site's essential functions.",necessary:"Necessary",necessaryDesc:"Required to operate the site and remember your privacy choice.",analytics:"Analytics",analyticsDesc:"Allows Google Analytics to measure visits and general interactions.",affiliate:"Affiliate attribution",affiliateDesc:"Allows Impact to transform partner links and measure referrals.",accept:"Accept optional",reject:"Reject optional",manage:"Customize",save:"Save choices",settings:"Privacy settings",privacy:"Privacy policy",close:"Close"};
function read(){try{var x=JSON.parse(localStorage.getItem(KEY)||"null");if(x&&x.version===1&&typeof x.analytics==="boolean"&&typeof x.affiliate==="boolean")return x;}catch(_){}return null;}
function write(a,i){try{localStorage.setItem(KEY,JSON.stringify({version:1,necessary:true,analytics:!!a,affiliate:!!i,updatedAt:new Date().toISOString()}));}catch(_){}}
function clearAnalyticsCookies(){try{var names=document.cookie.split(";").map(function(x){return x.trim().split("=")[0];}).filter(function(n){return n==="_ga"||n.indexOf("_ga_")===0;});var domains=[null,location.hostname];if(location.hostname==="reevyexe.store"||location.hostname.endsWith(".reevyexe.store"))domains.push(".reevyexe.store");names.forEach(function(n){domains.forEach(function(d){document.cookie=n+"=; Max-Age=0; expires=Thu, 01 Jan 1970 00:00:00 GMT; path=/; SameSite=Lax"+(d?"; domain="+d:"");});});}catch(_){}}
function loadAnalytics(){if(document.querySelector('script[data-rx-tracker="ga4"]'))return;var s=document.createElement("script");s.src="/assets/analytics.js?v=20261220";s.defer=true;s.dataset.rxTracker="ga4";document.head.appendChild(s);}
function loadImpact(){if(window.__rxImpactRequested)return;window.__rxImpactRequested=true;window.ire_o="impactStat";window.impactStat=window.impactStat||function(){(window.impactStat.a=window.impactStat.a||[]).push(arguments);};var s=document.createElement("script");s.async=true;s.src=IMPACT_SRC;s.dataset.rxTracker="impact";s.onload=function(){try{window.impactStat("transformLinks");window.impactStat("trackImpression");}catch(_){}};document.head.appendChild(s);}
function activate(c){if(c&&c.analytics)loadAnalytics();if(c&&c.affiliate)loadImpact();}
function el(tag,cls,txt){var n=document.createElement(tag);if(cls)n.className=cls;if(txt!==undefined)n.textContent=txt;return n;}
function build(){
var saved=read();activate(saved);
var panel=el("section","rx-consent-panel");panel.hidden=!!saved;panel.setAttribute("role","dialog");panel.setAttribute("aria-modal","false");panel.setAttribute("aria-labelledby","rx-consent-title");
var heading=el("h2","",copy.title);heading.id="rx-consent-title";panel.append(heading,el("p","",copy.intro));
var options=el("div","rx-consent-options");options.hidden=true;
function option(key,label,desc,checked,disabled){var wrap=el("label","rx-consent-option"),input=el("input");input.type="checkbox";input.checked=checked;input.disabled=!!disabled;input.dataset.choice=key;var body=el("span");body.append(el("strong","",label),el("small","",desc));wrap.append(input,body);options.append(wrap);return input;}
option("necessary",copy.necessary,copy.necessaryDesc,true,true);
var analytics=option("analytics",copy.analytics,copy.analyticsDesc,!!(saved&&saved.analytics),false);
var affiliate=option("affiliate",copy.affiliate,copy.affiliateDesc,!!(saved&&saved.affiliate),false);
var actions=el("div","rx-consent-actions");
function button(label,cls,fn){var b=el("button",cls,label);b.type="button";b.addEventListener("click",fn);actions.append(b);return b;}
function save(a,i){var old=read();write(a,i);panel.hidden=true;launcher.hidden=false;
if(old&&((old.analytics&&!a)||(old.affiliate&&!i))){if(old.analytics&&!a){if(window.gtag){try{window.gtag("consent","update",{analytics_storage:"denied"});}catch(_){}}clearAnalyticsCookies();}window.location.reload();return;}
activate({analytics:a,affiliate:i});}
button(copy.accept,"primary",function(){save(true,true);});
button(copy.reject,"",function(){save(false,false);});
button(copy.manage,"",function(){options.hidden=false;customActions.hidden=false;actions.hidden=true;analytics.focus();});
var customActions=el("div","rx-consent-actions");customActions.hidden=true;var cancelBtn=el("button","",copy.close);cancelBtn.type="button";cancelBtn.addEventListener("click",function(){if(read()){panel.hidden=true;launcher.hidden=false;}else{options.hidden=true;customActions.hidden=true;actions.hidden=false;}});customActions.append(cancelBtn);var saveBtn=el("button","primary",copy.save);saveBtn.type="button";saveBtn.addEventListener("click",function(){save(analytics.checked,affiliate.checked);});customActions.append(saveBtn);
var privacy=el("a","",copy.privacy);privacy.href="/legal.html#privacy";privacy.style.marginInlineStart="auto";customActions.append(privacy);
panel.append(options,actions,customActions);
var launcher=el("button","rx-consent-launcher",copy.settings);launcher.type="button";launcher.hidden=!saved;launcher.addEventListener("click",function(){var c=read();analytics.checked=!!(c&&c.analytics);affiliate.checked=!!(c&&c.affiliate);options.hidden=false;customActions.hidden=false;actions.hidden=true;panel.hidden=false;launcher.hidden=true;});
document.body.append(panel,launcher);
if(!saved){panel.hidden=false;launcher.hidden=true;}
}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",build,{once:true});else build();
})();