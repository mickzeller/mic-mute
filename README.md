# MicMute

A menu bar app that mutes the Mac's microphones with one hotkey, **⌃⌥M**, and only says "muted" when it has verified it.

## Install

```sh
./install.sh
```

That builds the app, runs the security checks, copies it to `/Applications`, removes the build copy, and starts it. Needs only the Xcode Command Line Tools. No dependencies.

To build without installing, run `./build.sh` and open `build/MicMute.app`.

## Using it

- **Tap ⌃⌥M** to toggle mute. The menu does the same.
- **Hold ⌃⌥M** while muted to talk. The mic goes live while you hold and re-mutes when you let go. A hold can only ever end in muted, so a slow press never leaves you live by accident.
- A HUD flashes on every state change, including over fullscreen apps.

## Settings

All in the menu, under Settings.

| Setting | What it does |
| --- | --- |
| Hold to Talk | On by default. Turn it off if you'd rather the hotkey only toggle. |
| Change Hotkey… | Press the combo you want. It needs ⌃ or ⌥ unless it's an F-key, so it can't take over an app shortcut like ⌘Q. The current hotkey is paused while the window is open. |
| Start Muted | Mutes the mic every time the app launches. |
| Auto-Mute | Mutes the mic for the apps you tick. See below. |
| Launch at Login | Available once installed. Uses the system's login item service, so it's also listed under System Settings > General > Login Items. |
| Sound Effects | On by default. A soft system sound per state, so you can tell muted from live without looking. |
| Emoji Icon | 🎙️ and 🤫 in place of the glyph and pill. |

## Auto-mute

Tick apps under Settings > Auto-Mute, or add any app with Choose App…, and the mic gets muted at the two moments one of them is about to want it:

- **It opens.** Covers clicking a meeting link that launches the app.
- **It starts recording.** Covers joining a call in an app that was already running.

This is the same global mute as the hotkey, so every app goes quiet, not just that one. Unmute with the hotkey when you want to talk. A rule can only ever mute; nothing an app does turns the mic on.

Worth knowing:

- The recording trigger fires after the app has opened the mic, so a fraction of a second of audio can get through before the mute lands. The launch trigger has no such gap.
- A rule matches the app and its helper processes. An app that records through an unrelated system process only gets the launch trigger. Run `--status` during a call to see which name is recording.
- An app that reopens its stream within a few seconds (switching to AirPods mid-call) doesn't count as starting again, so it won't re-mute you mid-sentence.

## Under the hood

- While muted, a watchdog re-mutes anything that gets unmuted behind its back and mutes mics that connect later (AirPods, USB). It reacts to CoreAudio notifications and also re-verifies once a second in case one is missed.

## What the colors mean

| Icon | Meaning |
| --- | --- |
| Plain mic | Live. |
| Red pill | Every real microphone has a mute switch covering all its channels, and each one was read back as on. |
| Orange pill | Mute was attempted but can't be vouched for. Open the menu to see which device. |

Orange shows up when a device has no mute switch (its input volume gets floored instead, which on some hardware is quiet rather than silent), has no software control at all, or when CoreAudio wouldn't return the full device list.

## Virtual devices

Virtual and aggregate inputs (Microsoft Teams Audio, Krisp, Loopback) are left alone and not shown in the menu. They have no microphone of their own, so anything they relay from a real mic is already silent, and they don't count toward red or orange. If you have one that brings in audio from somewhere other than this Mac's mics (a network audio device, say), this app does not mute it. `--status` lists them.

## Quitting

**Quit and Unmute** in the menu is the only exit that unmutes. If the app ends any other way while muted (crash, kill, logout), the mic stays muted with no indicator. Relaunch it and it picks the muted state back up.

## Why it's safe to run

| Property | How |
| --- | --- |
| Can't record audio | Muting is a CoreAudio device property; the app never opens an audio stream. It's signed with the hardened runtime and no audio-input entitlement, so macOS enforces this too. |
| Can't read keystrokes | The hotkey uses `RegisterEventHotKey`, which delivers only the registered combo. No Accessibility or Input Monitoring permission. Two narrow exceptions: while the hotkey is held, the app polls whether its modifier keys are still down, and the Change Hotkey window sees the keys you press into it while it has focus, like any text field. |
| Sees who's recording, not what | Auto-mute reads CoreAudio's list of which apps have the mic open, the same information behind the orange dot in the menu bar. It's names only, with no audio in it, and it needs no permission. |
| No network | Nothing in the code opens a connection. |

`./check.sh` tests the built app against this table: signature, hardened runtime, no entitlements, and no imports for recording, keyboard taps, networking, or running other programs. `install.sh` won't install a build that fails it. It's a sanity check on what the binary links against, not a proof.

## Limits

- This is a software mute. It's meant for meeting privacy, not for stopping malware: anything running as you can flip the same switch. The watchdog flips it back, but that's a race, not a guarantee.
- Red means the device reports its mute switch as on. The app can't listen, so it can't confirm the driver actually delivers silence. Test a new mic once with a recording.
- The hardened runtime protects this signed build only. It isn't a sandbox.

## Handy

- `/Applications/MicMute.app/Contents/MacOS/MicMute --status` lists input devices, how each is handled, and which apps are recording. Read-only.
- The hold-to-talk threshold and the sound choices live in `Sources/Config.swift`.
- The app icon is drawn in code. Edit `icon/draw.swift` and run `icon/make.sh` to redraw it.