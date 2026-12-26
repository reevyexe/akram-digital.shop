/* Reevyexe consent gate for optional GA4 and Impact tracking.
   Preferences use localStorage and a first-party cookie fallback; newest valid choice wins.
   This does not control the AdSense tag or replace a Google-certified CMP. */
(function(){
"use strict";
var KEY="reevyexe_privacy_choices_v1";
var IMPACT_SRC="https://utt.impactcdn.com/P-A8468996-d4ff-46de-b04e-f1f6956407351.js";
var panel,launcher,refs={},analyticsInput,affiliateInput;
function getCopy(){
var lang=(document.documentElement.lang||"en").toLowerCase().indexOf("ar")===0?"ar":"en";
return lang==="ar"?{
title:"إعدادات الخصوصية",intro:"نستخدم تقنيات اختيارية لقياس استخدام الموقع وإسناد الإحالات. يمكنك قبولها أو رفضها أو تخصيص اختيارك. لا يؤثر اختيارك في الوظائف الأساسية للموقع.",
necessary:"ضرورية",necessaryDesc:"مطلوبة لتشغيل الموقع وحفظ اختيار الخصوصية.",
analytics:"التحليلات",analyticsDesc:"تسمح بتحميل Google Analytics لقياس الزيارات والتفاعل العام. تتطلب أحداث نقر الشركاء تفعيل إسناد الإحالات أيضاً.",
affiliate:"إسناد الإحالات",affiliateDesc:"يسمح بتحميل Impact لتحويل الروابط وقياس الإحالات. لا ترسل GA4 تفاصيل نقرات الشركاء إلا عند تفعيل الخيارين معاً.",
accept:"قبول الاختياري",reject:"رفض الاختياري",manage:"تخصيص",save:"حفظ الاختيارات",settings:"إعدادات الخصوصية",privacy:"سياسة الخصوصية",close:"إغلاق"
}:{title:"Privacy settings",intro:"We use optional technologies to measure site usage and attribute partner referrals. You can accept, reject or customize them. Your choice does not affect the site's essential functions.",
necessary:"Necessary",necessaryDesc:"Required to operate the site and remember your privacy choice.",
analytics:"Analytics",analyticsDesc:"Allows Google Analytics to measure visits and general interactions. Partner-click events also require Affiliate attribution.",
affiliate:"Affiliate attribution",affiliateDesc:"Allows Impact to transform partner links and measure referrals. GA4 records partner-click details only when both options are enabled.",
accept:"Accept optional",reject:"Reject optional",manage:"Customize",save:"Save choices",settings:"Privacy settings",privacy:"Privacy policy",close:"Close"};
}
function validChoice(x){return !!(x&&x.version===1&&typeof x.analytics==="boolean"&&typeof x.affiliate==="boolean");}
function read(){
var choices=[];
try{var local=JSON.parse(localStorage.getItem(KEY)||"null");if(validChoice(local))choices.push(local);}catch(_){}
try{var cookie=document.cookie.split(";").map(function(v){return v.trim();}).filter(function(v){return v.indexOf(KEY+"=")===0;})[0];if(cookie){var saved=JSON.parse(decodeURIComponent(cookie.slice(KEY.length+1)));if(validChoice(saved))choices.push(saved);}}catch(_){}
choices.sort(function(a,b){return String(b.updatedAt||"").localeCompare(String(a.updatedAt||""));});return choices[0]||null;
}
function write(a,i){
var value=JSON.stringify({version:1,necessary:true,analytics:!!a,affiliate:!!i,updatedAt:new Date().toISOString()}),saved=false;
try{localStorage.setItem(KEY,value);saved=true;}catch(_){}
try{document.cookie=KEY+"="+encodeURIComponent(value)+"; Max-Age=31536000; Path=/; SameSite=Lax"+(location.protocol==="https:"?"; Secure":"");if(document.cookie.split(";").some(function(v){return v.trim().indexOf(KEY+"=")===0;}))saved=true;}catch(_){}
return saved;
}
function clearAnalyticsCookies(){try{var names=document.cookie.split(";").map(function(x){return x.trim().split("=")[0];}).filter(function(n){return n==="_ga"||n.indexOf("_ga_")===0;});var domains=[null,location.hostname];if(location.hostname==="reevyexe.store"||location.hostname.endsWith(".reevyexe.store"))domains.push(".reevyexe.store");names.forEach(function(n){domains.forEach(function(d){document.cookie=n+"=; Max-Age=0; expires=Thu, 01 Jan 1970 00:00:00 GMT; path=/; SameSite=Lax"+(d?"; domain="+d:"");});});}catch(_){}}
function loadAnalytics(){window["ga-disable-G-M27L5GF8SM"]=false;if(document.querySelector('script[data-rx-tracker="ga4"]'))return;var s=document.createElement("script");s.src="/assets/analytics.js?v=20261226-ga4-url-clean";s.defer=true;s.dataset.rxTracker="ga4";document.head.appendChild(s);}
function loadImpact(){if(window.__rxImpactRequested)return;window.__rxImpactRequested=true;window.ire_o="impactStat";window.impactStat=window.impactStat||function(){(window.impactStat.a=window.impactStat.a||[]).push(arguments);};var s=document.createElement("script");s.async=true;s.src=IMPACT_SRC;s.dataset.rxTracker="impact";s.onload=function(){try{window.impactStat("transformLinks");window.impactStat("trackImpression");}catch(_){}};document.head.appendChild(s);}
function activate(c){if(c&&c.analytics)loadAnalytics();if(c&&c.affiliate)loadImpact();}
function el(tag,cls,txt){var n=document.createElement(tag);if(cls)n.className=cls;if(txt!==undefined)n.textContent=txt;return n;}
function updateCopy(){if(!refs.title)return;var c=getCopy();refs.title.textContent=c.title;refs.intro.textContent=c.intro;refs.necessaryLabel.textContent=c.necessary;refs.necessaryDesc.textContent=c.necessaryDesc;refs.analyticsLabel.textContent=c.analytics;refs.analyticsDesc.textContent=c.analyticsDesc;refs.affiliateLabel.textContent=c.affiliate;refs.affiliateDesc.textContent=c.affiliateDesc;refs.accept.textContent=c.accept;refs.reject.textContent=c.reject;refs.manage.textContent=c.manage;refs.save.textContent=c.save;refs.close.textContent=c.close;refs.privacy.textContent=c.privacy;launcher.textContent=c.settings;}
function build(){
var saved=read();activate(saved);
panel=el("section","rx-consent-panel");panel.id="rx-consent-panel";panel.hidden=!!saved;panel.setAttribute("role","dialog");panel.setAttribute("aria-modal","false");panel.setAttribute("aria-labelledby","rx-consent-title");
refs.title=el("h2","");refs.title.id="rx-consent-title";refs.intro=el("p","");
var options=el("div","rx-consent-options");options.hidden=true;
function option(key,labelKey,descKey,checked,disabled){var wrap=el("label","rx-consent-option"),input=el("input"),body=el("span"),strong=el("strong"),small=el("small");input.type="checkbox";input.checked=checked;input.disabled=!!disabled;input.dataset.choice=key;body.append(strong,small);wrap.append(input,body);options.append(wrap);refs[labelKey]=strong;refs[descKey]=small;return input;}
option("necessary","necessaryLabel","necessaryDesc",true,true);
analyticsInput=option("analytics","analyticsLabel","analyticsDesc",!!(saved&&saved.analytics),false);
affiliateInput=option("affiliate","affiliateLabel","affiliateDesc",!!(saved&&saved.affiliate),false);
var actions=el("div","rx-consent-actions"),customActions=el("div","rx-consent-actions");customActions.hidden=true;
launcher=el("button","rx-consent-launcher");launcher.type="button";launcher.setAttribute("aria-controls",panel.id);launcher.setAttribute("aria-expanded","false");
function disableOptionalTracking(){
window["ga-disable-G-M27L5GF8SM"]=true;
try{if(window.gtag)window.gtag("consent","update",{analytics_storage:"denied",ad_storage:"denied",ad_user_data:"denied",ad_personalization:"denied"});}catch(_){}
document.querySelectorAll('script[data-rx-tracker]').forEach(function(script){script.remove();});
window.gtag=undefined;
window.impactStat=undefined;
window.__rxImpactRequested=false;
clearAnalyticsCookies();
}
function save(a,i){var old=read(),persisted=write(a,i);
if(!persisted){disableOptionalTracking();panel.hidden=false;launcher.hidden=true;refs.intro.textContent="Your choice could not be saved by this browser. Optional tracking has been disabled for this page. Please allow site storage to save this preference.";return;}
panel.hidden=true;launcher.hidden=false;launcher.setAttribute("aria-expanded","false");
if(old&&((old.analytics&&!a)||(old.affiliate&&!i))){disableOptionalTracking();location.reload();return;}
activate({analytics:a,affiliate:i});launcher.focus();}
function button(parent,labelKey,cls,fn){var b=el("button",cls);b.type="button";b.addEventListener("click",fn);parent.append(b);refs[labelKey]=b;return b;}
button(actions,"accept","primary",function(){save(true,true);});
button(actions,"reject","",function(){save(false,false);});
button(actions,"manage","",function(){options.hidden=false;customActions.hidden=false;actions.hidden=true;launcher.setAttribute("aria-expanded","true");analyticsInput.focus();});
button(customActions,"close","",function(){if(read()){panel.hidden=true;launcher.hidden=false;launcher.setAttribute("aria-expanded","false");launcher.focus();}else{options.hidden=true;customActions.hidden=true;actions.hidden=false;launcher.setAttribute("aria-expanded","false");}});
button(customActions,"save","primary",function(){save(analyticsInput.checked,affiliateInput.checked);});
refs.privacy=el("a","");refs.privacy.href="/legal.html#privacy";refs.privacy.style.marginInlineStart="auto";customActions.append(refs.privacy);
panel.append(refs.title,refs.intro,options,actions,customActions);
launcher.hidden=!saved;launcher.addEventListener("click",function(){var c=read();analyticsInput.checked=!!(c&&c.analytics);affiliateInput.checked=!!(c&&c.affiliate);options.hidden=false;customActions.hidden=false;actions.hidden=true;panel.hidden=false;launcher.hidden=true;launcher.setAttribute("aria-expanded","true");analyticsInput.focus();});
document.body.append(panel,launcher);updateCopy();
if(!saved){panel.hidden=false;launcher.hidden=true;}
if(typeof MutationObserver!=="undefined"){var observer=new MutationObserver(updateCopy);observer.observe(document.documentElement,{attributes:true,attributeFilter:["lang"]});}
}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",build,{once:true});else build();
})();