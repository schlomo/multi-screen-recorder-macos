# Backlog

## Next session starts here

**PR #37 (item 22, branch `camera-calibration`), state on 2026-12-07
(Europe/Berlin), evening: converging to ready, the owner wants it
shipped for a talk on 2026-12-08.** Read
[docs/design/calibration.md](docs/design/calibration.md),
[docs/design/recorder.md](docs/design/recorder.md) ("Constant 30 fps",
"Placement") and [docs/design/vm-test-devices.md](docs/design/vm-test-devices.md)
first. Built: centered lip sync, the VM rig judging each file against
its own records, played clicks, every camera running on at Stop, the
audio files finalized at Stop before the source's bounded teardown,
every median of an even group the true median (b82340b), and the
calibration recommending a white sheet of paper up front for a camera
that can't see a screen (6c0e272, the owner's wording). Verified on
real devices by four clap tests on 2026-12-07 (the decisions log and
calibration.md, "Verified"): every camera within a frame of the
microphones except a laptop-only built-in camera calibrated without a
sheet. VM: all 15 scenarios on 6c0e272. Next, in order: the delta
review of 6c0e272..b82340b; two VM runs green in a row on the head;
the one unmarked commit for CI; the PR description from the draft
(session scratch); ready; with the owner's go-ahead, the install,
a recalibration with every device, and `update-homepage-screenshots
--this-mac`. Parked in a local stash, not to build: averaging a
camera's agreeing flashes (reversed). Still open, designs approved but
not built: sources still settling get more flashes and tones. Also
open: tart (item 58), items 61 to 63.

