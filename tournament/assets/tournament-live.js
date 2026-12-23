// Live Season 1 registration status. Public fields only; never request player email addresses here.
(async () => {
  const db = window.arenaSupabase;
  if (!db) return;
  const stats = document.querySelectorAll('.stats .stat');
  const format = stats[1]?.querySelector('strong');
  const registration = stats[2]?.querySelector('strong');
  const notice = document.querySelector('.register .notice');
  const registerLinks = [...document.querySelectorAll('a[href="register.html"]')];
  const setStatus = (message) => {
    if (registration) registration.textContent = message;
  };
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
      const countdown = document.getElementById('countdown');
      if (countdown) {
        countdown.dataset.registrationUnavailable = 'true';
        window.dispatchEvent(new Event('arena:registration-count-updated'));
      }
      registerLinks.forEach((link) => { link.setAttribute('aria-disabled', 'true'); link.href = 'mailto:arena@reevyexe.store'; });
      return;
    }
    const { count, error: countError } = await db
      .from('arena_player_directory')
      .select('id', { count: 'exact', head: true })
      .eq('tournament_id', event.id)
      .in('status', ['registered', 'active']);
    if (countError) throw countError;
    const joined = count ?? 0;
    const capacity = event.max_players ?? 16;
    const full = joined >= capacity;
    const countdown = document.getElementById('countdown');
    if (countdown) {
      countdown.dataset.registeredCount = String(joined);
      countdown.dataset.playerCapacity = String(capacity);
      window.dispatchEvent(new Event('arena:registration-count-updated'));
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
    if (announcedStartAt) { document.documentElement.dataset.eventDate = announcedStartAt; } else { document.documentElement.dataset.eventDate = ''; }
    window.dispatchEvent(new Event('arena:event-date-updated'));
    window.dispatchEvent(new Event('arena-start-updated'));
    registerLinks.forEach((link) => {
      if (open) {
        link.removeAttribute('aria-disabled');
        link.href = 'register.html';
      } else {
        link.setAttribute('aria-disabled', 'true');
        link.href = '#registration';
        link.textContent = full ? 'Registration full' : 'Registration closed';
      }
    });
  } catch (error) {
    console.error('Could not load live Arena status:', error);
    setStatus('Status temporarily unavailable');
  }
})();
