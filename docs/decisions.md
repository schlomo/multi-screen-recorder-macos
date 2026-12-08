# Decisions

The project's decisions, one dated entry each. Every decision in force in
[architecture.md](architecture.md) cites its entry here; every ruling
and every principle change gets one too (see "Changing a principle" in
[principles/ai-working-process.md](principles/ai-working-process.md)).
Append-only: an entry is written after a human's yes, in the same
change as what it records. Entries are numbered D1, D2, … in order and
dated. An entry is never deleted: a superseded one stays, marked with
the entry that superseded it.

A deliberate omission (something left out of the system or the docs
on purpose) is a decision too: its entry gives the reason, so a later
session doesn't add it back as a fix, and any count or list that would
include it says so ("four of five, see D<n>").

An entry is lean: the decision, one line of why, what it replaces, and
links to its evidence (the PR, the design doc, the commit). The
evidence stays where it lives; an entry carries no incident narrative,
no measurements and no list of what was carried out. A decision that
needs more room gets a design doc, linked. A ruling's entry quotes the
human's words in its Context and marks any elaboration as the
architect's reading.

## Format

```markdown
## D<n>: <title> (<YYYY-MM-DD>)

- **Status:** in force | superseded (in whole or in part) by D<m>
- **Context:** why it was needed, one or two sentences; for a ruling,
  the human's words, quoted.
- **Decision:** what was chosen; replaces D<m>, in whole or in part,
  where it does.
- **Consequences:** what gets harder, what is hard to undo.
- **Evidence:** links to the PR, the design doc, the commit.
```

## D1: An independent product, written from scratch (2026-11-12)

- **Status:** in force; "camera capture" out of scope superseded by D74
- **Context:** The owner started from a fork of
  `UBA-PSI/psi-screencapture-macos` (MIT, Dominik Herrmann, PSI chair,
  University of Bamberg) and decided to "disconnect from upstream and
  continue independently, using the existing content only as
  reference", in a new repository.
- **Decision:** Multi Screen Recorder is its own product: a clean
  implementation in `schlomo/multi-screen-recorder-macos`, bundle ID
  `org.schapiro.multiscreenrecorder`. The former upstream's code is a
  reference only; the README points to it and credits its author.
  Out of scope: editing features, cloud upload, camera capture.
- **Consequences:** Nothing is merged from or contributed back to the
  former upstream (D16). Any code that is derived rather than rewritten
  keeps its MIT notice.
- **Evidence:** the setup commit.

## D2: Licence GPLv3 (2026-11-12)

- **Status:** in force, extended by D54
- **Context:** The owner chose GPLv3 for the new repository.
- **Decision:** The project is licensed under the GNU GPL version 3
  (`LICENSE`, the text from gnu.org).
- **Consequences:** The MIT-licensed reference code is compatible, so
  even a derived part could ship under GPLv3 with its MIT notice kept.
  Code here cannot flow back into an MIT project without the owner
  dual-licensing it.
- **Evidence:** the setup commit.

## D3: GitHub, trunk `main`, squash merges (2026-11-12)

- **Status:** in force
- **Context:** A single owner; "everything comes in squashed".
- **Decision:** The code lives on GitHub; `main` is the trunk; pull
  requests are merged as one squash commit; a branch catches up by
  merging `main` in. The setup commit was pushed straight to `main`,
  because an empty repository has no trunk to open a PR against; it is
  the only direct push.
- **Consequences:** `main` gets one commit per change; the individual
  work-in-progress commits of a branch are not kept there.
- **Evidence:** the setup commit.

## D4: Every PR yields a snapshot release, every merge a release (2026-11-12)

- **Status:** in force
- **Context:** The owner asked to "auto build from main to GH release as
  much as is possible", "releases from main via PRs", and "PR builds
  must build an artifact that users can easily install".
- **Decision:** Each PR build publishes a snapshot release that can be
  installed on a Mac; each merge to `main` publishes a GitHub release.
  Version numbers are counted from the git history and stay 0.x until
  the owner declares v1. Tests gate both.
- **Consequences:** Every merge is a release, so the tests are the only
  gate before users get a binary. The exact version format and whether
  a snapshot release is a pre-release or a draft release are left to
  the first architect session (`backlog.md`).
- **Evidence:** the setup commit.

## D5: Signed with one self-signed certificate; no Developer ID yet (2026-11-12)

- **Status:** in force
- **Context:** The owner has no Apple Developer Program membership yet
  and "will get it if worth it"; free signing is how the project starts.
- **Decision:** One self-signed code-signing certificate, created once
  and kept as a GitHub secret, signs every build, so the signature stays
  the same from build to build.
- **Consequences:** The aim is that the Screen & System Audio Recording
  and Microphone permissions survive updates; that is unverified until
  the first snapshot release is installed over another (`backlog.md`).
  A downloaded build needs "Open Anyway" in System Settings once, which
  novices may not manage; Developer ID signing and notarization are
  deliberately deferred (`backlog.md`).
- **Evidence:** the setup commit.

## D6: Work tracked in `backlog.md`, outside reports in GitHub Issues (2026-11-12)

- **Status:** in force
- **Context:** One owner, no tracker; "external users should open issues
  as needed".
- **Decision:** Planned work lives in `backlog.md`. GitHub Issues are the
  intake for outside users; the architect triages them into
  `backlog.md`.
- **Consequences:** `backlog.md` stays the one place that says what is
  next; an issue is not planned work until it is in it.
- **Evidence:** the setup commit.

## D7: Environments: the user's Mac and a homepage (2026-11-12)

- **Status:** in force; superseded in part by D53 (the homepage is
  `homepage/` on `main`, built and served by Cloudflare Workers Builds,
  not GitHub Pages from a separate branch)
- **Context:** The app runs locally; the owner wants
  `multiscreenrecorder.schapiro.org` as its homepage, "built from a
  separate branch in the same repo".
- **Decision:** The software runs only on the user's Mac; there is no
  server. The homepage is served by GitHub Pages from a separate branch
  of this repository, at `multiscreenrecorder.schapiro.org`.
- **Consequences:** The homepage branch is a second long-lived branch;
  its name, how changes reach it, and the DNS entry are open
  (`backlog.md`).
- **Evidence:** the setup commit.

## D8: Agents push work branches and open draft PRs (2026-11-12)

- **Status:** in force, extended by D39 (agents also mark their reviewed
  PRs ready)
- **Context:** Setup's write-level question; the owner chose the
  default.
- **Decision:** Agents push their own work branches and open draft PRs;
  only the owner merges.
- **Consequences:** An agent sees its own CI results and fixes them
  before review; nothing reaches `main` without the owner.
- **Evidence:** the setup commit.

## D9: AI-written commits and PRs say so (2026-11-12)

- **Status:** in force
- **Context:** The owner asked for AI attribution.
- **Decision:** `attribution` stays unset in `.claude/settings.json`, so
  Claude Code names the model as co-author on each commit and adds a
  generated-with line to each PR description.
- **Consequences:** It is a default, not an enforced policy: a personal
  instruction can override it; only managed settings or a CI check on
  commit trailers would enforce it.
- **Evidence:** the setup commit.

## D10: macOS 26 and later, Apple silicon only (2026-11-12)

- **Status:** in force
- **Context:** "Aiming for most modern macOS (26ff) and ARM64 only, no
  legacy."
- **Decision:** The app targets macOS 26 and later on Apple silicon
  (arm64). The owner's test Mac is an M3 Pro with macOS 26.
- **Consequences:** No Intel or older-macOS builds, and no
  compatibility code for them; macOS 26 APIs may be used freely.
- **Evidence:** the setup commit.

## D11: Constant 30 fps video with a chosen recording resolution (2026-11-12)

- **Status:** superseded in part by D30 (a display whose size changes
  mid-file)
- **Context:** Recordings are edited in DaVinci Resolve on 30 fps
  timelines, which needs a constant frame rate; a recorder tested by the
  owner stamped new screen content up to 76 s early after a still
  period, which only comparing content against a camera revealed.
- **Decision:** Video is written at a constant 30 fps on the host
  clock: every 1/30 s the latest complete frame is appended, so a frame
  is shown at the time it was captured. Encoding uses the hardware
  encoder, with the keyframe interval set in seconds. The recording
  resolution is a maximum box: Native, 4K (3840×2160), 1440p
  (2560×1440), 1200p (1920×1200), 1080p (1920×1080, the default) or 720p
  (1280×720). A display file's frame size is fixed when it starts: the
  display's size, shrunk to fit the box with its proportions kept,
  never enlarged. A display that grows mid-file is shrunk into that
  frame; one that shrinks or changes shape is centred with black
  borders. Neither starts a new file.
- **Consequences:** Timing must be verified by content, not by
  timestamps (the v1 gate in `backlog.md`). A still screen costs little
  space only if the encoder settings allow it, to be measured.
- **Evidence:** the setup commit.

## D12: Audio sources as separate tracks; a file keeps the tracks it started with (2026-11-12)

- **Status:** superseded in part by D31 (the layout of the audio in the
  display files, the silence padding, the audio file for a late source;
  the audio mode and the switches stand)
- **Context:** Each display file must sync on its own by waveform with
  a separate speaker recording, so it needs the audio. Audio sources
  come and go like displays, and a file writer cannot add a track once
  the file has started (AVAssetWriter).
- **Decision:** The audio mode is none, the default microphone, or all
  audio inputs; system audio and automatic gain control (AGC) are
  separate switches. Each source is its own track in every display
  file. A file keeps the tracks present when it started: a source that
  disappears is padded with silence; a source that appears mid-file is
  written to its own audio file, on the same clock, and joins the
  display files at their next new file. Output devices are never
  changed, so playback keeps going, for example over HDMI.
- **Consequences:** A late source lives in a separate audio file until
  the next new file. AGC can duck or echo-cancel other audio, so it is
  tested against HDMI playback before it ships (`backlog.md`).
- **Evidence:** the setup commit.

## D13: One recorder core, an app and a full command line (2026-11-12)

- **Status:** in force; superseded in part by D34 (the first-start
  defaults)
- **Context:** "One button minimal GUI … start app → approve last
  settings or configure → start recording → click dock icon to end
  recording", and a "full CLI for everything for scripting".
- **Decision:** One recorder core with two front ends. The app opens a
  small window showing the last settings, to approve or change, and a
  Start button; while recording it shows a Dock icon with a badge;
  clicking the Dock icon asks "Stop recording?", then finalizes the
  files and reveals them in Finder. The command line offers everything
  the app does. Both read one settings file in readable JSON;
  command-line flags override it for that run. On first start the
  defaults are: default microphone, system audio on, AGC off, 1080p,
  output to `~/Movies/Multi Screen Recorder/`. The interface is English
  only.
- **Consequences:** Every feature exists in both front ends, which keeps
  the hardware acceptance tests scriptable.
- **Evidence:** the setup commit.

## D14: Safeguards against losing a recording (2026-11-12)

- **Status:** in force; extended by D31's change to audio files (the
  architect's reading: the restart of a failing stream and the recovery
  after a full disk apply to an audio file as to a display file)
- **Context:** "Focus on reliability and preventing data loss, and
  minimal gaps on screen changes."
- **Decision:** Before Start, a ready check confirms both permissions,
  the chosen sources, and free disk space for a configurable number of
  hours. While recording, low disk space is warned about; if the disk
  is full the recorder keeps retrying and never discards what is
  written. Files are written in short fragments so they stay readable
  after a crash; on the next launch, files that were not finalized are
  reported. The Mac is kept awake while recording. A display that
  appears or disappears, or a stream that fails, affects only its own
  file, with as small a gap as possible.
- **Consequences:** The fragment length and the gap on a restarted
  stream are set and measured by the first design.
- **Evidence:** the setup commit.

## D15: No network access (2026-11-12)

- **Status:** in force
- **Context:** The owner chose no network, with an About dialog
  "pointing to GH issues as feedback mechanism".
- **Decision:** The app makes no network connections: no telemetry, no
  update check, no upload. The About dialog links to the GitHub Issues
  page, which opens in the user's browser.
- **Consequences:** Recordings never leave the Mac, which keeps data
  protection simple; users learn of updates from the homepage or
  GitHub.
- **Evidence:** the setup commit.

## D16: No contributions to the former upstream (2026-11-12)

- **Status:** in force
- **Context:** An earlier plan split the work into opt-in, upstreamable
  PRs and a draft issue for the former upstream. D1 and D2 replace that
  plan.
- **Decision:** Deliberate omission: no upstreamable PR structure, no
  opt-in flags for upstream compatibility (constant frame rate is
  always on), and no issue to the former upstream.
- **Consequences:** A later session should not reintroduce
  upstream-compatibility flags as a fix.
- **Evidence:** the setup commit.

## D17: Swift, always the latest toolchain (2026-11-12)

- **Status:** superseded in part by D28 (which toolchain the pipeline
  uses)
- **Context:** Asked "is swift the right tool here? Or better rust?",
  with "only AI will develop here, with human supervision and partial
  review", the owner ruled: "yes to latest swift, and we always aim for
  latest with rather fast upgrades. dependabot for patches".
- **Decision:** The product is written in Swift, in the Swift 6
  language mode with strict concurrency checking and warnings treated
  as errors. The toolchain is the latest released Swift and Xcode,
  upgraded soon after each release. Dependabot proposes dependency
  updates. The architect's reading: Dependabot covers the GitHub
  Actions and Swift packages in use; a toolchain upgrade is a change of
  its own.
- **Consequences:** Rust is set aside, also as a core under a Swift
  shell; revisit only for a Linux or Windows version or for encoder or
  container code of our own (`backlog.md`).
- **Evidence:** [design/recorder.md](design/recorder.md).

## D18: v0 in two PRs, with three audio features after it (2026-11-12)

- **Status:** in force; superseded in part by D31 (the audio file for a
  late audio source is no longer a feature of its own: every audio
  source has its own audio file), by D34 (recording all audio
  inputs is no longer a feature after v0: auto mode brings it) and by
  D44 (v0 comes in three PRs: the recorder is split into settings and
  auto mode, and the recording core)
- **Context:** Whether one self-signed certificate keeps the
  permissions across updates (D5) decides whether the delivery model
  works at all, and is cheapest to learn before the recorder exists.
  The owner agreed to the split and the scope ("A–F").
- **Decision:** v0 arrives as two PRs: first the skeleton and pipeline
  (the app window with the ready check, `msr list`, `check`, `settings`
  and `version`, signing, snapshot release and release), then the
  recorder. v0 records with the audio mode none or default microphone,
  plus system audio. The audio mode all inputs, the audio file for a
  late audio source, and AGC follow in later PRs; D12 stays in force.
  Replaces the "one longer-lived PR" plan in `backlog.md`.
- **Consequences:** Until then a source that appears mid-recording
  joins only at the next new display file.
- **Evidence:** [design/recorder.md](design/recorder.md).

## D19: The command line is the app's executable; flags mirror the settings (2026-11-12)

- **Status:** in force
- **Context:** The draft's flags and settings keys used different words
  for one thing. The owner: "yes, needs to be self-explanatory for
  human and AI".
- **Decision:** The app's executable `msr` is the command line: with
  arguments it runs headless, without it is the app. Commands: `list`,
  `check`, `record`, `settings`, `version`. Every settings key has a
  flag of the same name in kebab case, with the same values. A key
  exists only once its feature does. Low disk space is shown by a Dock
  badge and a bouncing Dock icon, not a notification.
- **Consequences:** Started from a terminal, macOS attributes the
  permissions to the terminal app. Usage errors exit 64 (Swift Argument
  Parser).
- **Evidence:** [design/recorder.md](design/recorder.md).

## D20: Recording folder, recording manifest, parallel recordings (2026-11-12)

- **Status:** in force; superseded in part by D47 (no crash markers)
- **Context:** On two recorders at once the owner ruled: "should
  prevent multiple invoications on same folder, nice if we can support
  multiple parallel recordings that don't conflict".
- **Decision:** Each recording has its own recording folder, named by
  its local start time; each display file's name starts with its own
  date and time. One recording manifest, `recording.json`, replaces the
  reference implementation's JSON file beside each display file. A
  recording claims its folder by creating it and refuses if it exists;
  recordings into different folders may run in parallel, each with its
  own crash marker. The app runs one recording at a time.
- **Consequences:** File names are unique outside their folder and sort
  by time.
- **Evidence:** [design/recorder.md](design/recorder.md).

## D21: HEVC in .mov, no dropped tick, timecode in every display file (2026-11-12)

- **Status:** in force; refined by D31 (audio files carry the timecode
  track too; display files carry guide tracks, not the audio tracks)
- **Context:** The draft skipped a tick the encoder could not take,
  which breaks the constant frame rate (D11). The owner agreed to never
  dropping one and added: "we need to write timecode into the files as
  resolve can read them unless this is super hard". Output "must work
  on free too (and other editor apps)"; the owner checks once with
  Kdenlive.
- **Decision:** Display files are HEVC 8-bit in `.mov` with AAC audio,
  written in fragments of 2 s, with a keyframe every 2 s; both values
  are data. Every tick is written; a late one keeps its timestamp and
  is counted. Each display file carries a time-of-day timecode track at
  30 fps. Apple's `SCRecordingOutput` is not used.
- **Consequences:** If timecode cannot be combined with fragmented
  writing, that goes back to the owner rather than being dropped.
  Whether HDR displays are recorded as HDR is open (`backlog.md`).
- **Evidence:** [design/recorder.md](design/recorder.md).

## D22: Every audio input channel is its own mono track (2026-11-12)

- **Status:** in force; refined by D31 (the channels stay separate
  mono tracks, now in the audio input's audio file)
- **Context:** The owner: "all channals stay separate, whatever comes.
  Imagine somebody plugging in a USB wireless mic reseiver with 2
  people on L/R".
- **Decision:** Each channel of an audio input is written as its own
  mono track, named by device and channel; nothing is mixed down. The
  architect's reading: system audio, a stereo mix by nature, stays one
  stereo track.
- **Consequences:** An input with many channels adds that many tracks
  to every display file. Refines D12's "each source is its own track".
- **Evidence:** [design/recorder.md](design/recorder.md).

## D23: Pipeline: pre-release per PR, versions count commits, the build never sees the secret (2026-11-12)

- **Status:** superseded in part by D29 (which script signs, and in
  which job), and in part by D42 (the version scheme)
- **Context:** D4 left the version format and the kind of snapshot
  release open. The owner agreed to the proposals, to "use filters" so
  that documentation pushed to `main` publishes nothing, and to
  accepting that a PR's pipeline run sees the signing secret before
  review.
- **Decision:** A snapshot release is a GitHub pre-release per PR, tag
  `pr-<number>`, replaced on every push and removed when the PR closes.
  A release is `v0.<N>.0`, N being the number of commits on `main`. A
  push to `main` that changes only Markdown files publishes nothing.
  The build script signs with an identity by name and never handles the
  secret; one CI-only script imports it into a temporary keychain. PRs
  from forks and from Dependabot are tested but get no snapshot
  release.
- **Consequences:** Release numbers can skip. Developer ID signing,
  when it comes, needs an approval step before the signing job.
- **Evidence:** [design/delivery.md](design/delivery.md).

## D24: Displays are recorded in SDR (2026-11-12)

- **Status:** in force
- **Context:** The owner asked "what about HDR? maybe we should use
  what the display does and leave the conversion to the editor?" and,
  after the architect recommended SDR for v0, ruled: "OK, stay with
  SDR."
- **Decision:** Every display is recorded in SDR (HEVC 8-bit), also one
  in HDR mode; the colour space is tagged. Closes the question D21 left
  open. The architect's reading: a `dynamicRange` setting is not
  planned; it is deferred (`backlog.md`).
- **Consequences:** True HDR highlights are tone-mapped by macOS before
  they are recorded.
- **Evidence:** [design/recorder.md](design/recorder.md).

## D25: Details the design left open, as built in PR #1 (2026-11-12)

- **Status:** in force; choice 3 superseded by D28
- **Context:** PR #1 listed seven choices where the design was silent.
  The owner: "confirm all but 2 - why not accept any output folder? 7 -
  I guess for portrait screens we rotate the dimensions, no?" and,
  after the architect explained that only relative paths are rejected,
  "ok, keep 2 as is, I didn't realize you meant a config item".
- **Decision:** The seven choices stand as built, except the seventh:
  (1) a key missing from the settings file takes its default; (2) the
  output folder must start with `/` or `~`, and the two number settings
  must be greater than 0; (3) a settings file that cannot be used makes
  every command exit 1; (4) `msr version` prints the full version and
  the commit, from the Info.plist keys `MSRVersion` and `MSRCommit`;
  (5) the settings file is found through `HOME`; (6) the disk estimate
  follows its rule, scaled by each frame's pixel count, so the design's
  example reads 3.7 GB, not 4.0 GB; (7) the recording resolution box
  rotates for a portrait display. The architect's reading of the
  owner's question on portrait displays, turned into the rule: a
  display taller than wide uses the box turned upright, so 2160×3840 at
  1080p records 1080×1920, not 606×1080.
- **Consequences:** The architect's reading: a portrait display file is
  as sharp as a landscape one at the same recording resolution, and
  larger than before.
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/recorder.md](design/recorder.md) "Build state".

## D26: The window says what Start records; About shows the purpose (2026-11-12)

- **Status:** superseded in part by D33 (the summary lines of what
  Start records)
- **Context:** The owner: "about dialoge should not mention previous
  art but the short purpose text", "the main screen should briefly
  explain what it is actually doing", "the ready check should be
  collapsed if all green".
- **Decision:** The About window shows the version, the licence, the
  short purpose text and the GitHub Issues link, without the credit to
  the former upstream; the main window explains what Start records; an
  all-green ready check is collapsed. The architect's reading: the
  purpose text is the README's opening paragraph, one string in the
  code; the credit stays in the README (D1), and no earlier entry put
  it in the About window, so none is superseded. The explanation is two
  or three lines at the top of the window, built from the current
  settings and devices and tested: every display, the audio sources,
  where the files go, and that recording continues when displays or
  audio sources change. All green shows one line, "Ready to record",
  that expands on click; any red item shows the list expanded with its
  fix.
- **Consequences:** The window's text follows the settings and devices
  and is tested like the rest of `RecorderLogic`.
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/recorder.md](design/recorder.md) "The app".

## D27: The setting `readyCheckHours` is named `requiredRecordingHours` (2026-11-12)

- **Status:** in force; superseded in part by D34 (a settings file
  with the earlier key is no longer refused)
- **Context:** The owner asked "what are these? "readyCheckHours": 2,
  "lowDiskWarningMinutes": 20" and ruled "confirmed, rename to
  requiredRecordingHours".
- **Decision:** The settings key is `requiredRecordingHours`, its flag
  `--required-recording-hours`. The architect's reading: nothing is
  released, so there is no migration and no alias.
- **Consequences:** A settings file written by an earlier snapshot
  release with `readyCheckHours` stops with "unknown key"; the app
  offers "Reset to defaults".
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/recorder.md](design/recorder.md) "Settings file".

## D28: Rulings on the adversarial review of PR #1 (2026-11-12)

- **Status:** superseded in part by D29 (point 5: the key imported
  "only after compilation" in the same job) and by D34 (point 7: a
  settings file that cannot be used no longer stops with exit status
  78); point 3 superseded in part by D44 (point 5)
- **Context:** The architect put seven recommendations from the
  adversarial review of PR #1 to the owner, who answered "Accept all
  seven".
- **Decision:** The architect's wording of what was accepted:
  (1) `msr` started through a symbolic link re-executes itself at its
  fully resolved real path with the same arguments, so it finds its app
  bundle. (2) The ready check has an "Output folder" item before "Free
  disk space": it creates the folder with its parents if missing and
  writes and deletes a probe file in it; free disk space is measured on
  the folder itself and left out when the folder fails. (3) The app
  re-runs the ready check when it becomes active and on "Check again";
  with the Microphone permission granted and no microphone, the
  permission item passes and the "Audio" item alone fails, with "no
  microphone". (4) Toolchain: the pipeline uses the latest Xcode and
  Swift that GitHub's generally available macOS runner image offers
  (today Xcode 26.6, Swift 6.3), not a preview image; revisited when a
  newer runner image is generally available. This narrows D17's
  "latest released" wording and replaces it in part. (5) Credentials:
  `scripts/ci-import-signing-certificate` is the one place that reads
  the signing certificate from the environment and puts it into a
  keychain, because macOS has no tool that reads a certificate from the
  environment itself; this is a ruling on how "Credentials are pure
  injection" applies here, not a change of the principle; no other
  code touches the secret; the key is imported non-extractable and only
  after compilation has finished, with building (`scripts/build-app`)
  and signing (`scripts/sign-app`) split for it. (6) The architecture
  doc and the backlog were edited on this work branch once, because
  design and build arrive together; the rule itself is unchanged.
  (7) The scripts are tested from the Swift test suite
  (`scripts/version` in scratch git repositories, and it stops on a
  shallow clone), and a settings file that cannot be used makes every
  command that reads the settings exit 78 (`EX_CONFIG`), so `msr check`
  exiting 1 means only "not ready"; this replaces D25's choice 3.
- **Consequences:** The package's tools version follows the runner
  image, not the newest Xcode on a developer's Mac. A branch's scripts
  still run while the key is in the CI keychain (D23's accepted risk,
  narrowed).
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/delivery.md](design/delivery.md),
  [design/recorder.md](design/recorder.md).

## D29: Build and sign in separate jobs, with a smoke test in the build (2026-11-12)

- **Status:** in force
- **Context:** Code that runs during `swift build` (dependency
  manifests, plugins, macros) can leave a process, a `PATH` shim or an
  edited script behind for a later step of the same job, so ordering
  steps in one job does not keep the key away from it. The owner: "then
  maybe build and sign must happen in separate jobs with artifact
  passing to ensure that key is in clean environment? And how to
  prevent builder from seeing that variable (map only into signer?)",
  then "confirmed, two-job design", then "ok, go with two jobs and
  smoke test in build."
- **Decision:** A job without any secret or token tests, builds the
  app (signed ad hoc with the real options), smoke-tests the bundled
  `msr` and uploads the app as a tar archive; the signing jobs
  (`snapshot-release`, `release`) download it, unpack it, import the
  certificate with the secret mapped into that one step, re-sign,
  check the signature statically and publish with the token mapped
  into that one step. Forks and Dependabot get the first job only.
  The architect's reading: the unit tests, the build and the smoke
  test share the one job `test-and-build` (one runner start fewer);
  the signing jobs refuse the three things that cross between jobs: no
  cache is restored; the artifact is data, unpacked into an empty
  folder with a path check, never executed; scripts come from the
  job's own checkout. Replaces D28's "only after compilation" in part,
  and D23's signing by the build script.
- **Consequences:** Rests on GitHub giving every hosted job a fresh
  virtual machine; a self-hosted runner would break it. A poisoned
  build is still signed, and whoever can push a branch can change the
  signing scripts (accepted risks in the design).
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/delivery.md](design/delivery.md).

## D30: A new display file when the frame size changes (2026-11-12)

- **Status:** in force
- **Context:** D11 kept a display file's frame size when the display
  changed mid-file, shrinking or centring the picture. The owner:
  "native means that we start with the current resolution and if it
  changes then we scale into it, right? and new displays get recorded
  at their native resolution on first contact? Or native means always
  restart recording on resolution change? I think the latter is more
  correct to meet the expectations. In any case, a resolution change
  carries a small visual flicker / glitch so a <1s gap in recording
  might be OK, too" and, to the rule the architect then proposed, "yes,
  confirm frame size, shape rule and restart on shape change, good
  thinking".
- **Decision:** The architect's wording, confirmed by the owner: the
  frame size is the display's pixel size fitted into the recording
  resolution box, the box turning with a portrait display. While a
  display's frame size stays the same, its file continues,
  whatever else changed about the display. When the frame size
  changes, the display's current file ends and a new file starts at
  the new frame size, like after a reconnect. At `native` every
  pixel-size change is such a change; at `1080p` 3840×2160 to 5120×2880
  is not, 3440×1440 to 1920×1080 is. Replaces D11's shrinking and
  centring of a display that changes mid-file.
- **Consequences:** A gap of under one second in that display's files
  at the change, also in the guide tracks inside them, while the other
  displays' files continue; a display that flaps between modes makes
  many short files, each valid.
- **Evidence:** [design/recorder.md](design/recorder.md) "Frame size".

## D31: One file per source, with guide tracks in the display files (2026-11-12)

- **Status:** in force
- **Context:** Every display file carried every audio source, padded
  with silence, with a separate file for a source that arrived late
  (D12). The owner: "suggest alternatives to writing all audio streams
  to all display files. In theory, with timecode embedded everywhere we
  could just write single files per display and audio device and let
  the editing software puzzle it together (or ffmpeg?)", then "B but
  microphones and system audio are not mixed together but stay in
  separate tracks", then "reading 1".
- **Decision:** The architect's wording of the reading the owner chose:
  one file per source, all on the shared t0 and tick grid. A display
  file holds the display's video and its timecode. Each recorded audio
  input gets its own audio file, a `.mov` with AAC-LC at 48 kHz and one
  mono track per channel at 128 kbit/s; system audio gets its own, one
  stereo track at 192 kbit/s; both carry the same time-of-day timecode
  track. Every display file also carries guide tracks for playback and
  waveform sync only: "Microphones", one mono mix of the recorded
  microphone channels at 64 kbit/s, unless the audio mode is `none`, and
  "System audio", stereo at 96 kbit/s, unless system audio is off; the
  two are never mixed, the rates are data, and a missing source is
  silence in its guide track. An audio input that appears starts its
  audio file then, one that disappears ends it; an audio file is never
  padded with silence, and a display event never touches it. The files
  sit beside the display files as `<date time> Microphone - <device
  name>.mov` and `<date time> System audio.mov`; the manifest lists them
  like display files, with the events `audio input connected` and
  `audio input disconnected`. Replaces D12 in part (every source in
  every display file, the silence padding, the audio file for a late
  source); refines D22.
- **Consequences:** An editor places several files per recording by
  timecode; whether DaVinci Resolve reads the timecode of an audio-only
  `.mov`, and how Kdenlive places the files, is unproven until the
  owner's first real recording. A command that joins the files without
  re-encoding is deferred (`backlog.md`).
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/recorder.md](design/recorder.md) "Audio".

## D32: Scripts in Python where that reads better than bash (2026-11-12)

- **Status:** in force
- **Context:** The owner: "accept python and convert build scripts to
  modern python where that improves readability over bash hacks
  (modern = latest present in default CI image to avoid python
  installation) with Pathlib and other modern lingo".
- **Decision:** Python is accepted, also in the signing jobs. The
  architect's reading of "where that improves readability":
  `scripts/version`, `scripts/unpack-app` (which absorbs
  `Tools/unpack_app.py`), `scripts/sign-app`, `scripts/smoke-test` and
  `scripts/publish-snapshot-release` are Python; `scripts/test`,
  `scripts/build-app`, `scripts/ci-import-signing-certificate`,
  `scripts/publish-release` and `scripts/remove-snapshot-release` stay
  bash. The minimum is the `python3` on the `PATH` of the default
  `macos-26` arm64 runner image, read from its software list in
  `actions/runner-images` (3.15 today); each script stops on an older
  one with an error naming the minimum. Standard library only, so
  nothing is installed.
- **Consequences:** A developer's Mac needs that Python as `python3`;
  the one macOS ships is older. The minimum follows the runner image.
  The architect's reading: as nothing is installed, the Python platform
  note's `uv` and `pytest` do not apply here; the Swift suite keeps
  testing the scripts as commands.
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/delivery.md](design/delivery.md).

## D33: The window shows displays and audio as tables with GB per hour (2026-11-12)

- **Status:** in force
- **Context:** The owner: "this is actually useful information, the
  start dialoge should nicely show that IMHO", then "so I think a table
  makes sense for the display info with: display, physical res, logical
  res, GB/h and audio similar device, channel count, AGC (future), GB/h
  and then the total GB/h as sum below that." and "confirmed, go with
  these adjustments".
- **Decision:** "What will be recorded" is two tables and a total line.
  Displays: Display (number and name), Looks like, Drawn at, Records
  at, GB/h. Audio: one row per audio input (the default one marked) and
  one for system audio, with Channels (a number, or "stereo") and GB/h;
  a source not recorded is dimmed and shows "not recorded". Below,
  "Total <x> GB/h. <hours> hours need <y> GB, <z> GB free.", without
  the free part when the free space is unknown. The architect's
  reading: "Looks like" and "Drawn at" instead of logical and physical
  resolution, because with a HiDPI mode on an ordinary panel the larger
  size is not the panel's; an added "Records at" column; no AGC column
  until AGC exists; audio counted in the disk estimate, which the ready
  check uses too. Replaces D26 in part (the summary lines).
- **Consequences:** The disk estimate counts every file a recording
  writes, guide tracks and audio files included, so the ready check
  asks for a little more space than before.
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1),
  [design/recorder.md](design/recorder.md) "The app".

## D34: Auto mode, a settings file that is never refused, and the owner's other rulings of 2026-11-13 (2026-11-13)

- **Status:** in force; superseded in part by D44 (point 3: no
  rewrite on read, no `settings.json.previous`, nothing named in the
  window); points 3 and 4 are built (D44), the rest is not built yet.
- **Context:** The owner, on 2026-11-13:
  1. "default microphone should do what it says and follow changes".
  2. "why json config, why not defaults write?", then "keep JSON and
     record reasoning (mostly testability for me)".
  3. "we'll need to gracefully read any old config and just write the
     new, no rejecting".
  4. "an auto mode, which is on by default and also what happens
     without any command line args overriding. In auto mode we use
     native resolutions and record all audio devices. AGC and system
     audio will still be a toggle, that will also default to on in
     auto. so novice users just use auto and get a fool-proof recording
     for the editor to sort through, at the expense of disk space.
     turning auto off exposes more things to configure, like max
     resolution or more selective recordings. info table of what it
     does stays of course."; then "looks like is good enough for native
     resolution in auto mode" and "auto indeed must take sane and safe
     decisions".
  5. "automated end-end test on my laptop is good enough for starters".
  To the architect's proposals for points 3 and 4: "OK to all
  suggestions, and yes for next round".
