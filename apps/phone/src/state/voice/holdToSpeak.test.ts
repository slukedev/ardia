import assert from "node:assert/strict";
import { test } from "node:test";
import { accessAnswered, armed, CANCEL_RADIUS, cancelled, HOLD_IDLE, lifted, moved, settledHold, SHORT_HOLD_MS, transcribed, voiceTarget } from "./holdToSpeak.ts";

const listening = () => armed(1000, 300, 800, "granted");

const heard = (text: string) => transcribed(listening(), text, false);

test("an armed hold listens only once access is granted, and otherwise explains", () => {
  assert.equal(listening().phase, "listening");
  assert.equal(armed(0, 0, 0, "undetermined").phase, "asking");
  assert.equal(armed(0, 0, 0, "denied").phase, "denied");
  assert.equal(armed(0, 0, 0, "unavailable").phase, "unavailable");
});

test("sliding away from + past the cancel radius cancels in any direction, and sliding back resumes", () => {
  for (const [dx, dy] of [[0, -1], [-1, 0], [1, 0], [0, 1]] as const) {
    const off = moved(listening(), 300 + dx * (CANCEL_RADIUS + 1), 800 + dy * (CANCEL_RADIUS + 1));
    assert.equal(off.phase, "cancelling");
    assert.equal(moved(off, 300, 800).phase, "listening");
  }
  assert.equal(moved(listening(), 300 + CANCEL_RADIUS, 800).phase, "listening");
});

test("releasing while cancelling folds back even with words heard", () => {
  const off = moved(heard("weather today"), 300, 800 - CANCEL_RADIUS - 1);
  assert.deepEqual(lifted(off, 5000), { hold: HOLD_IDLE, outcome: { kind: "fold" } });
});

test("a release under half a second folds back instead of searching", () => {
  assert.deepEqual(lifted(heard("hi"), 1000 + SHORT_HOLD_MS - 1).outcome, { kind: "fold" });
  assert.equal(lifted(heard("hi"), 1000 + SHORT_HOLD_MS).outcome.kind, "wait");
});

test("a release waits for the final words, then searches what was said", () => {
  const step = lifted(heard("weather in lis"), 3000);
  assert.equal(step.hold.phase, "finishing");
  const final = transcribed(step.hold, "weather in Lisbon", true);
  assert.deepEqual(settledHold(final), { hold: HOLD_IDLE, outcome: { kind: "search", query: "weather in Lisbon" } });
});

test("a release after the recognizer already finished searches at once", () => {
  assert.deepEqual(lifted(transcribed(listening(), "swift concurrency", true), 3000).outcome, { kind: "search", query: "swift concurrency" });
});

test("an empty transcript folds back when the wait for words ends", () => {
  const step = lifted(heard("  "), 3000);
  assert.deepEqual(settledHold(step.hold).outcome, { kind: "fold" });
});

test("a settle that arrives after the hold moved on changes nothing", () => {
  assert.deepEqual(settledHold(listening()).outcome, { kind: "stay" });
  assert.deepEqual(settledHold(HOLD_IDLE).outcome, { kind: "stay" });
});

test("words that arrive after a cancel are ignored", () => {
  assert.equal(transcribed(HOLD_IDLE, "late", true), HOLD_IDLE);
  assert.deepEqual(cancelled(heard("weather")), { hold: HOLD_IDLE, outcome: { kind: "fold" } });
  assert.deepEqual(cancelled(HOLD_IDLE).outcome, { kind: "stay" });
});

test("an explanation stays open on release so its Settings button can be reached", () => {
  assert.deepEqual(lifted(armed(0, 0, 0, "denied"), 5000).outcome, { kind: "stay" });
  assert.deepEqual(lifted(armed(0, 0, 0, "undetermined"), 5000).outcome, { kind: "stay" });
});

test("the access answer turns asking into ready or a refusal, never into recording", () => {
  const asking = armed(0, 0, 0, "undetermined");
  assert.equal(accessAnswered(asking, "granted").phase, "ready");
  assert.equal(accessAnswered(asking, "denied").phase, "denied");
  assert.equal(accessAnswered(asking, "undetermined").phase, "denied");
  assert.equal(accessAnswered(asking, "unavailable").phase, "unavailable");
  assert.equal(accessAnswered(listening(), "denied").phase, "listening");
});

test("a spoken address opens the site and anything else searches", () => {
  assert.deepEqual(voiceTarget("apple dot com"), { kind: "go", url: "https://apple.com" });
  assert.deepEqual(voiceTarget("Wikipedia.org."), { kind: "go", url: "https://wikipedia.org" });
  assert.deepEqual(voiceTarget("what is apple dot com"), { kind: "search", query: "what is apple dot com" });
  assert.deepEqual(voiceTarget("best time to visit sintra?"), { kind: "search", query: "best time to visit sintra" });
  assert.deepEqual(voiceTarget("dot"), { kind: "search", query: "dot" });
});
