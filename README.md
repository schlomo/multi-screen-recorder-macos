# Multi Screen Recorder
<img src="assets/icon/app-icon-fancy-256.jpeg" alt="Multi Screen Recorder app icon" width="96" align="right">

A reliable multi-source screen and audio recorder for macOS. It
captures every screen, camera and audio source, never loses a recording,
and keeps going when screens, resolutions or audio sources change.

**Status:** in development. Builds record every screen, camera and
audio source. The app shows its settings and the ready check and records with
Start, and the command line lists screens, cameras and audio inputs, runs the
ready check, records and manages the settings. An audio input with its
own clock is resampled continuously to stay with the screen files
(clock drift correction).

## What it does

- **One click, nothing missed.** Start the app, check what will be
  recorded, click Start: every screen, every camera and every
  audio source is recorded until you click the Dock icon, then Stop. A check before you
  start, warnings when disk space runs low, files that stay readable
  after a crash.
- **Every screen, as screens come and go.** Each screen gets its own
  video file. Plugging in a projector, removing it, closing or opening
  the laptop's lid, or switching mirroring does not stop the recording.
- **Every camera in its own file.** All real cameras by default, the
  built-in one and those on a cable; or none, only
  the default camera, or all of them, virtual and iPhone cameras
  (Continuity Camera, Desk View) too. Each is
  recorded like a screen, in the format that delivers 30 frames per
  second and records the most at the recording resolution.
- **Every audio source in its own file.** No audio, the default
  microphone, the wired or all audio inputs, plus the system audio if
  you want it; each channel its own track. Or audio only: the
  recording resolution None records no screen and no camera.
- **In sync after hours.** The drift of each audio source's own clock
  is corrected, so audio and screen tracks are still in sync after
  hours.
- **Auto mode.** On by default: every screen at Native, the wired audio
  inputs and the default microphone, every real camera, safe to sort
  out in the editor at the expense of disk space. Off, you choose
  resolution, audio mode and camera mode.
