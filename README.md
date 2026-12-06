# Trackpad Alerts

Feels opencode's activity through a MacBook trackpad's haptic motor, so you can
tell what it is doing without looking at the screen.

- `buzz/buzz.swift`: a small command that plays one pattern on the trackpad, using
  the same private MultitouchSupport calls as [nospeaker](https://github.com/os6/nospeaker).
- `opencode-plugin/trackpad-alerts/`: an opencode plugin that turns opencode's
  events into patterns.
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

Needs macOS 11 or newer, a Force Touch trackpad, and opencode. No Xcode or
Swift: the installer downloads a prebuilt universal binary (Apple Silicon and
Intel) and links the plugin in one step.

```sh
curl -fsSL https://raw.githubusercontent.com/Atulbargotra/trackpad-alerts/main/install.sh | sh
```

It installs into `~/.local/share/trackpad-alerts`, writes nothing to
`opencode.jsonc`, and symlinks the plugin into `~/.config/opencode/plugins/`,
where opencode discovers it automatically. Set `TRACKPAD_ALERTS_DIR` to install
somewhere else, and `XDG_CONFIG_HOME` is honoured if you use it.

Confirm it loaded:

```sh
opencode api get /api/plugin   # trackpad-alerts should be "active"
```

If it is missing, reload the background service:

```sh
opencode service restart
```

If you previously added the plugin to `plugins` in `opencode.jsonc`, remove
that entry so it is not loaded twice.

### From source

To build it yourself (needs the Xcode command line tools):

```sh
git clone https://github.com/Atulbargotra/trackpad-alerts.git
cd trackpad-alerts
mkdir -p build
swiftc -O buzz/buzz.swift -o build/buzz
mkdir -p ~/.config/opencode/plugins
ln -sfn "$PWD/opencode-plugin/trackpad-alerts" ~/.config/opencode/plugins/trackpad-alerts
```

Or list the plugin folder's absolute path in `plugins` in
`~/.config/opencode/opencode.jsonc`:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "plugins": ["/path/to/trackpad-alerts/opencode-plugin/trackpad-alerts"]
}
```

Keep the plugin folder inside the clone either way: it finds the buzz binary at
`../../build/buzz` relative to itself, so moving the folder on its own breaks
the buzzer.

The plugin listens for `session.status`, `session.idle`, `session.error`,
`permission.asked` and `message.part.updated`. A bash command counts as a test
or build when its text mentions test, build, lint, tsc, xcodebuild, pytest, jest
or vitest. Its exit code comes from the tool's metadata when opencode provides
one, otherwise 0 for completed and 1 for error.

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
