"""cursor capture / cursor release: gamescope cursor lock for every Steam game.

`cursor capture` puts
    gamescope -W <w> -H <h> -r <hz> -f --force-grab-cursor --
in front of the launch options of every installed Steam game, so the cursor
can't slide onto another monitor. `cursor release` takes that back out.
Both need Steam fully closed: Steam keeps launch options in
userdata/<account>/config/localconfig.vdf and rewrites that file on exit.

Packaged in steam.nix, which also fills in the skip list below.
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

import vdf

# appid -> why it's skipped. steam.nix replaces this line with its skip list.
SKIP: dict[str, str] = {}  # @skip-list@

# Steam's own tools show up as installed apps. They're never launched as games.
TOOL_NAME = re.compile(r"^(Proton\b|Steam Linux Runtime|Steamworks Common Redistributables)")

# What `capture` adds, with or without the size flags, so `release` and the
# skip list can find it again.
OUR_PREFIX = re.compile(
    r"gamescope\s+(?:-W\s+\d+\s+-H\s+\d+\s+-r\s+\d+\s+)?-f\s+--force-grab-cursor\s+--\s+"
)

# Leading VAR=value words. gamescope goes after them: `A=1 gamescope -- %command%`
# keeps A set, while `gamescope -- A=1 %command%` would try to run "A=1".
ENV_PREFIX = re.compile(
    r"""(?:[A-Za-z_][A-Za-z0-9_]*=(?:"(?:[^"\\]|\\.)*"|'[^']*'|[^\s"']+)*\s+)*"""
)


def steam_running():
    for comm in Path("/proc").glob("[0-9]*/comm"):
        try:
            if comm.read_text().strip() in ("steam", "steamwebhelper"):
                return True
        except OSError:
            pass
    return False


