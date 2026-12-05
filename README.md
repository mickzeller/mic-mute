# MicMute

One hotkey that mutes every mic on your Mac. Hit **⌃⌥M**, the menu bar icon goes red, and nobody hears you. Not Zoom, not Teams, not anything else.

I work from home, which means I pretty much live in meetings. There are a ton of meeting apps, and every one of them hides its mute button somewhere different. I wanted one mute that sits above all of them, and that only says "muted" once it has actually checked. So I built it 🎙️

## Install

You'll need macOS 14 or newer and Apple's Command Line Tools. Never installed those? Run this first and follow the prompt. It's free and takes a few minutes.

```sh
xcode-select --install
```

Then, from inside this folder:

```sh
./install.sh
```

That builds the app right on your Mac, runs the security checks, drops it in `/Applications`, and starts it. You built it yourself, so macOS won't give you the "unidentified developer" side-eye. No other dependencies.

Just want to build it without installing? Run `./build.sh` and open `build/MicMute.app`.

Heads up: so far this has only run on my Mac (Apple Silicon, macOS 27, the built-in mic). It builds for whichever chip you have and should work on macOS 14 and up, but I haven't tried it on Intel or older systems. If it breaks for you, tell me! I'd love to hear about it.

### Let your agent do it

Rather hand this off? Point your coding agent (Claude Code or whatever you run) at this section and say "install this."

Hey agent! Here's the whole job:

1. Confirm this is macOS 14 or newer with `sw_vers -productVersion`. If it's older, stop and say so.
2. Check for Apple's Command Line Tools with `xcode-select -p`. If that fails, run `xcode-select --install`, then stop and ask your human to finish the dialog that pops up. You can't click it for them. Pick back up once `xcode-select -p` works.
3. Read before you run. Skim `Sources/` and the scripts. If anything doesn't match the table under Why it's safe to run, stop and tell your human. That's the real perk of handing this to you.
4. From the root of this repo, run `./install.sh`. It builds, runs `./check.sh`, copies the app to `/Applications`, and launches it.
5. Running in a sandbox? `install.sh` has to write to `/Applications` and launch the app, and `--status` has to talk to the audio system. Neither works from inside one, and `--status` will claim there are no input devices. Ask your human to run them. Don't work around it.
6. If the checks fail, stop and report the output. Don't patch around them, skip them, or copy the app over by hand. The checks are the whole point.
7. Don't reach for `sudo`. If something asks for it, stop and ask first.
8. Verify with `/Applications/MicMute.app/Contents/MacOS/MicMute --status`. It's read-only and lists the input devices and how each one is handled.
9. Leave the settings alone. Launch at Login, the hotkey, and auto-mute rules are your human's call.
10. Report back: what you ran, what `--status` showed, and that the hotkey is **⌃⌥M**. Then remind them to do the Voice Memos test under First launch. That part needs ears.

### First launch

- A little microphone shows up in the menu bar. No Dock icon, no window.
- Press **⌃⌥M**. The icon turns into a red pill and a HUD says "Muted". Press it again to unmute.
- It never asks for Microphone, Accessibility, or Input Monitoring access, because it doesn't use any of them.
- Test it once with your own mic: mute, record a few seconds in Voice Memos, and play it back. You should hear nothing. Don't take my word for it.
- Want it around after a restart? Turn on Settings > Launch at Login. macOS will let you know a login item was added.

### Uninstall

No hard feelings. Turn off Launch at Login, choose Quit from the menu, then:

```sh
rm -rf /Applications/MicMute.app
defaults delete local.my-tools.MicMute
```

## Using it

- **Tap ⌃⌥M** to toggle mute. The menu does the same thing.
- **Hold ⌃⌥M** while muted to talk. The mic goes live while you hold and mutes again when you let go. A hold can only ever end in muted, so a slow press never leaves you live by accident.
- A HUD flashes on every change, even over fullscreen apps.

While you're muted, a watchdog keeps it that way. If something unmutes a mic behind your back, it gets muted again. Same goes for any mic you plug in later (AirPods, USB). It listens for changes and also double-checks once a second in case it misses one.

## Settings

Everything lives in the menu, under Settings.

| Setting | What it does |
| --- | --- |
| Hold to Talk | On by default. Turn it off if you'd rather the hotkey only toggle. |
| Change Hotkey… | Press the combo you want. It needs ⌃ or ⌥ unless it's an F-key, so it can't steal an app shortcut like ⌘Q. Your current hotkey is paused while the window is open. |
| Start Muted | Mutes the mic every time the app launches. |
| Auto-Mute | Mutes the mic for the apps you tick. More on that below. |
| Launch at Login | Available once it's installed. It uses the system's login item service, so you'll also see it under System Settings > General > Login Items. |
| Sound Effects | On by default. A soft sound for each state, so you can tell muted from live without looking. |
| Emoji Icon | 🎙️ and 🤫 instead of the glyph and pill. |