Simplification first (the owner, 2026-11-26: "it feels like we added a
lot of complexity to cover edge cases and I'm afraid that we are
starting to hurt the main and regular use cases"). PR #35, the first
simplification PR, is merged (see "Done (recent)"). Next: the cuts
the owner picks from the main use cases (below); item 4's rest folds
in. The owner's lid close slept the Mac on 2026-11-27, also without
recording, unlike before (see "In flight"). Item 22 is in
flight again (D94); item 51 follows the simplification unless GitHub's outages
block PRs again.

Main use cases (the owner, 2026-11-26), to stay simple and always work:
a laptop alone or with one or two external screens, recording every
screen, the default microphone and the system audio; the same with a
USB camera or more (a speaker camera, one on the hands or the desk)
and one or two USB microphones; screens and devices plugged in or out and the lid
opened or closed during a recording (sleep is not a main case); stop
or a crash never loses more than the last 5 seconds. Everything else
is an edge case, which may cost some quality for simplicity but never
a lost recording. Recorded in the decisions log with the first
simplification PR. The reference stays a smart choice, not the
default microphone: macOS moves the default microphone on its own and
gives the user no control over it, so choosing the reference by the
sound is valuable (the owner, 2026-11-26). The owner wants one
simplification PR that proves the quality stays the same: simpler
rules, smart about the edge cases, no major problem there.

The end-to-end
tests need an idle Mac: a video call is enough to fail
`virtual-screen` (`docs/troubleshooting.md`).

The owner's signing certificate is trusted for code signing in the
login keychain since 2026-11-24, so a try-out can be built and signed
locally (`scripts/build-app`, then `scripts/sign-app` with
`SIGNING_IDENTITY` set to it) instead of waiting for a snapshot
release; not tried yet. Installing it in `/Applications` still needs
the owner's go-ahead. The owner's try-out recordings of PR #30 are in
`~/Movies/Multi Screen Recorder` (read only): `2026-11-24 17.40.03`
and `2026-11-24 20.55.08` (item 49). Of the test recordings in
`$TMPDIR/camcheck`, only `keep/` and rec9 (item 42's evidence) are
left; the rest was deleted on 2026-11-24 as planned.

Agents may run `msr record` on the owner's Mac (D48), with `HOME` set
to a scratch folder (`AGENTS.md`, "Facts that bite"), and BetterDisplay's command
line with the owner's virtual screen "Virtual 16:9"; by D56, before
an agent starts a recording or plays a sound on the owner's Mac, the
session running or briefing that test tells the owner, once before
the test's first run. The `resolve` MCP server works since 2026-11-20 (a
session connects to it only when it starts); an agent works only in a
Resolve project it created, and never starts or quits Resolve.

Still open from D34: what AGC does and whether it is on in auto mode;
"AGC can also come as an improvement after the recorder" (the owner,
2026-11-15).

## In flight

- **Item 22, A/V sync by measured delays** (D94, revived by the owner
  2026-12-02, branch `camera-calibration`): a calibration run measures
  each camera's picture delay against the screen files' flashes (16
  to 65 ms after the aimed times on the owner's screens), each
  microphone's audio input delay against the calibration tones' aimed
  times, and the system audio's delay against the screen files'
  flashes; a calibrated camera's frames and a calibrated
  input's or the system audio's sound are shifted in their files, the
  guide track's zero stays the earliest input (D80), every file starts
  at the common start and ends at the stop moment, and start cues
  confirm each recorded screen (D94, amended 2026-12-03). A laptop's
  own camera is calibrated by the screen's reflection. What is left on
  the PR: see "Next session starts here". The end-to-end tests with a
  camera are built (the VM test devices: a camera extension and an
  audio relay in the tart VM).

- **The lid close sleeps the Mac** (the owner, 2026-11-27): closing
  the lid with external screens now sleeps it briefly and locks it,
  with or without a recording; before, it did not. The owner suspects
  Amphetamine's closed-lid helper, installed recently. The recorder
  handled the sleep as designed (recording 2026-11-27 06.43.39: every
  file finalized, about 3 s lost per source). Diagnosed from the logs
  (2026-11-27): the kernel sleeps at a lid close unless powerd has
  disabled it; powerd disabled it only right after the dock or power
  was plugged in (it left the disable set after the transient plug-in
  assertions), so the earlier lid closes that did not sleep came soon
  after docking. Docked for hours, a lid close sleeps, powerd stops the
  sleep at once (external screens on power) and the displays' off-on
  locks the screen. Amphetamine held no session then, and its closed
  display setting applies only during a session, so it is not the
  cause; macOS 27.2.1, installed the same day as Amphetamine, may be.
  Next: the owner's test, re-plug the dock, then close the lid
  (expected: no sleep).

## Queued

2. **Toolchain catch-up** (D28): the pipeline builds with Xcode 26.6,
   Swift 6.3 and Python 3.15, the newest on GitHub's generally
   available runner image (D32 for Python), while the owner's Mac has
   Xcode 27.2. Move the pipeline and the Swift tools version up as soon
   as a runner image with Xcode 27 is generally available. The gap
   bit in PR #9: code the local Xcode 27.2 accepted failed to compile
   on CI's Swift 6.3.
3. **End-to-end tests in CI and on the owner's Mac** (the owner signed
   off the design as text on 2026-11-16: "Yes to both CI questions and
   plan for that"; its decisions entry, replacing D37's "out of the
   pipeline", comes with the PR). An experiment on 2026-11-16 (three
   runs on GitHub's hosted `macos-26` arm64 runner, image 20261102,
   macOS 26.7.2) showed: the image grants Screen Recording and
   Microphone, `msr check` passes, app windows are drawn on the main
   display and on a `CGVirtualDisplay`, hardware HEVC is there, a
   virtual display connected and disconnected during a recording gives
   the right files and events, BlackHole installed with brew carries a
   1 kHz tone into its file, and system audio is recorded.
   - Design: a test driver in Swift, separate from the app
     (`CGVirtualDisplay`, a private API, only there), run by
     `scripts/end-to-end-test` in a throwaway tart VM on the owner's
     Mac (D67; first a CI job, moved off GitHub's runners), BlackHole
     and `ffmpeg` installed at fixed versions.
   - Scenarios: a plain recording; a virtual display connected,
     disconnected and resized; an audio input appearing and vanishing
     (an aggregate device on BlackHole); a tone checked for level and
     timing across files by timecode; system audio; stop by Ctrl-C and
     by kill; broken settings files; a full disk (a small disk image)
     and an unwritable folder. Checks: `recording.json` exactly, every
     file readable, frame counts, timecode, levels.
   - On the owner's Mac (D37, D48), what needs real hardware: the
     owner's displays through BetterDisplay, real USB devices, drift,
     sleep and wake.
   - To look into there: one of four 10 s recordings on the runner had
     nothing for 4 s, then gaps and "display file writer fell behind"
     (`result: problems`); the other three were clean.
   - Correct with it: `AGENTS.md` "Facts that bite" and `recorder.md`
     "Tests" still say capture cannot run in CI.
   - Not covered anywhere: real USB re-enumeration, the lid, Bluetooth,
     power loss. A VM on the owner's Mac (Tart, not Parallels) only if
     needed later; it has no hardware encoder.
   - Artifacts for review (the owner, 2026-11-16: "the PR preview
     builds could actually create some outputs as artifacts to look at,
     e.g. screenshots or videos"; then "CI screenshots are optimization
     and part of end-end tests in CI"): each PR run uploads offscreen
     renders of the start and status windows, drawn from made-up
     devices by a script CI only wires, and a few seconds of the files
     the end-to-end run recorded. The same script can then regenerate
     the homepage screenshot as a derived file. Rendering in a real,
     invisible window instead of `ImageRenderer` should draw the app
     icon and the links [ASSUMED].
4. **Simplification** (the Fable review of 2026-11-15; the owner: yes
   to all four questions, 2026-11-16): `unpack-app` uses the standard
   library's `filter="data"`; the run-loop hold goes; `recording.json`
   leaves out null keys; `end-to-end-tests.md` stays. Findings: one
   display reader (`ConnectedDisplay` with a `pixelSize`, one
   `leftToRight`); settings flags validated once; quit handling in
   `RecordingSession`; no double end path (`stop()` returns nil when
   already finishing); `sign-app`'s `version_form` goes; the smoke test
   trimmed; doc-prose and test-the-compiler tests deleted (in part
   by PR #35), duplicate tests merged; `Recorder` tests through a `DisplayCapture` stand-in;
   missing `DisplayTracker`, `DisplayFileTicker` and `TickLoop` tests;
   the review's
   NITs 12 to 16; finding 17 (`StreamLifecycle`) is the owner's call;
   findings 3 and 6 on audio code now apply. Plus B2's leftover NITs:
   a drain error labelled as a writer timeout in `guideTracksCut`; no
   test for a gap after real data in a guide track's last mix; an
   unlocked test flag in `DisplayFileTickerTests`.
5. **Clock drift correction, what is left** after D57 (PR #19):
   - The Razer's and the BRIO's files are a constant 16 to 18 ms apart
     by room sound (10-minute run, 2026-11-17): each device's own input
     latency, which the recorder has never compensated [ASSUMED].
     Decide whether to read Core Audio's latency per device and place
     each file by it. Design first.
   - The BRIO's clock drift reads about −115 ppm for its first 70 to
     110 s, then settles near +5 ppm, in every run on the owner's Mac
     (2026-11-17). By room sound the Razer-to-BRIO lag held within
     0.3 ms from 30 s to 330 s in the hour run, so the BRIO's clock
     really runs slow while it warms up and the correction follows it
     [ASSUMED, one cross-correlation]. Nothing to change unless a
     tester's BRIO shows otherwise.
   - The owner's runs with `--debug` answer two assumptions: whether a
     source's timestamps keep following its sample count across a gap
     (a debug line at each gap shows it), and whether the rate's swing
     on the system audio (within ±67 ppm on the measured arrivals) is
     inaudible.
6. **CPU**: our process averaged 56 % of one core over an hour (two
   displays, five audio sources) and peaks at 165 to 386 % at start.
   A 20 s `sample` of 2026-11-16 (build `7ad0b6b`; shares solid,
   absolute values maybe 1.2 to 1.5 times high from `sample` itself):
   11 AAC encoders 22 % (guide tracks about 5.8 % per display, more
   than the video's own cost), movie writers 6 %, microphone capture
   7 %, VideoToolbox 5 % (3 % of it rebuilding a colour space from the
   frame's ICC profile, twice per frame), our own code 1.6 %. Without
   design changes: interleave stereo in `pcmSample` without per-sample
   arrays (about 3 %, `MovieTracks.swift:134`); small Swift fixes
   (about 1 %); set the stream's colour space to drop the ICC work (up
   to 3 %, colours checked by pixels, D24). Needing a decision: guide
   tracks encoded once for all display files (about 4 %), at 24 kHz
   (about 4 %) or with a mono system-audio guide (about 3 %); audio
   appended in 100 ms pieces (1 to 3 %, 0.1 s more at risk in a
   crash); uncompressed audio in the audio files (no encoder cost,
   about 0.5 GB per hour per mono channel) [ASSUMED]. A better profile:
   `sample <pid> 120 10`, runs with parts switched off, and the start-up
   peak sampled from launch. Scripts and outputs were in the session
   scratchpad. Measured steady CPU (after 30 s, 3-minute runs, two
   displays, 2026-11-16): video only 11.5 % (11.9 % at 1080p, so the
   resolution costs nothing); with system audio 25.9 % (+14.4 %); plus
   the default microphone 35.0 % (+9.1 %); wired, four inputs and six
   channels, 54.9 %; all inputs 62.0 %. Audio costs about four times
   the video, and far more per channel than an AAC encoder alone
   (0.17 % per mono stream benchmarked): per-buffer appends of 512
   samples are the suspect. The owner (2026-11-16): a cheaper encoder
   setting is welcome if files grow only 10 to 20 % "without quality
   loss", and redundant work goes "where obviously not needed"; the
   optimisations come later, research first.
   Encoder benchmark (2026-11-16, a replica of the audio path with the
   recorder's own code, real-time paced, M3 Pro; relative numbers): the
   encoder is not the main cost, the 94 appends a second are. Batching
   the audio files' appends to about 100 ms (as the guides already do)
   gives bit-identical files and saves about 1.9 % of a core per input
   (microphone path 6.4 % → 3.8 %). Today: AAC-LC, 48 kHz, quality
   medium (the default), 128k per mono track, 192k system audio, guides
   64k and 96k. AAC quality "min" at 160k: +19 % size, SNR −1.4 dB,
   about −0.5 % per track (the owner's "cheaper encoder" compromise; a
   listening test decides). Opus writes into `.mov` and Resolve
   imports and plays it with its timecode (the owner, 2026-11-16), but
   it costs more CPU than AAC; ALAC and PCM are 5 to 11 times the size; the bit-rate
   strategy changes nothing. A silent (all-zero) input still costs
   about 3 % in the writer. One mono input's live 9.1 %: about 2.7 %
   capture session (by subtraction), 2.1 % writer appends, 1.7 % its
   guides in two display files, 1.3 % encoder, 1.1 % our queue, split
   and mix. Scripts were in the session scratchpad.
   The owner's first step (2026-11-16): "batching and doing away with
   redundant work will be a good 1st step, without adding extra
   complexity": the audio files' appends batched to about 100 ms, the
   stereo interleave without per-sample arrays, no zeros written (item
   11), and the colour-space work dropped if the pixels stay identical.
   Not in the first step: a cheaper AAC setting, shared guide tracks,
   24 kHz guides. The design docs get these findings with that PR.
   A tester's MacBook Air (2026-11-18; two displays, system audio, a
   mono and a stereo input, 15 minutes): 41.7 % average, 137.5 %
   peak, no frame repeated for lateness. A MacBook Air has no fan, so
   a long recording falls behind there first if anywhere [ASSUMED].
   The first step shipped in PR #21 (2026-11-19): appends of about
   100 ms and the stereo interleave in place; auto mode on the owner's
   Mac went from about 43 % to about 32 % of one core (steady, from
   30 s on, 3-minute runs, two screens, system audio, three inputs).
   The colour space was left unchanged: set to BT.709 it made the
   picture about 6 of 255 levels lighter, so the pixels did not stay
   identical. Not writing zeros moved to item 21 (the owner,
   2026-11-18). A 30-minute run with the PR's build (2026-11-18, two
   screens, system audio, four inputs, a radio in the room, the Razer
   unplugged and replugged): `result: ok`, every file finalized, CPU
   40 % on average and 186 % at the peak.
7. **Auto-recovery from disturbances** (the owner, 2026-11-16: "if
   after a few seconds the recording is again good then I'd accept
   that. Main goal is auto-recovery after changes and continuing the
   recording instead of giving up"). The analyst's report of
   2026-11-16 on the owner's runs `12.24.51`, `12.41.06`, `12.50.45`:
   - Cause: plugging the Wacom's USB side into the CalDigit TS3 Plus's
     downstream USB-C port exhausts PCI address space, and macOS pauses
     every PCIe function of the dock for about 4 s ("pci pause", the
     dock's Ethernet last). Every USB audio device hangs off that
     dock; the MacBook microphone does not. Unplugging is harmless.
   - What the recorder gets: exact zeros, or a 250 ms loop of old
     audio (BRIO, Razer), delivered late in one burst (CMIO "Overload
     prepending silence"). Gap detection sees none of it; the guide
     tracks carry the loops into the display files; the disturbed
     stretches corrupt `clockDriftPpm` (BRIO 184.8, system audio
     -964.3 ppm).
   - The BRIO wedges after a pause: usbaudiod restarts it 12 times,
     then gives up; only a replug helps, an app cannot reset it.
   - The DELL's lost seconds (`12.24.51`): the hardware encoder did not
     stall (983 frames in, 0 dropped); the writer's video input stopped
     accepting frames for more than 2 s while macOS reconfigured. On
     "fell behind" the held frames are discarded, then finalizing, the
     1 s back-off and a new stream add 3 to 5 s.
   - A display's stream starts up to 5.6 s late: the screen-recording
     permission check before each stream (tccd checking the terminal's
     code signature), and msr held up during the pause.
   - Designs, ranked by recording saved against cost: (a) the 6 s
     allowance (item 1); (b) a new display file on the same stream
     when a writer falls behind, carrying the held frames, no back-off;
     (c) audio honesty: one event per episode (zeros, repeated audio,
     late burst, input dead), never write repeated audio, a dead input
     becomes a problem that says to replug it, one indicator per input
     in the status window (together with item 11); (d) fetch the
     shareable content ahead, off the Core Audio path; (e) a ready-check
     warning when audio inputs share a dock with a USB-C display;
     (f) leave disturbed stretches out of the drift measurement
     (done with D57 for a short one, which lies above the line; a
     late stretch of 7 s or more still tilts it, see recorder.md,
     "Clock drift"); (g) our own process tap for system audio, low: it is the
     mechanism ScreenCaptureKit already uses. Design first.
   - Advice for the owner [ASSUMED, from the mechanism]: the Wacom
     straight into a Mac port avoids the pause; check with one replug
     and `log show` for "pci pause".
   - The owner, 2026-11-16: in `12.41.06` and `12.50.45` nothing played
     through the Mac (the radio was in the room), so their system-audio
     zeros are right; the dock's Ethernet is in use, so it cannot be
     switched off to shorten the pause.
   - The Wacom on a Mac port (`msr record --debug`, `13.21.55`,
     2026-11-16): no PCI pause, no zeros or loops in any USB input, the
     BRIO stayed alive; the Pebble broke once (system audio 1.8 s of
     zeros at +124.8). Plugged back into the dock after the run: a
     4.1 s PCI pause (Ethernet last) and the BRIO dead again. So the
     cabling advice holds. But the DELL's writer still fell behind
     (video ends +123.7, new file +128.1, 4.4 s lost) while the Wacom
     came up on the Mac port: WindowServer logged "failed to send rlfg
     reply" 0.7 s before the DELL's frames stopped, and msr's own
     logging went nearly quiet. So the DELL loss comes from macOS
     reconfiguring the displays, not from USB: designs (a) and (b)
     are what saves it. The Wacom on another port is a new display
     to macOS (another UUID), so the recording named it Display 3;
     the same screen on another port getting a new number is
     expected but may puzzle people. The run also reproduced
     `result: problems` with `problems: []` (item 1). Open:
     app-against-CLI
     repeat runs with `--debug` to settle whether the app's front end
     adds to the stall (msr logged "skipping cycle due to overload" only
     in the app run).
8. **Audio after v0** (D12, D18): AGC, in its own PR, with its own
   design, its column in the window's table and the HDMI test.
   What AGC does is open (D34). Recording all audio inputs is no
   longer here: auto mode brings it (D34).
9. **v1 gate:** 1.0 means "record everything reliably" (the owner,
   2026-11-22): every screen, camera and audio source, surviving
   laptop sleep and screen changes. The 1.0 work, in order (the
   owner agreed 2026-11-22: "I agree with your v1.0 selection including
   the addons"): item 38 and item 22 (A/V sync, the
   owner, 2026-11-23), item 4 (simplification,
   before item 7 touches the same code), item 7 with a sleep and wake
   scenario in the end-to-end tests if the VM can sleep and wake
   [CONJECTURE], item 25, item 29, then these acceptance tests on the
   owner's Mac (M3 Pro, macOS 26):
   - Timing by content: record a full-screen clock showing
     milliseconds; across a still period of at least 60 s followed by a
     change, each sampled frame shows the time of its timestamp within
     one frame.
   - `ffprobe`: r_frame_rate = avg_frame_rate = 30/1 and nb_frames close
     to duration × 30 for every display file; each audio input channel
     on its own track in its audio file; the two guide tracks in every
     display file; the timecode of every display file and audio file
     matches its start.
   - One hour, two displays plus microphone: CPU load and file size per
     hour; calibrate the encoder quality, the disk estimate and the
     keyframe interval.
   - Audio drift: a click recorded at the start and after one hour, by
     a USB microphone and by a separate recorder, stays within one
     frame. If it does not, drift correction gets its own design.
   - Mid-recording: plug in and remove a display, change its
     resolution, toggle mirroring, plug and unplug a USB microphone,
     close and open the lid; the recording continues and every file
     stays readable. A frame size change leaves a gap of under one
     second in that display's files and none in the audio files.
   - AGC on: HDMI playback keeps its level.
   - DaVinci Resolve 21.1 on a 30 fps timeline: plays at 30 fps, places
     display files and audio files by timecode (unproven for an
     audio-only file, D31), and Auto Align Clips by waveform matches a
     microphone's audio file to a separate recording. Seen on
     2026-11-15 for display files: Resolve and Kdenlive place them by
     timecode; Resolve shows the reel name with Project Settings,
     Conform Options, "Embedding in source clip file", and Camera #
     from `com.apple.proapps.cameraName` without it.
   - A recording through a daylight-saving change keeps one timeline
     (the owner's idea, 2026-11-15).
   - Other players: the files open in QuickTime Player and, checked
     once by the owner, in Kdenlive; how Kdenlive places the files
     decides whether the joining command below is needed.
   - A snapshot release installed over an earlier one keeps both
     permissions, with the app started from Finder (D5).
10. **Audio files in editors**: Resolve shows the audio files' timecode
   but no reel name or camera number (the owner, 2026-11-16), though
   they carry the same items as the display files; the owner wants
   "meaningful metadata for resolve and others". Research found no
   documented route for audio-only clips; Final Cut Pro reads iXML
   `TAPE` from WAV. The owner's check in Resolve (2026-11-16) of the
   test variants: QuickTime user data and XMP in an audio-only `.mov`
   show nothing; a `.mov` with a video track shows the timecode
   track's name as Reel Name; a Broadcast WAV shows its BEXT
   originator as Camera #; all keep their timecode. Not checked yet: a
   Resolve metadata CSV imported per recording. The variants were made
   by throwaway scripts in a session scratchpad, so remake them if
   gone. Candidates: a WAV copy derived at Stop, or the CSV; the
   recording itself stays a fragmented `.mov`. Design first.
13. **Presentation: the window and the terminal output** (the owner,
   2026-11-16: "if running in a terminal (try) then show the running
   status as persistent last line, recording time, CPU, recording size
   etc."). Signed off on 2026-11-16, with the owner's additions ("a
   --quiet option to suppress all regular output", "make sure that
   stdout and error are handled properly for managed or scripted
   operation", "a brief banner with version info, build date and
   homepage link"):
   - Built for `msr record` on the branch under "In flight" (D58):
     the status line, the split and `--quiet`. Left: the other
     commands and the window, below.
   - Only when standard error is a terminal: one line, redrawn every
     second: recording time with seconds, CPU of our process, the
     recording folder's size, free space, sources, problems. An event
     or debug line clears it, prints, redraws it; it goes at the end
     and the summary follows. No option for it.
   - Today all human output goes to standard output (seen 2026-11-16).
     The split, the owner's yes on 2026-11-16 ("yes, good plan for
     the terminal output"): standard output carries only data a script uses (the
     recording folder's path, one line, when recording starts);
     everything for people (the banner, the table, the ready check,
     events, the status line, the summary, debug) goes to standard
     error; `recording.json` stays the machine-readable result.
   - `--quiet`: no output for people; errors still go to standard
     error; exit codes unchanged.
   - Banner in normal mode: version, build date, a link (the GitHub
     repository until the homepage, D7, is live).
   - Check the other commands (`check`, `list`, `settings`, `version`)
     against the same split.
   - The window, with the owner's feedback of 2026-11-16 on `12f846a`:
     the app icon, the version and a link (as the banner); a Cancel
     button in the lower right corner; the table as a real table, the
     total in the GB/h column; the output folder a clickable link. The
     status window shows sizes below 1 GB in MB (it showed 0.0 GB for
     everything after 1.5 minutes). The GB/h estimate is about twice
     what one hour wrote (4.0 GB/h estimated, 1.7 GB in the hour run):
     calibrate it with the v1 gate's hour run.
14. **App icon, what is left** after PR #7 (classic `.icns` rendered
   from `assets/icon/app-icon.svg`): the macOS 26 layered icon format
   from the SVG's layers, if a plain package build can compile it; a
   simplified drawing below 32 px (two displays and a larger dot), from
   the owner's choice of 2026-11-12. Revisit when the owner finds the
   Dock or Finder icon lacking.
15. **Homepage** (D7, D53): live since PR #13; Cloudflare builds a
   preview for each PR branch (seen on PR #26), which is enough (the
   owner, 2026-11-22). Left: the owner's check that
   `schapiro.org/impressum/` covers the subdomain.
16. **Mac App Store and Homebrew** (the owner, 2026-11-16: "I'd like
   to release the app through the Apple Store [...] charge like 5-10€
   via the app store while still offering the free install via
   Homebrew"). The licence stays GPLv3; the owner, as the sole
   rights holder, distributes App Store builds under other terms; the
   contributor clause and the dual-licensing note were to come with
   the command line polish's PR (D54) and did not: PR #19 left them
   out; they wait for the owner's go-ahead on their text. Homebrew
   waited until `scripts/install-app` worked for the owner (the owner,
   2026-11-17: "maybe hold back on the cask and we first solve my local
   problems and then apply this learning"); it does since PR #20: the
   owner's build, signed with their certificate and installed without
   the quarantine, started without a permission prompt. The cask
   applies the same: the stable certificate, the quarantine removed. Order, from the
   architect's assessment of 2026-11-16:
   - A sandbox test on the owner's Mac (about half a day, no cost):
     our build signed with `com.apple.security.app-sandbox`; check
     displays, microphones, system audio, writing to `~/Movies`
     (`assets.movies.read-write`), any other folder (security-scoped
     bookmark), `msr` from a terminal, settings and `state.json` in
     the container, the crash-report reader (blocked in the sandbox).
     Aim: one sandboxed build for every channel (tested = shipped);
     a second build only for what the sandbox cannot carry.
   - The owner joins the Apple Developer Program (€99 a year; revives
     the deferred Developer ID item, D5).
   - Developer ID signing and notarization, a Homebrew tap
     (`schlomo/tap`; Homebrew drops casks that fail Gatekeeper
     [ASSUMED]).
   - The App Store build (Apple Distribution certificate, installer
     certificate, provisioning profile, App Store Connect key, all
     injected), App Review; each submission needs the owner's go-ahead.
   - The owner's, outside the code: the EU trader details shown on the
     App Store (address, phone, email; DSA), tax, and a lawyer's look
     at the contributor clause.

20. **A re-run when GitHub has no macOS runner** (the owner,
   2026-11-17: "can we add a retry as failure path into the CI yaml?",
   then "add the idea to the backlog for later"). Twice on 2026-11-17 a
   merge's build was cancelled because GitHub found no Apple-silicon
   runner, and a person re-ran it. The idea: a workflow on
   `workflow_run` of `ci.yml` ending cancelled calls
   `scripts/rerun-without-runner` (Python, tested with a stand-in
   `gh`), which re-runs the failed jobs only when the run's annotations
   say "not acquired by Runner", up to the third attempt; on a Linux
   runner, with `actions: write` for that workflow only and no checkout
   of PR code. Needs the owner's sign-off of the design. Its
   troubleshooting entry shipped with PR #30. Still wanted for the
   hosted runners once item 51 makes them the fallback.
25. **A new screen showing a still picture gets no file until it
   changes** (found by PR #23's runs, 2026-11-19): ScreenCaptureKit
   delivers complete frames only on change, so a newly connected
   screen with a static picture has no file and no event for that
   stretch [CONJECTURE for real Macs]. Settle it with a `--debug`
   run (now the recording log), then decide.
29. **Survive a brief disconnect of a screen whose mode doesn't
   change** (the owner, 2026-11-19: "ideally we would survive brief
   disconnects of a display that doesn't change the resolution (e.g. a
   shaky HDMI connector)"): today a disconnect ends the screen's file
   and a reconnect starts a new one [ASSUMED from the design]. Needs a
   design.
30. **The DELL changes its colour tone when the laptop is opened** (the
   owner, 2026-11-19; "not sure if this is related to night mode or
   something else or the fact that the laptop screen is HDR"): find
   out whether the recording shows it and why. Possibly related to item
   6's colour handling [CONJECTURE].
32. **A homepage collage from the end-to-end captures** (the owner,
   2026-11-19: "From that we can then assemble the collage and
   potentially think about animation the status window for added
   coolness"): PR #23 makes the end-to-end run capture the start
   window, the status window (PNG and a 5 s video) and the Finder window
   of the recording folder, light and dark. Assemble them into the
   homepage's picture; maybe animate the status window. Needs a design.
   The owner's review of the captures (2026-11-20): "very nice", and
   for the collage: more devices connected, as on the owner's Mac, and
   some that went and came back so a file count is above 1; the start
   and status windows active during the capture, like the Finder
   window; the video's title bar (the recording indicator) replaced by
   the screenshot's. All feasible in the VM [ASSUMED].

35. **Audio inputs started late once** (the owner's test of PR #25's
   build, 2026-11-22 08.25.27, a 12 s recording): the audio inputs'
   files start 1.40 to 1.63 s after the recording's start, the screens'
   at 0.33 s and the system audio's at 0.50 s; in the four earlier
   recordings (2026-11-18 to 2026-11-20) every audio input started
   within 0.6 s. Every file sits at its own timecode, so sync holds,
   but the first second of every microphone is missing. One sample,
   cause unknown [CONJECTURE: devices still waking, it was the first
   recording of the morning]. Measure the start of each audio input
   over more recordings (the recording log has `startInput` and `file
   started`); if it recurs, find what the session waits for.
   PR #26's runs (2026-11-22): once more 1.37 to 1.50 s in the first
   recording of the session, within 0.8 s in the later ones.

39. **Compact source rows** (the owner, 2026-11-23: "with the cameras
   on my system and the lots of devices vertical space starts to be a
   problem"): sources not recorded (virtual, suspended, no audio)
   collapse into one row "+n not recorded"; the source table scrolls
   inside the window, in the status window and in "What will be
   recorded". Design first.
40. **A seam for screens in the recorder's tests**: `ScreenCapture`
   is concrete, so a screen's problem lines ("Screen 1 DELL ... then
   disconnected") are covered by reading only (PR #27's reviews).
41. **Audio tests sometimes start no file after one buffer** (found
   in PR #27, worked around with `startAudioFiles`); cause unknown.
42. **The MacBook microphone's audio file far above full scale**:
   rec9's decoded at +14.4 dBFS (2279 samples above 1.0 in a second);
   fine in a float editor, clipped in any 16- or 24-bit export. Find
   where the level comes from.
44. **Smaller follow-ups from PR #27**: a stopRunning time-out for a
   camera; `framesRepeatedForLateness` names frames placed late (a
   manifest key, the owner's to rename); the Razer's padded zeros are
   not in the manifest; the System audio guide track is still clamped
   at ±1; a virtual camera in the end-to-end VM so camera capture gets
   an automatic test; a warning when a camera shares a USB 2 bus.
45. **CI-only failures found before the one pipeline run** (retro of
   PR #27): its first two pipeline runs failed on what only CI shows:
   - Swift 6.3 rejected code Swift 6.4 accepts;
   - two tests timed out under the runner's load, the third time
     (PR #14, PR #19, PR #27; `docs/troubleshooting.md`).
   Proposal, the owner's call (about 10 GB of disk):
   - Xcode 26.6 beside Xcode 27 on the owner's Mac, and
     `scripts/test` also run with `DEVELOPER_DIR` pointing at it in the
     local gate;
   - a way to run the recorder's tests under CPU load locally, as the
     PR #27 builder did by hand (36 `yes` processes).
   Moot for the compiler once item 2 lands.
51. **A self-hosted runner in a VM on the owner's Mac, hosted as the
   fallback** (the owner, 2026-11-24: "Only I develop, can we put the
   private runner first and use GH hosted runner as fallback?"; "I
   expect very irregular development spouts so that starting the runner
   VM for those is feasible"; "I agree with your concept for the
   on-demand local runner via actions variable including the isolation
   you propose"). The concept: `scripts/runner-vm start|stop` runs
   throwaway tart clones as one-job (just-in-time) runners; a
   repository variable names the runner label for `runs-on`, unset
   means GitHub's hosted runners; PRs from forks and Dependabot always
   run hosted; tart's network isolation; `gh` reads its own
   credential; the owner registers the runner (`AGENTS.md`,
   "Pipeline"). Open for the design: what happens to queued jobs when
   the VM stops with the variable still set. Usage 2026-11-12 to 24:
   399 macOS jobs, about 1,165 billed minutes, free for this public
   repository.
53. **Follow-ups from PR #32**: the status window's line could name
   the call to action's words; a reference that is
   not the anchor is never measured and shows "(carried)" on each new
   file (D80's shortcut); an end-to-end scenario for a late or
   reconnected microphone needs a broadband test signal (the 1 kHz
   tone gives clarity about 1.6 against 12, so no window counts);
   whether a gap of the anchor's device (no unplug) should also start
   a measured file (D85 measures it only once the reference moved).
52. **Follow-ups from PR #30**: a `recording.json` spec at v1 (the
   owner, 2026-11-24: "maybe time to write a proper spec for the json?
   Or not yet"). The rest was done in PR #32; the late-microphone
   scenario moved to item 53.

54. **A full disk ends the recording** (the owner, 2026-11-26: "full
   disk means we stop recording before crashing the system"). Today
   the recorder warns when the free space is low, and a writer that
   hits a full disk stops and waits for room again. Wanted: the
   recording ends with a clear error before the disk is full, with no
   bug report offered; the Dock icon bounces and the status window
   says the recording ended because the disk is full. Design first
   (the threshold, what happens to the waiting); with item 55.
55. **The status window stays open after Stop with a summary** (the
   owner, 2026-11-26): what was recorded and the important states,
   such as why the recording ended; it closes by itself after 10 s
   when nothing went wrong, stays when something did. Design first.

56. **Capture in helper processes, where they pay** (the owner,
   2026-11-26: "see which software architecture makes sense for the
   problem, based on understanding what exactly is stalling or gets
   locked"). Measured 2026-11-26 with a probe on the owner's Mac (BRIO
   and FaceTime HD Camera): while one camera's `startRunning` runs,
   CoreMediaIO holds a lock the whole process shares, so every other
   camera's frames stop as long as it takes (0.8 s in the probe, 4 s at
   a redock); our cameras already have their own sessions and queues,
   so a thread is not enough; with the restarted camera in a second
   process the other never stalled. To find out before any design:
   whether audio inputs and screens have such process-wide holds at a
   device change; which jobs (capture, encode, analyse, mix, write)
   belong in which process or thread; what the inter-process transfer
   costs (frames, audio, CPU). Then a design for the owner's sign-off.
   It must keep what the owner likes today (2026-11-26): a source whose
   device did not change keeps recording into the same file through
   another device's change; and the system audio keeps its file
   through device changes where it can (D93, the owner, 2026-11-26:
   "system audio should keep the file if possible. after all, there is
   no technical reason for system audio to 'disconnect'"). Today, by
   the code, it does through an output change (untried), but its stream is tied to the main
   screen, so an undock starts a new system audio file.
   The probe and its stacks were in the session's scratchpad (`probe/`).

57. **Audio stall detection while recording** (found in PR #37's
   review, 2026-12-03): a microphone or the system audio whose capture
   stops delivering, without ending, is noticed only at Stop (an
   `audio input gap` event); nobody is told while recording, and the
   recording still ends `ok`. Cameras have this (`camera stalled`).
   Wanted: the same for audio, told as a problem while recording.

58. **Rule out tart as the VM's trouble** (the owner, 2026-12-07: "we
   need to exclude that tart is the root cause"; OSMates and VMPal
   considered). Every macOS guest on Apple silicon runs on Apple's
   Virtualization framework, so another tool can only rule out tart's
   own settings. Already known: the guest screen is 1024×768 pixels,
   not Retina. Plan (analysis in the session, 2026-12-07): on a quiet
   host, one `calibration` run each with tart's current settings, a
   fixed-pixel display (`--display 1024x768px`), a window instead of
   `--no-graphics` (App Nap), and 4 virtual CPUs; then a small probe
   (real-time thread wake-up lateness, the relay's slip rule into
   BlackHole, a screenshot loop) in the guest and, with the owner's
   go-ahead each time (approved 2026-12-07, the owner to confirm the
   moment), on the host. OSMates (MIT, beta) only if the window run
   alone helps; VMPal not (closed source, no import of our image).
59. **A camera's frame interval measured in its capture** (PR #37's
   review, 2026-12-07): the half frame in a saved picture delay uses
   the camera's interval as delivered when slower than the ticks, else
   the rate set from the format's lowest to highest rate, which is off
   for a format whose rate ranges leave out 30 (5 to 15 and 40 to 60:
   1/30 instead of 1/40, about 4 ms) and for a camera another app set
   to another rate. Wanted: the capture measures the interval it
   delivers and the calibration run uses that. Also: a camera at 40 fps
   lands 6.7 ms early on average (`CenteredLipSyncTests`, 50 and 60 fps
   proven).

60. **A screen's or a camera's stop bounded at Stop** (PR #37's delta
   review, 2026-12-07): audio files are finalized before their
   source's teardown, bounded (a VM's replayd took 15 s), but a video
   file's feed awaits its stream's stop unbounded before finishing
   (`VideoFileFeed`), a screen's being the same ScreenCaptureKit
   `stopCapture()`, and audio is stopped only after screens and
   cameras: a hanging screen teardown holds back every file at Stop.
   Wanted: the same order and bound for video files.

61. **The built-in camera's flash delays scatter wider than the span
    rule** (PR #37's clap tests, 2026-12-07): the FaceTime HD Camera's
    per-flash delays spread about 1.6 frames with or without a white
    sheet (4 to 57 ms without, 8 to 62 ms with), wider than the 1.25-frame span, so the
    agreeing group drops one side; resampling puts about 1 in 7
    laptop-only runs at a saved delay 15 ms or more too long, and a run without a sheet
    saved 58 ms, its picture 18 to 35 ms early. Candidate fix, needs
    the owner's sign-off: center the agreement window on the median of
    all flashes found (on that run about 45 ms). Data first: 5 to 10
    repeated laptop-only runs in one setup. Also open: what moved in
    front of the camera between that run's flashes 2 and 3; whether
    ProMotion at a fixed 60 Hz steadies the built-in display's flash
    (a 240 fps phone video showed it rising late, in two steps, 7 to
    40 ms per flash). A refusal for bad data with a hint stays the
    goal (the owner: "recognize bad data and reject it with a hint");
    a 3x signal-strength rule was rejected, as three proven-right
    fixtures measure 1.45 to 2.16x; it needs at least 3 bad runs.
62. **The clap test as a scripted procedure** (the owner, 2026-12-07:
    a VM "that doesn't test BS"): the VM proves the plumbing, the clap
    test real lip sync; today it is read by eye. A command that records
    a short clap run and reports each camera against each microphone,
    with the frames for a person to check, in about 5 minutes.
63. **A show-off screenshot set** for the homepage and talks: the
    owner's Mac with 3 screens, 3 cameras and every microphone, by
    `update-homepage-screenshots --this-mac` after a recalibration.

64. **A 2048-sample step in the VM's test microphone under load: rig or
    recorder?** (PR #37, 2026-12-07; first in the queue) `calibration-fuzz`
    twice saved the test microphone 43 ms short: the first tone right,
    every later one 43 ms earlier, with the relay's stamps slipping 28
    and 40.5 ms and its per-sound delays alike (decisions log, "PR #37
    ready with one VM finding open"). If the VM's Core Audio loses a
    buffer without a timestamp jump the recorder cannot fill the gap;
    on a real Mac that would follow audio overloads. Next: the rig keeps
    its own copy of what it wrote into BlackHole, so a step is placed on
    the rig's or the recorder's side; then a test-first fix wherever it
    sits.

## Deliberately deferred

- **A true-peak guide limiter** (low-pass plus lookahead; the
  analysis of 2026-11-23): the AAC encoder overshoots the soft limiter
  by up to 1.6×; D75's −6 dBFS ceiling keeps about 2 dB margin in a
  simulation. Revive with item 38, whose 1 s hindsight gives the
  lookahead for free, or if a guide track clips audibly.
- **Timeline markers at the device events, not the track starts**
  (the owner, 2026-11-23: "I'd tend to leave for now as it nicely
  illustrates the facts").
- **A camera's picture delay from content without claps** (motion
  against sound fails, 2026-11-23; lip analysis fragile and heavy).
  Revive if lip analysis after Stop proves robust on other speakers.

- **No snapshot release for a homepage-only PR** (D72): a homepage-only
  PR builds a throwaway `pr-<n>`, removed at close, and a screenshot
  commit on a feature PR rebuilds its snapshot, so the pictures show
  the build one commit before. `paths-ignore` compares a whole PR; a
  robust rule is a tested script comparing the push with the commit the
  current `pr-<n>` was built from. The owner, 2026-11-22: "Defer it".
  Revive if the extra runs cost real time or money.
- **A software-encoder fallback after a hardware encoder failure**
  (item 28's analysis, 2026-11-19): the owner: "2 we won't do as all
  Mac's have hardware encoders". Revive if a problem report shows a
  real Mac's hardware encoder failing.
- **The end-to-end tests on GitHub's hosted runners** (D67): their
  host's paravirtualized video encoder stalls at a virtual screen's
  mode switch and sometimes fails (-11800 from -19092; 2 in about 9
  runs, 0 in 18 on the owner's Mac and in a tart VM there), and macOS
  arm64 runners were often not available. Revive if GitHub's host
  changes or a paid CI offering is wanted (the owner's alternative).

- **A warm-up before the end-to-end scenarios** (the owner's idea,
  2026-11-19: "On the VM maybe worth warming up the system first";
  then "keep the warm up in the backlog"): a throwaway recording and
  one virtual screen's connect and mode switch before the scenarios,
  not asserted. Deferred because runs 5 and 6 of PR #23 on the hosted
  runner showed no first-use failure (runs 1 and 2 had a first mode
  switch of 1.7 s and audio gaps around 3 s). Revisit when a failure
  on a first use repeats.

- **`GuideTrackFeedTests.theLastMixWaitsForSamplesThatComeLate`
  delivers its late samples from a task after 150 ms, against a 60 s
  bound** (PR #19, `docs/troubleshooting.md`, "Async tests time out on
  CI while simulation tests run"). Deferred because the feed's wait
  polls every 10 ms and offers no event to deliver on, so the fix is a
  change to the feed itself. Revisit the first time it fails on CI, or
  with any change to the guide track feed: signal on arrival instead
  of polling. That trigger fired twice: in PR #34 (run 45784134449,
  after 264 s) and in PR #37 (runs 47455961578 and 47458521231, after
  156.6 s and 104.5 s), each time while simulation suites held the
  cooperative pool. Re-deferred on 2026-12-05 (the architect's): with
  the simulation suites serialized in `Simulations` it passed after
  38.1 s, while tests outside the serialized suites took a median of
  37.1 s in that run (run 47460931065). New trigger: revisit when it fails on CI while
  `Simulations` holds one thread at most (as on every run since
  577afd5), or with any change to the guide track feed.

- **A new app name.** With audio only (queued item 1a) "Multi Screen
  Recorder" can be a misnomer; the owner accepts that (2026-11-16):
  "application name stays for now till somebody comes up with a
  really great improvement on the name". Revive when someone proposes
  a name the owner finds really great.
- **Developer ID signing and notarization** (D5), revived as part of
  queued item 16 after the optimizations. Deferred because the
  Apple Developer Program costs €99 a year and the owner can work with
  a self-signed build. Revisit when users beyond the owner need to
  install it without "Open Anyway". It then needs an approval step
  before the signing jobs (D23, D29).
- **A command that joins a recording's display files and audio files**
  into ready-to-play files without re-encoding, driven by the recording
  manifest (D31). Deferred because an editor that reads timecode needs
  none. Revisit when the Kdenlive check fails or the owner wants files
  that play with full sound as they are.
- **A table of renamed settings keys**, so that a renamed key keeps
  its value. Deferred because nothing is released yet; an old key is
  dropped and named (D34). Revisit before the first
  change to a settings key after a release `v0.<YYYYMMDD>.<N>` that people use.
- **A camera's own H.264 stream taken as-is**, without decoding and
  encoding again (the owner's wish, 2026-11-18). Deferred because it
  breaks the constant 30 fps on the host clock (D11) and the
  resolution cap, needs a second write path, and AVFoundation
  hands out decoded frames [ASSUMED]. Revisit when a camera
  measurably costs too much CPU.
- **A snapshot release left behind** by a PR closed with a merge
  conflict (GitHub may not run the removal then; inferred from its
  documentation, never seen). Deferred because the leftover is deleted
  by hand in a minute. Revisit when one appears. Seen once from
  another cause: PR #27 was merged on 2026-11-23 with a marked head
  commit, so `pr-27` stayed (deleting it waits for the owner's
  go-ahead); the architect's operating rules keep such a commit off
  a PR's head once PR #28 is merged.
- **Interface languages other than English** (D13). Revisit when users
  ask for one.
- **A `dynamicRange` setting** to record an HDR display as HDR (D24).
  Revisit when the owner records content whose HDR highlights matter.
- **Rust**, also as a core under a Swift shell (D17). Revisit for a
  Linux or Windows version, or for encoder or container code of our
  own.
- **The command line driving the running app**, so that a terminal
  needs no permissions of its own (D19). Revisit when the owner scripts
  recordings from a terminal they don't want to grant screen recording
  to.
- **Screenshots as a fallback for the wrong-display fault**
  (`SCScreenshotManager`, right in 3 of 3 faulty runs). Deferred
  because it is a second capture path of unknown cost at 30 fps, and
  the fault has been seen only with virtual displays (D45). Revisit
  when a recording shows the event `display shows another display's
  picture` in real use, or the owner's unplug test shows the fault with
  real displays.
- **Choosing audio inputs one by one with auto mode off** (open in
  D34). Deferred because `all-inputs` covers the end-to-end tests and
  no one has asked (D45's design). Revisit when the owner wants a
  device left out that its audio mode records.
- **macOS 27 as the minimum.** The owner offered it on 2026-11-15;
  nothing found depends on it and the pipeline cannot build for it
  (D45). Revisit when a runner image with Xcode 27 is generally
  available (queued item 2), or if macOS 27 is shown to fix the
  wrong-display fault.
- **Frame rates other than 30 fps** (60, or 100 and more). The owner,
  2026-11-15: "maybe somebody would like to record at 60 or 100 fps, so
  we shouldn't make it too hard to change that." Kept open in B1: the
  frame rate is one named value that the tick grid, timecode and
  encoder derive from, with a test at a second rate; there is no
  setting. Deferred because D11 and D21 fix 30 fps. A screen shows no
  more frames than its refresh rate (60 Hz for most external displays,
  up to 120 Hz for ProMotion), and editors' timecode support above
  60 fps is unknown. Revisit when someone asks; it then needs its own
  design (setting, disk estimate, timecode above 60 fps, encoder load).
- **A short test recording that measures the system load**, like OBS's
  auto-configuration. The owner, 2026-11-15: "We could also do a 5 sec
  test recording at full quality without writing the files (or with
  writing to a temp folder we trash) to "measure" the system load and
  to show it to the user". The design stays open for it: `msr record`
  with `--duration` and `--output-folder` already makes such a
  recording, and the manifest's `framesRepeatedForLateness` shows
  whether the encoder kept up. Deferred because the v1 gate's one-hour
  measurement first shows whether load is a problem at all. Revisit
  when that measurement or a user shows recordings falling behind.

- **A recording across midnight.** The timecode starts over at
  `00:00:00:00`, so an editor places a file started after midnight
  before the earlier ones. Deferred because recordings across midnight
  are rare. Revisit when one is needed; options then are a timecode
  continuing past 24 h where editors accept it, or the manifest's
  offsets.
- **An `msr log` command** that runs the `log show` command for the
  person. Deferred because the command is in the crash report form and
  the README (D46). Revisit when people struggle with it.

## Done (recent)

- 2026-11-27: PR #35 merged by the owner: the CI test time cut
  (`scripts/test` on CI 5 min 16 s, was 11 min 26 s, no case dropped),
  one audio sync rule and a stateless guide track (D90), only
  actionable problems notify (D91), a source's first 2 s not measured
  for its clock drift (D92, the system audio's +20 ms gone in the
  owner's recordings), the owner's system audio ruling (D93), a
  top-tier audit's fixes. End-to-end 7 of 7 on 30fb2ac; the owner's
  try-out 2026-11-27 06.43.39 finalized every file.

- 2026-11-26: PR #36 merged by the owner: the homepage screenshots
  from release 0.20261126.118.

- 2026-11-26: PR #34 merged by the owner: before a sync is established,
  a reference no input syncs to hands over to one proven by a pair
  (D89); found by the dock line-in as the default input on the owner's
  Mac, where three microphones stayed unsynced. 3,200-seed sweep: 498
  more synced, 1 fewer; the owner's 15 recordings the same or better;
  CPU unchanged. End-to-end 7 of 7 on d64a9a9. Cost: CI's test step
  11 min 26 s (was 4 min 46 s).

- 2026-11-25: PR #32 merged by the owner, release 0.20261125.116: items 49
  (a reconnected anchor is measured again, D85), 50 with 43 (only a
  call to action bounces the Dock, sets the badge or asks to report it,
  D84), most of 52; every synced microphone shows its sync, 0 ms
  included (D86); bugs are fixed where they are found (D87, proposed
  upstream as tektit/ai-working-model#7); a failed writer starts a new
  file at once (D88); screenshots wait until the audio rows are final.
  End-to-end 7 of 7 on 9336a12; the owner's try-outs at home and at
  work (an unplugged screen with a BRIO) looked good in Resolve.

- 2026-11-24: PR #30 merged by the owner, release 0.20261124.108: item
  38 (microphones placed by their audio delay in the guide track, D80,
  with hindsight at Stop and short sync texts after the owner's first
  try-out), item 47 (silence after gaps is a problem, D81), item 48
  (homepage screenshots from the owner's Mac, D82) and the unmerged
  troubleshooting branch's entries. Reviews: one top-tier review and
  six delta reviews; end-to-end tests passed on bca6763; two try-outs
  on the owner's Mac (the second found item 49).

- 2026-11-24: item 46 resolved, not a regression: the end-to-end
  tests failed 9 of 10 runs on a busy Mac (a Lima VM, ClamXAV, a
  backup, DaVinci Resolve; load 10 to 15) for the release, the previous
  release and local builds alike, and passed on the idle Mac. Recorded
  in PR #29 (`docs/design/end-to-end-tests.md`, `docs/troubleshooting.md`).

- 2026-11-23: PR #27 merged by the owner: item 12 (cameras, D74, D76),
  items 36 and 37 (D73), the wake bug, the homepage's claim, story and
  workflow, the 1080p camera limit with its toggle, cameras another
  app uses (Core Media I/O), mouse-over details, the audio delay
  measured while recording and applied in the timeline file (D77),
  problem lines red or orange with a capped, scrolling area (D78), the
  guide limiter at −6 dBFS (D75) and a clearly late microphone leaving
  the guide track (D79). Reviews: adversarial and delta reviews of
  every round; real cameras on the owner's Mac (orientation turn, the
  Osmo leaving the guide track, listened to in Resolve); end-to-end
  tests passed on b35bce7; two CI-only failures fixed (Swift 6.3, test
  timing; `docs/troubleshooting.md`).

- 2026-11-22: PR #26 merged by the owner: item 21 (meters, input
  volume, no audio; absorbs item 11, D69), item 19 (D70), item 31,
  item 33 (D71), item 34, item 32's screenshots from the published
  build (D72), item 35 measured. Reviews: two top-tier reviews and a
  delta review; end-to-end tests passed on 0a77368. Closed with it:
  item 26 (the owner, 2026-11-22: "OK to close, especially with the
  OTIO file").

- 2026-11-22: PR #25 merged by the owner: item 23, a DaVinci Resolve
  timeline file in every recording folder, written at Stop and by
  `msr timeline` (D68), in the form Resolve 21.2 exports; the
  resolution set by hand, as its first marker says. Reviews: top-tier
  full and delta reviews; end-to-end tests passed on c5a4bbc.
- 2026-11-20: PR #23 merged by the owner: item 3's first part, the
  end-to-end tests (seven scenarios through `msr record` in a throwaway
  tart VM on the owner's Mac, D63, D67), with item 27 (a failure's
  repeats counted, D65), item 28's evidence round (D66) and the app's
  window captures in light and dark. Reviews: top-tier full and delta
  reviews of every round; 5 end-to-end runs in a row on e663784.

- 2026-11-19: item 28, the hosted runner's writer failure: the
  evidence round (D66) found our recorder feeds correct frames and the
  failure is GitHub's host encoder; the end-to-end tests moved to a
  tart VM on the owner's Mac (D67), in PR #23.
- 2026-11-19: item 27, a failure's repeats are counted on standard
  error, not printed (the owner: "repeat problems should be handled
  smartly"); in PR #23, D65; `system audio started` is told once its
  file has started.
- 2026-11-19: PR #24 merged by the owner: item 24, diagnostics. One
  error detail for every error (domain, code, underlying errors; the
  manifest's `errorDetail`), a test against `localizedDescription`;
  an append-only `recording.log` in every recording folder with the
  starting situation and the detail lines; **Report a problem**: the
  app's next start after a recording with problems offers the
  prefilled problem report form and shows the two files to attach,
  and `msr record` ends its summary with the link (one link builder
  with the crash report's). Agents testing on the owner's Mac set a
  scratch `HOME`. D64 (partly reverses D46). The owner checked the
  notice and the link by hand. Reviews: one top-tier review, two delta
  reviews, the last fix diff read by the architect.

- 2026-11-19: PR #22 merged by the owner (Markdown only, no release):
  item 17. Rounds are pushed with the skip-ci marker, so they start
  no run; the commit about to be marked ready carries no marker and
  starts the one pipeline run; a PR title or description never holds
  one of GitHub's skip strings, since squash merges take the PR title
  and description (the owner's repository setting, 2026-11-18). The
  setup skill is removed. D61, superseding D56 in part. A first
  design (rounds kept local, pushed once) was signed off and replaced
  the same day after a top-tier review. Reviews: three top-tier
  rounds.
- 2026-11-19: PR #21 merged by the owner: item 1a, audio only (the
  recording resolution None; at None the system audio needs a
  readable main screen, a microphone-only recording reads no screen;
  nothing to record refuses to start), item 6's first step and the
  icon's dark-mode frame. D62. Verified: the tests, the build and
  the smoke test locally and in one pipeline run; live runs at None;
  a 30-minute run with a replug (item 6). Reviews: a top-tier review
  and its full re-review.
- 2026-11-18: item 18, dark mode in the app, closed by the owner
  without a change: a tester's screenshots showed the start and
  status windows in dark mode, readable, the dimmed rows included.
- 2026-11-17: PR #20 merged by the owner, release `v0.20261117.52` (its
  build re-run after GitHub found no runner, again): the homepage's
  collage of the three windows with arrows from Start and Stop, the
  wide layout, the features from README (with "In sync after hours"),
  dark mode, the red download button; `scripts/install-app` with
  `--release` and `--snapshot <n>`; `--help` for the scripts and the
  crash form's log command as a comment (D60). The tests' stand-in
  app no longer writes crash reports (troubleshooting). Unverified until
  someone opens a crash report issue: that GitHub hides the comment.
- 2026-11-17: PR #19 merged by the owner, release `v0.20261117.51`
  (its release job re-run after GitHub found no runner): the clock
  drift correction (D57), `msr record`'s status line, output split and
  `--quiet` (D58), the command line polish and the order of sources
  (D59, was queued item 1). The owner confirmed D57 to D59 and ruled
  that `--quiet` writes no warnings, only errors. One hour on the
  owner's Mac: the Razer and the BRIO kept the same lag by room sound
  where uncorrected they would have drifted 420 ms apart; CPU 37 % of
  one core. CI's one failure was the clock drift test suites starving
  three async tests (`docs/troubleshooting.md`). UNVERIFIED: a gap
  within a stream, a click test through the speakers. Reviews: an
  adversarial review of each change, delta reviews of every fix.

- 2026-11-16: PR #16 merged by the owner: the tester guide's "What to
  test and send" (a one-hour recording, a screenshot of the start
  window, `recording.json` of every recording, a few sentences; not
  the recordings). The owner's idea: the screenshot instead of `msr
  version` and `msr list`, whose permissions are Terminal's. Reviews:
  standard tier (Markdown only), two delta rounds.
- 2026-11-16: PR #15 merged by the owner: the homepage shows the start
  and status windows and fits phones (measured at 320 and 375 px).
  Cloudflare's preview URL worked for the first time (PR #13 had
  none). A Retina screenshot is named `-2x.png`: Cloudflare redirects
  URLs with `@`. Reviews: one top tier, two delta rounds. Leftover:
  the start window screenshot is 1x and looks soft on Retina screens;
  retaking it is the owner's call (`homepage/README.md` says how).
- 2026-11-16: PR #14 merged by the owner: naming and window polish
  (D55): `Screen <n>`, `Audio <n>`, `Audio 0 - System`, the "Audio
  inputs" guide mix, icons in the window table, the tagline in the
  header, windows as wide as their table, the status window keeping
  its width, the banner and header rule in `msr check`; release
  `v0.20261116.43`. Reviews: one top tier, three delta rounds, the
  last NIT commit read by the architect. Leftovers, kept here until
  they land:
  - The owner's check on the real screen of the window widths and the
    banner was asked for before the merge; its result is not recorded
    here.
  - A one-word-per-concept pass: the window's tagline was called "the
    claim" in this backlog, and the process docs use "claim" for a
    stated fact; check the process docs' "claim" and "evidence label"
    against the glossary (item 4's naming pass).
  - `docs/design/recorder.md`, the "Stop" bullet of the status window:
    two lines over 72 characters.
- 2026-11-16: PR #13 merged by the owner: the first tester release
  (D53, D54): the fixes, the window, the homepage, the tester guide,
  the problem report form, the contributor clause. Reviews: one top
  tier, three delta rounds. Leftovers, kept here until they land:
  - `Recorder.stopping` is never emptied (harmless; item 4).
  - The live telling of display and audio failures in `Recorder` has
    no unit test (`Recorder` is not built in any test); verified only
    live (item 4's `DisplayCapture` stand-in).
  - The last mix's wait for the sound is unit-tested only; one live
    recording on the owner's Mac checks the guide tracks' end (after
    item 1, announced to the owner).
- 2026-11-16: PR #12 merged by the owner: B2, the audio, with B1's
  follow-ups (D48 to D52); release `v0.20261116.33`. Leftovers, kept
  here until they land in a later PR:
  - **Open, found on `12f846a`:** in the owner's app recording
    (`2026-11-16 12.24.51`), the DELL's file writer fell behind twice,
    within about 3 s after the Wacom changed USB-C port and the built-in
    display came and went: its files end at 33.0 and 68.6 s and the next
    start at 38.0 and 75.3 s, so the main display lost 5 and 7 s.
    Not seen with a virtual screen on the same build, nor in the
    owner's Wacom replugs on `7ad0b6b`. The recorder gives a writer 2 s
    before it ends the file. To settle with a `--debug` run during a
    Wacom port change: whether it is the hardware encoder stalling
    through macOS's display and USB reconfiguration, and whether a
    longer allowance (frames held, not dropped) keeps the file.
    Not reproduced by the lid alone (`12.50.45`) or the Wacom port
    change alone (`12.41.06`) from `msr record`. The owner
    (2026-11-16): "if after a few seconds the recording is again good
    then I'd accept that. Main goal is auto-recovery after changes and
    continuing the recording instead of giving up". The recording did
    recover by itself, so this does not hold up B2; shortening such
    gaps belongs to the USB resilience analysis (running).
  - Guide tracks end with about 0.3 s of zeros at Stop although the
    microphones recorded sound then (`2026-11-16 12.29.59`): the audio
    sources stop at the same moment as the display files' last mix.
    Stop the audio sources after the display files' last mix.
- 2026-11-15: PR #11 merged by the owner: B1, the displays (D45, D46,
  D47). The owner's runs: reconnects, frame size changes, the lid,
  Ctrl-C and the status window from `msr record`; Resolve and Kdenlive
  align the display files by timecode. The test crashes of 2026-11-14
  were the first failing run of a test-first change and need no fix;
  a crashing test fails `scripts/test` (checked 2026-11-15).

- 2026-11-15: PR #10 merged by the owner: the virtual display and
  audio drift experiments. The owner signed off the recording core's
  display half (B1) and split the core in two PRs (D45).
- 2026-11-15: PR #9 merged by the owner: settings and auto mode
  (D44): Native is the looks-like size, four audio modes, a Mac without
  a microphone records, one table of what will be recorded, the
  settings file only read and written by the window and `msr settings`
  with flags. The owner tried local builds during the review.
  The owner confirmed the icon of `v0.20261115.12` and considers PR
  #1's open re-checks done through the snapshot releases.
- 2026-11-15: PR #7 (app icon rendered from the vector drawing, the
  owner's Gemini artwork in `assets/icon/`) and PR #8 (versions
  `0.<YYYYMMDD>.<N>`, D42; Copilot an optional extra, D43) merged by
  the owner; branches deleted.
- 2026-11-15: PR #6 merged by the owner: crash reports through GitHub
  (D40) and the HiDPI crash fixed by removing the start window's popup
  menus (D41); checked by the owner ("I couldn't provoke the crash").
  The branch is deleted.
- 2026-11-15: Copilot's review findings on #1 and #2 fixed (PR #4,
  with D38), one deferred to the crash reports PR; agents mark the PRs
  they open ready after Copilot reviews the draft (PR #5, D39).
- 2026-11-14: the skeleton and pipeline PR (#1) merged, with D25–D34
  and D36; the end-to-end test design (PR #2, with D35) agreed (D37)
  and brought to `main` with PR #3.
- 2026-11-13: the owner's rulings on auto mode, the settings file, the
  default microphone and end-to-end tests (D34).
- 2026-11-12: v0 design agreed (D17–D24); it settled the former queued
  items "v0 design", "build and release pipeline" and "test strategy".
- 2026-11-12: project setup with the starter (D1–D16).
