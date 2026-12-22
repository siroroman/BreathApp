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
- When the scene leaves `.active`, `SoundPlayer.startKeepAlive()` plays a silent looping buffer under the audible cues, so the audio session stays active between two cues. The loop stops when the scene is `.active` again and at Pause, Stop and Done. The app then keeps its clock (the display link is silent while no frame is drawn, so a 250 ms timer ticks beside it) and plays the cue of every Phase.
- **App Review risk (Guideline 2.5.4).** The silent loop alone would be a background service used for a purpose it was not granted for. Here it carries a feature that is audible (the Phase cues, which the user chose by leaving Sound on), and it ends with the Session. It is only used while Sound is on. If review rejects it, the fallback is the Sound-off behaviour below for every Session, with the cues scheduled ahead on the audio clock only for the Phase that is playing. This needs a build on App Review to be confirmed; no document settles it in advance.

- **The activity shows no Phase (#255).** On a phone it stopped taking updates a few seconds after the screen went off, so a Phase shown there went stale; developer forum reports say iOS drops `update()` from an app playing audio in the background. It shows the Exercise name, the countdown, the bar and the buttons, and is updated only at Pause, Resume and the end; the sound and the voice carry the Phase. Where this record says the activity follows Phase changes, this replaces it.
- **Off screen iOS forbids the updates (#255).** The system log of a locked iPhone says `Process is only playing background media so is forbidden to update activity`. An update is accepted while the app does more than play audio, as in the press of a button of the activity. Sending the completed state a few seconds after the audio stopped, under a background task, was forbidden the same way. Asking for a new activity off screen fails too (`visibility`).
- **A Session that completes off screen ends its activity (#255).** iOS does not forbid `end`: ending with the completed state and the `.default` dismissal policy leaves the card on the Lock Screen with Done and Start again (checked on a locked iPhone). Done dismisses it. Start again dismisses it and asks for a new activity, which iOS allows during the press of a button. An ended activity leaves the Dynamic Island, and the system removes it from the Lock Screen after up to 4 hours. A Session that completes while the app is on screen updates the activity as before.
- **Where nothing runs at the end** (Sound and Voice off) the card turns only through `staleDate`, which is the end of the Session. iOS marked an activity stale no sooner than 2 minutes after the last accepted update (observed, not documented), so a shorter Session shows Done and Start again up to about 2 minutes late.
- A dimmed Always-On display shows the seconds of the system timer as `--`. Sending the time every second was tried and stuck partway through a Session.

### Sound off: no background execution, the Live Activity carries the Session

- No audio, so no reason for the mode and no keep-alive. The app is suspended soon after it leaves the screen. This is not a bug: the Session position is a pure function of the time since its anchor (research note, section 5), so returning shows the right Phase and the end of a Session that ran out while away.
- The Live Activity shows the Exercise name, the time left and a progress bar with `Text(timerInterval:)` and `ProgressView(timerInterval:)`, which the system draws without the app. It cannot change the Phase label without code, so its `staleDate` is the end of the Session, and a stale activity reads "Done" and offers Start again.
- Nothing ends or announces the Session while the app is suspended. A local notification at the end is a possible follow-up and is not built here.
- A call is not detected without an audio session (nothing to interrupt), so with Sound off a call does not pause the Session. With Sound on, the interruption notification pauses it.

### Haptics in the background: one vibration at each Phase start

Changed by [#255](https://github.com/siroroman/BreathApp/issues/255): on a phone Core Haptics stopped as soon as the app left the screen. While the scene is not `.active` and Sound or Voice is on, a Phase start asks for one plain system vibration (`HapticPlayer.pulse()`, `kSystemSoundID_Vibrate`) instead of the Haptic plan, so the shape of the Phase (ramps, hold ticks) is lost until the app is back. On a physical iPhone the vibration is felt, but it is short: it has none of the length, strength or sharpness of the Haptic plan. A Core Haptics engine tied to the app's audio session (`CHHapticEngine(audioSession:)`) was tried as well: its plays returned no error off screen, and the vibrations were still not the same as in the app. No public API was found that plays the plan off screen. With Sound and Voice off the app is suspended, so nothing plays. Coming back from a gap counts the Phases it crossed and plays no burst. The Haptics switch keeps its value and covers both.

### Pause, interruptions and the end

- Lock, Home and the app switcher **no longer pause**. `scenePhase != .active` only starts the keep-alive.
- A phone call or another audio interruption pauses the Session (`SoundPlayer.interruptions()`), and the Live Activity shows it as paused. Off screen iOS may refuse that update (inferred from the limit above, not reproduced); the card then offers Start again and Done, and either press sends the paused card again. Nothing resumes it by itself, as before.
- The Live Activity is dismissed at Stop, or at Done. A Session that completes keeps its card, with a **Start again** button that runs the same Session and a **Done** button that dismisses the card and closes the Session screen (#255). ActivityKit does not end an activity when the app is killed, so the app ends every activity of an earlier run at launch, and the `staleDate` marks an activity that nobody updated.
- The idle timer is cleared when the Session ends, as before.
- The Live Activity has Pause (Resume), Finish, Start again and Done buttons, `LiveActivityIntent`s that run in the app process (`SessionRemote`). Resuming or starting again while the scene is away starts the keep-alive again.
- The buttons are also `AudioPlaybackIntent`s with `authenticationPolicy` `.alwaysAllowed`, so that they work on a locked phone. It still does: on a physical iPhone the buttons act only after an unlock, and Apple documents that buttons on a locked device are inactive until the person authenticates ([adding interactivity](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)).
- **Limit.** Start again needs the Session still in memory. If the system has ended the app meanwhile, the press launches it, the launch ends the leftover activity and no Session starts.

## Consequences

- A new target, `BreathnestLiveActivity` (a widget extension), and `NSSupportsLiveActivities` in the app. Its attributes type is shared by file between the two targets; the state it carries, `SessionActivityState`, is in the Kit and tested there.
- Live Activities, the audio session in the background and Core Haptics need a physical iPhone: the Simulator does not show Live Activities on the Lock Screen reliably and has no Core Haptics. The cases go to Device QA #36.
- The research note keeps its findings (they are still true) and links here for the decision.
