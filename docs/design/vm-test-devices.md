# The end-to-end VM's test devices

The authority on the VM test devices: the test camera and its feed, the
audio relay and the test microphone, the marks, the flash helper, the
truths, their bounds and their numbers. The scenarios and the driver are
in [end-to-end-tests.md](end-to-end-tests.md), how a calibration run
measures in [calibration.md](calibration.md); terms are the glossary's
([../glossary.md](../glossary.md)). Part 1 is the current design; the
appendix holds the installation, every component, and the history.

## Why calibration needs test devices with a known delay

`msr calibrate` measures how late each camera's picture and each
microphone's sound arrive (the picture delay and the audio input
delay). A wrong value silently shifts every later recording, so the
owner's rule is quality over coverage: refuse a doubtful value, never
save a wrong one. A test can only call a value wrong if it knows the
right one, and a real device cannot tell its own delay; simulations
skip the real path (capture, time stamps, files). Only **devices whose
delay the test chose, and can measure without the recorder's
calibration code,** can say "saved 0.2101 s, the truth is 0.1667 s:
wrong".

They live in the end-to-end VM (a tart clone of macOS 26, D67): no
camera and no microphone of its own, SIP off for the camera extension
(never on a person's Mac), and a clean copy-on-write clone every run.

## The picture

```
 the Mac (the host): scripts/end-to-end-test, tart --no-graphics --no-audio
 └── the end-to-end VM's clone msr-end-to-end-run-<pid>
     │
     │  msr --debug calibrate --unattended
     │    ├── flashes every screen white 10 times ──────────┐
     │    └── plays 10 calibration tones on the default     │
     │        output (Apple Virtual Sound Device) ──┐       │
     │                                              │       │
     │  the driver, msr-end-to-end                  │       │
     │    ├── the feed (TestCameraFeed) ◄───────────────────┘ screenshots, one per feed frame
     │    │     every 1/30 s a feed frame: the screen as it was
     │    │     the feed delay ago, its number in a frame counter
     │    │     └──► MSR Test Camera Feed ──► MSR Test Camera (reports USB)
     │    │                                     └──► recorded by msr as a camera
     │    └── the audio relay (AudioRelay) ◄────────┘ a Core Audio process tap
     │          plays what it heard the relay delay later
     │          └──► BlackHole 2ch, the test microphone
     │                └──► recorded by msr as a microphone
     │
     │  helpers, each a process of its own (the tap leaves the driver's own sound out)
     │    ├── marks: 4 clicks at known output times → the tap offset, every run
     │    └── flash helper: flashes + clicks for the recording that
     │        follows `calibration` (its played clicks, lip sync reported)
```

- **The test camera** is a Core Media I/O camera extension
  (`Sources/TestCamera`), only in the end-to-end VM's image: "MSR Test
  Camera" reports USB, so auto mode records it; "MSR Test Camera
  Virtual" proves a virtual camera is left out; "MSR Test Camera Feed",
  the feed device, is the driver's way in, sent on unchanged.
- **The feed** delays the screen by the feed delay, 30 to 300 ms from
  the seed, the range of real cameras (a BRIO about 30 ms, an Osmo
  Pocket about 145 ms, as calibration measures them since 2026-12-05), and
  stamps each feed frame's number in a frame counter of 16 blocks.
- **The audio relay** plays the VM's system audio into BlackHole 2ch,
  **the test microphone**, the relay delay later (80 to 600 ms from the
  seed), with a microphone effect: clean, noise, a low level, silence.
- **The marks** give the tap offset; **the flash helper** flashes and
  clicks in step for the recording after `calibration`, and tells when
  it played each click.

## The truths, and what they lean on

A truth must come from things the recorder's calibration code never
touches; otherwise the test only checks the recorder against itself.

**The camera's picture delay, picture against picture.** The feed
knows which feed frame first showed each flash it saw. In the
recording, the camera file's frame carrying that frame counter is
where the camera showed the flash. The truth is the median, over the
flashes, of that time less the screen file's flash before it, both on
the recording's time. A screen file's flash is a rise of its brightness
through the middle between its darkest and brightest frame, not one
lit for more than `flashLongestLit` (0.5 s, counted in the file's
frames): the screens coming back at a calibration run's end, lit for
about the second the recording runs on, are no flash; counted, they
moved the median by a frame (`calibration-fuzz` on ea058f0, the lit
scene). It reads frame counters and brightness from the
decoded files with ffmpeg and uses no rule of the recorder. A scene
effect cannot fool it: the frame counter does not care what the
picture looks like.

It is not the feed delay: it adds the feed's capture lag.

In a calibration run, whose `recording.json` keeps each frame's capture
time, both files are read on capture times, as calibration measures:
the camera's flash halfway between the capture of the last frame
before its feed frame and the first one showing it (it came between
them), the screen file's at its first frame showing it. A frame's wait
for its tick is then no part of the truth, nor of the saved value. In
the recording after `calibration`, which keeps no capture times, the
truth stays on the ticks and is only reported. On the VM's frames,
which jump in one frame, the halfway crossing calibration uses gives
the same middle; whether it places a real camera's partly exposed frame
right, the VM cannot tell: that is the owner's live batches' (decisions
log, 2026-12-05).

**The saved picture delay carries half a frame.** Since the centered
lip sync (the owner's ruling, 2026-12-06; calibration.md), a
calibration run saves the camera's halfway delay plus half its frame
interval, so its flashes land on the tick nearest them. A calibration
run's saved value is judged against the truth (picture against
picture) plus half the feed's frame interval (1/60 s,
`TestCameraFeed.frameInterval`), within one frame either way
(`CalibrationJudge.camera`).

The truth does trust the recorder's files: where the camera file and
the screen file put their frames and, in a calibration run, the capture
times `recording.json` keeps for them. **Two bounds** check each file's
timing against the VM's clock, where the driver stamped its feed
frames and screenshots. Neither uses the recorder's calibration code;
both convert the driver's stamps onto the recording's time through
`recording.json`'s `started`, and read each file's frames from its
`start` there, so a wrong `started` would escape both.

1. **The camera file's placement.** The same median, but with each
   flash's feed frame stamp in place of the time of the camera file's
   first frame showing it, less the same screen file flashes, must lie
   within a frame of that first frames' median. It shares the screen
   file's flashes with the truth. It runs in the calibration runs, on
   the capture times the manifest keeps, which it checks against the
   feed's stamps. When the truth was on the ticks, camera frames placed
   2 ticks late moved the truth with them, and only this bound turned
   red (fault e, below). On capture times a frame's placement moves
   neither the truth nor the saved value; where the camera file put its
   frames on the ticks is checked by the per-flash placement check of
   the recording after `calibration`, in `calibration` only.
2. **The screen file's placement.** The screen file's flashes against
   those the feed's own screenshots saw (nearest within 0.5 s, median)
   must lie within two frames (a screenshot may come up to a frame late), on
   the capture times in a calibration run. It shares nothing with the
   camera file; it checks the screen file.

In a clean run there is also a direct check: the camera file's own
brightness flashes, less the screen file's, must agree with the truth
within half a frame.

**The test microphone's audio input delay = the relay's own delay +
the tap offset.** For each sound of the run, the relay notes when its
tap heard it start and when it wrote that sample into BlackHole, both by
the devices' own time stamps; the relay's delay is the median of the
differences (`RelayDelay`). The tap offset is how much later the tap
stamps a sound than the output played it: about +21 ms, changing with
each start of the devices, so the marks measure it before and after
every `msr calibrate` and around the recording after `calibration`. Neither shares anything with the recorder. A run
is not judged when the relay delayed its sounds more than half a frame
apart (a slip that moved its sounds). A slip that moved none no longer
skips the run's microphone (2026-12-06, appendix C, 22): of 9 runs skipped
then, 5 saved a value, all within 1.5 ms of the truth. The relay's delay
is drawn from 80 ms, above its own latency (30 to 44 ms), below which it
copies nothing. Precision, and the planted faults c and g, are pinned in
the synthetic file tests that run in CI; the VM proves the plumbing on a
real macOS (decisions log, 2026-12-06).

