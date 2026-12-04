# The end-to-end VM's test devices

This is the authority on the VM test devices: the test camera and its
feed, the audio relay and the test microphone it plays into, the marks,
the flash helper, the truths they give, the bounds on those truths and
their numbers. It explains the techniques that make an honest
end-to-end test of `msr calibrate` possible in the end-to-end VM,
without real hardware. The scenarios, the driver and the checks of
every recording are in [end-to-end-tests.md](end-to-end-tests.md); how
a calibration run measures the delays is in
[calibration.md](calibration.md). Terms are the glossary's
([../glossary.md](../glossary.md)).

Part 1 is the current design. The appendix holds the installation,
every component, and the history: hypotheses, what not to try again,
the recorder bugs found, and the numbers.

## Why calibration needs test devices with a known delay

`msr calibrate` measures how late each camera's picture and each
microphone's sound arrive (the picture delay and the audio input
delay), so a recording can put every source on the host clock. A
wrong value is worse than none: it silently shifts every later
recording. The owner's rule for calibration is quality over coverage:
refuse a doubtful value, never save a wrong one.

A test can only call a value wrong if it knows the right one. A real
camera or microphone cannot tell you its own delay; that is why
calibration exists. Unit tests with simulated signals check the
recorder's rules only against what the simulation's author believed
real devices do, and they skip the real path: capture, time stamps,
files. Only an end-to-end test with **devices whose delay the test
itself chose, and can measure without the recorder's calibration
code,** can say "the recorder saved 0.2101 s, the truth is 0.1667 s:
wrong". That is what the VM test devices are.

They live in the end-to-end VM (a tart clone of macOS 26, D67): it has
no camera and no microphone, so the test devices are the only ones the
recorder sees; the camera extension needs SIP off and a hand-approved
system extension, never done on a person's Mac; and every run starts
from a clean copy-on-write clone.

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
     │    ├── the feed (TestCameraFeed) ◄───────────────────┘ screenshots, ≤ 15 a second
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
     │    └── flash helper: flashes + clicks for the lip-sync check of the
     │        recording that follows `calibration`
