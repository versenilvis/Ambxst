pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../../modules/notch" as Notch

TestCase {
    name: "FaceScan"
    visible: true
    when: windowShown

    Notch.FaceScan {
        id: scan
        phase: Notch.FaceScan.Scanning
        motion: 0
    }

    function test_fingerprint() {
        scan.fingerprint = true;
        scan.motion = 0;
        scan.phase = Notch.FaceScan.Scanning;
        compare(scan.Accessible.name, "Scanning fingerprint");
        compare(scan.resolve, 0);
        scan.phase = Notch.FaceScan.Failure;
        compare(scan.Accessible.name, "Fingerprint not recognized");
        compare(scan.resolve, 1);
        scan.phase = Notch.FaceScan.Success;
        compare(scan.Accessible.name, "Fingerprint recognized");
        scan.fingerprint = false;
        compare(scan.Accessible.name, "Face recognized");
    }

    function test_reduced_motion() {
        scan.motion = 0;
        scan.phase = Notch.FaceScan.Scanning;
        compare(scan.resolve, 0);
        scan.phase = Notch.FaceScan.Success;
        compare(scan.resolve, 1);
        verify(!scan.failed);
        scan.phase = Notch.FaceScan.Failure;
        verify(scan.failed);
        compare(scan.resolve, 1);
    }

    function test_retry() {
        scan.motion = 70;
        scan.phase = Notch.FaceScan.Scanning;
        tryCompare(scan, "resolve", 0);
        scan.phase = Notch.FaceScan.Failure;
        tryVerify(() => scan.resolve > 0);
        scan.phase = Notch.FaceScan.Scanning;
        tryCompare(scan, "resolve", 0);
        scan.phase = Notch.FaceScan.Success;
        tryCompare(scan, "resolve", 1);
        verify(!scan.failed);
    }
}
