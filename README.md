# SlotClip

SlotClip is a lightweight macOS menu bar utility that adds four deterministic text slots on top of the normal clipboard.

It is built for one specific workflow: keep a few pieces of text ready, copy into a chosen slot without losing your current clipboard, and paste from a chosen slot on demand.

## What It Does

- Adds 4 text slots that live independently from the normal macOS clipboard
- Copies selected text into a specific slot while restoring the original clipboard afterward
- Pastes directly from any slot with a dedicated shortcut
- Shows a minimal menu bar UI, HUD feedback, and a guided setup flow
- Runs as a native macOS menu bar app with no Dock icon

## Default Shortcuts

Direct slot actions:

- Copy to Slot 1-4: `Command + Control + 1-4`
- Paste from Slot 1-4: `Command + Option + 1-4`

Quick chooser:

- Open quick chooser: `Command + Shift + Space`
- Then press `C` to copy into a slot
- Or press `V` to paste from a slot
- Choose with arrow keys + `Enter`, or press `1-4` directly

## Requirements

- macOS Ventura or newer
- Accessibility permission enabled for SlotClip

## Install on macOS

### Option 1: Use a prepared app build

1. Download `SlotClip.app` or `SlotClip.zip`.
2. Move `SlotClip.app` into `/Applications`.
3. Open the app.
4. If macOS blocks it, use:
   - `System Settings > Privacy & Security`
   - then click `Open Anyway`
5. Grant Accessibility access when prompted.
6. Use the built-in setup window to verify the app is ready.

Important:

- This project is currently distributed without Apple notarization.
- On another Mac, the first launch may require the manual `Open Anyway` confirmation.

### Option 2: Build locally in Xcode

1. Open `SlotClip.xcodeproj` in Xcode.
2. Select the `SlotClip` scheme.
3. Build or run the app.
4. Move the resulting `SlotClip.app` into `/Applications` if needed.
5. Grant Accessibility access in System Settings.

## How It Works

When you copy into a slot, SlotClip does this:

1. Saves the current system clipboard
2. Sends a normal `Command + C` to the frontmost app
3. Reads the copied plain text
4. Stores it in the chosen slot
5. Restores the original clipboard

That means your normal clipboard stays intact while the slot is updated.

When you paste from a slot, SlotClip:

1. Writes the slot text to the clipboard
2. Sends `Command + V`

## Project Structure

- `SlotClip/`: application source
- `SlotClipTests/`: unit tests
- `scripts/package_local_release.sh`: local packaging helper for a signed app bundle

## Development

Run the test suite:

```sh
xcodebuild test -project SlotClip.xcodeproj -scheme SlotClip -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

Create a local release build:

```sh
./scripts/package_local_release.sh
```

## Notes

- SlotClip stores plain text only in the current version.
- Slots are kept in memory for the current session.
- The app does not send network traffic and does not keep clipboard history.
