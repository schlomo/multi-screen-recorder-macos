# Calibration

How a calibration run (`msr calibrate`, or the start window's "Full
calibration…" button and its wizard) measures each camera's picture
delay, each microphone's audio input delay and the system audio delay.
The owner calls it a new invention: the recorder measures the delays in
its own recording's files, with no extra equipment. The first part explains it in plain
words; the appendix holds every rule, its value, its reason and its
history, so that the next person can continue it without repeating our
mistakes. The code is the authority where this document and it differ:
`Sources/RecorderLogic/CalibrationAnalysis.swift` (the rules),
`CalibrationResultRow.swift` (the result),
`Sources/RecorderCore/CalibrationMeasurement.swift` (which file is
measured against which), `CalibrationReader.swift` (reading the files),
`CalibrationSignals.swift` (flashes and tones), and
`Sources/msr/CalibrateCommand.swift`, `CalibrationRun.swift` and
`Sources/msr/App/CalibrationWizard.swift` (the run). Terms are the glossary's.

## What calibration is for

Every device is late in its own way. A webcam hands over a picture some
tens of milliseconds after it saw the scene, a DJI Osmo almost 0.2 s
after; a USB microphone delivers sound almost at once, the Osmo's
microphone more than half a second late. The recorder stamps everything
on the host clock as it arrives, so without correction a person's lips
move a few frames before or after their voice, and the camera files do
not line up with the screen files.

Every recording already has basic sync: every file starts at the common
start and ends at the stop moment, and the audio inputs are lined up
with each other in the guide track while recording. Full calibration adds measured delays:
a camera's frames are stamped earlier by its picture delay, a
microphone's sound is placed earlier by its audio input delay, and the
system audio by the system audio delay. Then cameras, microphones,
screens and the system audio are in lip sync in the raw files, without
an editor (D94, D95).

Values are measured once per device (and per camera format) and kept in
the calibration file. This is the industry's norm (OBS, Ecamm, vMix,
broadcast practice); nobody we found calibrates automatically, and a
webcam's timestamps are not its capture times (D94).

## The idea: flashes and tones, measured in the recording's own files

The calibration run records like a normal recording, into a throwaway
folder. Then every screen goes black, shows a countdown, and flashes
white 10 times, 1.2 to 1.6 s apart at random, each flash 0.1 s long. With
each flash the default output plays a calibration tone: a short rising
sweep from 600 to 2400 Hz.

Then the recording stops and the run reads its own files:

- the **screen files** show when each flash was shown, as the recorder
  captured the screens on the host clock (taken as the light's time; a
  monitor adds its own lag, which no file shows);
- each **camera file** shows when that camera's picture shows the
  flash;
- each **audio file** shows when that microphone, or the system audio,
  heard the tone.

The delay of a source is the difference, agreed on by most of the 10
signals. Nothing is measured by a separate test path: the same capture,
the same timestamps and the same files a real recording makes are what
the delays are read from, so a delay measured is the delay a recording
has. The one addition: a calibration run's recording also keeps when
each video frame was captured (`frameCaptureTimes` in its
`recording.json`), the timestamp a recording places the frame by; the
measurement reads that, not the tick the frame was written on.

