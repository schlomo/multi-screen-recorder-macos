# Recorder, app and command line

## What this covers

Everything a person types, reads or finds on disk when using Multi
Screen Recorder, and how the recorder core produces it. Delivery
(pipeline, versions, signing) is in [delivery.md](delivery.md). Terms
are defined in [../glossary.md](../glossary.md).

Values marked *data* are starting points, calibrated at the v1 gate (`backlog.md`).

## Command line

The app's own executable is the command line (D19): with arguments it
runs headless, without arguments it is the app. One binary means one
code signature and one set of permissions.

`/Applications/Multi Screen Recorder.app/Contents/MacOS/msr`; the
README shows how to link it into a folder on the `PATH`. Started
through a symbolic link, `msr` re-executes itself at its fully resolved
real path with the same arguments, so it finds its app bundle (version,
signature); if that fails it exits 71 (`EX_OSERR`).

| Command | Does | Exit code |
|---|---|---|
| `msr list` | Prints "What will be recorded" as `msr check` does, from the settings and the devices, without the ready check and without asking for any permission, then whether the program running `msr` may record the system audio, then the "Calibration" section (D94), shown when a camera, an audio input or the system audio is recorded | 0, 1 when the screens, the audio inputs or an audio input the settings record cannot be read |
| `msr [--debug] check [flags]` | Prints the banner and "What will be recorded", then the "Calibration" section (D94), shown when a camera, an audio input or the system audio is recorded, then runs the ready check and prints each item; `msr --debug check` also prints the detail lines on standard error (and at `.debug` in the unified log) | 0 ready, 1 not ready |
| `msr [--debug] record [flags] [--duration 1h30m] [--quiet]` | Records the screens, the cameras and the audio sources (the recording core, D45, D49, D74). Without flags it does what Start in the window does, with the same settings file; it prints the banner (as `msr check`) and "What will be recorded" at its start, then runs the ready check, records until Ctrl-C, SIGTERM, SIGHUP, the duration or Stop in the status window (below), shows the start cues on the recorded screens as Start does (see "Start cues"), and prints the recording folder at the start and a summary at the end (the summary: every file with its state, the screens' by number, then the cameras' by number, then the audio sources' by number with the system audio first, and our process's CPU use, average and peak, then a `Problem at` line for each problem whose call to action was given and for each file not finalized, in time order, nothing else (D91), and, when the recording asks to report it, the link to report it and the files to attach, see "Problem report offer"). It runs as a full AppKit app without a Dock icon (the `accessory` activation policy) until the ready check passed and the recording starts, then shows the icon; a run that is not ready shows none, and an icon macOS refuses is a problem, and the recording goes on (Ctrl-C stops it); while it records, the icon shows with its badge, and clicking it or Quit opens the status window as in the app (D45, D46). When it stops, for any reason, it first prints `Stopping the recording and finalizing the files…` on standard error, then finalizes and prints the summary; a Ctrl-C while it finalizes prints `Still finalizing the files…` and does nothing more. It prints every event of the recording manifest as one line on standard error, a failure's repeats counted instead (see "Logging"). `--debug` also prints the detail lines on standard error (and at `.debug` in the unified log); the recording log has them always (see "Logging"). **Output split:** standard output carries exactly one line, the recording folder's bare path, when recording starts; everything for people goes to standard error (the banner, "What will be recorded", the ready check, `Recording into <path>`, events, the status line, the summary, detail lines), all of it, and every other line this code writes on standard error (the settings file note, `Error:` lines, detail lines; ArgumentParser writes its own usage errors, before any status line exists), through one writer so nothing prints into the middle of the status line; a failed write to standard error, SIGPIPE included, is ignored, as there is nowhere left to report it, and `msr record` ignores SIGPIPE for the whole process from its start, before it writes anything, so a closed reader of standard output does not end it. **Status line:** only when standard error is a terminal whose `TERM` is set, not empty and not `dumb`, with no option: one line redrawn once a second (`\r`, the text, `ESC[K`). Its text, joined by ` · ` as the window's line is: `<n> problems` (`1 problem`) first when there are any, counting the problems whose call to action was given and that have not ended (D84: only a problem a person has to do something about counts, a source that fails only once it lasted 10 s without coming back; once a problem ended, nothing is left to do and it no longer counts; one that comes back counts again, though the window shows a kind's repeats on one line; low disk space is not a problem, though it sets the Dock badge), nothing when there are none; then the text of the window's line (time with seconds, size written, files, free space), the CPU use when known, and `<n> screens, <m> audio` for the sources being recorded (`1 screen`; a stalled camera counts, as its file is still written), with `<k> cameras` between them when cameras are recorded (`2 screens, 1 camera, 5 audio`), such as `1 problem · Recording 0:12:34 · 1.2 GB in 7 files · 143.8 GB free · CPU 23 % · 2 screens, 5 audio`. It is cut to the terminal's width minus 1, taking 80 columns when the width is unknown, so it does not wrap. An event or detail line clears it, prints, and it is drawn again, all in one write; at the end it is cleared and the summary follows. Not a terminal: no status line and no escape code. **`--quiet`:** no output for people (no banner, table, passing ready check, events, status line or summary); still written are the path on standard output and, on standard error, a failing ready check, `Error:` lines, the settings file note, each problem whose call to action is given, as it is given (D91; without `--quiet` standard error mirrors the log, every failure and problem), and the summary of a run that exits 3 or asks to report it; exit codes are unchanged; with `msr --debug` it is a usage error. `--duration` takes hours, minutes and seconds (`1h30m`, `45m`, `90s`); a number without a suffix is minutes (`90` is 90 minutes); it counts from the common start (D94), so the files have the full duration whatever the wait before it | 0 ok (every file finalized, no call to action given, D47, D91), 1 not ready, 3 when the recording manifest's `result` is `problems`, the finalized manifest could not be written, or the recording could not start |
| `msr [--debug] calibrate [flags] [--unattended]` | A calibration run (D94): prints the banner, "What will be recorded" and the ready check as `msr check` does, with one more item, `Screen unlocked` (failing with `Fix: unlock it: no window shows over the lock screen, so no camera sees a flash`), and stops with exit 1 when not ready. It then starts the run's recording: the settings' sources into a throwaway folder in the temporary folder, without calibration, deleted at the run's end (kept with `msr --debug`). Without `--unattended` it prints "Point the cameras at you or at a screen, as you would for a recording (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen). Then press Return." and waits for Return while the recording runs, so the recorder's orientation check (D76) turns a camera before the flashes; a camera that faces the person, such as a laptop's own, sees the flashes in the regions of its picture that show a screen or its light, and is calibrated like any other (one that saw no flash sees them on a white sheet of paper held in front of it in another run). Ctrl-C, SIGTERM or SIGHUP while the recording runs (or a quit, such as at logout, which then lets the process end) prints `Stopping the recording and finalizing the files…` as `msr record` does (a later one `Still finalizing the files…`), stops it, deletes the folder (kept with `msr --debug`, its path printed) and exits 130, printing no error; ended after the last flash, it saves and prints nothing. Left at the prompt for the wait limit, 10 minutes (`calibrationWaitLimit`, *data*: about 6 GB an hour go to the boot volume's temporary folder), the run stops by itself, its folder deleted, prints `Stopped after 10 minutes at the prompt. Run msr calibrate again to continue.` and exits 1; low disk space (the low disk warning threshold) at any time during the run ends it the same way (a recording only warns of it, but the run's throwaway recording goes to the boot volume's temporary folder, which it must not fill) with `Low disk space: the calibration run stopped. Free up disk space. Run msr calibrate again to continue.` Then, once the common start has passed (so the files have started; with `--unattended` at once), every screen goes black, shows a large countdown of whole seconds to the run's end (the last flash plus 1 s) with "Please stay quiet." and "Keep still, and keep the cameras still." below it, and flashes white 10 times, about 1.2 to 1.6 s apart, the first 2 s after the screens go black (so the cameras' exposure settles), and the default output plays a calibration tone with each flash (only on a built-in or wired output: over Bluetooth, AirPlay or a virtual or aggregate output, whose delay is not known, the run says so and measures no microphone). It measures each recorded camera's picture delay (per camera and format) against the screen files' flashes (each flash's time in the camera less the earliest screen file's frame showing it: the screens show a flash 16 to 65 ms after its aimed time, unevenly, as the owner's DELL and Wacom did on 2026-12-03, and a camera sees what they show; a flash no screen file shows is not counted, and a screen file's flash counts only up to 0.1 s after its aimed time (`screenFlashLatest`, *data*: a screen file showing it later, a starved stream, does not show when the light came; the owner's screens lagged at most 65 ms, so 35 ms of margin; late by 0.1 s or more a screen file shows none. Known limit: a screen file late by less than about 0.1 s less its real lag still counts and gives a wrong delay; in the review's lab a window of 0.15 s let a file 0.1 s late count 8 of 10 flashes, and a camera of 350 ms agreed on 267 ms); the search windows, the quiet rise and the following delay stay with the aimed times) and each recorded microphone's audio input delay against the host clock, each from its first file still recording when the screens went black, and a camera's in the format that file was recorded in, and, when the system audio is recorded, the system audio delay: the median of each calibration tone's time in the system audio file less the time the same flash appears in the screen files (the earliest screen file's frame showing it, as the screens flash at once), kept at -100 to 200 ms; it prints the result and merges the values kept into the calibration file (see "Output on disk"), keeping the values of a source it did not measure. A source is measured only when at least 6 of the 10 flashes or calibration tones agree, the delay being the group's median (a camera's picture delay saved is that median of halfway delays plus half its frame interval, as it delivered its frames in the run when slower than the 30 fps ticks (a recording then keeps all of them: a camera slowed in dim light, or set below 30 fps), otherwise one over the frame rate the recorder sets for its format, 30 fps where the format allows it, otherwise its rate closest to 30; so a recording, which shows a flash from the first frame lit, lands its flashes on their sound on average; the range below applies to that saved value): a camera's flashes and the system audio's calibration tones are both measured against the screen files' flashes, the system audio's within one frame of the recording, 1/30 s, either way of their group's center (`agreementOfFrameTimes`: the tones are timed to the sample, off the screen files' 30 fps ticks, so one delay near a frame boundary is found a frame early or late), a camera's within a span of at most 1.25 frames, from the group's lowest delay to its highest (`spanOfCameraFrameTimes`: set when its frames and the screen files' were both on ticks, where two delays differ by whole frames plus float rounding that depends on the file's start; a frame apart agrees, two frames apart never, and no chain of frames agrees; both are on capture times since 2026-12-05, and two largest groups at different delays are no agreement, shown as `saw too few flashes at one delay`; the owner's BRIO showed a delay near a frame boundary found a frame early or late on 2026-12-03 at +0, +33 and +67 ms, against the aimed times, which are off the ticks); a microphone's calibration tones, timed to the sample, within half a frame, 1/60 s, either way of their group's center (`agreementOfSampleTimes`) and the value lies in range: a picture delay 0 to 400 ms, an audio input delay -20 to 800 ms (a little below 0 is the speaker's reported delay being slightly off). A camera file's frames are read as 16 by 9 regions (see region in the glossary), each region's mean brightness (0 to 1) per frame, from every 8th pixel of every 8th row; a region, or the whole picture, follows the flashes at the earliest delay (tried a frame of the recording apart from 1/30 s before the aimed time to 0.8 s after, never reaching into the next flash's search window) at which at least 6 of the 10 (`followingFlashesNeeded`, *data*) rise at least its rise needed (below) within 3 frames, halfway up within 2 frames (`flashHalfwayFrames`, *data*), to a top as far above the brightness just before the search window, with no frame between them more than a quarter of the rise needed below it (`noDipShare`, *data*), and fall at least halfway back after their top within 4 frames of the halfway frame (`flashFallFrames`: the screens are white for `flashLength`, 0.1 s or 3 frames, and a camera's fall lags them by up to a frame; of the owner's BRIO's and Osmo's 70 flashes on 2026-12-03 in the chosen brightness, 69 fell halfway back in 1 to 4 frames, 1 in 1, 19 in 2, 45 in 3 and 4 in 4, and the Osmo's first at 20:54 not at all while its exposure settled; the Osmo is at the limit: of its single regions' flashes, 86 of 790 took 4 frames and 23 took 5 to 7 at 20:54, 159 of 561 took 4 frames and 21 took 5 to 6 at 21:25, and a camera falling back later than 4 frames sees no flash), while at no delay more than 3 frames from it does a rise passing these same rules reach a quarter of their median rise (`otherDelayShare`, *data*): a region where someone moves, a lamp flickers or another screen changes rises at other delays too, so it follows none, an auto-exposure's rebound climbs out of a dip after the flash, a slow climb rises too little within 3 frames, and a person reacting to a flash stays brighter longer than a flash (one brightening for 4 frames or less, up to 0.133 s, still passes for a flash); its following delay (see the glossary) is the median of those flashes' halfway frames less their aimed times. The regions following first, within a frame of the earliest (`oneFrameAtMost`, 1.25 frames: a following delay is a median of frame times less aimed times, which are off the ticks by a different phase each flash, so two of them differ by any amount; a limit between 1 and 1.5 frames is safe against float rounding of a whole frame, and a gap near it is decided by the flashes' phases), see a screen's light; of those, the camera's brightness is the mean of those whose strength (their median rise at the flashes, as below, over their rise needed) is at least half the strongest one's (`regionStrengthShare`, *data*), or that of the whole picture (all regions) when it follows the flashes as early and shows them at least as strongly, so a camera facing the person finds its flashes where it sees a screen or its light (the owner's BRIO and Osmo facing the room, 2026-12-03 20:54, read so: the whole picture rose 0.034 to 0.039 and 0.018 to 0.029, the 3 and 5 regions kept 0.18 to 0.19 and 0.08 to 0.13), and a flash too faint for any one noisy region is found in the mean of all; a series of one region is its own whole picture. The camera is refused, its detail saying why: `saw no flash` when no part of the picture follows the flashes; `saw the flashes unevenly` when the mean of the regions kept does not follow them (each region follows most of the flashes, but they miss different ones: someone leaning into the light at some of them), the chosen brightness then being the strongest of those regions; `saw the flashes at two delays` when a fainter follower, a region or the whole picture following them with half its rise needed (`fainterFollowerShare`, *data*), follows them more than half a frame earlier than the chosen brightness (`fainterFollowerLeadFrames`, 0.75 frames, *data*: a faint flash before a reaction to it, as a blink starts 40 to 50 ms, 1.2 to 1.5 frames, after a flash; it catches a blink starting about a frame after the flash, while with the aimed times off the ticks a small residual passes, a frame late, 2 of 60 simulated runs in the review's lab; a wrong delay is worse than a refusal, and the largest lead of a fainter follower in the owner's recordings is 7.5 ms, so none of them changed), when a region following later shows them more strongly than the chosen brightness (a reaction, a lagging screen or a rebound may be what follows first), or when at least 6 of the chosen brightness's flashes agree on a delay more than a frame (`oneFrameAtMost`) from its following delay, both against the aimed times (the same flashes in the same reference: the screens' lag only moves the delay kept) (a brightening that stays up, with a flash-like rise on it later: the flashes are timed at the brightening's rise, the brightness follows them at the later rise); the last two show how many flashes of the chosen brightness agree, and none is ever calibrated, however many agree. A flash is found in that brightness as the first rise within the aimed time's search window (1/30 s before, as a camera cannot see a flash before the screens show it, to 0.8 s after) of at least the rise needed reached within 3 frames, measured from the frame in it that climbs the furthest within 3 frames, to a top at least the rise needed above the brightness just before the search window (the frame at or before 1/30 s before the aimed time), its time the first frame at least halfway up the whole rise. The rise needed is 0.04 for a screen file (`screenFlashRiseNeeded`, *data*); for a camera it is 4 times its quiet rise (the 95th percentile of its rises within 3 frames between the flashes: after each search window and before the next, never before the first flash or after the last, where the screens go black and come back), at least 0.01 (`flashRiseFloor`, `flashNoiseFactor`, `quietRisePercentile`, *data*): a still picture shows a clean step of a few brightness levels (the owner's Osmo in a lamp-lit room, 2026-12-03 21:14, rose about 0.02 at each flash and hardly at all between them; at 21:25 only 0.012 to 0.018, still timed: 198 ms, 10 of 10), while the BRIO's auto-exposure and a moving page make its frames between the flashes restless (its quiet rise 0.0055 and 0.0082, so it needs 0.022 and 0.033, against flashes rising 0.023 to 0.102 and at least 0.040); a camera's flash is timed where it crossed halfway up, between the frame before and the first frame at least halfway up, a screen file's at that frame: a camera's auto-exposure spreads a flash over 2 to 3 frames (a Logitech BRIO's rise by about 0.1 within a series ranging 0.267 to 0.604, owner's Mac, 2026-12-03), a slow drift (auto-exposure) rises less than the rise needed in 3 frames, the rebound of a camera's auto-exposure after a flash, which can rise as far, comes after the flash's own rise and only climbs back to where the brightness was before the flash, so it is no flash (a BRIO facing the room, owner's Mac, 2026-12-03 19:41), and a chance rise (a moving page) is outvoted by the agreement of at least 6 of the 10 flashes; the screen files' flashes, used for the system audio, are found the same way in the whole picture. A calibration tone is found in a microphone's sound, from 0.1 s before the aimed time to 0.8 s after, by its shape (see the calibration tone in the glossary), so a cough or an echo is not taken for it. Every file is read only from the moment the screens went black on, so the wait before, at the prompt or in the wizard's preview, however long, costs no measuring time; what is found is the same as from the whole file. The result is a table, its columns aligned, a row per recorded camera, then the system audio when it is recorded, then each recorded audio input: Source (its label, `Camera 1 - OsmoPocket4P`), Delay (`188 ms`, `–` when not kept), Agree (`10 of 10` flashes or calibration tones; a source refused shows its largest group, `3 of 10`, `0 of 10` when none was found; `–` when none could be looked for) and Result, one of `calibrated`; for a camera `saw no flash: turn it so it sees a screen, or hold a white sheet of paper in front of it` (also a camera whose picture falls back from a flash later than 4 frames after it, see above), `saw too few flashes at one delay: hold a white sheet of paper in front of it and calibrate again` (fewer than 6 agree), `saw the flashes at two delays: keep still, keep a second screen out of view and calibrate again` and `saw the flashes unevenly: keep still and calibrate again` (refused, as above, Agree showing how many flashes of the chosen brightness agree; a camera recorded at less than 30 frames per second, its format's highest rate below the recording's, adds to these four `; at 15 frames per second it may not calibrate` with its rate: in the reviewers' simulation of cameras at 7.5 to 25 frames per second, those refused mostly saw no flash, then the flashes at two delays, too few at one delay or unevenly), `not plausible (609 ms): calibrate again` (out of range), `the screen recording failed: calibrate again` (no screen file: a camera is recorded only with a screen, so every screen recording failed) and `a screen file could not be read: calibrate again` (as for the system audio: its picture delay is measured against the screen files' flashes), `the screen files show too few flashes: calibrate again` (fewer than 6 flashes in the screen files, as the system audio says too; before the camera's own refusals, as its flashes are measured against them) and `the screens flashed too far apart: calibrate again` (the earliest and the latest screen file show the flashes more than 1.25 frames apart, the median over the flashes, `oneFrameAtMost`: which screen the camera sees then decides its delay; the owner's DELL and Wacom, the Wacom a frame later at 5 of 10 flashes on 2026-12-03 21:25, were half a frame apart; never with one screen; the system audio, which sees no screen, is measured against the earliest screen file all the same), `no picture recorded: calibrate again` (its file is missing or cannot be read, or the camera was recorded but has no file; a camera no longer wanted before its first file, or one without a number yet, is left out, and the rows are in the cameras' number order); for a microphone `heard no calibration tone: is it on and can it hear the speaker?` (with 0 of 10 found the input is kept in the calibration file as not measurable, until a later run measures it, but only when at least one other audio input of the same run was calibrated, which proves the tones were audible; when every input heard nothing, the output may be muted or in headphones, and nothing is written for any of them; the merge never lets a not-measurable entry replace an entry with a delay), `the calibration tones disagree: calibrate again`, `not plausible (<N> ms): calibrate again`, `no calibration tone played: the sound output is not built in or wired`; for the system audio `in sync with the screens` (kept, within 1/30 s), `calibrated`, `heard no calibration tone`, `the calibration tones disagree: calibrate again`, `not plausible (<N> ms): calibrate again`, `no calibration tone played: the sound output is not built in or wired` `no screen recorded to compare with`, `a screen file could not be read: calibrate again`, `the screen files show too few flashes: calibrate again` and `no sound recorded: calibrate again` (also for a microphone: its audio file cannot be read) and `no sound came: is it on?` for a microphone (the source was recorded but has no file, usually as it delivered only zeros, a muted input; its error line says no file was recorded; the audio inputs' rows are in their number order, as the cameras'; the system audio recorded without a file says `no sound came: calibrate again`, as it has no check for silence). The recorder's event lines are not printed, but its failure lines are; the error of a file that could not be read is a line below the table (in the wizard too), the other rows kept; a run that failed as a whole prints its error instead of the table; a calibration file never stops it: what the file dropped or set aside is named on standard error before the run starts, and the merge writes the replacements (D95). It is also refused when the screen is locked as the flashes are to start (locked after the ready check: at the prompt, or with `--unattended` before the recording's files started), saying `Error: The screen was locked as the flashes were to start: unlock it and calibrate again.`, and exits 1, not ready. It runs in the event loop as `msr record` does. All output goes to standard error. With `msr --debug` the throwaway folder is kept, its path printed at the end, and below the table each source's analysis detail is printed: for a camera which part of its picture was used and its brightness range (`brightness of 6 of 144 regions, following the flashes at +0.188 s, from 0.16 to 0.41, a flash needs 0.012 (quiet 0.003)`, or `of the whole picture, …`, or why it was refused: `no part of its picture follows the flashes`, `the regions following the flashes first do not follow them together`, `a fainter part of its picture follows the flashes earlier, …`, `regions following the flashes at … show them more strongly than …`, `its flashes agree on …, more than a frame from …`, then, when a brightness followed the flashes, that line for it; its following delay is the one it follows them at, not the delay kept) and each flash's aimed time, the time found, all times on the frames' capture times (the first frame at least halfway up, then for a camera `halfway up at …`, where it crossed halfway up between frames, the time its delay uses; each with its delay from the aimed time, not from the screens; or `not found` with the reason: the rise too small, `0.012 needed`, or its top too low, `a top 0.012 above 0.35 needed`, with the camera's rise needed) and the brightness rise taken for it (the first that is a flash, else the largest in its search window) with its baseline, top and frames, and each of the screen files' flashes with the camera's flash after it (`the screens' flash at 4.033 s: halfway up at 4.133 s (+0.100 s)`, or `not found`), the pairs its picture delay is measured from, and their spread (`the delay is 0.0293 s, the median of 10 flashes, from 0.0173 to 0.0368 s`: halfway delays, before half its frame interval is added); for an audio input and the system audio each calibration tone's aimed time, the time found (or `not found`) and the match score (0 to 1, at least 0.3 is the tone); last, for each screen file each flash's aimed time and the time found, as for a camera, and with two screens or more how far apart they show the flashes (`the screen files show the flashes 0.017 s apart`). Machine-readable detail is the calibration file; the exit code does not say which sources were measured (owner's ruling, 2026-12-03) | 0 the run completed and saved what it measured, whichever sources were measured, 1 not ready, or the run stopped by itself before its result (the wait limit, low disk space), 3 the run failed (it could not record or could not save), 130 ended by Ctrl-C, SIGTERM or SIGHUP |
| `msr settings [flags]` | Without flags prints the effective settings as JSON (show); with any settings flag, `--auto` included, saves the run's effective settings into the settings file and prints them (change). The only command that writes the file; the window also writes it | 0, 1 when it cannot write the file |
| `msr timeline <folder>` | Writes the recording folder's timeline file (see "Output on disk") from its `recording.json`, replacing an older one, and prints its path. Reads no settings. Writes nothing else and deletes nothing. A file without an end gets its length from the media file | 0, 1 with the error on standard error when `recording.json` or a file's length cannot be read, or the file cannot be written |
| `msr version` | Prints the version and commit; `msr --version` prints the same | 0 |

A usage error (unknown command or flag, invalid value) prints a usage
message and exits 64, the convention of Swift Argument Parser. Every
command that reads the settings (all but `msr version` and `msr timeline`) exits 78
(`EX_CONFIG`) when `HOME` is not set, and for nothing else: a settings
file is never refused (see "Settings file"), so `msr check` exiting 1
means only "not ready".

`--debug` is not a settings flag but a global option, given before the command, `msr --debug <command>`, for every command (see "Logging"), and `msr --help` lists it with `--version` under its options; after the command's name it is a usage error saying where it goes (`--debug goes before the command: msr --debug record`). `msr --debug` alone starts the app, as `msr` alone does, with the detail lines, and the app's calibration wizard then keeps its calibration run's folder as `msr --debug calibrate` does.

Each flag is a settings key in kebab case and changes it for this run;
a command without flags uses the settings file as it is. The flags are
the same for `msr settings`, `msr check`, `msr record` and `msr calibrate`; only `msr
settings` saves them (D44):

| Flag | Values |
|---|---|
| `--auto` | no value: auto mode for this run, whatever the settings file says |
| `--resolution` | `native`, `4k`, `1440p`, `1200p`, `1080p`, `720p`, `none` (audio only) |
| `--audio-mode` | `none`, `default-microphone`, `wired`, `all-inputs` |
| `--camera-mode` | `none`, `default-camera`, `real`, `all-cameras` |
| `--system-audio` | `on`, `off` |
| `--output-folder` | a folder |
| `--required-recording-hours` | a number |
| `--low-disk-warning-minutes` | a number |

`--resolution`, `--audio-mode` and `--camera-mode` set a choice and so
turn auto mode off for the run; `--auto` together with any of them is a
usage error (exit
64). `msr settings --resolution 1080p` writes `resolution: 1080p` and
`auto: false`, `msr settings --auto` writes `auto: true`: `msr settings`
with a flag writes the run's effective settings. There is no `--save`
(a usage error, exit 64): `msr settings` shows or changes.

`msr list` prints the table of "What will be recorded" that `msr check`
and `msr record` print (below), the same code, from the settings and the
devices connected now; it runs no ready check and asks for no
permission. Under the table it says whether the system audio can be
recorded, which depends on the program running `msr` (a terminal app),
not on the app: without the permission it says `System audio: not
available, the program running msr (a terminal app) lacks the Screen &
System Audio Recording permission`. For the devices below:

```
What will be recorded
  Settings: Auto (resolution Native, audio mode Wired, camera mode All real), system audio on, limit cameras on
  Source                                      Looks like  Drawn at   Records at  GB/h max
  ───────────────────────────────────────────────────────────────────────────────────────
  Screen 1 - Built-in Retina Display          1728×1117   3456×2234  1728×1116        1.0
  Screen 2 - LG HDR 4K                        3840×2160   3840×2160  3840×2160        4.1
  ───────────────────────────────────────────────────────────────────────────────────────
  Camera 1 - FaceTime HD Camera (default)                            1920×1080        1.1
  ───────────────────────────────────────────────────────────────────────────────────────
  Audio 0 - System                                                   stereo           0.1
  Audio 1 - MacBook Pro Microphone (default)                         1 channel        0.1
  Audio 2 - RØDE Wireless GO II RX                                   2 channels       0.1
  ───────────────────────────────────────────────────────────────────────────────────────
  Total                                                                               6.4
  2 hours need 12.8 GB.
  Files go to ~/Movies/Multi Screen Recorder
System audio: available
```

The settings line says the effective settings, flags applied: `Auto
(resolution Native, audio mode Wired, camera mode All real)` in auto
mode, otherwise `resolution 1080p, audio mode …, camera mode …`; at the
recording resolution None it adds that no screen and no camera is
recorded (`resolution None (no screen and no camera is recorded)`),
under the audio modes None and Default microphone why the inputs are
not recorded (`audio mode None (no audio input is recorded)`), and
under the camera modes None and Default camera why the cameras are not
(`camera mode None (no camera is recorded)`, `camera mode Default camera
(only the default camera is recorded)`). The screens are listed by
number, then the cameras by number (D74), the recorded ones first, then
those not recorded in device order, then the
audio sources by number, the system audio (0) first, then the audio
inputs not recorded in device order (the system audio too, last, when it
is off), so the numbers read 0, 1, 2 … without a gap. A source not
recorded keeps the column of the other names with the `Audio <n> - ` part
blank (at the recording resolution None the screens, with the
`Screen <n> - ` part blank and `-` in Records at too, D62), shows `-` in
GB/h max, and an audio input not recorded says why in
parentheses after its name, from the rule that leaves it out: under
Wired, the connection of an input that is not the default one and not
wired: `(virtual)`, `(Bluetooth)` (also Bluetooth LE), `(aggregate)`,
`(AirPlay)`, `(Continuity Capture)`, `(unknown connection)` for an
unknown transport or one that cannot be read; with any audio mode that
includes the input, `(no device ID)` when it has no Core Audio ID, as
the recording opens an input by it; under None and
Default microphone nothing, as the settings line gives the reason,
except that a default input without a Core Audio ID still says `(no
device ID)` under Default microphone, and `(lid closed)` for the internal microphone of a laptop whose lid is closed under any audio mode that includes it. An input whose channels
cannot be read shows `cannot be read (<reason>)` in Records at. A camera
not recorded shows its name with the `Camera <n> - ` part blank and `-`
in Records at and GB/h max; it says `(virtual)` or `(Continuity
Camera)` when the camera modes Default camera and All real leave out a
virtual or an iPhone camera, `(no
format)` when it offers no format to record, `(suspended)` when the
camera mode would record it but it is suspended, `(lid closed)` when it is
the built-in camera of a laptop whose lid is closed, and `(no Camera
permission)` when the camera mode would record it but the Camera
permission is denied (`msr list` reads the permission without asking); under None, at the
recording resolution None, and for a real camera not the default under
Default camera nothing, as the settings line gives the reason. A
camera's Records at is the frame size of its chosen format (see
"Cameras") fitted into the camera's box, the recording resolution's
limited to 1920×1080; Looks like and Drawn at stay empty.

