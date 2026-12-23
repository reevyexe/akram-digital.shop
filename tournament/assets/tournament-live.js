// Live Season 1 registration status. Public fields only; never request player email addresses here.
(async () => {
  const countdown = document.getElementById('countdown');
  const stats = document.querySelectorAll('.stats .stat');
  const format = stats[1]?.querySelector('strong');
  const registration = stats[2]?.querySelector('strong');
  const notice = document.querySelector('.register .notice');
  const registerLinks = [...document.querySelectorAll('a[href="register.html"]')];
  const setStatus = (message) => {
    if (registration) registration.textContent = message;
  };
  const setCountdownState = (state) => {
    if (!countdown) return;
    countdown.dataset.registrationState = state;
    if (state !== 'ready') {
      delete countdown.dataset.registeredCount;
      delete countdown.dataset.playerCapacity;
    }
    window.dispatchEvent(new Event('arena:registration-count-updated'));
  };

  const db = window.arenaSupabase;
  if (!db) {
    document.documentElement.dataset.eventDate = '';
    setStatus('Status temporarily unavailable');
    setCountdownState('error');
    return;
  }

  try {
    const { data: event, error: eventError } = await db
      .from('tournaments')
      .select('id,name,status,max_players,scheduled_start_at')
      .neq('status', 'draft')
      .order('created_at', { ascending: true })
      .limit(1)
      .maybeSingle();
    if (eventError) throw eventError;
    if (!event) {
      if (format) format.textContent = 'Event details pending';
      setStatus('No open event');
      if (countdown) {
        document.documentElement.dataset.eventDate = '';
        setCountdownState('empty');
      }
      registerLinks.forEach((link) => {
        link.setAttribute('aria-disabled', 'true');
        link.href = 'mailto:arena@reevyexe.store';
      });
      return;
    }

    const { count, error: countError } = await db
      .from('arena_player_directory')
      .select('id', { count: 'exact', head: true })
      .eq('tournament_id', event.id)
      .in('status', ['registered', 'active']);
    if (countError) throw countError;

    if (!Number.isInteger(count) || count < 0) {
      throw new Error('The live Arena registration count is invalid.');
    }
    const joined = count;
    const configuredCapacity = event.max_players == null ? 16 : Number(event.max_players);
    if (!Number.isInteger(configuredCapacity) || configuredCapacity <= 0) {
      throw new Error('The configured Arena player capacity is invalid.');
    }
    const capacity = configuredCapacity;
    const full = joined >= capacity;

    if (countdown) {
      delete countdown.dataset.registrationUnavailable;
      delete countdown.dataset.registrationError;
      countdown.dataset.registeredCount = String(joined);
      countdown.dataset.playerCapacity = String(capacity);
      countdown.dataset.registrationState = 'ready';
    }

    const open = event.status === 'registration_open' && !full;
    // A registration-open tournament has not reached its quota. Never expose a
    // stale/manual scheduled_start_at value before the 16-player trigger closes registration.
    const announcedStartAt = event.status === 'registration_open' ? null : event.scheduled_start_at;
    if (format) format.textContent = capacity + '-player entry';
    setStatus(open ? 'Open · ' + joined + ' / ' + capacity : full ? 'Full · ' + joined + ' / ' + capacity : 'Registration closed');
    if (notice) notice.textContent = announcedStartAt
      ? 'START DATE · ' + new Date(announcedStartAt).toLocaleString(undefined, { day: 'numeric', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit', timeZone: 'Africa/Algiers' }) + ' · ALGERIA TIME'
      : 'START DATE · ANNOUNCED WHEN 16 PLAYERS CONFIRM';
    document.documentElement.dataset.eventDate = announcedStartAt || '';
    window.dispatchEvent(new Event('arena:event-date-updated'));
    window.dispatchEvent(new Event('arena:registration-count-updated'));
    window.dispatchEvent(new Event('arena-start-updated'));

    registerLinks.forEach((link) => {
      if (open) {
        link.removeAttribute('aria-disabled');
        link.href = 'register.html';
        link.textContent = 'Register for the tournament ↗';
      } else {
        link.setAttribute('aria-disabled', 'true');
        link.href = '#registration';
        link.textContent = full ? 'Registration full' : 'Registration closed';
      }
    });
  } catch (error) {
    console.error('Could not load live Arena status:', error);
    setStatus('Status temporarily unavailable');
    if (countdown) document.documentElement.dataset.eventDate = '';
    setCountdownState('error');
  }
})();