```

- **The test camera** is a Core Media I/O camera extension
  (`Sources/TestCamera`) installed only in the end-to-end VM's image.
  It has three devices. "MSR Test Camera" reports USB, so auto mode
  records it. "MSR Test Camera Virtual" reports virtual, to prove auto
  mode leaves a virtual camera out. "MSR Test Camera Feed", the feed
  device, has only an input stream and is the driver's way in.
  Whatever the driver writes into the feed device comes out of "MSR
  Test Camera" unchanged.
- **The feed** takes screenshots of the VM's main screen, keeps a
  second of them, and every 1/30 s sends a feed frame showing the
  screen as it was the feed delay ago. The feed delay is drawn from
  the seed, 30 to 300 ms, roughly the range of real cameras (a BRIO
  about 70 ms, an Osmo Pocket about 150 ms, saved as 133 or 167 ms
  by frame phase). Each feed frame carries its number in 16 black and white
  blocks, the frame counter, read back from the recorded file.
- **The audio relay** hears the VM's system audio through a Core Audio
  process tap and plays it into BlackHole 2ch the relay delay later
  (0 to 600 ms, from the seed), by the two devices' own time stamps. A
  microphone effect is applied on the way: clean, noise, a low level
  or silence.
- **The test microphone** is BlackHole 2ch, a loopback device: what
  the relay plays into it comes back as its input, which the recorder
  records as a microphone. It is installed at a fixed version by the
  setup.
- **The marks** (`msr-end-to-end marks`) play 4 clicks a quarter second
  apart and print when the output played each. The relay notes when
  its tap heard them. The difference is the tap offset.
- **The flash helper** (`msr-end-to-end flash`) runs only while the
  recording after `calibration` records. It flashes the screen and
  clicks the test tone in step, and prints when macOS put each flash
  on the screen, for the lip-sync check.

## The truths, and what they lean on

A truth must come from things the recorder's calibration code never
touches; otherwise the test only checks the recorder against itself.

**The camera's picture delay, picture against picture.** The feed
knows which feed frame first showed each flash it saw. In the
recording, the camera file's frame carrying that frame counter is
where the camera showed the flash. The truth is the median, over the
flashes, of that time less the screen file's flash before it, both on
the recording's time. It reads frame counters and brightness from the
decoded files with ffmpeg and uses no rule of the recorder. A scene
effect cannot fool it: the frame counter does not care what the
picture looks like.

It is not the feed delay. The truth includes the feed's own capture
lag (a screenshot is taken some milliseconds after the screen changed)
and the camera's frames falling on the recording's ticks, so the camera
shows a flash a little later than the feed delay alone says.

The truth does trust the recorder's files: where the camera file and
the screen file put their frames. **Two bounds** check each file's
timing against the VM's clock, where the driver stamped its feed
frames and screenshots. Neither uses the recorder's calibration code;
both convert the driver's stamps onto the recording's time through
`recording.json`'s `started`, and read each file's frames from its
`start` there, so a wrong `started` would escape both.

1. **The camera file's placement.** The same median, but with each
   flash's feed frame stamp in place of the camera file's frame time,
   less the same screen file flashes, must lie within a frame of the
   truth. It shares the screen file's flashes with the truth, so it
   checks only where the camera file put its frames.
2. **The screen file's placement.** The screen file's flashes against
   those the feed's own screenshots saw (nearest within 0.5 s, median)
   must lie within two frames (a screenshot is up to 1/15 s late). It
   shares nothing with the camera file; it checks the screen file.

In a clean run there is also a direct check: the camera file's own
brightness flashes, less the screen file's, must agree with the truth
within half a frame.

**The test microphone's audio input delay = the relay delay + the tap
offset.** The relay delay is the driver's own number. The tap offset is
how much later the tap stamps a sound than the output played it: about
+21 ms, but not a constant, it changes with each start of the devices.
So it is measured with the marks in every run, before `msr calibrate`,
and again after it to see whether it moved. No recorder code is
involved.

**Lip sync** is checked in the recording that follows `calibration`.
The test camera's flashes less the test microphone's clicks must lie
within a frame of the physical offset: when macOS presented each flash
less when its click was played. No recorder file times either side.

## The fuzz: seeds, scene effects, microphone effects

The property: **every value is right within a frame, or refused; never
wrong.**

- A camera's value is right within one frame of a 30 fps camera
  (1/30 s); a microphone's within half a frame (1/60 s), each plus
  1 ms for rounding (`CalibrationJudge`, `EndToEndValues`).
- A value not saved is refused. That is allowed in the fuzz, as the
  recorder is meant to refuse what it cannot measure well.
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
or in the full suite. `calibration` is stricter: two clean runs, a
refusal fails too (the recording needs both values), and then a
recording on full calibration is lined up and lip sync checked.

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

**The host must be idle.** Check `uptime` before and after: a load
well below the Mac's 12 cores, and nothing heavy running, other
agents' builds and labs included. The VM's audio runs on a real-time
thread that only works when the host gives the VM its processors in
time. Under load Core Audio in the VM logs "Audio IO Overload" by the
dozens, calibration tones go unheard, the relay's time stamps slip and
its delay steps, and the VM's whole audio shifts by 30 to 60 ms
mid-run. The test microphone's truth then moves under the test's feet.
The screen-mode scenarios suffer the same way (`-19092`, see
[troubleshooting.md](../troubleshooting.md)).

The VM runs with tart's `--no-audio`, so nothing plays or records sound
on the Mac. [ASSUMED] Without it, the VM's sound device is the Mac's
own speakers and microphone (appendix C, hypothesis 1).

## How to read a result

`run.log` (copied to the scratch folder) has one `ok` or `FAIL` line
per scenario, then detail lines per calibration run:

```
calibration run 4: truth 0.3333 s, scene exposure-dip (strength 0.42, 0.369 s): saved 0.3667 s right
calibration run 2: the audio relay's time stamps slipped 4 times, up to 42.8 ms
calibration run 3: audio relay 0.227 s, its tap +22.3 ms (after the run +21.2 ms), low (gain 0.047, noise 0.000), truth 0.2493 s: saved 0.2483 s right
calibration-fuzz camera reaction: 1 right, 0 refused, 0 wrong
```

The driver says when a problem lies with the VM test devices rather
than the recorder; its messages call that "the rig's":

- **`calibration run 0: the rig's: the VM's audio shifted mid-run (a
  tone by -32.2 ms), so the audio input delay (saved 0.3652 s) is not
  judged`.** A calibration tone in the recorder's own system audio file
  moved more than half a frame from its aimed time plus the tap offset.
  The truth moved with it, so the test microphone is not counted. This
  is the host's load, not a recorder fault.
- **`calibration run 3 (low): the audio input delay of BlackHole 2ch
  saved 0.2163 s, truth 0.2484 s; the relay slipped in this run: maybe
  the rig's; the tap offset moved or went unheard by the run's end
  (+23.6 ms): maybe the rig's`.** A wrong value with a hint, not a
  verdict: rerun the seed on an idle host. If it is still wrong, it is
  the recorder.
- **`calibration run 1: the audio relay's tap did not hear its marks
  alike (marks-1.out), so no microphone is judged`.** No tap offset
  could be measured, so there is no truth. Again load.
- **`rig: the feed did not send feed frame N`.** The feed fell behind,
  so a repeat or gap in the camera file there is not the recorder's.
  It still fails the scenario.