- **Decision:**
  1. When the default microphone changes during a recording, the
     recording follows the new one.
  2. The settings file stays JSON, because it is found through `HOME`
     and so every test has its own; the preferences system of macOS
     cannot be isolated that way. The architect's further reasons: the
     app and the command line share one file, a choice per device is
     nested data, and one file can be pasted into an Issue.
  3. A settings file is read, never refused (the architect's proposal,
     agreed): a known key with a valid value is kept, an unknown key is
     dropped, an invalid value takes its default, a file that cannot be
     read gives the defaults; the file is then rewritten in its current
     form with the earlier one kept as `settings.json.previous`, and
     everything dropped or replaced is named in the window and on
     standard error. Exit status 78 remains for an unset `HOME` only.
     No table of renamed keys before the first release.
  4. Auto mode (the form is the architect's proposal, agreed): one
     setting `auto`, on by default; the other choices stay in the
     settings file and are ignored while it is on. System audio
     stays a switch of its own, on by default and obeyed in auto mode
     too. In auto mode every display is recorded at its "looks like"
     size, and the audio inputs recorded are all built-in and wired
     ones plus the default microphone, whatever it is; a Bluetooth or
     virtual audio input is recorded only when it is the default
     microphone, or when chosen with auto mode off. The window's tables
     stay.
  5. Automated end-to-end tests run on the owner's Mac first; tests in
     the pipeline or in a virtual machine are deferred (`backlog.md`).
  Open, not decided here: what AGC does and whether it is on in auto
  mode. The owner wants it on, and wrote later "with AGC we'll be
  discussing further … for me AGC means turning up input volume till
  before it clips and keeping it there". Also open until the design
  text is signed off: how auto mode off relates to the audio mode, and
  when `settings.json.previous` is written and overwritten.
- **Consequences:** Replaces D13's first-start defaults, D18's "all
  inputs after v0", D27's refusal of the earlier key and D28 point 7's
  exit status for a settings file that cannot be used. The recorder PR
  builds points 1, 3 and 4 (`backlog.md`). A recording in
  auto mode takes more disk space than the 1080p default did. "Auto
  mode" and "looks like" need glossary entries with the building
  change.
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1)
  (this entry and `backlog.md` only; nothing built).

## D35: End-to-end tests: who holds the permissions, a Swift driver, scripts only in `scripts/` (2026-11-13)

- **Status:** in force; the design as a whole is agreed in D37.
  Nothing built.
- **Context:** The proposed design for end-to-end tests
  (`docs/design/end-to-end-tests.md`) asked the owner seven questions.
  The owner answered five, on 2026-11-13; which items of the v1 gate
  the tests replace, and whether the owner's BetterDisplay HiDPI mode
  works through virtual screens, stay open:
  1. "test permissions: whoever runs it, if needed the terminal or
     vscode (my vscode has already)".
  2. "driver: you decide and optimize for quality and maintainability
     via AI agents".
  3. "scripts/* are scripts, not test data or pytest files".
  4. "own test audio and virtual screen helpers might be useful if
     cheap to build".
  5. "test in my session as you need me in any case".
- **Decision:**
  1. The app a run is started from holds Screen Recording and
     Microphone; the driver starts the recorder as its own child
     process. The architect's reading of the owner's words: the two
     alternatives the design named, starting the recorder through
     macOS (`open`, never tried) and a terminal app kept for the
     tests, are not needed, and the experiment on `open` is not run.
  2. The architect's decision, left to the architect by the owner: the
     driver, the device helper and the assertions are Swift, one
     executable in the package, never in the app bundle, with their
     logic in a library target under unit tests in `scripts/test`. The
     reasons are in the design doc, "Why not otherwise".
  3. The architect's reading: `scripts/` holds scripts only. The tests'
     code and data live in the package; `scripts/end-to-end-test` is a
     few lines that build and start them. `scripts/acceptance/`, which
     `docs/design/recorder.md` named, is dropped; "acceptance test"
     stays the word for a person's check at the v1 gate.
  4. The architect's reading of "if cheap", for both helpers: the
     device helper for virtual displays is built, as the design cannot
     change displays without it; for several audio inputs that can be told
     apart, BlackHole's own drivers installed side by side are tried
     first, and a test audio driver of our own is built only if that
     falls short.
  5. A run happens in the person's own session; no second user account.
- **Consequences:** The app the tests are started from, and every
  program started in it, an agent's shell included, can record the
  screen and the microphone. The pipeline compiles and unit-tests the
  tests' code.
