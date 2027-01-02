# Notebook design

Shared look of the Mac, iPhone and Android apps: paper, a red margin line, handwritten
labels and outlines that are slightly uneven.

## Palette

| Role | Light | Dark |
| --- | --- | --- |
| Paper | `FBF7EC` | `24262B` |
| Ruled lines | `C9DCEB` | `3A3F47` |
| Margin line | `E58B8B` | `8A4B4B` |
| Ink | `2B3A55` | `F1EDE0` |
| Soft ink (secondary text) | `55617A` | `B4B2A8` |
| Marker (selection, main buttons) | `FFE27A` | `4F431A` |
| Pen (accent) | `2F5FA8` | `9CC3FF` |
| Red pen (delete, errors) | `B3362B` | `FF9A8C` |

The values are repeated in `apps/macos/Sources/RememberThisDesign/NotebookTheme.swift`
(Mac and iPhone) and `apps/android/app/src/main/java/app/rememberthis/android/NotebookTheme.kt`;
change all three together. Text must keep a contrast of at least 4.5:1 on both
paper and marker. The Android test `NotebookTest` checks this.

## Rules

- Copied text uses the system font, so that `l`, `I` and `1` stay distinct.
- Selection is never shown by color alone.
- The QR code stays black on white with a clear border, in dark mode too.
- Outlines take their seed from the item's ID, so they do not change on redraw.

## Files

- `res/font/`: Patrick Hand (labels) and Caveat Bold (titles). Android uses `res/`
  as a resource folder; the Mac build and the Xcode project copy the fonts into
  their bundles.
- `licenses/`: the SIL Open Font License of each font.
