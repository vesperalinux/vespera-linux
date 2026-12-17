"""List kernel options to switch from built-in (=y) to module (=m).

Usage: python3 kernel-modular.py <kernel source dir>   (reads <dir>/.config)

An option is listed when it is built in, can be a module (tristate), and is
defined in one of the MODULAR areas below, unless it is in KEEP.
Everything else (core kernel, disk controllers, ext4, consoles, keyboards)
stays built in, because it is needed before modules can be loaded.
"""
import os
import re
import sys

MODULAR = (
    "drivers/net", "drivers/usb", "drivers/hid", "drivers/gpu", "drivers/media",
    "drivers/input/mouse", "drivers/input/joystick", "drivers/input/misc",
    "drivers/input/tablet", "drivers/input/touchscreen", "drivers/hwmon",
    "drivers/thermal", "drivers/cpufreq", "drivers/i2c", "drivers/platform",
    "drivers/firewire", "drivers/pcmcia", "drivers/mmc", "drivers/cdrom",
    "drivers/md", "drivers/block", "drivers/edac", "drivers/watchdog",
    "drivers/leds", "drivers/power", "drivers/misc", "drivers/char/agp",
    "drivers/char/hw_random", "drivers/scsi", "sound", "net", "fs",
)

# Needed to boot and mount the root disk, or by the system very early.
KEEP = {
    "BINFMT_SCRIPT",    # running "#!" scripts, e.g. the live CD's /init
    "UNIX", "EXT4_FS", "JBD2", "FS_MBCACHE", "SCSI", "BLK_DEV_SD",
    "SCSI_MOD", "VIRTIO_BLK", "BLK_DEV_NVME", "NVME_CORE",
}


def kconfig_types(src):
    types = {}
    start = re.compile(r"^\s*(?:menu)?config\s+(\w+)\s*$")
    kind = re.compile(r"^\s*(tristate|bool|int|hex|string|def_tristate|def_bool)\b")
    for root, _dirs, files in os.walk(src):
        for name in files:
            if not name.startswith("Kconfig"):
                continue
            path = os.path.join(root, name)
            where = os.path.relpath(root, src).replace(os.sep, "/")
            current = None
            with open(path, encoding="utf-8", errors="replace") as f:
                for line in f:
                    m = start.match(line)
                    if m:
                        current = m.group(1)
                        continue
                    m = kind.match(line)
                    if m and current:
                        t = "tristate" if m.group(1) in ("tristate", "def_tristate") else "other"
                        old = types.get(current)
                        if old is None or (t == "tristate" and old[0] != "tristate"):
                            types[current] = (t, where)
                        current = None
    return types


def main():
    src = sys.argv[1]
    types = kconfig_types(src)
    with open(os.path.join(src, ".config")) as f:
        builtin = [m.group(1) for m in (re.match(r"^CONFIG_(\w+)=y$", l) for l in f) if m]
    for sym in builtin:
        t = types.get(sym)
        if not t or t[0] != "tristate" or sym in KEEP:
            continue
        where = t[1]
        if any(where == p or where.startswith(p + "/") for p in MODULAR):
            print(sym)


if __name__ == "__main__":
    main()
