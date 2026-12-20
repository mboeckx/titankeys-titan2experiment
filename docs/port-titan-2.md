# Porting TitanKeys to the Unihertz Titan 2 (non-Elite)

Status: analysis only. No code is changed yet. Based on `jasonlok000/titankeys` at `d5151307` (3.0.6, 2026-12-19).

The upstream CONTRIBUTING asks for a port to be done **inside TitanKeys as a device profile**, after an approved issue, with the
Titan 2 Elite's behaviour unchanged. A separate fork is meant for a different direction. Plan for a profile either way: it keeps
the work mergeable.

## The two phones

| | Titan 2 Elite (current target) | Titan 2 (port target) |
|---|---|---|
| Main screen | 4.03" AMOLED, 1080 × 1200 | 4.5" LCD, 1440 × 1440, plus a rear sub-screen |
| Keyboard | 4 rows: 3 letter rows, then `⇧ ○ ◁ Space ▦ fn ⇧`; Alt and Sym on the Z row (`Layout.kt`) | Unihertz describes a separate row of special keys (Shift, Sym, Back, Recent, Fn, Alt). Exact positions not yet confirmed |
| Touch keyboard | Capacitive, reported as input device `touchPad` | Capacitive gestures. Device name and ranges unknown |

## What has to change

### 1. Device detection (blocking)

- `lib/front.ts` `isTitan2Elite` = `ro.agui.touchpad_function == "yes"` and `Build.DEVICE == "Titan_2"`.
- `Touchpad.kt` `firmwareOffset` / `firmwareScales` gate on `Build.DEVICE == "Titan_2"`.
- `PhoneChecks.kt`, `PhoneSetup.kt`, `TypingSettings.java` gate on `ro.agui.*` properties.

If the Titan 2 also reports `Titan_2`, which the existing `1440 -> 360f` branch in `firmwareOffset` hints at, it is
already treated as an Elite, and the profile has to be chosen by `Build.MODEL` or the physical display size instead. If it reports
something else, every gate above falls through to "other phone" and the touchpad is ignored. Either way, add one
`DeviceProfile` (Kotlin, mirrored into the `device` state for `lib/front.ts`) and route every check through it.

### 2. Touchpad (`Touchpad.kt`)

- `DEVICE = "touchPad"`: input device name.
- Fallback ranges `X 0..1079`, `Y 0..748.75`, used when the device reports no motion range.
- `RAW_HEIGHT = 600` and the scale formula `(height - height/3 - 50) / 600`, reverse-engineered from the Elite's
  `libinputreader`. They must be re-derived for a 1440-tall portrait display.
- Sliding Mode 1 offset table: `1200 -> 240`, `1440 -> 360`. The 1440 value is unverified.
- The touch surface covers 4 rows of 10 columns (`Layout.kt` docs). If the Titan 2's sensor covers a different area, for example
  no special row or an extra row, the 0..1 mapping changes.

### 3. Key layout and geometry

- `Layout.kt`: `rows`, `bottomWidths`, `keyForCode`, `panelLetters` (Q, A and P are excluded because the Elite's sensor reads the
  edges badly), `restingKeyAt`, `LAST_COLUMN_FROM_LEFT`, `P_TO_BOTTOM`, `BOTTOM_ROW_MOVE`.
- `KeyGeometry.kt`: square keys with no gap and 10.5 px between rows on a 1076 px screen.
- `GuideKeyboardView.kt` and `GuideSteps.kt`: the guide's drawing of the keyboard, and steps that name key positions (`ALT_SYMBOL` is in A's corner).
- `Keys.kt`: reads the character map from an input device named `TitanKey`. Falls back to the virtual map, which gets printed symbols wrong.
- `autocorrect/KeyNeighbours.kt`, `NoisyChannel.kt`: letter adjacency. This is the same if the letter rows are the same QWERTY stagger. Check it.
- `BackPush.kt`, `ExactKeys.kt`, `TakenKeys.kt`, `KeyCheck.kt`, `Modifiers.kt`: Back, Recent, Sym and Fn key-code handling.

### 4. Calibration and swipe models

