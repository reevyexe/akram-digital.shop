// Static countdown: set an ISO 8601 event date when the tournament schedule is confirmed.
(() => {
  const target = document.documentElement.dataset.eventDate;
  const output = document.getElementById('countdown');
  if (!output) return;
  if (!target || Number.isNaN(Date.parse(target))) {
    output.innerHTML = '<div class="timebox" style="flex:1"><strong>—</strong><span>Schedule TBA</span></div>';
    return;
  }
  const end = Date.parse(target);
  const tick = () => {
    const remaining = Math.max(0, end - Date.now());
    const units = [
      ['Days', Math.floor(remaining / 86400000)],
      ['Hours', Math.floor(remaining / 3600000) % 24],
      ['Mins', Math.floor(remaining / 60000) % 60],
      ['Secs', Math.floor(remaining / 1000) % 60]
    ];
    output.innerHTML = units.map(([label, value]) => '<div class="timebox"><strong>' + String(value).padStart(2, '0') + '</strong><span>' + label + '</span></div>').join('');
    if (remaining === 0) clearInterval(timer);
  };
  tick();
  const timer = setInterval(tick, 1000);
})();
