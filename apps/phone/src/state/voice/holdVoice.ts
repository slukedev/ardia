import { AppState } from "react-native";
import { create } from "zustand";
import { canUseSpeech, openAppSettings, speech, type SpeechAccessStatus, type SpeechEvent } from "../../platform/voice";
import { haptics } from "../app/haptics";
import { newTabFromPlus, searchFor, submitSearch } from "../browse/store";
import { settled } from "../pages/store";
import { dismissSearch, listenInNextSearch, typeSearch, useSearch } from "../search/store";
import { usePreferences } from "../settings/hooks";
import { currentPreferences } from "../settings/store";
import { useTabs } from "../tabs/store";
import { pushLevel, LEVEL_BARS } from "./dictation";
import { accessAnswered, armed, cancelled, FINISH_WAIT_MS, HOLD_IDLE, isRecording, lifted, moved, READY_SHOWN_MS, settledHold, transcribed, type Hold, type HoldStep } from "./holdToSpeak";

type HoldVoiceState = { hold: Hold; levels: number[] };

const quiet = () => Array<number>(LEVEL_BARS).fill(0);

export const useHoldVoice = create<HoldVoiceState>()(() => ({ hold: HOLD_IDLE, levels: quiet() }));

const HOLD_SESSIONS = 1_000_000;

let session = HOLD_SESSIONS;
let knownAccess: SpeechAccessStatus | null = null;
let subscription: { remove(): void } | null = null;
let finishTimer: ReturnType<typeof setTimeout> | null = null;
let readyTimer: ReturnType<typeof setTimeout> | null = null;
let watching = false;

const current = () => useHoldVoice.getState().hold;

const setHold = (hold: Hold) => {
  if (hold !== current()) useHoldVoice.setState({ hold });
};

export const holdToSpeakOffered = () => canUseSpeech() && currentPreferences().holdPlusToSpeak;

export function warmHoldToSpeak() {
  if (knownAccess !== null || !canUseSpeech()) return;
  void settled(() => speech.accessStatus(), "undetermined" as const).then((status) => {
    knownAccess ??= status;
  });
  watchOnce();
}

function watchOnce() {
  if (watching) return;
  watching = true;
  AppState.addEventListener("change", (state) => {
    if (state !== "active" && current().phase !== "asking") cancelHoldToSpeak();
  });
  useSearch.subscribe((state, before) => {
    if (before.open && !state.open && current().phase !== "idle") letGo();
  });
}

function clearTimers() {
  if (finishTimer) clearTimeout(finishTimer);
  if (readyTimer) clearTimeout(readyTimer);
  finishTimer = null;
  readyTimer = null;
}

function stopRecording() {
  session += 1;
  void settled(() => speech.stop(), undefined);
}

function letGo() {
  clearTimers();
  if (isRecording(current()) || current().phase === "finishing") stopRecording();
  setHold(HOLD_IDLE);
}

function fold() {
  letGo();
  haptics.tap();
  dismissSearch();
}

function apply(step: HoldStep) {
  const { outcome } = step;
  if (outcome.kind === "stay") {
    setHold(step.hold);
    return;
  }
  if (outcome.kind === "fold") {
    fold();
    return;
  }
  if (outcome.kind === "wait") {
    setHold(step.hold);
    void settled(() => speech.stop(), undefined);
    finishTimer = setTimeout(() => apply(settledHold(current())), FINISH_WAIT_MS);
    return;
  }
  letGo();
  haptics.confirm();
  if (outcome.kind === "go") submitSearch(outcome.url);
  else searchFor(outcome.query);
}

function onSpeech(event: SpeechEvent) {
  if (event.session !== session) return;
  if (event.type === "level") {
    if (isRecording(current())) useHoldVoice.setState((state) => ({ levels: pushLevel(state.levels, Math.min(1, Math.max(0, event.level))) }));
    return;
  }
  if (event.type === "text") {
    const next = transcribed(current(), event.text, event.isFinal);
    setHold(next);
    if (useSearch.getState().voice) typeSearch(event.text.trim());
    if (event.isFinal && next.phase === "finishing") {
      clearTimers();
      apply(settledHold(next));
    }
    return;
  }
  if (event.problem === "interrupted") {
    cancelHoldToSpeak();
    return;
  }
  const hold = current();
  if (hold.phase === "finishing") {
    clearTimers();
    apply(settledHold(hold));
    return;
  }
  if (event.problem && isRecording(hold) && !hold.transcript.trim()) {
    stopRecording();
    setHold({ ...hold, phase: "unavailable" });
  }
}

async function record() {
  subscription ??= speech.addListener(onSpeech);
  session += 1;
  const mine = session;
  useHoldVoice.setState({ levels: quiet() });
  const started = await settled(() => speech.start(mine, { onDeviceOnly: useTabs.getState().incognito }).then(() => true), false);
  if (started || mine !== session) return;
  const hold = current();
  if (isRecording(hold)) setHold({ ...hold, phase: "unavailable" });
}

async function ask() {
  const answer = await settled(() => speech.requestAccess(), "unavailable" as const);
  knownAccess = answer;
  const next = accessAnswered(current(), answer);
  setHold(next);
  if (next.phase === "ready") readyTimer = setTimeout(() => current().phase === "ready" && fold(), READY_SHOWN_MS);
}

let arming: { gone: boolean } | null = null;

const accessNow = async (): Promise<SpeechAccessStatus> => knownAccess ?? (knownAccess = await settled(() => speech.accessStatus(), "undetermined" as const));

export async function holdPlusArmed(x: number, y: number) {
  if (current().phase !== "idle" || arming || !holdToSpeakOffered()) return;
  watchOnce();
  const attempt = { gone: false };
  arming = attempt;
  const access = await accessNow();
  if (arming === attempt) arming = null;
  if (attempt.gone) return;
  haptics.press();
  listenInNextSearch();
  newTabFromPlus();
  const hold = armed(Date.now(), x, y, access);
  setHold(hold);
  if (hold.phase === "listening") void record();
  else if (hold.phase === "asking") void ask();
}

export function holdPlusMoved(x: number, y: number) {
  const before = current();
  const next = moved(before, x, y);
  if (next.phase !== before.phase) haptics.tick();
  setHold(next);
}

function abandonArming(): boolean {
  if (!arming) return false;
  arming.gone = true;
  arming = null;
  return true;
}

export function holdPlusLifted() {
  if (abandonArming()) return;
  apply(lifted(current(), Date.now()));
}

export function holdPlusInterrupted() {
  if (abandonArming()) return;
  if (current().phase === "asking") return;
  if (isRecording(current())) cancelHoldToSpeak();
}

export function cancelHoldToSpeak() {
  apply(cancelled(current()));
}

export function openSpeechSettingsFromHold() {
  void settled(() => openAppSettings(), undefined);
  fold();
}

export const useHoldPhase = () => useHoldVoice((state) => state.hold.phase);

export const useHoldTranscript = () => useHoldVoice((state) => state.hold.transcript);

export const useHoldLevels = () => useHoldVoice((state) => state.levels);

export const useHoldPlusToSpeak = () => usePreferences((preferences) => preferences.holdPlusToSpeak) && canUseSpeech();
