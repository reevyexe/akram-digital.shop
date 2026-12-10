// Countdown to the scheduled tournament start. The published timestamp is an absolute instant.
window.refreshArenaCountdown = () => {
  const target = document.documentElement.dataset.eventDate;
  const out = document.getElementById('countdown');
  if (!out) return;
  const targetTime = Date.parse(target || '');
  if (!Number.isFinite(targetTime)) {
    const box = document.createElement('div');
    box.className = 'timebox';
    box.style.flex = '1';
    const strong = document.createElement('strong');
    strong.textContent = '16 PLAYERS';
    const label = document.createElement('span');
    label.textContent = 'Start date announced when the quota is reached';
    box.append(strong, label);
    out.replaceChildren(box);
    return;
  }
  const tick = () => {
    const remaining = Math.max(0, targetTime - Date.now());
    const days = Math.floor(remaining / 86400000);
    const hours = Math.floor((remaining % 86400000) / 3600000);
    const minutes = Math.floor((remaining % 3600000) / 60000);
    const seconds = Math.floor((remaining % 60000) / 1000);
    const parts = [['Days',days],['Hours',hours],['Minutes',minutes],['Seconds',seconds]];
    out.replaceChildren(...parts.map(([label,value]) => {
      const box = document.createElement('div');
      box.className = 'timebox';
      box.style.flex = '1';
      const strong = document.createElement('strong');
      strong.textContent = String(value).padStart(2,'0');
      const caption = document.createElement('span');
      caption.textContent = label;
      box.append(strong,caption);
      return box;
    }));
  };
  tick();
  if (window.arenaCountdownInterval) window.clearInterval(window.arenaCountdownInterval);
  window.arenaCountdownInterval = window.setInterval(tick,1000);
};
window.refreshArenaCountdown();
window.addEventListener('arena-start-updated',window.refreshArenaCountdown);
