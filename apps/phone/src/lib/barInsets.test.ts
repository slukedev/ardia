import assert from "node:assert/strict";
import test from "node:test";
import { BAR_CONTROL_GAP, barInsetsFor, concentricControlRadius, displayCornerRadius, SQUARE_BAR_INSET } from "./barInsets.ts";

test("the bar sits concentric with an iPhone 17 Pro's 62 pt display corner", () => {
  const insets = barInsetsFor(402, 874, 48);
  assert.deepEqual(insets, { edge: 38, gap: BAR_CONTROL_GAP, displayCorner: 62 });
  assert.equal(concentricControlRadius(62, insets.edge), 24, "a 48 pt control's radius equals the display corner less its inset");
});

test("a collapsed pill centred on the bar's centre line is concentric too", () => {
  const { edge } = barInsetsFor(402, 874, 48);
  const pill = 30;
  const pillBottom = edge + (48 - pill) / 2;
  assert.equal(concentricControlRadius(62, pillBottom), pill / 2);
});

test("every iPhone 17 model reads its display corner from the CoreSimulator profiles", () => {
  assert.equal(displayCornerRadius(402, 874), 62, "iPhone 17 and 17 Pro");
  assert.equal(displayCornerRadius(440, 956), 62, "iPhone 17 Pro Max");
  assert.equal(displayCornerRadius(420, 912), 62, "iPhone Air");
  assert.equal(displayCornerRadius(390, 844), 47.33, "iPhone 17e");
  assert.deepEqual(barInsetsFor(420, 912, 48), { edge: 38, gap: BAR_CONTROL_GAP, displayCorner: 62 });
});

test("the radius is found in either orientation", () => {
  assert.equal(displayCornerRadius(874, 402), 62);
  assert.equal(displayCornerRadius(393.0001, 852), 55);
});

test("square corners and unknown screens fall back to one even 16 pt for sides, bottom and gaps", () => {
  assert.deepEqual(barInsetsFor(375, 667, 48), { edge: SQUARE_BAR_INSET, gap: SQUARE_BAR_INSET, displayCorner: 0 });
  assert.deepEqual(barInsetsFor(1024, 1366, 48), { edge: SQUARE_BAR_INSET, gap: SQUARE_BAR_INSET, displayCorner: null });
});

test("a corner too tight for a 16 pt concentric inset falls back to the even inset", () => {
  assert.deepEqual(barInsetsFor(375, 812, 48), { edge: SQUARE_BAR_INSET, gap: SQUARE_BAR_INSET, displayCorner: 39 });
  assert.equal(barInsetsFor(390, 844, 48).edge, 47.33 - 24);
});
