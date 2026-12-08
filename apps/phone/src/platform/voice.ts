import { Linking } from "react-native";

export { canUseSpeech, speech, type SpeechAccess, type SpeechAccessStatus, type SpeechEvent, type SpeechProblem } from "@ardia/phone-native";

export const openAppSettings = () => Linking.openSettings();
