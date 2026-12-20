#!/usr/bin/env bash
# Collects what a Titan 2 (non-Elite) port of TitanKeys needs to know, over adb. Read-only: it changes no setting.
# Run it on the Titan 2, and once on a Titan 2 Elite for comparison:  bash tools/titan2-probe.sh > probe-$(date +%s).txt
# While "getevent" runs at the end, swipe across the keys: Q to P on the top row, then A to L, Z to M, then corner to corner.
set -uo pipefail
a() { adb shell "$@" 2>&1; }
section() { printf '\n===== %s =====\n' "$1"; }

section "Identity (lib/front.ts and Touchpad.kt gate on Build.DEVICE == Titan_2)"
for p in ro.product.device ro.product.model ro.product.name ro.product.board ro.build.fingerprint ro.build.display.id \
         ro.build.version.release ro.build.version.sdk; do echo "$p=$(a getprop $p)"; done

section "Unihertz (agui) properties: touchpad, keys, scroll assistant"
a getprop | grep -iE 'agui|touchpad|scroll|symkey|fnkey|smart_|keyboard|sliding|subscreen|sub_screen'

section "Displays: main and rear (FixedScale, Corners, StripFit, Touchpad firmwareOffset)"
a wm size; a wm density
a dumpsys display | grep -E 'mDisplayId|uniqueId|DisplayDeviceInfo|mBaseDisplayInfo|roundedCorners|physicalWidth|physicalHeight|type ' | head -40

section "Input devices: names, sources, motion ranges (Touchpad.DEVICE = touchPad, Keys = TitanKey)"
a dumpsys input | sed -n '/Input Reader State/,/Input Dispatcher State/p' | grep -E 'Device [0-9]+:|Name:|Sources:|KeyboardType|KeyLayoutFile|KeyCharacterMapFile|Raw Touch Axes|X:|Y:|Pressure:|TouchMajor|Size:|Orientation|SurfaceWidth|SurfaceHeight|PhysicalWidth|PhysicalHeight|DeviceMode|Calibration|Associated' | head -150
a getevent -lp

section "Key layout and character map files"
for f in $(a dumpsys input | grep -oE '/[^ ]+\.(kl|kcm)' | sort -u); do echo "--- $f"; a cat "$f"; done

section "Vendor settings (PhoneChecks.kt, PhoneSetup.kt)"
a settings list system | grep -iE 'programmable|sym|fn_|func|shortcut|touchpad|scroll|slid|gesture|key'
a settings list secure | grep -iE 'show_ime_with_hard_keyboard|default_input_method|enabled_input_methods'
a pm list packages | grep -iE 'agui|unihertz'
for pkg in com.agui.settings com.agui.shortcutsettings; do
  echo "--- activities in $pkg"; a dumpsys package "$pkg" | grep -oE "$pkg/[A-Za-z0-9_.]+" | sort -u; done

section "Raw events: swipe the keys now (20 s), then press Shift, Alt, Sym, Fn, Back, Recent, Space, Enter, Del once each"
timeout 25 adb shell getevent -lt 2>&1 | head -4000