- **Evidence:** [PR #2](https://github.com/schlomo/multi-screen-recorder-macos/pull/2)
  (design text only).

## D36: The ready check opens no microphone, and the window follows device changes (2026-11-13)

- **Status:** in force. Point 1 drops a proof the agreed design had;
  asked "Accept that the ready check reads the microphone permission
  without opening the microphone?", the owner answered "Yes, accept"
  (2026-11-13). Built in PR #1, merged 2026-11-14. Point 3 failed
  its re-test on 2026-11-14: the second crash came back (`backlog.md`,
  "In flight"). The exception of that crash was thrown in a popup
  menu's own window, so the window's sizing is not where it threw; see
  D41.
- **Context:** The owner's check of PR #1 on the Mac, 2026-11-13: the
  app crashed on "Check again" after the default microphone was
  unplugged, and crashed after HiDPI was switched in BetterDisplay
  ("I was changing the HiDPI in Better Display and then suddenly msr
  crashed"); and "it didn't notice the changed
  resolution till I changed any setting in the app. Better would be
  instant change of the table", "plugging a display in or out didn't
  update the table till I interact with the app". Asked whether to fix
  both crashes and add live updates in PR #1 before the merge, the
  owner answered "Yes, in PR 1".
- **Decision:** The architect's choices for the fixes; the owner ruled
  that they are made in PR #1, not how:
  1. The ready check reads the Microphone permission and no longer
     opens the default microphone. The agreed design
     (`docs/design/recorder.md`, "Ready check") said of both
     permissions "a grant is proven, not just read"; that now holds for
     the screen recording permission only, and D14's "confirms both
     permissions" is met for the microphone by reading the permission.
  2. Audio inputs are read from Core Audio's device list instead of
     through capture devices. They are listed in Core Audio's order,
     which may differ from the order before.
  3. The window re-reads displays and audio inputs and re-runs the
     ready check when a display comes, goes or changes, when an audio
     device comes or goes, and when the default audio input changes,
     once per burst of changes. The window takes its size from its
     content's preferred size, and its content does not change by
     itself while a menu or a modal panel is open or a control is
     dragged.
- **Consequences:** A microphone that is listed but cannot be opened is
  no longer found by the ready check; the recorder finds it at Start.
  The whole ready check now also runs on a device change while the app
  is in the background. Before the recorder captures microphones with
  an `AVCaptureSession`, an experiment shows that unplugging one does
  not crash the process (`backlog.md`, recorder PR). Both crash causes
  are read from the crash reports and assumed, not reproduced (for the
  second crash there are two candidates, the window's sizing and a
  change of its content under an open menu, and both are changed), so
  the fixes are unverified until the owner's re-test; the troubleshooting
  log gets its entries then.
- **Evidence:** [PR #1](https://github.com/schlomo/multi-screen-recorder-macos/pull/1).

## D37: The end-to-end test design is agreed (2026-11-14)

- **Status:** in force, corrected in four points by D38; nothing built.
- **Context:** The design for automated end-to-end tests
  (`docs/design/end-to-end-tests.md`) was proposed in PR #2, with the
  rule written into it that merging it is the owner's sign-off. The
  owner merged it on 2026-11-14: "So I merged the PR1 and also PR2
  with the design". PR #2's base was still the branch of PR #1, so the
  merge landed there; this change brings it to `main`.
- **Decision:** The architect's reading of the merge, by the rule the
  design's status line stated ("merging it is that sign-off"): the
  design in `docs/design/end-to-end-tests.md` is agreed as written,
  with D35's rulings. Its two open questions stay
  open: which items of the v1 gate the tests replace, and whether the
  owner's BetterDisplay HiDPI mode works through virtual screens.
- **Consequences:** The recorder PR's design provides what the design
  asks of it ("What the recorder design must provide"); the tests are
  built after or with the recorder.
- **Evidence:** [PR #2](https://github.com/schlomo/multi-screen-recorder-macos/pull/2).

## D38: Corrections to the end-to-end test design (2026-11-14)

- **Status:** in force by the merge of PR #4, which is the owner's
  sign-off by the same rule as D37; nothing built.
- **Context:** GitHub Copilot reviewed PR #2 after it was merged and
  left five comments on `docs/design/end-to-end-tests.md`. The
  architect checked each against the design and `recorder.md`; all
  five are right. An adversarial review of the corrections found two
  more passages of the same kind.
- **Decision:** The agreed design (D37) changes in these points:
  - The Mac's own microphone is asserted only as readable and listed,
    like all of the Mac's own devices, not as "not silent": a muted
    input or a quiet room is silent without anything being wrong.
  - The time shown in a recorded frame may lag where the last picture
    is repeated by design (D11, D21): by up to the length of a still
    picture or a stall the scenario makes, and under load by a bound
    the recorder design sets, with what picture a late tick carries and
    how that is checked from outside the recorder. The click is matched
    to its frame only where no picture is repeated.
  - `SIGTERM` ends a recording as Stop does, finalized and with its
    crash marker removed (`recorder.md`, "Command line"); `kill -9`
    leaves the marker.
  - The state file also holds the time itself, the sample rate and
    input volume of every BlackHole device, mirroring, the main
    display, and whether each of the Mac's own displays is on, with its
    mode and rotation. The time is restored first, from the saved time and the
    time elapsed since; how is listed under "Unknowns".
- **Consequences:** None for anything built; the tests are not built
  yet. The recorder PR's design gains one item: what picture a late
  tick carries, and its bound.
- **Evidence:** [PR #4](https://github.com/schlomo/multi-screen-recorder-macos/pull/4);
  Copilot's review of [PR #2](https://github.com/schlomo/multi-screen-recorder-macos/pull/2).

## D39: Agents mark their reviewed PRs ready, after Copilot reviews the draft (2026-11-15)

- **Status:** in force; extends D8; superseded in part by D43 (Copilot's
  review is an optional extra)
- **Context:** The owner's words, in order, in the architect session
  of 2026-11-14 and 2026-11-15:
  - About the PRs the architect opens: "so you mark them as ready when
    you are done and check after 5 mins". That went beyond D8 and the
    work-branch guardrail (an agent at most opens a draft PR), so the
    architect raised the conflict instead of acting.
  - To "Change the guardrail so I can mark reviewed PRs ready?":
    "Yes, change it".
  - Shown a proposal by "Changing a principle" for the write level
    (the rule now and after, three situations in this project, the
    trade-off, that it is easy to undo, and that each Copilot review
    may be billed to the owner's Copilot plan), to the check question
    "OK for me to mark PRs ready, starting a Copilot review each time
    without asking?": "Yes, OK".
  - The adversarial review of that version found that the proposal
    had not shown the second rule it changes, "Live systems need a
    human's go-ahead", and that marking a PR ready before Copilot's
    review left a window in which a merge skips it. The architect then
    showed the live-systems rule now (a go-ahead every time) and after
    (one standing go-ahead for the Copilot reviews of the agents' PRs,
    on the owner's account, until withdrawn), and two designs: A,
    Copilot reviews the draft and the agent marks the PR ready after
    handling it; B, the agent marks it ready first and the description
    says not to merge until Copilot's review is handled.
  - The owner then set up a repository ruleset and asked how to cover
    all PRs. The architect recommended including all branches, keeping
    "Review draft pull requests" and turning off "Review new pushes",
    because GitHub bills each review as AI credits to the PR's author
    (its documentation gives averages of $0.25 to $10 per review). The
    owner: "A, and I updated the settings". The ruleset, read through
    GitHub's API on 2026-11-15: all branches, draft reviews on,
    new-push reviews off.
- **Decision:** The architect's reading of "when you are done",
  "check" and "you", for every session at this level: an agent pushes
  a work branch and opens a draft PR; the ruleset has Copilot review
  it once; the session that owns the PR (it opened it, briefed the
  agent that did, or took it over from the backlog) handles each comment
  like an adversarial review's finding (fixed, fixed differently or
  dismissed, with its reason; deferred only if it is not a BLOCKER or
  SHOULD-FIX, or with the owner's yes); it marks the PR ready once no
  BLOCKER or SHOULD-FIX is open and CI passes, and tells the owner it
  is ready to merge, unless marking ready requested a Copilot review. An agent never marks the owner's own draft ready. Only the
  owner merges. The Copilot reviews the ruleset starts on the agents'
  PRs have the owner's standing go-ahead, billed to the owner's GitHub
  account, which authors the PRs, until the owner withdraws it.
- **Consequences:** "Ready" keeps one meaning, fully reviewed, so the
  owner can merge at once; the one exception, a review that marking
  ready requested, is named in the PR's status line ("do not merge
  yet") until it is handled. UNVERIFIED: that the ruleset requests
  Copilot's review of a new draft is configured, not observed (this PR
  was opened before the ruleset), and whether marking ready requests
  another is not known; the first new draft PR shows both (backlog).
  The principles "Work branches" and "Live systems need a human's
  go-ahead" change; the latter's paid run now also covers a write that
  makes a host start an automated review billed per use. Setup offers
  the option, `AGENTS.md` records it, and the architect skill's
  operating rules give the commands.
- **Evidence:** this change.

## D40: Crash reports through GitHub (2026-11-15)

- **Status:** in force.
- **Context:** The owner, 2026-11-15, on reporting crashes: "yes, crash
  report, but quick and easy. I don't want to give my email if we can
  avoid it. Think about what GH offers, or maybe Google Forms. Problem
  with forms is that file upload required a Google signin. I'm fine
  with requiring a Github signin for reporters". Later: "yes, state.json
  is better. crash report via txt file is better", with the temporary
  folder as location "deeply weird".
- **Decision:** On start, the app offers the newest not yet offered
  crash report of `msr`; the person's yes opens a new GitHub issue form
  in the browser and shows a text copy of the crash report in Finder
  (GitHub refuses `.ips` files: "File type .ips not supported"). The
  copy lives in `~/Library/Application Support/Multi Screen Recorder/Crash Reports/`.
  The mark of the last offered crash report lives in the state file
  `state.json` beside the settings file, not in the user defaults and
  not in the settings: it is testable through `HOME`, readable, and
  kept apart from the person's settings, which it is not. A crash
  report folder or state file that cannot be read, a failed copy and a
  browser that cannot be opened show an alert. No email, no network
  code in the app (D15).
- **Consequences:** Reporters need a GitHub account; issues are public,
  so the dialog warns that the crash report contains the user name.
  Text copies stay in the folder until the person deletes them. The
  issue form's rendering and the prefill by field ids are unverified
  until the first use on GitHub. The end-to-end design's former "state
  file" (D38) is called "restore file" there; D38 keeps the old word.
- **Evidence:** this change; [recorder.md](design/recorder.md), "The
  app".

## D41: No popup menus in the start window (2026-11-15)

- **Status:** in force; narrows the cause D36's point 3 stated.
- **Context:** An analyst read macOS's unified log for the crash of
  2026-11-14: `NSGenericException`, "The window has been marked as
  needing another Layout Window pass, but it has already had more
  Layout Window passes than there are views in the window.
  <NSPopupMenuWindow …>", preceded by "-layoutSubtreeIfNeeded for
  <NSTableRowView …> has continued for 300 iterations". The popup menu
  was opened 1 to 7 s after a HiDPI switch (from BetterDisplay's menu
  bar menu). Three facts are KNOWN: the exception names the popup menu
  window; the app's code has no table view (the start window's tables
  are SwiftUI `Grid`s); the only window the log records past the
  layout limit is that popup window (5 "Marking window" lines, all
  that address) [KNOWN, unified log and code]. That the loop, and so
  the looping `NSTableRowView`, runs in the popup menu is [ASSUMED]
  from those three facts: the log records only windows past the limit,
  so a window under it would not appear. The owner, 2026-11-15: "yes, radio buttons for audio and slider for
  resulution is good".
- **Decision:** The start window has no popup menu: the audio mode is
  radio buttons and the recording resolution a discrete slider (720p,
  1080p, 1200p, 1440p, 4K, Native, smallest to largest, the chosen
  one's name beside it). The window's sizing by its content's preferred
  size and the hold of the check's result while a menu is open stay.
  The cause: a layout loop in AppKit's popup menu window [ASSUMED,
  see Context]; its trigger the change of the display's backing scale
  [ASSUMED]; that it is a bug in AppKit or SwiftUI [CONJECTURE].
- **Consequences:** The exception names the popup menu's own window,
  not the start window [KNOWN, unified log], so the window's sizing is
  not where it threw; a content change under
  the menu as a trigger is not refuted. Whether the hold kept the
  content still under the open menu is not shown by the log, and the
  owner saw the table change with the menu open [ASSUMED from the
  owner's words]. The hold stays. A popup menu added to the window
  later would meet the same loop [ASSUMED]. AppKit menus are still
  reachable from the app (the menu bar menus, the folder chooser's
  popup buttons, the context menu of the selectable settings-error
  text); whether they meet the same loop after a backing-scale change
  is [CONJECTURE], untested. The owner's re-test of 2026-11-15 with a
  build of this change: "otherwise looking good and I couldn't provoke
  the crash"; evidence, not proof, as the crash is intermittent
  [ASSUMED: two crashes seen, reproduction rate unknown].
- **Evidence:** this change; [recorder.md](design/recorder.md), "Ready
  check" and "The app".

## D42: Versions by date and commit count (2026-11-15)

- **Status:** in force; supersedes D23's version part.
- **Context:** The owner, 2026-11-15: "we went from 0.4.0 to 0.9.0.
  what would increase the patch? maybe rethink the version scheme? I'd
  actually prefer X.<date>.<rev count> or something like this, we can
  keep X=0 for now"; to the architect's proposal: "yes, to the version
  proposal. It needs to add -dev to non-clean git checkout builds or
  something else. UTC date is fine".
- **Decision:** With N the commits on `origin/main` and DATE the
  committer date of HEAD in UTC as YYYYMMDD: a release is
  `0.<DATE>.<N>` (tag `v0.<DATE>.<N>`; HEAD must be `origin/main` and
  tracked files unchanged), a snapshot of PR n
  `0.<DATE>.<N+1>-pr<n>+<commit>`, a local build
  `0.<DATE>.<N+1>-dev+<commit>`. Uncommitted changes to tracked files
  append `.dirty` to a local build (`+<commit>.dirty`) and stop a
  release and a snapshot; untracked files do not count. The bundle's
  short version is the numeric part. The 0 stays until the owner
  declares v1.
- **Consequences:** `0.<DATE>.<N>` sorts above the earlier releases
  v0.2.0, v0.4.0 and v0.9.0. Only a local build can be dirty. Release
  numbers still skip when Markdown-only commits land on `main`.
- **Evidence:** [design/delivery.md](design/delivery.md), "Versions".

## D43: Copilot's review is an optional extra (2026-11-15)

- **Status:** in force; supersedes D39 in part (the wait for Copilot's
  review of the draft and the check that it was requested).
- **Context:** The owner, 2026-11-15: "I have copilot free as OSS
  developer so my limits are very low. treat Copilot as optional goodie
  only." and "yes, draft PRs should trigger a copilot review, but not
  subsequent pushes". Observed on PR #6 (opened as a draft under the
  ruleset 15:48 Europe/Berlin, marked ready 15:54): no Copilot review
  was requested, neither for the draft nor on marking ready.
- **Decision:** Copilot's review is an optional extra; nobody waits for
  it and its absence never blocks marking a PR ready. A review that has
  arrived by the time the PR is otherwise ready is read in full by the
  session that owns the PR and handled like an adversarial review's
  finding; one that arrives later is handled the same way in a
  follow-up if the PR is still open, otherwise noted in the backlog.
  The ruleset stays (drafts reviewed, pushes not), and the standing
  go-ahead for those reviews stays, as an optional extra.
- **Consequences:** No request check, no wait and no "do not merge yet"
  state. D39's rest stands: agents mark their fully reviewed PRs ready.
- **Evidence:** [PR #6](https://github.com/schlomo/multi-screen-recorder-macos/pull/6),
  the architect skill's `references/operating-rules.md`, "Copilot's review".

## D44: Settings and auto mode: Native is the looks-like size, four audio modes, the settings file only read (2026-11-15)

- **Status:** in force; supersedes D34 in part (point 3: no rewrite on
  read, no `settings.json.previous`, nothing named in the window) and
  D18 in part (v0 in three PRs: the recorder split into settings and
  auto mode, and the recording core).
- **Context:** The owner, 2026-11-15: "OK to go with 2 PRs if it
  helps."; "audio slider yes, and the BT special handling needs to be
  explained below it."; "I don't understand why the settings file
  handling is such a big feature, nobody will deal with that manually
  IMHO. KISS & YAGNI!"; "msr record without extra args does what the
  GUI does without change. msr record --foo --bar changes something for
  that one run only. so either we say record --auto to make sure that
  auto mode happens regardless of settings or we use --resolution xx to
  indicate a desired resolution. --auto on or --auto off is overkill,
  we need to KISS."; "I thought we had BT & Virtual which seemed
  logical to me."; "Native I liked before already"; "yes to A". After testing the
  build: "I think in auto mode the sliders should remain visible but
  grayed out, now we have too much UI shift"; then "looks much better
  with grayed sliders, especially as they show what happens. now we need
  to stop the tables from jumping around and build a consolidated table.
  last column is GB/h for all." and "plain settings yes, --save is not
  needed. its like show or change as logic.". Later the same day, on a Mac without an audio input: "no
  mic should just work of course, in any mode. and system audio is
  still a thing. The slider can remain as is, it should just not
  break".
- **Decision:** The recorder comes in two PRs: PR A, settings and auto
  mode, captures nothing; PR B is the recording core.
  1. Auto mode: the setting `auto`, on by default, records every
     display at Native and the audio mode Wired; the defaults of
     `resolution` (`native`) and `audioMode` (`wired`) are its choices.
     The window has a switch "Auto"; with it on the two sliders stay
     visible, disabled, showing auto mode's choices.
  2. Native is the "looks like" size (the display's size in points),
     never the size it is drawn at; the boxes fit the looks-like size.
  3. The audio mode is a slider of four steps: None, Default
     microphone, Wired (the default microphone plus every built-in and
     wired input), All; a note under it explains Bluetooth and virtual
     microphones. The four steps are the architect's reading of "BT &
     Virtual", confirmed by the owner's "yes to A".
  4. The settings file is only read: what is missing, unknown or
     invalid takes its default or is ignored, one line on standard
     error names it, nothing is rewritten, no `.previous`, nothing in
     the window, no "Reset to defaults". It is written whole, with
     `JSONEncoder`, only when a person saves (a change in the window,
     `msr settings` with a flag). Exit 78 stays for an unset `HOME`
     only.
  5. A Mac with no audio input at all is ready in every audio mode
     (the architect's reading of the owner's words): the audio item
     says "no microphone" and passes, the system audio is recorded as
     usual. When the settings record no audio input (none present, or
     none recorded under the mode), the ready check has no Microphone
     permission item and does not ask for or read the permission.
  6. "What will be recorded" is one table (Source, Looks like, Drawn
     at, Records at, GB/h; the display rows, a divider, the audio rows)
     with fixed column widths; `msr check` prints the same table.
  7. `msr settings` shows or changes: without flags it prints the
     effective settings, with a settings flag it saves the run's
     effective settings and prints them; `--save` is removed (a usage
     error). Only `msr settings` writes the file besides the window.
  8. `msr record` without flags does what Start does; a flag changes
     one run; `--resolution` and `--audio-mode` turn auto mode off for
     the run, `--auto` (no value) forces it, and `--auto` with either
     is a usage error.
- **Consequences:** A person who edits the file by hand sees a wrong
  value only on standard error; the window shows what is used.
  Recordings made before this PR's settings are unaffected (nothing
  records yet).
- **Evidence:** [design/recorder.md](design/recorder.md), "Settings
  file" and "Command line"; the PR "Settings and auto mode (PR A of the
  recorder)".

## D45: The recording core in two PRs; displays first, with a Dock icon for `msr record` and a check of every frame (2026-11-15)

- **Status:** in force; supersedes D44 in part (the recording core is
  two PRs, not one). Nothing built yet.
- **Context:** The architect's design text for the recording core's
  display half, in the session of 2026-11-15. The owner: "OK, split
  PRs again"; on `msr record`: "I'm wondering if maybe a dock icon
  would be good to show in any case, even when run from command line.
  This would allow a user to quit a recording, even when started from
  CLI."; "the app should just quit at the end, assuming that typical
  use is one shot. OK to open finder"; on the wrong-display fault:
  "we'll need to see when exactly this problem starts hitting us";
  "would lifting the minimum to MacOS 27 help anyhow? I'm ready to do
  that."; then to the design text with these changes: "yes, and the
  per-frame check can be also a per-second or per-X-frames check if it
  acts as a safeguard? To not overload the system?"
- **Decision:**
  1. The recording core comes in two PRs: B1, the displays (`msr
     record`, Start and Stop, display files with timecode, display
     changes, the recording manifest, crash markers); B2, the audio
     (audio files, guide tracks, system audio, the default microphone
     followed, audio clock drift measured).
  2. `msr record` shows the app's Dock icon, with its badge and the
     "Stop recording?" question, like the app.
  3. After Stop the app reveals the recording folder in Finder and
     quits.
  4. Every frame is checked against the display it should show; a
     frame that shows another display is never written, and a display
     that keeps delivering another display's picture ends its display
     file loudly. The architect's reading of the owner's question,
     given in the session and not objected to: the check stays per
     frame, as it compares one rectangle with one held in memory and
     reads no pixels, and checking less often would let a wrong
     picture into the file.
  5. The minimum stays macOS 26 (the architect's recommendation,
     agreed): nothing found depends on macOS 27, and building for it
     needs Xcode 27, which the pipeline does not have (D28).
- **Consequences:** Several parallel `msr record` show several Dock
  icons. A screen showing another display's picture is lost for that
  display until it reconnects; a fallback through screenshots is
  deferred (`backlog.md`).
- **Evidence:** [design/recorder.md](design/recorder.md), "How the
  recorder works" and "The app".

## D46: The owner's rulings from trying B1 (2026-11-15)

- **Status:** in force; refines D45 and, for B2, D31; superseded in
  part by D47 (point 12: the badge shows no time), D59 (point 4:
  a source not recorded shows `-`) and D64 (point 3: no log file of our
  own; each recording writes its recording log). Being built in
  PR #11 (B1), point 7 in B2.
- **Context:** The owner tried the snapshot release of PR #11 on
  2026-11-15 and wrote: "duration without suffix is minutes"; "yes,
  mouse is part of screen"; on the architect's logging proposal
  "logging as you suggest, but we need to think about logs for crash
  reporting"; "the GB/h column is too wide to accomodate the useless
  text, shorten to just numbers and not recording is simply 0"; "the
  extra permission popup came only when I started the recording, can
  we do that earlier so that start really means start?"; "the stop
  dialogue should also show what it is doing, e.g showing the table and
  how much data and files have been written so far, that way it serves
  as status info BTW"; "at the end of the recording it opened the
  recording folder, but not the folder it created for the specific
  recording, which would be better"; "the json needs to have not only
  started but also ended and a clear status (OK, failure ...) and also
  show detailled errors if there are any."; on the Wacom One with two
  USB-C ports seen as two displays: "Treating both USB-C ports as
  different screen is \"works as designed\" for me as MacOS also treats
  them differently."; "display name as reel - I think we should also
  store the UUID in another metadata tag and not only the reel name.
  the more metadata we write the better"; on gaps in an audio input:
  "for short gaps we fill and for longer gaps we start fresh, but that
  needs probably data from experience."
- **Decision:**
  1. `--duration` without a unit is minutes.
  2. The mouse pointer is recorded.
  3. Logging (the architect's proposal, agreed): `msr record` prints
     every manifest event on standard error; the app and `msr` write to
     the unified log at a level macOS keeps on disk, names not
     redacted; `--debug` adds detail; no log file of our own. The crash
     report form names the `log show` command and takes its output.
  4. GB/h shows numbers only; a source not recorded shows 0, dimmed.
  5. The ready check proves the screen recording permission with a
     capture of one frame, so macOS's prompts come before Start.
  6. Clicking the Dock icon while recording opens a status window (the
     architect's form): the table with each source's files, GB written
     and state, a line with the elapsed time, the data written and the
     free space, the problems, and Stop and Continue. It replaces the
     "Stop recording?" question.
  7. B2: a gap in an audio input up to a threshold (*data*, the
     architect's starting value 1 s) is filled with silence of its
     exact length; a longer one ends the audio file and starts a new
     one. Every gap is an event with its length, to calibrate the
     threshold. Refines D31's "never padded with silence".
  8. At the end the recording folder itself opens in Finder.
  9. The recording manifest gets `ended`, `result` (`ok` or
     `problems`) and `problems` (each with its time and full error).
  10. Every file carries metadata: the source as its reel name in the
      timecode track, and its display UUID, display number and name,
      frame size, the recording's start and the app version as metadata
      items (the architect's reading of "the more metadata we write the
      better").
  11. A display reached through another port may be another display:
      works as designed.
  12. The Dock badge shows the elapsed time as `h:mm` (the architect's
      call; the owner asked what the number meant).
- **Consequences:** The ready check opens a capture, briefly, at every
  start and "Check again". Whether Resolve's "detect clips from same
  camera" reads the reel name is UNVERIFIED until the owner's next run.
- **Evidence:** [design/recorder.md](design/recorder.md); PR #11.

## D47: No crash markers; exit 0 when nothing was lost; no timer on the Dock icon (2026-11-15)

- **Status:** in force; supersedes D20 in part (the crash marker) and
  D46 in part (point 12, the badge's `h:mm`). Being built in PR #11.
- **Context:** The owner, after the second run of PR #11's build:
  "What exactly is this secret marker file? Also, how long will it take
  for the app to check all old recordings? Maybe we don't need this at
  all, YAGNI & AI overengineering?", then "remove the marker stuff";
  "I think if the end result is OK then exit should be 0, transient
  problems can then be ignored"; "the recording timer in the dock and
  status window should show seconds and not only minutes, or drop the
  timer from the dock icon."
- **Decision:**
  1. No crash markers: nothing is kept while recording, and nothing is
     checked, reported or rewritten at the next start. A recording
     manifest without `ended` belongs to a recording that is running
     or did not finish.
  2. The architect's reading of "the end result is OK": `result` is
     `ok` and `msr record` exits 0 when every file is finalized and no
     display file was ended by a failure (its stream or writer failed,
     the disk was full, the writer fell behind, the display showed
     another display's picture). Otherwise `result` is `problems` and
     the exit is 3. Every problem is still listed in `problems`.
  3. The Dock badge shows only "!"; the status window shows the elapsed
     time as `h:mm:ss`.
- **Consequences:** A recording cut short by a crash or a power loss is
  told to no one at the next start; its files stay readable up to the
  last 2 s, and a crash of `msr` is still offered as a crash report
  (D40).
- **Evidence:** [design/recorder.md](design/recorder.md); PR #11.

## D48: Agents run the recorder on the owner's Mac for tests (2026-11-15)

- **Status:** in force; supersedes in part the rule that an agent runs
  `msr record`, `msr check`, `msr list` and the app on a person's Mac
  only when asked (`AGENTS.md`, "Facts that bite") and D37's "started
  by a person" for the end-to-end tests.
- **Context:** The owner, after merging PR #11: "keep going and try to
  run more tests yourself without me to keep working on our roadmap".
- **Decision:** The architect's reading: agents may run the built `msr`
  (`record`, `check`, `list`) and the app on the owner's Mac to test
  the roadmap's work, without asking each time. A run writes into the
  agent's own scratch folder (`--output-folder`), never into the
  owner's recordings, and the recordings are deleted once checked, as
  they hold whatever the owner's screens show. An agent never changes
  macOS settings or permissions; a run stopped by a permission prompt
  is reported, not worked around.
- **Consequences:** Capture is tested without the owner; display
  changes need the end-to-end tests' virtual displays (`backlog.md`).
- **Evidence:** the PR "Recording core B2".

## D49: The recording core's audio (B2) (2026-11-15)

- **Status:** in force. Built in the PR "Recording core B2".
- **Context:** The architect's design text for B2, in the session of
  2026-11-15. The owner: "B2 and then analyze drift - fine", "yes, each
  channel = mono track", "with that B2 is good for me"; on gaps D46
  point 7.
- **Decision:** One audio file per recorded audio source, one mono
  track per channel, system audio one stereo track from a small
  ScreenCaptureKit stream on the main display that moves to the new
  main display when its display goes; guide tracks "Microphones" (the
  sum of the recorded channels divided by √n, clamped) and "System
  audio" in every display file; the default microphone followed (D34);
  an audio file placed by sample count from a tick; the clock drift
  measured per audio file as `clockDriftPpm` and corrected in a later
  PR; a gap detected above 32 ms (one buffer is about 10.7 ms) and
  handled by D46 point 7; `/` and `:` in a device name become `-`, a
  duplicate name gets " (2)"; every audio file carries the reel name
  and metadata items as a display file does. The architect's calls in
  it: the gain of the guide mix, the names, the 32 ms.
- **Consequences:** Until the drift is corrected, an audio input with
  its own clock drifts against the display files (up to 0.42 s an hour
  measured).
- **Evidence:** [design/recorder.md](design/recorder.md), "Audio"; the
  experiments of 2026-11-15 in
  [design/end-to-end-tests.md](design/end-to-end-tests.md).

## D50: B2's open details, the architect's calls (2026-11-16)

- **Status:** in force; the architect's calls on review of the PR
  "Recording core B2", not the owner's ruling.
- **Context:** B2 left details open that recorder.md did not settle; the
  reviews of the PR raised them.
- **Decision:** An event about an audio source names it in
  `audioSource`, never in `display`, which means a display. A display
  file's guide tracks may end up to 300 ms before its last tick (the
  200 ms delay plus one 100 ms hand-over); the audio files are complete.
  The video track keeps its name as QuickTime user data `©nam`; the
  file-level metadata items stay as they were. Samples an audio file's
  writer never took at its end are lost, so they are the failure `audio
  file writer fell behind` and the result is `problems` (D47). Whether
  the system audio's timestamps follow the host clock, which would show
  the output device's drift as steady gaps of about 32 ms, stays open
  for the owner's live run.
- **Evidence:** [design/recorder.md](design/recorder.md), "Build state".

## D51: The guide tracks end with the video (2026-11-16)

- **Status:** in force; the architect's call. Supersedes D50's guide
  track bound of up to 300 ms.
- **Context:** The owner, after the live runs of the PR "Recording core
  B2", asked why the guide tracks end early.
- **Decision:** When a display file ends, one last mix of everything
  the sources delivered goes up to the end of its video, so its guide
  tracks end with the video.
- **Evidence:** [design/recorder.md](design/recorder.md), "Audio",
  "Guide tracks".

## D52: The "Microphones" guide mix: inputs averaged, summed at unity, soft-limited (2026-11-16)

- **Status:** in force. Supersedes D49's mix of the recorded channels'
  sum divided by √n, clamped.
- **Context:** The live runs of the PR "Recording core B2" measured the
  guide as 0.4061 × (Razer + CalDigit), that is 1/√6: n counted
  channels, not inputs, the BRIO's two identical channels counted twice,
  and silent inputs lowered the live one by 7.8 dB. The owner, on
  2026-11-16: "yes to try other mixing for mic track on video, of
  course. my ruling is not important related to getting good results".
- **Decision:** The architect's rule: each audio input is averaged to
  mono, the inputs are summed at unity gain, and a soft limiter keeps
  the sum within ±1, unchanged up to 0.5 (−6 dBFS) and above it
  `0.5 + 0.5 · tanh((|x| − 0.5) / 0.5)` with its sign.
- **Consequences:** One live microphone among silent ones keeps its
  level; loud speech on several inputs at once is compressed, not
  clipped. The audio files are unchanged.
- **Evidence:** [design/recorder.md](design/recorder.md), "Guide
  tracks".

## D53: The first tester release: the homepage on Cloudflare, GB/h max, "Open Anyway", 6 s for a display file's writer (2026-11-16)

- **Status:** in force. Supersedes D7 in part (where the homepage is
  built and served). Built in the PR "First tester release".
- **Context:** The owner, 2026-11-16: "I'd like to come to a working
  app I can share with friendly testers ASAP and then keep optimizing",
  and on the design of the first tester release: "I agree with your
  proposal". On the homepage, after first asking for "a basic homepage
  in a gh-pages branch": "OK, homepage/ on main, all in one PR for the
  testers". On the GB/h estimate, about twice what one hour wrote
  (4.0 GB/h estimated, 1.7 GB in the hour run): "Label it a maximum".
- **Decision:**
  1. The homepage is a small Hugo site in `homepage/` on `main`, built
     and served by Cloudflare Workers Builds at
     `multiscreenrecorder.schapiro.org`, in place of D7's GitHub Pages
     from a separate branch. A push to `main` that changes only
     `homepage/` makes no app release. Connecting the Worker and its
     dashboard settings are the owner's
     ([homepage/README.md](../homepage/README.md)).
  2. "GB/h max": the window and `msr check` show the estimate as a
     maximum, the encoder's ceiling
     (`kVTCompressionPropertyKey_DataRateLimits`); the disk checks keep
     relying on it, and nothing is calibrated.
  3. Testers install the build signed with the self-signed certificate
     (D5) and click "Open Anyway" once; Developer ID signing and
     notarization (99 USD a year) come when testers beyond friends do.
  4. A display file's writer may fall 6 s behind before the file ends
     (`RecorderValues.displayFileLateTickSeconds`), up from 2 s; the
     display file's end waits as long for its writer; the guide track
     wait and the audio drain keep 2 s
     (`RecorderValues.audioWaitBoundSeconds`). Before its last guide
     mix, a display file waits up to that 2 s for the sound to reach
     the video's end. Stop can take up to 10 s longer than before: up
     to 8 s when the encoder is behind (the waiting ticks and the last
     guide samples wait one after the other), and up to 2 s more when
     an audio source stalls.
  5. The safety net at the end of a recording only guarantees that
     `problems` is not empty when the result is `problems` (D47); a
     failure not told while some other problem was told appears only in
     `events`.
- **Consequences:** The homepage no longer needs a second long-lived
  branch; it depends on the owner's Cloudflare account. The disk checks
  ask for about twice the space an hour usually takes. A tester who
  cannot manage "Open Anyway" cannot install the app. A display file
  holds up to 6 s of ticks while its writer is not ready.
- **Evidence:** the PR "First tester release";
  [design/delivery.md](design/delivery.md), "Homepage";
  [design/recorder.md](design/recorder.md), "The app".

## D54: Contributions grant the author a licence; App Store builds may be dual-licensed (2026-11-16)

- **Status:** in force; extends D2.
- **Context:** The owner wants to sell the app through the Mac App
  Store at about 5 to 10 € while it stays free through Homebrew; the
  GPLv3 conflicts with the App Store's terms. The owner is the sole
  rights holder so far. The owner, 2026-11-16: "let's keep it simple
  and add the contributor clause suitable for Germany and a hint about
  dual licensing for potential app store distribution to the readme so
  that we are future proof", and "sandbox then comes after the
  optimizations".
- **Decision:** Keep the GPLv3. The root `README.md`'s License section
  gets a contributor clause ("Contributing") and a licensing note
  ("Licensing"). The clause grants a simple usage right, because
  copyright cannot be transferred under German law (§29 UrhG), and it
  leaves out unknown types of use, because §31a UrhG requires written
  form for those.
- **Consequences:** The App Store work itself is backlog item 16, after
  the optimizations. A lawyer should check the clause, notably the
  claim to fair pay under §32 UrhG.
- **Evidence:** [README.md](../README.md), "License"; the PR "First
  tester release".

## D55: "Screen" is the term; every source has a label; the tagline (2026-11-16)

- **Status:** in force; changes the names of D31, D46, D49 and D52.
- **Context:** The app said "display" in some places and "screen" in
  others, numbered screens but not audio inputs, and told audio inputs
  with the same name apart by " (2)". The owner signed off this design
  as text on 2026-11-16: "I approve the naming change to screen and
  audio for consistency. the next PR fixes what is left now", and "yes
  to all other points". A screen that comes back on another port "is
  for all intends and purposes another display, so good as-is"; on the
  window's buttons: "OK to leave the buttons at their defaults".
- **Decision:**
  1. "Screen" replaces "display" as the term everywhere: the windows,
     the terminal, event and problem texts, file, reel and track
     names, the recording manifest's keys and values (`screen`,
     `screenUUID`), code and file names, the docs, the homepage and
     the issue forms. Apple's API and type names and macOS's own names
     (System Settings › Displays, Built-in Retina Display) keep theirs,
     as do earlier decisions and the backlog.
  2. Every recorded source has a label, `<kind> <n> - <name>`:
     `Screen <n> - <name>`, `Audio <n> - <name>`, and always
     `Audio 0 - System` for the system audio. Numbers count per kind
     from 1 in order of appearance in the recording; a source keeps its
     number when it comes back, a screen by its UUID, an audio input by
     its Core Audio UID. The " (2)" suffix for audio inputs is gone.
     Screens present at the start keep D45's order (the main screen
     first, then left to right); audio inputs present at the start are
     numbered in Core Audio's order.
  3. A file is named `<file start time> <label>.mov`, `/` and `:`
     becoming `-`; the reel name is the label; an audio file's tracks
     are `<label>, channel <n>`, the system audio's track the label.
     The guide mix "Microphones" (D52) is "Audio inputs"; the guide
     track "System audio" keeps its name.
  4. The Source column of the start window and of the status window
     shows an SF Symbol for the kind (`display`, `mic`,
     `speaker.wave.2`), then the number and the name; a source not
     recorded stays dimmed and has no number. `msr check` prints the
     label as text, the default input marked "(default)" after it, and
     the window shows the same as the Source cell's tooltip.
  5. The tagline stands in the start window's header, right-aligned, in
     italics and the secondary text colour, and on the homepage under
     its title, the longer description a paragraph below it. It is
     always two lines, the owner after seeing the first render (who
     called it the claim, a word the project keeps for taking the
     recording folder, D20): "the claim needs to break the line after
     audio and start the 2nd line from Keeps": "Every screen, all
     audio." and "Keeps going when things change."; neither line wraps
     in the window. It is defined
     once, `Tagline.lines`, joined by a space where one line is needed
     (`Tagline.text`), and a test ties `homepage/hugo.toml` to it.
  6. The buttons stay as they are.
  7. One rule says whether an audio input is recorded,
     `AudioTracker.records`: the audio mode includes it and it has a
     Core Audio UID to open it by. The recording, the start window, the
     disk estimate, the ready check and `msr list` all use it, so an
     input without a UID is neither numbered, counted nor listed. A
     screen that mirrors another is left out by both the recording and
     the window, so they number the screens alike: the recording skips
     it, and macOS does not list it to the window at all. Observed on
     the owner's Mac, 2026-11-16: with the DELL P3421W mirroring the
     Wacom One 13T, `msr check` of `v0.20261116.40` listed only "1 Wacom
     One 13T" and the ready check said "Displays: 1". The window has no
     mirroring check of its own: a fix round added one and the architect
     reverted it (KISS), as macOS already leaves the screen out.
- **Consequences:** No settings or state migration: neither holds a
  changed key, and no code reads a recording manifest back. A manifest
  written by an earlier build keeps `display` and `displayUUID`. The
  guide track feed keys an audio input by its label, so two inputs with
  the same name stay apart there too. The word "label" has this one
  meaning now: the settings' and an audio input's shown names, called
  `label` in the code before, are `shownName`. Two audio inputs with
  the same name are told apart by their numbers in the files' names and
  by `audioSourceUID` in the manifest's file entries. The events name an
  audio input by its device name only and carry no UID, so the events
  cannot tell two inputs with the same name apart; the owner is told,
  and adding the UID to the events is a later decision if it ever
  matters.
- **Evidence:** [recorder.md](design/recorder.md), "Output on disk",
  "Labels" and the start and status windows; the glossary's "Screen",
  "Label" and "Tagline"; the PR "Naming and window polish".

## D56: Iterate locally and wait for the pipeline once; reviews sized to the change; agent how-to in `docs/principles/`; the owner tries changes early; tests that record are announced (2026-11-16)

- **Status:** in force; superseded in part by D61.
- **Context:** The owner's retro of the session of 2026-11-15 and
  2026-11-16: "We wasted way way too much time waiting on CI. the
  development needs to be much more local and iterating locally so
  that we wait for CI at most once per PR. there is nothing on CI you
  can't test locally and this is by design. we put the AI how to into
  the section for that and not clutter the regular docs. MD reviews
  need to be cost and complexity appropriate of course". On the
  architect's first placement of that how-to in `.claude/rules/`: "we
  have docs/principles for the AI docs, not claude rules. we actually
  use agents.md specifically to not depend on claude", and "I meant
  beyond the architect skill and its dependencies". Earlier, 2026-11-15:
  "what about working locally and letting me test first to speed
  up?"; 2026-11-16, during a test the architect had not announced: "I
  hear some tone playing and saw that a recording was active?" On
  feedback that adds content during a review: "yes by your
  recommendation" (2026-11-16).
- **Decision:**
  - Principle change, new section "Iterate locally; wait for the
    pipeline once" in `ai-working-process.md`: each round is gated by
    the local run of what the pipeline runs; the pipeline is waited
    for once per MR/PR, before it is marked ready.
  - Principle change in "Every change gets an adversarial review": the
    review is sized to the change's cost and complexity, the standard
    tier usually enough for a Markdown-only or small, low-risk change;
    a principle change, a guardrail, code that can lose or leak data
    and the consistency pass stay on the top tier (the tier list is
    the architect's reading of "cost and complexity appropriate").
    Feedback during the review that fixes something joins the fix
    round; feedback that adds something new gets its own adversarial
    review (the architect's recommendation, which the owner accepted).
  - Principle change in "Write a behavior where the acting agent
    reads it" and "Always-loaded context is paid on every call":
    how-to for agents goes into `docs/principles/` (a principle or a
    platform note, rules for one area of the tree included); Claude
    Code's files hold only the skills with their references, the agent
    definitions and what concerns Claude Code alone. The setup skill
    places an absorbed area convention accordingly.
  - Ruling: a change that shows in the window or on the command line
    goes to the owner to try as soon as its local run is green, while
    the review runs alongside (the architect's reading of the owner's
    question of 2026-11-15).
  - Ruling, tightening D48: before an agent starts a recording or plays a sound on the owner's Mac, the session running or briefing that test tells the owner, once before the test's first run (the architect's reading of
    the owner's question; the tone came from the test playing a sound
    to record, not from `msr`).
- **Consequences:** A difference between the local toolchain and the
  pipeline's (backlog item 2) shows up only at the one wait, late in
  the MR/PR. A wrong tier choice for a small change is caught only by
  the delta review or the human. A tool other than Claude Code reads
  every agent rule.
- **Evidence:** [ai-working-process.md](principles/ai-working-process.md),
  "Iterate locally; wait for the pipeline once", "Every change gets an
  adversarial review", "Write a behavior where the acting agent reads
  it", "Delegation"; [context-economy.md](principles/context-economy.md),
  "Always-loaded context is paid on every call";
  [static-sites.md](principles/platform-notes/static-sites.md);
  `AGENTS.md`; PR #17.

## D57: Clock drift is corrected by resampling every audio source to the shared clock (2026-11-17)

- **Status:** in force; the design is the architect's, built at the
  owner's request and confirmed by the owner (2026-11-17: "I think
  yes"). Closes D49's "corrected
  in a later PR" and D50's open question on the system audio's
  timestamps; changes the meaning of D49's `clockDriftPpm`.
- **Context:** The owner, 2026-11-16: "research, understand and build a
  reliable fix for the audio drift, showing in debug mode what is going
  on and giving a brief indicator for the applied audio fix in the
  status window", then "if needed, build hypothesises and prove/disprove,
  then build working solution and present to me in the morning".
  Everything below is the architect's reading of that.
- **Decision:**
  1. Every audio source, the system audio too, passes one resampler
     whose rate is steered so that the source's sample count follows
     the shared clock; one code path, no bypass.
  2. The clock drift is measured from buffer arrivals: timestamps
     follow the sample count and a buffer only ever arrives late, so
     the source's clock is the lower support line of each interval's
     smallest lateness (arrival minus timestamp) over the last 20 s.
     The measurement never depends on the correction's own state: two
     loops that did were built first and replaced after review. The
     rate is the line's slope plus what is left to catch up, limited to
     ±1000 ppm; across a gap the correction grows by the drift during
     it.
  3. `clockDriftPpm` in the recording manifest, the status window's
     column "Clock drift" and the `--debug` lines show the same
     measured drift; `clockDriftCorrection` is the sound added to or
     removed from a file.
  4. `RecorderLogic` may use Accelerate beside Foundation.
  5. Not taken: an aggregate device with drift correction (one device
     for all inputs, so a plug or unplug would disturb every input, and
     another capture path); Core Audio's own device clock (precise for
     audio inputs, but the system audio has none, so two mechanisms);
     `AudioConverter` or a varispeed unit (no rate change while
     running, or no control of the position). Revisit Core Audio's
     device clock if a recording shows a correction that followed a
     change of delivery delay rather than of the clock.
- **Consequences:** An audio file is no longer sample-identical to
  what the device delivered: it is resampled and low-passed above
  20 kHz. A lasting change of how late buffers are delivered is taken
  as clock offset, and the correction is carried across a gap on the
  assumption that timestamps keep following the sample count; both are
  stated as limits in the design.
- **Evidence:** [design/recorder.md](design/recorder.md), "Clock
  drift"; the research of 2026-11-16 and 2026-11-17 and "Known limits
  of the clock drift correction" in
  [design/end-to-end-tests.md](design/end-to-end-tests.md).

## D58: `msr record` writes only the recording folder's path to standard output; a status line on a terminal; `--quiet` (2026-11-17)

- **Status:** in force for `msr record`; the other commands (`check`,
  `list`, `settings`, `version`) are not yet checked against the same
  split.
- **Context:** All of `msr record`'s output went to standard output,
  so a script could not tell data from text for people. The owner, on
  2026-11-16: "if running in a terminal (try) then show the running
  status as persistent last line, recording time, CPU, recording size
  etc.", "a --quiet option to suppress all regular output", "make sure
  that stdout and error are handled properly for managed or scripted
  operation", and on the split: "yes, good plan for the terminal
  output". On 2026-11-17: "add the CLI status line now".
- **Decision:**
  1. Standard output carries one line, the recording folder's path,
     when the recording starts. Everything for people (the banner, the
     table, the ready check, events, the status line, the summary,
     debug lines) goes to standard error. `recording.json` stays the
     machine-readable result.
  2. When standard error is a terminal, one status line is redrawn
     every second: the count of problems first when there are any,
     then the recording time, the size written, the files, the free
     space, the CPU use and the sources being recorded. No option
     turns it on or off.
  3. `--quiet` writes nothing for people. Still written on standard
     error: a failing ready check, errors, the settings file note,
     each problem as it happens and the summary of a run that exits 3.
     Exit codes are unchanged. `--quiet` with `--debug` is refused.
  4. A failed write to standard error never ends a recording, and
     neither does a closed reader of standard output.
- **The architect's details, confirmed by the owner (2026-11-17: "I
  think yes"):** the order of the status line's parts and that it says
  nothing about problems when there are none; what `--quiet` still
  writes; the refusal of `--quiet` with `--debug`. On low disk space
  and a screen showing another screen's picture, which are events, not
  problems, the owner (2026-11-17): "no warnings in --quiet, but if it
  fails on low disk space then of course write errors". So `--quiet`
  writes neither, and a full disk, which is a problem, is written.
- **Evidence:** [design/recorder.md](design/recorder.md), the
  `msr record` row and "Tests".

## D59: One "What will be recorded" table with a settings line; sources in the order of their numbers; a source not recorded says why (2026-11-17)

- **Status:** in force; supersedes D46 point 4 (a source not recorded
  shows 0).
- **Context:** The owner, 2026-11-16, on `msr check` and `msr list`:
  "seems to me like check and list show nearly the same info but
  differently, maybe worth consolidating? Also, check doesn't show the
  settings it applies, only the effect. And in the console output it is
  not obvious why BlackHole is not recorded"; on the architect's design:
  "I agree with your plan, but maybe add (virtual) to the name, same
  like default and set "-" instead of 0 for the GB/h ... the next PR
  should roll that stuff in", and "yes to both details". On 2026-11-17,
  trying PR #19: "a bit confusing that the order of showing the audio
  and video devices doesn't follow the numbering", and on the ready
  check's audio item: "KISS and DRY is the guide to decide such things
  like ready check audio line".
- **Decision:**
  1. `msr check`, `msr record` and `msr list` print one "What will be
     recorded" table; `msr list` prints it without the ready check and
     asks for no permission. A settings line above it gives the
     effective settings, flags applied.
  2. A source not recorded: its name keeps the column of the others,
     the `Audio <n> - ` part blank; GB/h shows `-`; the window dims the
     row. The reason follows the name in parentheses when the rule
     that leaves it out is the input's own: under audio mode Wired its
     connection (`(virtual)`, `(Bluetooth)`, `(aggregate)`,
     `(AirPlay)`, `(Continuity Capture)`, `(unknown connection)`), and
     `(no device ID)` for an input the recorder cannot identify and
     the audio mode would record. Otherwise, under audio mode None or
     Default microphone, and for system audio off, the settings line
     gives the reason.
  3. Every list of sources shown to people lists the screens by
     number, then the audio sources by number (`Audio 0 - System`
     first), then the sources not recorded; files of one source by
     start. The ready check's audio item and the `--debug` clock
     drift block take the same list in the same order.
     `recording.json` keeps its order.
  4. The ready check's "Fix:" lines wrap at 80 columns under their
     text; `msr list` says that the program running `msr`, not the
     app, lacks the Screen & System Audio Recording permission.
- **The architect's reading, confirmed by the owner (2026-11-17: "I
  think yes"):** the reasons
  beyond "(virtual)" and "(Bluetooth)", the order in point 3, system
  audio off at the end, the fixed 80 columns.
- **Evidence:** [design/recorder.md](design/recorder.md), the command
  rows, "The app" and the summary.

## D60: The crash report form's log command is a comment; scripts that take arguments print their usage with `--help`; `install-app --snapshot` (2026-11-17)

- **Status:** in force.
- **Context:** The owner, 2026-11-17, after trying the crash report
  form: "the log show line must be prefilled as comment to be invisible
  later in the issue itself"; and "the scripts that take arguments
  need to support --help and -h"; "install-app could benefit from
  --snapshot pr-20 or something".
- **Decision:**
  1. The crash report form's log field holds the `log show` command
     (D46) in an HTML comment, followed by an empty `text` code block
     to paste the output into; a submitted issue shows the output, not
     the command. A log field left untouched shows an empty code block.
  2. `scripts/test`, `scripts/version`, `scripts/unpack-app` and
     `scripts/install-app` print how to use them with `--help` or `-h`
     and exit 0, changing nothing; `scripts/test` passes every other
     argument to `swift test`.
  3. `scripts/install-app --snapshot <n>` installs the snapshot release
     of PR `<n>` (tag `pr-<n>`), downloaded with `gh` like `--release`;
     the argument is the PR's number only.
- **Evidence:** `.github/ISSUE_TEMPLATE/crash-report.yml`,
  [design/delivery.md](design/delivery.md), `CrashReportTests`,
  `VersionScriptTests`, `InstallAppScriptTests`.

## D61: Rounds are pushed with the skip-ci marker; one unmarked commit starts the one pipeline run; the setup skill is removed (2026-11-18)

- **Status:** in force; one principle change and one removal.
- **Context:** The owner, 2026-11-17: "make sure that the AI working
  docs know that we do local builds and tests first and then ideally
  just one CI run at the end". On the merge setting, 2026-11-18: "I'll
  change the GH merge to use only the PR description and not the
  collated commit messages so that you can use skip ci". On the rule
  written in backlog item 17, 2026-11-18: "agree with 17, continue".
  On the setup skill, 2026-11-18: "let's remove the setup skill here,
  it is leftover from the ai working model setup process".
- **Decision:**
  1. Replaces D56, in part (its first point). Before (D56): each round is gated by the local run and pushed
     without waiting for the pipeline, so every pushed round starts a
     pipeline run. After: each round is gated by the local run and
     pushed with the skip-ci marker in its commit message, so it starts
     no run; reviews read the pushed commit; the draft MR/PR is opened
     at the first push. The commit about to be marked ready carries no
     marker (an empty commit if need be) and starts the one run, waited
     for before ready. The owner's open questions are settled and
     recorded before that commit. A run GitHub cancels for want of a
     runner is re-run, never answered by a push. A fix after the one
     run is again an unmarked commit, named in the description. An
     agent's round push uses the marker; the session that owns the
     MR/PR makes the unmarked commit (the architect's reading).
  2. The architect's reading, widening the owner's words to the title
     and to all six skip strings: a PR title or description never
     contains any of GitHub's skip strings (`[skip ci]`, `[ci skip]`, `[no ci]`, `[skip actions]`,
     `[actions skip]`, a `skip-checks: true` trailer; the skip-ci
     marker is `[skip ci]`): squash merges use them as the commit
     message, and GitHub skips any run whose commit message holds one,
     which would skip the release from `main`.
  3. The architect's reading: a catch-up merge of the trunk carries
     the marker only before the one run (`git merge -m "Merge
     origin/<trunk> [skip ci]" origin/<trunk>`); after it, the merge is
     unmarked and the pipeline re-runs on the merged result. A marked
     head commit at close time skips the run that removes the PR's
     snapshot release, and the check stays pending. A PR closed
     without merging whose head commit carries the marker gets an
     unmarked empty commit first, so its snapshot release is removed.
  4. The architect's reading: a marked push makes no snapshot release
     (`AGENTS.md` and `docs/design/delivery.md` say so). When the
     owner asks for one, the owning session pushes one unmarked commit,
     a named exception.
  5. `.claude/skills/setup/` is deleted, and the references to it in
     `AGENTS.md` and the principles are removed; the recorded facts
     stay in `AGENTS.md`. Earlier entries stay as history.
- **Consequences:** An agent that forgets the marker costs one extra
  run. A description quoting a skip string would skip the release from
  `main`. The owner tries a local build; a snapshot release needs one
  unmarked commit. Copilot's review is unaffected by the marker (a
  ruleset, not a workflow). Nothing
  re-seeds the project files from a template any more.
- **Evidence:** `backlog.md` item 17;
  `docs/principles/ai-working-process.md`, `AGENTS.md`,
  `.claude/agents/builder.md`, `.claude/agents/reviewer.md`,
  `.claude/agents/scribe.md`,
  `.claude/skills/architect/references/delegation.md`,
  `.claude/skills/architect/SKILL.md`, `docs/principles/platform-notes/bash.md`,
  `docs/design/delivery.md`.

## D62: Audio only: the recording resolution None records no screen (2026-11-18)

- **Status:** in force.
- **Context:** The owner, 2026-11-16: "video resolution needs a none
  mode to disable screen recording and record audio only. cost nothing
  and adds use cases and I accept the potential misnomer, application
  name stays for now"; on the details: "yes to the audio only PR
  details". On 2026-11-18 the owner put it in one PR with the first
  step of the CPU work, and after the review of the PR confirmed the
  details below ("5 details OK") and the screens with the system audio
  ("recomendation for none and system audio edge case is OK").
- **Decision:**
  1. A recording resolution None (`none`), in the window's slider and
     as `--resolution none`, records no screen: no screen file, so no
     guide track. Auto mode stays Native.
  2. The ready check asks for the Screen & System Audio Recording
     permission when a screen or the system audio is recorded; the
     microphone alone does not need it.
  3. A recording with neither screens nor audio refuses to start: the
     ready check fails.
  4. The app's name stays.
  5. The system audio is captured through the main screen, so at None
     with the system audio the ready check needs readable screens with
     a main screen and fails otherwise, with a fix; without the system
     audio the recorder neither reads nor depends on the screens, and
     the ready check has no screens item.
- **Details, confirmed by the owner (2026-11-18: "5 details OK"):**
  1. None is the first step of the resolution slider, left of 720p.
  2. "What will be recorded" lists the screens as sources not recorded
     (dimmed, no number, `-` in Records at and GB/h max).
  3. At None the ready check has no screens item, the screens fail
     nothing and the free disk space counts no screen file; with the
     system audio, point 5 of the decision applies.
  4. "Nothing to record" is judged by what would be recorded now, so
     the audio mode Default microphone without a microphone and without
     the system audio also fails it.
  5. The wording of that item and of the settings line (`resolution
     None (no screen is recorded)`), and that a source not recorded
     keeps the number's width blank in the window, screens included.
- **Deferred:** not writing an input that delivers only zeros (backlog
  item 6's first step, item 11) needs a design first and goes with the
  audio level meters (item 21); the owner, 2026-11-18: "OK to defer the
  audio zeros to the meters feature, good idea".
- **Consequences:** "None" names a step of both sliders, the recording
  resolution's and the audio mode's, so the docs say which one. A new
  app name is deferred (`backlog.md`).
- **Evidence:** [design/recorder.md](design/recorder.md), "Audio only",
  "Ready check" and "Build state"; `ReadyCheckTests`,
  `ScreenTrackerTests`, `WhatWillBeRecordedTests`.

## D63: End-to-end tests run in the pipeline too, on the hosted runner (2026-11-19)

- **Status:** in force except point 1's pipeline job and point 7's
  artifact upload, superseded by D67; replaces D37's "out of the
  pipeline" (the agreed design's "not part of the pipeline", and D34
  point 5's tests in the pipeline deferred). The first part is built:
  backlog item 3's first PR.
- **Context:** An experiment on 2026-11-16 (three runs on GitHub's
  hosted `macos-26` arm64 runner, image 20261102, macOS 26.7.2) showed
  that the image grants Screen Recording and Microphone, `msr check`
  passes, a `CGVirtualDisplay` connected and disconnected during a
  recording gives the right files and events, BlackHole installed with
  brew carries a 1 kHz tone into its file, and system audio is recorded
  (`backlog.md`, item 3). The owner signed off the design as text on
  2026-11-16: "Yes to both CI questions and plan for that", and on the
  tools: downloads in CI are fine.
- **Decision:**
  1. A job `end-to-end-test` in `.github/workflows/ci.yml`, after
     `test-and-build` and holding no secret, unpacks the app that job
     built, installs ffmpeg and BlackHole 2ch at fixed versions checked
     by their SHA-256 (`scripts/ci-install-end-to-end-tools`) and runs
     `scripts/end-to-end-test`; all behaviour lives in the scripts and
     the driver. It runs for every pipeline run `test-and-build` runs
     for, forks and Dependabot included. The signing jobs (snapshot
     release, release) wait for it: nothing is signed or published that
     failed it.
  2. The same driver runs on the owner's Mac (D34, D48); what needs real
     hardware stays there.
  3. The driver is the package's executable `msr-end-to-end`, never in
     the app bundle (D35): the driver, the device helper as its
     subcommands `virtual-screen` and `switch-mode`, `restore` and
     `state`; its logic, the assertions included, in the library
     `EndToEndLogic` under unit tests in `scripts/test`.
  4. The first named scenarios: a plain recording, a virtual screen
     connected, its mode switched and disconnected, the test tone through
     BlackHole (level, silent stretches, timing across files by
     timecode), the system audio, stop by Ctrl-C and by `kill -9`.
  5. The restore file stays in the scratch folder, by default
     `msr-end-to-end` in the temporary folder (`$TMPDIR`).
  6. Standard error: the test that every write to standard error passes
     the app's one writer protects the app's status line. It keeps
     scanning every target under `Sources/`, so a new target is covered
     by default, and exempts by name the end-to-end tests' targets
     (`msr-end-to-end`, `EndToEndLogic`, `VirtualScreen`), a separate
     program with no status line; it fails should an exempted target no
     longer exist. The driver writes its error lines (`FAIL`, `STOP`,
     `restore: FAILED`, `restore: NOT RESTORED`) to standard error, as
     "Fail early and loudly" asks; progress and `ok` lines stay on
     standard output, and the device helper's `failed` line on its
     standard output is its protocol with the driver.
  7. Every run of `end-to-end-test` uploads its scratch folder as the
     artifact `end-to-end-review` (14 days): the driver's log, each
     scenario's `recording.json`, a contact sheet and the first 5 s of a
     screen file and of BlackHole's file, and a screenshot of the app's
     real start window taken during the run, which fails the run when
     it cannot be taken; the driver writes the job summary's table and
     an annotation per failure, on standard error; `test-and-build`
     uploads the unit tests' JUnit XML as `unit-tests-junit`. The
     status window's picture comes later with the homepage's offscreen
     renders: opening it during a recording needs the reopen Apple
     event and with it the person's Automation consent. Only light screenshots:
     `AppleInterfaceStyle` in the app's own defaults domain left the
     window light. Rendering windows from made-up devices stays for the
     homepage's screenshot script.
- **Rulings of 2026-11-19:** the owner on points 1, 5 and the mode
  switch below: "3 design choices for e2e test ok". The owner on
  point 6: "Stderror handling think big as architect and apply common
  sense"; point 6 is the architect's ruling under it. The owner on
  point 7: "full artifact upload now, only homepage screenshot
  automation comes later", "No, screenshots as artifacts now, to check
  them", and "And also in dark mode if easy to have"; real windows
  during the run, not offscreen renders, the start window only, and no
  exception from "Fail early and loudly" for it, are the architect's
  calls.
- **First-frame limit, owner's ruling of 2026-11-19:** a pipeline run
  had a mode switch's new stream take 0.55 s to its first frame (other
  restarts 0.10 to 0.32 s), and the recorder's design set no limit. On
  a proposed 1 s limit the owner: "1s sounds good, and we see where we
  go from there". recorder.md now sets the target that a screen's file
  starts within 1 s after its settle time ends; the end-to-end tests
  let a screen file's start lie up to that limit, not the 0.5 s
  tolerance, after its anchor's settle time, with the lower bound
  unchanged, and `run.log` prints each start-up time.
- **Deviation from the agreed design, confirmed by the owner:** the
  design makes a frame size change by replacing a virtual screen with
  one of another size. Tried on 2026-11-19 (macOS 27.2.1): macOS brings
  a virtual screen back at the last mode its identity had, whatever
  modes it is given, so a replacement comes back at the old size. The
  helper switches the screen's mode through the public interface
  instead, and puts it back to its first size when it starts and when
  it ends, so the next screen of that identity starts there; the
  screen was removed every time its helper ended (all runs of
  2026-11-19). A mode switch is what the design names for the Mac's own
  screens, and it gives the recorder's `screen frame size changed`.
- **Consequences:** Every pipeline run that runs `test-and-build`
  takes one more macOS runner for some minutes, free for a public
  repository; it depends on the runner image granting the permissions
  and on the two download sites being reachable, which the owner
  accepted for downloads. Capture is exercised by the pipeline, not
  only by a person.
- **Evidence:** `backlog.md` item 3;
  [design/end-to-end-tests.md](design/end-to-end-tests.md);
  `scripts/end-to-end-test`, `scripts/ci-install-end-to-end-tools`,
  `Sources/msr-end-to-end/`, `Sources/EndToEndLogic/`,
  `Tests/EndToEndLogicTests/`.

## D64: Diagnostics: the error detail everywhere, a recording log per recording, reports without Terminal (2026-11-19)

- **Status:** in force; point 3 as "Report a problem" below has it.
- **Context:** A CI run of PR #23 showed `screen file writer failed …
  The operation could not be completed` with no code: the screen file
  writer kept only `localizedDescription`, so the cause cannot be
  found. The owner, 2026-11-19: "The error handing pr must be smarter
  about collection unknown and unexpected errors in general so that
  future similar situations will give us something to analyze. Same
  with user reports. And think about how to connect such error details
  from GUI runs without terminal, ideally writing something into the
  results folder"; on the design: "Rewrite log in full on every event?
  Better append. Otherwise agree".
- **Decision:**
  1. **Error detail.** One type (`ErrorDetail`, pure logic in
     `RecorderLogic`) turns any error into its full chain: domain, code
     (a code whose four bytes are printable also as its four-character
     code), description, failure reason, recovery suggestion and every
     underlying error, recursively, 8 levels deep at most. Every place
     that turns an error into text goes through it: events, problems,
     `Error:` lines, alerts and the logs, for screens, audio, settings,
     files and the ready check. The recording manifest's events and
     problems with an `error` gain `errorDetail`, the structured value;
     null (for a problem) or absent (for an event) where there is no
     `error`. A test fails when any source file but the error detail's
     own reads `localizedDescription`.
  2. **Recording log.** `recording.log` in the recording folder, always
     written, in the app and in `msr record`: every event, every
     problem with its full error, and the detail lines that before only
     `--debug` printed (the tracker's actions, the screens as read,
     files started and ended, the clock drift block every 10 s, the
     gaps, the ready check's facts). Append-only: each line is appended,
     never rewritten; after an event's or a problem's line the file is
     synchronized to disk; detail lines wait in memory until the next
     event, problem or Stop, or about 11 s (a check once a second
     against 10 s). Lines as on standard error,
     with the local time and the offset from the start. `--debug` only
     decides whether detail lines also go to standard error; the
     unified log stays as it is. A recording log that cannot be written
     is a problem, told once; the recording goes on. This partially
     reverses D46 ("No log file of our own"): not an app-wide log, but
     one bounded file per recording, next to the files it explains.
  3. **User reports without Terminal.** When a recording ends with
     `result` `problems`, the status window shows **Report a problem**:
     it opens a new GitHub issue with the app version, the result and
     the problem lines with their error chains filled in, cut to a safe
     URL length, and reveals `recording.json` and `recording.log` in
     Finder for the person to attach. Nothing is sent automatically.
     The crash report dialog, the status window's problem text and the
     README name these two files instead of the `log show` command; the
     README keeps the command for a crash outside a recording.
- **Details settled while building (2026-11-19, for review):** the
  recorder's own errors have the domain `MultiScreenRecorder`, or their
  Swift type's (`RecorderCore.ScreenFileWriterError`), and their one
  line leaves the domain and code out; a wrapping error (`cannot write
  <file>`) keeps the system's error as its underlying error; a problem
  made from an event has the event's name as its error detail with the
  event's under it; a write of the recording log that fails drops its
  lines, and the problem clears once a write works again; the periodic
  write of detail lines is synchronized too.
- **Rulings from the review (2026-11-19, the architect):** the term is
  **detail line** (`detail <category>:` in the recording log and on
  standard error; `--debug` keeps its name and also prints them on
  standard error). Capture threads only add lines; the write and its
  `fsync` run under a lock of their own. At Stop the recording log's last
  line (`finalizing the recording manifest`) is written, synchronized
  and closed before the manifest is finalized; a failure there is a
  problem in the final manifest, `result` `problems`, exit 3. Nothing is
  added to a finalized manifest: a later problem goes to standard error
  and the unified log only. A chain cut at the depth limit is marked
  `"truncated": true`; line breaks in an error's text become `⏎`; an
  older manifest's event `error` is kept when read. The recorder's own
  error types interpolated into texts (`DeviceReadError` in the ready
  check, "What will be recorded" and the detail lines) go through the
  error detail too; the ready check facts' strings are the error
  detail's text already.
- **The starting situation (2026-11-19, the owner):** "Error reporting
  as you suggest via the same GH issue template, I hope the log
  contains enough context to figure out what happened". Point 3 becomes
  its own step, through the problem report form. The recording log
  starts, before the first event, with detail lines of the starting
  situation: the app's version, macOS's version and build and the Mac's
  model identifier, the effective settings as `msr settings` prints
  them, "What will be recorded" as `msr record` prints it, and the ready
  check's facts and result; nothing that names the person, the host or
  a serial number. The architect's review: the block is synchronized to
  disk before the recording starts, and goes to the recording log only,
  also with `--debug`.
- **Report a problem (2026-11-19, the owner):** "24 needs to include
  the error reporting via GH issue template too", with the design
  signed off as text; it replaces point 3's status window button, as
  the status window closes and the app quits at Stop. At Stop, in the
  app and in `msr record`, the state file remembers the last
  recording's folder and how it ended (`problems` exactly when
  `msr record` exits 3: the manifest's `result` is `problems` or the
  final manifest could not be written). On the app's next start, after
  the crash report offer, a notice "The last recording had problems"
  offers **Report a problem** and **Dismiss**, once per recording
  (marked in the state file before it shows) and not if the recording
  folder is gone. Report a problem opens a new issue with the existing
  form `problem-report.yml`, its `version` and `what-happened` fields
  filled: the summary's error and problem lines from the recording's
  `recording.json`, the last first, as many as keep the link within
  8000 characters, saying how many more there are; it shows that
  recording's `recording.json` and `recording.log` in Finder. The form
  gains an optional field `recording-log`. `msr record` whose summary
  says it exits 3 ends that summary, also with `--quiet`, with
  `Report it: <the same link>` and `Attach: <recording folder>/recording.log and recording.json`.
  The crash report and the problem report build their links in one
  place (`IssueFormLink`).
- **Consequences:** a recording folder holds one more file, about
  0.4 MB per hour (measured: 6.8 kB for 1 minute of 2 screens and 5
  audio sources). The state file is written at every Stop; one that
  cannot be written leaves the recording unremembered (an `Error:` line
  in `msr record`, an alert after the person's Stop in the app). The
  link's length limit is GitHub's, about 8 kB [ASSUMED], not measured.
- **Evidence:** [design/recorder.md](design/recorder.md), "Output on
  disk" and "Logging"; `ErrorDetailTests`, `ErrorDetailSourceTests`,
  `RecordingLogTests`, `WriterErrorTests`, `RecordingManifestTests`,
  `ProblemsToldTests`, `StatusTextTests`, `ProblemReportTests`,
  `ProblemReportActionTests`, `AppStateTests`, `StateFileTests`.

## D65: Standard error tells a failure once and counts its repeats (2026-11-19)

- **Status:** in force.
- **Context:** The owner's run on 2026-11-19: with the recording folder
  made read-only, a microphone was replugged. Its audio file writer then
  failed again about every 10 s, and each try printed the full error on
  standard error; the first failure was printed twice, as the problem
  "The audio file of Razer Seiren V3 Mini failed: cannot start writing
  …" and as the event line "15:35:31 +90.7s audio file writer failed:
  Razer Seiren V3 Mini (…)". The owner: "repeat problems should be
  handled smartly", signing off the design below.
- **Decision:**
  1. A repeat is the same failure event (`isFailure`) of the same
     subject with the same chain of error domains and codes; the
     message text does not count, as it holds the changing file name.
     This holds for every failure event.
  2. On standard error the first failure prints as before; repeats are
     counted, not printed. The subject's next event that is no repeat
     (it recovered, or failed differently), or Stop, first prints one
     line in the event line's format: `<event> repeated N times since
     HH:MM:SS: <subject>`; with N = 0 nothing more.
  3. A failure that is both an event and a problem prints once, as its
     event line with the error; a problem that is no event prints as
     before. With `--quiet` too: it prints the failure event lines and
     the counts in place of those problems.
  4. Unchanged: `recording.log`, the unified log and `recording.json`
     keep every event; the status line, the status window and the
     summary count as before.
  5. An event says what happened (the architect's review, 2026-11-19):
     `system audio started` is told once the system audio's file has
     started, at the file's start, not at each restart attempt; an
     attempt that fails tells only its failure, which then counts as a
     repeat. Audio inputs tell no start event at a restart.
- **Consequences:** a lasting failure of a source prints its first
  failure and one count line. A problem told by its event includes a
  screen file's or an audio file's end that a failure event tells.
- **Evidence:** [design/recorder.md](design/recorder.md), "Logging";
  `RepeatedFailuresTests`, `RecordOutputTests`, `CaptureEndReportsTests`,
  `AudioCaptureTests`, `AudioTrackerTests`.

## D66: A failed file ends where it really ends; the capture's frames and writer are logged (2026-11-19)

- **Status:** in force.
  Point 3's "expected to fail on the runner" and the context's cause
  are corrected by D67.
- **Context:** The end-to-end scenario `virtual-screen` of PR #23 fails
  on the hosted macOS runner in about 2 of 7 runs: about 0.25 s after a
  new virtual screen's mode switch (1280×720 to 1600×900) the screen
  file writer fails with `AVFoundationErrorDomain -11800` from `OSStatus
  -19092`. The file keeps its first 2 s fragment and decodes, but
  `recording.json` says it ends at 6.933 s while its content ends at
  5.667 s; the owner's Mac shows 0 failures in 10 runs. The owner:
  "PR23 must achieve good quality. Keep working on it and grinding
  away", wanting it root-caused, not retried away. This round collects
  evidence and fixes the one lie; it changes no capture behaviour.
- **Decision:**
  1. When a screen file's or an audio file's writer fails, the file's
     end in `recording.json` is what the file holds: after the file is
     closed its duration is read (`AVURLAsset`, loaded asynchronously)
     and the end is the start plus that. A problem says how many
     seconds were lost, from the real end to the failure's time. A file
     that cannot be read ends at its start, and the problem says so.
  2. The recording log gets detail lines of category `capture`: each
     screen capture's frame facts (size, pixel format, colour
     attachments, ICC profile, content rect, scale factor, the screen
     check's verdict) at the first frame and at each change; per screen
     file the video settings, the HEVC encoders VideoToolbox lists and
     each change of the video input's readiness; and, when a writer
     fails, what each of its inputs took, which append returned false
     first and the last buffer's IOSurface ID and whether it was a
     repeat.
  3. A failed end-to-end scenario saves the system log of its time
     (`logs/system.log`), the review artifact keeps every scenario's
     `msr.err`, and a stress scenario, `virtual-screen-stress`, makes
     the mode switch happen ten times; it is expected to fail on the
     runner until the cause is found and fixed.
- **Consequences:** a failed file's manifest entry is truthful; no
  capture behaviour changed. The cause stays open: whether a
  post-switch frame of the new size reaches a writer set to the old one
  is logged, not yet fixed.
- **Evidence:** [design/recorder.md](design/recorder.md), "Logging" and
  "A failed file's end"; [design/end-to-end-tests.md](design/end-to-end-tests.md);
  `FailedFileEndTests`, `FailedFileEndsTests`, `FrameFactsTests`,
  `ScreenFileWriterTests`, `SystemLogTests`, `ScenarioTests`.

## D67: The end-to-end tests are a manual step in a tart VM, not a pipeline job (2026-11-19)

- **Status:** in force; supersedes D63's pipeline job (point 1) and its
  artifact upload (point 7), and corrects D66.
- **Context:** The end-to-end scenario `virtual-screen` failed on
  GitHub's hosted macOS runner in about 2 of 9 runs: at a virtual
  screen's mode switch the runner's video encoder stalled at +6.6 to
  +7.0 s into the recording, in both screen files at once, and the
  screen file writer failed inside the stall with `-11800` from
  `-19092`. It did not happen in 18 runs on the owner's Mac and in a
  tart VM (0 failures). Hosted macOS arm64 runners are also often
  unavailable. The owner (2026-11-19): "We'll leave e2e a manual step
  that uses the VM and another script for setup. You'll run e2e
  manually when needed and mark in the pr that it succeeded. Kiss".
- **Decision:**
  1. The job `end-to-end-test` is removed from `.github/workflows/ci.yml`;
     `snapshot-release` and `release` need only `test-and-build`.
  2. `scripts/end-to-end-setup` builds the tart VM `msr-end-to-end`
     (Cirrus Labs' `macos-tahoe-vanilla`, SIP disabled through Recovery
     by Packer, the TCC rows as actions/runner-images writes them,
     Python 3.15, ffmpeg, ffprobe and BlackHole 2ch); re-running rebuilds
     it. It needs `tart` and `packer` on the `PATH` and installs
     neither. Its helper files are in `scripts/end-to-end-vm/`.
  3. `scripts/ci-install-end-to-end-tools` is now
     `scripts/install-end-to-end-tools`, takes the folder for ffmpeg and
     ffprobe as its argument, keeps its SHA-256 checks and runs inside
     the VM.
  4. `scripts/end-to-end-test --scratch-folder <folder>` is the one way
     to run the tests: it builds on the Mac, runs the driver in a
     throwaway clone of the VM, copies the scratch folder back, deletes
     the clone also on failure and exits with the driver's status; the
     driver's other arguments pass through. `restore` and `state` are no
     longer reached through it: a run changes only the clone (the
     driver's own messages name `msr-end-to-end restore --scratch-folder
     <folder>`, to run in the VM).
  5. Before a PR that touches the recorder or the end-to-end driver is
     marked ready, the architect runs the tests on the PR's head and
     records the commit and the result in the PR description
     (`AGENTS.md`). The unit tests of the driver's logic stay in
     `scripts/test`.
  6. Correction of D66: the stress scenario `virtual-screen-stress` was
     "expected to fail on the runner" but passed there, and no frame of
     the new size ever reached the old file; the failure is the
     encoder's stall, not a writer fed a wrong frame. The cause in the
     runner's encoder stays unfixed; it is not a recorder fault shown by
     these tests.
  7. The VM's TCC rows are not narrowed: Screen & System Audio Recording,
     Microphone and Accessibility go to bash, sshd-keygen-wrapper, the
     app's `msr`, the driver and the app's bundle id, and Automation
     from each of those to System Events, Finder and the app; in a
     SIP-disabled throwaway VM narrowing buys no security and would cost
     an image rebuild (the architect's decision).
  8. SSH to the VM uses the image's published default login for every
     login (`scripts/end-to-end-vm/askpass`), no key. The owner: "Default
     creds are no secret, obviously".
  9. Follow-ups of the same day, the owner: "we need full export of
     results, screenshots and desktop video from the e2e runs": every
     scenario's whole folder (recordings, `recording.json`,
     `recording.log`, `logs/`) stays in the scratch folder and is copied
     back, passed or failed; the start window, the status window (a PNG and a
     5 s video before Stop) and a Finder window of the recording folder
     are taken in light and, when `scripts/end-to-end-test` tells the
     driver it runs in the throwaway VM (`--throwaway-vm`), in dark; a run
     without the flag takes the start window in light only;
     and "Document manual steps to find, interact with, and stop the VM
     in case it is lost" ("When a VM is left behind").
  10. A click spacing failure of the `tone` scenario is pardoned only
     when the recording holds a hole (a quiet run at sample resolution)
     that starts within 0.1 s of a playback break the player measured,
     each hole with a break of its own (so pardons never exceed the
     break count, counted per played track: the tracks of the loopback
     device's file record the same playback, each showing the same holes), and the clicks on either side are a whole number of
     seconds apart within 1 ms; each pardon is reported in `run.log`.
     This replaces D63's "a named break is still a failure". The case:
     run 4 of the architect's VM runs at 3c8fe02 failed `tone` because
     the test's own player ran late (an overload at 4.643 s), the
     loopback device carried 32 ms of zeros from 4.641 s and the
     recorder recorded exactly that, the clicks on either side exactly
     2.000 s apart. The owner, on reconsidering earlier rulings: "we
     need to take a step towards quality and own the trade off, be less
     literal about previous rulings ... New learnings mean we
     reconsider, adapt and improve". The failed scenario's system log
     also covers `coreaudiod`.
- **Consequences:** the pipeline no longer gates the recorder's capture
  behaviour: a person runs the tests, and the PR description says
  whether they passed. The pipeline is faster and no longer depends on
  a macOS runner's encoder. The VM takes 27 GB of the owner's disk and
  3.5 minutes to build; a run takes about 2 minutes and nothing records
  on the Mac itself. The driver's GitHub job summary and annotations
  (`GitHubOutput`, `GitHubReport`) are removed, as nothing would use
  them.
- **Evidence:** [design/end-to-end-tests.md](design/end-to-end-tests.md),
  "Running them" and "Why the VM"; [design/delivery.md](design/delivery.md);
  `scripts/end-to-end-setup`, `scripts/end-to-end-test`,
  `scripts/install-end-to-end-tools`, `scripts/end-to-end-vm/`;
  the setup and a full pass of the 7 scenarios in the VM on
  2026-11-19.

## D68: A DaVinci Resolve timeline file in every recording folder (2026-11-20)

- **Status:** in force
- **Context:** The owner, 2026-11-19: "a timeline where all clips are already loaded and aligned by time code … goal is to make editing in resolve super easy"; "otio sounds great, go ahead with that". After two test imports and a reference timeline exported from Resolve 21.2, the owner, 2026-11-20: "I'd expect only one OTIO file in a recording folder so that we can be free with the naming and should make it work well and look good"; "Use only ASCII7 characters. I'd say we only use relative filenames"; "no script, setting timeline resolution manually is also fine"; "perfect, turn this into a quick PR".
- **Decision:** At Stop, and with `msr timeline <folder>`, a derived OpenTimelineIO file is written into the recording folder, named after the folder with its dots as dashes (Resolve cuts a timeline's name at the file name's first dot), with relative media links, in the form Resolve itself exports: a video track per screen, a mono track per audio input channel with an input's channels as a linked group, a stereo track for the system audio, a marker per event, and a first marker that says the resolution to set by hand, since Resolve's OTIO reader takes no resolution (the architect's reading of Resolve 21.2's export and its program file).
- **Consequences:** The format follows Resolve's private `Resolve_OTIO` metadata, which a Resolve update may change; the golden-file test pins what we write, and a new Resolve version needs one test import.
- **Evidence:** PR #25; [design/recorder.md](design/recorder.md), "Output on disk"; backlog item 23.

## D69: Audio level meters, input volume and no audio (2026-11-19)

- **Status:** in force
- **Context:** The owner, 2026-11-18, as the first step towards AGC: each audio input's level shown live, and a slider that sets its gain; "OK to defer the audio zeros to the meters feature, good idea". The owner signed off the design as text on 2026-11-19, "Yes to meters design", with "No slider conveys a clear message while grey means forbidden", "10s silence is better as trigger" and "Only zero is bad UI, better say no audio".
- **Decision:** The status window, the app's and `msr record`'s, shows a level meter per audio source: each incoming buffer's sample peak in dBFS on −60 to 0, a peak hold of 1.5 s, red from −1 dBFS, drawn 10 times a second only while the window is open. An audio input whose input volume (macOS's word; "gain" is the guide mix's) Core Audio lets set gets a slider that sets the device's own volume through `kAudioHardwareServiceDeviceProperty_VirtualMainVolume`, and none otherwise; every change, from the slider, a knob or another app, held still for 0.5 s, is the event `audio input volume changed` (`from`, `to`, 0 to 1), each audio input's file records `inputVolume` at its start, and Stop does not reset it. After 10 s of exact zeros an audio input has no audio: its file ends, the window says `no audio`, `no audio started` and `no audio stopped` go into the manifest, and its sound starts a new file with nothing of it cut; an input with no audio from the start gets no file; the system audio is excluded; it is no problem. Supersedes backlog item 11's "tell it as a problem after 2 s". Where the signed-off text left the detail open, signed off by the owner on 2026-11-22 ("Yes to 1-4"): the volume is also read every 0.25 s, as whether a knob reaches Core Audio's listener is unverified; a set or a listener Core Audio refuses is a problem; an audio input's file starts at its first non-zero sample, at the start and after any file end; the whole bar turns red from −1 dBFS. A file ends where the 10 s are reached and the next starts two ticks of zeros before the sound (the architect's reading of "nothing of it cut").
- **Consequences:** The slider changes the input's volume for every app on the Mac; AGC (backlog item 8) is to move the same control. A file no longer marks a silent stretch of 10 s or more: the events and the gap between files do.
- **Evidence:** PR #26; [design/recorder.md](design/recorder.md), "Audio" and "Status window"; backlog items 11 and 21.

## D70: The crash dialog offers only the app's own reports; homepage screenshots from the end-to-end run (2026-11-22)

- **Status:** superseded in part by D72 (how the screenshots get onto the homepage)
- **Context:** The app offered every `msr-*.ips` crash report, also those a test's stand-in program had written. Signed off by the owner as text, 2026-11-22: "the app offers a crash report only if the report's `procPath` is inside a bundle named `Multi Screen Recorder.app`; every other `msr-*.ips` (test runs, a stray `msr`, `msr` run from `build/`) is skipped silently". For the homepage's collage, the owner, 2026-11-22: "Yes, as proposed" to: the driver's window captures without the shadow (`screencapture -o`), more screens connected and one disconnected and back before the status window's capture, each window brought to the front before its capture, and a script that copies the three light captures over the homepage's screenshots.
- **Decision:** A crash report is offered only if its `procPath` lies inside a folder named `Multi Screen Recorder.app`; a report that cannot be read or names no `procPath` is skipped silently too, with no alert (the owner, 2026-11-22: "Skip silently"). The end-to-end run captures the windows active and shadowless (the review files too, one set of files), with two more virtual screens of which one comes back, and `scripts/update-homepage-screenshots <scratch folder>` copies `review/app/app-start-window-light.png`, `app-status-window-light.png` and `app-finder-window-light.png` over `homepage/assets/images/app-window.png`, `status-window.png` and `recording-folder.png`; this replaces the manual steps in `homepage/README.md`. Out: an animated status window, replacing the video's title bar, a dark collage, more audio devices than the VM has.
- **Consequences:** An `msr` built into any bundle of that name, `build/` included, still counts as the app's. The homepage shows the VM's screens and devices and the dev version the run built; the PNG diff is the review.
- **Evidence:** backlog items 19 and 32; [design/recorder.md](design/recorder.md), "Crash report offer"; [design/end-to-end-tests.md](design/end-to-end-tests.md), "Artifacts for review"; [homepage/README.md](../homepage/README.md).

## D71: Free space is the volume's plain available capacity (2026-11-22)

- **Status:** in force
- **Context:** The volume's free space "for important usage" read 0 bytes on the hosted runner, and, measured on the owner's Mac, for every folder off the boot volume (a disk image, the system volume mounted a second time), while the plain available capacity gave the real figure. The owner, 2026-11-22: "Plain reading".
- **Decision:** The ready check, the low disk warning and the status line read the volume's plain available capacity (`volumeAvailableCapacity`); the important-usage reading is no longer used. Why: it gives the real figure on every volume, where the other refuses to record on any volume but the boot volume.
- **Consequences:** Space macOS could free by purging (caches, local snapshots) is not counted, so the figure can be lower than what macOS would make room for.
- **Evidence:** PR #26; `Tests/RecorderCoreTests/OutputFolderProbeTests.swift`; backlog item 33.

## D72: Homepage screenshots come from the published build, as a homepage-only follow-up (2026-11-22)

- **Status:** in force
- **Context:** D70 had a feature PR commit the screenshots of its own dev build. The owner, 2026-11-22: "Why can't we use the screenshots from the release build and pass then as artifact into the homepage builder? That way release version and homepage would be a perfect match"; "the pr preview homepage would show the matching pr screenshots too"; "updating screenshots is a job for my mac and that means that we can automate it as simple homepage-only update to follow up on a feature PR, that skips creating a new application release"; signed off as text, "Yes, in PR #26".
- **Decision:** `scripts/end-to-end-test --release` or `--snapshot <n>` runs the published app (downloaded by `scripts/install-app`) in the VM, the driver still built on the Mac. `scripts/update-homepage-screenshots --release` runs it in a temporary worktree of `origin/main`, commits the three light captures without the skip-ci marker onto a new branch `homepage-screenshots-v<version>`, pushes it and opens a draft PR; `--snapshot <n>` pushes them onto PR n's head branch, once PR n's snapshot release is of that head. Feature PRs no longer commit the homepage's PNGs. Replaces D70's copy into the feature PR. A homepage-only PR still makes a snapshot release, removed when it closes, and a screenshot commit on a feature PR rebuilds its snapshot, so its pictures show the build one commit before: the owner deferred the rule against it, "Defer it" (2026-11-22), as on `main` it is the workflow's `paths-ignore`, which compares a whole PR, and a robust one is a script comparing against the snapshot's commit (backlog, "Deliberately deferred"). The certificate-signed app needed no new VM permissions (a passing `--release` run, 2026-11-22).
- **Consequences:** The homepage's screenshots trail a release by one homepage-only PR, merged by a human; the driver must be of the app's commit, which the worktree at the target commit gives. `--release` takes the latest release and does not check that it is `origin/main`'s build: if a release job failed or is still running, the screenshots show the previous app, and the PNG diff on the screenshots PR is where that shows.
- **Evidence:** PR #26; [design/end-to-end-tests.md](design/end-to-end-tests.md), "Running them"; [design/delivery.md](design/delivery.md); [homepage/README.md](../homepage/README.md).

## D73: The end-to-end driver's virtual screens carry realistic names and are recognised by vendor and product ID (2026-11-22)

- **Status:** in force
- **Context:** The virtual screens were named "MSR Test <serial number>", which shows on the homepage's screenshots, and the driver and `ManifestCheck` took the name prefix for the screens' identity. Signed off by the owner as text, 2026-11-22; asked whether each screen carries its own name and whether the driver recognises its screens by vendor and product ID, the owner: "yes to both".
- **Decision:** Each `VirtualScreenSpec` carries its name, display text only: "Desk Monitor" (1600x900) and "Portable Monitor" (1280x720). The driver recognises its screens by the vendor and product ID it sets (`0x4D53`, `0x5254`), never by name; `ManifestCheck` matches the recorder's screen names against the names of the screens the scenario connects. Replaces the name prefix "MSR Test".
- **Consequences:** A screen's name is not unique (the scenarios' screen and one of the status window's share "Portable Monitor"); screens are told apart by UUID and serial number. "Apple Virtual" (the VM's own display) and the audio devices' names stay.
- **Evidence:** [design/end-to-end-tests.md](design/end-to-end-tests.md), "Virtual screens use a small fixed set of identities"; `Tests/EndToEndLogicTests`; backlog item 37.

## D74: Cameras are recorded, each in its own camera file made as a screen file (2026-11-22)

- **Status:** in force
- **Context:** D1 left camera capture out of scope. The owner, 2026-11-16: "we'll have to add a feature to record cameras, same slider: none, default, all, all + virtual"; 2026-11-18, each camera in "its largest format that still delivers the wanted frame rate"; 2026-11-22: "I'd record all real cameras by default", on the permission "I don't think we have users so we go for the 'record everything'", and on audio "I agree with identical guide tracks on every video". Later on 2026-11-22, on the format: "I'd not take 16:9 for granted but rather see what the camera offers, maybe there is a 9:16 camera, or 3:2? And yes, we do match the camera to the recording resolution, same like screens"; on no camera at the recording resolution None: "I'm OK with that approach"; on Continuity Camera and Desk View counting as virtual: "iphone etc. camera: yes"; on a denied Camera permission: "if a single camera can be denied and others work, then yes record and show in status". On 2026-11-23, after two runs on the owner's Mac: at Native a BRIO (USB 3) opened 4096×2160 and a DJI Osmo Pocket (USB 2, on the same dock controller as the USB microphone and the keyboard) 3840×2160, the system log showed about 1100 USB errors, the BRIO stalled and the microphone's file was padded with zeros; at 1080p (1920×1080 and 1080×1920) no USB error, result ok, no stall, no late frame. The owner: "quality and reliability trumps all"; on a camera another app uses: "can we see if we have the camera for ourselves? So that we can try optimized settings and accept another app taking control?" Also on 2026-11-23, on the owner's Mac with Google Meet in Chrome holding the BRIO: [KNOWN] AVFoundation's `isInUseByAnotherApplication` was false for it on macOS 26, while Core Media I/O's `kCMIODevicePropertyDeviceIsRunningSomewhere`, read for the device whose `kCMIODevicePropertyDeviceUID` is the camera's unique ID, was 1; our recording changed Meet's frame duration range from 1/30 s to 1/24 s to 1/30 s to 1/30 s. [ASSUMED] The Core Media I/O property reflects any process using the camera, as it is the device's own state rather than one app's view; not verified with an app other than Chrome.
- **Decision:** (Rulings of 2026-11-22 and 2026-11-23.) A setting `cameraMode` (`--camera-mode`, a slider): None, Default camera, All real (`real`, auto mode's and the default), All (`all-cameras`, virtual cameras too). Each recorded camera gets a camera file made exactly as a screen file: the same writer and 30 fps tick grid on the shared clock, HEVC, timecode, the same two guide tracks, no camera microphone track. Its format, the architect's reading of "same like screens": each format reaching 30 fps, of any aspect ratio, records its size fitted into the camera's box as a screen's (never enlarged, a portrait one against the box turned upright); the format with the largest recorded size, and of equal ones the smallest, the least to decode, then the one turned as the camera's active format (portrait, landscape or square), as the camera's own orientation tells which picture it means (the Osmo in its 9:16 mode runs in 1080×1920 and also lists a pillarboxed 1920×1080; the FaceTime HD Camera runs in 1920×1080 and also lists 1080×1920, which "narrower first" recorded on 2026-11-23), then landscape, then the narrower: the architect's decision of 2026-11-23. The camera's box is the recording resolution's limited to 1920×1080 (`RecorderValues.cameraLargestSize`) while the setting `limitCameras` is on, its default (`--limit-cameras on|off`, the window's checkbox "Cameras at most 1080p" under the Camera mode slider, its own switch as the system audio, not set by Auto); off, the recording resolution's box alone. With it, at Native, 4K and 1440p a camera records at most 1920×1080 or 1080×1920; the USB evidence above is why it is on by default. The owner, 2026-11-23: "for the webcam resolution clamp I'd like a toggle". A camera another app uses when the cameras are read before its start keeps the format it runs in, no format or frame duration set, fitted into the camera's box; "another app uses it" is Core Media I/O's running-somewhere property, as AVFoundation's `isInUseByAnotherApplication` misses a browser (the architect's decision of 2026-11-23 on the evidence above). Once the recorder's own opening of a camera has finished setting it up, any change of its active format the recorder did not make is another app taking it over, the recorder's own settings never counting (the architect's decision of 2026-11-23); when such a change gives another recorded frame size, the camera file ends and a new one starts at it in the format the camera then runs in, with the event `camera frame size changed` after the settle time, as a screen's (D30), and the format is never set back. A camera's stall makes the result `problems`: it loses picture (D47). A camera file's tick waits for late frames; a camera that pauses is stalled, its file going on, and one that delivers no frames is a failing stream, restarted with the back-off (limits below); a suspended camera is not recorded. Labels `Camera <n> - <device name>`; cameras come and go as screens, with their own events, in `recording.json`, the timeline file and the status window. The Camera permission is asked only when the camera mode records a connected camera, at the ready check or when one appears; denied, the recording records no camera and goes on: the ready check's item passes and says so, "What will be recorded" and the status window show each camera the mode would record as "no Camera permission", and the problem is told once. The architect's reading of the owner's words: macOS grants the Camera permission per app, so it is all cameras or none, and the rest records. Replaces D1's "camera capture" out of scope. The recording resolution None records no camera either. An iPhone camera (a Continuity Camera or Desk View, or a camera on Continuity Capture) is recorded only under All, as a virtual one. The architect's reading, decided while building, for the owner to confirm: a camera is virtual unless AVFoundation lists it as built in, Continuity Camera or Desk View or by a built-in, USB, FireWire, PCI, Thunderbolt or Continuity Capture transport; a camera with no format reaching 30 fps records its fastest; the default camera is `AVCaptureDevice.default(for: .video)`, and a virtual default camera is not recorded under Default camera; the event `default camera changed` only under Default camera; per frame size the variant with the lowest rate still reaching 30 fps (`CameraFormat.preferred`), of sizes with the same pixel count the narrower first in the list, and of a camera's formats of that size and rate the first that macOS does not deliver as MJPEG, else the first: a deterministic pick among the pixel formats macOS delivers (420v, yuvs, 2vuy and the like), not a choice of the encoding on the cable, which is the driver's and not visible (the Osmo cannot send 1080×1920 2vuy at 30 fps over USB 2; its driver decodes MJPEG); the frame duration 1/30 s where a range of the format allows it, otherwise the range's bound closest to 30 fps as the format lists it. Also the architect's reading, on the evidence of a two-camera run on the owner's Mac on 2026-11-22 (a Logitech BRIO and a DJI Osmo Pocket, a camera viewer app also holding the BRIO): a camera file's tick is decided once a frame captured after it has arrived, or 0.5 s after its time, whichever is first (a screen's at its time), as 222 BRIO frames arrived 101 ms to 1492 ms after their capture on the overloaded USB bus and were placed by their arrival; a frame later than that is placed late and counted in a detail line. No frame for 2 s is a stall (`camera stalled`, `camera stall ended` with its length), told once per stall, the capture going on, as the BRIO's 2.95 s USB stall recovered by itself, while ending and restarting the capture split the file and left a 1.17 s hole; the capture ends only on AVFoundation's runtime error, a disconnect, no first frame within 5 s (10 s for an iPhone camera) or no frame for 10 s. The 1920×1080 limit is the architect's reading of "quality and reliability trumps all": preventive, set before the start, not adaptive; stepping a camera down while recording when the bus is overloaded is deferred.
- **Consequences:** A camera costs about as much disk and encoder as a screen of its frame size, a format that needs decoding (MJPEG) costs a decode on top, and every camera of a Mac is recorded by default, so every recorded camera's light turns on at every recording. H.264 pass-through of a camera's own stream is deferred: every format is decoded and encoded again. Capture from a real camera is not covered by any test: the end-to-end VM has no camera. No camera is recorded above 1920×1080, also when the camera and the bus could carry more. A crash loses up to 0.5 s more of a camera file than of a screen file, the ticks waiting for late frames.
- **Amended in review (2026-11-23):** "another app uses it" is read only while no capture of the recorder's own is the camera's, from its start until its capture-ended report, which comes once its file is finalized, after `stopRunning` returned, as Core Media I/O's running-somewhere counts the recorder's own session; then the cameras are read again, as a reading meanwhile was not taken: for a capture the recorder stopped, after its file ended; for one that ended by itself, in its stream's end (`streamEnded`); [ASSUMED] Core Media I/O is current by then (see D76).
- **Evidence:** [design/recorder.md](design/recorder.md), "Cameras"; `Sources/RecorderLogic/CameraTracker.swift`, `Sources/RecorderCore/CameraCapture.swift`; backlog item 12.

## D75: The guide mix's soft limiter approaches −6 dBFS, not full scale (2026-11-23)

- **Status:** in force. Amends D52's limiter, whose curve went from a
  knee at 0.5 towards ±1.
- **Context:** In a camera test recording on the owner's Mac on
  2026-11-23, a loud thump decoded from a guide track's AAC at 1.14 to
  1.19 although the mix before the encoder stayed within ±1: AAC
  overshoots a signal near full scale.
- **Decision:** The architect's decision: the limiter keeps D52's 6 dB
  between knee and ceiling, with its knee at 10^(−12/20) ≈ 0.251
  (−12 dBFS, `GuideTrackMix.limiterKnee`), approaching ±10^(−6/20) ≈
  0.501 (−6 dBFS, `GuideTrackMix.limiterCeiling`) instead of ±1:
  `0.251 + 0.250 · tanh((|x| − 0.251) / 0.250)` with its sign. (First
  a ceiling of −1 dBFS, then −2 dBFS with the knee at 0.5, both lowered
  in review.) An analyst found that the AAC encoder (64 kbit/s, a
  cutoff near 16.5 kHz) overshoots the limiter by up to 1.6×, depending
  on the material, and that lowering the ceiling from 0 to −2 dBFS cut
  the decoded peak by only about 0.7 dB. In a simulation on the
  2026-11-23 recording, −6/−12 dBFS decoded to at most about 0.78,
  roughly 2 dB below full scale.
- **Consequences:** The curve takes nothing off below −12 dBFS, about
  1.1 dB at −6 dBFS, about 4 dB at −2 dBFS input and 6 dB at full scale, so speech
  peaks on the "Audio inputs" guide track are now shaped by the curve
  (corrected in review: an earlier "about 1.6 dB quieter" did not hold
  for the curve). The decoded peak is not
  bounded: it depends on the material, and the margin seen is a
  simulation's, to be checked at the next real test. A true-peak
  limiter (a low-pass and lookahead before the limiter) is deferred.
  The audio files and the "System audio" guide, still clamped at ±1,
  are unchanged.
- **Evidence:** [design/recorder.md](design/recorder.md), "Guide
  tracks"; `Sources/RecorderLogic/GuideTrackMix.swift`.

## D76: A camera whose picture is boxed in the other orientation is turned to it (2026-11-23)

- **Status:** in force. Amends D74's choice of a camera's format.
- **Context:** On the owner's Mac on 2026-11-23 a DJI Osmo Pocket, which
  offers 1920×1080 and 1080×1920, delivered in the orientation it was
  not set to its picture between pure black bars, and opened in the
  format a host last set (it persisted across a replug), not in its own
  mode: the recording held a portrait picture pillarboxed in 1920×1080,
  and after the owner switched it to landscape while unplugged, a
  landscape picture letterboxed in 1080×1920. The owner: "I guess there
  are only few cameras like the osmo, it would be nice if we could
  smartly handle that".
- **Decision:** The architect's design, signed off by the owner: only
  for a camera that offers a format of the same size in both
  orientations, both at 30 fps, and whose format the recorder sets (a
  camera another app uses keeps its format, D74). At a capture's start
  its first frames are checked before its file starts; a picture
  between pure black bars whose aspect ratio is the other orientation's
  turns the camera to the format of that orientation before any file
  (the start takes up to about 1 s longer). While recording one frame is
  checked every 5 s; boxed in the other orientation continuously for
  2 s, the file ends and a new one starts in the other orientation after
  the settle time, as a frame size change (D30), with the event `camera
  orientation changed`. Bars must be pure black, the picture box steady
  and its aspect ratio the other orientation's, so a dark room does not
  turn a camera. Decided while building: the luma is sampled at 192
  points along the long side; a bar is within 4 of black; the aspect
  ratio within 5%; at the start 3 frames in a row decide, and 1 s from
  the first frame without that starts the file; while confirming, a
  frame every 0.5 s; a turn at the start has no event; the turned
  orientation holds until the picture shows it boxed again. Fixed in
  review: whether another app uses the camera is taken only from a
  reading while no capture of the recorder's own is the camera's, from
  its start until its capture-ended report, which comes once its file
  is finalized, after `stopRunning` returned, and the cameras are read
  again then (a reading while the tracker's phase was already idle but our
  session still stopping had counted that session; [ASSUMED] Core Media
  I/O is current by then), as Core Media I/O's
  running-somewhere counts the recorder's own capture, which had kept a
  turned camera in its format; a takeover while a turn waits is the
  takeover's change, not a turn, and a boxed picture after a takeover
  is no turn at all (it had left a turn due that never came, so the
  recorder waited for it again and again); the two bars must be equal within a
  sample, and a dark first or last row of the picture does not stop a
  box.
- **Consequences:** Such a camera is recorded in the orientation of its
  picture, without black bars, whichever format a host left it in.
  Checking costs one sampled frame every 5 s per such camera. The camera
  files of that test recording, decoded through the same checks: both Osmo files
  boxed in every sampled frame and turned after 3 frames; the BRIO and
  the FaceTime HD Camera never.
- **Evidence:** [design/recorder.md](design/recorder.md), "Cameras",
  "Orientation"; `Sources/RecorderLogic/CameraOrientation.swift`,
  `Sources/RecorderCore/CameraLuma.swift`.

## D77: Each audio input's delay is measured while recording and the timeline file shifts its audio (2026-11-23)

- **Status:** in force.
- **Context:** In a test recording on the owner's Mac on 2026-11-23, a
  DJI Osmo Pocket's microphone was later than a Razer Seiren's by
  447 ms to 589 ms (cross-correlation, 8 kHz mono, 10 s windows, ±1 s
  search), drifting between two files of the same recording; Core
  Audio's device latency properties reported about 0 to 1.5 ms for
  every microphone. The clock drift correction (D49, D57) follows a
  device's clock, not the delay in its sound path. The owner: "fix the
  audio shift for all audio tracks now".
- **Decision:** The architect's design, signed off by the owner: every
  10 s while recording, each audio input file being written is
  cross-correlated with a reference microphone over the latest 10 s,
  ±1 s, at 8 kHz mono (Accelerate's FFT), off the capture threads, from
  a ring of 12 s per input. The reference is the default microphone if
  recorded, else the first recorded audio input; its delay is taken as
  0; the system audio is neither measured nor the reference. A window
  counts when the peak of |correlation| is at least 12 times its median
  (clear windows measured 13 to 68, unclear ones 5 to 9) and neither
  side is silent; a file's delay is the median of its counted windows,
  none with fewer than 3. It is written as the audio file's
  `measuredDelay` in `recording.json` (null when not measured), shown in
  the status window's Clock drift column ("· 550 ms late"), and the
  timeline file places the file's clip earlier by it, trimming its start
  where it would begin before the timeline. The audio files and the
  guide tracks on the video files stay as recorded. Decided while
  building: the timeline shift is rounded to the nearest frame, as the
  timeline places clips at whole frames at 30 fps. The architect's
  reading after review: a file's lags are kept per reference, and when
  the reference changes its lags against the old one are discarded (it
  starts again); after the medians the delays are normalized so the
  earliest measured input is 0, every delay less min(0, the smallest),
  the reference counting as 0, so a delayed default microphone (an
  Osmo, a Bluetooth microphone) never moves the others later, and the
  reference's own file then gets a `measuredDelay` too. After a second
  review, the architect's decisions: the normalization runs over all of
  the recording's files measured against the current reference, ended
  ones included; a measured value is never overwritten with null,
  except when the reference changes; lags are keyed by the reference's
  file, not its UID, so a reference whose file ends and starts again (a
  reconnect at another latency) discards the old lags. Fixed in
  review: a delayed clip that would overlap its source's previous clip
  leaves out its head instead of being pushed later; measuring ends at
  Stop.
- **Consequences:** An edit opened from the timeline file has every
  measured microphone in sync with the reference to within a frame; a
  file's own sound and its guide tracks still carry the delay. A
  microphone without 3 clear windows (a quiet room, a short file) is
  left as recorded. Measuring costs one FFT cross-correlation of 2^18
  points per audio input every 10 s.
- **Evidence:** [design/recorder.md](design/recorder.md), "Audio
  delay"; `Sources/RecorderLogic/AudioDelay.swift`,
  `Sources/RecorderCore/AudioDelayFeed.swift`.

## D78: Problem lines: red when broken, orange for a hiccup, one line per kind (2026-11-23)

- **Status:** in force.
- **Context:** The status window listed every problem in red for the
  rest of the recording, a camera stall the camera recovered from as
  much as a file that a failure ended. The owner: "red lines should
  turn orange together with the past tense".
- **Decision:** The architect's reading of the owner's words: orange
  only for problems with a real end (a camera stall, the recording log
  or the recording manifest not written, the screens, the audio inputs
  or the free space not read, the Camera permission missing, an input
  volume not set or not followed). The failure kinds (a file ended by
  a failure, a stream that failed, an audio source that failed) stay
  red even when a new file starts: they cost a file split and a gap.
  One word for all, "recovered": a stall reads "<source> stalled 7.4 s
  at 0:53, recovered", a camera's repeats "<source> stalled 3 times,
  12 s in total" (with ", recovered" when none is ongoing), the others
  "<problem> for <n> s at <m:ss>, recovered"; while ongoing, "<source>
  stalled since 0:53" or "<problem> since <m:ss>". The time is when
  the problem began: for a stall, its end minus its length (while
  ongoing, the told time minus the 2 s stall limit); for the others,
  the elapsed time when told. A problem that lasts until the end stays
  red; the recording manifest's `problems`, the result and the exit
  code are unchanged. Decided while building: `<source>` is the
  problem's own name, `Camera <name>`; a problem's error follows its
  line after a colon (`… since 0:12: <error>`), a stall's (always the
  same) is left out; the total of a camera's stalls counts an ongoing
  one up to now; times are `h:mm:ss` from an hour on; lengths have one
  decimal below 10 s as rounded, whole seconds from there and `m:ss`
  from a minute on. Fixed in review: a stall also recovers at its
  capture's end (unplugged, out of the camera mode, Stop), its length
  up to that end.
- **Amended the same day, by the owner's rule, which replaces the
  colours above:** "for me a red line indicates something broken, and
  something that requires a human to go and fix it or to warn that the
  recording is not usable / everything else feels like transient
  problems and should therefore be orange like a warning that there
  were hiccups but in total there is a recording that worked." And:
  "how large can the window grow? Is there scrolling? we need to keep
  UX in mind". The architect's reading: red only while a problem lasts
  and a source is not recorded or saved right now, or a person must
  act (the Camera permission missing; an audio input that cannot be
  recorded; a screen, camera, audio source or audio file failure until
  a new file of that source starts; the recording log or manifest not
  written and the free space not read while ongoing; an audio file
  lost always; the audio inputs' changes not followed). Orange:
  everything once it is over, failures included, stalls, the screens
  or audio inputs read again, and always the Dock icon, an input volume
  not set or not followed and the timeline file not written. A problem
  ongoing at the end keeps its colour by that rule. Every kind merges
  as stalls do, one line per source and kind. The problems area shows
  at most 5 lines, more scroll inside it, red first, then orange, each
  newest first; the line for a report stays below it. Decided while
  building: the screens and the audio inputs not read are red while
  ongoing (the rule names them orange "once read again"); a failed
  audio file's line is per file, as its kind names the file, and ends
  when a new file of its source starts; a merged line carries the
  latest error.
- **Amended after a second review (the architect's reading):** the
  free space not read and the recording log not written are red while
  they last, as a person should look at the disk; the screens or the
  audio inputs not read stay red until the next read works, as a new
  source might go unrecorded. A video file's end reaches the window as
  every other problem: its writer failure as its source's not
  captured, red until a new file of that source starts; a full disk,
  red until there is room; a video file lost in part, always red; its
  guide tracks cut, always orange (the video is intact). A failure of a
  file whose source has a newer file already is over when told, so
  orange at once; failed audio files are matched to their source by
  its UID, not its name. Each kind has its own fixed words, then the
  latest error after a colon, `latest: ` before it when the errors
  differ; a stall or failure whose source went away ends `, then
  disconnected`, orange; lengths are rounded once. Decided while
  building: a stall's line leaves out its error, always the same; a
  lost or cut file names the file (`File <name> incomplete`, `Guide
  tracks of <name> cut`).
- **Amended after a third review (the architect's reading):** "ended"
  is the general word for a problem line that is over, "recovered"
  means only that its source works again, and "then disconnected" is
  the other ending; a stall whose capture ended without recovering and
  without a disconnect (Stop, out of the camera mode, the camera
  suspended, or the capture ended by a failure) ends `, stopped` (the
  word ruled after the fourth review, as "ended" is the general term). Only a source's failure (a
  screen's, a camera's, an audio file's) is over when told because a
  newer file of its source started; a full disk, guide tracks cut and
  a video file lost in part never are. A line only shown (a video
  file's end, which the manifest lists already) never swallows the
  same kind told after it: every tell reaches the recording manifest.
  A screen's or a camera's failure told after its source went away
  ends `, then disconnected` at once. A screen's or a camera's line
  names it with its number, as its files do: `Screen 1 DELL not
  captured`, `Camera 2 BRIO stalled`.
- **Consequences:** The window tells at a glance what is broken (red)
  and what went wrong and passed or never touched the recording
  (orange), and keeps its size with many problems. The Dock
  badge, the status line's count and the lines on standard error stay
  as they were; D79 exempts one kind, an audio input out of the guide
  track, from the Dock bounce, the badge and the count.
- **Evidence:** [design/recorder.md](design/recorder.md), "Status
  window"; `Sources/RecorderLogic/ProblemsTold.swift`.

## D79: Audio inputs out of sync with the others leave the "Audio inputs" guide track (2026-11-23)

- **Status:** in force. Amends D52's guide mix and D77, which left the
  guide tracks unchanged.
- **Context:** With D77 the timeline file places a late microphone
  right, but the "Audio inputs" guide track still sums it as it
  arrives, so a microphone 0.5 s late echoes in every video file's
  guide. The owner, on a test recording: "So no mic sync now? Seems
  like a faulty release" … and, asked whether a late microphone should
  leave the guide: "Yes, it should".
- **Decision:** The architect's design, approved by the owner: an audio
  input whose file's first counted window (clarity at least 12, as
  D77), normalized as D77's delays, is later than
  `RecorderValues.guideTrackSyncLimit`, 0.1 s (*data*), leaves the
  "Audio inputs" mix (`GuideTrackMix.remove(source:)`) for every video
  file alike; its own audio file is unchanged, and `measuredDelay` and
  the timeline file keep D77's median. The first counted window
  decides, so the echo lasts about 10 s instead of 30 s. It is the
  event `audio input left the guide track` in `recording.json` and the
  timeline file's markers, and an orange problem of its own kind.
- **Amended in review (the architect's reading):** which inputs stay is
  the largest group of the files being written whose values lie within
  the limit of each other, on a tie the group with the earliest input;
  a file's value is its first counted window's lag against the
  reference's file, or, once it left or rejoined, the median of its
  counted windows, the reference's own file 0; ended files are
  forgotten. The reference has no exemption: an Osmo as the default
  microphone late after two microphones in sync leaves. A file that
  left rejoins when its median lies within the limit of the staying
  group, and after a rejoin only its median makes it leave again, so
  it does not flap; an input's next file starts in the guide track. A
  leave is written and told only once the capture took the file out.
  The event's field (named `offset` after the second review) is the
  file's distance from the staying group's earliest input. The line reads `Audio <n> <name> 553 ms late, not in the guide
  track; its own audio track is recorded` while the file is out, and
  `Audio <n> <name> was not in the guide track from 0:50 to 1:40 (553
  ms late); its own audio track is recorded` once it rejoins, its file
  ends or it disconnects; always orange, and as by-design handling,
  not a problem a person must act on, it neither bounces the Dock icon
  nor sets the "!" badge nor counts in the status line's problem count;
  it is still in `recording.json`'s `problems` and the window's lines.
  The limit is `guideTrackSyncLimit` (named so after the second review,
  as it holds for early inputs too). A leaving source is cut, not
  faded: `GuideTrackMix.remove` drops its samples not mixed yet, and a
  fade would keep a leaving source in the mix for its last 10 ms, which
  the mix does not support cheaply. Decided while building: the line
  names the input as `Audio <n> <name>`, as screens' and cameras' lines
  do; the problem in `recording.json` has the event's name as its error
  with the offset under it (`audio input left the guide track: 500 ms
  late`); the event's word is "guide track", the glossary's.
- **Amended after a second review (the architect's reading):** a file's
  value is the median of its counted windows once it has 3, a staying
  file's too, and its first counted window's lag before, so a false
  first window near 0 on a late microphone is corrected by its median.
  On a tie the group holding the files that stayed before wins, so a
  newcomer never evicts them (R at 0 and A at 0.09 staying, B at −0.05
  arriving: B leaves); only when no group holds them does the group
  with the earliest input win. Values are compared with the limit with
  a tolerance of half a sample at 8 kHz, so a pair at the limit stays
  together wherever it lies. The event's field is `offset`, the file's
  distance from the staying group's earliest input, negative when
  earlier; the limit is `RecorderValues.guideTrackSyncLimit`. The line
  says `<n> ms late` or `<n> ms early`: `Audio 2 Mic A 400 ms early,
  not in the guide track; its own audio track is recorded`, and in the
  past `… from 0:50 to 1:40 (400 ms early); …`.
- **Amended after a third review (the architect's reading):** the
  tolerance is a quarter of a sample at 8 kHz, not half, as the median
  of an even count moves in half-sample steps: a pair half a sample
  beyond the limit is apart. A file that is out no longer counts among
  the files that stayed when a tie is decided.
- **Consequences:** A microphone out of sync no longer echoes in the
  guide; until its first counted window it still does, and inputs
  within 0.1 s of each other stay in. Planned, not decided: a next
  change raising the limit to about 0.8 s and aligning late
  microphones in the guide instead of removing them, one data value and
  its decision.
- **Evidence:** [design/recorder.md](design/recorder.md), "Guide
  tracks"; `Sources/RecorderLogic/GuideTrackMembership.swift`,
  `Sources/RecorderCore/Recorder.swift` (`leaveTheGuideTrack`).

## D80: The "Audio inputs" guide track places each audio input by its audio delay (2026-11-24)

- **Status:** in force. Amends D77 (`measuredDelay`, when a delay is
  set) and D79 (the limit, when an input joins); D52's mix otherwise.
- **Context:** The owner, 2026-11-23: late microphones "should stay if
  we can compensate for them"; the guide track is "primary artifact for
  easy users ... the quality there matters"; "1s crash lost is totally
  fine, 2-3s would be also totally fine". 2026-11-24: "I think 2s file
  chunks are also totally fine if it helps"; "Maybe better to add mics
  only after synchronizing them? ... nobody can use the garbles audio in
  any case"; on `recording.json`, "we don't care about the past as this
  is not a defined interface (it will be once we settle on a v1)" and
  "msr timeline can ignore the past"; "data design always from the end
  result and not from the process"; after a hiccup, "would be good to
  continue with the same offset as before"; the status "must show so in
  the status, e.g. with a uncolored line indicating active sync ...
  applied". Rec9 (2026-11-23): an Osmo's delay moved from 558 ms to
  about 470 ms within 90 min.
- **Decision:** The architect's design, signed off by the owner as text
  on 2026-11-24 ("keep working"):
  - The guide tracks are mixed `RecorderValues.guideTrackDelay`, now
    1 s (*data*), behind live; the video file's frames are still
    written live, the guide samples carry their own time. Fragments
    stay 2 s.
  - An audio input file's **audio delay** is set at its first counted
    window (D77's clarity), set once more at 3 counted windows to their
    median if that differs by more than one frame (1/30 s), and after
    that changes only when the median of the counted windows of the
    latest 60 s, at least 5 of them, differs from it by more than one
    frame (*data*: 60 s, 5, one frame). Audio delays are normalized as
    D77's, the earliest 0.
  - The "Audio inputs" mix places each input earlier by its audio
    delay less the smallest of those staying in the mix, so the
    earliest staying input is not moved; a change is crossfaded over
    20 ms (*data*). The reference is in the mix from the start; any
    other input joins only once it has an audio delay. D79's groups
    stay, compared by audio delays, its limit
    `guideTrackSyncLimit` now 0.8 s (*data*).
  - A new file of an audio input (the same device in the same
    recording) whose earlier file had an audio delay starts with that
    delay, and in or out of the mix as that file was, until its own
    windows set one by the rules above.
  - `recording.json`: each audio file has `delays`, a list of
    `{at, delay}` (seconds from the file's start, seconds late),
    one entry per change, empty when never set; an entry started from
    an earlier file also names it as `carriedOverFrom`. It replaces
    `measuredDelay`; earlier recordings' files are not read. The
    timeline file places each stretch by its entry, splitting the clip
    at a change; a stretch that would overlap the one before leaves out
    its head, as D77's clips do.
  - The status window's audio input row says `· synced 550 ms late
    (measured)`, `(carried over)` until the file's own windows set or
    confirm it, and `· not in the guide track yet` before; uncoloured.
- **Decided while building (the architect's reading):** an entry's
  `at` is the mix's first sample not mixed yet less the file's start,
  never below 0, so a carried-over entry is at 0; the timeline file
  places a file's stretch before its first entry by that entry; a new
  file of the same reference device keeps every input's audio delay and
  counted windows, while another reference device starts every input
  over ("not in the guide track yet"), the entries written so far kept;
  the normalization spans every file measured against the current
  reference device, ended ones at their last value; the row shows
  nothing for a file out of the guide track (its problem line says so)
  or for the reference while it is the earliest; how much earlier an
  input is placed is "placed earlier by" (`earlierBy`), as "placement"
  is an audio file's place on the tick grid.
- **Amended after review (2026-11-24):** the review found that
  normalizing each entry as D77's makes every file's delay change when
  a new earliest input appears, splitting every clip in the timeline
  file. The owner, asked which data design: "I'm not sure I fully
  grasp the impact ... What works better with Resolve in the end? ...
  I really don't know"; the architect's decision, after explaining
  that it decides how often a clip is cut in Resolve: a `delays`
  entry is the file's delay against the recording's **anchor**, the
  first reference device, negative when earlier, and changes only when
  that file's own delay changes; the timeline file subtracts the
  smallest delay of the recording once, so the earliest input is at 0.
  When the reference device changes, every delay is re-based onto the
  anchor through the new reference's own delay, and the mix keeps every
  input; only when the new reference has none, it becomes the anchor
  and every input starts over (shortcut: its delay against the old
  anchor is taken as 0). The mix's zero is the smallest latest delay of
  the devices staying in it, a device whose file ended keeping its last
  delay and its place in or out of the mix until its capture ends. The
  status row shows how much earlier the mix places the file, nothing
  at 0. The writing files of a device are only its newest.
- **Amended, `recording.json` for its readers (2026-11-24):** the owner:
  "make sure that the json doesn't explode, we still have the log file
  for the detailed log for debugging something. That is why IMHO the
  JSON should be designed from the perspective of somebody processing
  the files". `delays` has an entry only where the file's delay value
  changes; `carriedOverFrom` is dropped; how a value came about
  (windows, rules, carry-over) is told only in the recording log's
  detail lines, one per decision ("make sure that the --debug output
  remains super useful", the owner).
- **Amended after the delta review (the architect's reading,
  2026-11-24):** the anchor is the first input whose file is written,
  and the reference is the anchor while its file is being written,
  otherwise the lowest-numbered input being written that has a delay;
  only when none has one, the lowest-numbered input being written
  becomes the new anchor and every input starts over. The default
  microphone plays no part (amends D77's choice of the reference), so
  every input is measured against the anchor while it sounds, a change
  of the anchor's audio delay included, and a silent anchor never stalls measuring; the anchor
  counts as written while its capture runs and its newest file did not
  end on no audio, so a gap or a channel change never starts over; the
  timeline file's smallest delay is over each file's last entry, so a
  corrected false window moves nothing; the anchor's file lists
  `{at: 0, delay: 0}`, so an empty `delays` means only "never
  measured, placed as recorded".
- **Amended after the owner's try-out (2026-11-24):** the owner, on
  `pr-30`: "in general it worked very well ... the osmo audio track is
  split and indeed left of the split there is a slight echo and right
  of it not ... It also showed first 533ms carry over and then 472
  measured"; on the CalDigit's empty jack, "the info on the caldigit
  audio is misleading ... I think we don't use it because there is no
  audio"; asked where the improvements go: "Fold both into PR #30".
  The architect's design: at Stop, each audio file's `delays` are
  rewritten with hindsight: its stretches are bounded only by the
  live changes of the 60 s rule, each takes the median of
  the counted windows within it, one with fewer than 2 keeps its live
  value, and neighbours within one frame merge, so a file the
  60 s rule never changed has one entry at 0; a crash leaves the live
  entries, which mean the same. An input whose file has had sound for
  3 measurements (*data*) without a counted window reads `· not in the
  guide track, no clear sound to sync`; it is still recorded and joins
  once a window counts.
- **Consequences:** The guide is in sync to within a frame for every
  input within 0.8 s of the earliest; an input never measured stays
  out of it. A crash loses up to about 3 s of a video file instead of 2,
  as its fragment waits for its guide samples (the end-to-end run of
  2026-11-24); the audio files still lose up to 2 s. Stop waits up to
  0.8 s longer for the last mix (the most any input is placed earlier),
  and an input whose capture ends loses up to 1 s of its last sound in
  the guide instead of 0.2 s. A change repeats or skips its size
  of sound in the guide once.
- **Evidence:** backlog item 38; [design/recorder.md](design/recorder.md),
  "Audio delay" and "Guide tracks".

## D81: An audio input silent right after gaps is a problem (2026-11-24)

- **Status:** in force. Amends D69's "no audio … it is no problem".
- **Context:** In the owner's recording `2026-11-24 06.30.02`, a BRIO's
  microphone had gaps from 25.7 to 30.9 s, then exact zeros to Stop,
  told as plain no audio. The owner, 2026-11-24, asked whether that is
  a problem: "yes".
- **Decision:** The architect's design, signed off on 2026-11-24: an
  audio input whose no audio (D69) starts with zeros that began within
  10 s (*data*) after one of its `audio input gap` events is a red
  problem, `Audio <n> <name> sends only silence since its gaps at 0:25;
  unplug and plug it in again`, until its sound returns; no audio
  without gaps before stays no problem.
- **Decided while building (the architect's reading):** the trigger is
  any of the input's gaps from 10 s before its zeros began up to when
  no audio is told, as gaps can fall inside the zeros; the problem
  begins where the zeros began; once the sound returns the line reads
  `Audio <n> <name> sent only silence for 1:05 after its gaps at 0:25,
  recovered`, orange.
- **Consequences:** A microphone broken by a USB hiccup is told within
  about 10 s instead of never.
- **Evidence:** backlog item 47; [design/recorder.md](design/recorder.md).

## D82: Homepage screenshots can come from the owner's Mac (2026-11-24)

- **Status:** in force. Amends D72 (screenshots only from the VM).
- **Context:** The owner, 2026-11-24: "Maybe worth creating the
  screenshots from my Mac from time to time?"; "the screenshot tool
  should just use the installed main app or --app a specific one and
  report the version, keep separation of concerns clean here"; "OK to
  show my device names".
- **Decision:** `scripts/update-homepage-screenshots --this-mac
  [--app <path>]` runs the end-to-end driver's app window step on this
  Mac with `/Applications/Multi Screen Recorder.app` or the given app,
  prints its version, light appearance only, without virtual screens or
  window moves, `HOME` and the recording in a scratch folder deleted
  afterwards, and only copies the three light captures into the
  checkout; committing them is the usual flow. The agent tells the
  owner before each run (D56). The VM run stays the gate for marking a
  PR ready.
- **Consequences:** The homepage can show real screens, cameras and
  microphones; the first run asks for Automation and possibly Screen
  Recording for the terminal.
- **Evidence:** backlog item 48; [homepage/README.md](../homepage/README.md).

## D83: The problem report form has one field for the recording's files (2026-11-24)

- **Status:** in force. Amends D64's `recording-log` field and the
  `recording-json` field from the first tester release (PR #13, no
  entry).
- **Context:** The owner, 2026-11-24: "I'd merge the recording.json
  and recording.log fields into one field that accepts all file
  uploads, for simplicity. And only ask for a file upload".
- **Decision:** `problem-report.yml` replaces its `recording-json` and
  `recording-log` fields with one optional field `files`, "Files from
  the recording folder", asking to drag `recording.json` and
  `recording.log` into it; nothing asks to paste a file's content. It
  stays a text field, the architect's reading: GitHub's issue forms
  take dropped files in a text field, and accept a `.json` file
  [ASSUMED]; D60 found that GitHub refuses some file types.
- **Consequences:** None for the app: its link fills only `version` and
  `what-happened`.
- **Evidence:** [design/recorder.md](design/recorder.md).

## D84: Only a call to action bounces the Dock, sets the badge or asks to report it (2026-11-24)

- **Status:** in force. Amends D46, D47 and D79 (every problem bounced
  the Dock icon, set the badge and counted in the status line, D79's
  kind exempt) and D64 (the notice and `Report it:` for every recording
  that exits 3).
- **Context:** The owner, 2026-11-24, of a "camera stalled" notice
  after a screen switch: "TBH I don't think that this warrants a bug
  report, do you? What would we do with that info?"; "I won't open a
  popup for past recordings if there is no clear action". Then the
  rule: "bouncing dock and alerts or a popup on next launch are all
  governed by the same rule: Is there something the human has to do
  about it? is there an actual real call to action? If not, then we
  stay quiet." On the architect's table of problem kinds: "table is
  right and yes, alert for those".
- **Decision:** Each problem kind has a call to action or none
  (`ProblemKind.callToAction`), by the table the owner signed:
  - free up disk space: disk full, low disk space, manifest/recording
    log not written;
  - grant the permission: camera permission missing;
  - unplug and plug in again: audio input silent after gaps;
  - report it: file incomplete;
  - none: camera stalled, a screen/camera/microphone not captured and
    recovered, out of the guide track, guide tracks cut, a screen
    showing another screen's picture, Dock icon not shown, input volume
    not set or not followed, screens/audio inputs/free space not read;
  - the owner's "yes, alert for those" (stop and start the recording
    again, or replug, and report it): a source that fails and does not
    come back, audio input changes not followed.

  Only a call to action bounces the Dock icon, sets the badge and
  counts in `msr record`'s status line; low disk space is not a problem
  and keeps setting the badge. Every problem is still told on standard
  error, listed in the status window, `recording.json` and the
  recording log.
- **The architect's readings:**
  - A source that does not come back: a screen, camera, audio source or
    audio file not captured or failed, or an audio input not
    recordable, once it lasted 10 s (`unrecoveredAfter`, *data*)
    without ending; a call that fell due is given even if the source
    came back before it ran. A screen showing another screen's picture,
    told as the screen not captured, calls to no action, also past
    10 s; a failure of that screen for another reason afterwards calls
    to action from its own tell.
  - The badge and the status line's count show a call to action while
    its problem lasts and drop it once it ended; the recording still
    asks to report it at the end (unchanged).
  - At Stop, a source still failing makes the recording ask to report
    it, without its 10 s: it does not come back in this recording.
    That evaluation decides the report only: it bounces nothing and sets
    no badge (a problem told while stopping still gives its live call).
  - An audio source or audio file ended by a full disk is the full
    disk: free up disk space, never "report it"; told as the full disk,
    one already told stands and no second call follows. A file a full
    disk left not finalized does not ask to report the recording; the
    tail it lacks is still told as the file incomplete, a red line, but
    without a call to action, so it asks for no report either.
  - The timeline file not written has no call to action: it is told
    only after the manifest is final, and `msr timeline` writes it from
    the manifest.
  - After the recording, the app's notice "The last recording had
    problems" and `msr record`'s `Report it:` and `Attach:` lines appear
    only when a call to action that includes "report it" was given, or
    data was lost (a file not finalized, unless a full disk ended it,
    or the final manifest not written). Disk full, the permission and a replug are live only:
    nothing is left to do afterwards. `recording.json`'s `result` and
    exit status 3 still report the facts (D47); a camera stall stays a
    failure event. `msr record --quiet` prints the summary of a
    recording that asks to report it, also when it exits 0.
- **Decided while building (the architect's reading):** `state.json`'s
  `lastRecording` holds `noticeWanted` beside `result`, which an
  earlier release reads; a state file of an earlier release, with
  `result` only, decodes and wants no notice, and one without `result`
  is an error. A call to action given later than its problem adds no
  line on standard error, and the problem lines say nothing new: the
  call to action governs only the Dock bounce, the badge, the count and
  the notice (D78 stays).
- **Consequences:** A recording with only hiccups that recovered, a
  stall or an input out of the guide track is quiet: no bounce, no
  badge, no notice at the next start, no `Report it:` line, though it
  may still exit 3.
- **Evidence:** backlog items 43 and 50;
  [design/recorder.md](design/recorder.md), "The app" and "Problem
  report offer".

## D85: A reconnected anchor is measured against the reference in use (2026-11-24)

- **Status:** in force. Amends D80's reference rule ("Amended after the
  delta review") and its hindsight ("Amended after the owner's
  try-out").
- **Context:** The owner's try-out of PR #30, 2026-11-24: "it feels
  like there is a slight echo after the osmo reconnect that then gets
  less, but stays more than before the disconnect". In the owner's
  recording `2026-11-24 20.55.08` the Osmo was the anchor; after its
  unplug (86.5 to 117.2 s) its new file was the reference again at 0 ms
  and never measured, though it had become about 100 ms less late; the
  Razer measured 548 to 581 ms early before and 444 to 475 ms after,
  and Stop's hindsight merged the Razer's windows from before and after
  into one 548 ms. On the architect's design, the owner, 2026-11-24:
  "yes, good suggestion".
- **Decision:** Once the reference has moved away from the anchor (its
  file ended), it stays with the input it moved to; the anchor's
  returning file does not take it back, and the reference moves again
  only when its own file ends (then, as before, the lowest-numbered
  input being written that has an audio delay; with none, a new anchor
  and every input starts over). The anchor's new file is measured
  against the reference in use like any other input, starting from its
  earlier file's 0, carried over. Stop's hindsight also ends a file's
  stretches at a change of reference, so windows measured against
  different references are never merged into one median.
- **Decided while building (the architect's reading):** the reference in
  use keeps D80's rule for the anchor: it stays the reference while its
  capture runs and its newest file did not end on no audio, so a gap or
  a channel change of it moves nothing. The anchor's files, 0 by
  definition, are those of its device that start while it is the
  reference. A file's stretch after a change of reference starts at its
  first window against the new reference; windows against different
  references are never merged, and a stretch within a frame of the one
  before it adds no entry, so a file is not split where the two agree.
  The reference other than the anchor
  is still not measured, its audio delay against the anchor kept from
  when it became the reference (the shortcut of D80).
- **Consequences:** An Osmo replugged mid-recording is placed by its
  new audio delay within 10 to 20 s; a microphone it was the reference
  for keeps its audio delay instead of being moved by the 60 s rule.
- **Evidence:** backlog item 49; the owner's recording
  `2026-11-24 20.55.08`; `AudioDelaysTests`
  and `RecorderTests.theAnchorsNewFileIsMeasuredAgainstTheReferenceInUse`;
  [design/recorder.md](design/recorder.md), "Audio delay".

## D86: Every synced audio input shows its sync, 0 ms included (2026-11-25)

- **Status:** in force. Amends D80's "nothing at 0" for the status
  window's Clock drift column.
- **Context:** The owner's try-out of the snapshot release `pr-32`,
  2026-11-25: a BRIO connected mid-recording (+53.3 s) was measured
  14 ms early at +70.1 s and became the mix's zero, so its row went from "not synced
  yet" to nothing. On the proposal that a measured microphone at 0 ms
  shows "synced 0 ms" instead, the owner: "yes, all synced mics should
  show that for consistency".
- **Decision:** Every audio input's file in the "Audio inputs" guide
  track with a known placement shows `synced <n> ms` (with ` (carried)`
  where it applies), 0 ms included, the anchor's own file included.
  Nothing changes for a file out of
  the guide track, one never measured (`not synced yet`, `no clear
  sound`) or the system audio.
- **Decided while building (the architect's reading):** the anchor's
  file shows `synced 0 ms` from the start, also with one microphone
  only, as it is in sync by definition. At 0 ms the mouse-over reads
  `The guide track's zero: not moved`, then `; measured` or the
  carried-over ending where they apply.
- **Evidence:** the owner's recording `2026-11-25 13.23.54`;
  `AudioDelaysTests` and `RecordingStatusTableTests`;
  [design/recorder.md](design/recorder.md), "The app" and "Audio delay".

## D87: Bugs are fixed where they are found (2026-11-25)

- **Status:** in force. Amends the "Stay on the job" principle (a
  finding outside the job became a backlog item), now "Fix bugs where
  you find them".
- **Context:** The owner, 2026-11-25: "I want to speed up total delivery
  time, ATM it feels like for every PR we put 2 new ones in the backlog.
  For me a PR is a feature delivery, and bugs get fixed wherever we find
  them. wrong?" Then, after the proposal and its check question (the
  runner VM PR waits while a `msr timeline` bug the review found is
  fixed and tested): "yes, that is what I wanted. We walk the path of
  quality". The trigger: in PR #32's end-to-end run a screen writer's
  failure cost 4.5 s of the screen (3 s the encoder took to report its
  own failure, 1 s the recorder's back-off), which would otherwise have
  become another backlog item.
- **Decision:** One job per session or brief, and the change (MR/PR)
  is the feature delivery. A bug found while doing it (wrong behaviour, a flaky test, a
  stale doc, wherever it sits in the code) is fixed in the same change,
  test first, and named in the change's description; a fix that needs a
  design still gets a human's sign-off as text before it is built. Only
  a new feature or a new design becomes a backlog item and a one-line
  mention, never a detour. Replaces "Stay on the job" in part.
- **Consequences:** A change grows while it is open, so its review takes
  longer and it ships later; accepted, as parking bugs made the backlog
  grow faster than delivery. Backlog items that are bugs get pulled into
  the next PR that touches their area (the architect's reading).
- **The architect's readings of the owner's rule:**
  - The change (MR/PR) is the feature delivery; the session that owns
    it has a found bug fixed in it. A read-only or narrow-lane agent
    (locator, reviewer, analyst, scribe, and a builder past its brief)
    reports the bug to the session that briefed it.
  - The architect-maintained docs are the exception: a work branch
    flags what is stale in them instead of editing them ("Docs
    completeness is part of being done").
  - A bug is behaviour against the docs or the decisions in force (or a
    crash, data loss, a flaky test, a stale doc). Changing documented
    behaviour is a design and needs a human's sign-off as text; any
    other finding (a refactoring, a missing test that guards no bug, an
    open question) stays one backlog item.
  - A docs fix a change needs or touches is made in it; after the green
    run it is an unmarked commit as before. Only docs unrelated to the
    change land after the merge in their own MR/PR
    (`references/operating-rules.md` of the architect skill).
  - A fix pulled in from outside the change's own area is new content:
    reviewed and sized by its risk, not only in the standard-tier fix
    round ("Every change gets an adversarial review").
- **Evidence:** this change;
  [principles/ai-working-process.md](principles/ai-working-process.md),
  "Fix bugs where you find them".

## D88: A failed writer starts a new file at once (2026-11-25)

- **Status:** in force. Changes the restart of a source whose writer
  failed, which `design/recorder.md` gave as after the restart delay,
  1 s, as for a failing stream (D14 and D74 named no delay for a
  writer); a back-off that rises for a writer failing again soon is
  new (before, a new file reset the delay to 1 s).
- **Context:** PR #32's end-to-end run on c6f66d2 (`virtual-screen`
  scenario): Screen 1's writer took its last frame at 6.60 s (the file
  ends at 6.148 s, the writer was given up to 6.633 s); the encoder's
  own reply timeout fired at +9.5 s, when the writer reported `screen
  file writer failed` (AVFoundationErrorDomain -11800 from -19092),
  dated 6.6 s; the file ended `not finalized` at +9.6 s; `start Screen
  1` came at +10.6 s, after the 1 s back-off. The owner, 2026-11-25:
  "a failed writer means it won't recover magically, right? So of
  course we need to try again fast".
- **Decision:** When a screen's or a camera's writer fails, its file
  ends at once (no waiting for late ticks, guide samples or a last
  mix); what it lost is told as before (D66). A new stream and file
  start with no back-off, as soon as the source, as read then, may
  start: the settle time after a screen's change and a camera's being
  recorded apply as to any start. The back-off, 1 s rising to 10 s,
  applies to a writer of the same source that fails again within 10 s
  of that restart (`writerFailedAgainWithin`, *data*), and to failing
  streams as before.
- **The architect's reasoning:** a failed writer's status is final, so
  waiting gains nothing; a fresh writer worked in the same run (Screen
  1's next file at +10.6 s finalized; Screen 2's files after its
  switches finalized); the back-off only guards a loop.
- **The architect's readings:**
  - Audio writers follow the same rule: the owner's reason, "a failed
    writer means it won't recover magically", applies equally. A
    failed audio file writer's source starts again with no back-off,
    the same 10 s rule after that.
  - The restart goes through the trackers' `due`, so it uses the
    sources as read at the end (a screen's frame size, a camera's use
    by another app and whether it is still recorded), never the reading
    from before.
- **Decided while building (the architect's reading):** the 3 s were
  not the recorder's: the file already ended without waiting for ticks
  or guide samples once its writer failed (`VideoFileTicker.finish`
  skips them after a writer error); the encoder took about 3 s to
  report its failure (`VTParavirtualizationReplyClerkWaitForReply:
  timeout` at +9.5 s in the run's system log). So what this saves is
  the back-off. The new file comes from a new stream: a file's end
  stops its stream (`VideoFileFeed`), so the restart starts a stream
  rather than keeping the old one. "Fails again within 10 s" counts
  from the restart's start; the first failure of a writer that ran
  longer is restarted at once.
- **Consequences:** an encoder that fails once costs the time it takes
  to report its failure and a stream's start, not a further second; an
  encoder that keeps failing backs off as a failing stream does. The
  end-to-end scenarios stay strict: an encoder failure still fails them.
- **Evidence:** the run's `recording.log` and system log (PR #32,
  c6f66d2, `virtual-screen`); `ScreenTrackerTests`,
  `CameraTrackerTests`, `AudioTrackerTests`, `VideoFileTickerTests` and
  `RecorderTests` (`aCameraWhoseWriterFailedStartsAgainAtOnceThenBacksOff`);
  [design/recorder.md](design/recorder.md), "Screens coming and going",
  "A failed file's end" and the audio "Failures".

## D89: The audio reference moves only on evidence (2026-11-26)

- **Status:** in force. Amends D80's and D85's reference rule (moved
  only on no audio or a capture's end) until the sync is established.
- **Context:** The owner's recording on 0.20261125.116: audio input 1
  a dock's line-in with nothing connected, not digital zero, then three
  microphones with clear speech. The line-in became the anchor and the
  reference, every microphone was measured against it, none clearly,
  and all three ended "no clear sound" for the whole recording. The
  owner, 2026-11-25: "yes, fix now"; on the loudest input as the
  answer: "maybe not highest peaks but most motion? or most action?";
  and "for this complex logic you'll need to think about good tests
  and prove it". Four versions on this branch picked a reference by
  level or by an action score; each review found unrelated sound taking
  the reference, needless start-overs or synced inputs lost.
- **Decision:** The reference moves only on evidence. A **reference
  miss** is a measurement with no counted window against the reference
  while another input had sound. The sync is **established** once an
  input has 2 counted windows since the anchor became the anchor
  (`audioDelayEstablishingWindows`, *data*). While it is not, a reference miss correlates the other inputs with sound
  pairwise over the same windows; if a pair counts, the reference moves
  to the input the most others count against (a tie to the lowest
  number), as a start-over whose lags against the new reference are
  applied at once, and the entries the files being written had so far
  are cleared. If none counts, nothing moves. Once the sync is
  established, the reference moves only on no audio or a capture's end,
  by main's pick.
  - Not a level threshold: a 10 s rms is not what the level bar shows;
    a quiet clean microphone became "silent".
  - Not the loudest or highest peaks: a hum is loud.
  - Not an action score: unrelated sound with more motion (a second
    room, a video's loopback) took the reference, and a threshold for
    "flat" was a guess tuned on one replay.
  - Not blind tries: each try is a start-over that throws syncs away;
    their bounds needed a try episode, a tried set and a move back.
- **Decided while building, to put to the owner:** establishment
  counts each device's windows since the last start-over, not latched;
  every window of a measurement ends at one common end; a file that
  ended keeps its entries; the known cost of two inputs carrying one
  signal (below).
- **Consequences:** an empty, dead or humming input 1 hands the
  reference on at the first measurement in which two other inputs share
  sound, and those are synced from that measurement on. Two talkers who
  never correlate move nothing. A single counted window, as a burst on
  an empty line-in gives, establishes nothing. Once established, a reference
  that stops matching stays, as before D89: an input that cannot sync to
  it ends at "no clear sound". An input that only correlates with an
  input other than the reference in use waits until the reference
  changes, a known cost: at the end in 1 of 3,200 generated recordings,
  for a while in 9 more (up to 80 s), none of the owner's 15. Two inputs
  carrying one signal the room's microphones do not hear (two loopbacks
  of a call, two inputs of one device) take the reference and establish
  the sync if the room is quiet at the start, and the room's microphones
  then never sync; accepted, as the audio mode Wired, the default,
  records no virtual input but the default microphone, which keeps out
  the virtual case only
  (`RecorderTests.twoInputsOfOneCallTakeTheReferenceBeforeTheRoomSpeaks`).
  Until the sync is established, a healthy reference whose window falls
  just short once while two other inputs match moves too (the owner's
  Mac, 2026-11-26: clarity 11 against 12, the pair at 68), the old
  anchor not in the guide track yet (shown "not synced yet") until the
  next measurement syncs it
  (`RecorderTests.aHealthyReferenceThatMissesOnceMovesAndSyncsAgain`).
  The measurement does up to n(n-1)/2 extra cross-correlations, only while the sync is not established and nothing
  counts against the reference.
- **Evidence:** the owner's recording on 0.20261125.116; the replay of
  the owner's 15 recordings against main's rules: every audio delay main
  set the same within a frame, none lost, the reference moved only in
  the three recordings whose input 1 matched nothing, which newly sync
  (`2026-11-18 19.57.19`, `2026-11-19 15.34.00`, and `2026-11-20
  12.36.09` from 20.1 s instead of 120.5 s); 3,200 generated scenarios
  run side by side with main's rules (`measuresPairs: false`): more
  inputs synced at the end in 498, fewer in 1;
  `AudioDelayInvariantTests.theReferenceRulesHold` (200 seeds: a move
  only to an input with a counted window, nothing moves once established,
  a re-base changes no audio delay, shared speech ends synced, no input
  main syncs lost but main's anchor, entries cleared exactly before
  the sync is established, a file that ended keeping its list in the
  recorder); `ReferenceChoiceTests`; `RecorderTests`
  (`aNearSilentInput1HandsTheReferenceToAMicrophoneAtTheFirstMeasurement`,
  `aReferenceMissBeforeTheSyncIsEstablishedMovesToAProvenInput`,
  `aSingleCountedWindowDoesNotEstablishTheSync`,
  `aReferenceMissOnceTheSyncIsEstablishedMovesNothing`,
  `anInputSlightlyBehindStillSyncs`, the pause tests);
  `AudioDelayTests.theVectorisedWindowIsTheScalarOneBitForBit`; 26 of
  30 deliberate breaks of the rules caught, the other 4 changing only
  the cost or an input's count of unclear measurements; [design/recorder.md](design/recorder.md),
  "Audio delay".

## D90: One rule for the audio reference, a stateless guide track (2026-11-26)

- **Status:** in force. Supersedes D89's two phases ("before" and
  "after the sync is established") and D79's leave and rejoin of the
  "Audio inputs" guide track, its event and its problem line; amends
  D85 (the anchor's file is measured once the reference is another
  input).
- **Context:** The owner, 2026-11-26: "it feels like we added a lot of
  complexity to cover edge cases and I'm afraid that we are starting to
  hurt the main and regular use cases". The owner's main use cases,
  2026-11-26, to stay simple and always work: a laptop alone or with
  one or two external screens, recording every screen, the default
  microphone and the system audio; the same with a USB camera or more
  (a speaker camera, one on the hands or the desk) and one or two USB
  microphones;
  screens and devices plugged in or out and the lid opened or closed
  during a recording (sleep is not a main case); stop or a crash never
  loses more than the last 5 seconds. Everything else is an edge case,
  which may cost some quality for simplicity but never a lost
  recording. On the owner's Mac the same day a healthy reference fell
  just short once (clarity 11 against 12) before the sync was
  established and every input started over. The owner signed off the
  design (2026-11-26) with the "matched twice" count, and
  without the "not in the guide track" problem line and its event: "we
  in any case want to trigger human attention only on actionable
  problems".
- **Decision:** One rule for the reference for the whole recording. A
  reference miss always compares the other inputs with sound pairwise;
  if a pair counts, the reference moves to the input with an audio
  delay the most others count against, a re-base that keeps every
  audio delay; with none such, to the input the most others count
  against, as a start-over, but only when its group (it and those
  counted against it) outnumbers the anchor's group: the anchor and
  each other input being written with 2 counted windows since it became
  the anchor (`audioDelayGroupWindows`, *data*, formerly
  `audioDelayEstablishingWindows`). Every start-over clears the entries
  of the files being written. Once the reference is another input, the
  anchor's file being written is measured like any other from its own
  0, which hindsight keeps for the stretch before. The
  "Audio inputs" guide track mixes every input with an audio delay
  unless they lie further apart than 0.8 s; then the largest set within
  0.8 s of each other, on a tie the reference's, decided afresh each
  time, nothing remembered. An input left out says so in its status row
  only (`not in the guide track, 950 ms from the others`): no event, no
  problem, no Dock bounce, as nobody can act on it, and only actionable
  problems call for a person's attention.
  - Gone: the established sync, "once established nothing moves", the
    leave/rejoin memory, the problem kind for an input out of the guide
    track, `audio input left the guide track` and its `offset` (still
    read from recordings made before, so `msr timeline` loads them).
  - The reference is chosen by what the inputs hear, never as the
    default microphone, which macOS moves on its own (D80): it starts as
    the first input that records and moves only on counted windows (the
    owner, 2026-11-26: the default microphone moves automatically and has
    no top-level user control, "so us being smart about the primary mic
    (!= default) is valuable").
  - Not the distance from the reference instead of sets: in 3,200
    generated recordings with lags widened to ±0.9 s, 155 placed an
    input up to 1.5 s off in a mix that shifts 0.8 s, and an Osmo-like
    late input 1 would keep only itself.
  - Not V1 (start over when the group outnumbers every input synced
    now): a stray burst on two junk inputs then keeps the room's
    microphones unsynced for the whole recording.
  - Two deviations from the signed design, both more conservative: on
    a miss a synced input the others count against is preferred, a
    re-base, over an unsynced one more inputs count against, a
    start-over; and the anchor's group counts each device's counted
    windows since the anchor became the anchor, not each file's own.
- **What got worse:** in the 3,200 generated recordings as generated,
  nothing. With lags widened ×2.6: seed 2650 syncs one input fewer
  (after a re-base its lag from the new reference is beyond the ±1 s
  search; today it synced but was out of the guide track), and 9 seeds
  mix a synced microphone in 19 fewer steps in all (a tie now goes to
  the reference's set, not the set that stayed before). A reference
  miss now measures pairs also after the sync was made: up to
  n(n-1)/2 extra cross-correlations, measured in a release build on an
  M3 Pro at 0.016 s for 4 inputs, 0.075 s for 8 and 0.18 s for 12 per
  miss (a normal measurement 0.008, 0.019 and 0.029 s, unchanged).
  Known costs kept: two loopbacks of a call during a quiet start keep
  the reference from the room's two microphones; two rooms taking
  turns every 10 s start over every turn. A late start-over: two inputs
  synced for an hour, then one miss in which three unsynced inputs
  match each other, starts over and clears the synced inputs' entries;
  it needs three inputs sharing a sound the synced ones do not hear,
  which the owner's main use cases do not have, and the generated
  recordings, with one shared talker, cannot show it.
- **Evidence:** the 3,200 generated recordings run side by side with
  the rules before (`faster-tests` at 3dac59c): as generated 132 seeds
  more microphone-synced steps, 0 fewer, 27 seeds more inputs synced at
  the end, 0 fewer, 0 wrong placements, 0 inputs synced under both more
  than a frame apart, first sync never later, 1,844 start-overs against
  1,886; `AudioDelayInvariantTests` holds on all 3,200 (200 committed).
  The owner's 16 recordings replayed: every file's entries, hindsight,
  status and the reference changes identical. `AudioSyncCaseTests` (the
  cases A to J and the drift: worst placement error 41 ms, as before,
  117 ms without measuring the anchor's file), `ReferenceChoiceTests`,
  `AudioDelaysTests`, `GuideTrackMembershipTests`, `RecorderTests`
  (`anAudioInputBeyondTheLimitIsNotMixedOnlyItsRowSayingSo`,
  `aHealthyReferenceThatMissesOnceKeepsEverySync`,
  `aReferenceMissAfterTheSyncMovesToASyncedInputKeepingEveryAudioDelay`);
  6 of 6 deliberate breaks of the new rules caught;
  [design/recorder.md](design/recorder.md), "Audio delay" and "Guide
  tracks".

## D91: Only an actionable problem notifies a person; a camera stall at another camera's start is macOS's (2026-11-26)

- **Status:** in force. Amends D78 (every problem a line in the status
  window, red when broken, orange for a hiccup), D84 (every problem
  listed in the status window; the result and exit status 3 still
  reporting every failure event) and D47 (a failure event or a camera
  stall made the result `problems`).
- **Context:** The owner, 2026-11-26: "we in any case want to trigger
  human attention only on actionable problems"; "If it is broken right
  now but the user can't do anything about it then don't notify.
  Actionable means 'go and do X'. Losing up to several seconds for a
  device change can be unavoidable and is then as it is." Of a camera
  stall while another camera starts: "we can't beat the limitations of
  MacOS here."
- **Decision:** a problem notifies a person only when its call to
  action (D84: free up disk space, grant the permission, unplug and
  plug in again, report it, start again and report it) was given, a
  failing source's only once it lasted 10 s without coming back, as
  before. Notifying is everything a person sees: the status window's
  problem line, the Dock bounce and badge, `msr record`'s status line
  count, the notice of the last recording's problems at the next start,
  the report prompts, the "For a report ... attach them" line (shown
  only when a shown problem's call to action includes "report it",
  never under a full disk, a permission or a replug line alone),
  `msr record`'s end summary (its lines of what went wrong, and so its
  `Report it:` link, are a positive list: the problems whose call to
  action was given and one line per file not finalized; failure events
  and every other problem are no longer listed there), and the
  recording's `result`: `problems` only
  when a call to action was given (at Stop too, for a source still
  failing) or a file is not finalized, so exit 3 for `msr record` too.
  A failing source's failures add up: once its lost time since the
  recording's start reaches `unrecoveredAfter` (the same 10 s) in
  total, its call to action is given as if unrecovered, once (a
  source failing for 8 s every 12 s calls to action during its second
  failure). A shown line that has ended stays: it explains the bounce
  a person saw. A problem without one is still written to the
  recording log, to standard error by `msr record` (which mirrors the
  log for people running the command; under `--quiet` it prints only
  the problems whose call to action was given) and into `recording.json`'s
  `problems` and `events`, but shows nothing and leaves the result
  `ok`. The app's report of the last recording, read from
  `recording.json` alone, still lists every failure event and problem. A shown
  line is one colour, red; the orange of D78 goes.
- **Camera stall at another camera's start:** in one process
  CoreMediaIO holds a process-wide lock while a camera's capture
  starts, so the other cameras deliver no frame for as long as it
  takes, 0.8 s to 4 s; in separate processes not (measured 2026-11-26,
  [troubleshooting.md](troubleshooting.md), "A camera stalls while
  another camera starts"). Accepted, no workaround: a stall has no call
  to action, so it is now quiet.
- **What `result` means:** `result` and exit 3 change meaning from
  "nothing lost" to "nothing for a person to do": a stall or a
  recovered failure loses picture or sound and still ends `ok`, so a
  script that needs to know about loss reads `recording.json`'s
  `problems` and `events`. The free space not read has no call to
  action, so while it cannot be read the low-disk warning cannot fire;
  accepted, per the owner-signed table of D84.
- **What changes for a person:** a recording with a camera stall, a
  screen, camera or microphone that failed and came back within 10 s,
  a file failure followed by a new file, or a problem such as the free
  space not read shows no line, does not bounce, and ends `ok` (exit 0),
  where before it showed an orange or red line and could end
  `problems` (exit 3). A full disk, a permission missing, a silent
  input after its gaps, a lost file or a source that does not come
  back still shows its red line, bounces and ends `problems`.
- **Evidence:** `ProblemsToldTests`
  (`onlyAProblemWithACallToActionShowsALine`,
  `aFailingSourceShowsItsLineOnlyOnceUnrecovered`),
  `RecordingManifestTests`, `RecorderTests`
  (`aCameraThatFailsIsAFailureToldOnceAndStartsAgain`,
  `aCameraThatPausesIsStalledAndItsFileGoesOn`,
  `aSourceCapturedAgainBeforeTheWaitStaysQuiet`,
  `anAudioSourceEndedByAFullDiskCallsToFreeUpDiskSpace`);
  [design/recorder.md](design/recorder.md), "The app" and "Cameras".

## D92: A source's first 2 s are not measured for its clock drift (2026-11-26)

- **Status:** in force; the architect's ruling, a detail of D57.
- **Context:** The system audio's correction settled at about +20 ms in
  nearly every recording since 2026-11-22 while its clock drift read
  about 0 ppm (the owner's recording of 2026-11-26 18.35.24: +19.2 ms at
  -9 ppm). A debug run on the owner's Mac the same day showed why: in
  its first second the system audio's buffers arrive about 22 ms less
  late than from then on; the first estimate's line, and with it the
  reference that is never revised, was laid under that second.
- **Decision:** a source's buffers in the first 2 s (*data*,
  `clockDriftStartSkipped`) from its start are not measured. The drift
  during the time from the start to the first point is the kept slope
  over it, as at a gap, fixed once the clock drift is shown.
- **Consequences:** a steady drift such as the Razer's is still followed
  (within 0.34 ms in the tests' simulation); the reference's dependence
  on where a source's lowest second falls moves with the start (the
  measured 4 s pattern within 0.74 ms instead of 0.32 ms in its worst
  phase, a source at its lowest once in 8 s up to 4.1 ms instead of
  3.4 ms); bursts like the system audio's within 0.34 ms instead of
  0.22 ms; a rate alternating by ±100 ppm every 12 s up to 1.98 ms
  instead of 1.84 ms. Three bounds of `ClockDriftTrackerTests` are
  restated by the suite's rule (the 20-seed worst plus a margin) for
  these measured costs, not loosened checks:
  `theMeasuredBurstsInEveryPhase` 0.5 ms to 1.0 ms (worst 0.74 ms),
  `aSourceAtItsLowestOnlyOnceInEightSeconds` 0.8 ms to 1.2 ms in its
  three good phases (worst 0.93 ms) and 4.0 ms to 4.6 ms in the others
  (worst 4.05 ms). Two limits: a less-late start longer than 2 s is
  still taken in full (2.2 s simulated: 24 ms off, as before), and 2 of
  13 recent recordings showed no shift, so the start varies; a stall at
  the start (buffers 0.5 to 4 s late for 4 s) that begins 1 to 2 s after
  it now leaves 7.9 to 9.9 ms off for good (0.3 to 0.4 ms before),
  while one beginning at 4 to 6 s improves (3.2 to 4.6 ms before, 0.3
  to 3.2 ms now), at -116 ppm over 20 seeds.
- **Evidence:** [design/recorder.md](design/recorder.md), "Clock
  drift"; `ClockDriftTrackerTests.aLessLateStartIsNotTakenAsDrift`;
  [troubleshooting.md](troubleshooting.md), "The system audio is
  corrected by about 20 ms for good".

## D93: The system audio keeps its file through an output device change (2026-11-26)

- **Status:** in force; the owner's ruling.
- **Context:** The owner, 2026-11-26: "system audio should keep the
  file if possible. after all, there is no technical reason for system
  audio to 'disconnect'".
- **Decision:** the system audio keeps its file through device
  changes where it can. The architect's reading: no code reacts to an
  output device change, so that keeps the file today (not yet tried
  with a real output switch); but the system audio's stream is tied to
  the main screen, so when the main screen goes (an undock) its file
  ends and a new one starts (the owner's recording 2026-11-26 19.38.01
  has three); keeping the file there is open work, backlog item 56.
- **Consequences:** a helper-process design (backlog item 56) should
  keep the system audio's file through a change of the main screen or
  the output device where it can.
- **Evidence:** PR #35; backlog item 56.

## D94: Every source on the host clock by measured delays; one calibration run; every file starts together (2026-12-02)

- **Status:** in force; the owner's ruling. Revives deferred item 22
  (A/V sync of cameras) with a new design. It first amended D80's mix
  zero where a calibrated microphone is in the mix; since the clap test
  amendment below, D80's zero holds again, as a calibrated microphone's
  own audio is shifted instead.
- **Context:** The owner, 2026-12-02: lip-synced camera files for
  people without technical skills, "raw footage works for simple cases"
  is very valuable, the timeline only matters for editors; "we are not
  on snapchat", the first seconds of an hour-long recording don't
  matter; "maybe ... the current choice of 'first mic' is just plain
  wrong?". Measured on the owner's Mac (two runs, flashes on the DELL at
  display-link times and beeps on a USB speaker, against the host clock):
  Razer microphone +0..5 ms, BRIO microphone about +20 ms, Osmo
  microphone about +560 ms, Osmo picture about +185 ms, BRIO picture
  about +40 ms, repeatable within about 10 ms; the guide track's zero
  jumped by hundreds of ms in the first 20 to 60 s (the Osmo microphone
  was the zero first) and by 30 to 50 ms at each audio delay update.
  Research (OBS, Ecamm, vMix, Riverside, Panopto, broadcast practice): a
  delay measured once per device and stored is the norm, nobody
  calibrates automatically, webcam timestamps are not capture times.
- **Decision:** the architect's design (a Fable analysis), signed off
  by the owner as text on 2026-12-02 ("1 yes 2 yes 3 record as is 4 yes,
  but not possible with laptop camera of course"):
  - The reference is the host clock, which every source is already
    stamped on; screens are taken as stamped.
  - **Calibration run** (`msr calibrate`, `msr calibrate --unattended`
    for a fixed setup, not `--auto`, which is auto mode; the
    start window's calibration button and its wizard with a preview of
    every selected camera): about 10 s of flashes on every screen, about
    one a second, each with a short click on the default output, while
    the recorder records into a throwaway folder. A camera's **picture
    delay** is its flashes' place in its file against the times they
    were shown; a microphone's **audio input delay** is its clicks'
    place in its file against the times they were played. A value needs
    at least 3 events agreeing within a frame, otherwise that source is
    "not measured" and its earlier value stays. With a Bluetooth or
    AirPlay output, microphones are not measured. Values are stored per
    camera setup (device, format, frame rate, orientation) and per
    microphone, in `calibration.json` beside the settings; their age is
    ignored. The wizard asks to point the cameras at a screen for the
    run; a camera that can't (a laptop's own camera) stays "not
    calibrated" and is recorded unshifted.
  - **Applied:** a camera's frames are stamped earlier by its picture
    delay in the file, so the raw file, its guide tracks and the
    timeline agree; the value applied is in `recording.json`. A
    calibrated microphone in the "Audio inputs" mix places the mix on
    the host clock (its audio delay less its stored audio input delay
    is the zero) instead of at the earliest input; without one, D80's
    rule stays.
  - **Start together:** the countdown at Start is silent: no file
    starts before the first tick at which every expected source has
    delivered and at least 3 s have passed, at most 10 s (*data*);
    a source not up by then joins as a late source does. Audio input
    files start at that tick too.
  - **Shown:** the start window's button "Calibrate cameras", coloured
    green, yellow (a camera's setup changed) or red (a camera never
    calibrated), the details on hover; `msr list` and `msr check` show
    each camera's picture delay or "not calibrated".
  - Postponed: claps, signals in every recording's countdown, noticing
    a stale value, shifting the system audio.
- **Consequences:** item 22 is in flight again; the deferred "picture
  delay from content without claps" stays deferred.
- **Evidence:** the session's measurements above; the research and the
  Fable analysis are session documents.
- **Amended after review (2026-12-02):**
  - The calibrated zero is kept at or before the earliest mixed input
    and at most 0.8 s before the latest, so a calibration that no
    longer fits keeps the inputs in line with each other.
  - The click is named the calibration tone, as "click" already means
    the end-to-end test tone's impulse. It plays only on a built-in or
    wired output, not also on a virtual or aggregate one or one whose
    transport can't be read, and is a 60 ms 1 kHz tone, not noise,
    which sounded like a broken speaker.
  - The moment of the common start is the term "common start", not
    "the recording's start" (t0). An input's silence counts as
    delivered. A capture that ends before it delivered is no longer
    waited for, and the common start is then not before that moment.
  - A camera's value is keyed by the format its measured file was
    recorded in.
  - Not done here, for the owner: the timeline file's audio still
    follows D80's earliest-input zero.
- **Amended after the clap test (2026-12-02):** with the Osmo at 208 ms
  and the BRIO at 81 ms, the frame where the hands meet was the nearest
  frame to the clap sound for 7 of 7 Osmo claps (-16 to +8 ms) and 6 of
  6 BRIO claps; the camera files' guide tracks hear the clap 7 to 27 ms
  after that frame. The owner decided, after the clap test and a review
  of two open-source sync tools:
  - The calibration tone is a sweep, 120 ms rising from 600 to 2400 Hz at
    0.3 of full scale with raised-cosine edges of 5 ms, in place of the
    60 ms 1 kHz tone, and a microphone's sound is searched for it by its
    shape (normalized cross-correlation, a match of at least 0.3; a
    microphone hearing it matches about 0.5 to 0.7, silence below 0.1),
    so a cough, a key press or an echo is not taken for it. One
    definition (`CalibrationAnalysis.tone`) is both played and matched.
  - A value needs at least 6 of the 10 signals agreeing within one frame
    of the recording, 1/30 s, not 3, as an Osmo's microphone wanders by
    tens of ms within a run and a camera file's frames are on its 30 fps
    ticks. A picture
    delay is kept only at 0 to 400 ms, an audio input delay only at -20
    to 800 ms (a little below 0 is the speaker's reported delay being
    slightly off). The result says how many agreed, and a source refused
    is listed with its best group, so a person can tell a near miss from
    nothing heard.
  - A calibrated microphone's audio is placed earlier by its audio input
    delay as it comes, after the clock drift correction, so its file
    starts with the sound of the common start and raw files stack in an
    editor without timecode. The guide track and the audio delay
    measurement get the same shifted sound; the recorder gives
    `AudioDelays` which inputs are calibrated. As their sound is already
    on the host clock, the mix's zero is again the earliest input, as in
    D80: the zero pinned to a calibrated input ("Applied" above) is
    dropped, as it took the delay off twice. The shift applied is the
    audio file's `audioInputDelay` in `recording.json`, so a wrong
    calibration baked into a raw file can be undone.
  - Every audio file still being written at Stop ends at the stop moment
    (`stoppedAt`); a calibrated input records on until its sound of that
    moment came, plus a margin of 200 ms (`RecorderValues.audioEndMargin`).
    Measured on the owner's Mac: all files start at 3.0 s, audio ends at
    35.108 s, video at 35.133 s (video ends at its next tick). The stop
    moment is told to every audio capture as Stop is pressed: no audio
    at or after it is placed (a review fix). A file with less sound than the stop
    moment is not padded to it (known limit).
  - A review fix, not the owner's ruling: the calibration screens go up
    once the common start has passed, not after a fixed 4 s, and the
    first flash comes 2 s later, so a slow camera's late start loses no
    flash and the cameras' exposure settles on the black screens first.
  - A review fix, not the owner's ruling: a calibration file with a
    value outside these ranges cannot be read, like a damaged one,
    rather than its value being applied or skipped silently: a recording
    applies each value as read, and none can make Stop wait long. The
    error says to delete the file, as a calibration run stops on a file
    it cannot read. One such value leaves every source of a recording
    uncalibrated, told in the recording log.
  - A review fix, not the owner's ruling: no audio file starts for sound
    at or after the stop moment, nor at a first tick at or after it,
    though a file starts with the zeros before its sound.
  - Between two calibrated inputs (the input and the reference) a lag
    measured live is taken as 0 and logged: a repeating test beep fooled
    the window measurement by about 120 ms on the owner's Mac, and two
    calibrated inputs are both on the host clock, so the calibration
    decides.
  - The calibration screens show a large countdown of whole seconds to
    the run's end (the last flash plus 1 s) with "Please stay quiet." and
    "Keep the cameras pointed at the screens." below it, from the moment
    they go up; the wizard and the prompt of `msr calibrate` say it in plainer words.

- **Amended after the owner's try-out (2026-12-03):** the owner, trying
  the calibration on their Mac: the result was hard to read, the
  calibration button stayed red, the wizard excluded the laptop camera
  though it can see the screen's reflection, the system audio stayed
  unshifted under the common start and the stop moment, and the Clock
  drift column mixed two things. Signed off as text ("yes, 1-8 now as
  discussed"):
  - The result of `msr calibrate` and of the wizard is a table, like
    the start and status windows: Source, Delay, Agree, Result, a row
    per recorded camera, the system audio, each audio input. A camera
    that saw no flash is told "point it at a screen, or let the screen
    reflect back into the camera".
  - A laptop's own camera is calibrated like any other, by the screen's
    reflection: the instructions say "brightness up, a sheet of paper in
    front of you". Only recorded cameras count for the button's colour;
    a disabled camera does not.
  - The system audio is shifted like an audio input, by its system
    audio delay: its calibration tones' place against the screens'
    flashes in the screen files, kept at -100 to 200 ms (-100 ms is
    where the search for a calibration tone starts). This replaces
    "Postponed: shifting the system audio" above.
  - Recorder sync: two calibrated inputs are in the guide track from
    the start (their lag is 0 by their calibration), and a calibrated
    input is preferred as the audio reference while nothing is synced
    yet. Every audio file is padded with silence to the stop moment,
    which replaces the known limit above. An input whose audio input
    delay, plus where the mix places it, exceeds what the mix waits for
    (`guideTrackSyncLimit`) is not mixed: its calibration no longer
    fits, and the log says to calibrate again. `msr record --duration`
    counts from the common start. No "no audio" event is raised at or
    after the stop moment.
  - The status window's Clock drift column shows only the clock drift;
    a new Sync column shows the audio delay's state (reference,
    calibrated, in sync, syncing…, no clear sound, out of sync by N ms),
    the correction and the placement in the mouse-over; the window does
    not grow wider.
  - Start cues: between Start and the common start every recorded
    screen shows the starting sign ("Starting the recording…"); at the
    common start a green dot shows for 2 s on every screen recorded
    then, not on a screen added later, confirming it is recorded. Our
    own windows are recorded as they are: "maximum coverage wins".
  - Postponed by the owner: end-to-end tests with cameras (no VM
    framework offers a camera; a camera extension inside the VM is the
    likely route).
- **Amended after review (2026-12-03), the architect's rulings, not
  the owner's:**
  - A screen file starts with the frame held from before the common
    start, so its first frames, up to about 0.2 s, show the starting sign: recorded
    as is, by the owner's "maximum coverage wins".
  - An audio file's shortfall at Stop (its sound ending before the stop
    moment) is treated like a gap while recording: above the gap
    tolerance (32 ms) it is told by an `audio input gap` event whose
    `at` is the stop moment and `length` the shortfall; within the
    no audio time (10 s) it is padded with silence, in pieces of at most
    `RecorderValues.stopPaddingChunk` (1 s); beyond it the file ends at
    its last sound, so a capture stalled for an hour cannot cost
    gigabytes at Stop. A longer shortfall means the capture delivered
    nothing, as 10 s of delivered silence already ends the file by a
    "no audio" event. Nobody is told while recording (backlog item 57).
    The end-to-end checks fail on a gap of the system audio.
  - An input left out of the mix because its calibration no longer fits
    has its own Sync state, "calibrate again", not "out of sync".
  - A calibrated input taking over the reference leaves an uncalibrated
    anchor out of the guide track until it is measured against the new
    one (about 20 s): keeping it in would assume its delay. Its own
    file is not affected.
  - The system audio file's `recording.json` entry carries its delay as
    `systemAudioDelay`, audio inputs as `audioInputDelay`: one word per
    concept.
  - A calibration run prints failure lines and the error of a file it
    cannot read below the table; a recorded camera with no file gets a
    row and the run exits 3; a screen file that cannot be read affects
    only the system audio row ("a screen file could not be read:
    calibrate again").
  - An audio file a calibration run cannot read gives its row "no sound
    recorded: calibrate again" and the other rows are kept; camera rows
    and audio input rows are in number order; a recorded camera,
    microphone or system audio without a file gets a row (an audio
    source's says "no sound came: is it on?", as it delivered only
    silence); a source no longer wanted is left out. The system audio delay's names in code
    are neutral (`Calibration.delay(of:)`, `calibratedDelay`).
- **Found in the live check (2026-12-03):** the system audio capture
  left out our own process's sound, so it never heard the calibration
  tones (0 of 10). It now records our own sound too, by the owner's
  "maximum coverage wins"; the next run measured the system audio at
  -30 ms, 10 of 10. A live calibration run is the only test of this
  setting.

## D95: Our own files never stop a person (2026-12-03)

- **Status:** in force; the owner's yes to a principle change.
- **Context:** the owner, 2026-12-03, trying the calibration: "for a
  noob-friendly software resilience means never stumbling over a bad
  config or internal data. Either we gracefully read what we understand
  or move it aside and start over." Then, each file had its own
  handling: `settings.json` kept what it understood but left a file
  that is not JSON in place; `calibration.json` became unreadable on one
  bad value, recordings ran uncalibrated and calibrating was refused
  until someone deleted the file (D94); a damaged `state.json` showed an
  alert at every start, for good.
- **Decision:** a new engineering principle, "Our own files never stop
  a person": a file we wrote and read back keeps every part it
  understands, a bad entry is dropped and named once, a file that cannot
  be read is renamed aside and we start fresh, told once in plain words.
  The owner's answer to the check question (a hand-edited calibration
  value, the one-time note not read: that camera recorded uncalibrated,
  the others calibrated): "yes, our own files never stop a person".
- **Consequences:** D94's "a calibration file with a value outside
  these ranges cannot be read" is replaced: such an entry is dropped and
  named once, and the next calibration run replaces it. `state.json`
  and a `settings.json` that is not JSON are renamed aside. "Fail early
  and loudly" stays for what a person gives us and for the system.
- **Built (2026-12-03):** the three files are read per entry; a
  settings or state file that is JSON but not an object is set aside
  too; a dropped state entry is rewritten out of the file, so it is told
  once; the aside name's timestamp is in local time. D44's "no repair
  on read" for the settings file holds except for renaming aside a file
  that is not a JSON object.
- **Tightened after review (2026-12-03), the architect's, within the
  owner's yes:** the rule covers the three files beside the settings,
  not a recording's files; "Fail early and loudly" names it as its one
  exception. Every damage sets the original aside, also a dropped entry,
  before the cleaned file is written, so it is told once and its raw
  entries are kept; the aside name is `<name>.set-aside-<stamp>` for
  every case. Any read failure of an existing file sets it aside, the
  settings file's too; a settings key not understood stays as D44 has
  it (named, the file not rewritten on read). The notes are told on
  screen (an alert at the app's start, standard error for a command)
  and in the log (the recording log during a recording).
- **Settled in review (2026-12-03), the architect's:** the original
  is written aside, not renamed, when a cleaned file replaces it, so a
  live file always exists (a full disk once left none); it is renamed
  aside only when it cannot be read; if it cannot be set aside, nothing
  is written over it. The app's start alert tells only set-aside files;
  a settings key or value not understood is named on standard error and
  in the log and left in the file until a person's next save. Unknown
  top-level entries of the state or calibration file are named only when
  the file is cleaned for another reason, and a save writes only what
  this version understands.
- **The shown time (2026-12-03), the owner's ruling** ("yes, time from
  common start"): the recording time shown to a person (the status
  line, the status window, "Recorded N s")
  counts from the common start, 0 before it, taken at the stop request
  for the summary, as `--duration` does. `recording.json`, the
  recording log's offsets and the timeline file stay on the clock from
  Start; the timeline marker's recording length too, as the timeline
  places the files on that clock. The starting sign is on a solid dark
  panel: the translucent one was nearly invisible on the owner's
  screens.
- **Basic and full calibration (2026-12-03), the owner's design**
  ("IMHO we have 2 levels: basic and full ... treat full calibration as
  an upgrade ... without a regression ... when people don't use full
  calibration"; signed off: "yes, build the basic/full mode"):
  - Basic calibration is what every recording does on its own (the
    common start, the stop moment, the audio inputs lined up live in
    the guide track); full calibration adds a calibration run's
    measured delays, applied in the files, per source. "Calibrated"
    means on full calibration.
  - The start window's button is "Full calibration…", shown whenever a
    camera, an audio input or the system audio is recorded: green when
    every measurable source is on full calibration, yellow when a
    camera's setup changed, otherwise untinted, never red; its
    mouse-over opens with the owner's "Basic sync is on. Full
    calibration lines up audio and video for optimum lip sync."
  - `msr check` and `msr list` give the level per source and a summary;
    `recording.json` gives each camera and audio file `"calibration":
    "basic"` or `"full"`; the recording log names each source's level
    at the start.
  - With the laptop's lid closed (`AppleClamshellState`) the built-in
    camera and microphone are left out without a problem shown, and
    join when it opens (the owner: "This is normal usage and shouldn't
    look like a problem").
  - `msr calibrate` exits 0 once the run completed and saved, whatever
    was measured, 1 when not ready, 3 when the run failed (the owner:
    "strongly against encoding stuff in exit codes"); the calibration
    file is the machine-readable result. `--debug` works with every
    command; `msr calibrate --debug` keeps the run's recording and
    prints what it found per source.
  - Found by the owner in Resolve: video files ended a frame apart, as
    each took its own stop time. The stop moment is now told to every
    capture at Stop, and every video file's last frame is the last tick
    before it.
- **Flash detection (2026-12-03), found in the owner's try-out:** the
  Logitech BRIO, a sheet of paper held in front of it, saw every flash
  but none was found: its auto-exposure spreads a flash's rise of about
  0.1 over 2 to 3 frames, and the rule needed a one-frame jump of half
  the brightness range. A flash is now the largest rise of at least
  0.04 within 3 frames in its search window, timed at the first frame
  at least halfway up. Replayed on the owner's `msr --debug calibrate`
  run of 2026-12-03 14:52 (Europe/Berlin), whose files the run kept:
  BRIO 10 of 10 at 47 to 74 ms, Osmo 10 of 10 at 165 to 214 ms, with
  the window below too (the old rule, live: 0 and 4 found). The committed
  BRIO fixture, a run at 14:39 with flashes rising as little as 0.02,
  gives 8 of 10 found, 7 agreeing, 70 ms.
  The flash search window opens at most a frame before the aimed time,
  as no camera sees a flash before a screen shows it (a page moving
  just before a flash outbid it once); a rise is no proof of a flash,
  the 6-of-10 agreement is what protects the value.
- **Review rulings (2026-12-03), the architect's:**
  - "Basic sync" is the one term for what every recording does on its
    own; `recording.json` keeps `"calibration": "basic"`. A source's
    state is its calibration level, the button's and summary line's
    the calibration summary.
  - With the lid closed only the internal microphone (by its UID) and
    the built-in camera are left out; a headset on the jack stays
    recorded. The lid closing and opening are events in
    `recording.json` and the log, neither a problem.
  - Every video file ends at the last tick before the stop moment,
    never before its own start; a calibrated camera's capture runs on
    at Stop for its picture delay and a margin, as the audio inputs do,
    so its last picture is not a repeat.
  - An audio input that hears no calibration tone while another input
    of the same run is calibrated is kept in the calibration file as
    not measurable (a dock's line-in hears no speaker), and no longer
    keeps the button from green. A run that hears nothing anywhere (a
    muted output, headphones) writes nothing for the microphones, and a
    not-measurable entry never replaces a measured delay.
  - A save never writes over a damaged original that could not be set
    aside (D95).
  - The wizard's camera preview opens each camera as the recording
    does, in its format only when the recording sets it, and takes its
    shape from the camera (the owner: "better would be to accept what
    the camera reports"); the button's mouse-over is one short line per
    source, as a tooltip wraps.
- **The calibration keeps rolling (2026-12-03), the owner's design**
  (signed off: "yes"), after the wizard's own camera preview showed
  the DJI Osmo, reporting itself in portrait, as a small boxed picture
  and the calibration's restart of it then failed: "why not use the
  same orientation detection that the recorder has for the wizard? ...
  best probably to just keep rolling between wizard and calibration.
  IMHO the wizard should reuse as much as makes sense from the recorder
  instead of reinventing wheels". Opening the wizard starts the
  calibration run's recording, and its previews show the recorder's own
  camera captures, the orientation check (D76) included; Calibrate
  starts the countdown and flashes on the running recording; the
  analysis reads only from the countdown on; Cancel stops and deletes
  it. `msr calibrate` does the same: recording first, then the prompt,
  then the flashes. Debug is a global flag only, `msr --debug
  <command>`, as `--version` ("debug is debug whatever"), and in the app
  covers the wizard too: the run's folder kept and its detail printed.
  The instructions tell anyone whose camera faces them to hold a sheet
  of white paper in front of it (the owner's BRIO saw no flash without
  one, and calibrated with one).
- **Rulings on the rolling calibration (2026-12-03), the architect's,
  after review and the owner's try-out:**
  - Signals agree within one frame either way of the group's center,
    the delay still the group's median and 6 of 10 still needed: a
    camera file's frames are on the recording's 1/30 s ticks while the
    flashes come at any moment, so one camera's delays spread over a
    whole frame plus its own wobble, and the half-frame rule split the
    owner's BRIO 5 to 5 between two neighbouring frames (run 19:09,
    flashes found at +0, +33 and +67 ms around one delay).
  - The preview part of a calibration run ends after 10 minutes (about
    6 GB an hour of throwaway recording otherwise), and on low disk
    space; quitting the app ends a run and deletes its folder.
  - A run cancelled after its last flash writes nothing; Ctrl-C in
    `msr calibrate` exits 130 (SIGTERM and SIGHUP too) and prints only
    "Stopping the recording and finalizing the files…", as `msr record`
    does.
  - `--version` is a global flag beside `--debug` (the owner expected
    it); a flag after the command says it goes before it. With debug on,
    the wizard's kept folder is a link that opens Finder (the owner).
- **A flash is the first rise far enough (2026-12-03), the architect's,
  from a live run:** the owner's BRIO facing the room (19:41) showed
  every flash rising about 0.05 some 0.07 s after its aimed time, then
  its auto-exposure dipping below where it started and rebounding as
  far about 0.25 s after; the largest rise picked the rebound for half
  the flashes, and the votes split. A flash is now the first rise of at
  least 0.04 within 3 frames in its search window (else, for the debug
  line, the largest); the run's luma series is a test fixture. The
  same 10 flashes now agree on 73 ms (pinned to 1 ms by the fixture's
  test; 9 of 10 with the guard below).
- **Tightened after review (2026-12-03), the architect's:**
  - The one-frame-either-way agreement holds only for measurements on
    the recording's frame grid: camera flashes, and the system audio,
    whose tones are measured against the screen files' flashes. A
    microphone's calibration tones are found to the sample and keep half
    a frame either way, so a microphone spread over 60 ms is refused.
  - A rise is a flash only if its top is at least 0.04 above the
    brightness just before the search window: a camera's auto-exposure
    rebound only climbs back and never counts (a flash whose own rise
    is 30% weaker than its rebound was otherwise timed at the rebound,
    190 ms wrong). On the 19:41 fixture one marginal flash is now
    refused (its top 0.039 above): 9 of 10 at 73 ms. A rise is taken as
    far as it climbs within 3 frames from its start.
  - The 10-minute limit is the wait limit: in the wizard the preview
    stops; at `msr calibrate`'s prompt it says "Stopped after 10 minutes
    at the prompt." A quit sent to `msr calibrate` (at logout) ends its
    run as Ctrl-C does.
  - Correction: with all 10 flashes the 19:41 fixture agrees on 74 ms;
    73 ms is the median of the 9 the guard keeps.
- **A camera's flash is measured on the regions that see it (2026-12-03, the architect's, on the owner's "keep refining till it is truly noob friendly"):**
  - With the cameras facing a person in a lamp-lit room, the whole picture's brightness rose 0.02 to 0.04 per flash and every flash was refused, though the part of the picture facing the screens rose 0.12 to 0.29 (the owner's 20:54 run).
  - Each camera frame is read as a 16×9 grid of regions. Regions are chosen by their median flash rise over their own rise needed, keeping those at half the best or more, the whole picture when it does better; the flash rules then run on the chosen regions' mean. The median over all flashes keeps movement at one or two flashes from choosing a region; the 6-of-10 agreement within a frame stays the guard.
  - The rise needed follows the camera signal's quiet rise (the 99th percentile of its 3-frame rises outside every flash's search window): 4 times it, at least 0.01 and at most 0.04. The cap is deliberate: the BRIO's auto-exposure and a moving page make its "quiet" frames anything but quiet, and an uncapped rule refused every earlier BRIO fixture. So the rule is never stricter than before; only a still camera's clean small step now counts.
  - Paper is now the fallback the result names, not the first instruction. Raising the screens' brightness for the flashes was considered and left out: macOS has no public way to set an external screen's brightness, and a crash would leave it raised.
  - Live, 21:13 to 21:34 Europe/Berlin, cameras facing the lamp-lit room without paper: the BRIO 10 of 10 in all six runs (75 to 96 ms); the Osmo 10 of 10 in two of three runs on the final rule (186, 196 ms). In the third it saw only 2 clear flashes (a rise of about 3 grey levels, as large as its noise) and was refused, which is the intended outcome there; its text now says "saw too few clear flashes".
- **The calibration texts, signed off by the owner (2026-12-03, "yes, OK like this"):** the wizard: "Point the cameras at you or at a screen, as you would for a recording. … If a camera saw no flash, hold a sheet of white paper in front of it and calibrate again."; the countdown: "Please stay quiet. Keep still, and keep the cameras still." (movement in the picture is the main cause of a refused camera); a camera that saw no flash: "turn it so it sees a screen, or hold a sheet of white paper in front of it"; a camera with too few clear flashes: "saw too few clear flashes: hold a sheet of white paper in front of it and calibrate again". They replace the texts of the earlier sign-off.
- **A region counts only when it follows the flashes (2026-12-03, the architect's; supersedes the region choice two entries above):**
  - A review showed that choosing regions by their rise near each flash measured how restless a region is: with continuous movement in the picture and no flash at all, about 1 run in 7 was saved as calibrated at about 17 ms. A wrong delay saved as calibrated is the worst outcome, worse than a refusal.
  - Now a region counts only when, at one common delay tried frame by frame over the search window, at least 6 of the 10 flashes make it rise at least its own quiet rise within 3 frames, to a top that far above the frame before the window with no dip that far below it on the way (an auto-exposure rebound is no flash). Movement, flicker and another screen do not follow the irregular flash train at one delay. Of the regions that follow, those at least half as clear as the clearest are used, or the whole picture when it follows and is as clear; when nothing follows, the camera is refused ("saw no flash"). Timing is unchanged: halfway up, 6 of 10 agreeing within a frame, the rise needed 4 times the quiet rise between 0.01 and 0.04.
  - Chosen against a simpler rise-over-noise choice and a plain match with the flash train, by simulated scenarios (noise, restless and drifting regions, flicker, another screen, auto-exposure overshoot, a person stepping, 500 runs each) and the five real fixtures: it alone gave no wrong delay in any scenario while keeping every fixture's value. The old whole-picture rule gave 7 wrong in 500 where most of the picture moves together.
  - Live, 22:12 Europe/Berlin, cameras facing the lamp-lit room without paper: the BRIO 66 to 75 ms in all three runs, the Osmo 183 and 186 ms in two, refused in one (1 of 10).
- **A test camera and a delayed test microphone in the end-to-end VM (2026-12-03), the owner's sign-off ("the VM design is sound … Of course I'd want you to setup a 'good' test VM!") and the architect's rulings on the owner's questions:**
  - Why: without ground truth the calibration's quality cannot be proven. Fixtures and live runs know no true delay, simulations skip the real path (capture, timestamps, reader, files, applying the delay), and every rule tuned against a few recordings latches on to them. The same scenarios, judged only from outside (files, `calibration.json`, `recording.json`, exit codes), are the first quality gate for later simplification: the same seeds must give equal results before and after.
  - A CoreMediaIO camera extension, "MSR Test Camera" (USB, so auto mode records it) and "MSR Test Camera Virtual" (virtual, to prove it is left out), installed only in the VM image; its frames come from the end-to-end driver: the VM's screen delayed by a known picture delay, plus scene effects. The image build approves the extension itself by editing the VM's system-extension database (the owner: approved).
  - A microphone with a known audio input delay: the driver relays the VM's sound output, delayed, into a second loopback input.
  - Delays and scene effects are drawn at random per run from a logged seed (the owner: "vary the camera and microphone delays to prevent tests latching on to fixed test data"); `--seed` replays a run.
  - The property every calibration scenario checks: each source's saved value is within a frame (camera) or half a frame (microphone) of its true value, or refused; a wrong value saved fails, whatever else passes. A fuzz scenario runs several calibrations per boot with motion, flicker, a reaction after each flash, a lagging second picture, exposure overshoot, dark and lit scenes, noise, low level and silence.
  - The existing auto-mode scenarios record the test camera too. Built in this PR, on its own branch merged in once reviewed.
- **A locked screen is not ready (2026-12-04, the architect's):** `msr calibrate` on a locked screen, refused before the recording or as the flashes are to start, exits 1 (not ready), not 3: 3 means the run failed (it could not record or save), and a locked screen is a missing precondition. Found when a night-time live run met the screen locked.
- **The camera flash rule as it stands after three review rounds (2026-12-04, the architect's; supersedes the details of the two region entries above):**
  - The quiet rise is measured between the flashes only (the lead before the first and the screens' return after the last are left out; they had set the old threshold), at the 95th percentile, with no cap: the rise needed is 4 times it, at least 0.01. The 0.04 cap recorded above is gone: its evidence was that run-end artefact. So the faint Osmo run of 21:25 calibrates at 198 ms, 10 of 10, and its refusal recorded above as intended was not.
  - A region follows the flashes at the earliest delay where at least 6 of the 10 rise the rise needed within 3 frames, halfway within 2, to a top that far above the frame before, without dipping more than a quarter of the rise needed, and fall at least halfway back within 4 frames (a flash lasts 0.1 s; a person reacting stays changed); and no flash rises a quarter as far as the flashes' own at any delay more than 3 frames away. The earliest following parts are used, not the clearest: screen light is the earliest thing that follows a flash. The camera is refused when a later part follows more strongly or a fainter part follows earlier, and the timing must agree with the following delay.
  - Each refusal says what happened: no flash seen, the flashes at two delays, the flashes uneven, too few flashes at one delay; the wording is the owner's to rule (asked 2026-12-04). "saw too few clear flashes", signed off above, became "saw too few flashes at one delay", as the flashes can be clear yet spread in time.
  - Known limits, recorded rather than closed: a reaction shaped exactly like a flash (rising and falling within 0.13 s at a fixed delay) by a camera that sees no screen light at all, and a camera seeing only a display that lags its screen file (a TV not in game mode): the display's lag is then measured as picture delay. Wrong rows in the reviewers' simulations fell from 2,633 (round 1) to 877 (round 3), nearly all in the first of these.
- **The test devices as built (2026-12-04, the architect's, amending the test-device entry above):** the driver writes the test camera's frames through a third device, "MSR Test Camera Feed" (writing into the camera's own device made the recorder see it as used by another app). The delayed test microphone is the VM's system audio, read by a tap and played into BlackHole 2ch after a known relay delay, not a second loopback device: the VM's only output counts as built in, so the calibration tones play. A microphone's true value is its reference run's saved value plus the change in relay delay (only the recorder knows when it aimed its tones); the recording after the calibration checks the absolute line-up. In the `calibration` scenario a refusal fails too, as the recording needs both values; in the fuzz only a wrong value fails. First results: microphones within 0.1 ms of the truth every time; it found a recorder bug at a camera file's start (repeated, then skipped frames) and one wrong camera value under a reaction effect.
- **Correction (2026-12-04, the architect's):** the entry above says the timing must agree with the following delay; at 08b6dea no check does (round 3 removed the `near` restriction, which carried it). It is restored in round 5 as a check of its own: a camera whose agreed delay is more than a frame from its following delay is refused. Every frame-count threshold that compares frame-time differences is placed between whole frames, as a comparison at exactly one frame was decided by float rounding (a fainter follower one frame earlier: 277 calibrated, 123 refused of 400, by the file's start alone). The test-device entry above records work on the `vm-test-devices` branch, merged into this PR once reviewed; until then it describes that branch.
- **Picture delay against the screen files (2026-12-04, the architect's, on evidence; rounds 5 and 6):** a camera's picture delay is the median of each flash's time in its picture less the time the earliest screen file shows that flash, as the system audio's delay already was, not less the flash's aimed time. The screen files show a flash 16 to 65 ms after its aimed time, unevenly from flash to flash (the owner's DELL and Wacom, 2026-12-03 20:54 and 21:25), and the VM's test camera, judged picture against picture, showed the saved delays too long by that lag. Against the screens the owner's two runs agree: BRIO 66.7 ms, Osmo 166.7 ms in both (against the aimed times 86/92.3 and 186/198 ms). Search windows, the quiet rise and the following delay stay on the aimed times. A camera with no screen file, or an unreadable one, is not calibrated. Also: a camera whose agreed delay is more than 1.25 frames from its following delay is refused (`flashesAtTwoDelays`); the first followers are those within 1.25 frames of the earliest; a fainter follower may lead the chosen brightness by at most 0.75 frames (was 1: blinks leading by exactly one frame were saved wrong, 40 of 300 in the blink lab, now 0; the owner's recordings lead by at most 7.5 ms). Every such limit sits between the values two frame-timed medians can differ by. Known limit, accepted as quality over coverage: a camera whose rolling shutter reads out over half a frame or more can be refused as `saw the flashes at two delays` (lab: 2,027 of 3,600); none of the owner's cameras shows it. `msr calibrate`'s ready check gains the line "Screen unlocked".
- **Correction (2026-12-04, the architect's):** the entry above says two following delays differ by whole or half frames and every limit sits between such values. That holds only for aimed times on the recording's ticks; real aimed times are off them, so two brightnesses following different subsets of the flashes differ by any amount (review of 590e83d: 2 of 60 lab runs kept a reaction's delay with a lead of 0.57 to 0.73 frames). The 1.25 and 0.75 frame limits stay, safe against float rounding at any file start; what they are claimed to sit between is reworded, and a test with aimed times off the ticks pins them. Also ruled from that review: a screen file's flash counts only within 0.15 s after its aimed time (a late screen file otherwise shifted a camera's delay unrefused); a camera is refused when the screens' flashes are more than 1.25 frames apart at their median, as which screen it sees is not known; the test devices' truth is additionally bounded by the feed's own delay. The VM branch's recorder fixes, recorded in recorder.md, are: a camera keeps its late frames (`alwaysDiscardsLateVideoFrames` off, reversing the earlier setting: frames waiting while the file's writer was made were lost and ticks repeated), a private aggregate (Core Audio's own, made when `msr` plays a tone) is no audio input, and a held frame is timed no later than its arrival (a screen file otherwise started a tick late).
- **Correction (2026-12-04, the architect's): the test devices as merged.** The `vm-test-devices` branch is merged into this PR. Its truths differ from the "test devices as built" entry above: a camera's true picture delay is read picture against picture (the camera file's frame showing each feed frame's flash less the screen file's flash), bounded independently by the feed's own frame stamps and by the feed's screenshots; a microphone's truth is the relay delay plus the tap offset measured in each run (the process tap hears the output about 21 ms after it plays, varying per device start), with no reference run; a run whose VM audio shifted mid-run is not judged; and lip sync is checked against macOS's presented flash time (the display link's target time where none is reported, as in the VM), never against the recorder's own files. A screen file's flash counts up to 0.1 s after its aimed time (ruled after the review found 0.15 s let a screen file 0.1 s late calibrate a camera wrong); a screen file late by less than about 0.1 s less its real lag remains a known limit. The rig also found two use-after-free crashes, fixed: the lid watch and the screen-change callback handed macOS an unretained pointer.
- **The owner's sign-off on the result texts (2026-12-04):** "the texts are OK" for `saw too few flashes at one delay: hold a sheet of white paper in front of it and calibrate again`, `saw the flashes at two delays: keep still, keep a second screen out of view and calibrate again`, `saw the flashes unevenly: keep still and calibrate again`, the slow-camera addition (`; at 24 frames per second it may not calibrate`, the camera's rate to a tenth), `the screens flashed too far apart: calibrate again` and `the screen files show too few flashes: calibrate again`.
- **Design docs for a new invention (2026-12-04, the owner's):** a design that is a new invention (the calibration rule, the VM test devices) is documented as a brief, human-friendly text of at most 300 lines, then, below a horizontal rule, an appendix with the full technical detail, including the hypotheses put up and how each was proved or disproved and the approaches tried and ruled out, "as a warning to not waste time on them again". This amends `docs/design/README.md`'s "not a narrated history" for such docs: the appendix is the one place they carry history. Written as `docs/design/calibration.md` and `docs/design/vm-test-devices.md`; `vm-test-devices.md` is the authority on the test devices, `end-to-end-tests.md` points to it.
- **A camera with no screen file (2026-12-04, the owner's):** says `the screen recording failed: calibrate again`, not `no screen recorded to compare with`: a camera is recorded only with a screen (the recording resolution None records neither), so for it no screen file means every screen recording failed. The system audio keeps `no screen recorded to compare with`, true for an audio-only recording. The owner: "OK, better".
- **The clap test on the screen-file reference (2026-12-04, 15:13 Europe/Berlin, the owner's Mac):** after a calibration in a lit room without paper (BRIO 33 ms, Osmo 167 ms, system audio -33 ms, Osmo microphone 590 ms, Razer 19 ms, BRIO microphone 33 ms; the CalDigit input heard nothing, nothing plugged in), the owner clapped 4 times in a normal recording. The three microphones agree on each clap within 5 to 15 ms. In both camera files the frame-to-frame picture change, measured over the whole picture, peaks in the frame before the hands meet, for the BRIO about a frame before the sound, for the Osmo about half a frame before, at all 4 claps: both cameras are within a frame of the sound. Camera-to-microphone lip sync on the screen-file reference is verified within a frame on the owner's hardware; finer than a frame this method cannot tell. Also from it: the wizard's camera preview is shown from its first frame on, no longer in the format's shape first (the owner saw the Osmo as a tall black box around a wide picture).
- **The VM rig's eighth round (2026-12-04, the architect's, merged at 87d00bc):** lip sync in the VM is judged against the test camera feed's first screenshot showing the flash (back to back, 68 to 78 ms apart, from 50 ms before to 150 ms after each flashing click), less the sound's played time, with a tolerance of the camera tolerance plus that spacing; the display link's time, 45 to 65 ms earlier than the pixels in the VM, is only logged. A calibration run whose relay stamps slipped more than half a frame does not judge its microphone: accepted, as the evidence is the relay's own stamps, independent of the recorder (every wrong microphone value outside a fault run had slips of 24.6 to 104.6 ms; fault c's 0 to 12.3 ms, still caught). Every planted fault a to g goes red, f and g judged. The host-load gate's busy path fired for real (load about 93, exit 3 after 607 s). Ruled: a fault-free run that is red because the VM's audio failed (silent recording audio, or "too few judged" after a mid-run shift) stays red; it is not counted as "not run", since the rig cannot yet tell a VM audio failure from a recorder losing sound (the recording now logs how many sounds the relay heard and copied, to settle it). Open, the owner's to rule as it loosens a check: camera against screen fails some fault-free runs by about a frame (−100 ms with the camera placement at 0), from the frame tick's placement, the screen file's lag moving between calibration and recording, and the saved delay rounded to frames; proposed: correct by the lag change and allow 2 frames, the strict per-frame placement bound guarding the recorder.
- **The final review's fixes (2026-12-04, the architect's, on PR #37's top-tier review of 590e83d..b625fd5):** a camera's flashes against the screen files agree within 1.25 frames (`agreementOfCameraFrameTimes`), not one: both sides are on frame ticks, so two delays a frame apart differed by a frame give or take float rounding, and whether they agreed depended on the file's start (a 5/5 split over adjacent frames was refused in about 4 % of starts; no value was wrong). The system audio and the following delay keep one frame, as they compare against times off the ticks. The known limit of a screen file late by under 0.1 s is pinned by a test stating the short value it saves. In the VM: a microphone is skipped for "the VM's audio shifted" only with the rig's own evidence (the relay's stamps slipped, or the tap offset moved or went unheard), else judged; a shifted click in the recording is judged, not skipped (fail closed: the relay does not run during the recording, so nothing there can corroborate); lip sync's window is one-sided (the feed sees the flash late by up to its screenshot spacing, never early) and not judged when that spacing exceeds 0.1 s; a refusal in the fuzz's clean run 0 fails. A screen-change watch that cannot register and an audio relay that cannot find its own process now report it instead of carrying on.
- **Correction (2026-12-04, the architect's), to "The final review's fixes" above, after the delta review of b625fd5..40cd6a7:** the audio relay does run through the recording after `calibration`, so the reason given for judging a shifted click there was false. The recording now gets the calibration runs' rule: the driver keeps the recording relay's slips and its tap offset after the recording, and a shifted click is skipped as the rig's only on that evidence, else judged (a wrong line-up fails). The rig's evidence for a shift is a slip over 1/60 s or a tap offset moved by more than 1/60 s (or unheard), not by 0.5 ms. The camera's agreement against the screen files is no longer "within 1.25 frames of a member", which chained delays over three adjacent frames (2, 3 and 4 frames agreed 10 of 10): an agreeing group spans at most 1.25 frames from its lowest to its highest member (`spanOfCameraFrameTimes`), so at most two adjacent frames. Ruled for quality over coverage. The owner's Osmo, lamp-lit, faint recording (delays 5, 6, 5, 5, 5, 4, 5, 5, 5, 5 frames) now agrees 9 of 10, its delay unchanged at 166.7 ms. The system audio, the microphones and the following delay keep their windows. A screen watch that cannot register is told as a problem, "Changes of the screens not followed", and the recording goes on.
- **Rulings on the delta review of 40cd6a7..c19cb47 (2026-12-04, the architect's):** a camera whose two largest agreeing groups are equally large at different delays is not calibrated (`Agreement.ambiguous`; the row reads "saw too few flashes at one delay"): before, sort order kept the lower group, an arbitrary edge. The system audio and the microphones keep their rule. A screen watch that cannot register is told with the audio inputs' call to action: start again and report it, the red line, and the report offer at Stop, as losing screen changes breaks a main use case. In the VM: a relay slip over 1/60 s during the recording alone also skips the recording's click line-up and lip sync as the rig's (the recording now gets the calibration runs' rule fully, counting only the recording's own slips); and when the last calibration run's microphone is skipped on the rig's own evidence, the `calibration` scenario makes up to 2 more calibration runs before the recording, each judged like any other, so a VM audio slip does not leave the recording with nothing to judge. The 1.25-frame and span rules postdate the owner's 15:13 live calibration; live agree counts on them are not yet measured.
- **Correction (2026-12-04, the architect's), to the rulings above, after the delta review of c19cb47..8c4308b:** two equally large largest camera groups are ambiguous only when their medians lie more than half a frame apart; compared exactly, float rounding at some file starts refused right values of the owner's Osmo shape (one flash a frame early, one a frame late: 9 of 10 at the middle frame). The extra calibration runs are made only when the last run's microphone was skipped for the relay's slips, a shift with the rig's evidence, or a varied relay delay with its sounds heard, and never once the scenario has failed; a relay that copied nothing or a tap that heard nothing still fails as before, as that can be `msr calibrate` playing no tone. This amends the eighth round's "a fault-free run red because the VM's audio failed stays red": such a run still never counts as not run, but no check is dropped and every extra run is judged, so a scenario red only for a rig-skipped last microphone can now go green on an extra run. A marks helper failing after the recording is a failure of the rig's, not a detail line.
- **The VM rig, after the delta review of 8c4308b..fdec113 (2026-12-04, the architect's):** a calibration run whose relay copied no sound fails the scenario instead of being skipped, as with the marks heard just before it, it can be `msr calibrate` playing no tone. In the `camera` scenario, a repeated or skipped frame fully explained by feed frames the feed's own record says it did not send is the rig's, a detail line, not a failure (the end-to-end run on fdec113 failed on one such frame, 375 of 377 sent, the recorder having done exactly the right thing); anything else stays a failure, and a feed that left more than 2 % of its frames unsent fails as "too few frames sent". The extra calibration runs are one term, "extra run", in the glossary.
- **Correction (2026-12-04, the architect's), to the entry above, after the delta review of fdec113..691f39d and the end-to-end run on 691f39d:** the 2 % guard on unsent feed frames counts every frame the excuse relies on, those the feed skipped when it fell behind included (it counted only frames sent and missed them); the nth repeat of a frame is the rig's only if the n feed frames after it all went unsent, and a repeat followed by the very frame the feed calls unsent fails. A calibration run whose relay copied no sound is the rig's (a skip, never an extra run) only when that run's system audio file shows the calibration tones, i.e. `msr calibrate` played them and the VM's tap missed them; otherwise it fails (the run on 691f39d: run 5's tap heard nothing).
- **Correction (2026-12-04, the architect's, final), to the entry above:** a calibration run whose relay copied no sound is always a failure, never the rig's: the only evidence that `msr calibrate` played its tones would be the recorder's own system audio file, and "the rig's" needs the rig's own evidence (the glossary); the rig cannot yet tell a deaf VM tap from a recorder playing no tone, so such a run is red. This rule changed three times on 2026-12-04; it is not reopened without new rig-side evidence. A frame in the camera file showing a feed frame the feed's record says it did not send fails (the file contradicts the record).
- **CI on a 3-core runner (2026-12-05, the architect's, PR #37):** a calibration run's files are read on a dispatch thread, never on Swift's cooperative pool: reads blocking every pool thread never finished, and CI hung at its 20-minute limit (`msr calibrate` reads one file at a time and never met it). The five simulation suites run serialized together in `Simulations`, holding one pool thread, which revises the PR #34 choice not to serialize the audio delay invariants: on its evidence then they took 294.6 s on CI in parallel; PR #35's FFT fix brought that to 82.0 s, which made serializing affordable; serialized they take 139.9 s on CI, and yielding after each case, that choice's remedy, failed for the new flash signal suite. The cost: the serialized chain sets the CI test run's length (295.9 to 389.7 s). Where tests go: `docs/working-on-this-mac.md`, "Running the tests"; evidence: `docs/troubleshooting.md`.
- **Each file against the truth (2026-12-05, the owner's, PR #37):** the recording after `calibration` in the VM judges the test camera's file by every flash's feed frame against the feed's stamp less the picture delay (1 ms early to one frame late; a flash whose feed frame the file never shows fails), no longer by the median, and the screen file by its lag behind the feed's screenshots (two frames); the camera's flashes against the screen file's are only reported. Two live calibrations on the owner's Mac showed the screen files lag the aimed flashes by +17 to +57 ms, changing per flash, so comparing two measured files carries a frame of screen capture's noise; against the truth nothing is loosened and the camera check is stricter. Supersedes the open proposal of appendix C, 25 in `docs/design/vm-test-devices.md` (correct by the lag change and allow 2 frames).
- **Correction (2026-12-05, the architect's, after the delta review of 855bda9), to "Each file against the truth":** only the flashes whose feed frame lies within the camera file's frame counters are judged (the feed runs before and after the recording), at least 3 of them; the screen file's lag counts only the flashes the feed saw while it recorded, and fewer than half of those in it fails, which the removed camera-against-screen line-up used to catch. "Stricter" is nominal: per flash and the median differ only when a repeated or missing frame lands on a flash.
- **A camera's delay measured on capture times, between frames (2026-12-05, the architect's, on the owner's sign-off of the capture-time and sub-frame designs, PR #37):** a calibration run's recording keeps each video frame's capture time in its manifest (`frameCaptureTimes`, calibration runs only), and calibration measures the cameras and the screen files on those times, not on the ticks that show the frames; a camera's flash is timed where its brightness crossed halfway up, between the frame before and the first frame at least halfway up (`halfwayCrossing`), a screen file's at its first frame halfway up, as its frames jump. Why: a frame waits 0 to 33 ms for its tick, a different wait each run, and it went into the saved delay. Evidence, the owner's Mac, 8 unattended runs each (2026-12-05, 18:19 to 18:29 and 20:55 to 21:06 Europe/Berlin): on ticks the BRIO's saved value flipped between 33 and 67 ms and the Osmo's between 133 and 200 ms, 3 of 16 values refused as "two delays"; the bar set before measuring was the per-run median repeating within 10 ms across runs. On capture times at whole frames it spread 16 ms (BRIO) and 19 ms (Osmo), missing it; between frames (measured offline on the same 8 recordings, a region choice of its own) 5.0 ms (BRIO, 24.5 to 29.5 ms) and 12.5 ms (Osmo, 140.1 to 152.7 ms). The app's own rule is proven by a new live batch against the same bar before ready. Values drop by about half a frame against the tick-timed ones (a frame that jumps all the way up is timed halfway from the frame before): the owner's room fixtures 13 to 23 ms lower, the Osmo of the 20:54 run (`RoomFlashSeries`) now 9 of 10 agreeing, as its delays between frames span more than 1.25 frames. The agreement rules are kept as they are. Known limit, unmeasured: how a frame's exposure time shifts its halfway crossing (estimated at up to about half a frame between a short and a full-frame exposure, not measured).
- **Correction and rulings (2026-12-05, the architect's), to "A camera's delay measured on capture times, between frames", after its review (c973cf2..63227c5):**
  - The bar, stated plainly: between frames, measured offline on the first 8 runs, the Osmo spread 12.5 ms, missing the 10 ms bar; only the BRIO met it. The app's own rule was then run live, 8 unattended runs on the owner's Mac (2026-12-05, 22:37 to 22:49 Europe/Berlin, 63227c5): all 16 values calibrated, none refused; the BRIO 25.2 to 30.6 ms (spread 5.4 ms, 10 of 10 each), the Osmo 138.7 to 149.0 ms (spread 10.3 ms, 9 of 10 in the first run, else 10 of 10). The BRIO meets the bar; the Osmo misses it by 0.3 ms, its first run the lowest. Timed on the ticks, the same runs read the BRIO at 33 or 67 ms and the Osmo at 133 or 167 ms. Kept: the spread is a third of the tick-timed one, no value is refused, and every Osmo value lies within a third of a frame of the others.
  - The system audio's delay moves too: it is measured against the screen files' flashes, now on their capture times, so it reads up to a frame (about half a frame on average) less negative than before. Ruled right: a frame's wait for its tick is the recording's placement, not a delay of the sound against the picture. Not yet measured live.
  - A screen file's flash stays at its first frame at least halfway up, with no interpolation: a screen file's frames jump at the moment the screen shows the change, so that frame's capture time is the flash.
  - The halfway crossing is not interpolated across a gap longer than 1.5 times the camera's own median frame interval (a frame dropped), no longer 1.5 frames of the recording, which left a camera slower than 20 fps never interpolated.
  - The end-to-end VM's camera truth for a calibration run is read on the run's capture times, the camera's flash halfway between the capture of the last frame before its feed frame and the first one showing it, so the truth and the saved value both leave out a frame's wait for its tick (on the ticks the saved value would sit about half a frame below the truth). On capture times a frame placed late moves neither; the per-flash placement check of the recording after `calibration` catches it. The VM run on this change is still to come.
- **The camera's agreement span kept strict; the VM's test camera paced like a real camera (2026-12-06, the owner's ruling):**
  - Found by a top-tier review of the VM run at e1af61c: the agreement span of 1.25 frames is unchanged, but on capture times it tightened in effect. On the ticks it admitted two whole-frame steps, about 67 ms of real spread across a run's flashes; on capture times about 50 ms. The owner's cameras pass it easily (the BRIO spreads 17 to 37 ms within a run). The VM's test camera spread 50 to 117 ms in every run, as its feed took at most 15 screenshots a second, unaligned with its frames: a clean run was refused (5 of 10 agreeing), right by the recorder's rule but a failure of the clean run.
  - Ruled: the span stays strict (quality first: refuse doubtful values). The rig is fixed, not judged more leniently: the feed takes one screenshot per feed frame, aimed half a frame before the screen time that frame shows, so a flash reaches the test camera 0 to 1 frame after the screen showed it, as a real camera's does. Rejected: a rig rule setting aside a camera run whose per-flash truth spreads (the truth is read from the recorder's own files, so the rule would re-run the recorder's acceptance rule and hide recorder faults); widening the span back to about 67 ms.
  - Proof bar, set before measuring: two VM runs in a row green in `calibration` and `calibration-fuzz`, every clean run calibrated and right; in every calibration run at least 8 of 10 flashes within the span; at least 28 screenshots a second; the VM's audio no worse than in the two runs before (relay slips, a relay that copied no sound). If the VM cannot hold 30 a second, stop and report; no rule is added.
- **Correction (2026-12-06, the architect's), to "The camera's agreement span kept strict":** the span is 1.25 frames, 41.7 ms, on capture times as on the ticks; "about 50 ms" was the reviewer's reading of three 16.7 ms steps of the VM's halfway crossings, not the span. With one screenshot per feed frame the test camera's flash comes the feed delay plus half a frame to one and a half frames after the screen showed it, a spread of one frame, not "0 to 1 frame after". The feed asks for each screenshot early by the median of how late the recent stamps came after their asking, as a stamp lagging its asking by more than half a frame would land in the next feed frame's slot; the run log counts the feed frames that showed no new screenshot, the measure of that alignment (the screenshot rate alone cannot show it).
- **Test layers: precision in synthetic files, plumbing in the VM; the relay's slip rule revised (2026-12-06, the owner's ruling):**
  - Each layer proves what it can: the synthetic file tests in CI (real movie and audio files with flashes and tones at known times, run through the app's real measurement) prove precision, the planted faults c (audio input delay +1 frame) and g (applied twice) included; the VM proves the plumbing on a real macOS with fake devices; the owner's Mac proves real-device repeatability. The VM no longer chases millisecond truth its stalling audio cannot give.
  - Found by a top-tier analysis of 5 VM runs (40 microphone runs: 26 judged, 0 wrong): 3 of 5 deaf relays drew a delay (21 to 30 ms) below the relay's own latency (30 to 44 ms); of 9 runs set aside for a slip, a shift or varied delays, 5 saved a value within 1.5 ms of the truth. The guest used 150 to 185 % of its 600 % CPU, so the stalls are not the guest's load.
  - Ruled: the relay's delay is drawn from 80 ms; a slip alone no longer sets a run aside (revising "A relay slip over half a frame means the test microphone's truth is off", appendix C, 22), only sounds' delays more than half a frame apart, in a calibration run and in the recording after it. Rejected for now: placing the relay's sounds by time stamp (not needed once the VM proves plumbing).
  - Proof bar, set before measuring: faults c and g planted turn the synthetic CI tests red (tests added if not); then two full VM runs green in a row on the final head.
- **Correction (2026-12-06, the architect's), to "Test layers", after the review of 18e1089:** "a slip alone no longer sets a run aside" holds for a run whose sound is where it should be. A run whose microphone's or click's sound moved (a shift) is still set aside as the rig's when the rig's own evidence backs it, a slip over half a frame or a tap offset moved or unheard (`AudioShift.rigMoved`), as before; without that evidence a shift is judged. The recording's check of the relay's sounds' delays counts only the sounds played during the recording, not the marks played after it. The synthetic CI tests also pin the system audio's delay (0.12 s, to the millisecond), a calibrated input's sound placed earlier by its delay to the sample, and a calibrated camera's frame stamps lying exactly its picture delay before their capture.
- **Extra recordings in the VM's `calibration` (2026-12-06, the owner's ruling):** the two VM runs on 18e1089 failed `calibration` only because the recording's single click line-up and lip sync were set aside on the rig's own evidence (the relay's sounds' delays 42.4 ms apart; a click shifted by 32.0 ms with the relay's stamps slipping), every value judged right, `calibration-fuzz` green; since the audio rig's fix this caused 4 of the 5 audio failures. Ruled: when the recording's audio checks were set aside on the rig's evidence during it and their too-few-judged failures are all that failed, up to 2 extra recordings are made with the same calibration, each judged in full and kept in folders of its own; any other failure ends the scenario red. Rejected: keeping it red (two green runs in a row would be luck), a longer recording judged per stall-free stretch (a bigger change).
- **Correction and ruling (2026-12-06, the architect's), after the review of 18e1089..1056267:**
  - Wording: the entries above that say a run or recording is "set aside" on the rig's evidence mean *skipped*, the term of `RigSkip` and the glossary; "set aside" stays the set-aside file's (D95). The code says skipped (`recordingRigSkipped`, `rigSkippedFailures`).
  - "A calibrated input's sound placed earlier by its delay to the sample" is to the millisecond, as its test asserts; a calibrated camera's frame stamps lie its picture delay before their capture within the time one send takes (about 10 ms), not exactly. Both still catch the delay applied twice or not at all.
  - Ruled: marks the relay's tap did not hear alike before a calibration run, or before the recording, are the rig's own evidence (the rig alone plays and hears them, before `msr calibrate` or `msr record` starts), so they skip that run's microphone, or the recording's audio checks, and may get an extra run or an extra recording; until now they failed the scenario. Found in the first VM run on 1056267: `calibration` failed only on the marks before run 1, every value judged right.
  - A calibration run's relay slips are counted from after the marks before it to before the marks after it, as the recording's already were.
- **Correction (2026-12-06, the architect's), to the entry above, after the review of 1056267..a64f62d:** marks not heard alike before the recording skip only its click line-up, the one check that needs the tap offset; lip sync stays judged (it catches fault g), and a system audio file with no audio still fails before the marks are looked at. "The term of the glossary" was loose: the glossary uses *skipped* inside "Extra run" and "Extra recording", with no entry of its own. The camera test's bound is the time one send takes, unmeasured, not "about 10 ms". `calibration-fuzz` too now skips a run whose marks were not heard alike, the too-few-judged count its guard.
- **Correction (2026-12-06, the architect's), after the review of a64f62d..df56fa6:** which of the recording's click line-up and lip sync are skipped, on what evidence, is one tested function (`RecordingAudioSkip`): the last calibration run's skip skips both (no extra recording); the relay's sounds' delays apart skip both, the marks not heard alike or not (the relay's copies are the loopback device's clicks); marks not heard alike skip only the click line-up; a moved click with `rigMoved` skips both. df56fa6 had judged lip sync on clicks a varied relay had moved when the marks also went unheard. A system audio file without audio, or the flash helper's missing output, fails first, whatever the rig's evidence (before, a skipped last run hid it as too few judged). A calibration run whose relay copied no sound fails before its marks are looked at, as a deaf tap hears neither (a64f62d had made it a skip).
- **Correction (2026-12-06, the architect's), to the entry above, after the review of df56fa6..f01dd77:** `RecordingAudioSkip` is named `RecordingRigSkip`, beside `RigSkip`. A recorder fault in the system audio file (no audio, no flash helper output) fails the click line-up, neither judged nor skipped as the rig's, and lip sync is still skipped on the rig's evidence that moves its clicks; both rules are in `RecordingRigSkip.decide` with tests. A calibration run's order (a relay that copied no sound fails, then marks not heard alike, then a varied relay delay skip) is `MicrophoneRunEvidence.of`, tested; each order planted the wrong way round turned its tests red.
- **Correction (2026-12-06, the architect's), to the entry above, after the review of f01dd77..321cdb1:** the fault `RecordingRigSkip.decide` fails the click line-up on is the system audio file's (missing or without audio: the recorder's) or the flash helper's missing output (the rig's, per the glossary), so it is `fault`, "never a skip", not "the recorder's, never as the rig's". A missing system audio file now goes through the same rule, so lip sync keeps the loopback device's clicks and its skips. A check that failed on its own reason, with nothing skipped, reads "too few judged: 0 of 0, at least 1, none skipped", no longer "the rig's: none skipped". A relay that copied no sound is no skip in the run log either. Lip sync under a fault is skipped on the last run's skip (its value unjudged) or a varied relay delay (its clicks moved), not "on the rig's evidence that moves its clicks" alone.
- **Correction (2026-12-06, the architect's), to the entry above, after the review of 321cdb1..27ab1c3:** a calibration run with no picture delay truth is a failure only, no longer also a camera skip, as the relay that copied no sound: neither is the rig's own evidence. The fault `RecordingRigSkip` fails the click line-up on includes a missing loopback file, not only a missing system audio file.
- **Centered lip sync (2026-12-06, the owner's rulings, PR #37):**
  - Found: two VM runs on 27ab1c3 failed lip sync by about 61 ms, both runs alike. A flash-by-flash analysis of the kept recordings (every millisecond accounted for) showed the recorder doing exactly what the signed-off design says, and the design putting a calibrated camera's picture on average about one frame after its sound (0.5 to 1.5 frames): half a frame because the picture delay is measured to the halfway crossing while the recording shows the first lit frame, 0 to 1 frame because each frame waited for the next tick. Microphones land within a millisecond. The VM's lip-sync reference had also gone stale: the feed paced one screenshot per feed frame in calibration but took them back to back around the clicks in the recording, so the test camera had two delays.
  - Ruled, center it in this PR: every video file (screens too) shows each frame from the tick nearest its time (a tick shows the newest frame at or before its middle, decided once its middle has passed; the decision delay counts from the middle); a camera's saved picture delay is its median halfway delay plus half its own frame interval (the rate the recorder sets for its format), so `calibration.json` and `recording.json` state the full shift; the run-on at Stop adds half a tick. Bar: a 30 fps camera's flashes on average on the sound, every flash within one frame, about 3 in 4 within half a frame (simulated 76 %, against 11 % before); 15 fps or slower up to about 1.5 frames either side. This revises D11's "a frame is shown at the time it was captured" and recorder.md's "never early": a screen frame may show up to half a tick before it was captured. The owner runs `msr calibrate` once more (values rise about 16.7 ms at 30 fps; no migration, never released). Rejected: the half frame added at placement (rule hidden in the recorder, risk of counting it twice), a cameras-only shift (wrong at other frame rates, screens and system audio stay late), widening any tolerance.
  - Ruled for the VM: each file against the rig's own records — the camera per flash within half a frame either way of its feed stamp less the saved picture delay; the saved value against the truth plus half a feed frame; the loopback device's clicks against their played times within half a frame, placed by `started` plus `start`, not the rounded timecode; the combined lip-sync offset reported, not judged. The feed's back-to-back screenshots are dropped: one screenshot per feed frame everywhere.
  - Proof: the synthetic tests (each planted fault seen red), two VM runs green in a row, then on the owner's Mac a flash-helper run with `msr calibrate` (rewrites the owner's calibration file) and a clap test, each with the owner's go-ahead.
- **Centered lip sync built (2026-12-07, the architect's, PR #37), amending "Centered lip sync" above:**
  - The half frame in a camera's saved picture delay is its frame interval as it delivered its frames in the calibration run (its distinct capture times on average) when slower than the 30 fps ticks, otherwise one over the rate the recorder sets for its format (`cameraFrameInterval(times:format:)`). Why: the signed-off rule took the rate from the format's lowest and highest rate together, while the recorder sets it from the format's separate ranges (ranges of 15 to 25 and 50 to 60 give 30 there but 25 in fact), and a camera slowed in dim light delivers fewer frames than it was set to; a recording keeps every frame of a camera slower than its ticks, so its capture times show the interval, but only the ticked frames of a faster one, so there the set rate stays. Tested both ways round, the format's rate alone seen red.
  - The decision delay keeps 0.5 s from a tick's middle; with a saved picture delay up to 400 ms, 100 ms remain for delivery lag, as before. What changes is that the same camera saves about half a frame more (17 ms at 30 fps), so a 30 fps camera whose halfway delay is above about 383 ms is now refused as not plausible. The signed-off text's "83 ms remain" was wrong.
  - Known limit, kept: a calibration run's 10 flashes give a median that can sit up to about a twentieth of a frame interval off their middle phase (about 1.5 ms at 30 fps, 3 ms at 15 fps); the synthetic proof uses 101 flashes to pin the rule.
  - In the VM the loopback clicks against their played times are their own check, "played clicks" (glossary), with their own judged count, skipped on the rig's evidence like the click line-up except for marks not heard alike, as they need no tap offset; folded into the click line-up's count, one check's result would hide behind the other's. Lip sync is reported only. "Each file against the truth"'s camera bound "1 ms early to one frame late" is replaced by half a frame either way (1/60 s + 1 ms).
- **Review fixes to centered lip sync (2026-12-07, the architect's, PR #37, on the top-tier review of 8695541..ea058f0 and the VM run on ea058f0):**
  - The VM run on ea058f0: 14 of 15 scenarios passed; `calibration` and `calibration-fuzz` passed, 7 of 8 saved camera values exactly the truth plus half a feed frame (within 0.1 ms). The eighth, the lit scene, was a frame above it: the rig's truth counted the calibration's cover lifting at the end as an 11th flash, moving its median by a frame. A rise still lit 1 s later is no flash now (`flashLongestLit`), tested first. The recorder timed every flash right.
  - The played clicks are judged against every second from the tone's start (the helper clicks until it is stopped after the recording), not only up to the last flash: a click after it failed as unmatched, and the last flash's own click was dropped when its time came to a whole second.
  - The halfway gap limit is at least 1.5 frames of the recording: a camera faster than the ticks keeps frames one or two of its own apart in the file. Centered lip sync is proven at 30, 25, 15, 50 and 60 fps, the 3-in-4 share at 30 fps asserted. Known limit: a camera at 40 fps (the recorder sets one only for a format that cannot do 30) lands 6.7 ms early on average.
  - Open for the owner: the VM's saved-value tolerance (one frame) cannot see a camera's half frame lost or counted twice; with the truth fixed it could be under half a frame.
  - Found, open for the owner: in `camera` the system audio file finalized 15 s after its stop, as the VM's replayd/coreaudiod took 15 s to stop the capture and the recorder finishes the file only after the source stopped (1 of 1,239 kept logs). A file left unfinalized while Apple's teardown hangs goes against never losing a recording; the fix changes the stop path, so it waits for the owner's sign-off.
- **The VM stays a plumbing test (2026-12-07, the owner's ruling on the architect's recommendation, PR #37), reversing the same day's "average the flashes, tighten the VM to about 11 ms":** in the VM run on 0f01376, 4 of 8 saved camera values sat half a frame from the truth plus half a feed frame, as the test camera's flashes jump in one frame and its screenshots come 26 to 28 a second, so its per-flash delays lie on two or three frame levels and a median of 10 snaps to one of them. Averaging the agreeing flashes in the recorder would have fitted the recorder to that quirk; the owner's cameras showed no such snapping (spreads of 5.4 ms and 10.3 ms across live runs, 2026-12-05). Ruled: the recorder keeps the median of the largest group; the VM judges the saved value within one frame and proves the plumbing; a half frame lost or counted twice is caught by the synthetic tests (`CenteredLipSyncTests`, each fault seen red) and by the clap test and a flash-helper run on the owner's Mac, which are the acceptance proof of centered lip sync. Also ruled: the system audio file is finalized at Stop before the audio source's teardown, bounded (the VM's 15 s replayd stall); every camera runs on at Stop to the last tick's middle (built, 04462d5). The tart investigation, a camera at 40 fps and a camera's frame interval measured in its capture go to the backlog.
- **Calibration recommends a white sheet up front; no faint-flash refusal yet (2026-12-07, Europe/Berlin, the owner's sign-off on the wording, PR #37):**
  - Evidence, four clap tests on 2026-12-07: lid-closed BRIO about 1 ms off after a 45 ms calibration; the FaceTime camera with the DELL flashing within a frame; laptop-only, the owner sitting back without a sheet: 58 ms saved, the picture 18 to 35 ms early; laptop-only with a white sheet of paper 20 to 30 cm away: 35 ms, within a frame on all 16 claps, centered.
  - The prompt (`msr calibrate`), its `--help` overview, the app's calibration window, the README and the design docs now say: "a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen". The existing "saw no flash" and "saw too few flashes at one delay" texts say "white sheet of paper" too, one wording for the one thing.
  - Tried and rejected: refusing a camera whose median flash rise is under 3 times its rise needed (a new refusal kind). Three accepted, proven-right fixtures measure 1.45 to 2.16 times (the lamp-lit Osmo of `FaintRoomSeries` 1.45, `QuietRoomOsmoSeries` 2.16, `BrioReboundSeries` 1.51), so the rule cannot tell them from the faint laptop-only run (about 2.5). A refusal for a faint flash stays open.
  - Also today: a group of agreeing signals saves its median (8ecb828), the laptop-only FaceTime having been 5.5 ms late.
- **True median of an even group, everywhere (2026-12-07, Europe/Berlin, PR #37, on the delta review of 6c0e272):**
  - Every median of a possibly even group is now the mean of its two middle values, from one helper (`median` in the `Statistics` target, which `RecorderLogic`, `RecorderCore`, `EndToEndLogic` and `msr-end-to-end` share; `AudioDelay.median` is gone): the recorder's `--debug` delay line and halfway gap limit, the end-to-end truth (`PictureDelayTruth`, `LipSync`, `ScreenshotPace.lead`, `AudioShift`, `TapOffset`, `RelayDelay`, the scenarios' printed medians). Each took the upper middle value before; an odd count is unchanged.
  - This is the median the rulings name, the mean of the two middle flashes of an even group, not the rejected averaging of all the agreeing flashes ("The VM stays a plumbing test" above).
  - "Known limit, kept" of "Centered lip sync built" above is lifted in part: the median of 10 flashes no longer sits systematically up to a twentieth of a frame interval (the upper middle value) off the middle phase. What stays is the scatter of 10 flashes at random phases, which the 101-flash proof does not cover.
  - Correction to the entry above it: the laptop-only FaceTime's saved delay was 5.5 ms too long, not "5.5 ms late" in the picture.
- **PR #37 ready with one VM finding open (2026-12-07, Europe/Berlin, the owner: "Ready"):**
  - On the final code, `calibration-fuzz` twice saved the VM's test microphone 43 ms short in its "noise" run (seeds 846722053 and 960154495): the first tone landed right, every later one 43 ms (about 2048 samples, one buffer) earlier, while the audio relay's stamps slipped 28 and 40.5 ms in that run and its per-sound delays stayed alike. The same seed re-run passed. Hypothesis 22 of vm-test-devices.md puts such values on the rig; the ruling of 2026-12-06 makes a wrong value after a slip that moved no sound a finding.
  - The owner marked the PR ready with it open; backlog item 64 decides rig or recorder. The audio input path is unchanged by PR #37 [ASSUMED: so the step is older than it].

## D96: CI can be started by hand to release `main` (2026-12-08)

- **Context:** GitHub Actions dropped the push run of PR #37's merge
  (`6a33015`, 2026-12-07 19:24:59 UTC) and its closed-PR run, at the
  start of an Actions incident (19:29 to 20:09 UTC,
  https://stspg.io/cnznxb68y8n8). With only push and pull request
  triggers, the merge could not be released without another code
  change.
- **Decision (the owner, 2026-12-08):** CI also runs on
  `workflow_dispatch`; a run started by hand builds and publishes a
  release like a push to `main`. Started on any other branch, the build
  stops (`scripts/version` requires `HEAD` to be `origin/main` for a
  release), so nothing is signed. Only people with write access can
  start it, today the owner. Committed directly on `main` at the
  owner's instruction.