- **The bound failures:** `the camera file's flashes lie … from where
  the feed stamped them`, `the screen file's flashes lie … from the
  feed's screenshots` and `the rig's truth … and the camera file's own
  flashes disagree`. These point at the recorder's file timing, or at
  the test devices if their own numbers are odd. Look at the kept
  recording.

Each run keeps its throwaway recording as `calibration-<n>/`, the
recorder's detail lines as `calibration-<n>.err` and the marks as
`marks-<n>.out`. The recording after `calibration` adds `flash.out`
and `marks-recording.out`. A failed scenario also keeps
`logs/system.log`, where `grep -c "Audio IO Overload"` over a run's
25 s tells a loaded host from a recorder fault: dozens to hundreds in
the runs that lost their tones, a handful in those that heard them.

## Known limits

- **Load shows up as wrong test-microphone values the driver can only
  flag.** A step of the relay's own delay happens after the tap, so
  the system-audio check (`AudioShift`) cannot see it; the run says
  "maybe the rig's" and fails. Rerun the seed on an idle host.
- **`calibration` and its lip-sync check need a quiet VM audio.**
  Neither has passed yet (appendix G).
- **In the VM, macOS reports no presented time for a flash (0).** The
  flash helper then gives the display link's target time: when macOS
  means the frame to go out, not proof that it did. The run log names
  each flash's source.
- **The tap offset is measured only on the VM's Apple Virtual Sound
  Device.** It moves with each device start.
- **The recorder's system audio delay is not judged in the VM.** The
  system audio also carries the relay's delayed copy of every tone,
  so its row in a calibration run may disagree or be refused.
- **A screen file late by less than about 0.1 s minus its real lag can
  pass.** This is the recorder's known limit: a screen file's flash
  counts up to 0.1 s after its aimed time. Bound 2 catches lateness
  over two frames.
- **A ScreenCaptureKit stream starves in the VM after a second, for a
  reason not known.** The feed uses screenshots instead. The
  recorder's own screen capture is a stream too: it once showed
  another process's window starved the same way, and later showed
  every flash of the flash helper (appendix C, hypothesis 3). A screen
  file missing another app's changes in the VM may be this.
- **One test camera format family** (30 fps, 1280 × 720 and
  720 × 1280), **one test microphone.** No rolling shutter, no real
  exposure control, no real room acoustics: the scene and microphone
  effects imitate those, they are not them.

---

# Appendix: technical detail

Commit hashes below are PR #37's (`refs/pull/37/head`, branch
`camera-calibration`). "The VM builder's rounds" are the eight rounds
of the agent that built the test devices on the branch `vm-test-devices`
(2026-12-04, about 01:54 to 08:17 Europe/Berlin), merged at 8d2cccf.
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
    640 × 360, at most one every 1/15 s (`interval`). Each one is
    timed by its stamp on the VM's clock and kept for 1 s beyond the
    longest feed delay.
  - Every 1/30 s, feed frame `index` stamped t shows the newest capture
    at or before t − D. Held portrait, it shows the screen's middle in
    9:16, boxed (D76).
  - It applies the scene effect and stamps the frame counter.
  - It keeps `flashesSeen` (a rise of mean brightness ≥ 0.3,
    `FlashTrail`), `flashFeedFrames` (the feed frames that first showed
    each) and their stamps.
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
    is 0. It also prints `tone <t>`.
- `TonePlayer.swift`: the test tone (1 kHz, a click each second),
  timed from each render cycle's sample time, with playback breaks
  kept in a fixed buffer.
- `CalibrationScenarios.swift`: the runs.
  - Per run: delete the calibration file, start the feed and the relay,
    measure the tap offset, run `msr --debug calibrate --unattended
    --audio-mode all-inputs` (limit 180 s), measure the tap offset
    again, move the kept recording into the logs.
  - Then compute the truths and bounds (`pictureDelays`), judge,
    check `AudioShift`, and log.
  - The line-up and lip-sync checks of the recording after
    `calibration`.
- `Driver.swift`: runs the relay through the recording after
  `calibration` and measures `marks-recording`.

**The logic, `Sources/EndToEndLogic/`, unit-tested in
`Tests/EndToEndLogicTests/` (`TestCameraTests.swift`, `ScenarioTests.swift`):**

- `CalibrationJudge.swift`: `CalibrationJudge`, `CalibrationTally`,
  `FlashOnsets`, `PictureDelayTruth` (`delay`, `screenFileLag`,
  `frameTimes`), `FfprobeFrames`.
- `AudioRelayLine.swift`: the ring buffer, played by time stamps; the
  slip counter (a block more than 1 ms from where the one before
  ended); `onsets` (≥ 0.5 after ≥ 0.1 s quiet, at most 64);
  `TapOffset.measure` (every mark heard once within 0.1 s, all
  agreeing within 0.5 ms, the median); `MicrophoneEffect`.
