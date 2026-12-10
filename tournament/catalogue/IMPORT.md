# 10,000-player catalogue import

The catalogue target is exactly **6,500 active** and **3,500 retired/legend** players.

Run `python tournament/catalogue/build_fact_cards.py` from the repository root. The script reads only Wikidata, whose structured data is released under CC0. It writes `tournament/assets/fact-cards.json`, which the existing catalogue page already reads.

## Classification rules

- **Active / Design 2:** a footballer with a current club/team membership statement (Wikidata P54 with no end-date qualifier P582) and no recorded career-end date (P2031).
- **Retired / Design 1:** a footballer with a recorded career-end date (P2031) and no current club/team membership statement.

These are transparent source-data rules, not a guarantee that Wikidata's record is complete or up to date. The importer refuses to publish unless it obtains the exact requested counts and unique player entities. It does not create synthetic players or fill unknown statistics with zero.

## Fields and rights

Names, nationality, position and career dates are included only when Wikidata records them. Appearances, goals, assists and honours remain blank unless separately verified and sourced. Portrait URLs remain null: CC0 facts do not grant rights to third-party photographs or a player's likeness. Obtain and record separate photo/likeness permissions before adding celebration photographs.

The generated factual compilation is marked CC0-1.0 because the source data is CC0. The Reevyexe card layout remains a separate original design. The importer does not connect to or modify any Supabase project.
