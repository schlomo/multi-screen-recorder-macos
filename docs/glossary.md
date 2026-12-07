# Glossary

Reference page, not an essay. Every term below is defined **once**,
here, and used verbatim everywhere else in this project — no synonyms,
no reusing a defined term for a second meaning (see
`principles/engineering.md`'s "One word per concept").

Where a concept is designed but not yet implemented, say so explicitly
rather than letting the definition imply it already exists. Built so
far: auto mode, the recording resolution, audio mode and system audio as
settings, the ready check, the pipeline for snapshot releases and
releases, and the recording core (recording, recording folder,
recording manifest, problem, status window, screen file, screen
identity, settle time, screen check, tick, timecode, audio track,
audio file, guide track, clock drift; D45, D49), labels (D55), the
banner, the recording log and the error detail (D64), the timeline file
(D68), the level meter, the input volume and no audio (D69), cameras,
camera files and the camera mode (D74), the orientation (D76), the audio
delay and the lag (D77, D80), recovered (D78), the picture delay, the
audio input delay, the system audio delay, the calibration run, the
region, the following delay, the quiet rise, the calibration file and the start gate (D94), the start cues, and the end-to-end
tests' first named scenarios, with the restore file, virtual screens and
the test tone (D63).

## Multi Screen Recorder

This product: the app and its command line for macOS. The repository is
`multi-screen-recorder-macos`; the bundle ID is
`org.schapiro.multiscreenrecorder`.

## Tagline

The product's promise, always shown as two lines: "Every screen, all
audio." and "Keeps going when things change." Shown in the app's
header and on the homepage; where one line is needed, the two joined by
a space (D55).

## Banner

What `msr check` and `msr record` print first, then an empty line: the
product's name with the version as `msr version` shows it and the build
date, the commit's date in UTC (`Multi Screen Recorder 0.20261116.42
(9dc9443), built 2026-11-16`), and the homepage's address
(`AppVersion.banner`).

## Former upstream

`UBA-PSI/psi-screencapture-macos`, the MIT-licensed project by Dominik
Herrmann (PSI chair, University of Bamberg) that this one started from.
Not a source of merges in either direction (D16).

## Reference implementation

The former upstream's code, used only to learn from; this project's
code is written from scratch (D1).

## Recording

Everything captured between Start and Stop: one or more screen files
and audio files, in one recording folder.

## Recording folder

The folder holding one recording, named by its local start time. A
recording claims it by creating it (D20).

## Recording manifest

`recording.json` in the recording folder: the settings, every file with
its start on the shared clock and its state, the events and the
problems, and once finalized its end and result (D20, D46).

## Recording log

`recording.log` in the recording folder, beside the recording manifest:
every event, every problem with its full error, and the detail lines,
one line each, appended and never rewritten, synchronized to disk after
each event and problem; written by every recording, in the app and in
`msr record` (D64). Not the unified log, which is macOS's.

## Timeline file

`<recording folder name>.otio` in the recording folder: a derived
OpenTimelineIO file, plain JSON in the form DaVinci Resolve exports, that
puts every file of the recording on one timeline by its timecode, with a
marker per event and a first marker that says the resolution to set. Written
whole at Stop and by `msr timeline`, never read back (D68).

## Detail line

A line about what the recorder did or read during a recording or the
ready check, beyond the events and problems: the starting situation at
the head of the recording log (the app, macOS and the Mac model, the
effective settings, "What will be recorded" and the ready check), the
tracker's actions, the screens as read, files started and ended, the
ready check's facts, the clock drift block and the gaps, and the
`capture` lines about a screen capture's frames and its writer's inputs
(D66). Always in the
recording log, as `detail <category>: …`; with `--debug` also on
standard error, except the starting situation, which `msr record` has
printed already (D64).

## Problem

Something that went wrong in a recording: a line on standard error in
`msr record`, a line in the recording log, and an entry in the
recording manifest's `problems` with its time and full error (D46,
D64); a red line in the status window, the Dock badge's "!", a bounce
and the result `problems` only once its call to action was given (D78,
D84, D91).

## Call to action

What a person has to do about a problem, by its kind (`CallToAction`,
D84): free up disk space, grant the permission, unplug and plug in the
device again, report it, or stop and start the recording again (or
replug) and report it; a kind without one is logged and listed in the
recording manifest but never shows a line in the status window, bounces
the Dock icon, sets the badge, counts in the status line or makes the
result `problems` (D91). A source that
fails gets its call to action only once it lasted 10 s without coming
back, or once its failures add up to 10 s (D91); one still failing at Stop makes the recording ask to report it.
Only a call to action that includes "report it", or lost data, makes
the recording ask to report it: `msr record`'s `Report it:` line and
the app's notice at its next start. Not "action", which is a step a
tracker asks the recorder to carry out.

## Ended

A problem that is over while the recording goes on: its line in the
status window says how long it lasted, when it began and how it ended:
`recovered`, `then disconnected` when its source went away, or `stopped`
when its capture ended without recovering and without a disconnect
(Stop, out of the camera mode, the camera suspended, or the capture
ended by a failure) (D78).

## Recovered

A problem that ended because its source works again, such as a camera
stall whose frames came again or a failed screen whose next file
started; one of the endings of an ended problem (D78).

## Error detail

An error with its full chain: its domain, code, description, failure
reason and recovery suggestion, and the error detail of every
underlying error. One line of it is the `error` of an event or problem;
the whole is its `errorDetail` in the recording manifest (D64).

## Status window

The small window of a running recording, opened by a click on the Dock
icon or by Quit, in the app and in `msr record`: what is recorded, the
data written, each audio source's level meter and an audio input's
input volume (D69), the problems, and Stop and Continue (D46).

## Status line

The one line `msr record` redraws once a second on standard error when
that is a terminal: the count of problems whose call to action was given
and that have not ended, when there are any, then the
recording time, the size written, the files and the free space, the CPU
use and the sources being recorded, in that order. Not the window's own
line below its table.

## Crash report

The `.ips` file macOS writes when `msr` quits unexpectedly, in
`~/Library/Logs/DiagnosticReports`; the app offers to report it as a
GitHub issue (D40) if it is the app's own, its `msr` inside a bundle
named `Multi Screen Recorder.app` (D70).
Its text copy is the `.txt` copy the app makes in `Crash Reports` beside
the state file, because GitHub refuses `.ips` attachments.

## State file

`~/Library/Application Support/Multi Screen Recorder/state.json`: what
the app remembers between starts, written by the app and, at Stop, by
`msr record` too (the last offered crash report, and
the last recording's folder, whether its problems are to be told and
whether they were, D64, D84), kept
apart from the settings file because the person never edits it (D40).
Read per entry; one with a damaged entry or one that cannot be read at
all is set aside (a set-aside file), and the cleaned or a fresh one
takes its place (D95).

## Restore file

The end-to-end driver's file of what a run changed, read by `restore`;
called "state file" in D38.

## Screen

A monitor the Mac shows a picture on, built in or connected, by any
port. Apple's APIs and System Settings call it a display; this project
says screen everywhere else (D55).

## Label

What a recorded source is called in its file names, its reel name, its
track names and the terminal's tables (the window shows an icon for
the kind instead of the word):
`Screen <n> - <name>`, `Camera <n> - <name>`, `Audio <n> - <name>`,
or `Audio 0 - System` for the system audio. The numbers count per kind from 1 in order of
appearance in the recording, and a source keeps its number when it
comes back (D55).

## Screen file

The video file for one screen, with its timecode and its guide tracks
(D31).
A screen that disappears or whose stream fails ends its screen file;
a new one begins when it is back. A screen whose frame size changes
also ends its file, and a new one begins after the settle time (D30,
D45). Sleep, mirroring, a writer too far behind and the screen check
end it too.

## Camera

A video device AVFoundation lists on the Mac. A real camera is built in
or connected by cable. An iPhone camera is a Continuity Camera or Desk
View, or connected by Continuity Capture. A virtual camera is made by
software, such as OBS Virtual Camera, and often carries a copy of a
screen or of another camera (D74).

## Camera file

The video file for one camera, made exactly as a screen file: the same
tick grid, timecode and guide tracks, no audio of the camera's own, its
frame size its chosen format's size fitted, as a screen's, into the
recording resolution's box, limited to 1920×1080 unless `limitCameras` is off: of the formats at 30
fps, of any aspect ratio, the one that records the largest size, and of
those the smallest; for a camera another app uses, the format it runs
in; for a camera that offers its size in both orientations and delivers its
picture boxed in the other one, that other orientation (D76). Another app changing that to another frame size starts a new one. Its tick waits up to the decision delay, 0.5 s after its middle, for a frame captured after its middle. A camera
that disappears, is suspended, delivers no frames for 10 s, or whose
stream or writer fails ends its camera file; a new one begins when it is back;
a stall does not end it (D74).

## Orientation

Whether a frame or a picture is portrait, landscape or square. A camera
that offers its size in both orientations (W×H and H×W) and delivers its
picture boxed between black bars in the other one is turned to that
orientation, with the event `camera orientation changed` while recording
(D76).

## Stall

A camera that delivers no frame for 2 s while recording: its camera file
goes on, repeating its last frame, until frames come again (events
`camera stalled` and `camera stall ended`) or, after 10 s, the stream
counts as failing. It has no call to action: it shows nothing and
leaves the result `ok` (D74, D91).

## Camera mode

Which cameras are recorded, a slider of four steps: None (`none`),
Default camera (`default-camera`, the default camera if it is real), All
real (`real`, every real camera) and All (`all-cameras`, virtual and
iPhone cameras too). All real is auto mode's camera mode and the default
(D74).

## Video file

A screen file or a camera file: what the two share in the code (the
writer, the ticks, the end of a file).

## Screen identity

What a recording knows a screen by: the UUID macOS gives it, never
its display ID or its name (D45).

## Settle time

How long a screen must stay unchanged before its stream starts or
starts again, so that quick mode changes make no burst of short screen
files (D45).

## Screen check

The check of every frame that it shows its own screen, by the screen
rectangle ScreenCaptureKit attaches to it; a frame that fails is never
written (D45).

## Frame size

The size a screen file is recorded at: the screen's looks-like size
fitted into the recording resolution box, each side rounded down to an
even number (D11, D25, D30, D44).

## Tick

One of the instants, 1/30 s apart from the recording's start, at which
every screen file and every camera file gets a frame (D11, D21, D74).

## Tick middle

Half a tick (1/60 s) after a tick's time. A tick shows the newest frame
captured at or before its middle, so a frame first shows at the tick
nearest its capture time, the earlier one when it lies exactly at a
middle; a tick is decided once its middle has passed (with a camera's
decision delay, counted from its middle). Frames keep their own capture
times.

## Common start

The moment from which a recording's screen files, camera files and
audio files start, each at its first tick at or after it, so that they
start together: the first moment every source expected before it has
delivered (an audio input's silence counts) or ended, and 3 s have
passed, at the latest 10 s after t0. Until then video keeps its newest
frame and audio its last second, so a screen file starts with the frame
held; a source that delivers only later starts its file at
its own first tick, and an audio input without sound starts its file
with its sound (D69). Not the recording's start, t0 (D94).

## Shown time

The length of a recording as a person sees it: the status line's time,
`msr record`'s `Recorded` time and `--duration` count from the common
start, 0 before it, and so does a recording stopped before it. Not the
times in `recording.json`, the recording log's `+N.Ns` offsets and the
timeline file, which count from t0.

## Start gate

What decides the common start and holds every file back until it (D94).

## Start cues

What a recording started with Start or `msr record` shows on the
recorded screens, a calibration run not: the starting sign, then the
green dot (`StartCues`).

## Starting sign

"Starting the recording…" centred on every recorded screen from Start
until the common start; a screen file holds it for up to about 0.2 s,
as it starts with the frame held from before the common start. Not the banner, which `msr
check` and `msr record` print.

## Green dot

A green dot centred on every screen recorded at the common start, for
2 s; the screen files hold it on purpose, as the sign that the screen
is included. A screen added later shows none.

## Decision delay

How long after its tick middle a camera file's tick waits for a frame
captured after its middle before its frame is chosen: 0.5 s; a screen
file's tick has none (D74).

## Placed late

A frame that arrived after its tick was decided and was shown on a later
tick, counted in a detail line at the camera file's end (D74). Not the
same as a frame repeated for lateness (`framesRepeatedForLateness`): a
tick written late because the writer was not ready, with the frame of
its own middle (D11).

## Timecode

The time-of-day track in every screen file, camera file and audio file, by
which an editor places files on a timeline (D21, D31).

## Audio track

One track in an audio file: one channel of an audio input, mono, or
the system audio, stereo (D22, D31).

## Audio source

A device whose sound is recorded: a microphone or other audio input, or
the system audio.

## System audio

What the Mac plays. A separate switch, independent of the audio mode.

## Audio mode

Which audio inputs are recorded, a slider of four steps: None (`none`),
Default microphone (`default-microphone`), Wired (`wired`) and All
(`all-inputs`). The default microphone is recorded in every audio mode
but None, whatever it is (D44).

## Wired

The audio mode Wired records the default microphone plus every audio
input that is built-in or connected by cable (built-in counts as wired):
built-in, USB, FireWire, PCI, Thunderbolt, HDMI
and DisplayPort, as Core Audio reports the transport type. Bluetooth,
Bluetooth LE, virtual, aggregate, AirPlay, Continuity Capture, an
unknown transport and one that cannot be read are not wired. Auto mode's
audio mode, and the default (D44).

## Auto mode

The setting `auto`, on by default: every screen is recorded at Native,
the audio mode is Wired and the camera mode All real, whatever the
three sliders (`resolution`, `audioMode`, `cameraMode`) say; system audio, the output folder and the rest stay as
set. The sliders' defaults are auto mode's choices, so turning auto mode
off changes nothing until one is moved. In the window the switch "Auto"
grays out the sliders, which then show Native, Wired and All real; on the command line `--auto` forces it for one run
(D34, D44).

## Audio file

The file for one audio source, beside the screen files: a recorded
audio input's audio tracks, one per channel, or the system audio's one
audio track, with its timecode. It starts when the source appears and
ends when it disappears or its channel count changes, which starts a new
one; an audio input's starts only with sound and ends at no audio (D69).
Its samples sit on the tick grid by their count: a gap in the
audio up to 1 s is filled with silence, a longer one ends the file and
starts a new one (D31, D46, D49).

## Guide track

A track in a screen file or a camera file for playback and waveform sync only:
"Audio inputs", one mono mix of the recorded audio inputs (each averaged
to mono, summed at unity gain, through a soft limiter; D52), or
"System audio", stereo; the two are never mixed together. Which ones a
screen file has follows from the settings alone; a missing source is
silence in its guide track (D31). It ends with its screen file's video
(D51), unless the file ended by a failure, or the samples for its last
mix were no longer there or the writer did not take them in time,
which is told as a problem. "Audio inputs" is mixed 1 s behind and
places each audio input earlier by its audio delay, less the smallest
of those it mixes; the anchor is in it from the start, another input
only once its file has an audio delay, an input whose file ended keeping
its place until its capture ends (D80). It mixes every input with an
audio delay unless they lie further apart than 0.8 s; then the largest
set within 0.8 s of each other, on a tie the reference's, decided afresh
each time; an input left out says so in its status row only (D90).

## Level meter

An audio source's bar in the status window: the sample peak of its
incoming buffers in dBFS on the scale from −60 to 0, with a peak hold
of 1.5 s, red from −1 dBFS, drawn 10 times a second while the window is
open (D69).

## Input volume

An audio input's own volume in macOS (macOS's word, in its Sound
settings), the one its knob or another app changes, 0 to 1: the status
window's slider sets it where it can be set, for every app on the Mac.
Not "gain", which is the guide track mix's (D52, D69).

## No audio

An audio input that delivered only exact zeros for 10 s: its audio file
ends and its State says `no audio` until its sound returns, which starts
a new audio file. Not a problem, unless its zeros began within 10 s
after a gap of the same input: then it is broken by those gaps, a red
problem until its sound returns (D81). The system audio never has no
audio (D69).

## Clock drift

How far an audio device's clock runs from the shared clock, in parts
per million: positive when it runs fast (more samples than the shared
clock's time), negative when slow (D49). It is measured from when the
device's buffers arrive and corrected: every audio source's sound is
resampled continuously so its sample count follows the shared clock.
The recording manifest gives each audio file's clock drift at the
file's end as `clockDriftPpm` (D57; under D49 it was measured over the
whole file) and the sound the correction added as
`clockDriftCorrection`.

## Sync

The status window's column for an audio input's audio delay (the system
audio has none): `reference` for the anchor's file, `in sync` for one
whose audio delay is measured or carried over, `calibrated` for an input
with a calibration in the guide track, `syncing…` before it has one, `no
clear sound`, `calibrate again` for a calibrated input whose calibration
no longer fits the mix (not in the guide track), or `out of sync by 950
ms` for a synced input beyond the limit (not in the guide track). The placement in ms is in the row's mouse-over. Clock drift is
its own column: the drift, with the clock drift correction so far in the
mouse-over.

## Audio delay

How much later an audio input's sound arrives than the anchor's,
negative when earlier, beyond what its clock drift explains; measured
while recording by cross-correlation against the reference: the anchor
at first, the reference in use while its capture runs and it is not in
no audio, else the input it moved to, its own audio delay turning the
lags into ones against the anchor; the reference stays with the input
it moved to (D77, D80, D85, D90).
A file's audio delay is set by its first
counted window, once more by the median of its first 3, then only by the
median of the latest 60 s, each time only beyond a frame (D80); a new
file of the same input starts with the earlier file's, carried over.
Written as the audio file's `delays`, one entry per change of its own,
rewritten with hindsight at Stop (one entry per stretch between the
changes of the 60 s rule and of the reference); the anchor's files list
0, and the anchor's file being written, measured once the reference is
another input, may then list more after it. The "Audio inputs" guide track places the
file's sound earlier by it less the smallest of the inputs it mixes, the
timeline file by it less the smallest of the files' latest; the audio file itself
is unchanged.

## Anchor

The device every audio delay of a recording is against: the first
audio input whose file is written, its files' audio delay 0 while it is
the reference, the default microphone or not; once the reference is
another input, its file is measured like any other input's (D85, D90).
When the reference moves to an input without an audio delay (D80),
also on a reference miss's start-over (D90), that input becomes the new
anchor, every input then starting over; so a near-silent input 1 hands
the anchor on at the first measurement in which two other inputs share
sound.

## Reference

The audio input whose newest file every other input's sound is
measured against for its audio delay (`AudioDelays.referenceDevice`):
the anchor at first, kept while its capture runs and its newest file
did not end on no audio; then the lowest-numbered input being written
that has an audio delay, which it stays with, the anchor's returning
file not taking it back (D80, D85). Chosen by what the inputs hear,
never as the default microphone, which macOS moves on its own: a
reference miss moves it by the other inputs' counted windows against
each other, if any (D90). Not the "Reference implementation" above.

## Reference miss

A measurement with no counted window against the reference while
another input being measured had sound (D89). It correlates the other
inputs with sound pairwise; with no counted pair, nothing moves. Else
the reference moves to the input with an audio delay the most others
count against, a re-base keeping every audio delay; with none such, to
the input the most others count against, starting every input over,
but only when its group outnumbers the anchor's group (D90).

## Anchor's group

The anchor and each other audio input being written with 2 counted
windows since the anchor became the anchor (`audioDelayGroupWindows`):
a reference miss starts over only for a bigger group, so one stray
counted window, as a burst on an empty line-in gives, proves nothing
(D90).

## Lag

One window's measurement of an audio delay: how many seconds a file's
sound is later than the reference's in the latest 10 s
(D77). Counted lags set a file's audio delay (D80).

## Counted window

A window of an audio delay measurement whose match is clear enough to
count, its peak of |correlation| at least 12 times its median (D77):
only counted windows give a lag.

## Basic sync

What every recording does on its own, with no calibration run: every
file starts at the common start and ends at the stop moment, the audio
inputs are lined up live in the guide track by their audio delays, and
cameras and microphones are recorded as they come. A camera or audio
file of `recording.json` says `"calibration": "basic"` (D94).

## Full calibration

Basic sync plus the delays a calibration run measured (the
picture delay, the audio input delay and the system audio delay),
applied in the files: an optional, recommended upgrade, with no
regression for a person who never runs it. It is per source: a source is
on full calibration when its value is in the calibration file and
applied, else on basic sync. "Calibrated" always means on full
calibration; the file entry says `"calibration": "full"`, and the start
window's "Full calibration…" button runs it (D94).

## Calibration level

A recorded source's state of calibration, one of four: full calibration
(its value is in the calibration file and applied), setup changed (a
camera calibrated in another format: basic sync, the earlier value not
applied), basic sync (never calibrated), or heard nothing (an audio
input the last calibration run heard no calibration tone from: basic
sync, not measurable). Per source; the button's and the summary line's
state over all sources is the calibration summary. Not the loudness
level.

## Calibration summary

What the start window's "Full calibration…" button's tint and the first
line of the "Calibration" section of `msr list` and `msr check` say about
all recorded sources: full when every source a run can measure is on full
calibration, partly full or basic when one never was, setup changed when a
camera was calibrated in another format and every other source is on full
calibration. An audio input that heard no calibration tone at the last run
is not measurable (`"measurable": false` in the calibration file, with no
delay) and is not counted; a later run that measures it replaces that. A run
writes that only when another audio input of the same run was calibrated,
which proves the tones were audible; a not-measurable entry never replaces
one with a delay.

## Lid closed

A laptop's lid closed, read from IOKit's `IOPMrootDomain` property
`AppleClamshellState` (a Mac without a lid reads open): the built-in
camera (transport type built in) and the internal microphone (Core Audio
UID `BuiltInMicrophoneDevice`, `RecorderValues.internalMicrophoneUID`; the
headset jack's input is built in too and stays) are then
left out of the recording like a suspended camera, shown `(lid closed)`,
with no problem; they join when the lid opens, as a plugged-in device
would. The lid closing or opening during a recording is the event
`lid closed` or `lid opened`, informational: not a problem and not a
failure.

## Halfway delay

A camera's flash's time, where its brightness crossed halfway up
between a frame and the one before (`halfwayCrossing`), less the time
the earliest screen file shows the same flash, on the frames' capture
times; a calibration run's camera value is the median of these plus
half the camera's frame interval (see picture delay). The VM's truth for
the test camera is a halfway delay too, judged against the saved value
less half a feed frame.

## Picture delay

How much later a camera's picture arrives than the host clock says it
was captured, in seconds, measured by a calibration run for a camera in
the format it is recorded in: the median of its flashes' halfway delays
(each flash timed where the brightness crossed halfway up, between a
frame and the one before) plus half its frame interval (as it
delivered its frames in the run when slower than the 30 fps ticks,
otherwise one over the frame rate the recorder sets for that format:
30 fps where the format allows it, otherwise its rate closest to 30),
so its flashes land on
their sound on average. The 0 to 400 ms a calibration run keeps applies
to that saved value. Measured against the screen files' flashes: the
screens, whose frames the host clock stamps, show a flash a frame or two
after its aimed time, unevenly, and the camera sees what they show. A
screen file's flash counts only up to 0.1 s after its aimed time; with
fewer than 6 flashes in the screen files, or the earliest and the latest
screen file showing them more than 1.25 frames apart (the median over
the flashes), no camera is calibrated. A
calibrated camera's frames are stamped earlier by it; it is the camera
file's `pictureDelay` in the recording manifest, null when the camera
is not calibrated (D94). Not the audio delay.

## Audio input delay

How much later a microphone's sound arrives than the host clock says,
in seconds, measured against the host clock by a calibration run. It
puts a calibrated microphone's audio on the host clock: it is placed
earlier by it as it comes, so its file starts with the sound of the
common start; the shift applied is the audio file's `audioInputDelay`
in `recording.json`. Not the audio delay, which is between audio inputs, measured while recording (D94).

## System audio delay

How much later the system audio's sound arrives than the screens'
pictures of the same moment, in seconds, negative when earlier:
measured by a calibration run as the median of each calibration tone's
time in the system audio file less the time its flash appears in the
screen files (the earliest showing it, up to 0.1 s after its aimed
time; with fewer than 6 flashes there, none is kept), kept at -100 to
200 ms. A calibrated system audio is
placed earlier by it as an audio input is by its audio input delay; the
shift applied is the system audio file's `systemAudioDelay` in
`recording.json` (D94). Not the audio delay.

## Calibration run

`msr calibrate`, or the start window's "Full calibration…" button and
its wizard: the recorder records the settings' sources into a throwaway
folder while every screen flashes white 10 times, with a countdown to
the run's end, and the default output plays a calibration tone with each
flash, then the picture delay of each camera, the audio input delay of
each microphone and the system audio delay are measured and merged into
the calibration file. A value needs at least 6 of the 10 signals (flashes and calibration tones) agreeing
either way of their group's center, or, for a camera's flashes, within a span of at most 1.25 frames
(both its frames and the screen files' timed at their capture times): within one frame of the recording, 1/30 s, for the system audio's
calibration tones against the screen files' flashes, within half
a frame, 1/60 s, for a microphone's calibration tones, timed to the sample; the result, a table with a row
per source, says how many agreed. A source not
measured keeps its earlier value (D94). The run's recording starts before
the signals, with the wizard's opening or before `msr calibrate`'s prompt,
and keeps rolling into them; its files are measured from the moment the
screens went black on.

## Camera preview

The calibration wizard's live picture of a recorded camera: the frames
that camera's capture in the calibration run's recording delivers, so a
camera the recorder turns (D76) or restarts shows on; black until its
first frame, shaped like the frames it shows (D94). The recorder hands it
each camera's frames through its camera frame tap (`Recorder.CameraFrameTap`),
until Calibrate.

## Wait limit

How long a calibration run's recording may run before its signals, at
`msr calibrate`'s prompt or in the wizard's camera preview: 10 minutes
(`calibrationWaitLimit`), as about 6 GB an hour go to the boot volume's
temporary folder; then the run stops by itself and its folder is
deleted (D94).

## Flash

One of the 10 white screen flashes of a calibration run, as a camera
file's or a screen file's frames show it: the first rise of the mean
brightness (0 to 1) within the aimed time's search window of at least
the rise needed within 3 frames, measured from the frame in it that
climbs the furthest within 3 frames, to a top at least the rise needed
above the brightness just before the search window (a camera's auto-
exposure can dip after a flash and rebound as far, later, but only
climbs back to where it was); its time is the first frame at least
halfway up the whole rise, on the frames' capture times, in a camera
file placed between that frame and the one before where it crossed
halfway up (a single-frame jump halfway between them); a slower drift
is no flash (D94). A screen file's brightness is the whole
picture's; a camera file's is that of the regions it sees the flashes in
(see region). The rise needed is 0.04 for a screen file; for a camera, 4
times its quiet rise, at least 0.01.

## Quiet rise

How far a camera's brightness rises between a calibration run's flashes:
the 95th percentile of its rises within 3 frames over the frames after
one flash's search window and before the next one's, never before the
first flash or after the last, where the screens go black and come back.
A camera needs a flash to rise 4 times its quiet rise, at least 0.01: a
still picture shows a flash of a few brightness levels, a restless one
(a BRIO's auto-exposure, a moving page) needs more (D94).

## Following delay

The delay at which a camera's brightness (a region's, the whole
picture's) follows a calibration run's flashes, used to choose the
regions its flashes are timed in, never kept itself: the earliest delay
at which at least 6 of the 10 rise at least the rise needed (see flash)
within 3 frames, halfway up within 2, to a top as far above the
brightness just before the search window, with no frame between more
than a quarter of the rise needed below it, and fall at least halfway
back after their top within 4 frames of the halfway frame, as a flash of
0.1 s does (the owner's Osmo is at that limit: of its single regions'
flashes, 23 of 790 took 5 to 7 frames at 20:54 and 21 of 561 took 5 to
6 at 21:25, and a camera falling back later sees no flash), while at no
delay more than 3 frames away a rise passing these same rules reaches a
quarter of their median rise: where someone moves or a lamp flickers,
the brightness rises at other delays too, an auto-exposure's rebound
climbs out of a dip, and a person reacting stays brighter longer. The
delay kept, the picture delay, is the one the flashes found in the
chosen brightness agree on against the screen files' flashes. The
camera is refused when, against the aimed times as the following delay
is, at least 6 of those flashes agree on a delay more than 1.25 frames
from it; with fewer than 6 agreeing no delay is kept anyway (D94).

## Region

One of the 16 by 9 parts a calibration run reads a camera file's picture
in, numbered row by row from the top left; its brightness is the mean of
every 8th pixel of every 8th row within it. A camera facing a person
sees a screen in a few regions only, so its flashes rise far there but
little in the whole picture. A region follows the flashes at its
following delay. Of the regions following first, within a frame of the
earliest, the camera's flashes are found in the mean brightness of those
whose strength, their median rise at the flashes over their own rise
needed, is at least half the strongest one's, or in the whole picture
when it follows them as early and shows them at least as strongly. The
camera is refused when no part of the picture follows the flashes (it
saw no flash), when the mean of the regions kept does not follow them
(it saw them unevenly; the chosen brightness is then the strongest of
those regions), or when a fainter follower, a part following them with
half its rise needed, follows them more than half a frame earlier, regions
following later show them more strongly, or the chosen brightness's
flashes agree on a delay more than a frame from its following delay (it
saw them at two delays): a reaction, a blink or a rebound may be what
follows first. "A frame at most" is 1.25 frames and "more than half a
frame" 0.75: safe against float rounding, and the lead limit catches a
blink starting about a frame after the flash; as the aimed times are off
the ticks, two such delays differ by any amount, and a small residual
of such blinks passes, a frame late (2 of 60 in the review's lab). A
camera refused is never calibrated;
its row shows how many flashes of the chosen brightness agree (D94).

## Calibration tone

The sound a calibration run plays with each flash: a sweep rising from
600 to 2400 Hz over 120 ms at 0.3 of full scale, with raised-cosine
edges of 5 ms. A microphone's sound is searched for it by its shape
(normalized cross-correlation, a match of at least 0.3), so a cough, a
key press or an echo is not taken for it; its onset is what the audio
input delay is measured by. One definition is both played and matched;
played only on a built-in or wired output (D94).

## Run-on

After the stop moment, a source's capture runs on until its signal of
that moment has come in, plus a margin of 200 ms: a calibrated audio
input by its audio input delay, every camera by half a tick (the last
tick's middle) plus its picture delay, if it is on full calibration. Its file still ends at the stop moment; the run-on only
lets the last stretch be real sound and pictures, not silence or a
repeated frame.

## Calibration file

`calibration.json`, beside the settings file: the picture delay of each
camera per format, the audio input delay of each microphone and the
system audio delay, each with its day; an entry that does not decode or
has a value outside what a calibration run keeps is dropped and named
once; a file with a dropped entry, or one that cannot be read, is set aside (see
"Set-aside file"). A recording reads it at its start (D94, D95).

## Set-aside file

A file of ours (settings, state, calibration) that cannot be read, or
holds an entry that cannot, renamed beside itself to
`<name>.set-aside-<yyyy-MM-dd-HHmmss>` (`-2`, `-3`… when that name is
taken), never deleted: for a file with a dropped entry its bytes are written
aside and the cleaned file replaces it; an unreadable file is renamed aside
and a fresh start takes its place (the settings file: renamed, nothing
written until a person saves). The program says once where the old file is
(D95). A settings key or value not understood is only named and stays in the
file until the next save, which writes only what this version understands;
the file is not set aside for it (D44). A save of the state or calibration
file likewise writes only the entries it understands.

## Recording resolution

The maximum box a screen's looks-like size is shrunk to fit: 4K,
1440p, 1200p, 1080p or 720p, turned upright for a portrait screen, or
Native, which has no box. It never enlarges the picture (D11, D25, D44).
Or None (`none`), first on the slider, which records no screen and no
camera: audio only (D62, D74). Said in full, "the recording resolution None", as the audio
mode has a None of its own.

## Audio only

A recording at the recording resolution None: its audio files and
`recording.json`, no screen file, no camera file and so no guide track.
The screens and the cameras are not recorded; a recording that would record neither a screen nor any
audio source does not pass the ready check (D62).

## Native

The recording resolution without a box: the size macOS shows as "looks
like" for the screen, never the size it is drawn at (D44).

## Looks like

macOS's word for a screen's size in points, as in System Settings ›
Displays; a column of the table. What Native records (D44).

## Drawn at

The screen's size in pixels, which a HiDPI mode makes larger than its
looks-like size; a column of the table. Never recorded (D44).

## Not recorded

A source the settings or its own state leave out of a recording: shown
dimmed in the window, without a number, with `-` for GB/h max (and for
Records at, for a screen at the recording resolution None and for a
camera), and, for an audio input or a camera whose own rule leaves it
out, the reason in parentheses after its name (`(virtual)`, `(Continuity Camera)`, `(no Camera permission)`, `(no device
ID)`, `(no format)`, `(suspended)`; D59, D62, D74).

## Ready check

The check before Start: the permissions the recording needs, the
screens (at least one, each readable; at the recording resolution None
only with the system audio, which needs a main screen), the chosen audio sources, that something is recorded at all,
the output folder (created if missing, and written to), and free disk
space there for the required recording hours (D14, D28, D62). `msr
calibrate`'s ready check adds the screen being unlocked, as no window
shows over the lock screen (D94).

## Required recording hours

The setting `requiredRecordingHours`: how many hours of recording the
free disk space in the output folder must hold for the ready check to
pass (D27).

## Snapshot release

The installable build a PR publishes, for trying the change before it
is merged (D4).

## Release

The GitHub release published by each merge to `main`, except a merge
that changes only Markdown files, which publishes nothing (D4, D23, D42).

## v1

The first version the owner declares fit for their own use, once it
passes the v1 gate in `backlog.md`; versions before it are 0.x.

## User's Mac

The only environment the software runs in (D7).

## Homepage

`multiscreenrecorder.schapiro.org`: a Hugo site in `homepage/` on
`main`, built and served by Cloudflare Workers Builds (D53, which
replaces D7's GitHub Pages branch).

## End-to-end test

An automated test that runs the app, built or published
(`scripts/end-to-end-test`, or with `--release` or `--snapshot <n>` the
app of that release, D72), through a recording in a tart
VM on a Mac (a manual step, D67) while
screens and audio inputs change, and examines the recording folder
afterwards. Designed in
[design/end-to-end-tests.md](design/end-to-end-tests.md) (D37). Not an
acceptance test, which a person carries out for the v1 gate.

## Scenario

One end-to-end test: a recording, the events fired while it runs, how
it stops, and the assertions after it
([design/end-to-end-tests.md](design/end-to-end-tests.md)).

## Virtual screen

A screen that exists only in macOS, made by the end-to-end tests'
device helper through Apple's private `CGVirtualDisplay` interface; it
disappears when the helper's process ends.

## Loopback device

An audio device whose output comes back as its input, such as BlackHole
2ch: the end-to-end tests play the test tone into it and record it as
an audio input.

## Test tone

The known sound of the end-to-end tests: a 1 kHz tone at −20 dBFS peak
with a click at the start of every second, played into the loopback
device.

## Test camera

The end-to-end tests' camera, a camera extension installed only in the
end-to-end VM: "MSR Test Camera" (USB, so auto mode records it), "MSR
Test Camera Virtual" (virtual) and the feed device. The driver feeds it
the VM's own screen in feed frames, at a feed delay drawn from the seed
([design/vm-test-devices.md](design/vm-test-devices.md), the authority
on the test devices).

## Feed frame

A frame the driver writes into the test camera's feed device, one
every 1/30 s, numbered from the feed's start by its frame counter; not
a tick, which is the recording's.

## Feed delay

How far in the past the screen a feed frame shows is: the feed frame
stamped t shows the screen as it was at t − the feed delay, drawn from
the seed. Not the picture delay, which is what a camera's calibration
measures; the test camera's picture delay is the feed delay plus the
feed's own capture lag plus half the feed's frame interval (1/60 s), as
for any camera.

## Feed device

The test camera's device the driver writes frames into, "MSR Test
Camera Feed": an input stream only, not listed by AVFoundation, a
device of its own so the test camera does not count as in use by
another app.

## Frame counter

The feed frame's number in 16 black and white blocks the driver stamps into
each frame it feeds the test camera, read back from the camera's file
to find a repeated or missing frame.

## Audio relay

What makes the test microphone: the end-to-end driver takes the VM's
system audio through a Core Audio tap and plays it into the loopback
device after the relay delay, with a microphone effect.

## Test microphone

The end-to-end VM's microphone with a known audio input delay: the
loopback device BlackHole 2ch as the recorder records it, fed by the
audio relay; its true audio input delay is the relay delay plus the
tap offset ([design/vm-test-devices.md](design/vm-test-devices.md)).

## Relay delay

How long after the tap heard a sound the audio relay plays it, by the
devices' time stamps, drawn from the seed; the loopback device's audio
input delay is it plus the tap offset.

## Seed

The number every random draw of an end-to-end run comes from (the
feed delay, the relay delay, the scene and microphone effects);
`--seed <n>` replays a run. Each scenario draws from its own stream of
it.

## Scene effect

What a calibration scenario does to the test camera's picture so a
calibration rule latched on to a clean picture is caught: motion,
flicker, a reaction after each flash, a lagging picture, an exposure
dip, a dark or a lit room.

## Microphone effect

What the audio relay does to the sound it plays: clean, noise, a low
level or silence.

## Tap offset

How much later the audio relay's tap stamps a sound than the default
output plays it, measured each calibration run from the relay's marks:
a few clicks another process plays at known output time stamps. The
audio input delay's truth is the relay delay plus it.

## Flash helper

A process of the end-to-end driver that flashes the main screen white
and plays the test tone's clicks on the default output while
`calibration` records, so a flash and a click can be lined up across
the recording's files.

## Rig

The end-to-end VM's test devices (the test camera, its feed device, the
loopback device, the audio relay, the flash helper) and the driver's
own checks of them, as opposed to the recorder under test. A problem is
"the rig's" when the evidence of these, not the recorder's files alone,
shows it ([design/vm-test-devices.md](design/vm-test-devices.md)).

## Slip

A block of the audio relay's time stamps that starts more than 1 ms
from where the block before it ended; the relay counts them and keeps
the largest step. One beyond half a frame (1/60 s) is the rig's
evidence that a shifted tone is the rig's (`AudioShift.rigMoved`); a
slip alone no longer leaves the run's microphone unjudged, only the
relay's sounds' delays lying more than half a frame apart do
(2026-12-06).

## Extra run

A calibration run `calibration` makes before its recording, beyond its
two, when the last run's microphone was skipped on the rig's evidence
(`rigMoved`, a varied relay delay, or the marks before it not heard
alike) and nothing has
failed; at most 2, each judged like any run
([design/vm-test-devices.md](design/vm-test-devices.md)).

## Extra recording

A recording `calibration` makes again, with the same calibration, when
its recording's click line-up or played clicks were skipped on the
rig's evidence during or just before it (the relay's sounds' delays
apart, a shifted click with `rigMoved`, or, for the click line-up only,
the marks before it not heard alike) and nothing else failed; at most
2, each judged in full ([design/vm-test-devices.md](design/vm-test-devices.md)).

## Played clicks

The VM check of the recording after `calibration` that judges each
click in the loopback device's file against the time the flash helper
played it, within half a frame either way, the file placed by its
`started` and `start` in `recording.json` (not its timecode, which
rounds the start to a frame); skipped on the rig's evidence like the
click line-up, except that marks not heard alike do not skip it, as it
needs no tap offset ([design/vm-test-devices.md](design/vm-test-devices.md)).

## Not run

A scenario the end-to-end driver did not run because the host was busy
(`not run: host busy`): nothing was judged, so it is neither a pass nor
a fail. A run exits 3 when no scenario failed and at least one was not
run; other scenarios of it may have passed. The host gate before the VM
is cloned (`msr-end-to-end wait-for-quiet-host`) waits up to 600 s and
says the same for the whole run.

## Error class

A kind of thing that goes wrong with a recording, such as a file lost
or a wrong picture; the end-to-end tests are organised by it.
