import { classifyPaste } from "@ardia/core/src/omnibox.ts";

export const HOLD_ARM_MS = 350;
export const CANCEL_RADIUS = 72;
export const SHORT_HOLD_MS = 500;
export const FINISH_WAIT_MS = 700;
export const READY_SHOWN_MS = 1600;

export type HoldAccess = "granted" | "undetermined" | "denied" | "unavailable";

export type HoldPhase = "idle" | "listening" | "cancelling" | "finishing" | "asking" | "ready" | "denied" | "unavailable";

export type Hold = { phase: HoldPhase; x: number; y: number; armedAt: number; transcript: string; heardFinal: boolean };

export type HoldTarget = { kind: "go"; url: string } | { kind: "search"; query: string };

export type HoldOutcome = { kind: "fold" } | { kind: "wait" } | { kind: "stay" } | HoldTarget;

export type HoldStep = { hold: Hold; outcome: HoldOutcome };

export const HOLD_IDLE: Hold = { phase: "idle", x: 0, y: 0, armedAt: 0, transcript: "", heardFinal: false };

const ACCESS_PHASE: Record<HoldAccess, HoldPhase> = { granted: "listening", undetermined: "asking", denied: "denied", unavailable: "unavailable" };

export const isRecording = (hold: Hold) => hold.phase === "listening" || hold.phase === "cancelling";

export const explains = (hold: Hold) => hold.phase === "asking" || hold.phase === "ready" || hold.phase === "denied" || hold.phase === "unavailable";

export function armed(at: number, x: number, y: number, access: HoldAccess): Hold {
  return { ...HOLD_IDLE, phase: ACCESS_PHASE[access], x, y, armedAt: at };
}

export function moved(hold: Hold, x: number, y: number): Hold {
  if (!isRecording(hold)) return hold;
  const phase = Math.hypot(x - hold.x, y - hold.y) > CANCEL_RADIUS ? "cancelling" : "listening";
  return phase === hold.phase ? hold : { ...hold, phase };
}

export function transcribed(hold: Hold, text: string, isFinal: boolean): Hold {
  if (!isRecording(hold) && hold.phase !== "finishing") return hold;
  return { ...hold, transcript: text, heardFinal: isFinal };
}

export function accessAnswered(hold: Hold, access: HoldAccess): Hold {
  if (hold.phase !== "asking") return hold;
  return { ...hold, phase: access === "granted" ? "ready" : access === "unavailable" ? "unavailable" : "denied" };
}

export function lifted(hold: Hold, at: number): HoldStep {
  if (hold.phase === "cancelling") return { hold: HOLD_IDLE, outcome: { kind: "fold" } };
  if (hold.phase !== "listening") return { hold, outcome: hold.phase === "idle" ? { kind: "fold" } : { kind: "stay" } };
  if (at - hold.armedAt < SHORT_HOLD_MS) return { hold: HOLD_IDLE, outcome: { kind: "fold" } };
  const finishing = { ...hold, phase: "finishing" as const };
  return finishing.heardFinal ? settledHold(finishing) : { hold: finishing, outcome: { kind: "wait" } };
}

export function settledHold(hold: Hold): HoldStep {
  if (hold.phase !== "finishing") return { hold, outcome: { kind: "stay" } };
  const text = hold.transcript.trim();
  return { hold: HOLD_IDLE, outcome: text ? voiceTarget(text) : { kind: "fold" } };
}

export function cancelled(hold: Hold): HoldStep {
  return { hold: HOLD_IDLE, outcome: hold.phase === "idle" ? { kind: "stay" } : { kind: "fold" } };
}

const SPOKEN_DOT = /\s+dot\s+/gi;

export function voiceTarget(transcript: string): HoldTarget {
  const text = transcript.trim().replace(/[.?!]+$/, "");
  const joined = text.replace(SPOKEN_DOT, ".");
  const address = /\s/.test(joined) ? null : classifyPaste(joined.toLowerCase());
  if (address?.kind === "go") return address;
  return { kind: "search", query: text };
}
