/* Reevyexe storefront scroll engine. Motion is progressive; reading progress works in every motion mode. */
(function(){
  'use strict';
  var doc=document,root=doc.documentElement;
  if(doc.querySelector('.rx-scroll-progress'))return;
  var bar=doc.createElement('div');
  bar.className='rx-scroll-progress';
  bar.setAttribute('role','progressbar');
  bar.setAttribute('aria-label','Page reading progress');
  bar.setAttribute('aria-valuemin','0');
  bar.setAttribute('aria-valuemax','100');
  var fill=doc.createElement('span');bar.appendChild(fill);doc.body.appendChild(bar);
  var reduce=window.matchMedia&&window.matchMedia('(prefers-reduced-motion: reduce)');
  var desktop=window.matchMedia&&window.matchMedia('(min-width: 1280px)');
  var targetsSelector='.hero,.brand-showcase,.efootball-topup,.redotpay-service,.catalog-intro,.catalog-tools,.tabs,.info,.foot';
  var observer=null,parallaxObserver=null,raf=0;
  var hero=doc.querySelector('.hero'),storyHead=doc.querySelector('.efootball-topup-head');
  function setProgress(){
    raf=0;
    var max=Math.max(1,root.scrollHeight-window.innerHeight);
    var pct=Math.max(0,Math.min(100,(window.scrollY||root.scrollTop)/max*100));
    fill.style.transform='scaleX('+pct/100+')';
    bar.setAttribute('aria-valuenow',pct.toFixed(2));
  }
  function scheduleProgress(){if(!raf)raf=window.requestAnimationFrame(setProgress);}
  window.addEventListener('scroll',scheduleProgress,{passive:true});
  window.addEventListener('resize',scheduleProgress,{passive:true});
  /* Observe layout changes independently of animation so filtering still updates progress
     when reduced motion is enabled or IntersectionObserver is unavailable. */
  var grid=doc.getElementById('grid');
  if('ResizeObserver' in window){
    var progressResizeObserver=new ResizeObserver(scheduleProgress);
    progressResizeObserver.observe(root);
    if(doc.body)progressResizeObserver.observe(doc.body);
    if(grid)progressResizeObserver.observe(grid);
  }
  if('MutationObserver' in window&&grid){
    var progressMutationObserver=new MutationObserver(scheduleProgress);
    progressMutationObserver.observe(grid,{childList:true,subtree:true,characterData:true});
  }
  setProgress();
  function reveal(el){
    if(!el||el.dataset.rxObserved==='1')return;
    el.dataset.rxObserved='1';el.classList.add('reveal');
    if(!observer){el.classList.add('is-visible');return;}
    observer.observe(el);
  }
  function updateParallax(){
    if(!hero||(reduce&&reduce.matches))return;
    var rect=hero.getBoundingClientRect();
    var travel=Math.max(-12,Math.min(12,(window.innerHeight/2-(rect.top+rect.height/2))*.035));
    hero.style.setProperty('--rx-parallax-y',travel.toFixed(1)+'px');
  }
  function showAll(){
    root.classList.remove('rx-motion-ready');
    doc.querySelectorAll('.reveal').forEach(function(el){el.classList.add('is-visible');});
    if(hero)hero.style.removeProperty('--rx-parallax-y');
    if(storyHead)storyHead.classList.remove('rx-story-pin');
    if(observer)observer.disconnect();
    if(parallaxObserver)parallaxObserver.disconnect();
    window.removeEventListener('scroll',updateParallax);
  }
  function enableMotion(){
    if(!('IntersectionObserver' in window)){showAll();return;}
    if(observer)observer.disconnect();
    observer=new IntersectionObserver(function(entries){
      entries.forEach(function(entry){if(entry.isIntersecting){entry.target.classList.add('is-visible');observer.unobserve(entry.target);}});
    },{threshold:.08,rootMargin:'0px 0px -42px 0px'});
    root.classList.add('rx-motion-ready');
    doc.querySelectorAll(targetsSelector).forEach(reveal);
    doc.querySelectorAll('#grid .card').forEach(reveal);
    if(storyHead&&desktop&&desktop.matches)storyHead.classList.add('rx-story-pin');
    if(hero){
      if(parallaxObserver)parallaxObserver.disconnect();
      parallaxObserver=new IntersectionObserver(function(entries){
        entries.forEach(function(entry){
          if(entry.isIntersecting){window.addEventListener('scroll',updateParallax,{passive:true});updateParallax();}
          else{window.removeEventListener('scroll',updateParallax);hero.style.removeProperty('--rx-parallax-y');}
        });
      },{rootMargin:'120px 0px 120px 0px'});
      parallaxObserver.observe(hero);
    }
  }
  var reducedMotionActive=!!(reduce&&reduce.matches);
  function onMotionChange(){
    var nextReduced=!!(reduce&&reduce.matches);
    if(nextReduced===reducedMotionActive)return;
    reducedMotionActive=nextReduced;
    if(nextReduced)showAll();else enableMotion();
    scheduleProgress();
  }
  function listenMedia(media,callback){
    if(!media)return;
    if(media.addEventListener)media.addEventListener('change',callback);
    else if(media.addListener)media.addListener(callback);
  }
  listenMedia(reduce,onMotionChange);
  /* Some embedded Chromium/WebKit shells change the media result without delivering
     MediaQueryList change events; this low-frequency fallback keeps the preference live. */
  if(reduce)window.setInterval(onMotionChange,1000);
  listenMedia(desktop,function(){
    if(storyHead)storyHead.classList.toggle('rx-story-pin',!!(desktop&&desktop.matches)&&!reducedMotionActive);
  });
  if(reducedMotionActive)showAll();else enableMotion();
})();