In the table the "Looks like" column is what macOS calls "looks like" (a
screen's size in points) and "Drawn at" the size it is drawn at (its
pixel size), equal for most screens and different in a HiDPI mode (a
screen with a looks-like size of 1728×1117 draws 3456×2234 pixels);
"Records at" is the frame size, from the looks-like size, the one of the
recording resolution the settings choose: Native with auto mode, the
default. The drawn-at size is never recorded (D44). `--debug` shows a
screen as `looks like 1728×1117, drawn at 3456×2234`, or by its size
alone where both are equal.

The "Calibration" section (D94) follows the table in `msr list` and
`msr check`, when a camera, an audio input or the system audio is
recorded (the system audio only when a screen is recorded, as a calibration
run measures it against one). A recording has basic sync by itself
and full calibration for a source whose value is in the calibration file
and applied (glossary). The first line is the summary, `Calibration: full`,
`Calibration: basic sync; full calibration recommended: msr calibrate` when no
source is on full calibration, or `Calibration: full for 1 of 3 sources
(basic sync: Camera 2 - Brio, Audio 0 - System); recommended: msr calibrate`; it is
followed by a line per recorded camera (for the format it is recorded in),
the system audio and audio input, by its label, each with its calibration level: `full calibration
(picture delay 185 ms, measured 2026-12-02)` (`audio input delay`, `system audio delay`
for the others), `basic sync`, for a camera measured in another
format, `basic sync (measured in <format>, calibrate again)`, or, for an
audio input the last calibration run heard no calibration tone from,
`basic sync (the last calibration heard nothing from it)`; such an input is
not counted in the summary. What the
calibration file dropped or set aside is named on standard error, once per
command (D95).

