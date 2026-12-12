export type CommunityModerationDecision = "safe" | "manual_review" | "automatic_first_warning";

export function classifyCommunityModerationResult(result: {
  classification?: unknown;
  confidence?: unknown;
}): CommunityModerationDecision {
  const confidence = typeof result.confidence === "number"
    && Number.isFinite(result.confidence)
    && result.confidence >= 0
    && result.confidence <= 1
      ? result.confidence
      : null;

  if (result.classification === "safe" && confidence !== null && confidence >= 0.8) {
    return "safe";
  }

  if (result.classification === "violation" && confidence !== null && confidence >= 0.92) {
    return "automatic_first_warning";
  }

  // Uncertain, malformed, out-of-range, low-confidence, or unknown results
  // must be reviewed by a human; they are never silently treated as safe.
  return "manual_review";
}
