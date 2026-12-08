import { requireOptionalNativeModule } from "expo-modules-core";
import type { Subscription } from "./pageTypes";

export type SpeechAccess = "granted" | "denied" | "unavailable";

export type SpeechAccessStatus = SpeechAccess | "undetermined";

export type SpeechStart = { onDeviceOnly?: boolean };

export type SpeechProblem = "language" | "service" | "interrupted";

export type SpeechEvent =
  | { type: "text"; session: number; text: string; isFinal: boolean }
  | { type: "level"; session: number; level: number }
  | { type: "failure"; session: number; problem: SpeechProblem | null };

type SpeechNative = {
  isAvailable(): Promise<boolean>;
  requestAccess(): Promise<SpeechAccess>;
  accessStatus?(): Promise<SpeechAccessStatus>;
  start(session: number, options?: SpeechStart): Promise<void>;
  stop(): Promise<void>;
  addListener(eventName: "onSpeech", listener: (event: SpeechEvent) => void): Subscription;
};

const native = requireOptionalNativeModule<SpeechNative>("ArdiaPhoneSpeech");

export const canUseSpeech = () => native !== null;

export const speech = {
  isAvailable: async (): Promise<boolean> => (native ? native.isAvailable() : false),
  requestAccess: async (): Promise<SpeechAccess> => (native ? native.requestAccess() : "unavailable"),
  accessStatus: async (): Promise<SpeechAccessStatus> => {
    if (!native) return "unavailable";
    return native.accessStatus ? native.accessStatus() : "undetermined";
  },
  start: async (session: number, options: SpeechStart = {}): Promise<void> => {
    if (!native) throw new Error("speech is unavailable");
    await native.start(session, options);
  },
  stop: async (): Promise<void> => {
    await native?.stop();
  },
  addListener: (listener: (event: SpeechEvent) => void): Subscription => (native ? native.addListener("onSpeech", listener) : { remove() {} }),
};