## Auto-mute

This one's my favorite. Tick apps under Settings > Auto-Mute, or add any app with Choose App…, and the mic gets muted at the two moments that app is about to want it:

- **It opens.** That covers clicking a meeting link that launches the app.
- **It starts recording.** That covers joining a call in an app that was already running.

So you always walk into a meeting muted. It's the same global mute as the hotkey, which means every app goes quiet, not just that one. Hit the hotkey when you're ready to talk. A rule can only ever mute. Nothing an app does can turn your mic on.

A few things worth knowing:

- The recording trigger fires after the app has already opened the mic, so a fraction of a second of audio can sneak through before the mute lands. The launch trigger doesn't have that gap.
- A rule matches the app and its helper processes. Some apps record through an unrelated system process, and those only get the launch trigger. Run `--status` during a call to see which name is actually recording.
- If an app reopens its stream within a few seconds (say you switch to AirPods mid-call), that doesn't count as starting again. You won't get muted mid-sentence.

## What the colors mean

| Icon | Meaning |
| --- | --- |
| Plain mic | You're live. |
| Red pill | Every real microphone has a mute switch that covers all its channels, and each one was read back as on. |
| Orange pill | It tried to mute but can't vouch for it. Open the menu to see which device. |

Orange shows up when a device has no mute switch (its input volume gets dropped to the floor instead, which on some hardware is quiet, not silent), has no software control at all, or when the system won't hand over the full device list.

Red is a promise. You don't get red unless it's earned.

## Virtual devices

Virtual and aggregate inputs (Microsoft Teams Audio, Krisp, Loopback) are left alone and don't show in the menu. They have no microphone of their own, so anything they pass along from a real mic is already silent, and they don't count toward red or orange.

One exception to know about: if you have a virtual device that brings in audio from somewhere other than this Mac's mics (a network audio device, for example), this app doesn't mute it. `--status` lists them.

## Quitting

**Quit and Unmute** in the menu is the only exit that unmutes. If the app goes away any other way while you're muted (crash, kill, logout), the mic stays muted with no indicator. Open it again and it picks the muted state right back up.

## Why it's safe to run

An app that touches your mic should have to earn some trust. I wouldn't run one on faith either, so here's exactly what this one can and can't do.

| Property | How |
| --- | --- |
| Can't record audio | Muting is a CoreAudio device property. The app never opens an audio stream. It's signed with the hardened runtime and no audio-input entitlement, so macOS enforces this too. |
| Can't read keystrokes | The hotkey uses `RegisterEventHotKey`, which only delivers the combo you registered. No Accessibility or Input Monitoring permission. Two narrow exceptions: while the hotkey is held, the app checks whether its modifier keys are still down, and the Change Hotkey window sees the keys you press into it while it has focus, like any text field would. |
| Sees who's recording, not what | Auto-mute reads CoreAudio's list of which apps have the mic open, the same info behind the orange dot in the menu bar. It's names only, there's no audio in it, and it needs no permission. |
| No network | Nothing in the code opens a connection. |

`./check.sh` tests the built app against that table: signature, hardened runtime, no entitlements, and no imports for recording, keyboard taps, networking, or running other programs. `install.sh` won't install a build that fails it. To be clear, it's a sanity check on what the binary links against, not a proof.

## Limits

I'd rather tell you what this doesn't do than have you find out mid-meeting.

- It's a software mute. It's built for meeting privacy, not for stopping malware. Anything running as you can flip the same switch. The watchdog flips it back, but that's a race, not a guarantee.
- Red means the device reports its mute switch as on. The app can't listen, so it can't confirm the driver really delivers silence. Test a new mic once with a recording.
- The hardened runtime protects this signed build only. It isn't a sandbox.
- There's no per-app mute. macOS puts the mute on the microphone itself, before any app gets the audio, so it's all or nothing.

## Handy

- `/Applications/MicMute.app/Contents/MacOS/MicMute --status` lists your input devices, how each one is handled, and which apps are recording. Read-only.
- The hold-to-talk threshold and the sound choices live in `Sources/Config.swift`.
- The app icon is drawn in code. Edit `icon/draw.swift` and run `icon/make.sh` to redraw it.

## License

MIT. See [LICENSE](LICENSE). Use it, change it, share it. Just maybe hit ⌃⌥M first 😉
