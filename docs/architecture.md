# Multi Screen Recorder — architecture (current state)

A reliable multi-source screen and audio recorder for macOS. It
captures every screen, camera and audio source, never loses a recording, and
keeps going when screens, resolutions or audio sources change. It is
built for recording talks: one click to start, edit-ready files
afterwards.

Everything here is current and settled. Nothing here restates what
another file owns:

| For | Read |
|---|---|
| What this project is, concepts, worked examples | [../README.md](../README.md) |
| Vocabulary, defined once, used verbatim | [glossary.md](glossary.md) |
| Principles: engineering, AI working process, context economy | [principles/](principles/) |
| Decisions and rulings, dated, superseded ones kept | [decisions.md](decisions.md) |
| Detailed designs | [design/](design/) |
| Known failures, keyed by their exact error text | [troubleshooting.md](troubleshooting.md) |
| Work in flight, queued, deliberately deferred | [../backlog.md](../backlog.md) |

**Stakeholders:** the repository owner uses, operates, secures
and pays for it, and decides. Whoever runs a recording is responsible,
under data protection law (DSGVO), for the people and screen contents
it captures. Dominik Herrmann, author of the former upstream, is
credited for the reference implementation.

## 1. Guiding principles

- **Never lose a recording.** Every failure mode (a crash, a full disk,
  a failed stream, a screen, camera or audio source that disappears)
  leaves readable video files and audio files and, where possible, keeps
  recording (D14, D31).
- **Correct by content, not by timestamp.** A frame shows what was on
  the screen at its time; this is verified by looking at the picture,
  because a recorder whose timestamps looked right was off by up to
  76 s in content (D11).
- **Edit-ready output.** Constant 30 fps, one frame size per video
  file, each audio source in its own audio file with every channel on
  its own track, and timecode in every file, so the files drop into a
  30 fps editing timeline and line up (D11, D21, D30, D31).
- **Nothing leaves the Mac.** No network access at all (D15).

## 2. Shape

