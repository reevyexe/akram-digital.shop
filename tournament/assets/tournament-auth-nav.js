/* Reevyexe Arena shared sign-out control. */
(async function () {
  const db = window.arenaSupabase;
  const nav = document.querySelector(".nav-links");
  if (!db || !nav || nav.querySelector("[data-arena-logout]")) return;
  try {
    const { data: { user }, error } = await db.auth.getUser();
    if (error || !user) return;
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = "Log out";
    button.setAttribute("data-arena-logout", "true");
    button.setAttribute("aria-label", "Log out of Reevyexe Arena");
    button.style.cssText = "appearance:none;border:1px solid #41617f;border-radius:8px;background:#13243a;color:#d9efff;padding:8px 12px;font:700 12px inherit;cursor:pointer";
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