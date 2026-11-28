import io
import json
import shutil
import subprocess
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

import settings


class SettingsTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.module = Path(directory.name) / "hypr" / "pointer-speed.lua"
        module_patch = patch.object(settings, "MODULE", self.module)
        module_patch.start()
        self.addCleanup(module_patch.stop)
        with settings.lock():
            settings.write_speeds({})

    def test_saves_each_device_and_reset_removes_only_one(self):
        with patch.object(settings, "hyprctl", side_effect=self.successful_update):
            settings.change("mouse", -1.75)
            settings.change("trackpad", 0.25)
            self.assertEqual(settings.read_speeds(), {"mouse": -1.75, "trackpad": 0.25})
            settings.change("mouse", None)
        self.assertEqual(settings.read_speeds(), {"trackpad": 0.25})

    def test_rejected_update_restores_previous_file(self):
        with patch.object(settings, "hyprctl", side_effect=["true", "error"]):
            with self.assertRaisesRegex(ValueError, "rejected the pointer setting"):
                settings.change("mouse", -1.75)
        self.assertEqual(settings.read_speeds(), {})

    @unittest.skipUnless(shutil.which("lua"), "Lua interpreter needed")
    def test_leaving_extra_slow_preserves_the_underlying_profile(self):
        name = 'test-"mouse"\\ü'
        settings.write_speeds({name: -2})
        module = settings.lua_string(str(self.module))
        subprocess.run(
            ["lua", "-"],
            input=f"""
local name = {settings.lua_string(name)}
local device = {{ enabled = true }}
local globals = {{ ["input.sensitivity"] = 0.1, ["input.accel_profile"] = "adaptive" }}
hl = {{
  device = function(values)
    assert(values.name == name)
    for key, value in pairs(values) do device[key] = value end
  end,
  get_config = function(key) return globals[key] end
}}
local module = {module}
local load_settings = assert(loadfile(module))
load_settings("capture")
hl.device({{ name = name, accel_profile = "flat", sensitivity = 0.2, enabled = false }})
load_settings()

assert(device.accel_profile == "custom 1 0 0.100", device.accel_profile)
assert(device.sensitivity == -1)
omarchy_pointer_speed_set(name, -0.42)
assert(device.accel_profile == "flat")
assert(device.sensitivity == -0.42)
omarchy_pointer_speed_set(name, nil)
assert(device.accel_profile == "flat")
assert(device.sensitivity == 0.2)
assert(device.enabled == false)
assert(omarchy_pointer_speed_settings[name] == nil)
""",
            text=True,
            check=True,
        )

    def test_updates_existing_settings_without_reload(self):
        previous = {"mouse": -1.16}
        self.module.write_text(settings.render(previous, settings.LEGACY_LUA_APPLY))
        with patch.object(settings, "hyprctl", side_effect=self.successful_update) as hyprctl:
            settings.change("trackpad", 0.25)
        self.assertEqual(settings.read_speeds(), {"mouse": -1.16, "trackpad": 0.25})
        self.assertEqual([call.args[0] for call in hyprctl.call_args_list], ["repl", "eval"])

    def test_list_shows_saved_speeds_when_module_is_unavailable(self):
        settings.write_speeds({"mouse": -1.16})
        output = io.StringIO()
        with (
            patch("sys.argv", ["settings.py", "list"]),
            patch.object(settings, "configured", return_value=False),
            patch("devices.list_devices", return_value=[]) as list_devices,
            redirect_stdout(output),
        ):
            settings.main()
        list_devices.assert_called_once_with({"mouse": -1.16})
        self.assertEqual(json.loads(output.getvalue()), {"configured": False, "devices": []})

    @staticmethod
    def successful_update(command, *_):
        return {"repl": "true", "eval": "ok"}[command]


if __name__ == "__main__":
    unittest.main()