The skeleton is built (the app window with the ready check and the
table of what will be recorded, auto mode, the command line without `record`, the
pipeline), and so is recording the screens (PR #11), the audio
(PR #12) and the cameras (PR #27, D74). The designs:
[design/recorder.md](design/recorder.md) and
[design/delivery.md](design/delivery.md); how the recorder is tested
end to end on a Mac: [design/end-to-end-tests.md](design/end-to-end-tests.md)
(D35, D37). How a calibration run measures the
delays: [design/calibration.md](design/calibration.md) (D94).

- **Recorder core:** one capture stream and one file writer per
  screen and per camera, sharing one video file path, plus the audio
  sources; it watches screens, cameras and audio sources as they come
  and go.
- **Two front ends** over the same core, in one executable: the app
  (window, Dock icon) and the command line (D13, D19).
- **Settings:** one JSON file shared by both front ends (D13).
- **Output:** a recording folder per recording, holding the screen
  files of each screen, the camera files of each camera, the audio files of each audio source, the
  recording manifest (D20, D31) and a timeline file for DaVinci
  Resolve (D68).

## 3. Decisions in force

### Product and licence

An independent product, written from scratch, with the former upstream
as a reference only and credited in the README (D1). GPLv3 (D2). No
contributions back to the former upstream (D16).

### Platform

macOS 26 and later on Apple silicon only (D10). Swift, on the latest
toolchain that GitHub's generally available runner image offers (D17,
D28).

### Recording

- Video: constant 30 fps on the host clock, hardware encoding, and a
  recording resolution that only ever shrinks the picture and turns
  with a portrait screen (D11, D25); a screen whose frame size
  changes gets a new screen file (D30); HEVC in `.mov`, no tick ever
  dropped, a timecode track in every file (D21, D31); always SDR (D24).
  The recording resolution None records no screen and no camera:
  audio only (D62, D74). Every file starts at the common start: once
  every source expected has delivered and 3 s have passed, at most
  10 s, the same tick for all; until then video holds its newest frame
  and audio its last second, and a source still missing starts its
  file when it delivers (D94). Until then every recorded screen shows
  the starting sign; at the common start a green dot shows 2 s on each
  screen recorded then (start cues, D94). Our own windows are recorded
  as they are.
- Cameras (built in PR #27, D74): the camera mode none, default
  camera, all real (the default and auto mode's) or all (virtual
  cameras and iPhone cameras, Continuity Camera and Desk View, too);
  one camera file per camera, made like a screen file, with the same
  two guide tracks; each camera at 30 fps in the format, of any aspect
  ratio, that records the largest size once fitted into the recording
  resolution's box, limited to 1920×1080 while the setting
  `limitCameras` is on (its default), the smallest of equal ones, then
  the one turned as the camera's active format (D74); a camera whose
  picture is boxed in the other orientation is turned to it (D76),
  and a camera another app uses in its own format, a change of its frame
  size starting a new file; a camera tick waits up to 0.5 s for a late frame; a camera
  that pauses for 2 s is stalled, its file going on, and one that sends
  no frames for 10 s is a failing stream; a suspended one is not
  recorded; the Camera permission is asked only when a camera would be
  recorded, and denied it records no camera, never blocking Start. A camera's own H.264 stream is not taken as-is (deferred). Basic
  sync and full calibration (D94): basic sync, what every recording
  does on its own, and full calibration, an optional upgrade: a camera's
  frames are stamped earlier by its picture delay, measured per camera
  and format against the screen files' flashes by a calibration run (`msr
  calibrate`, the start window's "Full calibration…"; the run's
  recording starts first and the wizard's previews show its own camera
  captures, so the flashes come on the running recording), kept in the
  calibration file and written as `pictureDelay` and `"calibration":
  "full"` in the manifest; a camera on basic sync is recorded as
  it comes. A camera's flash is measured on the regions of its
  picture (a 16×9 grid) that follow the flashes at one delay, the
  earliest such delay, against the camera's own quiet between the
  flashes; a camera whose picture follows nothing is refused, never
  given a guessed delay. A calibration run's recording keeps each video
  frame's capture time (`frameCaptureTimes`), and cameras and screens
  are measured on those, not on the ticks; a camera's flash is timed
  where its brightness crossed halfway up, between frames. A screen's flash is the first brightness rise
  of at least 0.04 within 3 frames. A camera's flashes agree within a
  span of at most 1.25 frames, the system audio's
  tones within a frame either way, a microphone's calibration tones
  within half a frame either way. With
  the laptop's lid closed its built-in camera and the internal
  microphone (by UID) are left out, as a suspended camera is; they join
  when it opens (the lid watch, beside the camera and audio input
  watches), the lid's closing and opening are events. An audio input
  that hears no calibration tone while another input of the run is
  calibrated is kept as not measurable, never over a measured delay.
  Every video file's last frame is the last tick before the stop moment,
  never before its start; a camera's capture runs on at Stop by half a
  tick, its picture delay when calibrated, and a margin. Each tick shows the
  newest frame at or before its middle, so a frame shows at the tick
  nearest its time, and a camera's saved picture delay holds half its
  frame interval: its flashes land on their sound on average (the
  owner's ruling, 2026-12-06).
- Screens (built in PR #11, D45, D46, D47): a screen is known by its
  UUID; a stream starts only after a settle time; every frame is
  checked against its screen and a screen showing another screen's
  picture ends its file loudly; every file ends at sleep, on a clock
  that counts sleep. `msr record` shows the app's Dock icon and can be
  stopped there through the status window; the app quits after Stop.
  A recording's `result` is `ok` unless a problem gave a person
  something to do; a loss nobody can act on is listed only in the log
  and `recording.json` (D47, D91).
- Audio (built in PR #12, D49 to D52): one audio file per audio source,
  each with a timecode track; gaps over 32 ms filled up to 1 s, a new
  file beyond; every source resampled to the shared clock, its clock drift
  measured from buffer arrivals and corrected (D57); the
  "Audio inputs" guide mixes each input as mono at unity gain through a
  soft limiter approaching −6 dBFS (D52, D75); guide tracks end with
  the video (D51). Each input's delay is measured while recording by
  cross-correlation, and the timeline file shifts its audio by it
  (D77, D80); the guide tracks are mixed 1 s behind live, and "Audio
  inputs" places each input earlier by its audio delay, an input
  joining once it has one; when the synced inputs lie more than 0.8 s
  apart, the largest set within 0.8 s is mixed, its own audio file
  still recorded either way (D79, D80, D90). When the reference's
  sound is missing, the inputs are compared pairwise and the sync
  moves to the input most others agree with (D90); a new file of an
  input carries its audio delay over (D80). A source's first 2 s are
  not measured for its clock drift (D92). A calibrated microphone's
  audio is placed earlier by its audio input delay as it comes, and the
  system audio by its system audio delay, so their own files are on the
  host clock and the "Audio inputs" zero stays the earliest input's;
  calibrated inputs are in the guide track from the start, their lag
  taken as 0, a calibrated input is preferred as the reference while
  nothing is synced, and one whose calibration no longer fits the mix's
  wait is left out of the mix (D94). Every audio file still being
  written at Stop ends at the stop moment, padded with silence to it
  unless its capture delivered nothing for over 10 s, when it ends at
  its last sound; a shortfall over 32 ms is told by a gap event (D94).
- Audio: none, the default microphone, wired (the default microphone
  plus every built-in and wired input) or all inputs, with system audio
  and AGC as separate switches (D12, D44); one audio file per source, every
  input channel its own mono track (D22, D31); each screen file
  carries two guide tracks, microphones and system audio, for playback
  and syncing (D31); audio only has no screen file, so no guide track,
  and its system audio still needs a readable main screen (D62). The
  system audio keeps its file through device changes where it can
  (D93); today it starts a new file when the main screen goes. Camera
  files carry the same two guide tracks (D74).
- Built (PR #9, D44): auto mode, on by default, records every screen
  at Native (its "looks like" size; the drawn-at size is never
  recorded) with the audio mode wired; a Bluetooth or virtual input
  only under "all inputs" or as the default microphone; a Mac without
  a microphone records screens and system audio; auto mode records
  every real camera (D74). The settings file is
  never refused, written only by the window and by `msr settings`
  with flags, and set aside when it cannot be read (D95). Our own files (settings, state,
  calibration) never stop a person: a bad entry is dropped and named
  once, the original set aside as `<name>.set-aside-<date>-<time>`
  before a cleaned or new file replaces it (D95). A recording follows a change of
  the default microphone (D34, built in PR #12). What AGC does is
  open (D34).
- A recording folder and one recording manifest per recording;
  recordings into different folders may run in parallel (D20).
- A timeline file (OpenTimelineIO, in the form Resolve 21.2 exports)
  in every recording folder, written at Stop and by `msr timeline`;
  Resolve takes no resolution from it, so its first marker says
  what to set (D68).
- Safeguards: a ready check before Start (it refuses a recording with
  nothing to record, D62), low-disk warnings,
  crash-safe fragmented files, keeping the Mac awake (D14). The window
  shows what will be recorded and what it costs in disk space (D26,
  D33), and follows screens, cameras and audio inputs as they change
  (D36, D74). Only a problem with a call to action (a thing a person
  can go and do) notifies: a status window line, the Dock bounce, the
  report hint and the last-recording notice; every other problem goes
  only to the log and `recording.json` (D78, D91).
- No network connections; feedback goes to GitHub Issues (D15).

### Front ends

One recorder core; an app controlled through its Dock icon, and a
command line with every feature; one JSON settings file (D13). The
command line is the app's executable, and its flags mirror the settings
keys (D19).

### Delivery

v0 arrives as two PRs, the skeleton and pipeline before the recorder
(D18). GitHub, trunk `main`, squash merges (D3). Every PR builds an
installable snapshot release, every merge to `main` publishes a GitHub
release (started by hand on `main` when GitHub dropped the run,
D96), versions count from the git history and stay 0.x until v1
(D4); a snapshot release is a pre-release per PR, a release is
`v0.<YYYYMMDD>.<commits on main>`, the date of its commit in UTC (D23,
D42). Building and signing run in separate
jobs: the job that compiles, tests and smoke-tests holds no secret, and
the signing jobs never compile or run what was built (D29). Scripts
with logic are Python from the runner image, standard library only
(D32). Builds
are signed with one self-signed certificate; Developer ID signing is
deferred (D5). Agents push work branches and open draft PRs, and mark a PR ready
once fully reviewed, handling a Copilot review only if one has
arrived (an optional extra, D43); only the owner merges (D8, D39). AI-written commits and PRs say so (D9).

### Work tracking

`backlog.md`, with GitHub Issues as the intake for outside users (D6).

### Environments

The user's Mac only; the homepage at
`multiscreenrecorder.schapiro.org`, a Hugo site in `homepage/` on
`main`, built and served by Cloudflare Workers Builds (D7, D53).

## 4. Open questions

See [backlog.md](../backlog.md).
