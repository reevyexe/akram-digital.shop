// Static countdown: set an ISO 8601 event date when the tournament schedule is confirmed.
(() => {
  const target = document.documentElement.dataset.eventDate;
  const output = document.getElementById('countdown');
  if (!output) return;

  const render = (items) => {
    const fragment = document.createDocumentFragment();

    for (const [label, value] of items) {
      const box = document.createElement('div');
      box.className = 'timebox';

      const strong = document.createElement('strong');
      strong.textContent = value;

      const span = document.createElement('span');
      span.textContent = label;

      box.append(strong, span);
      fragment.append(box);
    }

    output.replaceChildren(fragment);
  };

  const parsedEnd = Date.parse(target || '');
  if (!target || !Number.isFinite(parsedEnd)) {
    const placeholder = document.createElement('div');
    placeholder.className = 'timebox';
    placeholder.style.flex = '1';

    const value = document.createElement('strong');
    value.textContent = '—';

    const label = document.createElement('span');
    label.textContent = 'Schedule TBA';

    placeholder.append(value, label);
    output.replaceChildren(placeholder);
    return;
  }

  const end = parsedEnd;
  let timer = null;

  const tick = () => {
    const remaining = Math.max(0, end - Date.now());
    const units = [
      ['Days', String(Math.floor(remaining / 86400000)).padStart(2, '0')],
      ['Hours', String(Math.floor(remaining / 3600000) % 24).padStart(2, '0')],
      ['Mins', String(Math.floor(remaining / 60000) % 60).padStart(2, '0')],
      ['Secs', String(Math.floor(remaining / 1000) % 60).padStart(2, '0')]
    ];

    render(units);

    if (remaining === 0 && timer !== null) {
      clearInterval(timer);
      timer = null;
    }
  };

  tick();
  if (end > Date.now()) {
    timer = setInterval(tick, 1000);
  }
})();