Why random spacing: a regular flash train would let anything periodic
(a flickering lamp, a person's rhythmic movement) line up with it.
Why 10 flashes: about one a second, never more than 3 a second
(photosensitivity), and enough that a majority (6) is unlikely by
chance.

## How each source is measured

### A camera

A camera rarely looks at a screen. Mostly it faces a person in a room,
and sees a screen's light on a face, a wall, or a corner of the
picture. So the run reads each camera frame as a grid of 16 by 9
regions, and for each region (and the whole picture) asks: does this
brightness follow the flashes? That means: at one common delay, at least
6 of the 10 flashes make it rise steeply, from a still level, and fall
back within about 0.1 s, as a 0.1 s flash does, while it does not rise
like that at other delays.

Of the parts that follow, the earliest ones are the screen's light:
everything else that reacts to a flash (a person blinking, an
auto-exposure correcting, a second screen that lags) comes later. Their
mean brightness is the camera's signal. In it, each flash's time is
when it crossed halfway up its rise: between the frame before and the
first frame at least halfway up, in proportion to their brightness, as a
frame that caught part of the flash in its exposure lies part of the way
up.

Both the camera's frames and the screen files' are measured at the time
each frame was captured, which a calibration run's recording keeps
(`frameCaptureTimes`), not at the tick of the recording that shows it.
A frame lies up to half a tick, 17 ms, from the tick that shows it (up
to 33 ms before 2026-12-06, when a frame waited for the tick after it),
an offset that changes from run to run; measured on the ticks, the
owner's BRIO saved 33 or 67 ms and the Osmo 133 to 200 ms from one run
to the next (8 runs, 2026-12-05).

The camera's halfway delay is then the median of each flash's time in
the camera file less the time the earliest screen file shows the same
flash, and the picture delay it saves is that plus half its frame
interval (`CalibrationAnalysis.pictureDelay`,
`cameraFrameInterval(times:format:)`): as it delivered its frames in the
run when slower than the 30 fps ticks (a recording then keeps all of
them: a camera slowed in dim light, or set below 30 fps by a format
whose rate ranges leave out 30), otherwise one over the frame rate the
recorder sets for its format, 30 fps where the format allows it,
otherwise its rate closest to 30 (`CameraFormat.frameInterval`; a
recording keeps only the frames its ticks show, so its file cannot show
a faster camera's interval). A
recording shows a flash from the first frame lit, on average half a
frame after the halfway crossing; with that half frame in the saved
value, and each tick showing the frame nearest it (its tick middle, see
recorder.md's "Constant 30 fps"), a calibrated camera's flashes land on
their sound on average (owner's ruling, 2026-12-06): at 30 fps every
flash within a frame of it, about 3 in 4 within half a frame, cameras at
15 fps or slower up to about 1.5 frames either side (simulated with a
sharp exposure; before, a camera's picture came on average about a frame
after its sound, 0.5 to 1.5 frames). The plausible range applies to the
saved value. Measuring against the screen files, not against the moment the
program aimed the flash, matters: the screens show a flash 16 to 65 ms
after it was aimed, unevenly from flash to flash, and the camera sees
what the screens show. On the owner's two screens, in two runs, a
flash's lag ranged from 16 to 65 ms (in the end-to-end VM, 27 to 60).

### A microphone

A microphone's sound is searched for the calibration tone by its shape:
how well each stretch of sound matches the sweep, 0 to 1. A microphone
hearing the tone matches about 0.5 to 0.7; silence and noise stay below
0.1; 0.3 is needed. A cough, a key press or an echo has another shape.
The tone is found to the sample, and its time less the moment it was
aimed to come out of the speaker is that tone's delay. The speaker's own
delay is taken from macOS (the output's presentation latency), which is
why tones play only on a built-in or wired output: over Bluetooth or
AirPlay that latency is not known, and no microphone is measured.

### The system audio

The system audio hears the tone digitally, before any speaker. Its delay
is measured like a camera's, against the screen files' flashes on their
capture times: it says how much later the system audio's sound is than
the screens' pictures of the same moment. Within one frame it is "in
sync with the screens"; the owner's Mac measured -30 ms, 10 of 10 (D94),
when the screens' flashes were timed on the ticks, which put them up to
a frame later; on capture times expect about half a frame less negative
(not yet measured).

### Two references, and what is verified

A camera and the system audio are measured against the screen files'
flashes; a microphone against the tones' aimed times. So lip sync
between a camera and a microphone rests on both references being close
to the physical light and sound: the screen files to the light, and
macOS's reported output latency to the sound. The clap test checks this
directly: does the frame where the hands meet line up with the clap?

- **Verified, run to run:** 8 unattended runs on the owner's Mac
  (2026-12-05, 22:37 to 22:49 Europe/Berlin), on capture times and
  between frames: every camera value calibrated, the BRIO 25 to 31 ms
  (10 of 10 each), the Osmo 139 to 149 ms (9 or 10 of 10). Timed on the
  ticks, as before, the same runs read the BRIO at 33 or 67 ms and the
  Osmo at 133 or 167 ms, and two earlier batches refused 3 of 16 values
  as "two delays". These are halfway delays: since 2026-12-06 the saved
  value holds half the camera's frame interval too, about 17 ms more at
  30 fps. In the end-to-end VM, the test camera's saved values are
  judged within a frame of its true delay, picture against picture, plus
  half the feed's frame interval, and the delayed test microphone's
  within 1.0 ms of its truth where judged
  ([vm-test-devices.md](vm-test-devices.md)).
- **Verified on the owner's hardware, 2026-12-07, by claps:** lid-closed
  BRIO about 1 ms off; the lid-open FaceTime camera with the DELL
  flashing within a frame; laptop-only without a sheet 58 ms saved,
  the picture 18 to 35 ms early; laptop-only with a white sheet of paper
  20 to 30 cm away 35 ms, within a frame on all 16 claps, centered. The
  scatter of the FaceTime camera's per-flash delays is a known limit
  below.
- **Verified on the owner's hardware, 2026-12-04 15:13:** after a
  calibration without paper (BRIO 33 ms, Osmo 167 ms), 4 claps in a
  normal recording: the three microphones agree within 5 to 15 ms, and
  in both camera files the picture's change peaks in the frame before
  the hands meet, the BRIO about a frame and the Osmo about half a
  frame before the sound. Both cameras are within a frame of the sound;
  finer than a frame this method cannot tell.
- **Not verified:** the VM cannot test the system audio's delay, nor
  screens that flash apart. It judges each file against the rig's own
  records and reports the combined lip sync offset without judging it
  ([vm-test-devices.md](vm-test-devices.md)). The centered lip sync
  (2026-12-06) waits for a flash helper run and a clap test on the
  owner's Mac.

## Why it refuses rather than guesses

The design goal: **a value is right within about a frame (1/30 s), or
it is refused, never wrong.** A refused source keeps its earlier value,
or stays on basic sync, and the person is told what to change. A wrong
value is baked into every later recording's raw files, silently: it is
the worst outcome, worse than any refusal (the owner: "quality over
coverage").

So every rule asks "is this certainly a flash, and certainly the screen's
light?", and a doubt is a refusal:

- at least 6 of the 10 signals must agree: a camera's within a span of at
  most 1.25 frames, the system audio's within one
  frame either way, a microphone's within half a frame either way
  (timed to the sample);
- the value must be plausible: a picture delay 0 to 400 ms, an audio
  input delay -20 to 800 ms, a system audio delay -100 to 200 ms;
- a camera whose picture follows the flashes at two delays, follows them
  unevenly, or sees screens that disagree with each other is refused
  even when 10 of 10 agree.

Every rule was tested against real recordings from the owner's Mac,
against simulated scenarios in labs of hundreds of runs each, against
the VM test devices (a test camera and a test microphone with known
delays) in the end-to-end VM, and by mutation testing; the appendix
tells the evidence.

## The results a person sees

The result is a table, in `msr calibrate`'s output and in the wizard:
Source, Delay, Agree, Result. Agree says how many signals agreed, "10 of
10", also for a refused source, so a near miss is told from nothing
heard. The Result texts, from `CalibrationResultRow.swift`:

| Result | Who | What it means |
|---|---|---|
| `calibrated` | all | kept and saved |
| `in sync with the screens` | system audio | kept, within one frame of the screens |
| `saw no flash: turn it so it sees a screen, or hold a white sheet of paper in front of it` | camera | no part of its picture follows the flashes |
| `saw too few flashes at one delay: hold a white sheet of paper in front of it and calibrate again` | camera | fewer than 6 agree, or two largest groups lie at different delays (also at 6 of 10) |
| `saw the flashes at two delays: keep still, keep a second screen out of view and calibrate again` | camera | a reaction, a blink or a lagging screen may be what it saw |
| `saw the flashes unevenly: keep still and calibrate again` | camera | the regions seeing the flashes first do not follow them together |
| `the screen files show too few flashes: calibrate again` | camera, system audio | fewer than 6 flashes in the screen files |
| `the screens flashed too far apart: calibrate again` | camera | the screens disagree by more than 1.25 frames |
| `the screen recording failed: calibrate again` | camera | no screen file: a camera is recorded only with a screen, so every screen recording failed |
| `no screen recorded to compare with` | system audio | an audio-only recording (the recording resolution None) |
| `a screen file could not be read: calibrate again` | camera, system audio | |
| `no picture recorded: calibrate again` | camera | its file is missing or unreadable |
| `heard no calibration tone: is it on and can it hear the speaker?` | microphone | (system audio: `heard no calibration tone`) |
| `the calibration tones disagree: calibrate again` | microphone, system audio | fewer than 6 agree |
| `not plausible (609 ms): calibrate again` | all | agreed outside the range kept |
| `no calibration tone played: the sound output is not built in or wired` | microphone, system audio | |
| `no sound recorded: calibrate again` | microphone, system audio | its file cannot be read |
| `no sound came: is it on?` | microphone | (system audio: `no sound came: calibrate again`) |

A camera slower than 30 frames per second adds "; at 15 frames per
second it may not calibrate" to four results: saw no flash, too few
flashes at one delay, two delays, and unevenly. The owner signed off the
wizard's and countdown's instructions and "saw no flash" on 2026-12-03,
and the six newer texts (too few flashes at one delay, two delays,
unevenly, the slow-camera addition, the screens too far apart, too few
screen flashes) on 2026-12-04: "the texts are OK". A camera with no
screen file says "the screen recording failed: calibrate again" (the
owner, 2026-12-04: "OK, better"), as a camera is recorded only with a
screen.

The wizard says: "Point the cameras at you or at a screen, as you would
for a recording (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen). The screens will flash white about ten times over 20
seconds, each time with a short beep. Please stay quiet while it runs. If
a camera saw no flash, hold a white sheet of paper in front of it and
calibrate again." The countdown screens say "Please stay quiet. Keep
still, and keep the cameras still." Movement in the picture is the main
cause of a refused camera.

`msr calibrate` exits 0 when the run completed and saved what it
measured, whichever sources were measured (the calibration file is the
machine-readable result; the owner is "strongly against encoding stuff in
exit codes"), 1 when not ready (including a locked screen: no window
shows over the lock screen, so no camera would see a flash) or when the
run stopped by itself (10 minutes waiting at the prompt, low disk
space), 3 when the run failed, 130 on Ctrl-C. `msr --debug calibrate`
keeps the throwaway recording and prints, per source, what was looked
for and found. A damaged calibration file never stops a run: what it
dropped is named once and the next run replaces it ("our own files
never stop a person", D95).

## The known limits

- **A camera that sees no screen light at all, only a person reacting
  exactly like a flash** (rising and falling back within about 0.13 s
  at a fixed delay after each flash) can be saved with the reaction's
  delay. This was nearly all the remaining wrong rows in the reviewers'
  simulations. One wrong value in the VM's fuzz runs looked like it, but
  came from a starved test camera feed and an older truth: weak
  evidence.
- **A camera that sees only a monitor lagging its screen file** (a TV
  not in game mode, mirroring the Mac) gets that monitor's own lag added
  to its picture delay: the run cannot see the lag.
- **A screen file late by less than about 0.1 s** (a starved capture
  stream) still counts, and shifts a camera's delay by its lateness.
  Later than 0.1 s it is ignored.
- **A rolling shutter that reads out over half a frame or more** can
  make a camera refused as "saw the flashes at two delays" (a lab
  result; none of the owner's cameras shows it). Accepted as quality
  over coverage.
- **A blink starting just under a frame after a flash** can pass, a
  frame late (2 of 60 simulated runs).
- **A very faint, noisy camera** can be refused where a person sees the
  flashes; the white sheet of paper is the remedy.
- **A built-in FaceTime camera's per-flash delays scatter wider than the
  span rule** (found 2026-12-07): about 1.6 frames, with or without a
  white sheet of paper. The run without a sheet (the owner sitting back)
  scattered 4 to 57 ms against the screens and saved 58 ms (its agreeing
  group's median plus half a frame interval), the picture 18 to 35 ms early by
  claps; the run with a white sheet 20 to 30 cm away scattered 8 to 62
  ms and saved 35 ms, within a frame on all 16 claps. The span rule keeps
  a group within 1.25 frames, so the agreeing group drops one side and a
  laptop-only run can save a value about a frame off. Resampling the
  flashes of the run with a sheet puts about 15% of runs at a saved delay
  15 ms or more too long. No measure
  told the bad run from the good ones with margin: signal strength,
  noise, regions used and rise time were all tried (a 3 times rule
  would refuse accepted, proven-right fixtures at 1.45 to 2.16 times,
  decisions log 2026-12-07). Candidate fix, queued: center the
  agreement window on the median of all flashes.
- **More than one screen far apart in time** (more than 1.25 frames):
  no camera is calibrated, as which screen it sees is not known.
- **A frame's exposure time** may move where its brightness crosses
  halfway up: a frame exposed for the whole frame interval is partly
  bright for longer than a short exposure. Estimated at up to about
  half a frame between the two, not measured; a camera whose exposure
  changes with the room's light could read differently in daylight and
  lamplight.
- Only the owner's BRIO and Osmo, the owner's two screens and the VM
  test devices have been measured; any other camera is untested
  territory.

## What not to break

- **The fail-closed `Refusal`.** A refused camera's row is built from
  the refusal alone and can never keep a delay. Once, one untested line
  was all that stood between a refusal and a saved value.
- **No limit at exactly a whole frame.** Float rounding decides such a
  comparison by the file's start; limits sit between frames (1.25,
  0.75), tested at several file starts and aimed times off the ticks.
- **The flashes stay as they are** (the owner's ruling, 2026-12-03):
  10 white flashes at random gaps. Improve the analysis, not the
  signal.
- **The reference per source:** cameras and the system audio against
  the screen files' flashes, microphones against the tones' aimed
  times.
- **Half the camera's frame interval is added once,** in the saved
  value (`CalibrationAnalysis.pictureDelay`), never at placement in the
  recorder and never half a tick: the recorder's tick middle is the
  other half; either twice puts the picture early by as much
  (`aCalibratedCamerasFlashLandsOnItsSoundOnAverage`).
- **Same seeds, same results.** A change that only simplifies must give
  equal results on the labs' and the end-to-end VM's seeds before and
  after.
- **A surviving mutant is a missing test**, never dead code to delete.

---

## Appendix: technical detail

The part above is the design. This appendix holds its history and its
dead ends, as the owner asked on 2026-12-04 for documents about new
inventions: every rule with its value and reason, how it came about,
the hypotheses tested, the approaches ruled out, and the evidence. All
times are Europe/Berlin. "Lab" means a reviewer's or builder's
simulation of camera brightness series (scenarios of hundreds of seeded
runs each); "fixture" means a real recording from the owner's Mac kept
as a test; "the VM" means the end-to-end VM with its test camera
and test microphone of known delay, the VM test devices
([vm-test-devices.md](vm-test-devices.md),
[end-to-end-tests.md](end-to-end-tests.md)). Commit hashes are PR #37's
(`refs/pull/37/head`): squash merges make them unreachable from `main`.

### A. Every rule, its value and its reason

All in `CalibrationAnalysis` unless named otherwise. The recording runs
at 30 frames per second (`RecorderValues.framesPerSecond`), so a frame
is 1/30 s.

**The signals** (`CalibrationSignals`, `CalibrationRun`)

| Rule | Value | Why |
|---|---|---|
| `flashCount` | 10 | about one a second, never more than 3 a second (photosensitivity); enough for a 6-vote majority |
| `spacing` | 1.2 to 1.6 s, random | longer than the search window (0.8 s); irregular, so movement, flicker or another screen cannot follow the train at one delay |
| `CalibrationAnalysis.flashLength` | 0.1 s (3 frames) | white long enough for 30 fps cameras to see it fully |
| `lead` | 2 s after the screens go black | the cameras' exposure settles on the black screens first |
| signals start | once the common start has passed | a slow camera's late start loses no flash (a review fix; it was a fixed 4 s) |
| `afterTheLastFlash` | 1 s | the last frames and tones reach the files |
| a flash's aimed time | the display link's target time of the frame that turned white, averaged over the screens | the moment the program asked the screens to show it |
| a tone's aimed time | the flash's planned target, scheduled earlier by the output's `presentationLatency` | so the tone leaves the speaker as the flash is shown |
| tones only on a wired output | built in, USB, FireWire, PCI, Thunderbolt, HDMI, DisplayPort | only there is the output's latency known; Bluetooth, AirPlay, virtual and aggregate outputs are not |
| locked screen | refused, exit 1 | no window shows over the lock screen, so no camera would see a flash |
| files read from | the countdown's start | the wait before (prompt, preview), however long, costs no time; tested to find the same as the whole file |
| `RecorderValues.calibrationWaitLimit` | 10 minutes | the throwaway recording costs about 6 GB an hour on the boot volume |

**The calibration tone**

| Rule | Value | Why |
|---|---|---|
| `toneLength`, `toneLowest`, `toneHighest` | 120 ms sweep, 600 to 2400 Hz | a shape nothing else in a room has; replaced a 60 ms 1 kHz tone, before that a noise click that "sounded like a broken speaker" |
| `toneLevel`, `toneEdge` | 0.3 of full scale, 5 ms raised-cosine edges | audible without crackle |
| `toneMatchNeeded` | 0.3 (normalized cross-correlation) | a microphone hearing it matches 0.5 to 0.7, one hearing none below 0.1 |
| matching | `vDSP_conv`, energy summed in Double | a Float running sum kept a residue of a loud sound that had passed, which made a quiet stretch's match meaningless |
| one definition | `CalibrationAnalysis.tone` is both played and matched | played and searched shapes cannot drift apart |

**Search windows and agreement**

| Rule | Value | Why |
|---|---|---|
| `longestDelay` | 0.8 s after the aimed time | the Osmo's microphone comes about 0.56 s late |
| `earliest` | 0.1 s before (tones) | a speaker's reported latency can be a little off |
| `flashEarliest` | 1 frame before (flashes) | no camera sees a flash before a screen shows it; a page moving just before a flash once outbid it |
| `signalsNeeded` | 6 of 10 | a majority a chance group cannot reach; the Osmo's microphone wanders by tens of ms within a run |
| `agreementOfFrameTimes` | 1 frame (1/30 s) either way of the group's center | for frame-timed signals against times between frames: a camera's flashes against the aimed times (its following delay), and the system audio measured against the screen files. A screen file's flash is timed at the capture time of its first frame showing it, the moment the screen showed the change. The window was set when the screen files' flashes were on the ticks, up to a frame late; it is not narrowed until the system audio is measured live on capture times |
| `spanOfCameraFrameTimes` | a span of 1.25 frames from the group's lowest to its highest delay | a camera's flashes against the screen files' flashes, both on capture times since 2026-12-05 (set when both were on ticks, where two delays differ by whole frames plus float rounding that depends on the file's start, so a frame apart agrees and two frames apart never do, at any start); a span rule, not a window either way of a member, so no chain of frames agrees (delays of 2, 2, 2, 2, 3, 4, 4, 4, 4, 4 frames would have agreed 10 of 10 and saved 4; now the largest group, 3 and 4, has 6 and still saves 4 frames: it is calibrated, as the largest group is the delay; the lower group of 5 does not win). Two equally large largest groups whose medians lie more than half a frame apart (2, 2, 2, 2, 3, 3, 4, 4, 4, 4 frames: 6 at 2 and 3, 6 at 3 and 4) are no agreement, `Agreement.ambiguous` (groups whose medians are at the same frame are not: 2, 2, 2, 3, 3, 3, 3, 4, 4, 4 frames give 7 at 3, accepted): the row shows the flashes disagree (`saw too few flashes at one delay`) and nothing is saved, whatever the sort order. Only a camera's agreement has this rule; the system audio and the microphones keep the lowest of equal groups |
| `agreementOfSampleTimes` | half a frame (1/60 s) either way | for a microphone, timed to the sample: tones 30 ms apart must not agree |
| the delay | the median of the largest group | robust against a stray signal |
| a camera's saved picture delay | that median plus half its frame interval (`pictureDelay(halfwayDelay:frameInterval:)`, `cameraFrameInterval(times:format:)`: as it delivered its frames in the run when slower than the 30 fps ticks (a recording then keeps all of them: a camera slowed in dim light, or set below 30 fps), otherwise one over the frame rate the recorder sets for its format, 30 fps where the format allows it, otherwise its rate closest to 30) | the halfway crossing lies on average half a frame before the first frame lit, which a recording shows; with the recorder's tick middle the flashes land on their sound on average (owner's ruling, 2026-12-06) |
| `Calibration.pictureDelays` | 0 to 400 ms, of the saved value | a camera's frames wait at most this long for their tick |
| `Calibration.audioInputDelays` | -20 to 800 ms | a little below 0 is the speaker's reported latency being off; more means the reference is wrong |
| `Calibration.systemAudioDelays` | -100 to 200 ms | the system audio hears the tone digitally, close to the flash; -100 ms is where the search starts |
| in sync with the screens | system audio within 1 frame | told apart from a real shift |

**A flash in a camera's brightness**

| Rule | Value | Why |
|---|---|---|
| `regionColumns` x `regionRows` | 16 x 9 regions, every 8th pixel of every 8th row | a camera facing a person sees a screen's light in a few regions only |
| `flashRiseFrames` | a rise within 3 frames | auto-exposure spreads a flash over 2 to 3 frames; a drift is slower |
| timed at | where it crossed halfway up, between the frame before and the first frame at least halfway up (`halfwayCrossing`), on the frames' capture times | a frame catches part of a flash; on whole frames each flash is up to a frame late. Not between frames more than 1.5 times the larger of a frame of the recording and the camera's own median gap between distinct capture times apart (`halfwayGapAtMost(times:)`: a frame dropped; a slow camera's frames are interpolated at its own rate, a faster one's, whose file keeps its frames one or two apart, across those gaps), nor in a screen file, whose frames jump at the moment the screen shows the change |
| a flash is the first rise far enough | not the largest | the largest picked an auto-exposure rebound |
| top above the frame before the window | at least the rise needed | a rebound only climbs back to where it was |
| `screenFlashRiseNeeded` | 0.04 | a screen file goes from black to white |
| `quietRisePercentile` | 95th percentile of 3-frame rises between flashes only | the level the brightness keeps, not one moving page; the screens' return at the run's end is excluded |
| `flashNoiseFactor`, `flashRiseFloor` | 4 times the quiet rise, at least 0.01 | rises between flashes are no flash; 0.01 is twice the largest quiet rise of the owner's still cameras |

**Following the flashes** (`followingDelay`, `flashSignal`)

| Rule | Value | Why |
|---|---|---|
| delays tried | each frame from -1 frame to 0.8 s | one common delay for all flashes |
| `followingFlashesNeeded` | 6 of 10 rise at that delay | as for agreement |
| `flashHalfwayFrames` | halfway up within 2 frames | a flash's rise is steep |
| `noDipShare` | no frame more than 1/4 of the rise needed below the frame before | an auto-exposure rebound climbs out of a dip |
| `flashFallFrames` | falls halfway back within 4 frames of the halfway frame | the screens are white 3 frames and a camera's fall lags by up to a frame; a reaction or a lamp stays up |
| `otherDelayShare` | no rise at delays more than 3 frames away reaches 1/4 of the flashes' median rise | movement and flicker rise at many delays |
| the first followers | within `oneFrameAtMost` (1.25 frames) of the earliest | screen light is the earliest thing that follows a flash; reactions, rebounds and lagging screens come later |
| `regionStrengthShare` | keep regions at least half as strong as the strongest of them; the whole picture if as early and as strong | regions facing a screen rise alike, a reflection far less |
| refused `flashesUneven` | the mean of the kept regions does not follow | someone leaning into the light at some flashes |
| refused `flashesAtTwoDelays` | a fainter follower (half the rise needed) leads by more than `fainterFollowerLeadFrames`, 0.75 frames | a faint flash before a reaction to it; a blink starts 40 to 50 ms after a flash |
| refused `flashesAtTwoDelays` | a later region shows the flashes more strongly | the strongest light came later than the first |
| refused `flashesAtTwoDelays` | the agreed delay is more than 1.25 frames from the following delay, both against the aimed times (`agreesNear`) | a brightening that stays up with a flash-like rise on it later |
| `Refusal` | a refused row is built from the refusal alone | fail closed: no path from a refusal to a saved value |

**Against the screen files** (`CalibrationMeasurement`)

| Rule | Value | Why |
|---|---|---|
| the reference | for each flash, the earliest screen file showing it | the screens show a flash 16 to 65 ms after its aimed time, unevenly, and the camera sees what they show |
| `screenFlashLatest` | a screen file's flash counts up to 0.1 s after its aimed time | a later one is a starved stream, not when the light came; the owner's screens lagged at most 65 ms |
| too few screen flashes | fewer than 6: no camera or system audio calibrated | nothing to agree against |
| screens apart | median spread of the screen files above 1.25 frames: no camera calibrated | which screen a camera sees is not known |
| the reference only moves the kept delay | search windows, quiet rise and following delay stay on the aimed times | the following delay checks shape and timing, which do not depend on the reference |

**The calibration file**

A microphone that heard 0 of 10 is saved as not measurable only when
another input of the same run was calibrated: that proves the tones
were audible. A not-measurable entry never replaces a measured delay. A
camera's value is keyed by its format. A damaged entry is dropped and
named once, and the next run replaces it (D95: "our own files never
stop a person"; it replaced D94's "a value out of range makes the file
unreadable").

### B. History, round by round

Two numberings meet here. The steps on 2026-12-02 and 2026-12-03 are
named by their run times. From 22:10 on 2026-12-03 the camera flash rule
went through seven builder rounds; this appendix calls them rounds 1 to
7 of the camera flash rule. The session's earlier "review
rounds 5 to 10" (`brief-r5.md` to `brief-r10.md`) were reviews of the
whole pull request, not these.

**The first design (2026-12-02, D94).** These were the first
live values. Flashes were on the DELL at display-link times and clicks
came from a USB speaker:

- Osmo picture about 185 ms, BRIO picture about 40 ms;
- Osmo microphone about 560 ms, BRIO microphone about 20 ms, Razer
  0 to 5 ms;
- repeatable within about 10 ms.

A flash was a one-frame jump of half the brightness range, on the whole
picture, and 3 signals agreeing within a frame were enough. A clap test
checked the result. At 208 ms (Osmo) and 81 ms (BRIO), the frame where
the hands meet was the nearest to the clap sound for 7 of 7 and 6 of 6
claps. So a screen's own lag does not matter at a frame's resolution,
and a camera facing the room calibrates from reflected light.

A review against two open-source sync tools found the weak spot: the
acceptance, not the signal, since 3 of 10 can agree by chance. On the
sound the owner asked: "maybe a tone at a different frequency works
better? or a short sequence … that cannot be confused by overtones".
Stepped tones were rejected, as each step clicks. The owner heard sweeps
of 80 and 120 ms and chose 120 ms. Three changes followed:

- the sweep tone, matched by its shape;
- 6 of 10 signals agreeing, not 3;
- the ranges kept.

For a while the microphones agreed within 1/30 s, as the Osmo's
microphone drifted from 567 to 609 ms within one run; review round 10
narrowed them to 1/60 s (below).

**A flash over several frames (2026-12-03, 14:39 to 14:52).** In
daylight, without paper, the BRIO had seen no flash at all.
The BRIO, with a sheet of paper in front of it, saw every flash, but
none was found. Its auto-exposure spread a rise of about 0.1 over 2 to 3
frames, in a run swinging from 0.267 to 0.604. New rule: the largest
rise of at least 0.04 within 3 frames, timed halfway up. Replayed on the
14:52 run, the BRIO was 10 of 10 at 47 to 74 ms and the Osmo 10 of 10 at
165 to 214 ms; the old rule had found 0 and 4. The search window now
opens only a frame before the aimed time. Fixture `BrioFlashSeries`:
7 agree, 70 ms.

**The agreement window (19:09).** Half a frame split the BRIO
5 to 5 between neighbouring frames (+0, +33, +67 ms). Frame-timed
signals now agree within a frame either way. Review round 10 (b5ade26,
20:13) set microphones, which are timed to the sample, to half a frame,
1/60 s. A
mutation swapping the two windows had passed all 1,649 tests, so two
tests now pin which window each source uses.

**The auto-exposure rebound (19:41).** With the BRIO facing the
room, each flash rose about 0.05 some 0.07 s after its aimed time. The
exposure then dipped and rebounded as far, about 0.25 s after. "Largest
rise" picked the rebound for half the flashes. Two changes followed:

- a flash is the first rise far enough, not the largest;
- its top must be at least 0.04 above the brightness before the window.

The second change matters because, without it, a flash 30% weaker than
its rebound was timed 190 ms wrong. Fixture `BrioReboundSeries`: 9 of
10 at 73 ms (74 ms with all 10).

**Regions (20:54 to 21:34).** With the cameras facing a
lamp-lit room and no paper, the whole picture rose only 0.02 to 0.04
per flash, and every flash was refused. The parts facing the screens
rose 0.12 to 0.29. The fix was the 16 by 9 regions, chosen by their
median flash rise over their own rise needed. The rise needed became
4 times the quiet rise, at least 0.01 and at most 0.04. The paper
became the fallback, not the first instruction.

Live 21:13 to 21:34: the BRIO was 10 of 10 in six runs (75 to 96 ms);
the Osmo was 10 of 10 in two of three (186, 196 ms). The third Osmo run
(21:25) was refused, and that was then recorded as intended. The owner
signed off the texts.

**Round 1, regions must follow the flashes (817c6f3 at 22:10, live at 22:12).** A review found
that choosing regions by their rise near each flash measured how
restless a region is. With continuous movement and no flash at all,
about 1 run in 7 was saved at about 17 ms. A region now counts only when
it follows the flashes at one common delay. This rule was chosen in a
lab against two alternatives:

- a simpler rise-over-noise choice;
- a plain match with the flash train.

The lab ran 500 runs for each scenario: noise, restless and drifting
regions, flicker, another screen, exposure overshoot and a person
stepping. Only the following rule gave no wrong delay in any scenario
while keeping every fixture's value. The whole-picture rule gave 7 wrong
in 500. Live: the BRIO at 66 to 75 ms in 3 of 3 runs, the Osmo at 183
and 186 ms, refused once (1 of 10).

**Rounds 2 to 4 (47b8fca at 23:30, aa1eaac at 00:56, 08b6dea at 02:33;
the night to 2026-12-04).** The review of round 1 found three things:

- the quiet rise included the screens' return from black after the last
  flash, which alone set the threshold (see C1);
- regions were chosen by clarity regardless of their delay, so a later
  follower (a reaction, a lagging screen) could win over the fainter
  true light;
- the timing could pick a noise rise in a region that also saw the
  flash.

The fixes, in order:

- the quiet rise between the flashes only, with no cap;
- the earliest followers, not the clearest;
- halfway within 2 frames, no dip, falling back within 4 frames;
- the other-delay share;
- refusal of a later, stronger follower;
- refusal of an earlier, fainter follower;
- the timing checked against the following delay.

Round 3 brought the fall-back rule. A flash lasts 0.1 s, but a person
reacting stays changed, so a flash's rise must fall halfway back within
4 frames. With it, reaction scenarios went from up to 298 of 300 wrong
to 0. Round 3 also removed the `near` restriction, which a mutation had
shown to be "nearly dead". That silently dropped the check of the
timing against the following delay (restored in round 5).

Wrong rows in the reviewers' labs fell from 2,633 (round 1) to 877
(round 3). Nearly all that remained was a reaction shaped exactly like a
flash, in a camera that sees no screen light.

Round 4 (08b6dea) brought two more changes:

- the fail-closed `Refusal`, after a reviewer found that one untested
  line was all that kept a refused camera's value from being saved;
  removing it left every test green;
- the blink fix: with a fainter follower allowed to lead by 2 frames, a
  blink about 50 ms after the flash on a faintly lit face was saved
  68 ms wrong in 199 of 200 runs. At 1 frame, blinks 50 or 70 ms after a
  flash went from 297, 40 and 32 wrong runs to 0.

**Round 5 (412aa86, 04:27).** The review of round 4 found two problems:

- float rounding at exactly one frame (C6);
- the lost timing check, with a case that saved 100 ms while the regions
  followed at 233 ms.

Round 5 restored the check as `agreesNear` and moved every frame-count
limit between whole frames: 1.25 frames for the first followers and for
`agreesNear`, and for the fainter follower's lead too, at first. One
comparison was still at exactly a frame: a camera's flashes against the
screen files' agreed within `frameDuration`, both on ticks, and a 5/5
split over adjacent frames was refused in about 4 % of file starts (found
in the final review, fixed after it: a span of 1.25 frames, tested over
file starts of 0 to 12 s).

**Rounds 6 and 7, against the screen files (d640073 at 05:51, its
decisions entry 590e83d at 05:56; 61c5f18 at 07:03, 92739e7 at
08:45).** The
VM showed that cameras were measured against the wrong reference (see
C5). The picture delay is now measured against the earliest screen
file's flash. With that came three checks: the screen flash window, too
few screen flashes, and screens too far apart (round 7). Round 6 also
set the fainter follower's lead limit to 0.75 frames: with limits
between frames, a lead of 1.25 let blinks through, saved wrong 40 of 300
times in the blink lab; after the change, 0.

Round 7 (61c5f18) set the screen flash window to 0.15 s and added the
refusals for screens too far apart and for too few screen flashes;
92739e7 narrowed the window to 0.1 s (C7). The ready check gained "Screen unlocked" in round 5.

Calibrations saved before round 6 are about 20 to 31 ms too long and
should be measured again. A live calibration on the owner's Mac at 15:13
on 2026-12-04 (BRIO 33 ms, Osmo 167 ms, system audio -33 ms, three
microphones; the clap test of 4 claps, above) measured on the screen-file
reference; it predates the 1.25-frame window and the span rule, so the
live agree counts on the current rule are not measured.

Centered lip sync (owner's ruling, 2026-12-06): a camera's picture came
on average about a frame after its sound, half a frame as the delay was
measured to the halfway crossing while a recording shows the first lit
frame, and 0 to 1 frame as each frame showed from the first tick at or
after its time. Both halves are gone: the saved picture delay adds half
the camera's frame interval, and each tick shows the frame nearest it
(recorder.md, "Constant 30 fps"). Simulated with a sharp exposure, a
30 fps camera went from a mean of +1.04 frames (singles +0.04 to +1.98,
11 % within half a frame) to -0.05 (singles -0.99 to +0.99, 76 %); 25 fps
71 %, 60 fps 85 %, 15 fps 50 % within half a frame. Values saved before
are about half a frame interval too short and are measured again.

### C. Hypotheses, proved and disproved

1. **"The BRIO's frames between the flashes are restless, so the rise
   needed must be capped at 0.04."** Disproved. The evidence was the
   99th percentile of the rises outside the search windows, which
   included the screens going black at the start and coming back at the
   run's end. Between the flashes the BRIO is far quieter: 0.003 to
   0.009, not 0.05 to 0.07. It is still restless (a quiet rise of 0.0055
   and 0.0082 at the 95th percentile), which is why the rise needed
   follows each camera's quiet rise. Without the cap, the faint Osmo
   run of 21:25 calibrates at 198 ms, 10 of 10 (against the aimed times;
   166.7 ms against the screen files). Its refusal "as intended" was
   wrong.
2. **"A rise is a flash."** Disproved as a sufficient test. A page
   moving, an auto-exposure rebound, a person reacting and flicker all
   rise. What separates a flash is the combination: at one delay for
   most flashes, steep, from a still level, falling back, earliest, and
   not repeated at other delays.
3. **"The clearest regions are the screen's light."** Disproved: a
   reaction or a lagging screen can be clearer. The earliest are.
4. **"Two following delays differ only by whole or half frames, so a
   limit between them is safe."** Disproved (review of 590e83d). That
   holds only when the aimed times lie on the ticks. Real aimed times
   lie off them, so two delays can differ by any amount: 2 of 60 lab
   runs kept a reaction's delay at a lead of 0.57 to 0.73 frames. The
   limits stayed, the wording changed, and a test with aimed times
   0.01 s off the ticks pins them.
5. **"The screens show a flash at its aimed time."** Disproved, and the
   largest finding. In the VM (seed 7, about 02:20), the test camera's
   true delay, picture against picture, was 166.7 ms and 233.3 ms; the
   recorder saved 210.1 ms and 293.3 ms. The screen files there showed
   the flashes 27 to 60 ms after their aimed times. The owner's kept runs show the same kind of lag, per flash:
   - at 20:54, 17 to 53 ms;
   - at 21:25, 16 to 49 ms on the DELL and 25 to 65 ms on the Wacom.

   The saved values were longer by the median of that lag, about 20 to
   31 ms: the BRIO 86 and 92.3 ms against the aimed times, 66.7 ms
   against the screen files; the Osmo 186 and 198 ms, then 166.7 ms. The
   two runs now agree. A third run (`QuietRoomOsmoSeries`, 21:14, the
   Wacom's screen file only) reads 133.3 ms, 10 of 10: per flash the
   Osmo lies 4 or 5 frames after a screen (about 150 ms, on a frame
   boundary), and the median lands on either side by phase and by which
   screen is earliest; against one screen 20:54 and 21:25 read 133.3 ms
   as well (dee76fb). Sub-frame precision would need a reference off the
   ticks, such as the aimed times plus the run's median screen lag:
   untried. In the
   VM the excess was larger: 43 and 60 ms in the two runs above, 42 to
   66 ms in the fuzz. VM fuzz before the fix: of 18 camera runs, 5
   right, 1 refused and 12 wrong. After it: of 34, 28 right, 4 refused
   and none wrong (23 exact, 5 a frame off); the source does not account
   for the other 2.
6. **"A whole-frame comparison is exact."** Disproved. A fainter follower
   one frame earlier was calibrated in 277 runs and refused in 123 of
   400, depending only on the file's start, through float rounding.
   Every frame-count limit now lies between whole frames (1.25, 0.75),
   tested at file starts of 0, 0.1234, 3.7 and 12.58 s. One was missed: a
   camera's flashes against the screen files' agreed within exactly one
   frame (both on ticks), refusing a 5/5 split over adjacent frames at
   about 4 % of file starts; it is now a span of 1.25 frames, tested
   through `FlashSignal.agreement` at file starts of 0 to 12 s.
7. **"A 0.15 s screen flash window is safe."** Disproved by a review lab:
   a screen file 0.1 s late counted 8 of 10, and a camera of 350 ms
   agreed on 267 ms. The window is now 0.1 s.
8. **"A white sheet of paper is needed."** Disproved for cameras whose picture
   holds a screen's light: regions find it. Paper remains the fallback.
9. **"The system audio hears the tones."** At first false: its capture
   excluded our own process, 0 of 10. It now records our own sound, and
   the next run gave -30 ms, 10 of 10.
10. **"The system audio needs no shift: it is digital, like the
    screens."** Disproved by measuring -20 to -43 ms live. It is now
    shifted (the owner: an unshifted system audio "doesn't make sense").
11. **"A screen's own lag spoils a camera's value."** Disproved at a
    frame's resolution by the clap test (2026-12-02), on the reference of
    that time. The screen files' lag in C5 is a different thing: when
    each flash is shown, not how long a panel takes to light.
12. **"3 of 10 agreeing is enough."** Disproved by reasoning from two
    open-source sync tools: chance pairings reach 3. Now 6 of 10.
13. **"A laptop's own camera calibrates by its screen's reflection."**
    Assumed, never verified live: the lid stayed closed through the
    session.

### D. Ruled out: do not try these again

- **Whole-picture brightness alone.** It works with paper but fails in
  a lit room, where a flash moves the mean by 0.02 to 0.04.
- **The largest rise in the window.** It picks an auto-exposure
  rebound.
- **A one-frame jump of half the range.** Auto-exposure spreads a flash
  over 2 to 3 frames.
- **Choosing regions by their rise near each flash.** That measures
  restlessness, and was saved wrong in about 1 run in 7 with no flash.
- **A cap on the rise needed.** Its evidence was the run-end artefact.
- **The clearest follower.** Later followers can be clearer.
- **The aimed times as the reference for a camera.** The screens lag
  unevenly.
- **Limits at exactly a whole frame.** Float rounding decides them.
- **Half-frame agreement for frame-timed signals.** It splits a real
  delay between neighbouring frames.
- **Raising the screen brightness for the flashes.** The owner asked at
  21:06 on 2026-12-03. macOS has no public way to set an external
  screen's brightness, and a run killed mid-flash would leave a screen
  at full brightness, a lasting side effect.
- **A more complex flash pattern.** The owner asked at 21:50 on
  2026-12-03. The irregular train of 10 flashes already is a pattern
  nothing else follows at one delay. The answer then: "the flashes stay
  exactly as they are. Only the analysis of them may change." Each
  later failure was in the analysis, not the signal.
- **Noise clicks, a 1 kHz tone and stepped tones.** The click sounded
  broken, a plain tone is matched by too much else, and each step of a
  stepped tone clicks; the sweep's shape is none of these.
- **A plain match of each region with the flash train**, as the
  calibration tones are found: it lost to the following rule in the
  round-1 lab, which alone saved no wrong delay in any scenario.
- **Untried, no evidence either way:** a fixed offset (a constant
  screen lag) as the reference; one shared reference for every source.
  Rules kept out by design, not by a test. Interpolating a flash's time
  between frames, listed here until 2026-12-05, is now the rule, with
  measuring on capture times (decisions log, 2026-12-05).

### E. The real fixtures

All recorded on the owner's Mac on 2026-12-03, kept in
`Tests/RecorderLogicTests/`:

| Fixture | Run | What it proves |
|---|---|---|
| `BrioFlashSeries` | 14:39, BRIO behind paper, whole picture | a rise spread over 2 to 3 frames is a flash: 7 agree at 54 ms at a screen's rise needed; 9 at 54.3 ms under the current camera flash rule (against the aimed times) |
| `BrioReboundSeries` | 19:41, BRIO facing the room | the first rise, not the rebound: 9 of 10 at 63 ms at a screen's rise needed, 10 at 63.8 ms under the current camera flash rule; with each flash 30% weaker the rebound is still no flash |
| `RoomFlashSeries` | 20:54, BRIO and Osmo facing a lit room, regions and both screen files | regions find what the whole picture misses: BRIO 43.7 ms ("2 of 20 regions"), 10 of 10, Osmo 146.4 ms, 9 of 10, against the screen files |
| `QuietRoomOsmoSeries` | 21:14, Osmo in a lamp-lit room | a small clean step of 0.02 is found in a still picture: 160.9 ms against the aimed times. Against the Wacom's screen file (the DELL's was never read) it reads 118.8 ms, 10 of 10 |
| `FaintRoomSeries` | 21:25, BRIO and Osmo, both screen files | the faint Osmo (0.012 to 0.018 rise) calibrates once the quiet rise is taken between the flashes: 149.4 ms, 9 of 10; the BRIO 53.6 ms; the screens half a frame apart, below the limit |

The fixtures were recorded before capture times were kept: their times
are the ticks, so their values include each frame's wait for its tick
and pin the rules, not the cameras' true delays. Values are timed where
each flash crosses halfway up (before 2026-12-05 at the first frame
halfway up, 13 to 23 ms later).

`FlashSignalTests` adds synthetic cases at four file starts for each
refusal and limit, and for motion, flicker, drift, reactions, blinks,
rebounds with overshoot, late screens and a camera measured against the
screen files.

### F. Simulation labs and mutation testing

- **Labs.** Builders and reviewers generated camera brightness series
  from seeded scenarios: noise, restless and drifting regions, flicker,
  another screen, exposure overshoot and undershoot, a person stepping,
  reacting or blinking, a lagging second screen, a rolling shutter,
  slow cameras (7.5 to 25 fps) and late screen files. They ran 60 to
  3,600 runs each, and counted right, refused and wrong. The pass mark
  for every round: no wrong delay in any scenario, every fixture's value
  unchanged, and new tests that fail when the rule is weakened. The
  labs' scripts are session documents, not committed.
- **Mutation testing.** Each rule, limit and branch was broken on
  purpose and the test suite run.
  - The review of round 1: most rule mutations passed every test (3 of
    10, no top above the frame before, a 6-frame rise, and more). That
    is why each later round had to add tests that fail when the rule is
    weakened.
  - Round 3: one surviving mutant, `near`, was judged nearly dead and
    removed. That was a mistake, undone in round 5: a surviving mutant
    is a missing test, not dead code.
  - The review of round 3: the line that turned a refused row away from
    "calibrated" could be removed with all 161 calibration tests green.
    This led to the fail-closed `Refusal`.
  - Round 4: 28 of 29 caught. The survivor only changed which signal
    wins an exact tie.
  - The review of rounds 5 and 6: 14 of 16 caught. The survivors were
    `oneFrameAtMost` at 1.45 and `fainterFollowerLeadFrames` at 0.95,
    which led to the test with aimed times off the ticks.
  - Round 7: 71 of 72 caught (the survivor is the tie again). The screen
    flash window's mutants (0.06, 0.15, 0.25 and 0.8 s, and opening
    0.5 s early) and the limit mutants (1.45 frames, a 0.95 lead) are
    all caught.
- **The VM test devices** give ground truth: the test camera, fed the
  VM's screen at a random known delay, and the test microphone, relayed
  at a known delay. Every
  saved value must be within a frame (camera) or half a frame
  (microphone) of the truth, or refused; a wrong value fails. Its
  microphone's right values lay within 1.0 ms of the truth where judged.
  One was wrong at 8d2cccf (seed 12: 0.2655 s against 0.3316 s), as the
  relay's own delay stepped under load; the per-tone relay truth
  (`RelayDelay`) closes it. Its fuzz runs found the aimed-time error (C5), one
  reaction saved wrong (0.026 s saved, 0.169 s true; weak evidence, from
  a starved test camera feed and an older truth) and recorder bugs at a
  camera file's
  start. It is the first quality gate for any later simplification: the
  same seeds must give equal results before and after.
- **Fixtures hold numbers only.** They hold the 16 by 9 brightness
  grids, never video of the owner's room. Kept recordings are deleted
  after analysis.

### G. Open questions and deferred ideas

- **A wobble of about 1 ms at the 0 ms lower bound** of the picture
  delays was noted in round 2. Raising the lowest delay kept to about
  10 ms was floated and not ruled.
- **Deferred:**
  - a phone or an LED as a flash source;
  - claps as a signal;
  - signals in every recording's countdown;
  - noticing a stale value.

  The owner: postpone, "quality over covering all possible scenarios
  because a calibration that looked OK but wasn't is much worse".
- **A longer black before each flash**, so auto-exposure opens up, was
  an idea when the screen brightness was ruled out. It was not pursued;
  regions made it unnecessary.
