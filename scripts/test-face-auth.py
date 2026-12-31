"""Exercise face enrollment and sudo policy without opening a camera or modifying PAM."""
import base64
import importlib.util
import sys
from types import SimpleNamespace
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

spec = importlib.util.spec_from_file_location("face_auth", Path(__file__).with_name("face-auth.py"))
face = importlib.util.module_from_spec(spec)
spec.loader.exec_module(face)

STOCK = """#%PAM-1.0
auth        include     system-auth
account     include     system-auth
session     include     system-auth
session     optional    pam_systemd.so class=none
"""


class EnrollmentTest(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.object(face, "syslog"))
        self.enterContext(patch.object(face, "MODEL", Path("/dev/null")))

    def test_count_only_saved_models(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(face, "MODEL", Path(tmp) / "sample"):
            self.assertEqual(face.model_count(), 0)
            face.MODEL.write_text("bad file")
            self.assertEqual(face.model_count(), 0)
            face.MODEL.write_text('[{"data":[]},{"id":1,"time":21,"data":[[1]]},{"id":3,"time":22,"data":[[2]]}]')
            self.assertEqual(face.model_count(), 2)
            self.assertEqual(face.saved_faces(), [{"id": 1, "time": 21}, {"id": 3, "time": 22}])

    @patch.object(subprocess, "run")
    def test_remove_selected_model(self, run):
        run.return_value.returncode = 0
        first = {"id": 1, "time": 21}
        second = {"id": 3, "time": 22}
        with patch.object(face, "saved_faces", side_effect=[[first, second], [first]]):
            face.main("remove:3:22")
        self.assertEqual(run.call_args.args[0][-5:], ["-U", face.USER, "-y", "remove", "3"])

    @patch.object(subprocess, "run")
    def test_stale_and_cancelled_removal(self, run):
        with patch.object(face, "saved_faces", return_value=[{"id": 0, "time": 45}]):
            with self.assertRaisesRegex(SystemExit, "changed"):
                face.main("remove:0:44")
            run.assert_not_called()
            run.return_value.returncode = 126
            with self.assertRaisesRegex(SystemExit, "cancelled"):
                face.main("remove:0:45")

    @patch.object(subprocess, "Popen")
    def test_enroll_dialog(self, start):
        task = start.return_value
        task.stdout = ["All frames were too dark, please check dark_threshold in config"]
        task.wait.return_value = 1
        with self.assertRaisesRegex(SystemExit, "Too dark"):
            face.enroll("sample", True)
        command = start.call_args.args[0]
        self.assertEqual(command[0], "/usr/bin/pkexec")
        self.assertIn("howdy_user -y add", face.ENROLL)
        self.assertNotIn("set certainty", face.ENROLL)
        task.wait.return_value = 126
        with self.assertRaisesRegex(SystemExit, "cancelled"):
            face.enroll("sample", True)

    @patch.object(subprocess, "Popen")
    @patch.object(face, "model_count", return_value=0)
    def test_missing_after_scan(self, count, start):
        start.return_value.wait.return_value = 0
        with self.assertRaisesRegex(SystemExit, "No new readable"):
            face.enroll("sample", True)


    @patch.object(subprocess, "Popen")
    @patch.object(face, "model_count", side_effect=[1, 1, 1, 2])
    def test_require_new_model(self, count, start):
        start.return_value.wait.return_value = 0
        with self.assertRaisesRegex(SystemExit, "No new readable"):
            face.enroll("sample", True)
        face.enroll("sample", True)


class PreviewTest(unittest.TestCase):
    def test_color_preview_and_release_camera(self):
        self.check_preview(False)

    def test_angle_must_be_detectable_at_unlock_resolution(self):
        self.check_preview(True)

    def test_wait_ignores_empty_and_multiple_faces_without_streaming(self):
        self.check_preview(False, wait_only=True)

    def check_preview(self, check_angle, wait_only=False):
        try:
            import cv2
            import dlib
            import numpy as np
        except ImportError:
            self.skipTest("Requires Howdy dependencies")

        color = np.full((120, 160, 3), (20, 80, 200), dtype=np.uint8)
        capture = Mock()
        capture.read_frame.side_effect = [(color, None), StopIteration]
        modules = {
            "recorders.video_capture": SimpleNamespace(VideoCapture=lambda config: capture),
            "rotation": SimpleNamespace(rotate_frame=lambda frame, *_: frame),
        }
        config = face.configparser.ConfigParser()
        config.read_dict({"video": {"dark_threshold": "90", "max_height": "80"}})
        config.read = Mock(return_value=[])
        box = dlib.rectangle(10, 20, 40, 55)
        detect = Mock(side_effect=[[box], [] if check_angle else [box]])
        if wait_only:
            capture.read_frame.side_effect = [(color, None)] * 3
            detect.side_effect = [[], [box, box], [box]]
        with (patch.dict(sys.modules, modules), patch.object(sys, "path", sys.path.copy()),
              patch.object(dlib, "get_frontal_face_detector", return_value=detect),
              patch.object(face.configparser, "ConfigParser", return_value=config),
              patch("builtins.print") as output):
            if wait_only:
                with patch("time.monotonic", side_effect=[0, 1, 65, 66]):
                    face.preview("/dev/fake", wait_only=True)
                self.assertEqual(detect.call_count, 3)
                self.assertEqual(detect.call_args.args[0].shape[0], 80)
                capture.release.assert_called_once()
                output.assert_not_called()
                return
            with self.assertRaises(StopIteration):
                face.preview("/dev/fake")
        capture.release.assert_called_once()
        output.assert_called_once()
        state, data = output.call_args.args
        if check_angle:
            self.assertEqual(detect.call_args.args[0].shape[0], 80)
            self.assertEqual(state, "angle")
        else:
            self.assertEqual(state, "found")
        image = cv2.imdecode(np.frombuffer(base64.b64decode(data), dtype=np.uint8), cv2.IMREAD_COLOR)
        self.assertEqual(image.shape, (300, 400, 3))
        self.assertGreater(int(image[0, 0, 2]) - int(image[0, 0, 0]), 150)
        self.assertGreater(image[50, 330, 1], image[50, 70, 1])


class PolicyTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        face.SUDO = Path(tmp.name) / "sudo"
        face.SUDO.write_text(STOCK)
        face.USER = "tester"
        face.sudo = self.edit_copy

    def edit_copy(self, command, arg, expression, path):
        self.assertEqual((command, arg, path), ("/usr/bin/sed", "-i", str(face.SUDO)))
        subprocess.run([command, arg, expression, path], check=True)

    @patch("builtins.input", return_value="ENABLE")
    def test_round_trip(self, _):
        face.toggle_sudo(True)
        self.assertEqual(face.SUDO.read_text(), STOCK.replace("auth ", face.BLOCK + "auth ", 1))
        face.toggle_sudo(False)
        self.assertEqual(face.SUDO.read_text(), STOCK)

    def test_custom_policy(self):
        custom = STOCK + "auth required pam_deny.so\n"
        face.SUDO.write_text(custom)
        for enable in (True, False):
            with self.assertRaises(SystemExit):
                face.toggle_sudo(enable)
            self.assertEqual(face.SUDO.read_text(), custom)

    @patch("builtins.input", return_value="")
    def test_decline(self, _):
        with self.assertRaises(SystemExit):
            face.toggle_sudo(True)
        self.assertEqual(face.SUDO.read_text(), STOCK)


if __name__ == "__main__":
    unittest.main()
