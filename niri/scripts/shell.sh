#!/usr/bin/env bash
# Start or restart Umbra in this session. Usage: shell.sh [start|restart]
set -u
log="$HOME/.cache/quickshell-umbra.log"

pids() { # the shell's processes in this Wayland session, under this name or an old one
  local pid
  for pid in $(pgrep -u "$(id -u)" -f '^(/usr/bin/)?(qs|quickshell) (.* )?-c (umbra|carthic|zerd)( |$)'); do
    # another session can have a display of the same name: its folder tells them apart
    [[ "$(tr '\0' '\n' < "/proc/$pid/environ" 2> /dev/null | grep -cxF -e "WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-}" -e "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-}")" == 2 ]] && echo "$pid"
  done
}

if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
  echo "No Wayland session here. The shell starts by itself when you log in to niri." >&2
  exit 1
fi

if [[ "${1:-start}" == restart ]]; then
  for pid in $(pids); do kill "$pid" 2> /dev/null; done
  for _ in {1..30}; do [[ -z "$(pids)" ]] && break; sleep 0.1; done
  for pid in $(pids); do kill -9 "$pid" 2> /dev/null; done
elif [[ -n "$(pids)" ]]; then
  exit 0
fi

# Without /usr/share in here the shell finds no apps and no icons. A terminal can carry a broken value for days, so the
# list is put right at every start: the system's folders always, empty and repeated entries never.
data_dirs() {
  local dir out=""
  local IFS=:
  for dir in ${XDG_DATA_DIRS:-} /usr/local/share /usr/share; do
    [[ -n "$dir" && ":$out:" != *":$dir:"* ]] && out+="${out:+:}$dir"
  done
  printf '%s' "$out"
}
XDG_DATA_DIRS="$(data_dirs)"
export XDG_DATA_DIRS

mkdir -p "$HOME/.cache"
# MALLOC_CONF: quickshell brings its own memory allocator (jemalloc), which keeps 48 pools on a processor with 12 threads and
# holds on to what was freed. Two pools, given back after half a second: about 120 MB less.
# mesa_glthread, GALLIUM_THREAD: no extra driver threads for each window, about 45 MB less and no slower.
# QML_DISABLE_DISK_CACHE: the compiled-QML cache can serve old code after an edit.
# ulimit -c: allow core dumps (coredumpctl), and log how the shell exited, to find random crashes.
export MALLOC_CONF=narenas:2,tcache_max:4096,dirty_decay_ms:500,muzzy_decay_ms:0,background_thread:true,thp:never QML_DISABLE_DISK_CACHE=1
export mesa_glthread=false GALLIUM_THREAD=0
[[ -f /usr/share/glvnd/egl_vendor.d/50_mesa.json ]] && export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json __GLX_VENDOR_LIBRARY_NAME=mesa
# Live pictures of the windows, when quickshell/plugin/build.sh has built the plugin for them
if [[ -s "$HOME/.local/lib/umbra/Umbra/Windows/libumbrawindows.so" ]]; then
  export UMBRA_WINDOWS=1 QML_IMPORT_PATH="$HOME/.local/lib/umbra${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
fi
setsid bash -c 'ulimit -c unlimited
  qs -c umbra > "$1" 2>&1
  echo "$(date "+%F %T") qs exited with status $? (128+N = signal N)" >> "$HOME/.cache/quickshell-exit.log"' _ "$log" < /dev/null > /dev/null 2>&1 &
