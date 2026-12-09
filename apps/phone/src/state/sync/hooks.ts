import { useMemo } from "react";
import { lookForApp, type PresetSpec, type ProfileLook } from "../../lib/profileLook";
import { usePreferences } from "../settings/store";
import { useCustomTheme } from "../settings/themeDraft";
import { useShallow } from "zustand/react/shallow";
import { liveTab } from "../tabs/tabIndex";
import { useTabs } from "../tabs/store";
import type { SyncedDevice } from "../../platform/sync";
import { isSyncableUrl } from "../tabs/tabModels";
import { isPinnedOnMac, pinsOnTheirWay, spacesByName } from "./spaces";
import { useSync, type SyncedProfile } from "./store";
import { isSyncConnected, launchSpace, sendReceivers } from "./syncRules";

export const useSyncStatus = () => useSync((s) => s.status);

export const useSyncView = () => useSync((s) => s.view);

export const useMoveSpaces = () => useSync((s) => spacesByName(s.view.profiles));

export const useSyncAvailable = () => useSync((s) => s.available);

export const useSyncEnabled = () => useSync((s) => s.status.isEnabled);

export const useSyncConnected = () => useSync((s) => isSyncConnected(s.status));

export function useSelectedProfile() {
  return useSync((s) => launchSpace(s.view, s.status, s.pickedProfileId));
}

export function useLookOf(profile: SyncedProfile | null, presets: readonly PresetSpec[], fallback: string): ProfileLook {
  const choice = usePreferences((p) => p.colorChoice);
  const custom = useCustomTheme();
  const enabled = useSyncEnabled();
  return useMemo(() => lookForApp(choice, enabled, profile, presets, fallback, custom), [choice, enabled, profile, presets, fallback, custom]);
}

export function useLook(presets: readonly PresetSpec[], fallback: string): ProfileLook {
  const choice = usePreferences((p) => p.colorChoice);
  const custom = useCustomTheme();
  const enabled = useSyncEnabled();
  const shown = useSync((s) => launchSpace(s.view, s.status, s.pickedProfileId) !== null);
  const color = useSync((s) => launchSpace(s.view, s.status, s.pickedProfileId)?.color ?? null);
  const theme = useSync((s) => launchSpace(s.view, s.status, s.pickedProfileId)?.theme ?? null);
  return useMemo(() => lookForApp(choice, enabled, shown ? { color, theme } : null, presets, fallback, custom), [choice, enabled, shown, color, theme, presets, fallback, custom]);
}

const NO_DEVICES: SyncedDevice[] = [];

export function useSendTargets(tabId: string): SyncedDevice[] {
  const sendable = useTabs((s) => {
    const tab = liveTab(s, tabId);
    return Boolean(tab && !tab.isPrivate && isSyncableUrl(tab.url));
  });
  const profile = useTabs((s) => liveTab(s, tabId)?.profileSyncId ?? null);
  return useSync(
    useShallow((s) => {
      if (!sendable || !s.status.isEnabled) return NO_DEVICES;
      return sendReceivers(s.view, profile ?? launchSpace(s.view, s.status, s.pickedProfileId)?.syncId ?? null);
    }),
  );
}

export function useIsPinned(tabId: string) {
  const url = useTabs((s) => liveTab(s, tabId)?.url ?? null);
  return useSync((s) => url !== null && isPinnedOnMac(launchSpace(s.view, s.status, s.pickedProfileId), url, pinsOnTheirWay(s.view, s.pinsOnTheirWay)));
}
