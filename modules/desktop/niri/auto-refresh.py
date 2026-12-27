# niri-auto-refresh: run as a user service, set up in modules/desktop/niri.nix.
#
# Niri starts a monitor in its preferred mode, often 60 Hz even on a faster
# screen, and its config has no "any monitor" rule. This gives every external
# monitor its fastest refresh rate at its preferred resolution, and VRR
# (G-Sync/FreeSync) on demand, so only while a game is on screen.
#
# The config always wins: a `mode` or `variable-refresh-rate` in a monitor's
# output block (outputs.kdl) is left alone, and only what's missing is filled
# in. To keep VRR off, put `/-variable-refresh-rate` in the block. Built-in
# laptop screens are skipped, since a high rate costs battery.
#
# Changes go through `niri msg output`, so nothing is written to the config.
# Each monitor is set once when it shows up, and again if the output blocks
# change, because niri then forgets these settings. A mode picked by hand with
# `niri msg output` is therefore left alone.
#
#   niri-auto-refresh --dry-run   show what it would do, and change nothing
import json
import os
import re
import subprocess
import sys
import time

NIRI = os.environ.get("NIRI", "niri")
CONFIG = os.path.expanduser(os.environ.get("NIRI_CONFIG", "~/.config/niri/config.kdl"))
BUILT_IN = re.compile(r"(eDP|LVDS|DSI)", re.IGNORECASE)


def log(message):
    print(message, flush=True)


def read_config(path, depth=0):
    """The config with its includes pasted in and // comments removed."""
    try:
        with open(path) as f:
            text = f.read()
    except OSError:
        return ""
    text = re.sub(r"^\s*//.*$|\s//.*$", "", text, flags=re.MULTILINE)
    for line in re.findall(r"^include\s.*$", text, re.MULTILINE):
        target = re.search(r'"([^"]+)"', line)
        if target and depth < 5:
            included = os.path.join(os.path.dirname(path), os.path.expanduser(target[1]))
            text += "\n" + read_config(included, depth + 1)
    return text


def output_blocks():
    """What each output block in the config says, by lowercase name."""
    text = read_config(CONFIG)
    blocks = {}
    for m in re.finditer(r'^output\s+"([^"]+)"\s*\{', text, re.MULTILINE):
        end, depth = m.end(), 1
        while depth and end < len(text):  # blocks can hold other blocks
            depth += {"{": 1, "}": -1}.get(text[end], 0)
            end += 1
        name = m[1].lower()
        blocks[name] = blocks.get(name, "") + "\n" + text[m.end():end - 1]
    return blocks


def sets(block, names):
    return re.search(rf"(^|;)\s*(/-\s*)?({names})\b", block, re.MULTILINE) is not None


def get_outputs():
    result = subprocess.run([NIRI, "msg", "--json", "outputs"], capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


def full_name(out):
    """The other name niri accepts for a monitor in the config."""
    return " ".join(out.get(k) or "Unknown" for k in ("make", "model", "serial"))


def best_mode(out):
    modes = out["modes"]
    base = next((m for m in modes if m["is_preferred"]), modes[out["current_mode"]])
    same_size = [m for m in modes if (m["width"], m["height"]) == (base["width"], base["height"])]
    return max(same_size, key=lambda m: m["refresh_rate"])


def mode_string(mode):
    return f"{mode['width']}x{mode['height']}@{mode['refresh_rate'] / 1000:.3f}"


def set_output(name, *action, dry_run):
    log(f"{name}: {'would set ' if dry_run else ''}{' '.join(action)}")
    if dry_run:
        return
    result = subprocess.run([NIRI, "msg", "output", name, *action], capture_output=True, text=True)
    if result.returncode != 0:
        log(f"{name}: niri refused: {result.stderr.strip()}")


def apply(blocks, done, dry_run=False):
    """Set up monitors not in `done`; returns the ones that are now."""
    now = set()
    for name, out in get_outputs().items():
        key = (name, full_name(out))
        if key in done:
            now.add(key)
            continue
        if BUILT_IN.match(name):
            if dry_run:
                log(f"{name}: built-in screen, skipped")
            continue
        if out["current_mode"] is None:  # turned off; look again later
            continue
        now.add(key)
        block = blocks.get(name.lower(), "") + blocks.get(full_name(out).lower(), "")

        if sets(block, "mode|modeline"):
            if dry_run:
                log(f"{name}: mode is set in the config, left alone")
        else:
            best = best_mode(out)
            if best != out["modes"][out["current_mode"]]:
                set_output(name, "mode", mode_string(best), dry_run=dry_run)
            elif dry_run:
                log(f"{name}: already at {mode_string(best)}")

        if sets(block, "variable-refresh-rate"):
            if dry_run:
                log(f"{name}: VRR is set in the config, left alone")
        elif out["vrr_supported"]:
            set_output(name, "vrr", "on", "--on-demand", dry_run=dry_run)
        elif dry_run:
            log(f"{name}: no VRR support")
    return now


def main():
    if "--dry-run" in sys.argv[1:]:
        apply(output_blocks(), set(), dry_run=True)
        return

    blocks = None
    done = set()
    connected = None
    stream = subprocess.Popen([NIRI, "msg", "--json", "event-stream"], stdout=subprocess.PIPE, text=True)
    for line in stream.stdout:
        event = json.loads(line)
        if "ConfigLoaded" in event:  # also sent once on connecting
            if event["ConfigLoaded"]["failed"] and blocks is not None:
                continue
            new = output_blocks()
            if new == blocks:
                continue
            blocks = new
            done = set()
        elif "WorkspacesChanged" in event:
            # Every monitor has a workspace, so this shows them come and go.
            new = {w["output"] for w in event["WorkspacesChanged"]["workspaces"]}
            if new == connected:
                continue
            connected = new
        else:
            continue
        if blocks is None:
            continue
        time.sleep(1)  # let niri finish setting the monitor up
        done = apply(blocks, done)
    sys.exit("niri's event stream ended")


main()
