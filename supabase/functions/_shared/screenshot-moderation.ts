export type ScreenshotModerationDecision = "clear" | "flagged" | "uncertain";

export interface ScreenshotModerationInput {
  screenshot_clear?: unknown;
  is_efootball_result?: unknown;
  visible_score_1?: unknown;
  visible_score_2?: unknown;
  team_1_matches_base?: unknown;
  team_2_matches_base?: unknown;
  confidence?: unknown;
}

export function classifyScreenshotModerationResult(
  result: ScreenshotModerationInput,
  proposedScore1: number,
  proposedScore2: number,
): ScreenshotModerationDecision {
  const confidence = result.confidence;
  if (
    typeof confidence !== "number" ||
    !Number.isFinite(confidence) ||
    confidence < 0 ||
    confidence > 1
  ) return "uncertain";

  if (
    !Number.isInteger(proposedScore1) || proposedScore1 < 0 ||
    !Number.isInteger(proposedScore2) || proposedScore2 < 0 ||
    typeof result.visible_score_1 !== "number" ||
    !Number.isInteger(result.visible_score_1) || result.visible_score_1 < 0 ||
    typeof result.visible_score_2 !== "number" ||
    !Number.isInteger(result.visible_score_2) || result.visible_score_2 < 0
  ) return "uncertain";

  if (
    typeof result.screenshot_clear !== "boolean" ||
    typeof result.is_efootball_result !== "boolean" ||
    typeof result.team_1_matches_base !== "boolean" ||
    typeof result.team_2_matches_base !== "boolean"
  ) return "uncertain";

  if (!result.screenshot_clear || !result.is_efootball_result || confidence < 0.8) {
    return "uncertain";
  }

  const mismatch = result.visible_score_1 !== proposedScore1 ||
    result.visible_score_2 !== proposedScore2 ||
    !result.team_1_matches_base ||
    !result.team_2_matches_base;

  return mismatch ? "flagged" : "clear";
}
