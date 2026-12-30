"""Exercise sensor events and PAM transitions without a live reader or root."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch
from gi.repository import GLib

import fingerprint as fp
import fingerprint_policy as policy


class ReaderTest(unittest.TestCase):
    def setUp(self):
        self.reader = self.enterContext(patch.object(fp, "Reader")).return_value
        self.reader.fingers.return_value = []
        self.emit = self.enterContext(patch.object(fp, "send"))

    def test_numbering(self):
        self.assertEqual(fp.next_slot([]), 1)
        self.assertEqual(fp.next_slot(fp.FINGERS), 0)
        self.assertEqual(fp.slots(["left-middle-finger", "left-thumb"]), [1, 3])
        self.assertEqual(fp.next_slot(["left-thumb", "left-middle-finger"]), 2)

    def test_no_overwrite_or_wildcard_delete(self):
        self.reader.fingers.return_value = ["right-thumb"]
        for args in (("enroll", "6"), ("delete", "any"), ("delete", "1"), ("delete", "0")):
            fp.main(*args)
            self.emit.assert_called_with(error="changed")
        self.reader.call.assert_not_called()

    def test_cancel_releases_reader(self):
        self.reader.scan.side_effect = GLib.Error("cancelled")
        with self.assertRaises(GLib.Error):
            fp.main("enroll", "1")
        self.reader.call.assert_called_with("Release")
        self.emit.assert_not_called()

    def test_delete_exact_finger(self):
        self.reader.fingers.side_effect = [["right-thumb", "left-thumb"], ["left-thumb"]]
        fp.main("delete", "1")
        self.reader.call.assert_any_call("DeleteEnrolledFinger", "left-thumb")
        self.emit.assert_called_once_with(done="delete")


class SignalTest(unittest.TestCase):
    def simulate(self, enroll, events):
        reader = object.__new__(fp.Reader)
        reader.bus = Mock()
        reader.path = "/test"
        reader.call = Mock()

        def subscribe(*args):
            for state, done in events:
                GLib.idle_add(args[-1], None, None, None, None, None, GLib.Variant("(sb)", (state, done)))
            return 1

        reader.bus.signal_subscribe.side_effect = subscribe
        with patch.object(fp, "send") as emit:
            ok = reader.scan(enroll, "right-thumb" if enroll else "any")
        reader.bus.signal_unsubscribe.assert_called_once_with(1)
        reader.call.assert_called_with("EnrollStop" if enroll else "VerifyStop")
        return ok, [item.kwargs for item in emit.call_args_list]

    def test_enrollment(self):
        ok, data = self.simulate(True, [("enroll-stage-passed", False),
                                       ("enroll-remove-and-retry", False),
                                       ("enroll-completed", True)])
        self.assertTrue(ok)
        self.assertEqual(data, [dict(stage="started"), dict(stage="enroll-stage-passed"),
                                dict(stage="enroll-remove-and-retry")])

    def test_only_positive_match(self):
        for state in ("verify-no-match", "verify-disconnected", "verify-match", "unknown"):
            ok, _ = self.simulate(False, [(state, True)])
            self.assertEqual(ok, state == "verify-match")


class PolicyTest(unittest.TestCase):
    def test_roundtrip(self):
        face = ("# Ambxst face authentication for verse\n"
                "auth [success=ignore default=1] pam_succeed_if.so quiet user = verse\n"
                "auth sufficient pam_howdy.so\n")
        for service, extra in (("sudo", face), ("sudo", ""), ("polkit-1", "")):
            text = policy.HEADER + extra + "\n".join(policy.STOCK[service]) + "\n"
            enabled = policy.update(text, service, "verse", True)
            self.assertEqual(enabled.count("pam_fprintd.so"), 1)
            self.assertTrue(enabled.startswith(policy.HEADER + extra))
            self.assertEqual(policy.update(enabled, service, "verse", False), text)
            with self.assertRaises(ValueError):
                policy.update(enabled, service, "verse", True)
            with self.assertRaises(ValueError):
                policy.update(enabled, service, "other", False)

    def test_custom_policy(self):
        with self.assertRaises(ValueError):
            policy.update(policy.HEADER + "auth required pam_deny.so\n", "sudo", "verse", True)
        with self.assertRaises(ValueError):
            policy.block("user\nauth sufficient pam_permit.so")

    def test_vendor_override(self):
        with tempfile.TemporaryDirectory() as tmp:
            vendor = Path(tmp) / "vendor"
            vendor.write_text(policy.HEADER + "\n".join(policy.STOCK["polkit-1"]) + "\n")
            local = Path(tmp) / "polkit-1"
            with patch.object(policy, "VENDOR", vendor), patch.object(policy, "PAM_DIR", Path(tmp)):
                policy.write_policy("polkit-1", "on", "verse")
                self.assertIn("pam_fprintd.so", local.read_text())
                policy.write_policy("polkit-1", "off", "verse")
                self.assertFalse(local.exists())


if __name__ == "__main__":
    unittest.main()
