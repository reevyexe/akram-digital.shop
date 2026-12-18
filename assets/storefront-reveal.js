/* Progressive, accessible reveal motion. Content remains visible if JS or IntersectionObserver is unavailable. */
(function(){
  if(!('IntersectionObserver' in window)||window.matchMedia('(prefers-reduced-motion: reduce)').matches)return;
  var targets=document.querySelectorAll('.hero,.brand-showcase,.redotpay-service,.catalog-intro,.catalog-tools,.tabs,.info,.foot');
  targets.forEach(function(el){el.classList.add('reveal');});
  document.documentElement.classList.add('rx-motion-ready');
  var observer=new IntersectionObserver(function(entries){
    entries.forEach(function(entry){if(entry.isIntersecting){entry.target.classList.add('is-visible');observer.unobserve(entry.target);}});
  },{threshold:.08,rootMargin:'0px 0px -36px 0px'});
  targets.forEach(function(el){observer.observe(el);});
})();
