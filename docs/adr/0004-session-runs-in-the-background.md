---
status: accepted
---

# A Session keeps running in the background on audio, with a Live Activity that works without the app running

While **Sound** is on, a Session holds a `playback` audio session (the `audio` background mode) and keeps running with the screen locked. While **Sound** is off it does not: the app is suspended, the Session's clock is still a pure function of time, and the Live Activity counts down by itself. A Live Activity follows the Session in both cases. **Haptics** are attempted in the background only while Sound is on.

**Amended by [#251](https://github.com/siroroman/BreathApp/issues/251):** the voice is audio too. Wherever this record says "Sound is on" or "Sound off", read "Sound or Voice is on" and "both are off".

Decided in [#235](https://github.com/siroroman/BreathApp/issues/235). It reverses the foreground-only recommendation of the research note [`ios-26-session-constraints.md`](../product/research/ios-26-session-constraints.md) (sections 2 and 3), which assumed a Session with no sound. Sound exists since #211.

## Options

| Option | What keeps the Session alive | Verdict |
|---|---|---|
| Foreground only (the old rule) | Nothing: lock or Home pauses | The Session sound is useless with the phone in a pocket, which is how a breathing Session is often done |
| `audio` background mode only | The `playback` audio session, while audio plays | Alive only while there is audio. With Sound off a silent loop would be the only reason for the mode: App Review Guideline 2.5.4 risk |
| Live Activity with scheduled updates only | Nothing runs: ActivityKit updates need app code or a push, and neither runs while suspended | The Phase label would go stale; no sound |
| **Both** | Audio mode while Sound is on, Live Activity always | Chosen |

## Decisions

### Sound on: the app keeps running

- The Info.plist has `UIBackgroundModes` = `audio`. `AVSoundPlayer` already uses `.playback` with `.mixWithOthers`.
- When the scene leaves `.active`, `SoundPlayer.startKeepAlive()` plays a silent looping buffer under the audible cues, so the audio session stays active between two cues. The loop stops when the scene is `.active` again and at Pause, Stop and Done. The app then keeps its clock (the display link is silent while no frame is drawn, so a 250 ms timer ticks beside it), plays the cue of every Phase and updates the Live Activity at each Phase change.
- **App Review risk (Guideline 2.5.4).** The silent loop alone would be a background service used for a purpose it was not granted for. Here it carries a feature that is audible (the Phase cues, which the user chose by leaving Sound on), and it ends with the Session. It is only used while Sound is on. If review rejects it, the fallback is the Sound-off behaviour below for every Session, with the cues scheduled ahead on the audio clock only for the Phase that is playing. This needs a build on App Review to be confirmed; no document settles it in advance.

### Sound off: no background execution, the Live Activity carries the Session

- No audio, so no reason for the mode and no keep-alive. The app is suspended soon after it leaves the screen. This is not a bug: the Session position is a pure function of the time since its anchor (research note, section 5), so returning shows the right Phase and the end of a Session that ran out while away.
- The Live Activity shows the Exercise name, the time left and a progress bar with `Text(timerInterval:)` and `ProgressView(timerInterval:)`, which the system draws without the app. It cannot change the Phase label without code, so when the scene leaves `.active` with Sound off the app pushes one last update **without the Phase** and the activity says only that the Session is running. Its `staleDate` is the end of the Session, and a stale activity reads "Done".
- Nothing ends or announces the Session while the app is suspended. A local notification at the end is a possible follow-up and is not built here.
- A call is not detected without an audio session (nothing to interrupt), so with Sound off a call does not pause the Session. With Sound on, the interruption notification pauses it.

### Haptics in the background: played while the app runs, to be confirmed on a device

Core Haptics has no background mode and the research note (section 4) says the engine stops when the app is suspended. While Sound is on the app is not suspended (audio mode, above), so `SessionViewModel` keeps asking for each Phase's haptic and `CoreHapticsPlayer` starts the engine on every `play`. Whether the system lets the engine run for an app in the background on the audio mode is **not documented and not tested**: it needs a physical iPhone (Device QA #36). If it does not, the haptic is silently lost and the Session sound carries the Phase. With Sound off the app is suspended, so no haptic plays; nothing substitutes for it. `UIFeedbackGenerator` does not run in the background either. Coming back from a gap counts the Phases it crossed and plays no burst. The Haptics switch keeps its value.

### Pause, interruptions and the end

- Lock, Home and the app switcher **no longer pause**. `scenePhase != .active` only starts the keep-alive and the one last Live Activity update.
- A phone call or another audio interruption pauses the Session (`SoundPlayer.interruptions()`), and the Live Activity shows it as paused. Nothing resumes it by itself, as before.
- The Live Activity ends at Done or Stop. ActivityKit does not end an activity when the app is killed, so the app ends every activity of an earlier run at launch, and the `staleDate` marks an activity that nobody updated.
- The idle timer is cleared when the Session ends, as before.
- The Live Activity has Pause (Resume) and Finish buttons, `LiveActivityIntent`s that run in the app process (`SessionRemote`). Resuming while the scene is away starts the keep-alive again.

## Consequences

- A new target, `BreathnestLiveActivity` (a widget extension), and `NSSupportsLiveActivities` in the app. Its attributes type is shared by file between the two targets; the state it carries, `SessionActivityState`, is in the Kit and tested there.
- Live Activities, the audio session in the background and Core Haptics need a physical iPhone: the Simulator does not show Live Activities on the Lock Screen reliably and has no Core Haptics. The cases go to Device QA #36.
- The research note keeps its findings (they are still true) and links here for the decision.
