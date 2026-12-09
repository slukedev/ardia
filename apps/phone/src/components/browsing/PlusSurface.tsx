import { useState, type ComponentProps } from "react";
import { lookGlassTint, plusGlassTint } from "../../lib/profileLook";
import { SystemGlass, systemGlassIsNative } from "../../platform/systemGlass";
import { ChromeSurface, SurfaceInkProvider, useProfileLook, usesGlass, useTheme } from "../ui";
import { useSolidChrome } from "../ui/LookViews";
import { inkOnGlass } from "./barGlassRules";

export const plusUsesSystemGlass = (systemGlass: boolean, glass: boolean, solid: boolean) => systemGlass && glass && !solid;

export function usePlusSystemGlass() {
  return plusUsesSystemGlass(systemGlassIsNative(), usesGlass(), useSolidChrome());
}

export type PlusSurfaceProps = ComponentProps<typeof ChromeSurface> & { tint?: string | null };

export function PlusSurface({ tint, ...props }: PlusSurfaceProps) {
  const theme = useTheme();
  const look = useProfileLook();
  const [glassDark, setGlassDark] = useState<boolean | null>(null);
  const incognito = props.incognito ?? false;
  if (!usePlusSystemGlass()) return <ChromeSurface {...props} glassTint={tint === null ? null : undefined} />;
  return (
    <SystemGlass
      testID={props.testID}
      collapsable={false}
      style={props.style}
      interactive
      incognito={incognito}
      tint={plusGlassTint(incognito, tint, lookGlassTint(look))}
      shown={props.shown ?? true}
      shownMs={props.shownMs ?? 0}
      onInkChange={(event) => setGlassDark(event.nativeEvent.dark)}
    >
      <SurfaceInkProvider dark={inkOnGlass(incognito, glassDark, theme.dark)}>{props.children}</SurfaceInkProvider>
    </SystemGlass>
  );
}