**The recording after `calibration`** lines up its files by the saved
values: the test microphone's clicks against the system audio's, less
the tap offset and the saved system audio delay, within half a frame.
That proves each delay is applied as saved, not that the saved system
audio delay is true: nothing in the VM can judge that. The camera file
is judged by the feed's stamps, every flash on its own: each flash whose
feed frame lies within the file's frame counters (the feed runs before
and after the recording), less its stamp and the picture delay, must
lie within half a frame and 1 ms either way (`cameraPlacementTolerance`:
a frame shows at the tick nearest it, and the saved picture delay
carries the camera's half frame), at least `lineUpLeast` (3) of them. The screen
file is judged by bound 2 on the flashes the feed saw while it
recorded, and fails when fewer than half of those are in it. The test camera's flashes against
the screen file's are only reported: the screen file's lag moves by up
to a frame from flash to flash, on the owner's Mac as in the VM
(appendix C, 25), so neither file is judged against the other. **The
played clicks**: each click in the test microphone's file, the file
placed by `recording.json`'s `started` plus its `start` (not its
timecode, which rounds the start to a frame: −12.0 to +14.3 ms seen),
must lie within half a frame and 1 ms either way of when the flash
helper played it (every second from its tone's start, until the helper
is stopped after the recording, so a click after its last flash counts
too), at least `lineUpLeast` of them (`PlayedClicks`): the
saved audio input delay takes the relay delay and the tap offset out.
**Lip sync** is reported, not judged (the owner's ruling, 2026-12-06):
the test camera's flashes less the test microphone's clicks (the
recording's offset), beside the physical offset, the feed's first
screenshot showing each flash less when its click played, and their
difference. Each file is judged against the rig's own records instead.
The feed takes one screenshot per feed frame, so its first sight comes
up to a frame after the light: expect the recording's offset about half
a frame below the physical one.

## The fuzz: seeds, scene effects, microphone effects

The property: **every value is right within a frame, or refused; never
wrong.**

- A camera's value is right within one frame of a 30 fps camera
  (1/30 s) of its truth plus half a feed frame; a microphone's within half a frame (1/60 s), each plus
  1 ms for rounding (`CalibrationJudge`, `EndToEndValues`).
- A value not saved is refused. That is allowed in the fuzz, as the
  recorder is meant to refuse what it cannot measure well, except in
  its clean run 0 (not skipped by the rig): refusing a clean scene fails.
- Any other value is wrong and fails the scenario.

`calibration-fuzz` makes one clean run and five more. Each of the five
gets the next scene effect and the next microphone effect from a drawn
start, so a handful of seeds covers every kind:

- **Scene effects** (`SceneEffect`), each a thing a real room does:
  motion, flicker, a reaction 120 to 180 ms after each flash (a
  person startled), a lagging picture (a reflection), an exposure dip
  with overshoot (auto-exposure), a dark room, a lit room. They exist
  so that a calibration rule that only works on a clean picture is
  caught.
- **Microphone effects** (`MicrophoneEffect`): clean, noise, a low
  level, silence. Silence must be refused.

Every random draw comes from the seed (`SeededDraws`). Each scenario
draws from its own stream, so `--seed <n>` replays a run exactly, alone
or in the full suite, unless an extra run is made (below): it draws its
delays from the same stream, so the draws after it, the recording's
included, differ from a replay without it; whether one is made depends
on the rig. `calibration` is stricter: two clean runs (up to two extra
runs, see "Rig-skipped microphone, extra runs"), a refusal fails too,
and then a recording on the last run's values (up to two extra
recordings, see "Rig-skipped recording, extra recordings"). That
run draws delays of at least 3 frames (100 ms), so a delay the
recording fails to apply moves its flashes or clicks visibly; its relay
delay is 0.25 to 0.6 s, beyond the system audio delay's reach.

**A shifted click in the recording is skipped only with the rig's evidence.**
The relay runs during the recording too. Its sounds' delays lying more
than half a frame apart during the recording (counted from its start,
not the marks before or after it) skip the click line-up and the played clicks as the
rig's, as in a calibration run. A click of the system audio file that moved apart from
the others (`movedApart`) is the rig's too when the tap offset the marks
measured after the recording differs from the one before by more than
half a frame (or went unheard): `AudioShift.rigMoved`. A marks helper
that fails after the recording is no rig evidence, and fails the scenario
("the rig's: the marks after the recording failed: …"), which still goes on
to its assertions and review files. Without evidence the shift may be the
recorder's: the click line-up is judged, a wrong one fails, and the run
log says so. The run log also has the recording relay's slips, its
sounds' delay spread and its tap offset after the recording.

**Rig-skipped microphone, extra runs.** In `calibration`, when the last
calibration run's microphone is skipped for `rigMoved`,
a relay delay that varied between the sounds it copied, or marks before
the run its tap did not hear alike (`RigSkip`), and
nothing has failed, up to 2 extra runs are made before the recording
(`EndToEndValues.extraCalibrationRuns`,
`Scenario.Calibrates.wantsAnExtraRun`), each judged like any run (a wrong
value fails) and logged `extra run N of 2 is made before the recording`.
Marks not heard alike are the rig's own evidence: the rig alone plays
and hears them, before `msr calibrate` starts (a failure until
2026-12-06). No extra run when the relay copied no sound, checked before the marks
(a deaf tap hears neither; `MicrophoneRunEvidence`, tested): always a failure, never a skip (the deciding evidence for a deaf tap
against a recorder that played no tone would be the recorder's own file,
and "the rig's" needs the rig's own evidence); nor when something
already failed. If the last run is
still skipped, the recording's click line-up and played clicks stay unjudged
and the scenario fails as too few judged. No check is dropped and every
extra run is judged, but a scenario red only for a rig-skipped last
microphone can now go green on an extra run. The fuzz makes no extra runs.

**Rig-skipped recording, extra recordings.** In `calibration`, when the
recording's click line-up was skipped on the rig's own evidence during
or just before it (the relay's sounds' delays more than half a frame
apart or a shifted click with `rigMoved`, which skip the played clicks too; or
the marks before it not heard alike, which skip the played clicks too only when
the relay's delays also varied, as the played clicks need no tap offset;
`RecordingRigSkip`, tested; a missing audio file or a system audio file
without audio, the recorder's, or a flash helper without output, the rig's,
fails the click line-up first, never a skip, and the played clicks then are
judged unless the last run's skip or a varied relay delay skips them),
and their too-few-judged
failures are all that failed, up to 2 extra recordings are made with the
same calibration (`EndToEndValues.extraRecordings`,
`Scenario.Calibrates.wantsAnExtraRecording`), each judged in full and
logged `extra recording N of 2 is made`. Any other failure, judged or
not, ends the scenario red at once; if the last is still skipped, it
fails as too few judged. Found in the two runs on 18e1089 (2026-12-06):
the recording's single click line-up was skipped in both, by stalls of
the VM's audio, while every value judged was right (the owner's ruling).

**A skip never passes.** A check the VM test devices could not judge on
the rig's own evidence (the VM's audio shifted with that evidence, the
relay's delays varied, the marks not heard alike) is skipped, and too
few judged fails the scenario: `too few judged: N of M, at least L, the
rig's: …` (`JudgedCount`, `EndToEndValues.leastJudged`). A check that
failed on its own reason (a relay that copied no sound, no picture
delay truth, a missing or silent audio file) is a failure, never a
skip; with nothing skipped the line ends `none skipped`. At least:
every camera run; 4 of 6 test-microphone runs in the fuzz, 1 of its 2 to 4 in
`calibration`; the recording's click line-up and played clicks once each.

## The proof: faults that must turn the tests red

A test proves little until it fails when it should. Faults were put
into scratch builds of the recorder, one at a time, and run with seed 11
(appendix H):

| Fault in the recorder | `calibration` | `calibration-fuzz` | Caught by |
|---|---|---|---|
| a: camera measured against the aimed times | red | red | camera wrong (not re-run since capture times) |
| b: picture delay +2 frames | red | red | every camera wrong |
| c: audio input delay +1 frame | red | red | every microphone wrong |
| d: picture delay not applied | red | (records nothing) | the per-flash placement check of the recording, unit-tested (at 7df09c9 the camera's line-up against the screen and lip sync, both only reported since; not re-run) |
| e: camera frames 2 ticks late | red | red (on the ticks) | bound 1 alone, on the ticks; not re-run since capture times, where only the per-flash placement check of the recording after `calibration` can catch it, so `calibration-fuzz` no longer would |
| f: system audio delay's sign flipped | red | — | the click line-up (not re-run since capture times: with the system audio delay near 0, a flipped sign may stay within the line-up's 17.7 ms) |
| g: audio input delay applied twice | red | — | the played clicks, unit-tested (lip sync until 2026-12-06, reported since; not re-run) |
| h: a camera's half frame left out of its saved picture delay, or added twice | green | green | not in the VM: the saved value is judged within one frame of the truth plus half a feed frame and the per-flash placement uses the saved value on both sides, so either passes; only `CenteredLipSyncTests` (synthetic, each seen red) catches it. In the VM on ea058f0, 7 of 8 saved values were the truth plus 16.7 ms within 0.1 ms; the eighth, `calibration-fuzz`'s lit scene, a frame above that, still right within one frame. Kept so (the owner's ruling, 2026-12-07): the VM proves the plumbing, the synthetic tests and the owner's Mac the precision; a tolerance under half a frame would need the recorder to average its flashes for a quirk of the test camera |

## How to run it

Once: `scripts/end-to-end-setup` builds the end-to-end VM's image
`msr-end-to-end` with the test camera installed and approved
([end-to-end-tests.md](end-to-end-tests.md), "Running them"). A change
to the test camera means a new image: an extension upgraded in place
was listed twice and then lost.

Per run:

```sh
scripts/end-to-end-test --scratch-folder <new folder> --scenario calibration-fuzz --seed 11
scripts/end-to-end-test --scratch-folder <new folder> --scenario calibration
```

A fuzz run takes about 165 s, `calibration` about 60 to 85 s.

**The host must be idle.** The VM's audio runs on a real-time thread;
under load the VM logs "Audio IO Overload", tones go unheard, the
relay's stamps slip and the VM's whole audio shifts mid-run, moving the
test microphone's truth (the screen-mode scenarios fail the same way,
`-19092`, [troubleshooting.md](../troubleshooting.md)). Two gates:
before `tart clone`, `msr-end-to-end wait-for-quiet-host` waits up to
600 s for a 1-minute load of at most 6, else says `not run: host busy`
and exits 3; before each calibration scenario the driver probes the
relay for 3 s, and more than one slip in each of 3 probes, 20 s apart,
marks it `NOT RUN … host busy`. A run with no failure but a scenario
not run exits 3: neither a pass nor a fail.

The VM runs with tart's `--no-audio`, so nothing plays or records sound
on the Mac. [ASSUMED] Without it, the VM's sound device is the Mac's
own speakers and microphone (appendix C, hypothesis 1).

## How to read a result

`run.log` (copied to the scratch folder) has one `ok` or `FAIL` line
per scenario, then detail lines per calibration run:

```
calibration run 4: truth 0.3333 s, scene exposure-dip (strength 0.42, 0.369 s): saved 0.3667 s right
calibration run 2: the audio relay's time stamps slipped 4 times, up to 42.8 ms
calibration run 1: audio relay 0.083 s, by its time stamps 0.0830 s over 10 sounds (0.0 ms apart), its tap +21.2 ms (after the run +21.3 ms), noise (gain 1.000, noise 0.190), truth 0.1043 s: saved 0.1043 s right
judged: microphone runs: 5 judged, 1 skipped (run 0: the VM's audio shifted (a tone by -32.2 ms))
```

The driver says when a problem lies with the VM test devices rather
than the recorder; its messages call that "the rig's":

- **`calibration run 0: the rig's: the VM's audio shifted mid-run (a
  tone by -32.2 ms, the relay's stamps or the tap offset moved too), so
  the audio input delay (saved 0.3652 s) is not judged`.** A calibration tone in the recorder's own system audio file
  moved more than half a frame from its aimed time plus the tap offset,
  and the rig shows it too: the relay's stamps slipped beyond half a
  frame, or the tap offset the marks measured after the run differs from
  the one before by more than half a frame (or went unheard). The truth moved with it, so the test
  microphone is not counted. This is the host's load, not a recorder
  fault. A moved tone without that evidence may be the recorder's: the
  value is judged, and a wrong one fails.
- **`calibration run 0: the rig's: the relay's delay varied 37.8 ms
  between its 10 sounds, so the audio input delay (saved 0.3582 s) is
  not judged`.** A slip moved the relay mid-run; no truth.
- **`calibration run 0: the audio relay copied no sound, so no
  microphone is judged; …`**, one per such run, then `microphone runs:
  too few judged: 0 of 0, at least 1, none skipped`. A failure, never a
  skip (before 2026-12-06 the too-few line listed them as the rig's).
  Rerun on an idle host.
- **A wrong value ending in `the tap offset moved or went unheard by
  the run's end (…): maybe the rig's`** is a hint, not a verdict: rerun
  the seed on an idle host; still wrong, it is the recorder.
- **`calibration run 1: the rig's: the audio relay's tap did not hear
  its marks alike (marks-1.out), so no microphone is judged`.** No tap
  offset, no truth. Again load; a skip: in the last run it gets an
  extra run, before the recording an extra recording (the played
  clicks still judged). In `calibration-fuzz` too it is a skip (a failure until
  2026-12-06), the too-few-judged count its guard.
- **`the audio relay heard N sounds and copied M during the
  recording`** tells a VM that played nothing from a recording that
  lost the sound.
- **`… a repeat: the rig's: the feed did not send feed frame N`** (a
  detail line in the run log, like the other "the rig's" messages). The
  feed fell behind, so a repeat or gap in the camera file fully explained
  by feed frames the feed's own record says it did not send is not the
  recorder's: a detail line, not a failure (`FrameCounter.check`; the run
  of 2026-12-04: frames 73 and 74 showed feed frames 167, 167, 169 with
  168 unsent, 375 of 377 sent). A repeat where the next feed frame was
  sent, a gap larger than the unsent run, or any other gap still fails,
  as does a frame showing a feed frame the feed says it never sent. More
  than 2 % of the feed frames unsent
  (`EndToEndValues.maxUnsentFeedFrameShare`; the run above was 0.5 %)
  fails the scenario as `too few frames sent: N of M feed frames
  unsent, more than 2 %`: the
  rig's record is then too thin to judge on; the count includes the feed
  frames it skipped when it fell behind. The nth repeat in a row is the
  rig's only if n unsent feed frames follow the repeated one. The check
  and the 2 % bound apply to the scenario that checks the frame counter,
  `camera`.
- **The bound failures:** `the camera file's flashes lie … from where
  the feed stamped them`, `the screen file's flashes lie … from the
  feed's screenshots` and `the rig's truth … and the camera file's own
  flashes disagree` point at the recorder's file timing, or at the
  test devices if their own numbers are odd: look at the recording.

Kept per run: `calibration-<n>/` (the recording), `calibration-<n>.err`,
`marks-<n>.out`, `marks-<n>-after.out`; after `calibration` also
`flash.out`, `marks-recording.out` and `marks-recording-after.out`; in a `calibration` with extra runs, `calibration-<n>/` goes up to 3; each
extra recording has its own `recordings-extra-<n>/`, `logs-extra-<n>/`
and review folder `calibration-extra-<n>`. A failed scenario keeps `logs/system.log`: dozens
of `Audio IO Overload` in a run's 25 s mean a loaded host.

## Known limits

- **Some fault-free runs stay red** (fail closed, not `not run`;
  open): the VM's audio shifted mid-run at a load the gates passed, or
  a recording's audio came out silent, the recorder not ruled out.
- **The tap offset is known only for the Apple Virtual Sound Device.**
- **The recorder's system audio delay is not judged in the VM**, only
  applied as saved. The system audio carries every click twice, the
  original and the relay's copy 0.25 to 0.6 s later.
- **A screen file late by under about 0.1 s minus its real lag can
  pass** (the recorder's known limit); bound 2 catches over two frames.
- **A ScreenCaptureKit stream starves in the VM after a second**, cause
  unknown; the feed uses screenshots (appendix C, 3).
- **One camera format family** (30 fps, 1280 × 720, 720 × 1280), **one
  test microphone**; scene and microphone effects imitate a real room.

---

# Appendix: technical detail

Commit hashes below are PR #37's (`refs/pull/37/head`, branch
`camera-calibration`). "The VM builder's rounds" are the eight rounds
of the agent that built the test devices on the branch `vm-test-devices`
(2026-12-04, about 01:54 to 08:17 Europe/Berlin), merged at 8d2cccf;
its next round, on `e2e-r8`, brought the fault proof, too few judged
and the relay's own truth, merged at 7642493; the round after it, on
`e2e-r8` too, brought the host gates, the recording's camera bound, lip
sync by the feed, the slip rule and the relay counter, merged at
0934ea6 and 87d00bc.
The "spike VM" is the throwaway VM in which the test camera was first
proved possible (2026-12-03, about 23:00 Europe/Berlin). All times are
Europe/Berlin.

The decisions: decisions.md, the entries of 2026-12-03 and 2026-12-04
on the test devices (the owner's sign-off, then "The test devices as
built" and the corrections that end with "the test devices as
merged").

## A. The installation

A camera extension normally needs a person to click "Allow" in System
Settings. In the end-to-end VM nobody clicks, so the image build does
what the click does. The owner approved this, for the VM image only.

1. **SIP off.** `scripts/end-to-end-setup` disables it through Recovery
   with Packer's `tart-cli` template
   (`scripts/end-to-end-vm/disable-sip.pkr.hcl`) and fails unless
   `csrutil status` then says disabled. Nothing below works with SIP
   on.
2. **Build the bundle on the Mac** (`scripts/build-test-camera`).
   - `MSR Test Camera.app`: its main program is the driver
     (`msr-end-to-end`), and its `install-test-camera` subcommand asks
     macOS to activate the extension
     `org.schapiro.multiscreenrecorder.testcamera.extension` inside it.
   - macOS activates an extension only from the app that holds it,
     hence the driver as the bundle's main program
     (`InstallTestCamera` refuses to run as anything else: "runs only
     as the main program of MSR Test Camera.app, not as …").
   - Both are signed ad hoc. The app carries
     `com.apple.developer.system-extension.install`; the extension the
     app sandbox and the application group
     `org.schapiro.multiscreenrecorder.testcamera`
     (`scripts/end-to-end-vm/test-camera-*.entitlements`).
   - No Team ID or provisioning profile is needed with SIP off.
3. **Developer mode** (`scripts/end-to-end-vm/guest-install-test-camera`,
   as root in the guest). Over SSH, `systemextensionsctl developer on`
   fails ("AuthorizationCreate failed … no user interaction was
   possible", the spike's summary of the message). So the script saves
   the right `com.apple.system-extensions.admin`, writes `allow`, turns
   developer mode on, and puts the saved right back, also when it
   fails.
4. **Install and request.** `ditto` copies the bundle to
   `/Applications`. Its installer runs in the admin user's GUI session
   (`launchctl asuser <uid> sudo -u admin …`), because activation
   needs a user session. sysextd stages the extension and stops at
   `[activated waiting for user]`.
5. **The approval click, by hand: `/Library/SystemExtensions/db.plist`.**
   A Python step (stdlib `plistlib`, run with `-I`):
   - requires the extension listed exactly once, in state
     `activated_waiting_for_user` (or already `activated_enabled`);
   - sets `activated_enabled`;
   - **makes the staged program
     `<stagedBundleURL>/Contents/MacOS/TestCamera` executable
     (`chmod 0o755`);**
   - writes the plist back in its own format (binary or XML).

   The `chmod` is the non-obvious part. The state edit alone is not
   enough: in the spike VM launchd refused the staged program with
   "Permission denied", as sysextd had staged it at mode 644 and only
   makes it executable on a real approval.
6. **Restart.** `vm_stop` runs `sync` first (an image stopped right
   after an installation lost the installed files). After the boot the
   extension runs as `_cmiodalassistants`. The setup fails unless
   `systemextensionsctl list` shows `[activated enabled]` and
   `msr-end-to-end test-camera` lists the devices.
7. **Permissions.** `guest-configure-tcc` writes the Camera row with the
   others into TCC.db.

The camera's model string is `MSR Test Camera protocol 2`
(`TestCameraProtocol.version`). The driver stops when the VM's camera
speaks another protocol: `the VM's test camera speaks "<model>", the
checkout "<model>"; run scripts/end-to-end-setup`. Raise the number
with every change of what the camera and the driver exchange.

Image build: 22 minutes on 2026-12-04 with the 24 GB (compressed) base
image downloaded, about 28 GB on disk, on a busy Mac. The extension is
about 111 KB. In the spike VM, frames reached a client 1 to 4 ms after
their stamp (median).

## B. Every component and file

**The camera extension, `Sources/TestCamera/main.swift`.**

- Three devices: a camera with an output stream, the virtual one, and
  the feed device with an input stream relaying to the camera.
  AVFoundation does not list the feed device.
- All state lives on the device's queue. With nothing fed it sends its
  own pattern, grey with a moving white bar, so every frame differs.
- The custom property `vnsh` (`4cc_vnsh_glob_0000`) takes a
  `VanishRequest` such as `3000 portrait`: the device is removed and
  added back after that many ms, held that way.
- Unique IDs `6D535201-0000-4000-8000-00000000000{1,2,3}`.

**Shared with the driver, `Sources/EndToEndLogic/TestCameraProtocol.swift`:**
devices, formats (1280 × 720, 720 × 1280, 30 fps), the vanish property,
the protocol number.

**The driver's side, `Sources/msr-end-to-end/`:**

- `TestCameraFeed.swift`: the feed.
  - `ScreenCaptureKit` screenshots (`SCScreenshotManager`) at
    640 × 360, one per feed frame, its stamp aimed half a frame
    before the screen time that feed frame shows (`ScreenshotPace.next`),
    asked for earlier by the median of how late the last 15 stamps came
    after their asking (`ScreenshotPace.lead`), so a flash reaches the
    test camera the feed delay plus half a frame to one and a half
    frames after the screen showed it, a spread of one frame, as a real
    camera's (before 2026-12-06 at most 15
    a second, unaligned: a flash took 0 to 3 frames, 50 to 117 ms of
    spread across the flashes of one run, more than a camera's
    agreement span on capture times admits). Each one is timed by its
    stamp on the VM's clock and kept for 1 s beyond the longest feed
    delay. The run log gives how many a second came and how many feed
    frames showed no new one (each should show its own).
  - `LoadWatch.swift`: while each `msr calibrate` runs, a `ps`
    snapshot every 2 s; after it, the busiest processes by CPU time
    as a share of the run's time, and the audio overloads macOS
    logged (`ProcessLoad`, `SystemLog.overloads`), for the run log:
    which process was busy when the VM slowed down. It judges nothing.
  - Every 1/30 s, feed frame `index` stamped t shows the newest capture
    at or before t − D. Held portrait, it shows the screen's middle in
    9:16, boxed (D76).
  - It applies the scene effect and stamps the frame counter.
  - It keeps `flashesSeen` (a rise of mean brightness ≥ 0.3,
    `FlashTrail`; `flashesSeenHostTimes` on the host clock, as the
    flash helper tells its tone), `flashFeedFrames` (the feed frames
    that first showed each), their stamps, and `screenshotTimes`.
  - Troubles: stall, hold back, turn, vanish, another app taking the
    camera over.
- `TestCameraDevice.swift`: finds the devices through Core Media I/O,
  checks the protocol, sets the vanish property.
- `InstallTestCamera.swift`: the installer (`OSSystemExtensionRequest`);
  "macOS gave no answer to the activation within N s".
- `AudioRelay.swift`: the relay.
  - It reads a process tap of the system audio, the driver's own
    process excluded, through a **private aggregate** of the default
    output and the tap.
  - It writes BlackHole 2ch by **an I/O cycle of its own**.
  - It checks both run at one sample rate ("the audio relay's tap runs
    at …, the loopback device … at … Hz").
- `RelayMarks.swift`: `msr-end-to-end marks`.
  - 4 clicks of 48 samples, 0.25 s apart, the first 0.3 s after start.
  - It writes them in the output's own I/O callback at the first frame
    at or after each aimed time, and prints the played times.
- `FlashHelper.swift`: `msr-end-to-end flash`.
  - A borderless `.screenSaver`-level window with a `CAMetalLayer`,
    driven by the screen's `CADisplayLink`.
  - White for 0.3 s every 2 s from the tone's first sample
    (`flashPeriod`, `flashLength`).
  - On each white frame `addPresentedHandler` prints `flash <t>
    presented`, or `flash <target> display-link` when `presentedTime`
    is 0. It also prints `tone <t>`. Lip sync only logs these as
    "the planned"; its light is the feed's.
- `TonePlayer.swift`: the test tone (1 kHz, a click each second),
  timed from each render cycle's sample time, with playback breaks
  kept in a fixed buffer.
- `CalibrationScenarios.swift`: the runs.
  - Per run: delete the calibration file, start the feed and the relay,
    measure the tap offset, run `msr --debug calibrate --unattended
    --audio-mode all-inputs` (limit 180 s), measure the tap offset
    again, move the kept recording into the logs.
  - Then compute the truths and bounds (`pictureDelays`, with
    `placements`), judge, check `AudioShift` (a slip alone no longer sets the
    microphone aside, since 2026-12-06), and log. When the relay's sounds
    vary, each sound's onset and delay is logged.
  - The line-up and played-clicks checks of the recording after
    `calibration`, and the lip sync it reports.
- `CalibrationScenarios.swift`, the recording's checks: the system
  audio's original clicks without the relay's copies
  (`systemOriginals`), the click line-up less the tap offset and the
  saved system audio delay, the played clicks (`PlayedClicks`, against
  every second from the tone's start, the file placed by `started` and
  its `start`), their judged counts, and
  lip sync, reported (`reportLipSync`).
- `Driver.swift`: runs the relay through the recording after
  `calibration`, measures `marks-recording` before and
  `marks-recording-after` after it (a failing helper there is logged and
  is no rig evidence and fails the scenario), logs `the audio relay heard N sounds and
  copied M during the recording`, the relay's slips during the recording
  only (`resetSlips` at its start), its sounds' delay spread and the tap
  offset after.
- `CalibrationScenarios.swift` also: `lineUpFailures` checks the
  recording's camera file by `placementFailure`, every flash within the
  file's frame counters, at least `lineUpLeast` (within
  `cameraPlacementTolerance`, half a frame and 1 ms, either way of the
  stamp less the picture delay), and its screen
  file by `screenFileFailure` (bound 2 on the flashes the feed saw while
  it recorded; none seen is the rig's), in the calibration runs too, and
  reports the camera against the screen;
  `audioBusy(before:)` is the VM audio probe, a clean
  relay for `probeSeconds` (3 s), up to `probeTries` (3) times
  `probeRetryWait` (20 s) apart.
- `QuietHost.swift`: `msr-end-to-end wait-for-quiet-host`, run by
  `scripts/end-to-end-test` before `tart clone`; `getloadavg` every
  `hostLoadPoll` (10 s) up to `hostQuietWait` (600 s); `busyExit` 3.

**The logic, `Sources/EndToEndLogic/`, unit-tested in
`Tests/EndToEndLogicTests/` (`TestCameraTests.swift`, `ScenarioTests.swift`):**

- `CalibrationJudge.swift`: `CalibrationJudge`, `CalibrationTally`,
  `FlashOnsets`, `PictureDelayTruth` (`delay`, `screenFileLag`,
  `frameTimes`), `FfprobeFrames`.
- `AudioRelayLine.swift`: the ring buffer, played by time stamps; the
  slip counter (a block more than 1 ms from where the one before
  ended); `onsets` (≥ 0.15, half a calibration tone's peak of 0.3,
  after ≥ 0.1 s quiet, at most 64) and `copies` (when each onset's
  sample was written into BlackHole); `RelayDelay.measure` (the median
  copy − onset, none when they spread more than 1/60 s);
  `TapOffset.measure` (every mark heard once within 0.1 s, all
  agreeing within 0.5 ms, the median); `MicrophoneEffect`.
- `AudioShift.swift`: `rigMoved` (a slip beyond `limit`, or a tap offset
  moved by more than `limit` or unheard: the rig's own evidence that the
  audio moved); tone onsets in the system audio file (≥ 0.05
  after 0.15 s quiet); each tone placed at aimed + tap offset, at or
  after the file's first sample, its onset looked for 0.1 s before to
  0.8 s after; beyond 1/60 s is shifted (`shifted`), or for a file
  placed by its timecode, beyond 1/60 s from the median (`movedApart`).
- `TestTone.swift`: `SignalAnalysis.clickStarts`, a click's first
  sample above half the loudest after a 0.15 s gap, so the relay's
  louder copy neither splits nor moves it.
- `CalibrationJudge.swift` also holds `JudgedCount`: judged and skipped
  checks of one kind, and the `too few judged` failure.
- `LipSync.swift`: `FlashHelperOutput`; `physicalOffset(seen:toneStart:)`
  = median of the feed's first sight of each flash − the click played
  at or before it, reported only; `ScreenshotPace` (`next`, `ask`,
  `lead`: one screenshot per feed frame; `rate` for the run log).
- `PlayedClicks.swift`: `PlayedClicks.failure`, each click heard against
  the nearest played one within half a second, every one within
  `microphoneCalibrationTolerance` either way, at least `lineUpLeast`.
- `HostBusy.swift`: `load` (above `hostLoadLimit`, 6) and `audio` (more
  than `probeSlipLimit`, 1, slips); `RunTally.notRun` and its verdict
  `N of M scenarios not run: host busy` (exit 3 only when nothing
  failed).
- `CalibrationJudge.swift`'s `PictureDelayTruth.placements`: the camera
  file's frame time of each flash's feed frame less its stamp;
  `placementFailure` names the first flash outside the bound.
- `RecordedCalibration.swift`: the values the recording after
  `calibration` is checked with, the last run's own pair only.
- `SceneEffect.swift`, `CameraPicture.swift` (where a held picture
  lies in a frame, the frame counter's strip), `SeededDraws.swift`
  (SplitMix64), `Scenario.swift` (`calibration`, `calibration-fuzz`),
  `EndToEndValues.swift` (every range and tolerance: `feedDelays`,
  `relayDelays`, `recordedFeedDelays` and `recordedRelayDelays` (100 to
  300 ms and 250 to 600 ms, `calibration`'s recorded run), the host
  gates' values,
  `leastJudged`, `sceneEffects`, `microphoneEffects`,
  `cameraCalibrationTolerance`, `microphoneCalibrationTolerance`,
  `screenFileLagLimit`, `calibrationFuzzRuns`, `flashPeriod`,
  `flashLength`, `flashSeenRise`).

**Scripts:** `scripts/end-to-end-setup`, `scripts/build-test-camera`,
`scripts/install-end-to-end-tools` (ffmpeg, ffprobe, BlackHole 2ch by
SHA-256), `scripts/end-to-end-test`, and in `scripts/end-to-end-vm/`:
`lib.sh` (`tart run --no-graphics --no-audio`, SSH, login wait, stop
after `sync`), `guest-install-test-camera`, `guest-configure-tcc`,
`disable-sip.pkr.hcl`, `askpass`, and the test camera's plists and
entitlements.

## C. Hypotheses, and how each was settled

| # | Hypothesis | Verdict | How |
|---|---|---|---|
| 1 | Without `--no-audio`, the VM's sound device is the Mac's speakers and microphone | **assumed, never proved** | tart's help ("Disable audio pass-through to host"); the spike VM (2026-12-03, 23:05) heard all 10 tones at match 0.46–0.56, typical of a microphone hearing a speaker. Whether tart holds the Microphone permission could not be read (TCC.db needs Full Disk Access). Fixed anyway (b43748f). |
| 2 | The feed starves because the busy host slows the VM's window server | **disproved** | Screenshots taken in the same VM, at the same loads, saw 7 of 7 flashes while the stream saw 0–2 (the VM builder's round 2). The stream starves, not the window server. Its cause is unknown. |
| 3 | The recorder's own screen capture starves on another process's window too | **seen once, not since** | The VM builder's round 1 (2026-12-03 about 23:30, load 20–40): `msr record` capturing the flash helper's window starved like the feed's stream; the recorder's own flash windows did not. In round 7 the screen files showed every flash helper flash (camera against screen 0.0 ms). Cause unknown. |
| 4 | A window (tart without `--no-graphics`) cures the stream | **disproved** | 31–47 frames in 10 s and 0–1 flash with a window, as without (round 2). |
| 5 | The saved delays 38–71 ms above the truth are the test devices' | **disproved** | The kept recordings showed every screen file's flash 27–60 ms after the aimed time; the owner's Mac 16–65 ms (DELL, Wacom). The recorder measured cameras against aimed times. Ruled: measure against the screen files' flashes (decisions.md, "Picture delay against the screen files"). After that, no camera value was wrong. |
| 6 | The unheard calibration tones are the recorder's | **disproved** | A trace: every tone scheduled about 0.3 s ahead with the engine rendering, yet nothing reached either capture. |
| 7 | Back-to-back screenshots starve the VM's audio | **disproved as the cause** | Tones were lost with the feed's screenshots off too (1 of 6 runs), and pacing them to one per feed frame at a lower priority did not cure it (seed 12). The 15-a-second cap was kept: it cost the truth nothing then. Since capture times (2026-12-06) it does: one screenshot per feed frame, aligned to it, replaced it. |
| 8 | The VM is not run in time under host load | **assumed, strongly supported** | 30–245 "Audio IO Overload" per deaf run against 0–19 in runs that heard; overload lateness median 276 ms, up to 1.8 s (5 s in a run without the feed). Never tested on an idle host: none could be had. |
| 9 | A test-microphone value 24 ms short (seed 12) is the recorder's | **disproved** | The test microphone's tones came at +0.331 s for 3 and +0.308 s for 7, each a perfect match: the relay's delay stepped mid-run, right after an overload. Reproduced without the feed (+0.433 for 2, +0.393 for 8). |
| 10 | The test microphone's truth is the relay delay plus a constant 21.3 ms | **half right** | Clicks written via the output's I/O callback at known stamps were heard by the tap at +21.2…+21.6 ms in five starts; via an `AVAudioPlayerNode` (the recorder's way) the same, engine − callback = 0.0 ms. But one start gave −10.8 ms (outliers −3.6, −324.5 under load): it is per device start. Hence measured per run with the marks, and the reference run was removed. |
| 11 | Relay slips mean a wrong value | **disproved, then revisited** | A run with 18 slips measured all 10 tones at the truth. Since e590c1c the truth is the relay's own per-sound delay; but slips over half a frame came with every wrong value outside the faults: hypothesis 22. |
| 12 | A screen file starting a tick late comes from the discard-setting change | **disproved** | A trace showed screen frames with `displayTime` 0.3–4.2 ms after their arrival (4 of 6 traced starts). See E2. |
| 13 | Lip sync can use the screen file's flashes as the light's time | **rejected** | Circular: it would check the recorder against itself. Screenshots time a flash only to about ±67 ms. |
| 14 | macOS's presented time, or the display link's target, gives the light's time in the VM | **disproved in the VM** | Every flash reported `presentedTime` 0, though the screen and camera files showed them. The display link's target (190757f) was 45–65 ms early; since e648a37 the light is the feed's first screenshot of each flash, the display link only logged. |
| 15 | The physical lip-sync offset needs the tap offset | **disproved** | The test microphone's calibrated value already takes the tap offset out, so its clicks land at the played time. Physical = the feed's first sight − played (0227f52, e648a37). |
| 16 | The `scripts/test` SIGSEGV is the camera test it was attributed to | **disproved** | Four crash reports in `~/Library/Logs/DiagnosticReports` all stopped in `LidWatch.powerStateMessage()`. See E4. |
| 17 | The `virtual-screen` `-19092` failures are host load | **conjecture** | Matching history in troubleshooting.md. Not changed here. |
| 18 | The tests would turn red on a recorder fault | **proved for a to g** | Faults put into scratch builds, seed 11 (appendix H); at 7df09c9 and bdde731 all red, f and g judged. |
| 19 | The picture truth is independent of the recorder | **disproved in part** | Fault e (camera frames 2 ticks late) moved the truth with it; only bound 1 caught it. The truth shares the camera file's frame placement. |
| 20 | The relay's delay holds within a run once no slip shows | **open** | One run's relay delay varied 37.8 ms between its 10 sounds; cause unknown. It is not judged. |
| 21 | The recording after `calibration` has its camera file where it belongs | **proved by the feed's stamps; the screen file flakes (25)** | Lip sync +133.1 ms against a physical +6.7 ms at 497f573 came from the display-link light (14). The recording's camera placement bound held at 0.0–32.9 ms in every run of the round. |
| 22 | A relay slip over half a frame means the test microphone's truth is off | **supported; ruled in (bdde731)** | All 6 wrong values outside faults came with slips of 24.6–104.6 ms; the fault e fuzz run slipped 32.0 ms and saved 32.0 ms short; fault c's wrong values (slips 0–12.3 ms) were still caught. 28 right values would have been skipped; too few judged guards coverage. The architect accepted it: the evidence is the relay's own stamps. **Revised 2026-12-06 (the owner's ruling):** a slip alone no longer skips a run's microphone, only sounds' delays more than half a frame apart; of 9 runs skipped in 5 VM runs, 5 saved a value within 1.5 ms of the truth. A wrong value after a slip that moved no sound now fails the run, as a finding. |
| 23 | Back-to-back screenshots around every click disturb the VM's audio | **supported** | They moved the system audio's clicks by +119 and +173 ms in 2 of 3 runs; since 482fb03 only around the flashing clicks. |
| 24 | The recorded run's relay copy can pass as the system audio delay | **proved** | At a relay delay of 0.171 s the copy was saved as the system audio delay (0.172 s, seed 11); its window reaches up to 0.2 s. Since 9f1ee02 the recorded run's relay is 0.25–0.6 s. |
| 25 | The camera against the screen in the recording fails fault-free by chance | **settled 2026-12-05: judged against the truth instead** | About −100 ms (seed 11, fault f seed 12), placement 0. Causes: the frame tick placement (0–1 frame), the screen file's lag moving −16 to +34 ms between calibration and recording, the saved delay rounded to frames. On the owner's Mac (2026-12-05, two live runs) the screen files lag the aimed flashes by +17 to +57 ms, changing per flash, and the BRIO against the screen files reads 33 or 67 ms by flash: one frame of noise is screen capture's, not the VM's. The owner's ruling: each file is judged against the truth (every flash's feed frame against its stamp, the screen file by bound 2), the camera against the screen only reported (decisions.md, "Each file against the truth"). |
| 26 | Silent recordings (−91 dB peak) are the VM's load | **open** | 3 of about 30 recordings; the VM's log "HALC_ProxyIOContext::IOWorkLoop: skipping cycle due to overload". The recorder is not ruled out; the relay counter (fc022c1) will tell. Such runs stay red (the architect's ruling). |

## D. Ruled out: do not try these again

- **A ScreenCaptureKit stream for the feed in the VM.** It delivers
  complete frames for about a second, then about one a second. Tried:
  every capture size from 160 × 90 to 1024 × 768, queue depth 3 to 8,
  30 and 60 fps, with and without a window, a layer-backed flash, a
  forced display. Use screenshots.
- **Pacing the screenshots to one per feed frame at a lower priority**
  to save the VM's audio. The tones stayed unheard (seed 12); the VM's
  audio needs an idle host, not a quieter feed. (One per feed frame at
  the feed's own priority, aligned to its frames, is the feed's pace
  since 2026-12-06, for the picture's sake, not the audio's.)
- **Writing the feed into the camera's own device.** Core Media I/O
  then counts the camera as in use by another app, which the recorder
  treats differently (D76). Use the separate feed device.
- **One aggregate device holding BlackHole for the relay.** The relayed
  sound leaked into the recorded system audio, and the latency varied
  by about 25 ms between runs. Read the tap through a private
  aggregate of the output and the tap; write BlackHole by its own I/O
  cycle.
- **A second loopback device as the test microphone** (the signed-off
  design). Not needed: the VM's only output, the Apple Virtual Sound
  Device, counts as built in, so `msr calibrate` plays its tones there
  and the tap hears them.
- **OBS Virtual Camera.** It is listed as virtual (auto mode skips it),
  re-times frames so its delay is unknown, and needs the same approval.
- **A legacy DAL plug-in.** `msr`'s hardened runtime has no
  entitlement that would let it load.
- **The Virtualization framework's camera or USB passthrough.** It has
  no camera device; macOS 27's USB passthrough brings real hardware of
  unknown delay back.
- **`systemextensionsctl developer on` over SSH as is.** Lift the
  authorization right for that one step.
- **Only setting `activated_enabled` in db.plist.** The staged program
  also needs `chmod 755`.
- **Upgrading the extension in place.** It was listed twice and then
  lost. Build a new image.
- **A reference run for the test microphone's truth.** The tap offset
  moves per device start; measure it in every run.
- **The aimed flash times as the camera's reference** (the recorder's
  rule before the change to the screen files). The screens show
  flashes 16 to 65 ms later, unevenly.
- **A screen-file flash window of 0.15 s after the aimed time.** It let
  a screen file 0.1 s late save 267 ms where 350 ms was true. It is
  now 0.1 s.
- **Carrying values across runs in the driver.** The recording after
  `calibration` once used an earlier run's test-microphone value (E6).
- **The drawn relay delay as the test microphone's truth.** The relay
  can step mid-run; use its own per-sound delay (e590c1c).
- **A relay sound detector at 0.5.** Calibration tones peak at 0.3, so
  the relay heard nothing and no run was judged (fault f's runs); 0.15
  (497f573).
- **Finding clicks by their peak.** The relay's louder copy won; find
  them by their start (b9250f9).
- **Measuring a recording's click shift against times of day.** A file
  placed by its timecode is off by up to a frame, all clicks alike;
  measure against the median click (df90e4b).
- **Small delays in the recorded run.** A delay the recording did not
  apply hid inside the line-up's tolerance; draw 3 frames or more
  (333a9c2).
- **The display link's target as the light's time** for lip sync: 45 to
  65 ms early in the VM; use the feed's first screenshot (e648a37).
- **Screenshots back to back around every click.** The system audio's
  clicks moved by up to +173 ms; only around the flashing clicks
  (482fb03).
- **Screenshots back to back around the flashing clicks, and lip sync
  judged on them.** Dropped 2026-12-06 (the owner's ruling): each file
  is judged against the rig's own records (the camera's flashes against
  the feed's stamps, the test microphone's clicks against when they
  played), lip sync is reported, and the feed takes one screenshot per
  feed frame everywhere.
- **A recorded-run relay delay under 0.25 s.** Its copy fell within the
  system audio delay's reach and was saved as that delay (9f1ee02).
- **Calling a run `not run` after it started** because load rose: it
  stays red (fail closed); the gates come before.
- **Splitting ffprobe's frame lines naively.** A key frame's
  `pts_time` line ends in a comma; `FfprobeFrames.times` takes the
  first field.

Not tried, and why not: **a synthetic flash drawn into the feed**
instead of screenshots of the screen. The camera must show what the
screen showed, through the real path (the recorder's own flash as macOS
drew it, captured, time-stamped, written): a synthetic flash would need
the recorder's aimed times, which only the recorder knows, and would
miss the screens' own lag behind them, the very error hypothesis 5
found.

## E. Recorder bugs the VM test devices found

Each was fixed test first, in the recorder, and recorded in
[recorder.md](recorder.md).

1. **Camera frames lost at a file's start** (5ab7483).
   - The frame counter read back showed `frame 2 shows tick 96 after
     96, a repeat; frame 3 shows tick 98 after 96, a gap of 1`, and the
     manifest's `framesRepeatedForLateness` was 2.
   - `alwaysDiscardsLateVideoFrames` was on, so the frames captured
     while the camera's queue made the file's writer (at 3.076 and
     3.109 s) were dropped.
   - Now off. Test: `aCamerasOutputKeepsFramesThatComeWhileItsQueueIsBusy`.
   - Measured afterwards at load 42–44: the queue busy up to 186 ms, up
     to 11 frames back to back, a frame up to 364 ms after its stamp,
     none dropped.
2. **A screen file starting a tick late** (9312dcc).
   - Seen in 4 of about 15 recordings, all with a camera, under load:
     "the files of sources no event names start at 3.000 s to
     3.033 s".
   - Screen frames, never camera frames, carried a `displayTime` after
     their arrival. A frame arriving just before the common start was
     placed after it.
   - `VideoFileTicker.begin` now times a held frame no later than its
     arrival. Test:
     `aFrameHeldFromBeforeTheCommonStartStartsTheFileThereWhateverItsDisplayTime`
     (first tick 91, expected 90, before the fix).
   - Then 48 of 48 recordings started at 3.000 s at loads 9–70.
3. **Private aggregate devices listed as audio inputs** (a2c2985).
   - `CADefaultDeviceAggregate-<pid>-0` (transport `grup`, composition
     `private=1`) is made by Core Audio when `msr` plays its tones.
   - It is now left out. Test: `aPrivateAggregateIsNoAudioInput`.
4. **Use-after-free in the lid watch** (2749d11).
   - A signal 11 in `scripts/test` at load 88 was first blamed on a
     camera test. The crash reports showed `LidWatch.powerStateMessage()`
     called from IOKit's root-domain callback, reading
     0xfffffffffffffff8.
   - `LidWatch` handed IOKit an unretained `self` and had no deinit;
     the test `theStatusLineShowsZeroBeforeTheCommonStart` let one go
     unstopped.
   - No root-domain message came in 110 s of listening, 90 s of it
     under a CPU hog, so the test is deterministic:
     `aLidWatchLetGoWithoutCancelEndsItsNotification`. An `isolated
     deinit` cancels the watch.
5. **The same pattern in the screen-change callback** (9409225).
   - `CGDisplayRegisterReconfigurationCallback` took an unretained
     `Recorder`.
   - It is now `ScreenChangeWatch` with a weak reference
     (`ScreenChangeWatchTests.swift`). Found by reading, not seen
     crashing.
6. **A bug in the driver itself: a stale value** (the VM builder's
   round 7).
   - A run skipped for an audio shift let the recording after
     `calibration` use an earlier run's test-microphone value: `Audio 1 -
     BlackHole 2ch.mov: calibration basic with no audio input delay,
     expected full with 0.358…`.
   - The same mix-up gave a "133.3 ms flash" offset (feed at run 0's
     0.162 s, file at run 1's value).
   - `RecordedCalibration` now keeps only the last run's own pair.
     Test: `theRecordingUsesOnlyTheLastRunsOwnValues`.
7. **The calibration's reference** (hypothesis 5): not a crash, but
   the largest finding. Every camera value the recorder saved was
   16 to 65 ms too long, on the owner's Mac too. Calibration files
   from older try-out builds hold such values.

## F. Numbers from the runs

Host load on the Mac's 12 cores during the building session: 4 to 95.
The load came from ClamXAV, Swift builds, Finder at 99 % CPU and,
mostly, our own other agents' builds and labs; about 10 only once the
other builder had finished. Per round of the VM builder: 15–90 (1),
6–95 (2), 13–75 (3), 4–88 (4), 40–58 (the lip-sync runs).

**Feed capture in the VM (round 2, 10 s each):**

| Capture | Mode | Load | Frames | Flashes seen |
|---|---|---|---|---|
| SCStream, any size, depth 3–8, 30/60 fps | `--no-graphics` | 32–36 | 29–41 | 0–2 of 6–7 |
| same | with window | ~26 | 31–47 | 0–1 |
| layer-backed flash or forced display | with window | ~26 | 48, 46 | 1 each |
| screenshots back to back | with window | 20–32 | 408, 241 | 7 of 7 |
| screenshots back to back | `--no-graphics` | 57–80 | 120, 237, 270 | 6, 7, 7 of 7 |

Screenshots are stamped 10–20 ms before hand-off (one at 390 ms, load
80). With the 15-a-second cap: 371–391 captures per run (round 8).

**Camera values over time** (right = within a frame, plus 1 ms):

| Recorder | Runs | Right | Refused | Wrong |
|---|---|---|---|---|
| stream feed, seed 20261204 twice (the second with aa1eaac) | 8 + 8 | 2, 0 | 6, 7 | 0, 1 (reaction: 0.026 s saved, 0.169 s true) |
| aimed-time rule, screenshot feed (seeds 20261204, 11, 12) | 18 | 5 (20–27 ms high) | 1 | 12 (+42 to +66 ms) |
| screen-file rule, 2e433bf and 9decbb1 | 34 | 28 (23 exact, 5 one frame off) | 4 | 0 |
| 8d2cccf, seeds 20261204, 11, 12 | 18 | 17 | 1 (lagging picture) | 0 |

In the stream-feed runs (2026-12-04 about 00:30, load 50 to 90) the
test microphone was saved within 0.1 ms of the truth in all 5 judged
runs. A diagnostic run of 2026-12-03 found the test camera's flashes
0.03 to 0.17 s after the screen file's at a feed delay of 0.162 s,
sooner than the feed can show them: the screen file's late flashes
(hypothesis 5), seen before they were understood. Seed 7 (e003387, the
first picture-against-picture truth): truths 0.1667 and 0.2333 s at
feed delays of 0.146 and 0.220 s; the recorder saved 0.2101 and
0.2933 s.

At 8d2cccf the largest camera error was exactly one frame (0.3667 s
against 0.3333 s, 0.1333 against 0.1000, 0.3000 against 0.2667).

**Truth and bounds:**

- Truth − feed delay: +0.7 to +56 ms over 30 runs, median about +31 ms.
- Screen file against the feed's screenshots (bound 2): medians −20 to
  +25 ms over 36 runs; single flashes −88 to +78 ms.
- Camera file frames after their stamps (bound 1): 9–28 ms, one seed
  (11).
- The direct check in clean runs agreed exactly, e.g. 0.1667/0.1667
  and 0.2333/0.2333 s.

**Audio:**

- Tap offsets: +21.2 to +23.9 ms over the runs; one device start
  −10.8 ms.
- The recorder's system audio delay in the VM: −20 to −55 ms.
- Kept recordings put the system audio's tone 21.1–21.4 ms after its
  aimed time.
- Relay slips: 0 to 161 a run over all kept runs, a step up to 153 ms
  (the busiest, rounds 3 to 6); 0 to 109, up to 102 ms, in the round on
  `e2e-r8`.
- Mid-run audio shifts caught by `AudioShift`: −30.6, −32.2, −43.5,
  −51.1, −53.2, −63.4 ms; earlier, before it existed, −61 ms (0.3719
  saved against 0.4335) and −37 ms.

**Lip sync with the display link** (until e648a37): every flash's time
was the display link's target (`presentedTime` always 0 in the VM),
45 to 65 ms early; the screen file showed the flashes 25 to 61 ms after
it. Fault-free, lip sync held in 2 of 3 runs.

**Lip sync by the feed** (since e648a37): screenshots around the
flashing clicks 68 to 78 ms apart at most, so the tolerance was about
100 to 112 ms, both ways (since 0ee1149 one frame above and one frame plus
the spacing below, and not judged above 0.1 s). Fault-free judged runs passed; faults d and g failed it.

**The recording's other checks:** click line-up residual about 1 ms
fault-free (1.0 to 1.1 ms), fault f 26.6 to 34 ms off; the camera
placement bound 0.0 to 32.9 ms in every run.

**The host gates:** live 2026-12-04 with 16 CPU hogs (load about 93),
`wait-for-quiet-host` exited 3 after 607 s. In the mutation pass a
fault-free `calibration` went red once on a VM audio shift of +241.5 ms
at host load 3 to 6.

**Lip sync, before the display-link helper:** every flash came 95.6 ms
after its click in the test microphone's file: the flash helper's
window appeared 43.2 ms after its own stamp, and the test microphone's
clicks lay 52.3 ms before the system audio's (a −30.6 ms shift and the
21.3 ms tap offset).

**`virtual-screen-stress` under load** (9decbb1, load 59): "Screen 2 -
Portable Monitor.mov: ends at 7.07 s, expected 5.72 s to 6.72 s"; the
mode switch took 1.94 s.

The fuzz is cheap: about 165 s of the VM per seed. The VM costs disk
(28 GB image) and the Mac's quiet time, which is the scarce resource.

## G. The state at 87d00bc, and before

At 7df09c9 and bdde731, seed 11: faults a to g all red, f and g judged;
`calibration-fuzz` green fault-free; `calibration` fault-free red
twice, once on a silent recording (hypothesis 26), once on too few
judged after a mid-run audio shift (+241.5 ms); both stay red. The
camera against the screen flakes (hypothesis 25).

At 7642493, seed 11: `calibration-fuzz` ok; `calibration` red on the
recording's camera offset (hypothesis 21, then the display-link light). The noise run proved
the relay's own truth: saved 0.1043 s, truth 0.1043 s. Seed 12's wrong
value at 8d2cccf (below) is not yet rerun with it.

At 8d2cccf:

- `calibration-fuzz` seeds 20261204 and 11 passed. Seed 12 failed on
  one test-microphone value: 0.2655 s saved, 0.3316 s true, three
  slips in that run, "maybe the rig's", a relay step `AudioShift`
  cannot see. No run on an idle host was possible to tell.
- Test-microphone values: seed 20261204 3 right, 2 refused (noise,
  silence), 1 not judged (shift −32.2 ms); seed 11 5 right, 1 refused
  (silence); seed 12 3 right, 2 refused (silence), 1 wrong. Right
  values lay within 1.0 ms of the truth (e.g. 0.2483 against 0.2493 s).
- `calibration` and lip sync have never passed in a kept run (the last
  at 0227f52, load 40 to 58): the VM's audio shifted and the last run
  saved no test-microphone value, so the recording on full calibration
  never ran. Lip sync has never been judged on real numbers.

## H. The fault proof

Since 2026-12-06 faults c and g are pinned in the synthetic file tests
that run in CI too, each planted and seen red then:
`aMicrophonesAudioInputDelayIsWhereItsTonesCome` (c: a microphone's
delay saved a frame too large; before it, no CI test caught it) and
`aCalibratedInputsSoundIsPlacedEarlierByItsDelayOnce` (g: the delay
applied twice; before it, only a padding test caught it by chance).

Each fault was put into a scratch build of the recorder by a session
script (`mutate.py`, `mutrun.sh`, session scratch, not in the repo) and
run with seed 11, `calibration` and `calibration-fuzz`. The first
builds: a, b, c and e at df90e4b, d and g at afbc930, f at e590c1c, the
fault-free run at 497f573. The whole pass was rerun at 7df09c9 and
bdde731: all red.

| Fault | `calibration` | `calibration-fuzz` | What caught it |
|---|---|---|---|
| a: camera measured against the aimed times | red | red | camera wrong (0.2768 s saved, 0.2000 s true) |
| b: picture delay +2 frames | red | red | every camera wrong (0.2667 s against 0.2000 s) |
| c: audio input delay +1 frame | red | red | every microphone wrong (0.1126 s against 0.0793 s) |
| d: picture delay not applied | red | — (records nothing) | the camera-against-screen line-up (133.3 ms off) and lip sync; it showed only after 333a9c2 drew the recorded run's delays at 100 ms or more |
| e: camera frames 2 ticks late | red | red | only bound 1 (+82 to +92 ms); the picture truth moved with the fault |
| f: system audio delay's sign flipped | red | — | the click line-up, 26.6 to 34 ms off (at e590c1c not yet judged: the 0.5 detector) |
| g: audio input delay applied twice | red | — | lip sync (at afbc930 on an unjudged microphone) |

## I. Faults of the test devices fixed in the rounds on `e2e-r8`

- 3ce4ab0: a click placed before the system audio file's start counted.
- b9250f9: clicks were found by their peak, so the relay's copy won.
- df90e4b: a recording's click shift was measured against times of day;
  now against the median click.
- 333a9c2: the recorded run's delays were too small to show fault d.
- afbc930: the system audio delay was read from the wrong key
  (`systemAudioDelay` now read).
- e590c1c: the test microphone's truth from the relay's own time
  stamps.
- 497f573: the relay's sound detector at 0.15, below the tones' 0.3.
- c50f595: no screen is an error for the flash helper, not a
  zero-sized window.
- f364411, 757ec6f, 81fbb9d: the recording's camera had no bound of
  its own; now the feed's stamps place it.
- 81fbb9d: nothing kept a busy host from starting a run; now the host
  gates.
- e648a37: lip sync's light was the display link's target, 45 to 65 ms
  early.
- 482fb03: back-to-back screenshots around every click moved the
  system audio.
- 9f1ee02: the recorded run's relay copy could be saved as the system
  audio delay.
- 7df09c9: the click line-up had loosened to a frame; half a frame
  again.
- fc022c1: a silent recording could not tell the VM from the recorder;
  the relay counter.
- bdde731: a run whose relay slipped over half a frame was judged.
