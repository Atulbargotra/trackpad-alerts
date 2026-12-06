# Trackpad Alerts

Feels opencode's activity through a MacBook trackpad's haptic motor, so you can
tell what it is doing without looking at the screen.

- `buzz/buzz.swift`: a small command that plays one pattern on the trackpad, using
  the same private MultitouchSupport calls as [nospeaker](https://github.com/os6/nospeaker).
- `opencode-plugin/trackpad-alerts/`: an opencode plugin that turns opencode's
  events into patterns.
- `bin/trackpad-alert`: adapters that do the same for Claude Code, Codex and
  Gemini CLI hooks.
- `install.sh`: one-step installer; downloads a prebuilt binary and asks which
  harnesses to enable.
- `pomodoro/pomodoro.js`: a work and break timer that buzzes at each interval.

## Patterns

| Pattern          | Feels like                                        | When                                          |
| ---------------- | ------------------------------------------------- | --------------------------------------------- |
| `done`           | two crisp taps, rising                            | a task finished                               |
| `long`           | one long, low buzz                                | a task finished after running 3+ minutes      |
| `busy`           | a soft tick                                       | every 20 s while opencode is still working    |
| `pass`           | three rising taps                                 | a test or build command passed                |
| `approval`       | three insistent buzzes                            | opencode asks for permission                  |
| `error`          | one long rumble                                   | a session errored, or a test or build failed  |
| `morse <digits>` | short pulses for dots, long for dashes            | the exit code of a failed test or build       |

Morse codes for digits: 0 `-----`, 1 `.----`, 2 `..---`, 3 `...--`, 4 `....-`,
5 `.....`, 6 `-....`, 7 `--...`, 8 `---..`, 9 `----.`. After an `error` from a
test or build, count the Morse digits to read the exit code (1 is one dot-dash
run of `.----`).

## Install

Needs macOS 11 or newer, a Force Touch trackpad, Node.js (for the Claude Code,
Codex and Gemini adapters), and at least one supported harness. No Xcode or
Swift: the installer downloads a prebuilt universal binary for Apple Silicon
and Intel.

One command installs it, finds the harnesses on your machine, and asks which to
enable:

```sh
curl -fsSL https://raw.githubusercontent.com/Atulbargotra/trackpad-alerts/main/install.sh | sh
```

It installs into `~/.local/share/trackpad-alerts`, lists what it found, and
offers all of them or a numbered pick. To skip the question:

```sh
curl -fsSL https://raw.githubusercontent.com/Atulbargotra/trackpad-alerts/main/install.sh | sh -s -- --all
curl -fsSL https://raw.githubusercontent.com/Atulbargotra/trackpad-alerts/main/install.sh | sh -s -- --harness opencode,claude
```

`--no-input` without `--harness` behaves like `--all`. Set
`TRACKPAD_ALERTS_DIR` to install somewhere else, and `XDG_CONFIG_HOME` is
honoured if you use it.

Each config file is copied to `*.trackpad-alerts-backup` before it is edited.
opencode is enabled with a symlink in `~/.config/opencode/plugins/`, so nothing
is written to `opencode.jsonc`. Confirm it loaded:

```sh
opencode api get /api/plugin   # trackpad-alerts should be "active"
```

If it is missing, run `opencode service restart`. If `opencode.jsonc` already
lists the plugin in `plugins`, remove that entry so it is not loaded twice.

## Harnesses

| Harness | Connects through | Buzzes |
| --- | --- | --- |
| opencode | plugin in `~/.config/opencode/plugins/` | full set: done/long, busy pulse, approval, pass/fail and Morse |
| Claude Code | hooks in `~/.claude/settings.json` | turn start/stop, approval, test/build pass/fail, session end |
| Codex | `notify` in `~/.codex/config.toml` | turn finished and approvals; no busy pulse |
| Gemini CLI | hooks in `~/.gemini/settings.json` | turn start/stop, approval, shell test/build results (experimental) |

Codex allows one `notify` program, so the installer chains an existing one
instead of replacing it. Gemini's hook system is experimental: the installer
switches on the flags it needs, and your Gemini CLI must be new enough to run
hooks.

Re-run a single adapter any time, for example after moving the install:

```sh
~/.local/share/trackpad-alerts/bin/trackpad-alert setup claude
```

The opencode plugin listens for `session.status`, `session.idle`,
`session.error`, `permission.asked` and `message.part.updated`. A bash command
counts as a test or build when its text mentions test, build, lint, tsc,
xcodebuild, pytest, jest or vitest. Its exit code comes from the tool's metadata
when opencode provides one, otherwise 0 for completed and 1 for error.

### From source

To build it yourself (needs the Xcode command line tools):

```sh
git clone https://github.com/Atulbargotra/trackpad-alerts.git
cd trackpad-alerts
mkdir -p build
swiftc -O buzz/buzz.swift -o build/buzz
```

Then enable the harnesses you use:

```sh
./bin/trackpad-alert setup opencode
./bin/trackpad-alert setup claude
./bin/trackpad-alert setup codex
./bin/trackpad-alert setup gemini
```

For opencode you can instead point `plugins` in
`~/.config/opencode/opencode.jsonc` at the plugin folder:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "plugins": ["/path/to/trackpad-alerts/opencode-plugin/trackpad-alerts"]
}
```

Keep the plugin folder inside the clone either way: it finds the buzz binary at
`../../build/buzz` relative to itself, so moving the folder on its own breaks
the buzzer.

## Pomodoro

```sh
node pomodoro/pomodoro.js           # 25 min work, 5 min break
node pomodoro/pomodoro.js 50 10     # 50 min work, 10 min break
```

It buzzes `tap` to start, `long` when work ends, and `approval` when the break
ends. Stop it with Ctrl-C.

## Notes

- Needs a Force Touch trackpad (MacBook, or Magic Trackpad 2 or newer).
- MultitouchSupport is private, so a macOS update could break it.
