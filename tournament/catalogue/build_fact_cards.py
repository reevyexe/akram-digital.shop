#!/usr/bin/env python3
"""Build the Reevyexe 10,000-player factual catalogue from Wikidata (CC0).

Active = a footballer with a current club/team membership statement (P54 with
no end qualifier P582) and no recorded career-end date (P2031).
Retired = a footballer with a recorded career-end date (P2031), and no current
club/team membership statement. This is an evidence-based proxy, not a claim
that Wikidata is complete. The build fails rather than inventing or padding
records if either cohort is too small.
"""
import json
import os
import re
import sys
import time
from datetime import datetime, timezone
from urllib.parse import urlencode
from urllib.request import Request, urlopen

ENDPOINTS = ["https://qlever.dev/api/wikidata", "https://query.wikidata.org/sparql"]
USER_AGENT = "ReevyexeFactCatalogue/1.0 (open-data build; contact via repository)"
PAGE_SIZE = 100
TARGETS = {"active": 6500, "retired": 3500}
LANG = "en"

def query_for(status, limit, offset):
    if status == "active":
        condition = """
          ?player p:P54 ?membership .
          ?membership ps:P54 ?team .
          FILTER NOT EXISTS { ?membership pq:P582 ?membershipEnd }
          FILTER NOT EXISTS { ?player wdt:P2031 ?careerEnd }
        """
    else:
        condition = """
          ?player wdt:P2031 ?careerEnd .
          FILTER NOT EXISTS {
            ?player p:P54 ?membership .
            ?membership ps:P54 ?team .
            FILTER NOT EXISTS { ?membership pq:P582 ?membershipEnd }
          }
        """
    return f"""
    SELECT ?player ?playerLabel
      (SAMPLE(?dob) AS ?dob)
      (SAMPLE(?countryLabel) AS ?country)
      (SAMPLE(?positionLabel) AS ?position)
      (SAMPLE(?careerStart) AS ?careerStart)
      (SAMPLE(?careerEnd) AS ?careerEnd)
    WHERE {{
      ?player wdt:P106 wd:Q937857 .
      {condition}
      OPTIONAL {{ ?player wdt:P569 ?dob }}
      OPTIONAL {{ ?player wdt:P27 ?countryEntity }}
      OPTIONAL {{ ?player wdt:P413 ?positionEntity }}
      OPTIONAL {{ ?player wdt:P2030 ?careerStart }}
      OPTIONAL {{ ?player wdt:P2031 ?careerEnd }}
      SERVICE wikibase:label {{
        bd:serviceParam wikibase:language "{LANG}".
        ?player rdfs:label ?playerLabel.
        ?countryEntity rdfs:label ?countryLabel.
        ?positionEntity rdfs:label ?positionLabel.
      }}
      FILTER(BOUND(?playerLabel) && STRLEN(STR(?playerLabel)) > 1)
    }}
    GROUP BY ?player ?playerLabel
    ORDER BY ?player
    LIMIT {limit} OFFSET {offset}
    """

def fetch_page(query):
    body = urlencode({"query": query, "format": "json"}).encode()
    last_error = None
    for endpoint in ENDPOINTS:
        req = Request(endpoint, data=body, headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/sparql-results+json",
            "Content-Type": "application/x-www-form-urlencoded",
        })
        for attempt in range(6):
            try:
                with urlopen(req, timeout=180) as response:
                    payload = json.loads(response.read().decode("utf-8"))
                return payload["results"]["bindings"]
            except Exception as exc:
                last_error = exc
                code = getattr(exc, "code", None)
                if code in (400, 404):
                    break
                if attempt < 5:
                    time.sleep(min(45, 4 * (2 ** attempt)))
    raise RuntimeError(f"All Wikidata SPARQL endpoints failed: {last_error}")

def val(row, key):
    return row.get(key, {}).get("value")

def year(value):
    if not value:
        return None
    match = re.match(r"^(\d{4})", value)
    return int(match.group(1)) if match else None

def collect(status):
    target = TARGETS[status]
    rows, seen = [], set()
    offset = 0
    while len(rows) < target:
        batch = fetch_page(query_for(status, PAGE_SIZE, offset))
        if not batch:
            break
        for item in batch:
            uri = val(item, "player")
            qid = uri.rsplit("/", 1)[-1] if uri else ""
            name = val(item, "playerLabel")
            if not re.fullmatch(r"Q\d+", qid) or not name or qid in seen:
                continue
            seen.add(qid)
            start, end = year(val(item, "careerStart")), year(val(item, "careerEnd"))
            rows.append({
                "card_id": f"rvx_fact_{qid.lower()}_{1 if status == 'active' else 2:03d}",
                "wikidata_id": qid,
                "player_name": name,
                "nationality": val(item, "country"),
                "position": val(item, "position"),
                "career_span": f"{start or '?'}–{end or 'present'}",
                "appearances": None,
                "goals": None,
                "assists": None,
                "honours": [],
                "portrait_url": None,
                "source_name": "Wikidata",
                "source_url": f"https://www.wikidata.org/wiki/{qid}",
                "source_checked_at": datetime.now(timezone.utc).isoformat(),
                "license": "CC0-1.0",
                "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
                "rights_holder": "Wikidata contributors; Reevyexe original card layout",
                "redistribution_ok": True,
                "notes": "Facts are sourced from Wikidata. Missing values are unrecorded, not zero. Player status follows the cohort rule documented in tournament/catalogue/IMPORT.md. No portrait is included; photograph and likeness permissions must be cleared separately.",
                "player_status": status,
                "card_design": 2 if status == "active" else 1,
                "status_evidence": "current team membership without end date" if status == "active" else "recorded career-end date and no current team membership",
            })
            if len(rows) >= target:
                break
        offset += PAGE_SIZE
        time.sleep(1.2)
    if len(rows) != target:
        raise RuntimeError(f"{status}: found {len(rows)} of {target}; refusing to pad with guesses")
    return rows

def existing_catalogue_is_complete(path):
    try:
        with open(path, encoding="utf-8") as source:
            records = json.load(source)
        active = [p for p in records if p.get("player_status") == "active"]
        retired = [p for p in records if p.get("player_status") == "retired"]
        ids = [p.get("wikidata_id") for p in records]
        return (
            len(records) == 10000
            and len(ids) == len(set(ids))
            and all(ids)
            and len(active) == 6500
            and len(retired) == 3500
            and all(p.get("card_design") == 2 for p in active)
            and all(p.get("card_design") == 1 for p in retired)
        )
    except (OSError, ValueError, TypeError):
        return False

def main():
    output_path = "tournament/assets/fact-cards.json"
    if existing_catalogue_is_complete(output_path):
        print("Existing catalogue already passes all 10,000-player cohort checks; no rebuild needed.")
        return
    active = collect("active")
    retired = collect("retired")
    ids = [p["wikidata_id"] for p in active + retired]
    if len(ids) != len(set(ids)):
        raise RuntimeError("Duplicate player entity across cohorts; refusing to publish")
    output = active + retired
    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(output, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"Wrote {len(active)} active + {len(retired)} retired/legend = {len(output)}")
    print("Portraits and unverified career totals remain blank.")

if __name__ == "__main__":
    main()
