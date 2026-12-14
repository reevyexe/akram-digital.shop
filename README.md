# Reevyexe Store and Arena

The repository contains the public Reevyexe Store and the Reevyexe Arena community tournament site, published at [https://reevyexe.store](https://reevyexe.store).

## Project areas

- **Storefront:** static HTML, CSS and browser JavaScript for service information, partner offers and customer enquiries.
- **Arena:** public tournament pages under `tournament/`, including rules, fixtures, player community, Hub and official updates.
- **Backend:** Supabase Auth, PostgreSQL, Row Level Security, Storage and Edge Functions.
- **Database changes:** ordered SQL migrations in `tournament/migrations/`.
- **Deployment:** GitHub Pages from the protected `main` branch.

The storefront is an enquiry/contact flow; do not assume that it processes card payments or completes online checkout.

## Repository layout

| Path | Purpose |
|---|---|
| `index.html`, `legal.html` | Storefront and legal information |
| `tournament/` | Arena pages, assets, rules and SQL migrations |
| `supabase/functions/` | Arena server-side Edge Functions |
| `.github/workflows/` | CI, database integration and Pages deployment workflows |
| `scripts/` | Browser smoke tests and database test scripts |
| `docs/PROJECT-OPERATIONS.md` | Architecture, release policy, test boundaries and production verification |

## Development and release

- Make changes on a feature branch and open a PR to `main`.
- The protected branch requires the `browser-smoke` and `build` checks. Never bypass branch protection or force-push to production.
- PR browser smoke tests use the PR checkout locally. Main/scheduled browser smoke runs target the production site.
- Confirm the Pages deployment job succeeds after merging; a successful artifact build alone is insufficient.
- Do not run destructive tests or database resets against production.

See [Project Operations and Release Guide](docs/PROJECT-OPERATIONS.md) for workflow details, test coverage, Arena operating rules and safe owner/member verification steps.

## Public site

- Store: [https://reevyexe.store/](https://reevyexe.store/)
- Arena: [https://reevyexe.store/tournament/](https://reevyexe.store/tournament/)
- Arena rules: [https://reevyexe.store/tournament/rules.html](https://reevyexe.store/tournament/rules.html)
