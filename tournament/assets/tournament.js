// Countdown to the scheduled tournament start, refreshed after the live event data loads.
(() => {
  const out = document.getElementById('countdown');
  if (!out) return;
  let timer = null;

  const render = () => {
    if (timer) {
      window.clearInterval(timer);
      timer = null;
    }

    const state = out.dataset.registrationState || 'loading';
    const targetTime = Date.parse(document.documentElement.dataset.eventDate || '');
    if (!Number.isFinite(targetTime) || state !== 'ready') {
      const box = document.createElement('div');
      box.className = 'timebox';
      box.style.flex = '1';
      const strong = document.createElement('strong');
      const label = document.createElement('span');

      if (state === 'empty') {
        strong.textContent = 'NO ACTIVE TOURNAMENT';
        label.textContent = 'The next tournament has not opened yet';
      } else if (state === 'error') {
        strong.textContent = 'REGISTRATION STATUS UNAVAILABLE';
        label.textContent = 'Please refresh shortly. We could not load the live tournament status.';
      } else if (state === 'ready') {
        const registered = Number(out.dataset.registeredCount);
        const capacity = Number(out.dataset.playerCapacity);
        const validCount = out.dataset.registeredCount !== undefined
          && out.dataset.registeredCount.trim() !== ''
          && Number.isInteger(registered)
          && registered >= 0;
        const validCapacity = Number.isInteger(capacity) && capacity > 0;
        if (validCount && validCapacity) {
          strong.textContent = `${registered} / ${capacity} REGISTERED`;
          const remaining = Math.max(0, capacity - registered);
          label.textContent = `${remaining} PLACES LEFT · Draw at 22:00 Algeria time (UTC+1) after 16 eligible players are confirmed. If quota is reached after 22:00, the draw follows the next day's schedule.`;
        } else {
          strong.textContent = 'REGISTRATION STATUS UNAVAILABLE';
          label.textContent = 'The live registration count could not be validated. Please refresh shortly.';
        }
      } else {
        strong.textContent = 'LOADING LIVE COUNT';
        label.textContent = 'Live registration count is loading';
      }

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
      const parts = [['Days', days], ['Hours', hours], ['Minutes', minutes], ['Seconds', seconds]];
      out.replaceChildren(...parts.map(([label, value]) => {
        const box = document.createElement('div');
        box.className = 'timebox';
        box.style.flex = '1';
        const strong = document.createElement('strong');
        strong.textContent = String(value).padStart(2, '0');
        const caption = document.createElement('span');
        caption.textContent = label;
        box.append(strong, caption);
        return box;
      }));
    };
    tick();
    timer = window.setInterval(tick, 1000);
  };

  window.addEventListener('arena:event-date-updated', render);
  window.addEventListener('arena:registration-count-updated', render);
  render();
})();
