-- Preserve zero appearances for players with no matches while excluding both-absent fixtures.
CREATE OR REPLACE VIEW public.arena_group_standings WITH (security_invoker = true) AS
 WITH sides AS (
         SELECT m.group_id,
            COALESCE(m.player_1, m.player_1_archived_id) AS player_id,
            m.score_1 AS gf,
            m.score_2 AS ga,
            COALESCE(m.winner_player_id, m.winner_player_id_archived) AS winner_id,
            m.no_show_resolution
           FROM matches m
          WHERE ((m.stage = 'group'::text) AND (m.status = 'confirmed'::text) AND (m.group_id IS NOT NULL))
        UNION ALL
         SELECT m.group_id,
            COALESCE(m.player_2, m.player_2_archived_id) AS player_id,
            m.score_2 AS gf,
            m.score_1 AS ga,
            COALESCE(m.winner_player_id, m.winner_player_id_archived) AS winner_id,
            m.no_show_resolution
           FROM matches m
          WHERE ((m.stage = 'group'::text) AND (m.status = 'confirmed'::text) AND (m.group_id IS NOT NULL))
        ), participants AS (
         SELECT p_1.tournament_id,
            p_1.group_id,
            p_1.id,
            p_1.display_name,
            p_1.status
           FROM players p_1
        UNION ALL
         SELECT a.tournament_id,
            a.group_id,
            a.id,
            a.display_name,
            a.status
           FROM archived_players a
        )
 SELECT p.tournament_id,
    p.group_id,
    g.name AS group_name,
    p.id AS player_id,
    p.display_name,
    p.status,
    (count(s.player_id) FILTER (WHERE (s.no_show_resolution IS DISTINCT FROM 'both_absent'::text)))::integer AS played,
    (count(*) FILTER (WHERE ((s.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND ((s.winner_id = p.id) OR ((s.winner_id IS NULL) AND (s.gf > s.ga))))))::integer AS wins,
    (count(*) FILTER (WHERE ((s.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (s.winner_id IS NULL) AND (s.gf = s.ga))))::integer AS draws,
    (count(*) FILTER (WHERE ((s.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (((s.winner_id IS NOT NULL) AND (s.winner_id <> p.id)) OR ((s.winner_id IS NULL) AND (s.gf < s.ga))))))::integer AS losses,
    (COALESCE(sum(s.gf), (0)::bigint))::integer AS goals_for,
    (COALESCE(sum(s.ga), (0)::bigint))::integer AS goals_against,
    ((COALESCE(sum(s.gf), (0)::bigint) - COALESCE(sum(s.ga), (0)::bigint)))::integer AS goal_difference,
    (COALESCE(sum(
        CASE
            WHEN (s.winner_id = p.id) THEN 3
            WHEN ((s.winner_id IS NULL) AND (s.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (s.gf = s.ga)) THEN 1
            WHEN ((s.winner_id IS NULL) AND (s.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (s.gf > s.ga)) THEN 3
            ELSE 0
        END), (0)::bigint))::integer AS points
   FROM ((participants p
     JOIN groups g ON ((g.id = p.group_id)))
     LEFT JOIN sides s ON (((s.player_id = p.id) AND (s.group_id = p.group_id))))
  GROUP BY p.tournament_id, p.group_id, g.name, p.id, p.display_name, p.status;;

CREATE OR REPLACE VIEW public.player_tournament_stats WITH (security_invoker = true) AS
 WITH appearances AS (
         SELECT COALESCE(m.player_1, m.player_1_archived_id) AS player_id,
            m.tournament_id,
            m.score_1 AS gf,
            m.score_2 AS ga,
            COALESCE(m.winner_player_id, m.winner_player_id_archived) AS winner_id,
            m.no_show_resolution
           FROM matches m
          WHERE ((m.status = 'confirmed'::text) AND (COALESCE(m.player_1, m.player_1_archived_id) IS NOT NULL))
        UNION ALL
         SELECT COALESCE(m.player_2, m.player_2_archived_id) AS player_id,
            m.tournament_id,
            m.score_2 AS gf,
            m.score_1 AS ga,
            COALESCE(m.winner_player_id, m.winner_player_id_archived) AS winner_id,
            m.no_show_resolution
           FROM matches m
          WHERE ((m.status = 'confirmed'::text) AND (COALESCE(m.player_2, m.player_2_archived_id) IS NOT NULL))
        ), participants AS (
         SELECT p_1.id,
            p_1.display_name
           FROM players p_1
        UNION ALL
         SELECT a_1.id,
            a_1.display_name
           FROM archived_players a_1
        )
 SELECT p.id AS player_id,
    p.display_name,
    (count(a.player_id) FILTER (WHERE (a.no_show_resolution IS DISTINCT FROM 'both_absent'::text)))::integer AS matches_played,
    (count(*) FILTER (WHERE ((a.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND ((a.winner_id = p.id) OR ((a.winner_id IS NULL) AND (a.gf > a.ga))))))::integer AS wins,
    (count(*) FILTER (WHERE ((a.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (a.winner_id IS NULL) AND (a.gf = a.ga))))::integer AS draws,
    (count(*) FILTER (WHERE ((a.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (((a.winner_id IS NOT NULL) AND (a.winner_id <> p.id)) OR ((a.winner_id IS NULL) AND (a.gf < a.ga))))))::integer AS losses,
    (COALESCE(sum(a.gf), (0)::bigint))::integer AS goals_scored,
    (COALESCE(sum(a.ga), (0)::bigint))::integer AS goals_conceded,
    ((COALESCE(sum(a.gf), (0)::bigint) - COALESCE(sum(a.ga), (0)::bigint)))::integer AS goal_difference
   FROM (participants p
     LEFT JOIN appearances a ON ((a.player_id = p.id)))
  GROUP BY p.id, p.display_name;;

CREATE OR REPLACE VIEW public.tournament_leaderboard WITH (security_invoker = true) AS
 SELECT p.tournament_id,
    p.id AS player_id,
    p.display_name,
    c.name AS club_name,
    (count(m.id) FILTER (WHERE (m.no_show_resolution IS DISTINCT FROM 'both_absent'::text)))::integer AS played,
    (count(m.id) FILTER (WHERE ((m.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (((m.player_1 = p.id) AND (m.score_1 > m.score_2)) OR ((m.player_2 = p.id) AND (m.score_2 > m.score_1))))))::integer AS wins,
    (count(m.id) FILTER (WHERE ((m.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (m.score_1 = m.score_2))))::integer AS draws,
    (count(m.id) FILTER (WHERE ((m.no_show_resolution IS DISTINCT FROM 'both_absent'::text) AND (((m.player_1 = p.id) AND (m.score_1 < m.score_2)) OR ((m.player_2 = p.id) AND (m.score_2 < m.score_1))))))::integer AS losses,
    (COALESCE(sum(
        CASE
            WHEN (m.player_1 = p.id) THEN m.score_1
            WHEN (m.player_2 = p.id) THEN m.score_2
            ELSE NULL::integer
        END), (0)::bigint))::integer AS goals_for,
    (COALESCE(sum(
        CASE
            WHEN (m.player_1 = p.id) THEN m.score_2
            WHEN (m.player_2 = p.id) THEN m.score_1
            ELSE NULL::integer
        END), (0)::bigint))::integer AS goals_against,
    ((COALESCE(sum(
        CASE
            WHEN (m.player_1 = p.id) THEN m.score_1
            WHEN (m.player_2 = p.id) THEN m.score_2
            ELSE NULL::integer
        END), (0)::bigint) - COALESCE(sum(
        CASE
            WHEN (m.player_1 = p.id) THEN m.score_2
            WHEN (m.player_2 = p.id) THEN m.score_1
            ELSE NULL::integer
        END), (0)::bigint)))::integer AS goal_difference,
    ((count(m.id) FILTER (WHERE m.no_show_resolution IS DISTINCT FROM 'both_absent'::text AND ((m.player_1 = p.id AND m.score_1 > m.score_2) OR (m.player_2 = p.id AND m.score_2 > m.score_1))) * 3) + count(m.id) FILTER (WHERE m.no_show_resolution IS DISTINCT FROM 'both_absent'::text AND m.score_1 = m.score_2))::integer AS points
   FROM ((players p
     LEFT JOIN clubs c ON ((c.id = p.club_id)))
     LEFT JOIN matches m ON (((m.tournament_id = p.tournament_id) AND (m.status = 'confirmed'::text) AND ((m.player_1 = p.id) OR (m.player_2 = p.id)))))
  WHERE (p.status = 'active'::text)
  GROUP BY p.tournament_id, p.id, p.display_name, c.name;;
