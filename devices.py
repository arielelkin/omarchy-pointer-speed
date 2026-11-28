"""Join Hyprland pointer IDs to Linux input-device capabilities."""

from collections import Counter
import json
import re
import subprocess
from pathlib import Path


def discover_inputs():
    inputs = []
    for event in sorted(Path("/sys/class/input").glob("event*")):
        try:
            info = subprocess.run(
                ["udevadm", "info", "--query=property", f"--path={event.resolve()}"],
                capture_output=True, text=True, check=True, timeout=2,
            ).stdout.splitlines()
            if not {"ID_INPUT_TOUCHPAD=1", "ID_INPUT_MOUSE=1"}.intersection(info):
                continue

            device = event / "device"
            label = (device / "name").read_text().strip()
            inputs.append({
                "name": label.lower().replace(" ", "-"),
                "label": label,
                "phys": (device / "phys").read_text().strip(),
                "touchpad": "ID_INPUT_TOUCHPAD=1" in info,
                "internal": "ID_INPUT_TOUCHPAD_INTEGRATION=internal" in info,
                "transport": next(
                    (bus for bus in ("bluetooth", "usb") if f"ID_BUS={bus}" in info),
                    "",
                ),
            })
        except (OSError, subprocess.SubprocessError):
            # An event node may disappear while the picker is opening.
            continue
    return inputs


def visible_devices(pointers, inputs):
    touchpad_aliases = {
        (device["phys"], device["name"].removesuffix("-touchpad") + "-mouse")
        for device in inputs
        if device["touchpad"] and device["phys"] and device["name"].endswith("-touchpad")
    }
    by_name = {
        device["name"]: device
        for device in inputs
        if (device["phys"], device["name"]) not in touchpad_aliases
    }
    counts = Counter(
        device["name"]
        for device in inputs
        if (device["phys"], device["name"]) not in touchpad_aliases
    )
    result = []
    for pointer in pointers:
        device = by_name.get(pointer["name"])
        if not device:
            suffix = re.fullmatch(r"(.+)-([1-9][0-9]*)", pointer["name"])
            if suffix and counts[suffix[1]] > int(suffix[2]):
                device = by_name.get(suffix[1])
        if device:
            result.append({
                "name": pointer["name"],
                "label": device["label"],
                "touchpad": device["touchpad"],
                "internal": device["internal"],
                "transport": device["transport"],
                "speed": None,
            })
    return sorted(result, key=lambda device: device["touchpad"])


def list_devices(speeds):
    output = subprocess.check_output(["hyprctl", "-j", "devices"], text=True, timeout=3)
    devices = visible_devices(json.loads(output)["mice"], discover_inputs())
    for device in devices:
        device["speed"] = speeds.get(device["name"])
    return devices