`msr check` first prints a banner, the name with the version as
`msr version` shows it and the build date, such as `Multi Screen
Recorder 0.20261116.42 (9dc9443), built 2026-11-16`, then the
homepage's address and an empty line (`msr record` prints the same
banner first). Then it prints "What will be recorded": the window's
one table with its header row and total row, the line of what the
required recording hours need, and "Files go to <output folder>", from
the same code (see "The app"; the window's last line, "Recording
continues when screens, cameras or audio sources change.", is not printed), then
one line per item of the ready check, `ok` or `FAIL`, a fix under each
failure and under a denied Camera permission (wrapped at 80 columns, its continuation lines under its first
line's text), and `Ready.` or `Not ready.` last. For the devices of the
`msr list` example, the defaults and 3.1 GB free:

```
What will be recorded
  Settings: Auto (resolution Native, audio mode Wired, camera mode All real), system audio on, limit cameras on
  Source                                      Looks like  Drawn at   Records at  GB/h max
  ───────────────────────────────────────────────────────────────────────────────────────
  Screen 1 - Built-in Retina Display          1728×1117   3456×2234  1728×1116        1.0
  Screen 2 - LG HDR 4K                        3840×2160   3840×2160  3840×2160        4.1
  ───────────────────────────────────────────────────────────────────────────────────────
  Camera 1 - FaceTime HD Camera (default)                            1920×1080        1.1
  ───────────────────────────────────────────────────────────────────────────────────────
  Audio 0 - System                                                   stereo           0.1
  Audio 1 - MacBook Pro Microphone (default)                         1 channel        0.1
  Audio 2 - RØDE Wireless GO II RX                                   2 channels       0.1
  ───────────────────────────────────────────────────────────────────────────────────────
  Total                                                                               6.4
  2 hours need 12.8 GB, 3.1 GB free.
  Files go to ~/Movies/Multi Screen Recorder
```

then:

```
ok    Screen & System Audio Recording permission
ok    Microphone permission
ok    Camera permission
ok    Screens: 2
ok    Audio: system audio, MacBook Pro Microphone (default), RØDE Wireless GO II RX
ok    Output folder: ~/Movies/Multi Screen Recorder
FAIL  Free disk space: 3.1 GB in ~/Movies/Multi Screen Recorder, 12.8 GB needed for 2 hours
      Fix: free up space, or lower --required-recording-hours
Not ready.
```

Started from a terminal, macOS attributes the permissions to the
terminal app, not to Multi Screen Recorder; the README says so.

Seen on the owner's Mac (macOS 26.7.1): the microphone permission
allowed in the prompt counted at once; allowed later in System
Settings, it counted only after Multi Screen Recorder was quit and
started again, while the screen recording permission counted without
that. So the microphone item's fix line asks for the restart, and the
screen recording item's asks for it only if the permission is still
missing.

## Settings file

`~/Library/Application Support/Multi Screen Recorder/settings.json`
(D13, D19, D44). It is only read; nothing writes it until a person
saves, so a fresh Mac has none and the defaults apply:

```json
{
  "audioMode" : "wired",
  "auto" : true,
  "cameraMode" : "real",
  "limitCameras" : true,
  "lowDiskWarningMinutes" : 20,
  "outputFolder" : "~/Movies/Multi Screen Recorder",
  "requiredRecordingHours" : 2,
  "resolution" : "native",
  "systemAudio" : true
}
```

- **Auto mode.** `auto` is on by default. With it on, a recording uses
  Native, the audio mode Wired and the camera mode All real whatever
  `resolution`, `audioMode` and `cameraMode` say, and the system audio
  and the cameras' limit as their own switches say. The defaults of `resolution` (`native`),
  `audioMode` (`wired`) and `cameraMode` (`real`) are auto mode's
  choices, so turning auto off changes nothing until a slider is moved.
- **Camera mode (D74).** `cameraMode` chooses the cameras recorded:
  `none`, `default-camera` (the default camera only, if it is real),
  `real` (every real camera) or `all-cameras` (every camera, the
  virtual ones too). `limitCameras` (`--limit-cameras on|off`, the
  window's checkbox "Cameras at most 1080p", on by default): on, a
  camera's box is the recording resolution's limited to 1920×1080; off,
  the recording resolution's alone (see "Cameras").
- **Read what is valid, never refuse.** A missing key takes its default;
  an unknown key and an invalid value are ignored (the key takes its
  default); a file that exists and cannot be read at all (it cannot be opened, is
  no JSON or no JSON object) is renamed aside (`settings.json.set-aside-<yyyy-MM-dd-HHmmss>`,
  never deleted; nothing is written until a person saves) and gives the
  defaults. The same holds for the calibration and the state file, which are
  also kept as a set-aside file, written aside when a cleaned file replaces
  them and renamed when they cannot be read. A key or value not understood is
  only named and stays in the file until the next save, which writes only
  what this version understands (a save of the state or calibration file
  likewise writes only the entries it understands: unknown top-level entries
  are not carried over; a save of the settings or the state file never overwrites
  an original that could not be set aside, and says so); the file is not set aside for it (D44). One line on standard error, from every command
  that reads the settings and by the app at its start, names what was ignored: `Settings file:
  ignored agc (unknown key), audioMode (invalid value, expected one of
  none, default-microphone, wired, all-inputs); using defaults for
  those.` The same line goes to the unified log, and `msr record` writes it to
  the recording log. Nothing else is rewritten on read. The start window's
  one alert tells only a settings file that was set aside (`The settings
  file could not be used (not valid JSON, was set aside as <path>); the
  defaults are used.`), never a key not understood. The line says where a
  renamed file went: `ignored the whole file (not valid JSON, was set aside
  as <path>)` (D95). A file written before auto
  mode (`resolution: native`, `audioMode: default-microphone`) stays
  valid.
- **Written only when a person saves:** a choice changed in the window,
  or `msr settings` with a flag. The file is written whole, in its current
  form, with Apple's `JSONEncoder` (sorted keys, pretty printed); the
  state file and the recording manifest are written the same way. A
  write that fails is an error naming the file (exit 1 for `msr settings`
  with a flag; a red line in the window, the choice applies for the session).
- Exit status 78 stays for an unset `HOME` only.

## Ready check

Items, in this order: the Screen & System Audio Recording permission
(only when the recording records a screen or the system audio: audio
only without the system audio, the microphone alone, leaves the item
out and the permission is neither asked nor proven, D62), the
Microphone permission (only when the recording records at least one
audio input: with no audio input present, or none recorded under the
audio mode, the item is left out and the permission is neither asked nor
read), the Camera permission (D74: only when the camera mode records a
camera that is connected; without one the item is left out and the
permission is neither asked nor read; denied, it passes as `Camera
permission denied: no camera is recorded`, with its fix shown all the
same: allow it, or record no camera by turning off Auto and moving the
Camera mode slider to None, `--camera-mode none`; the recording then
records no camera, and the disk estimate counts none), the screens (at least one, each readable; at the recording
resolution None, where the free disk space counts no screen file, only
with the system audio, which is captured through the main screen:
`Screens: 2, none recorded (the system audio needs the main screen)`,
failing without a main screen or when the screens cannot be read, with
the fix to connect a screen or turn off the system audio; without the
system audio no screens item, and the screens fail nothing, D62), the chosen audio
sources, listed from the same model and in the same order as the table of what will be recorded (each audio input the audio mode records readable; another that
cannot be read does not count; with an audio mode but `none` the item
says "no microphone recorded" when no input is recorded, such as on a
Mac without any audio input or with only inputs the audio mode leaves
out or that have no Core Audio UID, and passes: no microphone works in
every audio mode, the screens and the system audio are recorded as
usual, and the item then reads `Audio: system audio, no microphone
recorded`, or `Audio: no microphone recorded, no system audio` with system
audio off; an input that is recorded and whose channels cannot be read
fails it), at the recording resolution None with no system audio and no
audio input recorded the item `Nothing to record: the recording resolution None
records no screen, and no audio source is recorded`, which fails (a
recording with neither screens nor audio refuses to start, D62), the
output folder, and free disk space in the output folder for
`requiredRecordingHours`.

- A permission that was never asked for is requested, so macOS shows
  its prompt; a denied one is reported with the System Settings path.
- The screen recording grant is proven, not just read, and proven again
  by every check: at the app's start, on "Check again", in `msr check`
  and in `msr record`'s own check the check captures one small frame of
  one screen (a ScreenCaptureKit screenshot), so macOS shows every
  prompt of a capture then and Start really starts (D46); the checks
  after a change (a device, a settings change, the app becoming active)
  only fetch the screen list. Whether the screenshot brings the prompt
  the owner saw at Start ("requesting to bypass the system private
  window picker") is UNVERIFIED until the owner's next run. The Microphone permission is read, and no
  microphone is opened (D36): the app
  crashed inside macOS after the default microphone was unplugged
  (owner's Mac, 2026-11-13), and the capture session an earlier ready
  check opened for a moment on every run is the cause [ASSUMED]. With
  no microphone connected, the permission item is left out and the audio
  item passes, saying "no microphone recorded", whatever the
  permission.
  The audio inputs are read from Core Audio's device list, which
  creates no capture object; if that list, the default audio input or
  the name of an audio input cannot be read, the audio item fails with
  the reason and `msr list` stops with it.
  The Camera permission is read the same way, and no camera is opened
  by the check; the cameras are read from AVFoundation's device list
  (D74).
- Output folder: the check creates it with its parents if it is
  missing, then writes and deletes a file in it; a failure names the
  path and the reason.
- Free disk space is measured on the output folder itself. Disk
  estimate, file by file at the encoding rates (*data*, see "Encoding"):
  a screen file is its video, 1 GB per hour at 1080p scaled by the
  pixel count of its frame size, plus its guide tracks; a camera file
  is estimated as a screen file of its frame size; an audio file is
  its tracks' bit rates. The item compares the total of every file the
  recording would write, for `requiredRecordingHours`, with the free
  space. For the devices of the `msr list` example at the defaults that
  is 6.4 GB per hour, 12.8 GB for 2 hours (the table in "The app" shows
  each file).
- One cause, one red item: when the output folder fails, or the
  screens, the audio inputs or an audio input the recording records
  cannot be read, the free disk space item is left out. With the audio
  mode `none`, audio inputs that cannot be read fail nothing.
- In the app the check runs when the window opens, when the app becomes
  active again (unless a check is still running), when a screen
  comes, goes or changes, when an audio device comes or goes, when the
  default audio input changes, after every settings change, and on
  "Check again"; the table of what will be recorded follows with it.
  Other changes of an audio input, such as its channels, show with the
  next check. A burst of changes gives one check, 0.3 s after the last
  (*data*); a refresh queued for the window that a newer notice has
  overtaken does nothing (a refresh number, as the check has its own).
  The check's result is shown only when the main run loop
  is in its default mode, meant to hold the window's content still
  while a menu or a modal panel (the folder chooser) is open or a
  control is dragged. The app crashed on 2026-11-14 with an exception
  ("The window has been marked as needing another Layout Window pass,
  but it has already had more Layout Window passes than there are views
  in the window") thrown in a popup menu's own window, opened 1 to 7 s
  after a screen's backing scale (HiDPI) was switched, not in the
  start window's layout [KNOWN, unified log]. Whether the hold kept the
  content still under the open menu is not shown by the log, and the
  owner saw the table change with the menu open [ASSUMED from the
  owner's words]. The hold stays. The start window has no popup menu:
  the audio mode and the recording resolution are sliders (D41, D44).
  The probes of the check (permissions, devices, the output folder) can
  be replaced in tests, and the output folder's file access runs off the
  main thread. It never runs while a recording is running, activation
  included (D45).

## Output on disk

One recording folder per recording, named by its local start time
(D20):

```
~/Movies/Multi Screen Recorder/2026-11-12 14.03.05/
  2026-11-12 14.03.05 Screen 1 - Built-in Retina Display.mov
  2026-11-12 14.03.05 Screen 2 - LG HDR 4K.mov
  2026-11-12 14.03.05 Camera 1 - FaceTime HD Camera.mov
  2026-11-12 14.03.05 Audio 1 - MacBook Pro Microphone.mov
  2026-11-12 14.03.05 Audio 0 - System.mov
  2026-11-12 14.27.41 Screen 2 - LG HDR 4K.mov    ← back after a reconnect
  2026-11-12 14.41.10 Screen 1 - Built-in Retina Display.mov    ← new frame size after a mode change
  recording.json
  recording.log
  2026-11-12 14-03-05.otio    ← the timeline file
```

One file per source, each named by its own start time and the
source's label (D31, D55): a screen file per screen, a camera file per
recorded camera (D74), an audio file per recorded audio input and one
for system audio, each
`<date time> <label>.mov`. The manifest below lists exactly these
files; `recording.log`, the recording log, is next to it (see
"Logging").

**The calibration file (D94).** `calibration.json` is beside the
settings file, `~/Library/Application Support/Multi Screen Recorder/`
(`HOME` decides where), not in a recording folder. Plain JSON, written
by `msr calibrate` and the app's wizard, atomically, merging: the
values of a camera or microphone a run did not measure stay, a missing
file means nothing is calibrated. It is read per entry (D95): a camera,
microphone or system audio entry that does not decode, or holds a value
outside what a calibration run keeps (a picture delay 0 to 400 ms, an
audio input delay -20 to 800 ms, a system audio delay -100 to 200 ms),
is dropped and the rest applied. A file with dropped entries is kept as it
was, with the raw entries, as `calibration.json.set-aside-<yyyy-MM-dd-HHmmss>`
(`-2`, `-3`… when that name is taken): its bytes are written aside without
overwriting anything, then the cleaned file is written over the live one; when
the copy aside fails nothing is cleaned and nothing overwrites the live file
(a calibration run or a save of the state then says so). The damage is named once in
total, by whichever reads first (`msr list`, `msr check`, `msr calibrate`,
`msr record`, the app's start or a recording). Each dropped entry is named in
plain words, `Calibration of Osmo dropped: its picture delay 2.0 s is not 0
to 400 ms; calibrate again` (or `its pictureDelay has the wrong type`,
`its uid is missing`, `it is not an object`), followed by `The calibration
file as it was is kept as <path>.`; an unknown entry of the file is named
too (`Unknown entry future dropped from the calibration file.`) when the file
is cleaned. The note goes on standard error (every command, and `msr
record`'s before the recording starts), to the unified log, to the recording
log of a recording (`msr record` and the app) and, in the app, into the start
window's one alert "Multi Screen Recorder's files" and the calibration
button's mouse-over. A file that is no
calibration object at all, or cannot be opened, is renamed to `calibration.json.set-aside-<yyyy-MM-dd-HHmmss>`
beside it (`-2`, `-3`… when that name is taken), never deleted, counts as no
calibration, and is told the same way with where it went; a file that is
missing is no file, not a damage. A
list of the wrong type (`"cameras": 3`) drops that list only. A calibration
run never refuses for the file: its merge writes the replacements of the
dropped entries, and prints the notes of its own read.
It holds a camera's
picture delay per camera (its unique ID) and format, and a microphone's
audio input delay per device (its UID), each with the day measured; the
age of a value is ignored; a microphone from which the run heard no
calibration tone at all (0 of 10) is an entry with `"measurable": false`, no
delay and the day, written only when another audio input of the same run was
calibrated and never over an entry that has a delay; it keeps that input from
counting against full calibration until a later run measures it and replaces
the entry (an entry
without `measurable` is measurable and must have its delay, a `measurable`
of the wrong type drops the entry as any value does, D95); and the system audio delay, the top-level
`systemAudio` `{delay, measured}`, missing when the system audio is not
calibrated (an older file has none). A recording reads it once, at its start.

**The timeline file (D68).** `<folder name>.otio` is an OpenTimelineIO
file, plain JSON written by our own code, in the form DaVinci Resolve 21.2
exports and reads: File > Import > Timeline loads every file of the
recording on its own track, in place by its timecode, at 30 frames per
second. Its name is the folder's name with every `.` replaced by `-`, and
every character outside printable ASCII and `/` and `:` too, since Resolve
names the imported timeline after the file name up to its first dot. It
is derived, rewritten whole every time and never read back. It is written
at Stop, by the app and by `msr record`, from the final `recording.json`
once that is written; if writing it fails the recording is unaffected, and
the error is told like a problem after the end, on standard error and in
the unified log (the recording log is closed by then). `msr timeline
<folder>` writes it from a folder's `recording.json`. A file without an
`end` (an unfinished recording) is measured from the media file itself.
Media are linked by file name only, relative to the timeline file.

- **Lengths** are the file's `end - start` in frames, rounded down, never
  up: Resolve drops the channel mapping of a clip one frame longer than
  its file. A file's first frame is its timecode in frames; the timeline
  starts at the smallest of them. A file after midnight is placed a day
  later than its timecode says, so it follows the earlier files; its clip
  keeps its own timecode (the files' own timecodes across midnight stay
  deferred). A file of zero frames gets no clip and no gap.
- **Tracks:** a video track per screen (the guide tracks are left off),
  V1 the longest of the screen files that start first (an audio file
  may start earlier), then the others by number; then a video track per
  camera by number, placed as the screens' (D74); then the audio tracks by source
  number: one stereo track for the system audio, and for an audio input
  with n channels n mono tracks, `<label>` for one and `<label>, channel
  <k>` for more. The channels of one file are a linked group in Resolve.
  A gap fills each space before a clip, none follows the last clip. A
  clip that starts before its track's previous clip ends, by a frame's
  rounding or an audio delay, leaves out its overlapping head, so what
  it plays stays at its own time.
- **Audio delay (D77, D80):** an audio file with `delays` is split at
  each entry's `at` into one clip per stretch, each placed earlier by
  its entry's `delay` less the smallest of the files' latest `delay`
  (never above 0, the anchor's; a file never measured and the system
  audio are not moved), so the earliest input is at 0, the
  stretch before the first entry by the first
  (the best known), rounded to the nearest frame, as the timeline
  places every clip at a whole frame, so up to 17 ms remain; a clip that
  would then start before the timeline's start, or before its source's
  previous clip ends, begins there instead, its first frames left out
  of its source range (its available range stays the whole file), so
  what it plays stays at its own time; a stretch placed later than the
  one before leaves a gap. Each stretch of a file with several channels
  is its own linked group. The audio files keep their sound as recorded.
- **Markers,** all on the timeline: the first, red, at frame 0, says in its
  name the resolution to set (the largest video file's frame size, which
  Resolve's reader has no key for) and in its note when it was recorded, how
  to read the markers and the problems; then one per frame that has events,
  blue if one of them is about a screen, else green, its note the events'
  lines; an event on frame 0 is added to the first marker's note.

**Labels (D55).** Every recorded source has a label,
`<kind> <n> - <name>`: `Screen <n> - <screen name>` for a screen,
`Camera <n> - <device name>` for a camera (D74),
`Audio <n> - <device name>` for an audio input, and always
`Audio 0 - System` for the system audio. The numbers count per kind
from 1. Screen 1 is the main screen; the others are numbered left to
right, later arrivals in order of appearance. Audio inputs are
numbered in the order they are first recorded, those at the start in
Core Audio's order. Cameras are numbered in the order they are first
recorded, those at the start the default camera first, then in
AVFoundation's order. A source keeps its number for the whole recording,
also when it comes back: a screen by its UUID, a camera by its
AVFoundation unique ID, an audio input by its Core Audio UID. So two audio inputs with the same name have different
numbers and nothing else tells them apart in a name.

`recording.json` is the recording manifest, rewritten atomically on
every change:

```json
{
  "app": "Multi Screen Recorder 0.20261115.4 (a1b2c3d)",
  "state": "recording",
  "started": "2026-11-12T14:03:05.120+01:00",
  "ended": null,
  "result": null,
  "cpu": null,
  "settings": { "resolution": "1080p", "audioMode": "default-microphone", "systemAudio": true, "cameraMode": "real", "limitCameras": true },
  "files": [
    {
      "name": "2026-11-12 14.03.05 Screen 1 - Built-in Retina Display.mov",
      "screen": "Built-in Retina Display",
      "screenUUID": "37D8832A-2D66-02CA-B9F7-8F30A301B230",
      "frameSize": [1670, 1080],
      "start": 0.0,
      "end": 2285.0,
      "timecode": "14:03:05:04",
      "state": "finalized",
      "guideTracks": ["Audio inputs", "System audio"],
      "framesRepeatedForLateness": 0
    },
    {
      "name": "2026-11-12 14.03.05 Screen 2 - LG HDR 4K.mov",
      "screen": "LG HDR 4K",
      "screenUUID": "1E6E43E3-6E7B-4C2A-9F6B-2B0F4C1A9D11",
      "frameSize": [1920, 1080],
      "start": 0.0,
      "end": 1446.2,
      "timecode": "14:03:05:04",
      "state": "finalized",
      "guideTracks": ["Audio inputs", "System audio"],
      "framesRepeatedForLateness": 0
    },
    {
      "name": "2026-11-12 14.03.05 Camera 1 - FaceTime HD Camera.mov",
      "camera": "FaceTime HD Camera",
      "cameraUniqueID": "47B4B64B70674B9CAD2BAE273A71F4B5",
      "frameSize": [1920, 1080],
      "start": 0.0,
      "end": null,
      "timecode": "14:03:05:04",
      "state": "recording",
      "guideTracks": ["Audio inputs", "System audio"],
      "framesRepeatedForLateness": 0,
      "pictureDelay": 0.042,
      "calibration": "full"
    },
    {
      "name": "2026-11-12 14.03.05 Audio 1 - MacBook Pro Microphone.mov",
      "audioSource": "MacBook Pro Microphone",
      "audioSourceUID": "BuiltInMicrophoneDevice",
      "channels": 1,
      "start": 0.0,
      "end": null,
      "timecode": "14:03:05:04",
      "state": "recording",
      "clockDriftCorrection": null,
      "clockDriftPpm": null,
      "inputVolume": 0.757,
      "audioInputDelay": null,
      "calibration": "basic",
      "delays": []
    },
    {
      "name": "2026-11-12 14.03.05 Audio 0 - System.mov",
      "audioSource": "System audio",
      "channels": "stereo",
      "start": 0.0,
      "end": null,
      "timecode": "14:03:05:04",
      "state": "recording",
      "clockDriftCorrection": null,
      "clockDriftPpm": null,
      "systemAudioDelay": null,
      "calibration": "basic",
      "delays": []
    },
    {
      "name": "2026-11-12 14.27.41 Screen 2 - LG HDR 4K.mov",
      "screen": "LG HDR 4K",
      "screenUUID": "1E6E43E3-6E7B-4C2A-9F6B-2B0F4C1A9D11",
      "frameSize": [1920, 1080],
      "start": 1476.0,
      "end": null,
      "timecode": "14:27:41:04",
      "state": "recording",
      "guideTracks": ["Audio inputs", "System audio"],
      "framesRepeatedForLateness": 0
    },
    {
      "name": "2026-11-12 14.41.10 Screen 1 - Built-in Retina Display.mov",
      "screen": "Built-in Retina Display",
      "screenUUID": "37D8832A-2D66-02CA-B9F7-8F30A301B230",
      "frameSize": [1662, 1080],
      "start": 2285.0,
      "end": null,
      "timecode": "14:41:10:04",
      "state": "recording",
      "guideTracks": ["Audio inputs", "System audio"],
      "framesRepeatedForLateness": 0
    }
  ],
  "events": [
    { "at": 812.4, "event": "audio input gap", "audioSource": "MacBook Pro Microphone", "length": 0.25 },
    { "at": 1021.7, "event": "audio input volume changed", "audioSource": "MacBook Pro Microphone",
      "from": 0.757, "to": 0.5 },
    { "at": 1446.2, "event": "screen disconnected", "screen": "LG HDR 4K" },
    { "at": 2285.0, "event": "screen frame size changed", "screen": "Built-in Retina Display",
      "from": [1670, 1080], "to": [1662, 1080] }
  ],
  "problems": [
    { "at": 600.0, "problem": "The free space in /Users/anna/Movies/Multi Screen Recorder cannot be read",
      "error": "The file “Multi Screen Recorder” couldn’t be opened because there is no such file. (NSCocoaErrorDomain 260; reason: The file doesn’t exist.): The operation couldn’t be completed. No such file or directory (NSPOSIXErrorDomain 2; reason: No such file or directory)",
      "errorDetail": { "domain": "NSCocoaErrorDomain", "code": 260,
        "description": "The file “Multi Screen Recorder” couldn’t be opened because there is no such file.",
        "reason": "The file doesn’t exist.",
        "underlying": [ { "domain": "NSPOSIXErrorDomain", "code": 2,
          "description": "The operation couldn’t be completed. No such file or directory",
          "reason": "No such file or directory", "underlying": [] } ] } }
  ]
}
```

`start`, `end` and `at` are seconds from the recording's start on the
shared clock. A screen file's `screenUUID` is its screen's identity (see
"Screen identity"). A camera file (D74) has the keys of a screen file,
with `camera` (the camera's device name) and `cameraUniqueID`
(AVFoundation's unique ID of the camera, its identity) in place of
`screen` and `screenUUID`, and `pictureDelay`, the seconds its frames
were stamped earlier by the camera's calibration (D94), null when the
camera is not calibrated, and `calibration`, `full` when that delay was
applied, else `basic` (a screen file has no such key: screens are not
calibrated). In a calibration run's manifest only, a screen or camera
file also has `frameCaptureTimes`: each frame's capture time, seconds
on the shared clock, in the file's order (a frame repeated keeps its
own), so calibration can measure on when a frame was captured, not on
the tick that shows it (it can hold more entries than the file has
frames, such as ticks written after the stop moment); `settings.cameraMode` is the camera mode, and
a manifest written before cameras, without it, reads as `none`. The events: `screen connected`, `screen
disconnected`, `screen frame size changed`, `screen mirroring started`,
`screen mirroring stopped`, `main screen changed`, `screen stream
failed`, `screen shows another screen's picture`, `screen file writer
fell behind`, `screen file writer failed`, for cameras (D74) `camera
connected`, `camera disconnected`, `camera frame size changed`,
`camera orientation changed` (D76),
`default camera changed`, `camera stream failed`, `camera stalled`, `camera stall ended`, `camera file
writer fell behind`, `camera file writer failed`, then `disk full`, `sleep`, `wake`, `lid closed`, `lid opened`,
and for audio `audio input connected`, `audio input disconnected`,
`system audio started`, `system audio stopped`, `default microphone
changed`, `audio input gap`, `audio input failed`, `system audio
failed`, `audio file writer failed`, `audio file writer fell behind`,
`audio input volume changed`, `no audio started`, `no audio stopped`,
and, in recordings made before D90 only, `audio input left the guide
track`;
each names its screen (`screen`), its camera (`camera`) or its audio
source (`audioSource`) where it is about one; `screen` always means a
screen. `audio file
writer fell behind` comes in two shapes: without `error` when a capture
ended because its writer fell behind, and with `error` when samples were
lost at a file's end, so one recording can have it twice for the same
file. Their fields: `at`, `event`, `screen`, `camera` or `audioSource`; `from` and
`to` (the old and the new frame size) for `screen frame size changed`,
the old and the new default microphone for `default microphone
changed`, the old and the new frame size for `camera frame size
changed` and `camera orientation changed`, and the old and the new default camera for `default camera
changed` (either absent where there was or is none), and the old and
the new input volume, 0 to 1, for `audio input volume changed` (D69);
`mirrors` (the
screen mirrored) for `screen mirroring started`; `length` (seconds, to
the millisecond) for `audio input gap` and `camera stall ended` (from
the camera's last frame before the stall to its next); an `audio input
gap`'s `at` is the gap's end, so it spans `at − length` to `at` (at Stop, the stop moment); `offset` (the
file's distance in seconds from the staying group's earliest input,
negative when earlier, to 0.0001 s) for `audio input left the guide track` (D79, no longer written, D90); `error` (why, as one line) and
`errorDetail` (the same error as its full chain, below) for `screen stream
failed`, `screen file writer failed`, `camera stream failed`, `camera
stalled`, `camera file writer failed`, `audio input failed`, `system
audio failed`, `audio file writer failed`, and `audio file writer fell
behind` when samples were lost at a file's end. The manifest's `state`
is `recording` or `finalized`; a file's `state` is `recording`,
`finalized` or `not finalized`. `ended` is the local end time, as
`started`, and `result` is `problems` when a problem's call to action
was given (see "The app", "Recording") or a file is not finalized,
otherwise `ok` (D47, D91): a failure that came back within its wait, a
camera stall and every other problem without a call to action leave it
`ok`, though they stay in `events` and `problems`. The failure events
(`screen stream failed`, `screen file writer
failed`, `disk full`, `screen file writer fell behind`, `screen shows
another screen's picture`, `camera stream failed`, `camera stalled`,
`camera file writer failed`, `camera file writer fell behind`, `audio
input failed`, `system audio failed`, `audio file writer failed`,
`audio file writer fell behind`; an unplugged audio input, a gap, a
change of the input volume and no audio are none) are the `Error at`
lines of the app's problem report (see "Problem report offer");
`msr record`'s summary lists only the problems whose call to action
was given (D91);
`cpu` is our process's CPU use over the recording, `averagePercent` and
`peakPercent` in percent of one core as Activity Monitor shows it,
sampled every second, to one decimal (encoding and capture in macOS's
own processes, `VTEncoderXPCService`, `replayd`, `WindowServer`, are not
in it); all three are null until the recording is finalized. `problems`
lists every problem told, also those without a call to action that
leave `result` `ok`, each with `at`, `problem` (what went wrong), `error` (the full
error text, or null) and `errorDetail` (the error detail, or null when
`error` is null). The **error detail** (D64) is the error with its full
chain: `domain` and `code` (as macOS gives them, such as
`AVFoundationErrorDomain` `-11800`), `description`, `reason` and
`suggestion` where macOS gives them, and `underlying`, the error detail
of every underlying error (`NSUnderlyingErrorKey`,
`NSMultipleUnderlyingErrorsKey`), 8 levels deep at most; the last level
kept has `"truncated": true` when it has more (left out otherwise). The recorder's own errors have
the domain `MultiScreenRecorder` (or their type's, such as
`RecorderCore.VideoFileWriterError`) with the system's error under them,
such as `cannot write <file>` with AVFoundation's error underneath.
`error` is the error detail as one line: each level's description, then
in parentheses the domain and code (left out for the recorder's own),
with a code that is a four-character code also as one (`1852797029
('nope')`), the reason and the suggestion, then `: ` and the underlying
errors, and line breaks become `⏎`. A problem made from an event has the event's name as its error
detail's description, with the event's error detail under it. A failure is told while recording, at its event's
time; when the file it ended also had a writer error, that error is a
second problem, the file's. A `result` of `problems` never comes with empty `problems` (D47):
should a file not be finalized and nothing have been told, finalizing
adds one problem, "A failure was not told while recording", naming the
first failure and how many failure events there were (or, without a
failure event, the first file not finalized). The net only guarantees that `problems` is not empty
when the result is `problems`; a failure not told while some other
problem was told appears only in `events`. `events` and `problems` are
written in the order of their time. An audio file's `audioSource` is the
audio input's device name or `System audio`; `audioSourceUID` the
input's Core Audio UID, absent for the system audio, which tells two
inputs with the same name apart (D55); the events name an audio input by
its device name only and carry no UID, so they cannot tell two such
inputs apart; `channels` the number of its mono tracks, or `stereo` for
the system audio; `clockDriftCorrection` the seconds of sound the clock
drift correction added during the file (negative: removed), to 0.0001 s,
null until the file ends; `clockDriftPpm` its audio source's clock drift
as shown at the file's end (see "Audio"), to 0.1 ppm, null until the
file ends and if it was not measured by then; `inputVolume` an audio
input's input volume at the file's start, 0 to 1 to the thousandth,
null when it cannot be read, absent for the system audio (D69);
`audioInputDelay` (an audio input's file) the seconds its calibration
placed the sound earlier, its audio input delay, and `systemAudioDelay`
(the system audio's file, instead of it) the system audio delay, each
null when not calibrated (D94); `calibration` `full` when that
delay was applied, else `basic`;
`delays` the file's audio delays (D80), for a processor of the files
to line the audio inputs up: a list of `{at, delay}`, in order; empty
when the file has no audio delay against the anchor: never measured
clearly, or cleared at a start-over (D90); it is then placed as
recorded.
While recording, and after a crash, it holds the live entries, one per
change of the value; at Stop, before the timeline file is written, each
file's list is rewritten with hindsight: its stretches are bounded
only by the changes of the 60 s rule and of the reference its windows
were measured against (D85), each with the median of the counted
windows ending within it, one with fewer than 2 keeping its live value
(the better estimate then), neighbours within a frame merged, but never
across a change of the reference, the first at 0, so a file whose audio
delay the 60 s rule never changed, measured against one reference, has
one entry; the anchor's files while the anchor is the reference and a
file without own counted windows keep theirs (see "Audio delay", D80). `at` is the
seconds into the file from which the entry holds (to the millisecond,
never below 0; the first entry also holds before its `at`, as the best
known); `delay` is the seconds by which the file's sound there is later
than the recording's anchor's (see "Audio delay": the first input whose
file is written, or the one the reference moved to while no input
being written had an audio delay, D80, or a reference miss started over at, D90; to 0.0001 s, negative when earlier). To line up the recording's audio
inputs, place each file's stretch from `at` on earlier by `delay` less
the smallest of the files' latest `delay` (taken as 0 when that is
above 0); a file with an empty list and the system audio are not moved;
the timeline file does exactly this. The anchor's files list
`{at: 0, delay: 0}` (a device that becomes the anchor later gets that
entry from then on); once the reference moved away, the anchor's file
being written is measured like any other and may then list more
entries after its 0, which hindsight keeps for the stretch the anchor
was the reference, and a new file of the anchor's device is measured
like any other (D85, D90); the system
audio's list is always empty; a new
file of an input starts with its earlier file's value as its first
entry at 0. How a
value came about (the measurements, the rules, a carry-over) is in the
detail lines of `recording.log` only (see "Logging"). The list is
written for files being written, and an ended file keeps it. Earlier
recordings' `measuredDelay` is not read (D80). `files` lists the screen
files, the camera files and the audio files in the order of their start.

**Names in a file name (D49, D55).** In a file name, `/` and `:` in a
label become `-`, so a device name never stops a source from
recording.

**Metadata in every file (D46, D49, D55).** The timecode track names
the source as its reel name (the source reference name of its format
description): the source's label, its name unchanged. It is written with the track, so a file never finalized keeps it.
Each track is named in its user data full name (`©nam`), the one
track-level item `ffprobe` shows (as the stream's `title`, checked on
2026-11-16; items in the track's `mdta` metadata it does not show): a
screen file's video track by the reel name, its guide tracks
`Audio inputs` and `System audio`, an audio file's tracks
`<label>, channel <n>` (`Audio 1 - MacBook Pro Microphone, channel 1`)
or, for the system audio, `Audio 0 - System`. A screen file's QuickTime
metadata items, all text, under `org.schapiro.multiscreenrecorder.`:
`screenUUID`, `screenNumber`, `screenName`, `frameSize`
(`1920x1080`), `recordingStarted` (as the manifest's `started`) and
`app` (as the manifest's `app`); a camera file's the same with
`cameraUniqueID`, `cameraNumber` and `cameraName` in place of the
screen's three (D74); an audio file's: `audioSource`,
`audioSourceUID` (not for the system audio), `channels` (as in the
manifest), `recordingStarted` and `app`; in every file the app also
under the standard `com.apple.quicktime.software`; the reel name also under
`com.apple.proapps.reel` and `com.apple.proapps.cameraName`, which
DaVinci Resolve may map to Reel Name or Camera # [CONJECTURE]. All
items, like the reel name, are in a file never finalized too. Whether
DaVinci Resolve's "detect clips from same camera" reads any of them is
UNVERIFIED (D46).

**Parallel recordings.** A recording claims its recording folder by
creating it and refuses if it already exists. Recordings into different
folders may run side by side (several `msr record`, or one beside the
app); the app itself runs one at a time.

**A recording that did not finish.** A recording manifest without
`ended` belongs to a recording that is running or did not finish, such
as after a crash or a power loss; its files are readable up to the last
2 seconds. Nothing is kept while recording to find it, and nothing is
checked, reported or rewritten at the next start (D47).

## The app

- **Start:** a small window. At the top, the app icon, the name, the
  version and a link to the homepage (`Homepage.url`, defined once),
  and on the right the tagline in two lines, "Every screen, every camera, all audio."
  and "Keeps going when things change." (`Tagline.lines`, defined
  once; on the homepage too, in the same two lines), right-aligned,
  in italics and the secondary text colour; neither line wraps (D55).
  Then a section "What will be recorded", built from the settings and
  the devices connected now and
  refreshed whenever the ready check runs (D33): one table, with a
  header, striped rows and a border, and its total row. The columns are
  Source, "Looks like", "Drawn at", "Records
  at" and "GB/h max", the last for every row and right-aligned. GB/h max
  is the encoder's ceiling (`kVTCompressionPropertyKey_DataRateLimits`),
  the most a source can write, and the disk checks rely on it; what one
  hour writes is usually less (D53). The widths of
  the columns after Source are measured at runtime from the widest
  possible content in the table's font ("8888×8888", "cannot be read",
  "888.8" and so on, and the header), never from what is
  connected, so no column moves when auto mode or a slider change.
  Source is as wide as the kind's icon and the longest name connected
  now, each measured with the number "88", so that a setting that
  numbers a source or not moves nothing; no cell wraps or is cut (the
  row's mouse-over starts with the label, with "(default)" after it
  for the default input). The window is as wide as the table, or as the tagline header
  when that is wider, and Source then takes the rest; it is never
  narrower than the controls below need, and the text below the table,
  such as the audio mode's explanation, wraps to that width instead of
  widening the window. So the window's width follows the devices'
  names, not the settings.
  - Source shows each source as an SF Symbol for its kind (`display` for
    a screen, `mic` for an audio input, `speaker.wave.2` for the system
    audio), then its number and its name, as its label numbers it (D55):
    the screens and the recorded audio inputs from 1, those in the order
    listed, the system audio 0 and named "System". A source not recorded
    gets no number. Whether an audio input is recorded follows the
    recording's own rule (`AudioTracker.records`): the audio mode
    includes it and it has a Core Audio UID, so an input without one is
    dimmed, unnumbered and left out of the total. A screen that mirrors
    another is left out by both, so they number the screens alike: the
    recording skips it, and macOS does not list it to the window at all
    (the owner's Mac, 2026-11-16: with the DELL P3421W mirroring the
    Wacom One 13T, `msr check` of `v0.20261116.40` listed only "1 Wacom
    One 13T"; D55). `msr check` prints the label as text instead
    (`Screen 1 - Built-in Retina Display`), the default input marked
    "(default)" after it (`Audio 1 - MacBook Pro Microphone (default)`).
  - Every source row's mouse-over (SwiftUI's `.help`, on the whole
    row) shows the technical details of how it is recorded, built by
    `SourceDetails` as plain "Label: value" lines under the row's full
    label, a potential problem as a "Note:" line. A screen: looks like,
    drawn at, records at, refresh rate, the colour it is recorded in
    (BT.709, SDR, HEVC 8-bit), display ID, main screen or not. A camera:
    its kind (USB, built in, iPhone or virtual) and unique ID, a USB
    camera's link speed (IOKit's `USBSpeed` of the `IOUSBHostDevice`
    whose `locationID` the unique ID starts with, such as `0x20522000`
    in `0x20522000046d085e`; a property Apple marks as subject to
    change, "cannot be read" without it), each size it offers once with
    its frame rates, the format chosen and why (the largest recorded
    size, `limited to 1080p` or `1080p limit off`, `turned as the
    camera's active format` where the orientation broke a tie, `kept:
    another app uses it`), the frame rate the recorder sets or the
    range another app left, whether another app uses it and whether it
    is suspended; notes for a frame rate below 30 fps (how many of
    every 30 frames repeat the one before), more than 1080p over a USB
    2 link (480 Mb/s) and another app's use. An audio input: channels,
    its sample rate (recorded at 48 kHz), connection, input volume and
    whether it can be set, default microphone or not, the Core Audio
    UID and how it is recorded. The system audio: what it captures and
    its format. Not shown: whether a USB 2 camera shares its USB bus
    with an audio input, as Core Audio gives no USB location for an
    audio input.
  - Screen rows first: the number and name, "Looks like" (the size in
    points), "Drawn at" (the pixel size, shown also where both are
    equal), "Records at" (the frame size) and GB/h max (the screen file,
    its guide tracks included). At the recording resolution None every
    screen is a source not recorded (below): no number, `-` in Records
    at and GB/h max, dimmed (D62).
  - A thin divider, no second header, then the audio rows: the name of
    each audio input (the default one marked "(default)") in Source,
    Looks like and Drawn at empty, its number of channels in Records
    at ("1 channel", "2 channels", "cannot be read"), and GB/h max (the
    audio file); the first row is the system audio with "stereo", then
    the inputs by number, then the audio sources not recorded in device
    order (D59): every input with the audio mode `none`; every input
    but the default one with `default-microphone`; with `wired` every
    input but the default one that is not built-in or wired; an input
    without a Core Audio ID; and the system audio row, "System audio"
    without a number, when it is off, last. A source not recorded is
    dimmed, its name starts where the other names start (the number's
    width stays blank), its GB/h max is `-`, and an audio input not
    recorded says why in parentheses after its name, as `msr list`
    does (`(virtual)`, `(Bluetooth)`, `(aggregate)`, `(AirPlay)`,
    `(Continuity Capture)`, `(unknown connection)`, `(no device ID)`; no
    reason under `none` and `default-microphone`, whose settings line
    gives it, except `(no device ID)` for the default input under
    `default-microphone`).
  - The table's digits are all one width, so the GB/h max figures, the
    Total's included, line up on the decimal point; only the word
    "Total" is bold.
  - GB/h max is numbers only (D46), with one decimal; under 0.05 it shows
    "<0.1", and "?" when the rate cannot be told (an input whose
    channels cannot be read).
  - The total row, after a divider: "Total" in Source and the sum in
    GB/h max. Below the table the line "<requiredRecordingHours> hours
    need <y> GB, <z> GB free.", without the free part while the free
    space is unknown (the ready check has not finished yet, or its
    output folder item failed).
  - Below, "Files go to" and the output folder, a link that opens it in
    Finder (an alert says so if Finder cannot), and "Recording continues
    when screens or audio sources change." If the screens cannot be read, that error
    stands as a red line above the table, which then has no screen
    rows; if the audio inputs cannot be read, "The audio inputs cannot
    be read: <reason>" stands as a red line above the table too, which
    then has the system audio row only; an audio input whose channels
    cannot be read shows "cannot be read" in the Records at column (and "?" GB/h max if it is recorded). The total row
    and the line below it appear only when the screens (not at the
    recording resolution None) and every recorded audio input can
    be read. The ready check's items stay as they are.

  Then a switch "Auto", on by default: the three sliders are always shown, so
  that the switch shifts nothing: on, they are disabled (grayed out) and
  show auto mode's choices, Native, Wired and All real, not the saved values, and
  a caption says what auto mode records ("Every screen at Native, the
  audio mode Wired, the camera mode All real."); off, they are enabled and show the saved values: the recording resolution (over None,
  which records no screen (D62), then 720p, 1080p, 1200p, 1440p, 4K,
  Native, smallest to largest) and the audio
  mode (over None, Default microphone, Wired, All), each with the chosen
  one's name beside it. Under the audio mode slider the window says:
  "Bluetooth and virtual microphones are recorded only under All, or
  when they are the default microphone: recording a Bluetooth headset's
  microphone switches it to call quality, and a virtual microphone
  often carries a copy of other sound." Then the camera mode slider
  (D74, over None, Default camera, All real, All) with the chosen one's
  name beside it, and under it: "Virtual cameras and iPhone cameras
  (Continuity Camera, Desk View) are recorded only under All: a virtual
  camera often carries a copy of a screen or of another
  camera." Under that the checkbox "Cameras at most 1080p" (the setting
  `limitCameras`), enabled whenever cameras are recorded (not under the
  camera mode None or at the recording resolution None) and, as the
  system audio, its own switch, not set by Auto. Then system audio and output
  folder, which stay as they are; the ready check, with "Check again";
  and, in the lower right corner, Cancel and Start, Start on the right
  in blue as the default button. At the bottom left, whenever a camera, an audio input or the system audio
  is recorded (the system audio only with a recorded screen, as a calibration run
  measures it against one), the plain bordered button "Full calibration…" (D94), tinted
  green when every recorded source a calibration run can measure is on full calibration (an
  audio input the last run heard no calibration tone from is not counted), yellow
  when a camera was calibrated in another format and every other source is on full calibration,
  and plain (no tint, not prominent) otherwise, such as when a source never
  was; never red, as basic sync is no fault. Its mouse-over says
  "Basic sync is on. Full calibration lines up audio and video for optimum lip
  sync.", a blank line, one short line per recorded source that fits a
  tooltip line (about 60 characters), such as `Camera 1 - Osmo: full, 168 ms`
  or `Camera 2 - BRIO: basic sync`, without "(default)", "Measured 2026-12-03."
  once when the full sources share the day (else the day ends each full
  line), then what the calibration file dropped or set aside (D95). It is disabled
  whenever Start is, and Start is disabled while a calibration run runs. It opens the calibration wizard "Full calibration", a sheet that explains the run
  (an optional upgrade to basic sync; a source not measured stays as it was: on basic sync, or on the value measured earlier)
  and keeps rolling from the preview into the calibration: its opening
  starts the calibration run's recording, as `msr calibrate` does, with the
  window's settings and its ready check's facts (not ready: the sheet says
  "Not ready: see the ready check."; a recording that cannot start: its
  error). It shows a camera preview of each recorded camera, to aim it: the frames that camera's capture in that recording delivers, so the
  recorder's orientation check (D76) turns a camera during the preview and a
  camera whose capture restarts (a turn, a reconnect) shows on; a preview is
  black until its camera's first frame and takes the shape of the frames it
  shows, of the format the recording opens the camera in until then. Its text:
  "Point the cameras at you or at a screen, as you would for a recording (a camera that can't see a screen: hold a white sheet of paper close in front of it, lit by the screen). The
  screens will flash white about ten times over 20 seconds, each time with a
  short beep. Please stay quiet while it runs. If a camera saw no flash, hold a
  white sheet of paper in front of it and calibrate again." It then has Cancel and Calibrate.
  Calibrate starts the countdown and the flashes on the running recording,
  nothing reopened, the sheet saying "Calibrating…" while the screens flash and
  "Measuring the delays…" while the recording is read; Cancel (or Esc) stays
  until the measuring starts, so it also ends the countdown. Cancel, or closing
  the sheet, stops the recording and deletes its folder; so does quitting the
  app with the sheet open, which waits for that. The camera previews stop with
  Calibrate. The run's problems show below the previews as they come, and again
  with the result. A preview left open stops after the wait limit, 10 minutes
  (`calibrationWaitLimit`, *data*: about 6 GB an hour go to the boot
  volume): the recording stops, its folder is deleted, and the sheet says "The
  preview stopped after 10 minutes. Close and open Full calibration again to
  continue."; low disk space (the low disk warning threshold) during the run
  ends it the same way, the sheet saying "Low disk space: the calibration run
  stopped. Free up disk space. Close and open Full calibration again to
  continue.". Opened again while the last run is still ending, the sheet
  says "The last calibration run is still ending. Close and open Full
  calibration again."; Calibrate after the run ended by itself says "The
  calibration run has ended. Close and open Full calibration again.". A run
  cancelled, even as it ends after its measurement, saves nothing and shows
  no result. With `msr --debug` the
  folder is kept and its path is a link below the result that opens it in
  Finder (on standard error for a run cancelled), and what was found per source goes to standard error as
  `msr --debug calibrate` prints it. The ready check does not run while the
  sheet is open, and runs again when it closes. The sheet shows the
  result as `msr calibrate` prints it, a table in the start window's
  style (each source's icon, number and name, Result wrapping within a
  fixed width), with the run's problems below it, or the error of a run
  that failed as a whole, with Done. The built-in camera is calibrated
  like any other. Cancel quits the app without
  recording, as Cmd-Q does. Esc presses Cancel and quits; Return
  presses Start. A change of a choice is saved at once; if the settings file
  cannot be written, a red line says so. The window has no "Reset to
  defaults": a settings file is never refused (D95).
  The table and the line below it are the same data that `msr check`
  prints as text.
   All green,
  the ready check is one line, "Ready to record", that expands on click
  to its items; any red item shows every item, with the fix under each
  red one and under a denied Camera permission. Start is disabled while the ready check fails. For the
  devices of the `msr list` example, the defaults and the free space
  of the `msr check` example, the section shows:

| Source | Looks like | Drawn at | Records at | GB/h max |
|---|---|---|---|---|
| Screen 1 - Built-in Retina Display | 1728×1117 | 3456×2234 | 1728×1116 | 1.0 |
| Screen 2 - LG HDR 4K | 3840×2160 | 3840×2160 | 3840×2160 | 4.1 |
| Camera 1 - FaceTime HD Camera (default) |  |  | 1920×1080 | 1.1 |
| Audio 0 - System |  |  | stereo | 0.1 |
| Audio 1 - MacBook Pro Microphone (default) |  |  | 1 channel | 0.1 |
| Audio 2 - RØDE Wireless GO II RX |  |  | 2 channels | 0.1 |
| Total |  |  |  | 6.4 |

2 hours need 12.8 GB, 3.1 GB free.

- **Recording:** the window closes and the start cues show (see
  "Start cues"); the Dock icon has no badge while
  all is well, no timer (D47). Low disk space shows as a "!" badge and a
  bouncing Dock icon; no notification, which would need a third
  permission and is hidden by Focus modes. A recording problem (the
  recording manifest or the recording log cannot be written, the screens or the free space
  cannot be read, a screen file's or an audio file's writer fails, an
  audio source's capture fails) shows the same way only when it has a
  **call to action** (D84, the owner's rule: "Is there something the
  human has to do about it?"): free up disk space (a full disk, the
  recording manifest or the recording log not written), grant the
  permission (the Camera permission missing),
  unplug and plug in the device again (an audio input silent right
  after its gaps), report it (a file incomplete), and stop and start
  the recording again, or replug, and report it (the audio inputs' or the
  screens' changes not followed, and a screen, camera, audio source or audio
  file that failed or an audio input not recordable, only once it
  lasted 10 s, `unrecoveredAfter` (*data*), without coming back, or
  once its failures since the recording's start add up to 10 s (D91:
  a source failing for 8 s again and again calls to action during its
  second failure, once; per kind and source, a screen file ended by
  another screen's picture not counted), a call that fell due given
  even if it came back before it ran; one back before stays quiet; one still failing at Stop makes the
  recording ask to report it, bouncing nothing then).
  Every other problem (a camera stall, an audio input out of the
  "Audio inputs" guide track, guide tracks cut, the Dock icon not
  shown, an input volume not set or not followed, the screens, the
  audio inputs or the free space not read, the timeline file not
  written, which `msr timeline` writes again) shows no line, bounces
  nothing, sets no badge and leaves the result `ok` (D91), nor does a
  screen showing another screen's picture: its
  file ending by that fault calls to no action, also past 10 s; a
  failure of that screen for another reason afterwards calls to action
  from its own tell. An audio source or an audio file ended by a full
  disk is told as the full disk, free up disk space, one call for the
  full disk; the file it cut short has no call to action of its own,
  so no "File … incomplete" line. The badge and the status
  line's count show a call to action while its problem lasts and drop
  it once it ended; the recording still asks to report it at the end
  when the call was to report it; low disk space keeps its own badge.
  The owner's rule (D91): "Actionable means 'go and do X'"; a problem
  broken right now that the person can do nothing about notifies
  nobody. Only a problem whose call to action was given shows a line in
  the status window (red) and makes the result `problems` (exit 3 for
  `msr record`); every problem, with a call to action or not, is in
  `recording.json` and `recording.log`, and `msr record` also names
  each on standard error.
- **Status window (D46):** clicking the Dock icon while recording opens
  a small window, and Quit opens it too: a table with a row per screen,
  then a row per camera the recording records or recorded (D74; its
  Records at its frame size, its Clock drift empty; with the Camera
  permission denied, each camera the camera mode would record, not
  numbered, State `no Camera permission`), then a row per audio source the recording records or recorded (the
  system audio first, then the audio inputs by number), and the columns Source
  (as in the start window: the kind's icon, the number and the name),
  "Records at" (a screen's frame size; an audio source's `1 channel`, `2
  channels` or `stereo`), Files, Written (its files on disk, below 1 GB
  in whole MB, from there in GB with one decimal), State (`recording`,
  `waiting`, `failed, retrying`, `shows another screen`, `disk full`,
  `mirroring`, `disconnected`, `asleep`, for an audio input no
  longer in the audio mode, such as the default microphone before a
  change, `not recorded`, for one with no audio `no audio`, see
  "Audio", and for a camera whose stream stalled `stalled`, see
  "Cameras"), "Clock drift" (an audio source's clock
  drift while it records, `-116 ppm`; `measuring` until the clock drift is
  known; zero is `0`, never `+0` or `-0`; empty for a screen; the sound
  the clock drift correction added so far is in the row's mouse-over,
  `Clock drift: -116.1 ppm, corrected +34.94 ms so far`) and "Sync" (an audio
  source's audio delay, for an audio input's file being written,
  uncoloured and short, empty for a screen and a camera): `reference` for the
  anchor's own file at 0, `in sync` once the file's audio delay is set or
  confirmed by its own windows, also while it holds its earlier file's
  (carried), and for the earliest input, the mix's zero (D86), `calibrated` for
  an input with a calibration in the guide track, its audio input delay
  applied (D94), `syncing…` before it has an audio delay, `no clear sound` once its file had
  sound in 3 measurements (`audioDelayUnclearMeasurements`, *data*) without
  a counted window (it is still recorded and joins once a window counts),
  `out of sync by 950 ms` for a synced file not mixed, `calibrate again` for
  a calibrated input not mixed because its calibration no longer fits; the row's
  mouse-over adds the full reason as its last line: `Placed 553 ms
  earlier in the guide track, in line with the earliest microphone;
  measured` (or `; carried over from its previous file until
  measured`; for the anchor's own file, which an earlier input moves,
  the placement alone, as its audio delay is 0 by definition; for a
  calibrated input `; its calibration's audio input delay applied`; at 0 ms,
  `The guide track's zero: not moved` instead of the placement, with
  the same ending),
  `Not in the guide track until its audio
  delay is measured; its own audio track is recorded`, `Not in the
  guide track: no clear sound to measure its audio delay against; its
  own audio track is recorded`, and for a synced file not mixed `Not in the guide track:
  its audio delay lies 950 ms from the inputs it mixes, more than the
  800 ms it can shift; its own audio track is recorded` (D90), and for a
  calibrated input whose calibration no longer fits `Not in the guide
  track: its calibration no longer fits; calibrate it again; its own audio
  track is recorded`; see
  "Audio delay", D80), then, drawn for an audio source only,
  "Level" (its level meter) and "Input volume" (an audio input's
  slider, where its input volume can be set; see "Audio", D69). Each
  row's mouse-over shows the source's details as the start window's
  does (a screen's without drawn at and refresh rate, which the
  recording does not read; a camera's as read last, "in use by another
  app" meaning that its file kept the format another app set, as a
  reading during the recording counts the recording's own use), then
  what is known while it records: a video file's frames repeated for
  lateness and placed late so far (`This file so far: …`), a camera's
  `Stalled: yes` or `no`, an audio source's clock drift and an audio
  input's audio delay (above); under
  it the line "Recording 1:07:00 ·
  1.3 GB in 3 files · 120.4 GB free", the elapsed time as `h:mm:ss`
  (D47) counted from the common start (0:00:00 before it, as does the
  `Recorded` time of the summary, also for a recording stopped before
  it) and the sizes as in Written; then "CPU 23 %", our process's CPU
  use in percent of one core as Activity Monitor shows it, sampled every
  second, with the line "Encoding and capture also run in macOS's own
  processes (VTEncoderXPCService, replayd, WindowServer), which this
  number does not include."; the problems (below), with a line naming
  the recording's `recording.json` and `recording.log` for a report
  (see "Logging"); and, in the lower right corner, Continue and
  Stop, Stop on the right in blue as the default button. The window is
  as wide as its table, no cell wrapping or cut, and the text below,
  such as the CPU line's explanation, wraps to that width. As in the
  start window, the columns after Source are as wide as their widest
  possible content (`8888×8888`, `888`, `888.8 GB`, the longest of every
  State's text, `RecordingStatusTable.StateText`, and `-8888.8 ms
  (-1000 ppm)`), so the width stays the same during a recording and
  changes only with the source names; the level meter and the slider
  are 120 points wide each. Esc presses Continue; Return
  presses Stop. It refreshes every second while open, the level meters
  and the sliders 10 times a second (*data*); Continue closes
  it. A screen file whose size cannot be read makes its screen's Written
  `?`, and the line's data written `? GB`. Free space that the volume
  does not report is a problem as a failing read is. A problem goes into
  the recording manifest, which is written at once (unless writing it is
  the problem); one that repeats, such as the free space that cannot be
  read on every check, is told once (one manifest entry, one line in
  the window, one line on standard error, one bounce if it has a call
  to action) until it clears,
  and again if it comes back. **Problem lines (D78, D91):** a line
  shows only a problem whose call to action was given (see "Recording"
  above), in red, one colour: a failing source's line appears once it
  lasted 10 s without coming back or its failures added up to 10 s,
  and one back before shows none; a line, once shown, stays, its
  ending added when it is over: it explains the bounce a person saw. An audio
  input silent right after its gaps has its own line (D81, see "No
  audio"), `Audio <n> <name> sends only silence since its gaps at 0:25;
  unplug and plug it in again`, and once its sound returns or it
  disconnects `Audio <n> <name> sent only silence for 1:05 after its
  gaps at 0:25, recovered` (or `, then disconnected`, `, stopped` when
  its capture ended otherwise). A failure of a file whose source has
  started a newer file is over when told, so it never shows a line; a
  full disk or a file lost in part never is. A line
  only tracked, as a video file's end the manifest lists already, never
  keeps a problem of its kind told after it from the manifest. Each
  kind has its own words and names its source, such as `Screen 1 DELL not
  captured`, `Disk full`, `File <name> incomplete`, and one line:
  `<words> since 0:12` while it lasts, `<words> for 4.0 s at 0:12,
  recovered` once over because its source works again (`, then
  disconnected` when its source went away: unplugged, or a screen gone,
  also at once for a screen's or a camera's failure told after it
  went; `, stopped` for a capture that ended without recovering
  and without a disconnect), and when its call to action was given more
  than once `<words> 3 times, 12 s in total` (the ongoing one counted
  to now), with its ending once none lasts; then the
  latest error after a colon, `latest: ` before it when the errors
  differ. A problem began when it was told. Times
  are `m:ss` since the start, `h:mm:ss` from an hour on; lengths have
  one decimal below 10 s as rounded, whole seconds from there (rounded
  once, so 10.45 s is `10 s`), `m:ss` from a minute on. The lines
  come newest first; the area shows
  at most 5 lines, more scroll inside it, so the window never grows
  past that for problems; the line naming the files for a report stays
  below it, shown only when a shown problem's call to action includes
  "report it" (D91), not under a full disk, the permission or a replug
  alone. The recording manifest's `problems` and the lines on
  standard error list every problem; the status line
  counts the problems whose call to action was given and that have not
  ended (D84).
- **Stop:** Stop in the status window finalizes, opens the recording folder itself
  in Finder (D46) and quits the app: a recording is typically one shot (D45).
  Logout, restart and shutdown finalize without asking, told apart from
  a Quit by the quit Apple event's reason (`kAEQuitReason`); one that
  comes while Stop is in progress waits for it. A failing writer and a
  full disk are a recording problem also when no screen file had
  started. While a recording runs,
  the app does not quit when its last window closes, and the ready
  check does not run, also not when the app is activated.
  `msr record` shows the same Dock icon, badge and status window; Stop
  there ends `msr record` as Ctrl-C does (D45).
- **About:** version, licence, the purpose (the opening paragraph of the
  README, one string in the code), and a link to GitHub Issues that
  opens in the browser (D15, D26). The credit to the former upstream is
  in the README.
- **Crash report offer:** when the app starts, after the window is
  shown, it looks for the newest crash report of the app
  (`~/Library/Logs/DiagnosticReports/msr-YYYY-MM-DD-HHMMSS.ips`, top
  level only) whose name is greater than `lastOfferedCrashReport` in
  the state file (nothing there: any crash report) and whose `procPath`,
  the path of the program that crashed, is inside a bundle named
  `Multi Screen Recorder.app` (D70); a report of any other `msr` (a test
  run, a stray `msr`, `msr` run from `.build/`) is skipped silently, and
  is read again at the next start; so is a crash report that cannot be
  read or names no program (no `procPath` in it), with no alert. If there is one, a dialog "Multi
  Screen Recorder quit unexpectedly" offers [Report on GitHub] [Not
  Now], and the name is stored whatever the answer, so a crash is
  offered once; a crash whose name sorts before the last offered one is
  not offered (causes: the clock was set back, the daylight-saving
  fall-back hour, a time-zone change; the names carry local time
  [ASSUMED]). The state file is
  `~/Library/Application Support/Multi Screen Recorder/state.json`
  (`HOME` decides), beside the settings file but apart from it: app
  state the person never edits, written atomically, never touched by
  `msr settings`. "Report on GitHub" copies the
  crash report to `Crash Reports/msr-….txt` in the same folder (GitHub
  refuses `.ips` files), opens the browser on a new issue of the
  repository with the form `.github/ISSUE_TEMPLATE/crash-report.yml`,
  its title, app version and macOS version filled in (the title keeps
  the `.ips` name), and shows the text copy in Finder for the person
  to drag into the issue; the dialog asks, for a crash while recording,
  for that recording's `recording.json` and `recording.log` too (D64); GitHub takes no file through a link. The app
  opens no connection itself (D15, D40). The state file is read once
  for this offer and the problem report offer below, per entry (D95): a
  damaged entry is dropped, told once (`The app's memory of the last
  recording could not be read and was dropped (its result is missing).`), and
  the file as it was is set aside (a set-aside file) with a cleaned one
  written in its place; a file that is no state object at all, or cannot
  be opened, is set aside as `state.json.set-aside-<yyyy-MM-dd-HHmmss>`
  and the app starts fresh: `The app's memory of past recordings could not
  be read and was set aside as <path>.` What the settings file, the
  calibration file and the state file ignored, dropped or set aside is told
  in one alert at the start, "Multi Screen Recorder's files", with a line
  each in the unified log. A crash report folder that cannot be read, or a failed write,
  shows an alert "Cannot offer the crash report" with the error; a failed text copy (the dialog was
  already answered) shows "Cannot copy the crash report" with the
  error; a browser that cannot be opened shows
  an alert with the address.
- **Problem report offer (D64):** at Stop, in the app and in `msr
  record`, the state file's `lastRecording` remembers the recording
  folder's path and whether the recording asks to report it,
  `noticeWanted` (D84): a problem whose call to action includes
  "report it" was given it (a file incomplete, unless a full disk cut
  it short, a failing source not back within 10 s or still failing at
  Stop, the audio inputs' or the screens' changes not followed), or data
  was lost (a file not finalized, unless a full disk ended it, or the
  final manifest not written); a disk full, a permission or a replug
  asks nothing once the recording ended, and a camera stall or a
  failure that recovered asks nothing either (its result is `ok`, D91).
  Beside it, `result` stays (`problems` when it exits 3, otherwise
  `ok`), which an earlier release reads. `noticeShown` is false. A state
  file of an earlier release, with `result` only, wants no notice; a
  `lastRecording` without `result` is dropped as damaged. A state file
  that cannot be written there leaves the recording unremembered: an `Error:` line in `msr
  record`, an alert "The recording is not remembered" after the
  person's Stop in the app, the unified log at logout. When the app
  starts, after the crash report offer, a last recording that wants
  the notice, not shown yet, whose folder is still there, gets the
  notice "The last recording had problems" with its folder, [Report a
  problem] [Dismiss]; `noticeShown` is stored before it shows, so it
  shows once. Report a problem opens the browser on a new issue with
  the form `.github/ISSUE_TEMPLATE/problem-report.yml`: `version` (as
  `msr version` prints it) and `what-happened` filled, an `Error at`
  line per failure event and a `Problem at` line per problem, read from the recording's
  `recording.json`, the last first (and the line that it has no end,
  or that it cannot be read), as many as keep the link within 8000
  characters (*data*; GitHub's limit is about 8 kB [ASSUMED]), then `…
  and <n> more, in recording.log and recording.json.`; and it shows
  that recording's `recording.json` and `recording.log` in Finder for
  the person to drag into the issue (the form's `files` field).
  Errors as in the crash report offer: "Cannot offer to report the
  last recording", or the address when the browser cannot be opened.
  `msr record` whose recording asks to report it ends the summary, also
  with `--quiet`, with `Report it: <the same link,
  built from the summary's lines, the problems whose call to action was
  given (D91)>` and `Attach: <recording
  folder>/recording.log and recording.json`. Both the crash report and
  the problem report build their links in one place (`IssueFormLink`).

## How the recorder works

**Shared clock.** Everything runs on one clock that counts sleep
(`mach_continuous_time`). The recording's start t0 is one instant on
it; every timestamp in every file and in the manifest is an offset from
t0. The host clock that frames and audio buffers are stamped with does
not advance while the Mac sleeps, so a buffer's time is converted by
the difference of the two clocks, read at the start and again at every
wake; no file spans a sleep (see "Screens coming and going"), so the
conversion within a file is exact. A file starting after a wake so
keeps its place on the timeline and its timecode the time of day.

**Event loop.** The app and `msr record` run the same AppKit event
loop and show the app's Dock icon, `msr record` once the recording
starts (D45, D46): macOS reports screen changes
(`CGDisplayRegisterReconfigurationCallback`) only to a process running
`NSApplication.run()`, which the experiments of 2026-11-15 showed
([end-to-end-tests.md](end-to-end-tests.md), "What research found for
the recorder"). Both start it from `main` itself, at the same
synchronous point, with `msr record`'s arguments parsed before: an
event loop started inside a main-queue job, such as after the first
`await` of an `async` `main`, never drains the main queue again, so no
task, signal source or screen change would reach the recorder.
`msr record` stops on its signals through the same path as Stop.

**Audio only (D62).** At the recording resolution None the screen
tracker follows no screen: no stream, no screen file, no screen event
and no screen row in the status window. With the system audio the
screens are still read, as its stream follows the main screen; without
it the recorder neither reads the screens nor follows their changes, so
a microphone recording never fails for a screen. No camera is recorded
either (D74): the cameras are not read and the Camera permission is not
asked. Everything else runs
as with screens: the audio files, `recording.json` (its settings say
`"resolution": "none"`), sleep and wake.

**Constant 30 fps (D11, D21).** Per screen, a ScreenCaptureKit stream
delivers complete frames when the screen changes; the newest is kept.
The mouse pointer is recorded.
Tick k is at t0 + k/30 s, computed, never accumulated. Every tick
writes the newest frame captured at or before its tick middle, half a
tick (1/60 s) after its time, with exactly the tick's timestamp: a frame
first appears at the tick nearest its capture time (the earlier one when
it lies exactly at a middle), up to half a tick early or late, so a
screen file's and a camera file's pictures land on their sound on
average rather than half a tick late (owner's ruling 2026-12-06,
revising "never early", D11). The middle only chooses the frame: a
frame keeps its own capture time (`frameCaptureTimes` records it
unshifted). A tick is decided once its middle has passed (a camera
file's with its decision delay, see "Placement" under Cameras). No tick
is ever dropped: when the encoder is not ready, the
tick is written late with its correct timestamp and counted in
`framesRepeatedForLateness`. A tick written late carries the newest
frame captured at or before the tick's own middle, never one captured while it
waited, so its picture is right and only its writing is late. A
camera's frames that come while its queue is busy, as when its file's
writer is made, wait for it rather than being discarded
(`alwaysDiscardsLateVideoFrames` off): a discarded one left its tick
showing the frame before and the next a gap (the end-to-end `camera`
scenario, 2026-12-04). In the VM at a load of about 43 the queue was
busy up to 186 ms at once, up to 11 frames then came back to back, a
frame was handed over up to 364 ms after its stamp (the feed's own
stalls included), and none was dropped (2026-12-04). At most
6 s of ticks wait (*data*, D53); a writer further behind ends its screen
file with the event `screen file writer fell behind`, and a new
screen file starts, as after a failing stream. The v1 gate's clock
recording checks this from outside the recorder. A screen file starts
at the tick nearest its stream's first frame that passes the
screen check (below), and never before the stream's own start or the
common start (see "Start gate"); a camera file at the tick nearest its
first frame, as well. A
screen file and a camera file end at the tick at or before the moment
their end was asked (sleep, a change or a failure), however long
the stream then takes to stop; at Stop every video file ends at the same
frame boundary: the recorder tells each capture the stop moment as Stop is
pressed, no tick whose time is not before it is written (`TickLoop.end(before:)`),
so the last frame is the last tick before the stop moment and the file ends at the
first tick boundary at or after it, however late the capture is asked to stop;
the file's end (`writer.finish(lastTick:)`, `end` in the manifest and the end of
the guide tracks) is capped at that last tick, as a feed's timer can fire between
the stop moment and the moment its capture is told of it (37.896 s stop, timer at
37.905 s: the file ends at 37.900 s, not 37.933 s), and a feed whose finish already
runs is not told again; a file whose first tick is at or after the stop moment
(its first frame came during a camera's run-on, below) ends at its own first
tick, at most one frame, never before its start; the end-to-end check holds every video file of a
source no event names to the same end, at most one frame after the audio's end
(before, a file asked later wrote one more frame whose tick lay after the stop
moment: on the owner's Mac, 2026-12-03, the Wacom screen file ended at 37.900 s
and the other video files at 37.933 s, the audio at the stop moment 37.896 s): an audit of a 240 s recording on the
owner's Mac, 2026-11-23, found a suspended FaceTime HD Camera's
`stopRunning` blocking about 2.6 s and its file, ended when the stream
had stopped, repeating its last frame 77 times after Stop, and every
file at Stop 0.10 s to 0.27 s of frozen tail. When a file ends, the
ticks due by then are written, then those still waiting,
for at most the late-tick bound (6 s, D53) on a clock that does not count
sleep, and the file is finalized also when the writer fell behind or
the wait ran out; what failed is in the manifest.

Two use-after-free crashes the end-to-end rig found are fixed (2026-12-04):
the lid watch and the screen-change callback gave macOS an unretained
pointer, and a watch let go without `cancel` left it registered, so the
next lid or screen change reached freed memory; each now cancels in its
`deinit`. A screen-change watch that macOS refuses to register is a told
problem, `Changes of the screens cannot be followed` (as the audio inputs'
equivalent, with the same call to action: stop and start the recording
again and report it, and the report offer), and the recording goes on with the screens as read at its
start: the recorder then does not follow screen changes.

**Start gate (D94).** No screen file, camera file or audio file starts
before the common start, the first moment at which every source
expected before it has delivered and 3 s
(`RecorderValues.commonStartMinimum`, *data*) have passed, at the latest 10 s
(`commonStartMaximum`, *data*). Every file then starts at its first tick at or
after that moment, so they all start together; the tick grid stays
t0's. Until then a screen file or a camera file holds only its newest
frame and an audio file only its last second; the first tick after the
common start uses them. An audio input's silence counts as delivered,
and a capture that ends before it delivered (a camera replaced for its
orientation, or one with no first frame) is waited for no more, the
common start then not before that moment, so that what the others held
still starts together. A screen whose picture does not
change sends no further frame, so its file's timer asks for the common
start every tick. A source still missing at 10 s starts its file at its
own first tick when it delivers, and one that appears after the common
start is decided is not waited for. Nothing is played while it waits;
what is shown are the start cues (below). `StartGate` holds the rule. It makes the files agree
on where they start, so that a camera that needs seconds to deliver
its first frame does not leave the others starting long before it.

**Start cues.** A recording started with Start or `msr record` (not a
calibration run, which shows its own signals) shows on every recorded
screen, centred, the starting sign: "Starting the recording…" in white,
34 pt semibold, on a solid dark rounded rectangle (black at 80 %,
corner radius 18 pt; a translucent one washed out over a bright
desktop) with a soft shadow, from Start until the
common start; our own windows are recorded as they are, and a screen
file starts with the frame held from before the common start, at the
common start even when its display time is a little later than its
arrival (in the VM by 0.3 to 4.2 ms, which had started a file a tick
late, the end-to-end tests 2026-12-04), so its
first moments, up to about 0.2 s, show the starting sign. At the common start every screen recorded then shows the
green dot: a filled circle 56 pt across, a calm green (sRGB `#3DBE6B`
at 90 %) with a thin white ring (3 pt at 60 %) and a soft shadow, fading
in over 0.2 s and out over 0.3 s, gone 2 s after the common start. The
screen capture excludes no window, so every screen file starts with
the green dot on purpose: it shows the screen is included. A screen
added later shows neither. Each cue is a window of its own per screen
(matched to the screen capture's screen by its display ID), above
normal windows (the status bar level), on all Spaces, that takes no
clicks and no focus; Stop closes them. The recorder tells its observer
once that the common start has passed (`RecorderObserver`), asking the
start gate every 100 ms (`RecorderValues.commonStartPollInterval`,
*data*), as no source may ask once all have failed. `StartCues` holds
the values (*data*) and which screen shows which cue when;
`StartCueWindows` draws them.

**Camera picture delay (D94).** A camera delivers its frames some time
after the scene they show. A calibrated camera's frames are stamped
earlier by its picture delay when they arrive (a camera tick then waits
for them as before), so the camera file, its guide tracks and the
timeline file agree with the host clock; the value applied is the
camera file's `pictureDelay` in `recording.json`, the full shift. It is
the calibration file's value: the median of the camera's halfway delays
plus half its frame interval, so its flashes land on their sound on
average, each within half its frame interval and half a tick (a 30 fps
camera within a frame of the recording, about 3 in 4 within half a
frame; see calibration.md). An uncalibrated camera
is recorded as it comes, `pictureDelay` null. The value is looked up by
the camera's unique ID and the format it is recorded in.

**Audio input delay applied (D94).** A calibrated microphone's audio is
placed earlier by its audio input delay as it comes (in `AudioCapture`,
after the clock drift correction), so its file starts with the sound of
the common start and raw files stack in an editor without timecode. The
guide track and the audio delay measurement get the same shifted sound,
so the "Audio inputs" mix keeps its zero at the earliest input as
without calibration; the recorder tells `AudioDelays` which inputs are
calibrated. The value applied is the audio file's `audioInputDelay` (the system audio's: `systemAudioDelay`) in
`recording.json`. The system audio, when calibrated, is placed earlier by
the system audio delay in the same way, into its own guide track; it is
not in the audio delays. Between two calibrated inputs (the input
and the reference) a lag measured live is taken as 0 and logged as
`<file>: lag 121 ms early taken as 0, as <file> and <reference> are both
calibrated`; a repeating sound fooled the window measurement by about
120 ms on the owner's Mac. So an input and the reference both calibrated
have their audio delay from the first update, the reference's, logged as
`<file>: audio delay 0 ms, as <file> and <reference> are both
calibrated`, and the input joins the "Audio inputs" guide track at once,
without waiting about 20 s for its first counted window. The
lowest-numbered calibrated input being written is the reference (see
"Audio delay"). The mix waits for sound placed up to 0.8 s earlier
(`guideTrackSyncLimit`, see "Guide tracks"), and a calibrated input's
sound comes its audio input delay later than its place: one whose audio
input delay and placement add up to more would reach the mix after its
place was mixed, so it is not mixed and shown as not in the guide track,
with `calibrate again` in the Sync column, logged as `<file>:
not in the guide track, its sound comes 600 ms late by its calibration
and would be placed 300 ms earlier, beyond the 800 ms the mix waits for:
calibrate it again`; its calibration no longer fits. The log does not also
say how far it lies from the others.

**Where audio files end (D94).** Every audio file still being written at
Stop ends at the stop moment (`stoppedAt`, the shared clock when Stop
began; see the missing sound below), told to every audio capture at once: no audio at or after it is
placed, no file starts for sound at or after it nor at a first tick at or
after it, the events `no audio started` and `no audio stopped` are not told
for silence found at or after it, and a file that ends by itself before
its capture stops ends there too; a calibrated input runs on (its run-on) until its sound of that moment came,
plus a margin of 200 ms (`RecorderValues.audioEndMargin`, *data*), and the capture of every camera
runs on at Stop until its frames stamped up to the last tick's middle (half a tick after the stop
moment at most) have arrived: half a tick plus its picture delay, if it is on full calibration, plus a margin of
200 ms (`RecorderValues.cameraEndMargin`, *data*), so the last stretch of
its file, as long as its picture delay and half a tick, is not a repeated frame, its file still ending at the stop
moment (an uncalibrated camera stopped at once left its last tick the frame before, a repeat, in the end-to-end
`camera` scenario on 0f01376). Measured
on the owner's Mac, 2026-12-02: all files start at 3.0 s, the audio ends at
35.108 s and the video at 35.133 s (a video file ends at the first tick boundary at or after the stop moment: 35.133 s is the end of the last tick before it).
Stop's order for every audio source: the capture runs on as above, then stops taking buffers and finishes and
finalizes its file, and only then stops its source, for at most `RecorderValues.audioSourceStopBound` (2 s, *data*): a
source whose teardown hangs (ScreenCaptureKit's stop took 15 s inside replayd in a VM) cannot hold back a file's
finalization, and a stop past the bound is told in a detail line (`did not stop within`, see the
[troubleshooting log](../troubleshooting.md#an-audio-sources-stop-hangs-at-stop)) and goes on. The sources deliver no
buffer during their stop (both sources drop their delivery callback first), so nothing is lost by this order. A
capture that ends by itself (a lost device) likewise finalizes its file first and stops its source within the same
bound before it reports its end. Known limit: a screen's or a camera's stop is not bounded; a hanging screen teardown
holds back every file's finalization at Stop, audio included (the backlog).
A file still being written at Stop whose audio ends before the stop
moment is padded with silence up to it, so it ends there too, in chunks
of at most 1 s (`RecorderValues.stopPaddingChunk`, *data*), when its audio
ends within the no audio time (10 s, `RecorderValues.noAudioTime`) of the
stop moment. A shortfall above the gap tolerance (32 ms) is told as a gap
in the middle of a recording is: an `audio input gap` event, its `at` the
stop moment and its `length` the shortfall; a smaller one is padded and
not told. A capture that delivered nothing for longer than the no audio
time while running (also the system audio, which has no no audio
detection) is not padded: its file ends at its last sound, and the event
tells it. A file that ended before by itself (no audio, a gap, a failure)
is not padded.

**Timecode (D21, D31).** Every screen file and every audio file
carries a timecode track: local time of day at 30 fps, non-drop, the
clock time also on a day with a daylight saving change. A screen
file's timecode track has one sample, at its first tick, as is the
convention; the writer finishes that track at once, so a file
that is never finalized still carries its timecode (tested). An audio
file's timecode track is the same: `AVAssetWriter` writes it into an
audio-only fragmented `.mov`, and AVFoundation and `ffprobe` read it
back with its reel name, finalized or not (the proof of 2026-11-15,
tested). All files share t0 and the tick grid, so their timecodes
agree to the frame and an editor can place every file, also a
later-starting one, by timecode. Unproven until the owner's first real
recording with audio: that DaVinci Resolve reads the timecode of an
audio-only `.mov`, and how Kdenlive places the files (see "Open
questions").

**Encoding (D21, values are *data*).** HEVC 8-bit through the hardware
encoder in `.mov`; keyframe every 2 s; quality-targeted variable bit
rate with a ceiling. Audio AAC-LC at 48 kHz: in an audio file
128 kbit/s per mono track and 192 kbit/s for the system audio's stereo
track; in a screen file 64 kbit/s for the guide track "Audio inputs"
and 96 kbit/s for the guide track "System audio". Every screen is
recorded in SDR, also one
in HDR mode, with its colour space tagged so editors show the colours
unchanged (D24): the stream delivers 420v frames, which carry BT.709
(the experiment of 2026-11-15), and the screen file is tagged BT.709
for primaries, transfer and matrix. Apple's `SCRecordingOutput` is not used:
it writes a variable frame rate with its own track layout.

**Crash safety (D14, D21).** Files are written in fragments of 2 s
(*data*; independent of the keyframe interval), so a crash loses at
most the last 2 s; a video file up to 1 s more, as its fragment is
written only once its guide samples, mixed 1 s behind, arrive (D80),
and a camera file up to 0.5 s more again, its ticks waiting for late
frames (see "Cameras").

**Frame size (D11, D30, D44).** A screen file's frame size is the
screen's looks-like size (what macOS shows as "looks like", in points)
fitted into the recording resolution box: proportions kept, never
enlarged, each side rounded down to an even number. The size the
screen is drawn at (its pixels) is never recorded: a HiDPI mode that
looks like 1920×1080 on a 3840×2160 screen records at 1920×1080. The
box turns with a portrait screen (taller than wide): at 1080p a
2160×3840 screen records at 1080×1920 (D25). Examples: the built-in
screen, looks like 1728×1117, drawn at 3456×2234, records at Native
1728×1116 and at 1080p 1670×1080; a 4K screen without HiDPI records at
Native 3840×2160. While a screen's frame size stays the same, its file
continues, whatever else changed about the screen, a switch of its
HiDPI mode that keeps its looks-like size included. When the frame size
changes, the screen's current file ends and a new file starts at the
new frame size, like after a reconnect, with the event `screen frame
size changed` (the screen, the old and the new frame size) in the
manifest. At `native` the frame size is the looks-like size rounded
down to even numbers, so nearly every looks-like size change is such a
change; at `1080p` a change from 3840×2160 to 5120×2880 is not (both
give 1920×1080), while 3440×1440 to 1920×1080 is (1920×802 to
1920×1080).
The cost: a gap of under one second at the change in that screen's
video and guide tracks only; the audio files and the other screens'
files continue unbroken; a screen that flaps between modes makes many
short screen files, each valid.

**Audio (D12, D22, D31, D49).** One audio file per recorded audio
source, beside the screen files. Each recorded audio input gets its
own audio file, a `.mov` with one mono track per channel, named
`<label>, channel <n>`; the system audio gets its own audio file with
one stereo track, named `Audio 0 - System`. Every audio
file carries the timecode track with the source as its reel name and
the metadata items (see "Output on disk").

- **Sources.** Each recorded audio input has an `AVCaptureSession` of
  its own (D49), its PCM converted to 32-bit float at 48 kHz by the
  session's output; the system audio comes from a ScreenCaptureKit
  stream of its own on the main screen, with `capturesAudio`, our own
  process's audio included (recorded as is; the calibration run
  measures the system audio delay by its calibration tones), its video at 2×2 pixels and one frame a
  second and dropped, so a failing screen stream never takes the
  audio with it. The stream reads the main screen each time it
  starts, never an older reading. When the system audio's screen goes,
  its stream starts again on the new main screen, with the events
  `system audio stopped` and `system audio started`; `system audio
  started` is told once its file has started, at the file's start, so a
  restart that fails tells only its failure (D65). Which audio inputs are recorded
  follows the audio mode (D44): `none` none, `default-microphone` the
  default one, `wired` the default one plus every built-in and wired one
  (transport type built-in, USB, FireWire, PCI, Thunderbolt, HDMI,
  DisplayPort; Bluetooth, Bluetooth LE, virtual, aggregate, AirPlay,
  Continuity Capture, an unknown transport and one that cannot be read
  are not wired), `all-inputs` every input. The default microphone is
  recorded in every audio mode but `none`, whatever its transport, and
  followed (D34): when the default input changes, the event `default
  microphone changed` (`from` and `to`, the old and the new default
  microphone) is written, the old one's file ends if the audio mode no
  longer records it, and the new one starts after the settle time. A
  Bluetooth headset's microphone switches to call quality when
  recorded, and a virtual microphone often carries a copy of other
  sound, so those are recorded only under `all-inputs` or as the
  default microphone. A private aggregate (its composition's `private`
  key set) is no audio input in any mode: Core Audio makes one for a
  process, `CADefaultDeviceAggregate-<pid>-0` for ours as it plays the
  calibration tones while it records the system audio, which `all-inputs`
  recorded (the end-to-end `calibration` scenario, 2026-12-04); an
  aggregate a person made is listed as before. Audio inputs are known by their Core Audio UID,
  which is also `AVCaptureDevice`'s `uniqueID`; one whose UID cannot be
  read cannot be recorded, which is a problem.
- **Coming and going.** The recorder reads the audio inputs again
  whenever Core Audio reports a change of the devices or of the
  default input. An audio input that appears starts its audio file
  after the settle time (event `audio input connected`); one that
  disappears ends its file (event `audio input disconnected`). An
  unplugged input stops its session with
  `AVCaptureSession.runtimeErrorNotification` (-11808) and
  `AVCaptureDevice.wasDisconnectedNotification`, at once; the session
  does not resume by itself, so its file ends and a replug starts a new
  session and a new audio file ([end-to-end-tests.md](end-to-end-tests.md),
  "What research found for the recorder"). An unplug is no failure.
  One whose channel count changes ends its audio file and starts a new
  one. A screen event never touches an audio file, but sleep ends
  every audio file and wake starts new ones, as for screen files.
- **Placement.** An audio file starts at the first tick after its first
  buffer, and the samples before that tick are trimmed, so its timecode
  is exact; from there every sample is placed by sample count, not by
  its timestamp; the samples are those of the clock drift correction
  (below), so the count follows the shared clock. A buffer whose
  timestamp is more than 32 ms (*data*; one buffer of 512 samples is
  about 10.7 ms) ahead of the position its sample count gives is a gap,
  the event `audio input gap` with its `length` in seconds: a gap up to
  1 s (*data*) is filled with silence of exactly its length; a longer
  one ends the audio file and a new one starts (D46 point 7). A buffer
  behind that position is written by its sample count and is no gap.
- **Appends.** The placed samples are gathered and handed to the audio
  file's writer about 100 ms at a time (`audioFileAppendSamples`, 4800
  samples, *data*), as the guide tracks are handed over; silence for a
  filled gap, and the file's end, hand over what was gathered first. One
  append per buffer of 512 samples cost more CPU than the AAC encoder
  (about 1.9 % of a core more per input than appends of 100 ms, measured 2026-11-16, D62). A crash loses up to about 0.1 s more than
  with one append per buffer, which the owner accepted (2026-11-16); the
  decoded audio is the same sample for sample (`AudioFileWriterTests`).
- **No audio (D69).** An audio input that delivers exact zeros (every
  channel exactly 0) for 10 s (*data*), such as a microphone muted at the device,
  has no audio: its audio file ends where the 10 s are reached, the
  event `no audio started` is told there, and its State is `no audio`;
  its capture keeps running. Its first sample that is not zero is the
  event `no audio stopped` and starts a new audio file, at the tick at
  or before that sample: the zeros of two ticks before it (*data*) are
  placed first, so the tick grid's trim cuts nothing of the sound. An
  audio file starts only with sound, so an input with no audio from
  the start gets no file, and one whose file ended for another reason
  (a gap, a change of the channel count) starts its next file with
  its next sound; zeros shorter than 10 s within a file stay in it, as
  do those in the audio held until the common start (D94).
  The 10 s count from the recording's start or from the last file
  end: zeros before a gap or a change of the channel count count for
  nothing after it, so an input that alternates shorter zeros with
  gaps is never no audio, and each gap is its `audio input gap` event.
  This is decided on the corrected audio, which keeps zeros exact.
  Each capture of an input detects no audio on its own: after a
  capture restart a continuing silence is reported as `no audio
  started` again, without a `no audio stopped` in between. The
  system audio is excluded: silence is normal there. No audio is no
  problem and no failure: nothing red, no problem entry, `result`
  unchanged. 2 s would have split the speech pauses of a noise-gated
  microphone into many files. **Silent after gaps (D81):** no audio
  whose zeros began within 10 s (`silenceAfterGapsTime`, *data*) after
  one of the input's own `audio input gap` events (any of them from
  10 s before the zeros began up to the no audio; the input's own: found
  by its device's UID, not by its name, which two devices can share) is
  the input broken by those gaps, as a BRIO's microphone was in the owner's recording of
  2026-11-24 06.30.02: a red problem, `The audio input <name> sends
  only silence since its gaps at 0:25` with the error `unplug and plug
  it in again`, told and counted as any broken source, its line in the
  window saying so until its sound returns (see "Status window").
- **Level meters (D69).** Each audio source with a running capture,
  the system audio included, has a level meter: the sample peak of
  each incoming buffer (the largest absolute sample of any channel,
  before the clock drift correction), in dBFS on the scale from −60 to
  0 dBFS (*data*). The status window draws the highest peak since its
  last drawing, never older than the peak hold, as a bar 10 times a
  second while it is open, and only then; the peak hold, the highest
  peak kept for 1.5 s (*data*) unless a higher one comes, as a mark.
  The bar and the mark are each red from −1 dBFS (*data*), otherwise
  green and the text colour. `msr record` has them in the same status
  window, not on its status line.
- **Input volume (D69).** Each audio input with a running capture has
  its input volume followed: the device's own volume, as macOS's Sound
  settings call it, through Core Audio's virtual main volume of its
  input scope (`kAudioHardwareServiceDeviceProperty_VirtualMainVolume`),
  0 to 1. Where Core Audio says it can be set, the status window shows
  a slider that sets it; where not, no slider (a grey one reads as
  forbidden). Setting it changes it for every app on the Mac, and Stop
  does not reset it. Every change, from the slider, a knob or another
  app, is read when Core Audio reports it to a listener and every
  0.25 s (*data*, for a change that is not reported), and once the
  volume held still for 0.5 s (*data*) it is the event `audio input
  volume changed` with `from` and `to`, at the time it reached the new
  volume, to the thousandth; a change that has not held still when
  the capture ends is told then. Each audio input's file records
  `inputVolume` at its start. A volume Core Audio refuses to set is
  the problem `The input volume of <input> cannot be set`, and a
  listener it refuses `Changes of the input volume of <input> cannot
  be followed`; each clears once it works. Which inputs can be set,
  whether a knob reaches the listener and whether lowering the volume
  prevents clipping are checked by the owner by hand: no agent sets an
  input's volume (D48).
  A stereo track's samples are interleaved straight into the sample
  buffer's memory.
- **Clock drift.** An audio device runs on its own clock, up to 117 ppm
  off the host clock (measured), and `AVCaptureSession`'s timestamps
  follow its sample count, so drift shows as no gap; the system audio's
  timestamps follow its sample count too (measured on the owner's Mac).
  Every audio source's sound, the system audio's too, goes through a
  clock drift correction that resamples it continuously so its sample
  count follows the shared clock; one code path, no bypass. The job is
  that an audio file stays within a frame (33 ms) of the shared clock
  over hours; under 1 ms is the engineering target. How far the sound
  falls behind is measured from when the buffers arrive: a buffer's
  lateness is its arrival minus its timestamp, and since a buffer can
  arrive late but never early, the smallest lateness is the device's
  clock against the host clock (a straight line to 0.04 ms for an audio
  input; [end-to-end-tests.md](end-to-end-tests.md), "What research
  found for the recorder"). The buffers are grouped by arrival in
  intervals of 1 s (*data*); each interval with a buffer gives a point,
  its smallest lateness at the arrival of that buffer, and the points of
  the last 20 s (*data*, the horizon) are kept. The device's clock is
  the lower support line of those points: the line on or below every
  point, no steeper than ±1000 ppm (*data*), with the smallest sum of
  distances to them, found exactly (its slope is one between two points
  or a limit). Late stretches, the system audio's catch-up bursts (one
  second's smallest lateness is a sawtooth of up to 5.6 ms) and sparse
  intervals lie above the line and do not move it; the measurement never
  depends on the correction. A source's buffers in the first 2 s
  (*data*) from its start are not measured: the system audio's buffers
  arrive about 22 ms less late in its first second than from then on
  (measured on the owner's Mac, 2026-11-26), which would be taken as
  drift and, through the reference, kept for the whole file (D92). An
  estimate needs at least 5 points (*data*) spanning at least 10 s
  (*data*). The first estimate's line at the first point is the
  reference; the line at an interval's end minus the reference, plus the
  drift from the start to the first point, is the sound that must have
  been added by then. That drift is the kept slope over that time, as
  at a gap, fixed once the clock drift is shown (10 estimates). The rate
  is the line's slope plus what is still off divided by 10 s (*data*,
  the catch-up time), limited to ±1000 ppm. Without a fresh estimate
  (intervals without buffers, or too few points after a pause) it stays
  as the latest estimate set it for up to the catch-up time since that
  estimate, then becomes the kept slope: the median slope of the last up
  to 60 estimates (the clock drift shown), 0 before the first; the
  median ignores the tilted slopes of a stall while they are under half
  of the kept ones. What it does, simulated by the tests' simulation
  (its buffers arrive in order, so those held up by a stall queue behind
  it; the worst of 20 seeds, the correction against the true offset from
  30 s on): a steady device within 0.31 ms over 600 s, its clock drift
  shown within 1.1 ppm from 60 s and 0.65 ppm from 120 s; a source in
  bursts like the system audio within 0.34 ms, also twice as deep, and
  within 0.74 ms in each of the measured pattern's 4 phases; the
  system audio's start, its first second 22 ms less late, within
  0.34 ms at 0 and -115 ppm; buffers of
  8192 samples within 0.7 ms, 16384 within 1.6 ms; a slow wander (±5 ms
  over 300 s) within 1.5 ms; a stall of 4 s within 0.34 ms; buffers
  delivered in 1 s of every 2 s, the other intervals empty, within
  0.08 ms at 0 ppm and 0.31 ms at -116 ppm; nothing for 4 s then all at
  once within 0.29 ms; pauses of 5 to 60 s, ending in a gap, within
  0.12 ms from the gap's end, an hour within 1.03 ms (0.65 ms with the
  mean as the kept slope; the median raised it). Its limits, measured
  the same way: the line tilts whenever late points outweigh the others
  in the horizon, which empty intervals make easier, until the late
  points leave the horizon: nothing for 8 s with the backlog drained
  over 6 s 6.8 ms off; a stall of 6 s or more can tilt it (6 s 0.85 ms
  at -116 ppm, 5.2 ms at +48.6 ppm), of 7 s up to 6.2 ms, of 9 s with
  the buffers queued behind it up to 8.3 ms, of 30 s up to 30 ms; a
  source at its lowest only once in 12 s with the rest 6 ms higher
  swings by up to 3.2 ms all the time. A gap after a tilt adds the kept
  slope's error times the gap's length, small while the tilted slopes
  are under half of the kept ones (a 600 s gap at once after a stall of
  9 s moves the correction by up to 0.26 ms, of 20 s 0.84 ms, of 30 s
  2.5 ms; a 3600 s gap after 9 s 1.6 ms); after a tilt that lasted
  longer than the median covers, the kept slope is the tilted one (a
  stall of 40 s, then a 600 s gap within 30 s: 530 ms). The reference
  comes from the first estimate's about 10 s of points and is never
  revised: a source at its lowest only once in 8 s can start up to
  4.1 ms off for good, depending on where its lowest second falls after
  the 2 s not measured (within 0.93 ms in three of its eight phases; the
  measured 4 s pattern within 0.74 ms in all four). A less-late start
  longer than the 2 s not measured is taken in full, as before (2.2 s
  of 22 ms: 24 ms off), and a stall at the start (buffers 0.5 to 4 s
  late for 4 s) beginning 1 to 2 s after it leaves 7.9 to 9.9 ms off
  for good (one beginning at 4 to 6 s up to 3.2 ms). A lasting step of
  the delivery delay is followed as if the clock had stepped (up after about 20 s, down at
  once) at up to 1000 ppm, and a step down overshoots (1.1 ms on 2 ms,
  2.1 ms on 4 ms). One early buffer pulls the line down for the horizon
  and is amplified: 20 ms early up to 12.3 ms off, 6 ms early 8.9 ms,
  3 ms early 4.4 ms, and up to 42 s until back within 0.5 ms. The clock
  drift shown stays within 1 ppm through a step and within 3.1 ppm
  through a stall of up to 30 s; after a longer one it is the tilted
  slope until the tilted estimates are under half again (a stall of 40 s
  from 100 s: off by up to 884 ppm, more than 5 ppm off from 131 s to
  188 s, so about 90 s from the stall's start), so a file ending then
  carries a wrong `clockDriftPpm`. A fast wander (a period under about a
  minute, as the Logitech BRIO's) is not followed and comes out worse
  corrected than not: ±0.5 ms with a period of 12 to 40 s up to 1.5 ms
  off, a rate alternating by ±100 ppm every 12 s up to 1.98 ms (1.2 ms
  uncorrected). On the real arrivals of six sources (probes on the
  owner's Mac): BlackHole within 0.05 ms, MacBook Pro Microphone
  0.11 ms, CalDigit Thunderbolt 3 Audio 0.28 ms, Razer Seiren V3 Mini
  0.48 ms, Logitech BRIO 0.93 ms against its 5 s envelope; the system
  audio's correction ended at 0.09 ms, its rate within ±67 ppm (that
  probe did not cover the system audio's start). The
  resampler is a polyphase Kaiser-windowed sinc of 64 taps (*data*), its
  phases interpolated linearly; it adds no latency to the timestamps and
  holds back the 32 samples its filter needs ahead until the next buffer
  or the capture's end. Every source passes it, even at rate 0: it is a
  low-pass above 20 kHz (−0.07 dB at 20 kHz, −2.0 dB at 21 kHz), so an
  audio file is not sample-identical to what the device delivered. A gap
  (as under Placement) or a change of the channel count ends a segment
  of the correction: the held-back samples go out. A device's clock
  keeps drifting while no buffers come, so at a gap the interval before
  the gap is closed first, its estimate taken against the correction
  before the jump; then the correction grows by the kept slope times the
  gap's length, as a jump, not resampled. What was still off before the
  gap is still off after it (the status shows it unchanged); the rate is
  the kept slope until the next estimate, which catches that up. The
  next segment starts at its own timestamp plus the correction applied
  so far, so a gap reaches the audio file and the guide track as a jump
  of its length plus that drift. This assumes a source's timestamps keep
  following its sample count across a gap; with `--debug` each gap
  writes a line with the correction applied, the drift added for the gap
  and the lateness before and after it, which shows if they do not. The
  clock drift shown is the kept slope, the median slope of the last 60
  estimates (*data*), shown from the 10th (*data*) on, so from about
  20 s. In the recording manifest each audio file has
  `clockDriftCorrection`, the sound the correction added during the file
  (negative: removed; the drift added at a gap filled with silence is in
  it, as longer silence; the drift added at a gap that ends a file is in
  neither file), to 0.0001 s, and `clockDriftPpm`, the clock drift shown
  at the file's end, positive when the source's clock runs fast, to a
  tenth of a ppm, null if not measured by then.
- **Audio delay (D77).** Some audio inputs deliver their sound later
  than others by more than their clock says: on the owner's Mac on
  2026-11-23 a DJI Osmo Pocket's microphone was 450 ms to 590 ms later
  than a Razer Seiren's, while Core Audio's latency properties reported
  0 to 1.5 ms for every microphone. So the recorder measures it while
  recording: each audio input's corrected sound also goes, mono at 8
  kHz (each 6 samples averaged), into a ring of its latest 12 s
  (`AudioDelayFeed`); every 10 s, off the capture queues and the main
  thread, each audio input's newest file, while it is being written, is
  cross-correlated (`AudioDelay`, Accelerate's FFT, one setup per size shared by the process: the recorder holds one 2^18 setup, about 17 MB, from its first measurement until the process ends, and a recording with one audio input never allocates it) with the reference's
  over their latest common 10 s, searching ±1 s. Every
  audio delay is against the recording's **anchor**, the first input
  whose file is written, its own 0. The reference is the anchor at
  first, the lowest-numbered calibrated input being written when there
  is one (D94): one that starts after another became the reference
  takes over from it while the reference in use is not calibrated and
  no window has counted since the anchor became the anchor. The old,
  uncalibrated anchor then leaves the guide track until it is measured
  against the new reference. The reference in use stays the reference while its capture
  runs and its newest file did not end on no audio, so every input is
  measured against the reference in use, the anchor's own changing
  audio delay included; a file of it ending on a gap or a channel
  change, its next file following, neither changes the reference nor
  starts anything over, and while it has no file open nothing is
  measured that cycle. **One rule for the reference, the whole
  recording (D90).** The reference stays while windows count against
  it. A **reference miss** is a measurement with no counted window
  against the reference while another input being measured had sound; it
  also correlates the other inputs with sound pairwise, over the same
  windows (each window of the measurement ends at one common end, an
  input more than a window behind the reference not holding the others
  back). If no pair's window counts, nothing moves: no level, peak or
  other score picks a reference, only a counted window. If some count,
  the reference moves to the input the most others count against (a tie
  goes to the lowest number), the lags of the inputs counted against it
  applied at once, so they are synced from that measurement on: to such
  an input that has an audio delay, if there is one, as a **re-base**
  (every audio delay kept, the lags measured against it from then on);
  else it becomes the new anchor and every input starts over, but only
  when its group, it and the inputs counted against it, outnumbers the
  **anchor's group**: the anchor and each other input being written with
  2 counted windows since it became the anchor
  (`audioDelayGroupWindows`, *data*). One counted window, as a burst on
  an empty line-in gives, proves nothing. Once it is in no audio (muted,
  D69) or its capture ended (unplugged), the reference goes to the
  lowest-numbered input being written that has an audio delay, a
  calibrated one first (D94), whose
  own audio delay turns its lags into ones against the anchor; with
  none such, the lowest-numbered input being written, a calibrated one
  first, becomes the new anchor (see below). The lags of a measurement against a reference
  that moved while it ran are dropped and count toward none of this.
  The reference stays with the input it moved to: the anchor's
  returning file does not take it back (D85). So a near-silent, dead or
  humming input 1 hands the reference on at the first measurement in
  which two other inputs share sound; a healthy reference whose window
  falls just short once while two synced inputs match (the owner's Mac,
  2026-11-26: clarity 11 against 12, the pair at 68), or that goes quiet
  while they talk, hands on to one of them and every sync is kept. Known
  costs: two inputs carrying one signal the room's microphones do not
  hear (two loopbacks of a call, two inputs of one device) can take the
  reference while the room is quiet at the start, and the room's two
  microphones then never outnumber them (the audio mode Wired, the
  default, keeps out only the virtual case: it records no virtual input
  but the default microphone); two rooms taking turns every 10 s start
  over every turn. **Why the sound picks the reference, not the default
  microphone:** macOS moves the default microphone on its own, and
  being the default says nothing about hearing what the other inputs
  hear; only a counted window shows that. The default microphone plays
  no part (D80, amending D77). The system audio is
  neither measured nor the reference. A window counts
  only when its match is clear, the peak of |correlation| at least 12
  times its median over the searched lags (the measured windows gave 13
  to 68 when clear, 5 to 9 when not), and not when either side is
  silent or the window starts before the file. **A file's audio delay
  (D80)** is set by its first counted window's lag (the seconds by
  which the file's sound is later than the reference's), set once more
  at 3 counted windows to their median if that lies more than one frame
  (1/30 s, `audioDelayTolerance`, *data*) away, and after that changes
  only when the median of the counted windows of the latest 60 s
  (`audioDelayChangeWindowSeconds`), at least 5 of them
  (`audioDelayChangeWindows`, *data*), lies more than a frame away from
  it: a single stray window never moves it, a lasting change (an Osmo's
  audio delay moved from 558 ms to about 470 ms within 90 minutes, Rec9)
  does once it holds. A
  new file of an input (the same device in the same recording: after a
  gap, no audio, a replug or a restart) whose earlier file had an audio
  delay starts with it, carried over, until its own first counted window
  confirms it (within a frame: nothing changes but its status) or
  replaces it; the owner wanted the audio delay kept after a gap or a
  replug. A device's newest file stays its file while its capture runs,
  also once it ended (as on no audio), until the next one starts, so a
  new file that starts before the earlier one's end is told still
  carries it over. The anchor's files, those of its device that start
  while it is the reference, are 0, listed as such. Once the reference
  is another input, the anchor's file being written starts from its own
  0 (shown as such, not as carried over; hindsight keeps it for the
  stretch before its first window against the new reference) and is
  measured against the reference in use like any other input,
  and so is a new file of the anchor's device, carrying over its earlier
  file's audio delay: an Osmo that comes back about 100 ms less late
  after a replug is followed (D85, the owner's recording `2026-11-24
  20.55.08`), and so is an anchor whose audio delay creeps (D90).
  Another reference keeps every audio delay: the lags against it are
  re-based onto the anchor through its own audio delay, which stays as
  it was while it is the reference (a shortcut: it is not measured
  then), and the mix keeps every input. When the reference moves to an
  input without an audio delay (no input being written but the anchor
  having one, or a reference miss's start-over), that input becomes the
  new anchor, and every input starts over (no audio delay holds, nothing
  is carried over), its audio delay against the old anchor taken as 0
  (a shortcut); the entries the files being written had are cleared, as
  they were against an anchor that no longer is one; a file that ended
  keeps its list (D90). An entry is the
  file's audio delay against the anchor, negative when earlier, and
  changes only when the file's own changes: a new earliest input changes
  no other file's entries. Measuring ends at Stop. Each change goes into
  `recording.json` as an entry of the file's `delays` (a file that ends
  keeps its list), rewritten with hindsight at Stop (see "Output on
  disk"), and the timeline file places each stretch of the
  file by its entry less the smallest of the files' latest audio delays
  (never above the anchor's 0), so the earliest input is at 0, a file
  never measured and the system audio unchanged. The
  status window's Sync column shows `in sync` for it, `reference` for the
  anchor's own file, the earliest included (D86), and its mouse-over how much earlier
  the mix places the file (`Placed 553 ms earlier`, `; carried over`). The
  audio files are not changed; the "Audio inputs"
  guide track places each input by its audio delay (see "Guide tracks",
  D80); the detail lines say every decision (see "Logging").
- **Failures.** A failing audio capture or writer and a full disk are
  handled for an audio file as for a screen file (below): the file
  ends, the event (`audio input failed`, `system audio failed`, `audio
  file writer failed` with its `error`, `audio file writer fell behind`
  when the writer took none of the last 2 s of samples, or `disk full`)
  and a problem are told, a failed capture is started again with the
  same back-off, a failed writer at once, backing off only when it
  fails again within 10 s of that restart (D88), and after a full disk
  a new audio file starts once there is
  room. Such an end is a failure event (D47); an unplug and a gap are
  not. It makes the recording's `result` `problems` only with a call
  to action (D91): a full disk, or a source not back within 10 s or
  whose failures add up to 10 s. As for a screen, a source lost a second
  time while it is still listed and recorded, with no change of the
  audio devices (an audio input) or of the screens (the system audio)
  in between, is a failure: `audio input failed` or `system audio
  failed` with that as its `error`, a problem and the back-off. When an
  audio file ends, the samples still waiting for its writer are
  written for at most 2 s; its `end` counts only what the writer took,
  and samples left over are lost: `audio file writer fell behind` with
  its `error`, a failure, and a problem.
- **Guide tracks.** For playback and waveform sync, every video file
  (screen file and camera file, D74) also carries guide tracks (audio
  only writes no video file, so no guide track, D62): "Audio inputs", one mono mix of the
  recorded audio inputs, unless the audio mode is `none`; "System
  audio", stereo, unless system audio is off. The two are never mixed
  together. For "Audio inputs" each audio input is averaged to mono, the
  inputs are summed at unity gain, so a silent input never lowers a
  live one, and a soft limiter keeps the sum within ±0.501, −6 dBFS
  (`limiterCeiling`): unchanged up to 0.251, −12 dBFS (`limiterKnee`),
  above it `0.251 + 0.250 · tanh((|x| − 0.251) / 0.250)` with its sign
  (D52, D75; the ceiling was 1.0 until an audit of a recording on the
  owner's Mac, 2026-11-23, found AAC decoding a loud thump limited to
  1.0 to 1.14 to 1.19). The AAC encoder (64 kbit/s, a cutoff near
  16.5 kHz) overshoots the limiter by up to 1.6×, depending on the
  material; in a simulation on that recording the mix decoded to at
  most about 0.78, roughly 2 dB below full scale, but the decoded peak
  is not bounded. A true-peak limiter (a low-pass and lookahead) is
  deferred. "System audio" is clamped to ±1. **Where "Audio inputs"
  places each input (D80):** the mix runs 1 s (`guideTrackDelay`,
  *data*) behind real time, so every source's buffers have arrived, also
  those of an input placed up to 0.8 s earlier; the video file's frames
  are still written live, its guide samples carry their own time. The
  anchor is in the mix from the start, and so is a calibrated input
  beside a calibrated reference, its audio delay the reference's from
  the first update (D94); any other input joins only
  once its file has an audio delay (see "Audio delay"; before that it
  is received but not mixed, `syncing…`, or `no clear
  sound`), and a
  file carrying its earlier file's audio delay over is placed, or not
  mixed, at once. Each input is placed earlier by its audio delay less
  the smallest latest audio delay of the inputs mixed, the mix's zero,
  so the earliest input in the mix is not moved and none moves more
  than 0.8 s; a calibrated input's audio input delay is already taken
  off as its audio comes (D94), so its sound is on the host clock and the
  same zero holds; an input whose file ended (no audio) keeps its audio
  delay and its place until its capture ends, so a noise-gated earliest
  microphone falling silent moves no other. An input that moves
  crossfades from the next sample to mix: over 20 ms
  (`guideTrackCrossfade`, *data*) where it was placed fades out
  linearly while where it is placed now fades in, then only the latter
  plays; a move repeats or skips its size of sound in the guide once.
  The mix keeps each source's samples from the next position to mix on,
  so an input moved later finds them still there. **Which audio inputs
  "Audio inputs" mixes (D80, D90):** decided afresh from the audio
  delays alone at every measurement and every file's start or end,
  nothing remembered: every audio input whose capture runs that has an
  audio delay (by its newest file), unless their audio delays lie
  further apart than 0.8 s (`guideTrackSyncLimit`, *data*, the most the
  mix shifts an input, early or late; compared with a tolerance of a
  quarter of a sample at 8 kHz, below the half-sample step of a
  median); then the largest set within 0.8 s of each other, on a tie
  the set holding the reference, else the one with the earliest input.
  An input outside it is not mixed in any video file, the anchor
  included, so an Osmo as input 1 more than 0.8 s late against two
  microphones in sync with each other is not mixed; it is mixed again
  once its audio delay fits, the audio delay's own rules keeping it from
  going back and forth. Nor is a calibrated input whose audio input
  delay and placement add up to more than 0.8 s, as its sound would
  reach the mix after its place was mixed (see "Audio input delay
  applied", D94); the earliest input is placed by nothing, so the zero
  holds. Its status row says so, `· not in the guide
  track, 950 ms from the others` (from the furthest input mixed), and so
  do the recording log's detail lines; there is no event and no
  problem: nobody can act on it, and only a problem a person can act on
  calls for attention (the owner, 2026-11-26). Not the distance from the
  reference instead of sets: that mixes inputs up to 1.6 s apart in a
  mix that shifts at most 0.8 s, and with the reference the late one (an
  Osmo as input 1) keeps only it, the guide late against the picture. A
  source taken out of the mix is cut. Its own audio file is unchanged
  and the timeline file still places it by its audio delays. Each source is placed by its own
  timestamps, placed earlier as above, and a source that is missing is
  silence in its guide track. The mix is handed to every open screen
  file every 100 ms (*data*); a video file's guide tracks cover
  exactly its own time, so a frame size change gives them the same gap
  as the video. A video file listens to the mix until its last mix:
  stopping hands it every mix handed over before, and its last mix
  takes, from the samples the sources delivered and not mixed yet, the
  rest up to the end of its video, without taking them from the other
  video files. Before it takes its last mix, a video file waits
  until every source mixed in each guide track has delivered its
  samples up to the end of its video (and an input placed earlier that
  much beyond it), for at most 2 s (`audioWaitBoundSeconds`,
  *data*); if the wait runs out, it mixes what is there, and a source's
  samples that have not come are silence in it. At Stop the audio
  sources stop only after every video file's last mix. Its last mix
  is joined into one buffer per guide track,
  cut at the end of the video, and waits for the writer as long as its
  ticks do, so its guide tracks end with the video (D51). Should the
  samples not mixed yet start after what the file received, it writes
  up to there, never silence in their place; that, or a writer that
  does not take the last mix in time, is told as a problem at the
  file's end. A file ended by a failure (its writer failed or fell
  behind) gets no last mix, so its guide tracks may end early.

**A failed file's end (D66).** A file whose writer failed is not
finalized, and its entry in the recording manifest ends where the file
really ends, not where the writer was last given a frame: after the
file is closed the recorder reads its duration (`AVURLAsset`, loaded
asynchronously), and the end is the file's start plus that duration. A
problem on the file, `Screen file <name>` or `Audio file <name>`, says
`the file ends at <t> s, the writer failed at <t> s: <n> s of the
recording are lost`, with the times in seconds from the recording's
start; no such problem when nothing is lost. A file that cannot be read
at all ends at its start, and the problem says so with the read error.
The failure's event and its problem stay at the failure's time, the end
the writer was given. A file that is finalized, or ended without a
writer failure (such as samples lost at the end of an audio file), keeps
the end it had. A file whose writer failed ends at once: no waiting
ticks, guide samples or last mix are waited for, as the writer takes
nothing more (D88). The failure is known only once the writer reports
it: in the end-to-end run of 2026-11-25 the virtual machine's encoder
stopped taking frames at 6.6 s and reported its failure about 3 s later
(its own reply timeout); the recorder ended the file 0.1 s after that.

**Screen identity.** A screen is known by the UUID macOS gives it
(`CGDisplayCreateUUIDFromDisplayID`), never by its display ID, which
changes when a screen comes back, nor by its name, which macOS may
change ("MSR Test (1)"). A screen that comes back with the same UUID
keeps its number and its name in the file names for the whole
recording. Whether a real screen keeps its UUID after it was
unplugged is UNVERIFIED (the owner's check on the first build). In a
file name, `/` and `:` in a screen's name become `-`, so a name never
stops a screen from recording. A screen reached through another port
(a monitor with two USB-C inputs) may be another screen, with its own
UUID and number: macOS treats it so, and so does the recorder (D46).

**Screens coming and going (D14).** A screen that appears gets a
stream and a screen file (event `screen connected`); one that
vanishes has its file finalized (event `screen disconnected`). A
screen that is asleep counts as disconnected; that macOS's screen
change callback fires when a screen falls asleep is [ASSUMED]. When
a screen is unplugged, its stream ends first, with ScreenCaptureKit's
`noCaptureSource` (-3815), and macOS's screen-change notice may come
seconds later (8 s for the Wacom One, observed in the owner's run of
2026-11-15, `--debug` log). That stream end is no failure: the screen
file ends as on a disconnect, with no `screen stream failed` event and
no back-off; the event `screen disconnected` comes with the notice. A
screen still listed one settle time after such a stream end gets a new
stream, as after any change, without a failure event. Only the first
such end is free: if the stream ends with `noCaptureSource` again with
no screen-change notice for that screen in between, it is a failure
(`screen stream failed` with its error, back-off, and a problem told),
so a screen that stays listed but cannot be captured never goes
unrecorded silently. A stream that ends while the screens cannot be
read keeps the screens as last read: no screen counts as gone or
changed until a reading succeeds. Any other stream error is a failure: a stream that fails finalizes its file and is restarted after 1 s,
backing off to 10 s (*data*), for as long as the screen exists. A
screen file whose writer failed is different (D88): a failed
`AVAssetWriter`'s status is final, so its file ends at once and a new
stream and file start at once, with no back-off, as soon as the
screen, as read then, has been unchanged for the settle time; only a
writer that fails again within 10 s (`writerFailedAgainWithin`,
*data*) of that restart backs off, 1 s rising to 10 s, so a broken
encoder cannot loop. Each
gap is an event in the manifest. A screen's stream starts, or starts
again, only once the screen has been unchanged for the settle time,
1 s (*data*): a mode change that macOS reports as a disconnect and a
reconnect, or modes switched through quickly, so make no burst of
short screen files. When a mode change gives a new frame size, the
current screen file runs on through the settle time, with the picture
scaled to the old frame size (never observed: the code reads no
buffer's size or format, and the `capture` detail lines of "Logging"
show what the frames are), and then ends; the stream is stopped and
a new one started at the new frame size, the same path as a reconnect
(`updateConfiguration` is not used: never tried). The gap is the
restart only. Target, checked by the end-to-end tests: a screen's file
starts within 1 s (*data*) after its settle time ends, the new
stream's first frame included (D63).
- **Mirroring:** a screen that starts mirroring another
  (`CGDisplayMirrorsDisplay`) ends its screen file with the event
  `screen mirroring started` (the screen and the one it mirrors);
  when mirroring stops, a new screen file starts with `screen
  mirroring stopped`. The screen keeps its number.
- **Main screen:** a change of the main screen is the event `main
  screen changed`; the numbers stay.
- **Sleep and wake:** at sleep every file ends (event `sleep`); at wake
  (event `wake`) new files start, the screens after the settle time.
  The audio's wake runs whether or not the screens can be read: a wake
  whose screens cannot be read tells "The screens cannot be read",
  still writes the `wake` event and restarts the audio inputs, and the
  screens start after the settle time from the next reading of the
  screens that works.

**Screen check (D45).** Every frame is checked before it is kept: the
rectangle ScreenCaptureKit attaches to it (`SCStreamFrameInfo.screenRect`)
must be its screen's bounds (`CGDisplayBounds`, held in memory and
read again when the screens change). It reads no pixels. A frame that
fails is never written, and its tick repeats the last frame that
passed. Why: after a screen reconnects, ScreenCaptureKit can deliver
another screen's picture on its stream, and a restart does not clear
it (the experiments of 2026-11-13 and 2026-11-15 with virtual screens,
[end-to-end-tests.md](end-to-end-tests.md), "What research found for
the recorder"); a frame then carries the other screen's rectangle.
After 30 failing frames in a row (*data*), not counting those within
the settle time after a screen change, the screen file ends with the
event `screen shows another screen's picture`, `msr record` names the
screen on standard error, and the screen is tried again only after its
next change; its problem, the screen not captured, calls to no action,
also past 10 s (D84, the owner's table). Its limit: a frame whose
rectangle is right can still be black (seen once, cause unknown); the
check cannot see that. That `screenRect` and `CGDisplayBounds` are
comparable as they are, in points and the same coordinates, is
[ASSUMED]; the builder checks it with real frames.

**Cameras (D74).** Each camera the camera mode records gets a camera
file made exactly as a screen file: the same writer, the same 30 fps
tick grid on the shared clock (the newest frame at each tick, repeated
when the camera delivers none), HEVC, timecode, the same guide tracks,
no audio of the camera's own.

- **Which cameras.** The cameras are AVFoundation's video devices
  (built-in, Continuity Camera, Desk View, external). The default camera
  is `AVCaptureDevice.default(for: .video)`. An iPhone camera is a
  Continuity Camera or Desk View, or a camera connected by Continuity
  Capture. A camera is virtual unless AVFoundation lists it as built in,
  as a Continuity Camera or Desk View, or connected by built-in, USB,
  FireWire, PCI, Thunderbolt or Continuity Capture (the transport types
  as Core Audio names them), such as OBS Virtual Camera; an unknown
  transport is virtual. Every other camera is real. None records no
  camera, Default camera the default camera if it is real, All real
  every real camera, All every camera, virtual and iPhone cameras too
  (the owner, 2026-11-22). A suspended camera
  (`isSuspended`, such as a laptop's with its lid closed) is not
  recorded, and its file ends when it is suspended and starts again
  after the settle time when it is resumed; the recorder and the app
  observe the suspension and read the cameras again when it changes.
  The lid itself is read too (`LidSensor`, `SystemLid`: IOKit's `IOPMrootDomain`
  property `AppleClamshellState`, absent on a Mac without a lid, which reads as
  open) when the cameras and audio inputs are listed: with the lid closed the
  built-in camera (transport type built in) and the internal microphone (Core Audio UID
  `BuiltInMicrophoneDevice`, `RecorderValues.internalMicrophoneUID`, *data*; the headset jack's
  input, `BuiltInHeadphoneInputDevice`, is built in too and still works) are
  `isLidClosed`, left out as a suspended camera is, shown `(lid closed)`,
  with no problem, no "no audio" and no calibration row; `LidWatch`
  (an IOKit interest notification on the same entry, told with whether the lid is
  closed only when the lid changed; the recorder builds it through `RecorderDevices`,
  as the audio inputs' watch) makes the recorder and the app read both lists again, so the built-in
  sources join when the lid opens as a plugged-in device would, after the settle
  time, and leave when it closes. In a recording each change is an informational
  event, `lid closed` or `lid opened`, in `recording.json` and the recording log,
  neither a problem nor a failure. Where it cannot be followed the recorder says
  so in the unified log only.
- **Format.** A camera's box is the recording resolution's box limited
  to 1920×1080 (*data*, `RecorderValues.cameraLargestSize`) while the
  setting `limitCameras` is on, the default; off, the recording
  resolution's box alone (the owner, 2026-11-23: "for the webcam
  resolution clamp I'd like a toggle"). With the limit, at
  Native, 4K and 1440p a camera records at most 1920×1080, or 1080×1920
  upright, and at 720p 1280×720 (the owner, 2026-11-23: "quality and
  reliability trumps all"). The reason for the default: at Native a BRIO (USB 3) opened
  4096×2160 and a DJI Osmo Pocket (USB 2, on the same dock controller as
  a USB microphone and the keyboard) 3840×2160; the system log showed
  about 1100 USB errors, the BRIO stalled and the microphone's file was
  padded with zeros. At 1080p the same two cameras (1920×1080 and
  1080×1920) gave no USB error, no stall and no late frame. The limit is
  set before the start, never adapted while recording. Per frame size
  the variant with the lowest highest frame rate that still reaches 30
  fps (a rate rounded to whole frames), or the fastest where none does.
  As for screens (the owner, 2026-11-22): each format reaching 30 fps,
  of any aspect ratio (16:9, 9:16, 3:2, square), records its size
  fitted into the camera's box as a screen's looks-like size is (never
  enlarged, a portrait format against the box turned upright); the
  format with the largest recorded size is chosen, and of formats with
  that same recorded size the smallest, the least to decode. Of formats
  that record as much and are as large (such as 1920×1080 and
  1080×1920), the one turned as the camera's active format (portrait,
  landscape or square) is opened, as the camera's own orientation tells
  which picture it means: the Osmo in its 9:16 mode runs in 1080×1920
  and also lists a 1920×1080 with that picture pillarboxed in it, while
  the FaceTime HD Camera, offering 1920×1080, 1080×1920 and 1552×1552,
  runs in 1920×1080. Without an active format, or still tied, landscape
  goes first, then the narrower, whatever the camera lists first. So at 720p a camera with 640×480 and 1920×1080 records
  1920×1080 scaled to 1280×720, and a BRIO with 4096×2160, 3840×2160
  and 1920×1080 records 1920×1080 as it is at 1080p and at Native. A
  camera with no format reaching 30 fps records its fastest, the
  largest of those. The camera's frame duration is set to 1/30 s where
  the format's ranges allow it, otherwise to the allowed rate closest
  to 30, told in a detail line. Where the camera lists several formats
  of that size and rate, differing in the pixel format macOS delivers
  them in (such as `420v`, `yuvs`, `2vuy` or MJPEG), the first that is
  not MJPEG is opened, else the first, with a detail line naming them:
  a deterministic pick among what macOS delivers, not a choice of what
  crosses the cable, which is the driver's and not visible (the Osmo
  cannot send 1080×1920 `2vuy` at 30 fps over USB 2; its driver decodes
  MJPEG). AVFoundation scales the frames to the camera file's frame
  size. A frame without a decoded picture ends the capture as a failing
  stream.
- **Orientation (D76).** A camera that offers its format's size in both
  orientations (W×H and H×W, both at 30 fps), such as a DJI Osmo Pocket
  (1920×1080 and 1080×1920), delivers in the orientation it is not set to its
  picture between pure black bars, and opens in the orientation a host last
  set, not in its own mode (the owner's Mac, 2026-11-23: a portrait
  picture pillarboxed in 1920×1080, and after a switch to landscape
  while unplugged a landscape picture letterboxed in 1080×1920). So the
  recorder checks such a camera's picture (`CameraOrientation`): the
  luma of a frame sampled on a grid of 192 samples along its long side
  (`sampledLuma`, the middle pixel of each cell), the picture being what
  lies between whole columns or rows within 4 of black (16 in video
  range); the picture is boxed in the other orientation when it has bars on
  both sides across the long side, equal within a sample, none across
  the short side (a dark first or last row of the picture allowed), and its
  aspect ratio is within 5% of the frame turned. A dark room has no
  pure black bars and a picture of another aspect ratio does not match.
  At the capture's start its frames go to no file until the orientation is
  told: 3 frames in a row boxed with the same picture turn the camera at
  once, before any file of it (no event); 3 frames in a row not boxed,
  or 1 s from the first frame, start the file (a frame black all over
  tells nothing). While recording, a frame is checked every 5 s, and
  every 0.5 s while a boxed picture is confirmed; boxed with the same
  picture for 2 s, the camera turns as a frame size change does: after
  the settle time its file ends and a new one starts in the other
  orientation, with the event `camera orientation changed` (from and to). The
  orientation stays turned, also when the camera's active format says
  the other, until its picture shows it boxed again. A takeover by
  another app while a turn waits cancels the turn: the new file is the
  takeover's, with its event. A camera another app uses
  or took over keeps that app's format and is never turned (see "Another app").
- **Another app.** A camera another app uses when the recorder reads
  the cameras before its start is opened without changing its format or
  frame duration: it records the format the camera runs in, fitted into
  the camera's box like any format (the owner, 2026-11-23: "accept
  another app taking control"). "Another app uses it" is Core Media
  I/O's `kCMIODevicePropertyDeviceIsRunningSomewhere`, read for the
  device whose `kCMIODevicePropertyDeviceUID` is the camera's unique ID
  (`CameraInfo.isRunningElsewhere`), taken only from a reading while no
  capture of the recorder's own is the camera's, from that capture's
  start until its capture-ended report, which comes once its file is
  finalized, after its `stopRunning` returned (a reading counts the
  recorder's own session too; [ASSUMED] Core Media I/O is current by
  then); then the cameras are read again, as a reading while its
  capture still counted was not taken: for a capture the recorder
  stopped, after its file ended; for one that ended by itself, in its
  stream's end, not AVFoundation's
  `isInUseByAnotherApplication`, which stays false for a camera a
  browser uses (D74). Otherwise the recorder sets its own format, as
  above. Once the recorder's own opening of a camera has finished
  setting it up, any change of its active format the recorder did not
  make is another app taking it over (`ForeignFormatWatch`); the
  recorder's own format and frame duration settings never count. When
  such a change gives another recorded frame size, the camera file ends
  and a new one starts at the new size in the format the camera then
  runs in, with the event `camera frame size changed` (from and to),
  after the settle time as a screen's frame size change makes a new
  screen file (D30), so an app changing it several times in a row gives
  one new file; the format is never set back. The recorder reads the
  cameras again when a camera's active format or AVFoundation's
  `isInUseByAnotherApplication` changes.
- **Placement.** A camera's frames arrive late more often than a
  screen's: USB cameras deliver them in bursts, seen 0.1 s to 1.5 s
  after their capture when the USB bus was overloaded (a BRIO and a DJI
  Osmo Pocket on the owner's Mac, 2026-11-22). So a camera file's tick
  is decided once a frame captured after the tick's middle has arrived,
  or 0.5 s (*data*, `RecorderValues.cameraDecisionDelay`) after the
  tick's middle, whichever is first, and shows the newest frame captured
  at or before the tick's middle; a screen file's tick is decided once
  its middle has passed. A calibrated camera's picture delay counts
  against that 0.5 s: at the highest kept, 400 ms, 0.1 s remains for its
  frames' delivery lag; as the saved value holds half the camera's frame
  interval, the same camera's value is about 17 ms higher at 30 fps than
  its halfway delay, so it has about 17 ms less of that lag.
  A frame arriving after its tick was decided goes to the next tick
  decided, as a screen's would, and is placed late (counted only when a
  tick shows it, not when a newer frame supersedes it first): at the
  file's end a detail line gives the count and the longest such frame
  took from its capture to its arrival. A frame placed late is not a
  frame repeated for lateness (`framesRepeatedForLateness`, a tick the
  writer took late). At the file's end every tick before the end is
  decided with the frames already there, whether its middle has passed
  or not.
- **No frames.** A camera delivers frames whether its picture changes
  or not. No frame for 2 s while recording is a stall (event `camera
  stalled`): the camera file goes on, repeating its last frame, the
  status window shows the camera as `stalled`, and the problem is told
  once per stall; when frames come again, the event `camera stall
  ended` gives its length. The capture goes on through a stall, as the
  stream recovers by itself, as a BRIO's 2.95 s USB stall did on the
  owner's Mac (2026-11-22), where ending and restarting the capture
  only split the file and left a 1.17 s hole. A stall has no call to
  action: no line, the result `ok` (D84, D91). A camera starting in
  the same process stalls the others for as long as its start takes,
  0.8 s to 4 s, which macOS does (CoreMediaIO holds a process-wide lock
  while a camera's capture starts; in separate processes it does not):
  accepted, no workaround ([troubleshooting.md](../troubleshooting.md),
  D91). The capture ends as `camera stream
  failed`, and starts again after the restart delay, only on a runtime
  error of AVFoundation's capture session
  (`AVCaptureSession.runtimeErrorNotification`), when no first frame
  came within 5 s of the capture's start (10 s for an iPhone camera,
  whose stream takes longer to start), or after no frame for 10 s (all
  *data*, `CameraFrameWatch`); a disconnect ends it as `camera
  disconnected`.
- **Coming and going.** As screens: a camera that appears (event
  `camera connected`) starts its file after the settle time; one that
  vanishes ends it (`camera disconnected`); a failing stream ends the
  file with its event and the capture starts again after the restart
  delay, a failing writer at once, backing off only when it fails again
  within 10 s of that restart (D88); disk full, sleep and wake as for screens (the camera
  list never fails to be read, so a wake always restarts the cameras). Under Default
  camera a change of the default camera is the event `default camera
  changed`. A camera keeps its number by its unique ID. There is no
  mirroring, main camera or screen check for cameras.
- **Permission.** The recorder reads the cameras only with the Camera
  permission. Never asked, it asks once, when the camera mode records a
  connected camera (at the start or when one appears), and records the
  cameras once granted; denied, no camera is recorded (macOS grants the
  permission per app, so it is all cameras or none), the problem "The
  Camera permission is missing" is told once, the status window shows
  each camera the camera mode would record as a row with the state `no
  Camera permission`, and the screens and the audio are recorded as
  usual (the owner, 2026-11-22: "if a single camera can be denied and
  others work, then yes record and show in status").

**Disk (D14).** Below the warning threshold: the warning. A writer that
fails on a full disk ends its file, readable up to the last fragment;
the recorder checks free space every 5 s and starts new screen files,
camera files and audio files once there is room. The low disk warning
threshold counts every screen's newest screen file, every camera's
newest camera file (D74) and every audio source's newest audio file. Nothing written is ever deleted.

**Keep awake (D14).** A power assertion against idle system and
screen sleep while recording.

## Logging

The app and `msr` write every event of the
recording manifest and every problem to the macOS unified log, subsystem
`org.schapiro.multiscreenrecorder`, at `.notice` (problems at `.error`),
levels macOS keeps on disk, with names (screens, folders) public, not
redacted. `msr record` also prints each event as one line on standard
error: the local time, the offset from the recording's start, the event
and its screen, and the details it has, such as `22:14:40 +9.2s screen
connected: Wacom One 13T` or `22:15:32 +61.3s screen stream failed: LG
(-3811)`. A failure is printed once (D65): a problem whose failure an
event tells (a screen's or an audio source's failure, and a screen file
or an audio file ended by a failure event or by its capture's failure)
is printed as that event's line with its error, not again as the problem; a problem that
is no event is printed as before. A repeat, the same failure event of
the same subject with the same chain of error domains and codes (the
error's text does not count, as it holds the changing file name), is
counted and not printed; the subject's next event that is no repeat (it
recovered, or failed differently), or Stop, first prints the count in
the event line's format, such as `15:36:31 +150.7s audio file writer
failed repeated 5 times since 15:35:31: Razer Seiren V3 Mini`; with no
repeat nothing more. The unified log, `recording.log` and
`recording.json` keep every event, and the status line and the summary
count as before. Detail lines are the tracker's actions, the screens as read,
files started and ended, the ready check's facts, and every 10 s (*data*), together as one block
in number order (the system audio, 0, first), the clock drift correction
of each audio source being recorded, such as `Audio 3 - Razer Seiren V3 Mini: clock
drift -116.1 ppm, corrected +34.94 ms so far, 0.04 ms off`, or `clock
drift not measured yet`; zero is `0`, never `+0.0`, and at each gap in
an audio source a line such as `Audio 3 - Razer Seiren V3 Mini: gap of
100.0 ms, clock drift corrected +3.45 ms so far, lateness 12.30 ms
before, 12.41 ms after`. `--debug` (a global option before the command, `msr --debug <command>`, read and removed by `main` before the command is parsed, `EntryRoute.asksForDebug`; `msr --help` describes it)
also prints the detail lines on standard error, each as `detail
<category>: …`, and writes them at `.debug` in the unified log; while a
recording runs, each line on standard error carries the time since its
start as the event lines do, such as `detail recorder: +27.9s start
Screen 3 - LG`.

**Audio delay detail (D80, D81).** The detail lines of category
`recorder` let every sync decision be rebuilt from `recording.log`
alone, one line per decision, never per buffer, each with the log's own
`+<s>` time; files by name, audio delays as `AudioDelay.text` writes
them:

- Each measurement, every 10 s, per file: `<file>: lag 552 ms late
  against <reference file>, clarity 31, counted` (or `not counted`), or
  why it was not measured: `<file>: not measured, it or the reference
  <file> is silent`, `… has less than a window of sound`, `… the
  reference <file> has no file open` (the reference between two files).
- Each audio delay rule that was evaluated, with its outcome:
  `<file>: audio delay set by its first counted window: 552 ms late`;
  `<file>: audio delay the median of its first 3 counted windows:
  552 ms late → 540 ms late`; `<file>: audio delay the median of its 6
  counted windows of the latest 60 s: 555 ms late → 600 ms late`;
  `… kept at 500 ms late, 10.0 ms off, within a frame` when a rule
  declined; on a carried-over audio delay `<file>: audio delay its first
  counted window on the carried-over: kept at 500 ms late, 10.0 ms off,
  within a frame, confirmed` (or `…, replaced`); a counted window no rule
  takes, `<file>: audio delay no rule: 2 of 3 counted windows for the
  median` or `… no rule: 4 of 5 counted windows in the latest 60 s`.
- A lag dropped: `<file>: lag 100 ms late dropped, the anchor's, always
  0` (or `the reference's own`, `not a device's newest file`), and
  `counted lags of <files> dropped: measured against <file>, the
  reference is now <file>` when the reference changed during a
  measurement.
- No clear sound: `<file>: no clear sound to sync, 3 measurements with
  sound and no counted window`, once, while the file has no audio delay.
- At Stop, each file whose list hindsight changes: `<file>: audio delays
  with hindsight [0.0 s: 533 ms late, 41.2 s: 472 ms late] → [0.0 s:
  472 ms late]`.
- A carry-over: `<file>: carries over 500 ms late from <earlier file>`
  and `<file>: in the guide track with the carried-over audio delay` (or
  `not in the guide track`).
- A reference change: `reference <old file> → <new file>: lags re-based
  onto the anchor by 500 ms late`, or `…: it has no audio delay, so it
  is the new anchor and every input starts over`, or, on a reference
  miss, `…: moved on a reference miss, so it is the new anchor and every
  input starts over` after its reason (D90): `reference <file>: no counted window
  against it while another input had sound; <file> has counted windows
  of 2 other inputs against it: <file>, <file>`, the pairs' windows
  before it as `<file>: lag 322 ms late against <file>, clarity 423,
  counted`; a re-base on a miss gives the same reason before its
  `lags re-based` line; a group that does not outnumber the anchor's:
  `reference <file>: <file>'s group of 2 does not outnumber the anchor's
  group of 2: nothing moves`. Once the reference is another input:
  `<file>: the anchor's file, measured against <file> from now on,
  starting at 0 ms`, only for one being written.
- The mix: `<file>: joins the guide track placed earlier by 500 ms (the
  mix's zero: <file>)`, `<file>: placed earlier by 555 ms → 600 ms (the
  mix's zero: <file>)` followed by `the Audio inputs guide track
  crossfades from its sample 1440000`, and at every update while a
  synced input is not mixed `<file>: not in the guide track, 950 ms
  from the others`, after `<file>: not in the guide track, its sound
  comes 600 ms late by its calibration and would be placed 300 ms
  earlier, beyond the 800 ms the mix waits for: calibrate it again` for
  a calibrated input whose sound would come too late (D94); a calibrated
  input joining beside a calibrated reference: `<file>: audio delay 0
  ms, as <file> and <reference> are both calibrated`; a new file of a device placed before is no new
  join. A placement its capture did not take: `<file>: its capture did
  not take the placement, the file no longer its current one`; it is
  not retried.
- No audio (D81): `Audio 2 Razer Seiren: no audio since 0:25, right
  after its gap at 0:24: a red problem (D81)`, or `Audio 2 Razer Seiren:
  no audio since 0:25, no gap within 10 s before: no problem (D81)`.

A problem's call to action, when it is given (D84), is the detail line
`call to action: <problem>` of category `recorder`; one that only decides the
report at Stop is `asks to report it at Stop: <problem>`.

**Capture detail (D66).** The detail lines of category `capture` say
what a screen capture and its writer saw, to root-cause a writer that
fails on some Macs only (the hosted runner, about 2 of 7 runs, with
`AVFoundationErrorDomain -11800` from `OSStatus -19092`):

- Per screen capture, for every complete frame before its screen check
  acts, the frame's facts: width × height of the pixel buffer, pixel
  format as its four-character code, colour primaries, transfer
  function and YCbCr matrix attachments, whether an ICC profile is
  attached, ScreenCaptureKit's content rect and scale factor, and the
  screen check's verdict. One line, `Screen 2 LG: first frame <facts>`,
  at the first frame; after that one line `Screen 2 LG: frame changed:
  <value was → now, …>` whenever any of them changes; never per frame.
- Per screen file, at its start: the video output settings
  (`video settings of <file>: {…}`) and the video encoders VideoToolbox
  lists for HEVC with their hardware-accelerated flag.
- Per screen file, when its video input's `isReadyForMoreMediaData`
  changes (the first time only when not ready): `video input of <file>
  ready for more media data: false`, and back.
- Once, when a screen file's writer fails: `writer of <file> failed:
  status <writer status>, error <error detail>; <per input: video, each
  guide track, timecode: samples appended and the presentation time of
  the last>; <the first input whose append returned false, or that none
  did>; last buffer <w>×<h>, IOSurface ID <id>, a repeat of the one
  before: yes or no` (the ticker appends the last passed frame again
  when the screen shows no new one).

- Per camera capture (D74): `camera <unique ID>: startRunning took <ms>
  ms` and at its end `camera <unique ID>: stopRunning took <ms> ms`, so
  a freeze can be traced (both block the session's own queue); at the
  session's start `camera <unique ID>:
  active format <w>×<h> <subtype>, frame duration <min> to <max>` (such
  as `1/30 s to 1/30 s`), with `the format allows no 30 fps, set to <n>
  fps` when it cannot run at 30 (left out when its format was kept), and
  before it `camera <unique ID>: in use by another app at the start, its
  format kept` when another app used the camera as the cameras were
  read;
  `camera <unique ID>: active format changed to <w>×<h> <subtype>, frame
  duration <min> to <max>` when the open camera's active format changes,
  with `, by another app` when the recorder did not make the change;
  `camera <unique ID>: <n> frames dropped: <reason> <count>, …` for the
  frames AVFoundation dropped (`captureOutput(_:didDrop:from:)`, its
  reason such as `FrameWasLate`, `OutOfBuffers` or `Discontinuity`), at
  most one line a second with the counts since the line before, and the
  rest at the capture's end; at the first frame `Camera 1 FaceTime
  HD Camera: first frame <w>×<h> <pixel format>`; at a camera file's
  end, when frames arrived after their tick was decided, `<file>: <n>
  frames arrived after their tick was decided and were placed late, the
  latest <ms> ms after its capture` (see "Cameras"). In category
  `recorder`, at every reading of the cameras, `cameras, read in <ms>
  ms: <name> [virtual] [Continuity Camera] [suspended] [lid closed] <format>, …`, how
  long listing them took (AVFoundation's list and the Core Media I/O
  read, on the main thread) and the format the camera is opened with at
  the recording resolution (none at None), and when
  AVFoundation's `isInUseByAnotherApplication` of a camera changes,
  `camera <name> (<unique ID>): now in use by another app` or `no longer
  in use by another app`.

A screen's frame is never converted: its size and format go to the
writer as they come, so a frame of a size other than the file's gets no
check before the writer; the lines above are what tells whether that
happens. A camera's frames are decoded and scaled by AVFoundation to
the camera file's frame size, in the screens' pixel format (`420v`).

**Recording log (D64).** Every recording, in the app and in `msr
record`, with or without `--debug`, writes `recording.log` in its
recording folder, next to the recording manifest: plain text, one line
each, every event, every problem with its full error text (the error
detail as one line, see "Output on disk"), and every detail line, and
`finalizing the recording manifest` at its end. It starts, before the
first event, with detail lines of the starting situation, in this
order: `started: <app and version>, recording folder <name>`; `macOS
<version and build>, Mac model <identifier>` (`hw.model`, such as
`Mac15,8`); the effective settings line by line as `msr settings`
prints them (category `settings`: the output folder, the low disk
warning minutes and the rest); "What will be recorded" line by line as
`msr record` prints it (category `what will be recorded`, its empty
lines left out); a line per recorded camera, audio input and the system
audio (category `calibration`), `<label>: full calibration (picture delay
184 ms, measured 2026-12-03)` or `<label>: basic sync`; and the ready check's facts and its result, line by
line (category `ready check`), of the ready check before Start. The
block is written and synchronized to disk before the recording starts,
so a crash in its first seconds leaves it. It goes to the recording log
only, also with `--debug`: `msr record` printed the table and the ready
check already. Nothing in it names the person beyond what the files
already carry: no user name, serial number or host name. Each line starts with the local time
and the offset from the recording's start: an event's line is its line
on standard error, a problem's `22:15:32 +61.3s problem: <the problem
as the status window lists it>`, a detail line `22:14:58 +27.9s detail
recorder: start Screen 3 - LG`. The file is created new and only
appended to, never rewritten: after an event's or a problem's line it
is synchronized to disk (`fsync`), so a crash leaves everything up to
the last event or problem; detail lines wait in memory until then, until
Stop, or until the check once a second finds 10 s (*data*) since the
last write, so about 11 s at most. A capture thread adding a detail line
never waits for a write or its `fsync`. A recording log that cannot be
created or written is a problem, told once until writing it works again
(the lines meanwhile are lost); the recording goes on. At Stop the
recording log is written, synchronized and closed before the recording
manifest is finalized: if that fails, it is a problem in the final
manifest and the `result` is `problems` (exit 3 for `msr record`). A
problem reported after the manifest is finalized (the final manifest
that cannot be written, or a late report of the recording log) goes to
the unified log and, in the app and in `msr record` (also with
`--quiet`), to standard error as `Problem at the end: <the problem as
the status window lists it>`, such as `Problem at the end: Cannot write
the recording manifest: …`; it is printed when the problem is reported,
before the summary of `msr record`. Its cost: a
1-minute recording of 2 screens and 5 audio sources wrote 56 lines,
6.8 kB [KNOWN, measured 2026-11-19], most of it the clock drift block
(one line per audio source every 10 s), so about 0.4 MB per hour, and
one `fsync` per event and problem and at most one per 10 s otherwise.

The log of the last 2 hours, of the app and `msr`
only (the tests log under the same subsystem on a developer's Mac):

```sh
log show --last 2h --predicate 'subsystem == "org.schapiro.multiscreenrecorder" and process == "msr"'
```

The crash report form has an optional field for its output, and the
README names the command for a crash outside a recording. The crash
report dialog, the status window (with a problem), the problem report
offer, the end of `msr record`'s summary when the recording asks to
report it (D84), and the
README name the recording's `recording.json` and `recording.log` for a
report.

## Code layout

```
Package.swift             Swift 6 language mode, macOS 26, arm64
Sources/Statistics/       the one median every module shares, the recorder and the end-to-end tests' truth alike
Sources/RecorderLogic/    pure logic, Foundation and Accelerate only, fully unit-tested
Sources/RecorderCore/     ScreenCaptureKit, AVFoundation, Core Audio, Core Media I/O and IOKit adapters
Sources/msr/              entry point: the command line and the app
Sources/EndToEndLogic/    the end-to-end tests' logic: scenarios and assertions (never in the app)
Sources/VirtualScreen/    Objective-C: the private CGVirtualDisplay, looked up when it runs (test equipment)
Sources/msr-end-to-end/   the end-to-end tests' driver and device helper (end-to-end-tests.md)
Sources/TestCamera/       the test camera, a camera extension installed only in the VM (vm-test-devices.md)
Tests/StatisticsTests/    the shared median
Tests/RecorderLogicTests/ Swift Testing, as all tests
Tests/RecorderCoreTests/  the adapters that need no device or permission
Tests/AppTests/           the start window's model, with stand-in probes
Tests/CommandTests/       msr and the scripts in scripts/, run as commands
Tests/EndToEndLogicTests/ the end-to-end tests' logic
Resources/                Info.plist, entitlements
assets/icon/              the app icon (SVG source, derived PNG) and artwork; see its README.md
scripts/                  see delivery.md
```

Swift Package Manager and bundling scripts rather than an Xcode
project, whose project file cannot be reviewed by hand. One dependency:
Swift Argument Parser, Apple's own package for command lines.

## Tests

`scripts/test` runs them all (Swift Testing, `swift test`), layered as
the code layout above: `StatisticsTests` for the shared median, `RecorderLogicTests` for the pure logic, with
the examples of this document held to the code by tests that compare
the text (so a changed output fails there until the document follows),
`RecorderCoreTests` for the adapters with stand-ins for devices,
permissions and the clock (a recorder with stand-in screens, cameras
and audio inputs; nothing opens a camera, records a screen or sets a
real device's volume), `AppTests` for the start window's model with
stand-in probes, `CommandTests` for the built `msr` with a scratch
`HOME` and for `scripts/` on scratch folders, git repositories, bundles
and a stub `gh`, and `EndToEndLogicTests` for the end-to-end tests'
logic. Capture itself is verified by the end-to-end tests, run by hand
in a tart VM on the owner's Mac (D67), and by the v1 gate; their design
is [end-to-end-tests.md](end-to-end-tests.md) (D37). The tests' names
say what they hold; the history of what was built when is in
`docs/decisions.md` and `backlog.md`.

The audio sync (see "Audio delay" and "Guide tracks", D90) is proven
four ways, as no single one covers it. Named scenario tests, one per
recording the rules are built for (`AudioSyncCaseTests`: a dock's empty
line-in as input 1, a stray burst on two inputs, two loopbacks of a
call, two rooms taking turns, a healthy reference unclear once, a pause
after the sync, a far microphone, a lone microphone, an anchor that
drifts; `ReferenceChoiceTests`, `AudioDelaysTests`,
`GuideTrackMembershipTests`; `RecorderTests` for the recorder's wiring
of rows, `recording.json`, the guide track and the log). Invariants
over 200 seeded generated recordings (`AudioDelayInvariantTests`: 2 to
5 inputs of shared, gated or distant speech, unrelated sound, hum,
noise, pauses and no audio, driven through the recorder's own calls,
every measurement checked against the rules' invariants and against
the same measurements without pairs); a change to the rules is also run
over 3,200 seeds, as generated and with lags widened, beside the rules
before it. A replay of the owner's real recordings through the built
code, every audio delay compared within a frame with the rules before
(a scratch tool outside the repository, as the recordings are the
owner's). And the end-to-end tests in the VM, which record a tone into
BlackHole with the built app (D67).

## Not covered, and rejected

- **Rust**, also as a core under a Swift shell: every framework call
  would be `unsafe` through generated bindings (D17).
- **One JSON file per screen file** (the reference implementation):
  with a constant frame rate on a shared clock a file needs only its
  start offset.
- **A global "one recording at a time" lock:** folder claims allow
  parallel recordings at no extra cost (D20).
- **Mixing an input down to mono or stereo in its audio file:**
  channels may carry different people (D22); only the guide track
  "Audio inputs" is a mix, for playback and sync (D31).
- **A notification for low disk space:** see "The app".
- **Recording HDR screens as HDR:** files of mixed kinds on one
  timeline, larger files, and weak support outside DaVinci Resolve, for
  content that is rarely HDR (D24).
- **Sequenced after v0** (D18, D44, `backlog.md`): AGC.
- **A settings file refused, repaired on read or kept as a copy:** a
  settings file is read, what is invalid is ignored and named on
  standard error, and nothing is written until a person saves (D44);
  since D95 a settings file that cannot be read at all is set aside on read
  (see "Settings file").
- **A "Reset to defaults" in the window, an `--auto on` / `--auto off`
  value, a repair of the file on read:** the settings file is not
  something people deal with by hand (the owner, D44).
- **Every audio source in every screen file** (D12): one audio file
  per source instead, with guide tracks in the screen files (D31).
  Joining the files into one without re-encoding is deferred
  (`backlog.md`).
- **The command line driving the running app**, so a terminal needs no
  permissions of its own: deferred (`backlog.md`).
- **Screenshots as a fallback** for a screen that shows another
  screen's picture (`SCScreenshotManager`, right in 3 of 3 faulty
  runs, its cost at 30 frames per second unknown): a second capture
  path; deferred (`backlog.md`, D45).
- **Choosing audio inputs one by one** with auto mode off (open in
  D34): the audio mode `all-inputs` records every input, virtual ones
  included, which the end-to-end tests use; deferred (`backlog.md`).

## Open questions

- Unproven until the owner's first real recording with audio (D31):
  that DaVinci Resolve reads the timecode of an audio-only `.mov`, and
  how Kdenlive places the screen files and audio files.
