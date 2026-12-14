import { classifyCommunityModerationResult } from "./community-moderation.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (actual !== expected) throw new Error(`Expected ${String(expected)}, got ${String(actual)}.`);
}

Deno.test("safe requires a finite confidence score of at least 0.8", () => {
  assertEquals(classifyCommunityModerationResult({ classification: "safe", confidence: 0.8 }), "safe");
  assertEquals(classifyCommunityModerationResult({ classification: "safe", confidence: 0.79 }), "manual_review");
  assertEquals(classifyCommunityModerationResult({ classification: "safe", confidence: null }), "manual_review");
});

Deno.test("automatic first warning requires a violation confidence of at least 0.92", () => {
  assertEquals(classifyCommunityModerationResult({ classification: "violation", confidence: 0.92 }), "automatic_first_warning");
  assertEquals(classifyCommunityModerationResult({ classification: "violation", confidence: 0.919 }), "manual_review");
});

Deno.test("uncertain and unknown classifications always require manual review", () => {
  assertEquals(classifyCommunityModerationResult({ classification: "uncertain", confidence: 0.99 }), "manual_review");
  assertEquals(classifyCommunityModerationResult({ classification: "unknown", confidence: 1 }), "manual_review");
});

Deno.test("non-finite and out-of-range confidence always requires manual review", () => {
  assertEquals(classifyCommunityModerationResult({ classification: "violation", confidence: Number.NaN }), "manual_review");
  assertEquals(classifyCommunityModerationResult({ classification: "violation", confidence: Number.POSITIVE_INFINITY }), "manual_review");
  assertEquals(classifyCommunityModerationResult({ classification: "violation", confidence: -0.01 }), "manual_review");
  assertEquals(classifyCommunityModerationResult({ classification: "violation", confidence: 1.01 }), "manual_review");
});
