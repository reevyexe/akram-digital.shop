import { classifyScreenshotModerationResult } from "./screenshot-moderation.ts";

function assertEquals(actual: unknown, expected: unknown, label: string): void {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${String(expected)}, got ${String(actual)}.`);
  }
}

Deno.test("screenshot classifier handles a broad deterministic decision matrix", () => {
  let cases = 0;
  const confidences = [0, 0.5, 0.79, 0.8, 0.81, 0.91, 0.99, 1];
  for (const confidence of confidences) {
    for (const screenshotClear of [false, true]) {
      for (const isEfootball of [false, true]) {
        for (const team1Matches of [false, true]) {
          for (const team2Matches of [false, true]) {
            for (const scoreMatches of [false, true]) {
              const result = classifyScreenshotModerationResult({
                screenshot_clear: screenshotClear,
                is_efootball_result: isEfootball,
                visible_score_1: scoreMatches ? 2 : 3,
                visible_score_2: 1,
                team_1_matches_base: team1Matches,
                team_2_matches_base: team2Matches,
                confidence,
              }, 2, 1);
              const expected = !screenshotClear || !isEfootball || confidence < 0.8
                ? "uncertain"
                : (!team1Matches || !team2Matches || !scoreMatches ? "flagged" : "clear");
              assertEquals(result, expected, `matrix case ${cases}`);
              cases++;
            }
          }
        }
      }
    }
  }
  if (cases < 100) throw new Error(`Expected at least 100 matrix cases, ran ${cases}.`);
});

Deno.test("malformed, non-finite and out-of-range confidence always falls back to manual review", () => {
  const invalid: unknown[] = [null, undefined, "0.99", Number.NaN, Number.POSITIVE_INFINITY, Number.NEGATIVE_INFINITY, -0.001, 1.001];
  for (const confidence of invalid) {
    const result = classifyScreenshotModerationResult({
      screenshot_clear: true,
      is_efootball_result: true,
      visible_score_1: 2,
      visible_score_2: 1,
      team_1_matches_base: true,
      team_2_matches_base: true,
      confidence,
    }, 2, 1);
    assertEquals(result, "uncertain", `invalid confidence ${String(confidence)}`);
  }
});

Deno.test("missing, malformed or negative scores never produce a clear result", () => {
  const invalidScores: unknown[] = [null, undefined, "2", -1, 1.5, Number.NaN];
  for (const score of invalidScores) {
    const result = classifyScreenshotModerationResult({
      screenshot_clear: true,
      is_efootball_result: true,
      visible_score_1: score,
      visible_score_2: 1,
      team_1_matches_base: true,
      team_2_matches_base: true,
      confidence: 0.99,
    }, 2, 1);
    assertEquals(result, "uncertain", `invalid visible score ${String(score)}`);
  }
});

Deno.test("missing boolean evidence fields always falls back to manual review", () => {
  const fields = ["screenshot_clear", "is_efootball_result", "team_1_matches_base", "team_2_matches_base"] as const;
  for (const field of fields) {
    const evidence: Record<string, unknown> = {
      screenshot_clear: true,
      is_efootball_result: true,
      visible_score_1: 2,
      visible_score_2: 1,
      team_1_matches_base: true,
      team_2_matches_base: true,
      confidence: 0.99,
    };
    delete evidence[field];
    assertEquals(classifyScreenshotModerationResult(evidence, 2, 1), "uncertain", `missing ${field}`);
  }
});
