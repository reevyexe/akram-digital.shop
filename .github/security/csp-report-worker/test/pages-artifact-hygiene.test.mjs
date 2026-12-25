import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const workflow = readFileSync(new URL("../../../workflows/deploy-pages.yml", import.meta.url), "utf8");

test("GitHub Pages artifact uses the action version that excludes .github", () => {
  assert.match(workflow, /uses:\s*actions\/upload-pages-artifact@v5/);
  assert.match(workflow, /path:\s*\./);
  assert.doesNotMatch(workflow, /include-hidden-files:\s*true/);
});