- `android/assets/calibration/titan-2-saved.profile` and `engine/Calibration.java` load one built-in profile. A Titan 2 profile
  should be chosen by `DeviceProfile`.
- Swipe engine 2.0 models were fine-tuned on Elite recordings. The Titan 2 needs its own recordings (TitanKeys Debug's recorder, `android/debug/recorder`, built by `tools/debug.sh`). Without them, expect worse swipe accuracy, not failure.
- `CursorGesture.kt` thresholds come from Elite recordings.

### 5. Screen-size assumptions

- `FixedScale.kt`: `WIDTH_DP = 688.6`, from 1076 px ÷ 1.5625. On 1440 px every TitanKeys dp grows by about 1.34×. This is
  probably fine, since it scales by width, but check the bar height and guide on screen.
- `StripFit.kt`: `BORDER_DP = 22`, the Elite's bezel measured with a ruler. `EDGE_DP` and the 4 px corner margin are also Elite values.
- `Corners.kt`: expects a 100 px corner radius. The Titan 2's LCD reports its own radius, which may be 0.
- `ScreenRecording.kt`: the target video size.
- Rear sub-screen: make sure the IME never attaches to it, or decide that it should.

### 6. Vendor settings (`PhoneChecks.kt`, `PhoneSetup.kt`)

These were read on an Elite, so each has to be confirmed on a Titan 2:

- Properties `ro.agui.touchpad_function`, `ro.agui.symkey_fnkey_default`, `persist.sys.agui_smart_{sym,fn}_key`,
  `persist.sys.touchpad_forcescroll`, `persist.sys.scroll_assistant`.
- Settings.System `{sym,fn}_programmable_key_enable` and `_function`.
- Activities `com.agui.settings/.touchpad.ScrollAssistantActivity` and the `com.agui.shortcutsettings` entry.
- The Android 17 "Use on-screen keyboard" workaround (`GuideSteps.kt`, `PhoneSetup.onScreenKeyboardApplies`) is tied to
  Elite firmware V02.00.09.

### 7. Text and branding

"Built for Titan 2 Elite" in `GuideSteps.kt` and `GuideFinale.kt`, plus the README, site, Play listing and `Accent.kt` (the Elite's orange). These are cosmetic and can follow the profile.

## Debug info needed (none of it can be derived from the code)

Run `tools/titan2-probe.sh` on a Titan 2, and once on an Elite as the baseline. It is read-only. It collects:

1. **Identity**: `ro.product.device` / `model` / `name`, and firmware build. This decides the detection strategy (section 1).
2. **`ro.agui.*` / `persist.sys.*` properties**: whether the touchpad, Sym/Fn and scroll-assistant gates pass.
3. **Input devices**: the touchpad's name, sources, raw axis ranges, and `SurfaceWidth`/`Height`. Also the keyboard device's
   name and `.kl` / `.kcm` files, for `Keys.kt` and the printed alt symbols.
4. **Displays**: physical size, density and rounded corners for the main and rear displays.
5. **Raw `getevent` swipes** across each row and corner to corner, and one press of every special key. This gives the
   touchpad's coverage of the key face, which edges read badly, and the key codes of Back, Recent, Sym, Fn and Alt.
6. **Vendor settings** keys and the agui settings activities.

Then, in TitanKeys Debug on the Titan 2:

7. **Sliding Mode 1 offset and landscape scale**: RawLog (`RawLog.kt`) samples with Sliding Mode 1 on and off, before and
   after a rotation. This verifies or re-derives the `360` offset and the `RAW_HEIGHT` scale formula.
8. **Calibration**: run the calibration screen and save a Titan 2 profile.
9. **Swipe recordings** with the debug recorder, for the model fine-tune and to measure accuracy with the Elite model first.
10. **A photo of the keyboard** with a ruler, or the exact key pitch and row spacing, for `KeyGeometry` and the guide's drawing.

## Suggested order

1. Probe (items 1 to 6). Decide detection and write a `DeviceProfile` with the Elite values as they are now.
2. Touchpad mapping and layout for the Titan 2 profile. Get pressing and swiping working with the Elite model.
3. Calibration profile, then guide drawing and screen fit.
4. Recordings, then a model fine-tune.
