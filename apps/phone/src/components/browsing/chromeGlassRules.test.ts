import assert from "node:assert/strict";
import { test } from "node:test";
import { CARRIED_FADE_MS, carriedFadeMs, carriedTravel, chromeUsesSystemGlass, systemGlassRadius } from "./chromeGlassRules.ts";

test("deck, start, Reader, mini player and Duo chrome draw iOS's own glass exactly where the page bar does", () => {
  assert.equal(chromeUsesSystemGlass(true, "redesigned", "glass"), true);
  assert.equal(chromeUsesSystemGlass(true, "redesigned", "classic"), false, "Classic keeps its solid fills");
  assert.equal(chromeUsesSystemGlass(false, "redesigned", "glass"), false, "Android and builds without the module keep their drawn glass");
  assert.equal(chromeUsesSystemGlass(true, "material", "glass"), false);
});

test("a preview of a style shows that style's glass, whatever style is chosen", () => {
  assert.equal(chromeUsesSystemGlass(true, "redesigned", "classic", "glass"), true, "the Glass picture is glass while Classic is chosen");
  assert.equal(chromeUsesSystemGlass(true, "redesigned", "glass", "classic"), false, "the Classic picture is solid while Glass is chosen");
});

test("only rounded rectangles give the glass a radius; circles and capsules use the system's capsule", () => {
  assert.equal(systemGlassRadius("rounded", 14), 14);
  assert.equal(systemGlassRadius("capsule", 24), undefined);
  assert.equal(systemGlassRadius("circle", 24), undefined);
});

test("content carried on glass fades with it, instantly under Reduce Motion unless it asks to keep fading", () => {
  assert.equal(carriedFadeMs(150, false, false), 150);
  assert.equal(carriedFadeMs(undefined, false, false), CARRIED_FADE_MS);
  assert.equal(carriedFadeMs(150, true, false), 0);
  assert.equal(carriedFadeMs(150, true, true), 150);
});

test("carried glass travels its full distance while hidden and none once shown", () => {
  assert.equal(carriedTravel(0, 8), 8);
  assert.equal(carriedTravel(1, 8), 0);
  assert.equal(carriedTravel(0.5, 8), 4);
  assert.equal(carriedTravel(-1, 8), 8);
  assert.equal(carriedTravel(2, 8), 0);
});