def detect_size():
    """Largest monitor's current mode from niri, as (width, height, hz)."""
    niri = shutil.which("niri")
    if not niri:
        return None
    try:
        out = subprocess.run([niri, "msg", "--json", "outputs"],
                             capture_output=True, text=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        return None
    best = None
    for name, output in json.loads(out).items():
        if output.get("current_mode") is None:
            continue
        mode = output["modes"][output["current_mode"]]
        size = (mode["width"], mode["height"], round(mode["refresh_rate"] / 1000), name)
        if best is None or size[0] * size[1] > best[0] * best[1]:
            best = size
    return best


def parse_size(text):
    m = re.fullmatch(r"(\d+)x(\d+)@(\d+)", text)
    if not m:
        raise argparse.ArgumentTypeError("use WIDTHxHEIGHT@HZ, e.g. 3440x1440@144")
    return int(m[1]), int(m[2]), int(m[3]), "--size"


def child(d, key):
    """Case-insensitive lookup; Steam isn't consistent about "apps" vs "Apps"."""
    for k, v in d.items():
        if k.lower() == key.lower():
            return v
    return None


def installed_apps(root):
    """appid -> name, from every Steam library's app manifests."""
    folders = vdf.load(open(root / "steamapps/libraryfolders.vdf", encoding="utf-8"))
    apps = {}
    for lib in child(folders, "libraryfolders").values():
        for acf in Path(lib["path"], "steamapps").glob("appmanifest_*.acf"):
            state = child(vdf.load(open(acf, encoding="utf-8")), "AppState")
            apps[state["appid"]] = state.get("name", state["appid"])
    return apps


def steam_format(text):
    """Write the file the way Steam does, so only the changed lines differ.
    vdf puts one space between key and value (Steam: two tabs), and it also
    escapes ' and ? (Steam escapes only \\ and ")."""
    text = re.sub(r'^(\t*"(?:[^"\\]|\\.)*") "', '\\1\t\t"', text, flags=re.M)
    return re.sub(r"(?<!\\)((?:\\\\)*)\\(['?])", r"\1\2", text)


def set_child(d, key, value):
    """Replace a key's value. A plain d[key] = value on a VDFDict adds a
    second copy of the key instead of replacing the first."""
    for k in d.keys():
        if k.lower() == key.lower():
            d[(0, k)] = value
            return
    d[key] = value


def capture(opt, prefix):
    if "gamescope" in opt:
        return opt
    opt = opt.strip()
    if "%command%" not in opt:
        # Steam appends options without %command% to the game's command line.
        opt = f"%command% {opt}".strip()
    env = ENV_PREFIX.match(opt).group(0)
    return env + prefix + opt[len(env):]


def release(opt):
    new = OUR_PREFIX.sub("", opt, count=1)
    return "" if new.strip() == "%command%" else new


def main():
    parser = argparse.ArgumentParser(prog="cursor", description=__doc__.split("\n\n")[0])
    sub = parser.add_subparsers(dest="action", required=True)
    cap = sub.add_parser("capture", help="add the gamescope cursor lock to every installed game")
    cap.add_argument("--size", type=parse_size,
                     help="WIDTHxHEIGHT@HZ for gamescope (default: the largest monitor, from niri)")
    rel = sub.add_parser("release", help="remove the cursor lock this added")
    for p in (cap, rel):
        p.add_argument("-n", "--dry-run", action="store_true", help="show changes, write nothing")
        p.add_argument("--steam-root", type=Path,
                       default=Path.home() / ".local/share/Steam", help=argparse.SUPPRESS)
    args = parser.parse_args()

    if not args.dry_run and steam_running():
        sys.exit("Steam is running. Quit it fully (Steam > Exit), then run this again.")

    prefix = None
    if args.action == "capture":
        size = args.size or detect_size()
        if not size:
            sys.exit("Couldn't read the monitor size from niri. Pass it, e.g. --size 3440x1440@144")
        prefix = f"gamescope -W {size[0]} -H {size[1]} -r {size[2]} -f --force-grab-cursor -- "
        print(f"gamescope size: {size[0]}x{size[1]} @ {size[2]} Hz (from {size[3]})")

    root = args.steam_root
    games = {appid: name for appid, name in installed_apps(root).items()
             if not TOOL_NAME.match(name)}
    configs = sorted(root.glob("userdata/*/config/localconfig.vdf"))
    if not configs:
        sys.exit(f"No localconfig.vdf under {root}/userdata. Has Steam been signed in here?")

    for path in configs:
        data = vdf.load(open(path, encoding="utf-8"), mapper=vdf.VDFDict)
        steam = child(child(child(child(data, "UserLocalConfigStore"), "Software"), "Valve"), "Steam")
        apps = child(steam, "apps")
        if apps is None:
            apps = steam["apps"] = vdf.VDFDict()
        print(f"\nSteam account {path.parts[-3]}:")
        changed = 0
        for appid, name in sorted(games.items(), key=lambda g: g[1].lower()):
            entry = child(apps, appid)
            old = (child(entry, "LaunchOptions") or "") if entry is not None else ""
            if args.action == "release" or appid in SKIP:
                new = release(old)
                note = f"skipped: {SKIP[appid]}" if appid in SKIP else "no cursor lock"
                verb = "removed"
            else:
                new = capture(old, prefix)
                note = "already uses gamescope"
                verb = "added"
            if new == old:
                print(f"  -  {name}  ({note})")
                continue
            changed += 1
            print(f"  {'+' if verb == 'added' else 'x'}  {name}  ({verb})\n       {new or '(no launch options)'}")
            if entry is None:
                entry = apps[appid] = vdf.VDFDict()
            set_child(entry, "LaunchOptions", new)

        if changed and not args.dry_run:
            backup = path.with_name(path.name + ".cursor-bak")
            shutil.copy2(path, backup)
            tmp = path.with_name(path.name + ".cursor-tmp")
            with open(tmp, "w", encoding="utf-8") as f:
                f.write(steam_format(vdf.dumps(data, pretty=True)))
            shutil.copymode(path, tmp)
            os.replace(tmp, path)
            print(f"  Saved {changed} change(s). Previous file: {backup.name}")
        elif changed:
            print(f"  Dry run: {changed} change(s) not saved.")
        else:
            print("  Nothing to change.")


if __name__ == "__main__":
    main()
