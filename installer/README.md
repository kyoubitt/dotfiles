# The installer

`../setup.sh` starts it. All the work is done by `../install.sh`, the same one you can run in a terminal. The window shows what it says and hands over what you choose.

| File | |
| --- | --- |
| `../setup.sh` | gets the packages for the window, then opens it. Without a window, `install.sh` in the terminal |
| `open` | copies `ui/` to `~/.cache/umbra-installer` and starts it, in `cage` on a text console |
| `run` | starts `install.sh` on its own, so it goes on when the window closes or crashes |
| `engine.sh` | the part of `install.sh` for the window: checks, the plan, events, stopping, restoring |
| `askpass` | what `sudo` calls when it needs a password |
| `ui/` | the window. `App.qml` holds what is going on, `Look.qml` colours and movement, the rest are screens and parts |
| `previews/` | small wallpapers with their accents. After changing wallpapers: `previews/make.sh` |

## How they talk

Everything is in `~/.local/state/umbra/install/`:

| File | Written by | |
| --- | --- | --- |
| `answers` | window | `key=value` lines: `update`, `themes`, `orbit`, `skip`, `unlock`. Read as text, never run |
| `look` | window | your settings: `glass`, `fish`, `login`, `wallpaper`. The apps go in without it, the configs wait for it |
| `events` | engine | one JSON object on a line, also on standard output |
| `done` | engine | finished steps, for carrying on after a crash. Gone when everything is finished |
| `stop`, `retry`, `again`, `cancelled` | window | what you pressed |

The events are `steps`, `step`, `progress`, `item`, `package`, `warning`, `error`, `password`, `waiting`, `chosen`, `stopped` and `done`. `./install.sh --check` and `./install.sh --plan` say what the first screens show, in the same way, and change nothing.

Progress is only what was counted: packages from pacman, percent from git, megabytes of wallpapers, parts of Eclipse. Where nothing can be counted, there is only the step.

## The password

`sudo` calls `askpass`, so no polkit agent is needed. That makes a pipe in `$XDG_RUNTIME_DIR`, which only you can open, and tells the window. The window sends what you type into the pipe. It is in no file, log, variable of the environment or command line. The window itself never runs as root.

## Trying it out

`../tests/installer/` runs everything in a closed box: the system is read-only, home is empty, there is no network, and `sudo`, `pacman` and the like only write down what they were asked. `window.sh` clicks through the real window on a screen nobody sees, and `UMBRA_PICTURES=<folder>` keeps the pictures.
