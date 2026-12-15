"""Play Cyberpunk UI sounds for niri events; pause key sounds while gaming.

Reads `niri msg --json event-stream` and plays a .wav from $SOUNDS for:
window open / close, overview open / close, screenshots and urgent
windows. Workspace switches and window moves are silent. While a game window has
focus, these sounds are skipped and the key-sound service ($KEYS_UNIT) is
stopped; it starts again when focus leaves the game.

Paths and settings come from the environment, set by the systemd unit in
modules/desktop/cyber-sounds.nix.
"""
import json
import os
import signal
import subprocess
import time

NIRI = os.environ["NIRI"]
PW_PLAY = os.environ["PW_PLAY"]
SYSTEMCTL = os.environ["SYSTEMCTL"]
SOUNDS = os.environ["SOUNDS"]
VOLUME = os.environ["VOLUME"]
KEYS_UNIT = os.environ["KEYS_UNIT"]
GAME_APP_IDS = [p for p in os.environ["GAME_APP_IDS"].split(",") if p]

MIN_GAP = 0.12  # seconds; the same sound won't play more often than this
STARTUP = 1.0  # the event stream starts with a burst of current state; stay quiet through it

windows = {}  # id -> window, kept current from the event stream
last_played = {}  # sound name -> time it last played
in_game = False
started = time.monotonic()

signal.signal(signal.SIGCHLD, signal.SIG_IGN)  # reap finished pw-play processes


def play(name):
    now = time.monotonic()
    if in_game or now - started < STARTUP or now - last_played.get(name, 0) < MIN_GAP:
        return
    last_played[name] = now
    subprocess.Popen([PW_PLAY, "--volume", VOLUME, f"{SOUNDS}/{name}.wav"],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def key_sounds(on):
    # Allowed without a password prompt by the polkit rule in cyber-sounds.nix.
    subprocess.run([SYSTEMCTL, "start" if on else "stop", "--no-ask-password", KEYS_UNIT], check=False)


def is_game(win):
    app_id = (win or {}).get("app_id") or ""
    return app_id.lower().endswith(".exe") or app_id.startswith(tuple(GAME_APP_IDS))


def focus_changed(win):
    global in_game
    game = is_game(win)
    if game != in_game:
        in_game = game
        key_sounds(not game)


def handle(kind, data):
    if kind == "WindowsChanged":
        windows.clear()
        for win in data["windows"]:
            windows[win["id"]] = win
            if win["is_focused"]:
                focus_changed(win)

    elif kind == "WindowOpenedOrChanged":
        win = data["window"]
        old = windows.get(win["id"])
        windows[win["id"]] = win
        if old is None:
            play("window-open")
        if win["is_focused"]:
            focus_changed(win)

    elif kind == "WindowClosed":
        if windows.pop(data["id"], None) is not None:
            play("window-close")

    elif kind == "WindowFocusChanged":
        for win in windows.values():
            win["is_focused"] = win["id"] == data["id"]
        focus_changed(windows.get(data["id"]))

    elif kind == "OverviewOpenedOrClosed":
        play("overview-open" if data["is_open"] else "overview-close")

    elif kind == "ScreenshotCaptured":
        play("screenshot")

    elif kind == "WindowUrgencyChanged":
        if data["urgent"]:
            play("urgent")


def main():
    key_sounds(True)
    stream = subprocess.Popen([NIRI, "msg", "--json", "event-stream"],
                              stdout=subprocess.PIPE, text=True)
    for line in stream.stdout:
        event = json.loads(line)
        for kind, data in event.items():
            handle(kind, data)
    raise SystemExit("niri event stream ended")


main()
