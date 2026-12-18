/* Lightweight cinematic interactions. No dependencies; safely degrades without observers. */
(function(){
 'use strict';
 var root=document.documentElement;
 var reduced=window.matchMedia&&window.matchMedia('(prefers-reduced-motion: reduce)').matches;
 var bar=document.createElement('div');
 bar.className='rx-scroll-progress';
 bar.setAttribute('aria-hidden','true');
 document.body.appendChild(bar);
 var ticking=false;
 function updateProgress(){
  var max=root.scrollHeight-window.innerHeight;
  var amount=max>0?Math.min(1,Math.max(0,window.scrollY/max)):0;
  bar.style.transform='scaleX('+amount+')';
  ticking=false;
 }
 function onScroll(){if(!ticking){ticking=true;window.requestAnimationFrame(updateProgress);}}
 window.addEventListener('scroll',onScroll,{passive:true});
 window.addEventListener('resize',onScroll,{passive:true});
 updateProgress();

 var hero=document.querySelector('.hero');
 if(hero&&!reduced&&window.matchMedia('(hover:hover) and (pointer:fine)').matches){
  hero.addEventListener('pointermove',function(event){
   var rect=hero.getBoundingClientRect();
   var x=((event.clientX-rect.left)/rect.width)*100;
   var y=((event.clientY-rect.top)/rect.height)*100;
   hero.style.setProperty('--rx-pointer-x',x.toFixed(1)+'%');
   hero.style.setProperty('--rx-pointer-y',y.toFixed(1)+'%');
  },{passive:true});
  hero.addEventListener('pointerleave',function(){
   hero.style.removeProperty('--rx-pointer-x');
   hero.style.removeProperty('--rx-pointer-y');
  });
 }

 var revealTargets=document.querySelectorAll('.brand-logo-card,.rp-card,.card,.panel');
 revealTargets.forEach(function(el,index){
  el.classList.add('reveal');
  el.style.setProperty('--rx-reveal-delay',(index%4)*65+'ms');
 });
 if('IntersectionObserver' in window&&!reduced){
  var observer=new IntersectionObserver(function(entries){
   entries.forEach(function(entry){
    if(entry.isIntersecting){entry.target.classList.add('is-visible');observer.unobserve(entry.target);}
   });
  },{threshold:.08,rootMargin:'0px 0px -28px 0px'});
  revealTargets.forEach(function(el){observer.observe(el);});
 }else{
  revealTargets.forEach(function(el){el.classList.add('is-visible');});
 }

 if(!reduced&&window.matchMedia('(hover:hover) and (pointer:fine)').matches){
  document.querySelectorAll('.card').forEach(function(card){
   card.addEventListener('pointermove',function(event){
    var r=card.getBoundingClientRect();
    var px=(event.clientX-r.left)/r.width;
    var py=(event.clientY-r.top)/r.height;
    var ry=(px-.5)*3.2;
    var rx=(.5-py)*2.4;
    card.style.transform='perspective(900px) rotateX('+rx.toFixed(2)+'deg) rotateY('+ry.toFixed(2)+'deg) translateY(-3px)';
    card.style.borderColor='rgba(112,180,255,.42)';
   },{passive:true});
   card.addEventListener('pointerleave',function(){
    card.style.transform='';
    card.style.borderColor='';
   });
  });
 }
})();