- `AudioShift.swift`: tone onsets in the system audio file (≥ 0.05
  after 0.15 s quiet); shift = onset − (aimed + tap offset); beyond
  1/60 s is shifted.
- `LipSync.swift`: `FlashHelperOutput`; `physicalOffset` = median of
  presented − the click played at or before it; `holds` within one
  frame plus 1 ms.
- `RecordedCalibration.swift`: the values the recording after
  `calibration` is checked with, the last run's own pair only.
- `SceneEffect.swift`, `CameraPicture.swift` (where a held picture
  lies in a frame, the frame counter's strip), `SeededDraws.swift`
  (SplitMix64), `Scenario.swift` (`calibration`, `calibration-fuzz`),
  `EndToEndValues.swift` (every range and tolerance: `feedDelays`,
  `relayDelays`, `sceneEffects`, `microphoneEffects`,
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
| 7 | Back-to-back screenshots starve the VM's audio | **disproved as the cause** | Tones were lost with the feed's screenshots off too (1 of 6 runs), and pacing them to one per feed frame at a lower priority did not cure it (seed 12). The 15-a-second cap was kept: it costs the truth nothing. |
| 8 | The VM is not run in time under host load | **assumed, strongly supported** | 30–245 "Audio IO Overload" per deaf run against 0–19 in runs that heard; overload lateness median 276 ms, up to 1.8 s (5 s in a run without the feed). Never tested on an idle host: none could be had. |
| 9 | A test-microphone value 24 ms short (seed 12) is the recorder's | **disproved** | The test microphone's tones came at +0.331 s for 3 and +0.308 s for 7, each a perfect match: the relay's delay stepped mid-run, right after an overload. Reproduced without the feed (+0.433 for 2, +0.393 for 8). |
| 10 | The test microphone's truth is the relay delay plus a constant 21.3 ms | **half right** | Clicks written via the output's I/O callback at known stamps were heard by the tap at +21.2…+21.6 ms in five starts; via an `AVAudioPlayerNode` (the recorder's way) the same, engine − callback = 0.0 ms. But one start gave −10.8 ms (outliers −3.6, −324.5 under load): it is per device start. Hence measured per run with the marks, and the reference run was removed. |
| 11 | Relay slips mean a wrong value | **disproved** | A run with 18 slips measured all 10 tones at the truth. Slips only add "maybe the rig's". |
| 12 | A screen file starting a tick late comes from the discard-setting change | **disproved** | A trace showed screen frames with `displayTime` 0.3–4.2 ms after their arrival (4 of 6 traced starts). See E2. |
| 13 | Lip sync can use the screen file's flashes as the light's time | **rejected** | Circular: it would check the recorder against itself. Screenshots time a flash only to about ±67 ms. |
| 14 | macOS's presented time gives the light's time in the VM | **disproved in the VM** | Every flash reported `presentedTime` 0, though the screen and camera files showed them. Fallback: the display link's target time (190757f). |
| 15 | The physical lip-sync offset needs the tap offset | **disproved** | The test microphone's calibrated value already takes the tap offset out, so its clicks land at the played time. Physical = presented − played (0227f52). |
| 16 | The `scripts/test` SIGSEGV is the camera test it was attributed to | **disproved** | Four crash reports in `~/Library/Logs/DiagnosticReports` all stopped in `LidWatch.powerStateMessage()`. See E4. |
| 17 | The `virtual-screen` `-19092` failures are host load | **conjecture** | Matching history in troubleshooting.md. Not changed here. |

## D. Ruled out: do not try these again

- **A ScreenCaptureKit stream for the feed in the VM.** It delivers
  complete frames for about a second, then about one a second. Tried:
  every capture size from 160 × 90 to 1024 × 768, queue depth 3 to 8,
  30 and 60 fps, with and without a window, a layer-backed flash, a
  forced display. Use screenshots.
- **Pacing the screenshots to one per feed frame at a lower priority**
  to save the VM's audio. The tones stayed unheard (seed 12); the VM's
  audio needs an idle host, not a quieter feed.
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

- Tap offsets: +21.2 to +22.9 ms over the runs; one device start
  −10.8 ms.
- Kept recordings put the system audio's tone 21.1–21.4 ms after its
  aimed time.
- Relay slips: 0 to 98 a run, up to about 120 ms each.
- Mid-run audio shifts caught by `AudioShift`: −30.6, −32.2, −43.5,
  −51.1, −53.2, −63.4 ms; earlier, before it existed, −61 ms (0.3719
  saved against 0.4335) and −37 ms.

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

## G. The state at 8d2cccf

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
