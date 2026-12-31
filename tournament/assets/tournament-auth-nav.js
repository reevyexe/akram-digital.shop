/* Shared responsive navigation and sign-out control for Reevyexe Arena. */
(async function () {
  const db = window.arenaSupabase;
  const nav = document.querySelector(".nav-links");
  const navShell = document.querySelector(".nav");
  if (!nav || !navShell) return;

  const primaryLinks = [
    ["friendly.html", "Friendly Matches"],
    ["achievements.html", "Achievements"],
    ["fixtures.html", "Fixtures"],
    ["hub.html", "Arena Hub"],
    ["official.html", "Official"],
    ["stats.html", "Statistics"],
    ["notifications.html", "Notifications"],
    ["archive.html", "Archive"]
  ];
  const backLink = nav.querySelector("a.back");
  for (const [href, label] of primaryLinks) {
    if (!nav.querySelector('a[href="' + href + '"]')) {
      const link = document.createElement("a");
      link.href = href;
      link.textContent = label;
      nav.insertBefore(link, backLink || null);
    }
  }

  const toggle = document.createElement("button");
  toggle.type = "button";
  toggle.className = "nav-toggle";
  toggle.setAttribute("aria-expanded", "false");
  toggle.setAttribute("aria-controls", "arena-navigation");
  toggle.innerHTML = '<span class="nav-toggle-icon" aria-hidden="true">☰</span><span>Menu</span>';
  nav.id = "arena-navigation";
  navShell.append(toggle);

  const closeMenu = () => {
    nav.classList.remove("is-open");
    toggle.setAttribute("aria-expanded", "false");
    toggle.innerHTML = '<span class="nav-toggle-icon" aria-hidden="true">☰</span><span>Menu</span>';
  };
  toggle.addEventListener("click", () => {
    const open = !nav.classList.contains("is-open");
    nav.classList.toggle("is-open", open);
    toggle.setAttribute("aria-expanded", String(open));
    toggle.innerHTML = open
      ? '<span class="nav-toggle-icon" aria-hidden="true">×</span><span>Close</span>'
      : '<span class="nav-toggle-icon" aria-hidden="true">☰</span><span>Menu</span>';
  });
  nav.addEventListener("click", event => {
    if (event.target.closest("a")) closeMenu();
  });
  document.addEventListener("keydown", event => {
    if (event.key === "Escape") { closeMenu(); toggle.focus(); }
  });
  window.addEventListener("resize", () => {
    if (window.matchMedia("(min-width: 1280px)").matches) closeMenu();
  });

  if (!db || nav.querySelector("[data-arena-logout]")) return;
  try {
    const { data: { user }, error } = await db.auth.getUser();
    if (error || !user) return;
    const { data: adminRole } = await db.from("tournament_admins")
      .select("role").eq("user_id", user.id).maybeSingle();
    if (adminRole?.role === "owner" && !nav.querySelector('a[href="admin.html"]')) {
      const adminLink = document.createElement("a");
      adminLink.href = "admin.html";
      adminLink.textContent = "Admin";
      nav.insertBefore(adminLink, backLink || null);
    }
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = "Log out";
    button.setAttribute("data-arena-logout", "true");
    button.setAttribute("aria-label", "Log out of Reevyexe Arena");
    button.style.cssText = "appearance:none;border:1px solid #41617f;border-radius:8px;background:#13243a;color:#d9efff;padding:8px 12px;min-height:40px;font:inherit;font-size:12px;font-weight:700;cursor:pointer";
    button.addEventListener("click", async () => {
      if (button.disabled) return;
      button.disabled = true;
      button.textContent = "Logging out…";
      const { error: signOutError } = await db.auth.signOut({ scope: "local" });
      if (signOutError) {
        button.disabled = false;
        button.textContent = "Log out";
        alert("Could not log out. Please try again.");
        return;
      }
      location.href = "index.html?signed_out=1";
    });
    nav.append(button);
  } catch (_) {
    // Keep the navigation usable if the auth service is temporarily unavailable.
  }
})();
