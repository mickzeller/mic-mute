# MicMute

A menu bar app that mutes the Mac's microphones with one hotkey, **⌃⌥M**, and only says "muted" when it has verified it.

## Build and run

```sh
./build.sh
open build/MicMute.app
```

Needs only the Xcode Command Line Tools. No dependencies.

## What it does

- **⌃⌥M** (or the menu) toggles mute on every input device, not just the default one.
- A HUD flashes on every state change, including over fullscreen apps.
- While muted, a watchdog re-mutes anything that gets unmuted behind its back and mutes mics that connect later (AirPods, USB). It reacts to CoreAudio notifications and also re-verifies once a second in case one is missed.

## What the colors mean

| Icon | Meaning |
| --- | --- |
| Plain mic | Live. |
| Red pill | Every real microphone has a mute switch covering all its channels, and each one was read back as on. |
| Orange pill | Mute was attempted but can't be vouched for. Open the menu to see which device. |

Orange shows up when a device has no mute switch (its input volume gets floored instead, which on some hardware is quiet rather than silent), has no software control at all, or when CoreAudio wouldn't return the full device list.

## Virtual devices

Virtual and aggregate inputs (Microsoft Teams Audio, Krisp, Loopback) show in the menu with a "Virtual" badge and are left alone. They have no microphone of their own, so anything they relay from a real mic is already silent, and they don't count toward red or orange. If you have one that brings in audio from somewhere other than this Mac's mics (a network audio device, say), this app does not mute it.

## Quitting

**Quit and Unmute** in the menu is the only exit that unmutes. If the app ends any other way while muted (crash, kill, logout), the mic stays muted with no indicator. Relaunch it and it picks the muted state back up.

## Why it's safe to run

| Property | How |
| --- | --- |
| Can't record audio | Muting is a CoreAudio device property; the app never opens an audio stream. It's signed with the hardened runtime and no audio-input entitlement, so macOS enforces this too. |
| Can't read keystrokes | The hotkey uses `RegisterEventHotKey`, which delivers only the registered combo. No Accessibility or Input Monitoring permission. |
| No network | Nothing in the code opens a connection. |

## Limits

- This is a software mute. It's meant for meeting privacy, not for stopping malware: anything running as you can flip the same switch. The watchdog flips it back, but that's a race, not a guarantee.
- Red means the device reports its mute switch as on. The app can't listen, so it can't confirm the driver actually delivers silence. Test a new mic once with a recording.
- The hardened runtime protects this signed build only. It isn't a sandbox.

## Handy

- `build/MicMute.app/Contents/MacOS/MicMute --status` lists input devices and how each gets muted. Read-only.
- The hotkey lives in `Sources/Config.swift`.
