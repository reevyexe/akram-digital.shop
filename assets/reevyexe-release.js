/* Reevyexe attribution cleanup and homepage content */
(function(){
 "use strict";
 try{
  var url=new URL(window.location.href),changed=false;
  Array.from(url.searchParams.keys()).forEach(function(key){if(/^utm_/i.test(key)){url.searchParams.delete(key);changed=true;}});
  if(changed)window.history.replaceState(window.history.state,"",url.pathname+(url.search?url.search:"")+url.hash);
 }catch(_){}
 var root=document.documentElement,isArabic=function(){return root.lang==="ar";},lang=isArabic()?"ar":"en";
 if(window.I18N){
  I18N.en.brand="Reevyexe";I18N.ar.brand="Reevyexe";
  I18N.en.heroH="Your digital world. One sharper destination.";
  I18N.en.heroP="Discover digital services, trusted partner offers and payment tools—with clear terms before you continue.";
  I18N.en.steps=["Explore selected digital services","Compare partner and referral offers","Continue securely with the provider"];
  I18N.ar.heroH="عالمك الرقمي. وجهة واحدة أكثر ذكاءً.";
  I18N.ar.heroP="اكتشف خدمات رقمية مختارة وعروض الشركاء وروابط الإحالة، مع توضيح الشروط قبل المتابعة.";
  I18N.ar.steps=["اكتشف الخدمات الرقمية المختارة","قارن عروض الشركاء والإحالة","تابع بأمان عبر مزود الخدمة"];
 }
 var h=document.getElementById("hero-h"),p=document.getElementById("hero-p"),steps=document.getElementById("hero-steps");
 if(h)h.textContent=isArabic()?I18N.ar.heroH:I18N.en.heroH;
 if(p)p.textContent=isArabic()?I18N.ar.heroP:I18N.en.heroP;
 if(steps)steps.innerHTML=(isArabic()?I18N.ar.steps:I18N.en.steps).map(function(s){var li=document.createElement("li");li.textContent=s;return li.outerHTML;}).join("");
 var hero=document.querySelector(".hero");
 if(hero&&!hero.querySelector(".hero-eyebrow")){
  var eyebrow=document.createElement("p");eyebrow.className="hero-eyebrow";eyebrow.textContent=isArabic()?"REEVYEXE • الخدمات الرقمية":"REEVYEXE • DIGITAL SERVICES";hero.insertBefore(eyebrow,h);
  var ctas=document.createElement("div");ctas.className="hero-ctas";
  var primary=document.createElement("a");primary.className="hero-cta-primary";primary.href="#grid";primary.textContent=isArabic()?"استكشف العروض":"Explore offers";
  var secondary=document.createElement("a");secondary.className="hero-cta-secondary";secondary.href="#redotpay-offer";secondary.textContent=isArabic()?"عرض RedotPay":"RedotPay referral";
  ctas.append(primary,secondary);hero.appendChild(ctas);
 }
 var showcase=document.querySelector(".brand-showcase");
 if(showcase&&!showcase.querySelector(".brand-logos")){
  var logos=document.createElement("div");logos.className="brand-logos";logos.setAttribute("aria-label","Partner and referral brands");
  var brands=[
   {id:"surfshark",mark:"S",name:"Surfshark",type:isArabic()?"برنامج تسويق بالعمولة":"AFFILIATE PROGRAM"},
   {id:"adguard",mark:"A",name:"AdGuard",type:lang==="ar"?"برنامج تسويق بالعمولة":"AFFILIATE PROGRAM"},
   {id:"redotpay",mark:"R",name:"RedotPay",type:isArabic()?"رابط إحالة":"REFERRAL LINK"}
  ];
  brands.forEach(function(b){var card=document.createElement("div");card.className="brand-logo-card";card.dataset.brand=b.id;
   var mark=document.createElement("span");mark.className="brand-logo-mark";mark.textContent=b.mark;
   var copy=document.createElement("span");copy.className="brand-logo-copy";
   var name=document.createElement("strong");name.textContent=b.name;
   var type=document.createElement("small");type.textContent=b.type;
   copy.append(name,type);card.append(mark,copy);logos.appendChild(card);
  });
  var disclaimer=showcase.querySelector(".brand-disclaimer");showcase.insertBefore(logos,disclaimer);
  if(disclaimer)disclaimer.textContent=isArabic()?"تظهر عروض Surfshark وAdGuard بروابط تسويق بالعمولة، بينما RedotPay معروض كرابط إحالة فقط وليس كشراكة رسمية. تطبق شروط كل مزود.":"Surfshark and AdGuard are affiliate offers. RedotPay is shown as a referral link, not an official partnership. Provider terms apply.";
 }
 if(window.ICONS&&!ICONS.wallet)ICONS.wallet='<path d="M4 6.5A2.5 2.5 0 0 1 6.5 4H20v15H6.5A2.5 2.5 0 0 1 4 16.5z"/><path d="M4 7h13M15 12h5"/><circle cx="16.5" cy="12" r=".7" fill="currentColor"/>';
 var referral={id:"redotpay-referral",kind:"partner",category:"payments",url:"https://url.hk/i/en/sm045",icon:"wallet",en:{n:"RedotPay",d:"Explore the RedotPay referral. Card eligibility, supported regions, fees and rewards are determined by the provider."},ar:{n:"RedotPay",d:"استخدم رابط إحالة RedotPay. يحدد المزود أهلية البطاقة والمناطق المدعومة والرسوم والمكافآت."}};
 if(window.PRODUCTS&&!PRODUCTS.some(function(x){return x.id==="redotpay-referral";})){PRODUCTS.unshift(referral);}
 if(window.CONFIG){CONFIG.affiliate=CONFIG.affiliate||{};CONFIG.affiliate["redotpay-referral"]="https://url.hk/i/en/sm045";}
 if(typeof window.renderGrid==="function"){
  var original=window.renderGrid;
  window.renderGrid=function(){original();var grid=document.getElementById("grid");if(!grid)return;
   var cards=grid.querySelectorAll(".card");cards.forEach(function(card){var title=card.querySelector("h3");if(title&&/redotpay/i.test(title.textContent)){card.id="redotpay-offer";card.dataset.product="redotpay-referral";var badge=card.querySelector(".badge");if(badge)badge.textContent=isArabic()?"رابط إحالة":"Referral link";var note=card.querySelector(".price.note");if(note)note.textContent=isArabic()?"رابط إحالة • لا توجد شراكة رسمية":"Referral link · not an official partnership";var link=card.querySelector("a.btn");if(link){link.href="https://url.hk/i/en/sm045";link.rel="sponsored noopener noreferrer";}}});
  };
  window.renderGrid();
 }
 var grid=document.getElementById("grid");
 if(grid&&window.MutationObserver){new MutationObserver(function(){grid.querySelectorAll(".card").forEach(function(card){var title=card.querySelector("h3");if(title&&/redotpay/i.test(title.textContent)){card.id="redotpay-offer";card.dataset.product="redotpay-referral";var badge=card.querySelector(".badge");if(badge)badge.textContent=lang==="ar"?"رابط إحالة":"Referral link";var note=card.querySelector(".price.note");if(note)note.textContent=lang==="ar"?"رابط إحالة • لا توجد شراكة رسمية":"Referral link · not an official partnership";}});}).observe(grid,{childList:true,subtree:true});}
 if(window.I18N){I18N.en.brand="Reevyexe";I18N.ar.brand="Reevyexe";}
 document.title="Reevyexe | Digital Services & Partner Offers";\n var languageButton=document.getElementById("lang-btn");if(languageButton)languageButton.addEventListener("click",function(){window.setTimeout(function(){document.title=isArabic()?"Reevyexe | خدمات رقمية":"Reevyexe | Digital Services & Partner Offers";var eyebrow=document.querySelector(".hero-eyebrow");if(eyebrow)eyebrow.textContent=isArabic()?"REEVYEXE • الخدمات الرقمية":"REEVYEXE • DIGITAL SERVICES";var ctas=document.querySelectorAll(".hero-ctas a");if(ctas[0])ctas[0].textContent=isArabic()?"استكشف العروض":"Explore offers";if(ctas[1])ctas[1].textContent=isArabic()?"عرض RedotPay":"RedotPay referral";},0);});
})();
