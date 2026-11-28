import shutil
import subprocess
import tempfile
import unittest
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
        with patch.object(settings, "hyprctl", side_effect=self.successful_reload):
            settings.change("mouse", -1.75)
            settings.change("trackpad", 0.25)
            self.assertEqual(settings.read_speeds(), {"mouse": -1.75, "trackpad": 0.25})
            settings.change("mouse", None)
        self.assertEqual(settings.read_speeds(), {"trackpad": 0.25})

    def test_rejected_reload_restores_previous_file(self):
        with patch.object(settings, "hyprctl", side_effect=["true", "error", "ok"]):
            with self.assertRaisesRegex(ValueError, "rejected the reload"):
                settings.change("mouse", -1.75)
        self.assertEqual(settings.read_speeds(), {})

    @unittest.skipUnless(shutil.which("lua"), "Lua interpreter needed")
    def test_leaving_extra_slow_preserves_the_underlying_profile(self):
        name = 'test-"mouse"\\ü'
        base = f"""
local name = {settings.lua_string(name)}
local device = {{ accel_profile = "flat", sensitivity = 0.2 }}
hl = {{ device = function(values)
  assert(values.name == name)
  for key, value in pairs(values) do device[key] = value end
end }}
"""
        for saved, expected_profile, expected_speed in [
            ({name: -2}, "custom 1 0 0.100", -1),
            ({name: -0.42}, "flat", -0.42),
            ({}, "flat", 0.2),
        ]:
            with self.subTest(saved=saved):
                settings.write_speeds(saved)
                subprocess.run(
                    ["lua", "-"],
                    input=base + f"""
dofile({settings.lua_string(str(self.module))})
assert(device.accel_profile == "{expected_profile}", device.accel_profile)
assert(device.sensitivity == {expected_speed}, device.sensitivity)
""",
                    text=True,
                    check=True,
                )

    @staticmethod
    def successful_reload(command, *_):
        return {"repl": "true", "reload": "ok", "configerrors": ""}[command]


if __name__ == "__main__":
    unittest.main()
