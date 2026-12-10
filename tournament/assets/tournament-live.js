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
      .select('id,name,status,max_players,starts_on')
      .neq('status', 'draft')
      .order('created_at', { ascending: true })
      .limit(1)
      .maybeSingle();
    if (eventError) throw eventError;
    if (!event) {
      if (format) format.textContent = 'Event details pending';
      setStatus('No open event');
      registerLinks.forEach((link) => { link.setAttribute('aria-disabled', 'true'); link.href = 'mailto:arena@reevyexe.store'; });
      return;
    }
    const { count, error: countError } = await db
      .from('players')
      .select('id', { count: 'exact', head: true })
      .eq('tournament_id', event.id)
      .in('status', ['registered', 'active']);
    if (countError) throw countError;
    const joined = count ?? 0;
    const capacity = event.max_players ?? 32;
    const full = joined >= capacity;
    const open = event.status === 'registration_open' && !full;
    if (format) format.textContent = capacity + '-player entry';
    setStatus(open ? 'Open · ' + joined + ' / ' + capacity : full ? 'Full · ' + joined + ' / ' + capacity : 'Registration closed');
    if (notice) notice.textContent = event.starts_on
      ? 'START DATE · ' + new Date(event.starts_on + 'T12:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'long', year: 'numeric' }) + ' · TIME TBA'
      : 'START DATE · TO BE ANNOUNCED';
    if (event.starts_on) document.documentElement.dataset.eventDate = event.starts_on;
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