- **Edit-ready files.**
  - Timecode in every file, so an editor puts all of them on one
    timeline in place.
  - Named by source: file names, reel names and track names such as
    `Screen 1 - DELL P3421W` or `Audio 2 - Razer Seiren V3 Mini`.
  - A constant 30 frames per second and a fixed frame size per file,
    at a recording resolution you choose (Native, 4K, 1440p, 1200p,
    1080p or 720p, or None for audio only), only ever scaled down.
    Native is the size macOS shows as "looks like" for the screen, not
    the size it is drawn at.
  - A ready-made [OpenTimelineIO](http://opentimeline.io/) timeline in every recording folder
    (`<folder name>.otio`): a video track per screen, an audio track per
    channel with the channels of one input linked, the system audio, a
    marker per screen or audio change. The OTIO file can be imported in DaVinci Resolve, [Kdenlive](https://docs.kdenlive.org/en/user_interface/menu/file_menu.html#opentimelineio-import) and others.
  - Two guide tracks in every video file (screen and camera), the audio inputs and the
    system audio, for playback and for syncing by waveform with a
    separate recording. Each microphone is placed in the audio inputs' guide
    track by its measured delay, so a late one is in sync there. A
    microphone joins it only once measured: for the first 10 to 20 s only
    the anchor microphone (the first to start) is in it. The microphones
    are measured against one of them, the reference, chosen by what they
    hear, never by which is the default: when it matches nothing, the
    others are compared with each other and the reference moves to the one
    they match, keeping every sync made when that one is synced already;
    else it starts over, every microphone measured again, but only when
    more of them match it than match the anchor, so an empty line-in as
    the first input holds nothing up. Two inputs carrying the same other sound (two
    loopbacks of a call) during a quiet start can win that instead, and
    the room's microphones then stay out; the audio mode Wired, the
    default, records no virtual input but the default microphone. One never measured
    never joins;
    one more than 0.8 s off the others is left out rather than echo in
    it, its row in the status window saying so; its own audio track is
    still recorded.
- **Scriptable.** Everything also works from the command line.
- **Nothing leaves your Mac.** The app makes no network connections.

It runs on macOS 26 and later, on Apple silicon. The homepage is
<https://multiscreenrecorder.schapiro.org>.

## Tester guide

Multi Screen Recorder is in testing. Thank you for trying it!

### Requirements

A Mac with Apple silicon (M1 or later) and macOS 26 or later.

### Installation

1. Download the zip from the
   [latest release](https://github.com/schlomo/multi-screen-recorder-macos/releases/latest)
   (or, to try a change before it is merged, the snapshot release of a
   pull request, `Snapshot PR #<n>`, from the
   [releases](https://github.com/schlomo/multi-screen-recorder-macos/releases)).
2. Unzip it and move `Multi Screen Recorder.app` to `/Applications`.
3. Start it from Finder. The app is signed with the project's own
   certificate, not by an Apple-registered developer, so macOS refuses
   to open it the first time. Open System Settings › Privacy & Security,
   scroll to "Multi Screen Recorder was blocked", click **Open Anyway**
   and confirm.
4. Grant the permissions when macOS asks: **Screen & System Audio
   Recording** (for the screens and the system audio; not asked for
   audio only without the system audio),
   **Microphone** (asked only when a microphone is recorded: not on a
   Mac without an audio input, nor with the audio mode None) and
   **Camera** (asked only when a camera is recorded: not on a Mac
   without a camera, nor with the camera mode None; denied, the recording
   goes on without the cameras). All are in
   System Settings › Privacy & Security.
   A microphone permission allowed there, not in the prompt, counts
   only after you quit the app and start it again; if the screen
   recording permission still shows as missing, do the same.

Every build is signed with the same certificate, so a newer build
installed over an older one should keep its permissions; this is not
confirmed yet.

### Known limits

- **CPU:** recording takes about a third of one CPU core, with two
  screens, the system audio and three microphones (steady use from
  30 s on, over 3 minutes on the owner's Mac, 2026-11-18).
- **Clock drift:** some USB audio devices drift against the video, by
  up to about 0.4 s per hour. The recorder corrects it by resampling
  their sound. In a one-hour recording on the owner's Mac, two
  microphones' files kept the same lag to each other within 1 ms by
  room sound, where uncorrected they would have moved about 0.4 s
  apart.
- **Calibration:** every recording has basic sync; full
  calibration (`msr calibrate` or the "Full calibration…" button) is an
  optional upgrade that lines up audio and video for optimum lip sync. The
  lid reading (closed lid leaves the built-in camera and the internal microphone out) is
  not yet checked on several Macs.
- **Audio delay:** some microphones deliver their sound later than
  others, such as a camera's built-in microphone over USB, about 0.5 s
  behind on the owner's Mac. The recorder measures each microphone's
  delay while recording, relative to the earliest microphone, and the
  timeline file places its audio that much earlier; the audio files
  stay as recorded.
- **USB docks:** plugging a USB device into a dock while recording can
  cause a few seconds of silence or repeated audio in the USB audio
  inputs.
- **Cameras:** checked on one Mac with a Logitech BRIO and a DJI Osmo
  Pocket; disconnects, sleep and other cameras not yet checked.

### What to test and send

1. Make one recording of about an hour with your normal setup: your
   usual screens, microphone or headset, and dock. Start the app, take
   the screenshot asked for below, and click Start; at the end, click the app's Dock icon, then Stop: the
   files are finished and the recording folder opens in Finder.
2. During it, change things as you normally would: plug in or unplug a
   screen or headset, switch audio inputs, close and open the lid.
3. If you use a video editor (Final Cut Pro, DaVinci Resolve,
   Premiere Pro…), try putting the files together there.

Then send the person who asked you to test:

- a screenshot of the app's window before you click Start: it shows
  the version, your screens and audio inputs and the ready check.
  Press Shift-Command-4, then Space, then click the window;
  the screenshot lands on your desktop;
- `recording.json` and `recording.log` from the recording folder of every recording you
  made, the ones that went fine too: they show how far each audio input
  drifted, how much the recorder corrected, and everything that happened. The recording folders are in
  the output folder the app's window shows, by default
  `~/Movies/Multi Screen Recorder/`, one folder per recording;
- a few sentences: where installing or the first start was confusing
  or got stuck; whether the files worked in your editor; anything odd,
  such as fan noise, battery drain, gaps or echoes in the audio, or a
  missing screen.

Please don't send the recordings themselves: they show whatever was
on your screens. The window's screenshot names your screens and audio
inputs and shows your output folder. `recording.json` holds what the
[problem report form](https://github.com/schlomo/multi-screen-recorder-macos/issues/new?template=problem-report.yml)
lists: the names of your screens and audio inputs and the identifiers
macOS gives them (which can hold a device's serial number), the start
and end time with your time zone, and folder paths that can contain
your Mac's user name. Remove or replace anything you don't want to
share.

If something clearly breaks (a crash, a lost or broken file), please
also report it as below.

### Reporting a problem

When a recording had a problem worth reporting (a lost or incomplete
file, or a source that failed and did not come back), the app says so
the next time it starts: **Report a problem** opens the problem report form in your
browser with the version and what went wrong filled in, and shows that
recording's `recording.json` and `recording.log` in Finder; its link
lists every failure and problem in `recording.json`. `msr record`
ends such a recording's summary with a link of its own (`Report it:`),
listing only what it asked you to act on and the files not finalized,
and the files to attach (`Attach:`). Otherwise use the
[problem report form](https://github.com/schlomo/multi-screen-recorder-macos/issues/new?template=problem-report.yml)
(a GitHub account is needed). It asks for the output of `msr version`
(see "Command line" below; About Multi Screen Recorder in the app's
menu shows the same), what happened and what you expected, and the
recording's files: drag its `recording.json` and `recording.log` from
its recording folder into the issue: `recording.log` is the recording
log, every event and problem of the recording with the full error
macOS gave, and what the app did and read meanwhile, one line each.
Issues are public: the form says what `recording.json` contains, and
`recording.log` names the same screens, cameras and audio inputs; a
camera's name can hold a person's name (a Continuity Camera's often
does), and `cameraUniqueID` identifies the
camera. Open both in TextEdit and remove what you don't want to share.
The recordings themselves show what the cameras saw; attach none. Nothing is sent automatically: you see the files and attach
them yourself.

## Usage

Start the app from Finder: its window shows the app's icon, version
and homepage, then what will be recorded (one
table: the screens, with what each looks like, the size it is drawn at
and the size it records at (dimmed and not numbered at the recording
resolution None, which records no screen), then the cameras, each with the size it
records at, then the audio sources, the system audio
first and the inputs by number, then the ones not recorded, dimmed and
with their reason (such as "(virtual)"); hold the mouse over a row for
the technical details of how it is recorded, such as a camera's formats,
the one chosen and why, its USB link and potential problems; each row with the most disk space it can write
per hour, "GB/h max", usually more than it writes; the total as the
last row; below it the space the required hours need and the free
space; the output folder, a link that opens it in Finder), then the switch "Auto" (on, the three sliders are grayed out and show Native, Wired and All real; off,
they are enabled and show the recording resolution (None, which records
audio only, then 720p up to Native) and the audio mode: None, Default
microphone, Wired or All, with a note under it on Bluetooth and virtual
microphones, and the camera mode: None, Default camera, All real or All,
with a note under it on virtual and iPhone cameras), the checkbox "Cameras
at most 1080p" (on by default; not set by Auto), system audio, the output folder and the ready check:
"Ready to record" when every item passes, otherwise each item with a
fix for each failing one; a recording that would record neither a
screen nor any audio does not pass. Every change is saved at once; the ready check runs again after each change,
when you come back to the app, when a screen is plugged in, removed
or changed, when an audio device is plugged in or removed, when the
default audio input changes, and on "Check again". Cancel, in the
lower right corner beside Start, quits without recording.

Click Start: the window closes, and every screen that is recorded
shows "Starting the recording…" in its middle until the files start
together, 3 to 10 s later; then a green dot shows there for 2 s. The
dot is in the screen files on purpose: it shows the screen is
included. A screen connected later shows neither, and `msr record`
shows them too. The Dock icon shows a "!" badge and
bounces when the disk runs low or something went wrong that you have
to do something about, such as free up disk space or plug a microphone
in again; anything else, such as a camera that stalls for a moment or
a microphone that drops out and comes back, shows nothing and is only
kept in the recording's log and manifest. Click the Dock icon or quit to open the status
window: each screen, camera and audio source with its files, the data written
and its state (hold the mouse over a row for its details and, while it
records, its late frames, stall or clock drift, and for an audio source how it is placed against the others), each audio source's level meter (red from −1 dBFS) and,
where macOS lets it be set, a slider for an audio input's input volume
(it changes that input's volume for every app on the Mac, and stays as
set after Stop), the time recorded (`h:mm:ss`, every second), data and
free space, the CPU use of Multi Screen Recorder itself (encoding and
capture also run in macOS's own processes, which it does not include),
and, in red, any problem you have to do something about, at most 5 lines with more scrolling, with a line naming the two files a report
needs when one of them asks you to report it. Stop there finalizes the files, opens the
recording folder in Finder and quits; Continue keeps recording. The
recording folder holds a video file per screen, a new one each time a
screen comes back or changes its frame size, an audio file per audio
source (a microphone unplugged and plugged in again gets a new one; one
that delivers only silence of exact zeros for 10 s, such as a
muted microphone, gets no
file until its sound returns, and its state says `no audio`),
`recording.json`, which lists every file, what happened and every
problem, and says how the recording ended, and `recording.log`, the
recording log: every event and problem with the full error, and what
the app did meanwhile, one line each.

### Command line

The app's own executable is the command line. Link it into a folder on
your `PATH`, for example `~/bin` if that is on yours:

```sh
ln -s "/Applications/Multi Screen Recorder.app/Contents/MacOS/msr" ~/bin/msr
```

Started through the link, `msr` re-executes itself from inside the app,
so it shows the app's version and runs with its signature.

| Command | Does |
|---|---|
| `msr list` | Shows what will be recorded, the same table as `msr check` (the settings line, the screens by number, then the cameras by number, then the audio sources by number, the system audio first; a camera or an audio input not recorded comes last and is named with its reason, such as `(virtual)`), without the ready check and without asking for a permission, and whether the program running `msr` (a terminal app) may record the system audio; then the calibration (D94): a summary line, `Calibration: full for 2 of 3 sources (basic sync: Camera 2 - Brio); recommended: msr calibrate`, and a line per recorded camera, audio input and the system audio saying full calibration or basic sync (an audio input the last calibration heard nothing from says so and is not counted in the summary; a calibration level is full calibration, setup changed, basic sync or heard nothing); the built-in camera and the internal microphone with the laptop's lid closed are shown `(lid closed)`, not recorded |
| `msr [--debug] check [flags]` | Prints the banner (name, version, build date, homepage) and what will be recorded, then the calibration as `msr list` shows it (D94), then runs the ready check; exits 0 when ready, 1 when not; creates the output folder if it is missing |
| `msr [--debug] record [flags] [--duration 1h30m] [--quiet]` | Prints the banner and what will be recorded and runs the ready check, then records until Ctrl-C, the duration or Stop in the status window (click the Dock icon); shows the app's Dock icon while it records and prints each event; standard output carries one line, the recording folder's path, when recording starts, and everything for people (banner, table, ready check, events, summary, with `msr --debug` the detail lines) goes to standard error, where a terminal also gets the status line, redrawn once a second: the count of problems whose call to action was given, if any, then time (from the common start, like the summary's), size, files, free space, CPU and sources; `--quiet` leaves out all of it but the path, and on standard error a failing ready check, errors, the settings file note, each problem you have to do something about as it is told, and the summary of a run that exits 3 or asks to report it, and is refused together with `msr --debug`; `--duration` without a suffix is minutes and counts from the common start, when every file starts, a few seconds after Start; exits 0 when every file is finalized and no problem called for action (a camera stall, a failure that came back within 10 s, an unplugged microphone, a gap, no audio or a change of an input volume is listed in the recording log and `recording.json` but still exits 0), 1 when not ready, 3 when a problem called for action (such as a full disk, or a source not back within 10 s), a file is not finalized, the recording manifest could not be written at the end, or the recording could not start |
| `msr [--debug] calibrate [flags] [--unattended]` | Runs the ready check (which for `msr calibrate` also needs the screen unlocked, as no window shows over the lock screen), then measures how late each recorded camera's picture comes against the screens (the moment each screen file shows each flash), each recorded microphone's sound against the host clock, and the system audio's against the screens when it is recorded, and saves the values in the calibration file, `~/Library/Application Support/Multi Screen Recorder/calibration.json`, keeping those of a source it did not measure (D94); a damaged entry of the file is dropped and named, a file with a dropped entry or one that cannot be read is set aside (a set-aside file), and neither stops the run (D95). It starts recording the settings' sources into a throwaway folder, deleted at the end (kept with `msr --debug`), and, once you press Return, every screen goes black, counts down and flashes white 10 times and the default output plays a calibration tone with each flash (only on a built-in or wired output, not over Bluetooth, AirPlay or a virtual or aggregate output, so no microphone is measured then); each camera may face you or a screen, its flashes found in the regions of its picture that see them (a camera that saw no flash sees them on a white sheet of paper held in front of it). The files are read only from the countdown on, so the wait at the prompt costs no measuring time. A value needs at least 6 of the 10 signals to agree: a camera's flashes and the system audio's calibration tones, both against the screens' flashes, (a camera's within a span of at most 1.25 frames; the system audio's within one frame, 1/30 s, either way), a microphone's calibration tones, timed to the sample, within half a frame (1/60 s) either way; the run prints a table of each source with its delay, how many agreed and the result. With `--unattended` it flashes as soon as the recording's files have started, without waiting for Return; it is refused when the screen is locked as the flashes are to start (locked after the ready check: at the prompt, or with `--unattended` before the recording's files started); Ctrl-C (or SIGTERM, SIGHUP) stops the recording, deletes the folder and exits 130; left at the prompt for 10 minutes, or on low disk space, the run stops by itself, deletes the folder and says so; exits 0 when the run completed and saved what it measured, whichever sources were measured (a partly measured calibration is still better than none; `calibration.json` has the detail), 1 when not ready (also when the screen was locked as the flashes were to start) or the run stopped by itself, 3 when the run failed (it could not record or could not save). With `msr --debug` the throwaway folder is kept, its path printed at the end, and below the table each source's analysis detail is printed: for a camera which part of its picture was used and its brightness range (`brightness of 6 of 144 regions, following the flashes at +0.188 s, from 0.16 to 0.41, a flash needs 0.012 (quiet 0.003)`, or `of the whole picture, …`, or why it was refused, such as `no part of its picture follows the flashes`) and each flash's aimed time, the time found (or `not found` with the reason) and the brightness rise taken for it (the first that is a flash, else the largest in its search window) with its baseline, top and frames, and each of the screen files' flashes with the camera's flash after it, for an audio input and the system audio each calibration tone's aimed time, the time found (or `not found`) and the match score (0 to 1, at least 0.3 is the tone), and for each screen file each flash's aimed time and the time found. |
| `msr settings [flags]` | Without flags prints the effective settings as JSON; with a settings flag saves the effective settings into the settings file and prints them, the only way a command writes it |
| `msr timeline <folder>` | Writes the [OpenTimelineIO](http://opentimeline.io/) timeline file of a recording folder from its `recording.json` (the app and `msr record` write it at Stop), replacing an older one, and prints its path; writes nothing else; exits 1 with the error when `recording.json` cannot be read, a file's length cannot be read or the file cannot be written |
| `msr version` | Prints the version and commit; `msr --version` prints the same |

Without flags a command uses the settings as they are. Each flag changes
a setting for this run only: `--auto` (no value: auto mode, whatever the
settings say), `--resolution` (`native`, `4k`, `1440p`, `1200p`, `1080p`,
`720p`, `none` for audio only), `--audio-mode` (`none`, `default-microphone`, `wired`,
`all-inputs`), `--camera-mode` (`none`, `default-camera`, `real` for all
real cameras, `all-cameras` for virtual and iPhone cameras too), `--system-audio`
(`on`, `off`), `--limit-cameras` (`on`, the default: cameras at most
1080p; `off`: as the recording resolution allows), `--output-folder`, `--required-recording-hours`,
`--low-disk-warning-minutes`. `--resolution`, `--audio-mode` and
`--camera-mode` turn auto mode off for the run; `--auto` together with
any of them is a usage error. A usage error exits 64; an unset
`HOME` exits 78. The settings live in
`~/Library/Application Support/Multi Screen Recorder/settings.json`,
which nothing writes until you change a choice in the window or run
`msr settings` with a flag. Nothing refuses the file: what is unknown or
invalid in it is ignored, named on standard error, and the defaults
apply for it; a file that cannot be read at all (it cannot be opened, is
no JSON or no JSON object) is renamed to
`settings.json.set-aside-<date>-<time>` first, never deleted (D95).

```sh
msr check --audio-mode none --required-recording-hours 4
msr record --resolution 1080p --duration 45m
msr record --resolution none     # audio only: no screen and no camera is recorded
msr record --camera-mode none    # no camera is recorded
msr calibrate                    # full calibration: lip-syncs the cameras and microphones, once per setup
msr settings                     # shows the settings
msr settings --resolution 1440p  # saves it, and turns auto mode off
msr settings --auto              # saves auto mode
```

**Basic sync and full calibration (D94).** Every recording has basic
sync on its own, with nothing to run: every file starts at the
common start and ends at the stop moment, the audio inputs are lined up
live in the "Audio inputs" guide track, and cameras and microphones are
recorded as they come. Full calibration is an optional, recommended
upgrade. A camera delivers its picture some milliseconds after the
moment it saw, a microphone its sound too, and the delays differ per
device. `msr calibrate` measures them once, and every recording after it
stamps a calibrated camera's frames earlier by its picture delay and puts
the "Audio inputs" guide track on the host clock, and a calibrated
microphone's file starts with the sound of the common start, so raw files
stack in an editor without timecode. A source is on full calibration when
its value is in the calibration file and applied, else on basic
sync; a source the run could not measure stays as it was, on basic sync or on
the value measured earlier, and a person who never calibrates loses nothing. An audio input
that heard no calibration tone at all, such as a dock's line-in with
nothing playing into it, is kept as not measurable and does not keep the
button from green, but only when another audio input of the same run was
calibrated, which proves the tones were audible (when every input heard
nothing, the output may be muted or in headphones, and nothing is
written); a later run that measures it replaces that, and one that heard
nothing never replaces a measured value.
Each camera and audio file in `recording.json` says
`"calibration": "basic"` or `"full"`, and the recording log names each
source's calibration level at the start.
Point the cameras at you or at a screen, as for a recording (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen): a camera
sees the flashes in the regions of its picture that show a screen or its
light. Run it, then stay quiet, keep still and keep the cameras still (if a camera saw no flash, hold a white sheet of
paper in front of it and run it again):

```sh
msr calibrate                    # starts recording, waits for Return, then flashes the screens for about 20 s
msr calibrate --unattended       # a fixed setup: flashes as soon as the recording's files have started
msr --debug calibrate            # keeps the run's recording and prints what it found per source
msr list                         # the "Calibration" section shows each source's calibration level
```

A camera is calibrated per format, so run it again once a change makes
a camera record another format. The run prints a table: each recorded
camera, the system audio and each audio input, with its delay, how many
of the 10 flashes or calibration tones agreed (for one refused, its best
group) and the result, such as `calibrated` or `saw too few flashes at one
delay: hold a white sheet of paper in front of it and calibrate again`. The system audio is measured against the screens and,
when calibrated, placed earlier by its system audio delay. The
start window has a "Full calibration…" button for the same, shown
whenever a camera, an audio input, or the system audio with a screen is
recorded. Its wizard starts the run's recording as it opens and shows each
camera as that recording captures it, so a camera the recorder turns
(D76) turns in the preview, not as the flashes begin; Calibrate flashes on
the running recording, and Cancel, or quitting the app, stops it and
deletes its folder; a preview left open stops after 10 minutes. Its
mouse-over says that basic sync is on and each source's calibration level, one short line each. It is
green when every recorded source a run can measure is on full calibration,
yellow when a camera was calibrated in another format and every other
source is on full calibration, and plain otherwise, such as when a source
never was; never red.

**The lid.** With a laptop's lid closed, its built-in camera and its
internal microphone (not a headset in the headphone jack, which still
works) are left out, shown `(lid closed)` in "What will be
recorded", with no problem and no calibration row; when the lid opens
during a recording they join as a plugged-in device would, and leave
again when it closes. Each closing and opening is an event of the
recording, `lid closed` and `lid opened`, in `recording.json` and the
recording log, not a problem.

Started from a terminal, macOS attributes the permissions to the
terminal app (Terminal, iTerm and so on), not to Multi Screen Recorder:
grant them to the terminal app for `msr check` to pass and `msr record`
to record there. Audio only without the system audio
(`--resolution none --system-audio off`) needs only the Microphone
permission.

## Developer setup

Once, on the Mac:

1. Xcode, with its licence accepted and selected:
   `sudo xcodebuild -license accept` and
   `sudo xcode-select -s /Applications/Xcode.app`. The Command Line
   Tools alone build the app but cannot run the tests.
2. Python 3.15 or later as `python3` on the `PATH`, for the scripts
   (the one macOS ships is older), such as from Homebrew:
   `brew install python@3.15`.
3. The signing certificate, in Keychain Access › Certificate Assistant ›
   Create a Certificate…: a name containing `Multi Screen Recorder
   Signing`, such as `Multi Screen Recorder Signing (<your name>)`;
   identity type Self-Signed Root, certificate type Code Signing, "Let
   me override defaults" ticked, validity 3650 days (the default is one
   year, and a new certificate means granting the permissions again),
   the rest unchanged, in the login keychain.
4. For the end-to-end tests: `brew install openai/tools/tart hashicorp/tap/packer`, then
   `scripts/end-to-end-setup` once, which builds the VM they run in.
5. For the pipeline, by the repository owner only: export the
   certificate from My Certificates as `.p12` with an empty password,
   then

   ```sh
   base64 -i msr-signing.p12 | gh secret set SIGNING_CERTIFICATE_P12 --repo schlomo/multi-screen-recorder-macos
   rm msr-signing.p12
   ```

Then:

```sh
scripts/test        # runs the tests
scripts/build-app   # builds the app in build/, signed ad hoc
scripts/smoke-test  # runs the bundled msr: version, settings, exit codes
scripts/sign-app    # re-signs it with your certificate and zips it into build/
scripts/install-app # builds, signs and installs it into /Applications
scripts/end-to-end-test --scratch-folder <folder> # builds, records with the app in a throwaway VM and checks the result
```

`scripts/sign-app` signs with the identity named in
`SIGNING_IDENTITY`, by default `Multi Screen Recorder Signing`, which
matches any certificate whose name contains it, such as
`Multi Screen Recorder Signing (Schlomo)`; `SIGNING_IDENTITY=-` signs
ad hoc, for a local check only. How the pipeline, versions and signing
fit together is in [docs/design/delivery.md](docs/design/delivery.md).

`scripts/install-app` replaces the app in `/Applications`: with no
argument it builds and signs first, `--release` installs the latest
release, `--snapshot 20` the snapshot release of PR #20, and a zip path
installs that zip. It refuses while the
installed app runs, keeps the permissions (the certificate stays the
same; `SIGNING_IDENTITY=-`, ad hoc, loses them) and needs no "Open
Anyway" (it removes the quarantine); details in
[docs/design/delivery.md](docs/design/delivery.md).

## Feedback

Please report problems with the
[problem report form](https://github.com/schlomo/multi-screen-recorder-macos/issues/new?template=problem-report.yml)
(see "Reporting a problem" above), and ideas as
[GitHub issues](https://github.com/schlomo/multi-screen-recorder-macos/issues).
If the app quit unexpectedly, it offers to report the crash report on
your next start: your browser opens a new issue (a GitHub account is
needed) and Finder shows a copy of the crash report as a text file to
drag into it. Issues are public, and a crash report contains your Mac's
user name: check it first.

Every recording writes what happens during it (every event and
problem, with the full error, and what the app did meanwhile) to
`recording.log` in its recording folder; attach it and `recording.json`
to a report (see "Reporting a problem"). The crash report dialog asks
for them too. The app and `msr` also write every event and problem to
the macOS unified log; `--debug`, before the command (`msr --debug check`, `msr --debug record`, or
`msr --debug` alone for the app), also prints the detail lines on standard error. For a crash outside a recording,
attach the log of the last 2 hours; run in Terminal:

```sh
log show --last 2h --predicate 'subsystem == "org.schapiro.multiscreenrecorder" and process == "msr"'
```

## Trade-offs we chose

Decisions where we gave up one good thing for another, so you know what
to expect. The decisions log ([docs/decisions.md](docs/decisions.md))
has the details.

- **Everything on screen is recorded as is**, our own windows and our
  own sound included: the first moments of each screen file, up to
  about 0.2 s, show the "Starting the recording…" sign, and a
  calibration run's tones are in the system audio file. Maximum
  coverage wins.
- **The guide track leaves a microphone out rather than guess its
  place.** When a calibrated microphone becomes the reference, an
  uncalibrated one leaves the guide track for about 20 s until its
  delay is measured again; a microphone whose calibration no longer
  fits is left out until it is calibrated again. Garbled or echoed
  guide audio is worse than a gap. Every microphone's own file is
  always complete.
- **Missing sound just before Stop is filled with silence up to 10 s.**
  A longer gap is not filled, so a source that stopped delivering an
  hour ago doesn't cost gigabytes at Stop; the file then ends at its
  last sound. Either way the gap is logged and marked in the timeline
  file, so an editor sees where sound is missing.
- **Damaged files of our own never stop you.** A bad entry in the
  settings, state or calibration file is dropped and named once; the
  original is kept beside it. A crash report you already handled may be
  offered once more after the state file was set aside.
- **A settings key or value this version doesn't understand stays in
  the file** until you next save your settings: it may belong to another
  version.

## Origins

This project was inspired by
[psi-screencapture-macos](https://github.com/UBA-PSI/psi-screencapture-macos)
by Dominik Herrmann, developed at the Chair of Privacy and Security in
Information Systems (PSI), University of Bamberg. Thank you! Its code
served as a reference; Multi Screen Recorder is a separate
implementation.

## License

GNU General Public License version 3, see [LICENSE](LICENSE).

### Contributing

By submitting a contribution (pull request, patch or other material) you confirm that you have the right to do so. You grant Schlomo Schapiro a simple (non-exclusive), irrevocable, royalty-free right of use, unlimited in time and place, transferable and sublicensable, to use the contribution in all ways known today, in particular to reproduce, edit, distribute and make it publicly available, under the GPLv3 and under other licence terms, including paid distribution such as the Mac App Store. Everyone else receives your contribution under the GPLv3. Your moral rights (Urheberpersönlichkeitsrechte) are unaffected; German law applies.

### Licensing

Multi Screen Recorder is free software under the GPLv3. The author may also distribute builds under other terms, for example through the Mac App Store, whose terms the GPLv3 doesn't allow. The source stays GPLv3 and free to build.
