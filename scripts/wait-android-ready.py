import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET


def wait_ready():
    serial = os.environ.get("ANDROID_SERIAL")
    device = ["adb", "-s", serial] if serial else ["adb", "-e"]
    deadline = time.monotonic() + 300

    def adb(*args):
        remaining = max(0, deadline - time.monotonic())
        return subprocess.check_output([*device, *args], timeout=remaining, text=True).strip()

    def focus():
        return adb("shell", "dumpsys window displays | grep mCurrentFocus= | head -n 1")

    barrier = "am wait-for-broadcast-barrier --flush-application-threads"
    adb("wait-for-device")
    adb("shell", f"""
        until [ "$(getprop sys.boot_completed)" = 1 ] &&
              [ "$(am get-started-user-state 0 2>/dev/null)" = RUNNING_UNLOCKED ] &&
              pm path android 2>/dev/null | grep -q '^package:'; do sleep 1; done
        {barrier} && wm dismiss-keyguard
    """)
    handled = set()
    while True:
        window = focus()
        match = re.search(r"Application Not Responding: ([\w.]+)", window)
        if match:
            process = match[1]
            if process not in {"com.android.systemui", "com.android.phone", "com.android.bluetooth"}:
                raise ValueError(f"Android signale que {process} ne répond pas.")
            if process in handled:
                raise ValueError(f"{process} ne répond toujours pas après la reprise.")
            # Le bouton système « Attendre » conserve le processus et son journal ANR.
            dump = adb("exec-out", "uiautomator", "dump", "/dev/tty")
            xml, closing, _ = dump.partition("</hierarchy>")
            if closing:
                button = ET.fromstring(xml + closing).find(".//node[@resource-id='android:id/aerr_wait']")
                if button is not None and focus() == window:
                    x1, y1, x2, y2 = map(int, re.findall(r"\d+", button.attrib["bounds"]))
                    print(f"Android reprend {process} après une alerte de démarrage.", flush=True)
                    adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
                    handled.add(process)
                    while focus() == window:
                        time.sleep(1)
                    adb("shell", barrier)
        elif "mCurrentFocus=Window{" in window and "com.android.settings.FallbackHome" not in window:
            if "Application Error:" in window:
                raise ValueError(window)
            print("Android est prêt.")
            return
        time.sleep(1)


if __name__ == "__main__":
    try:
        wait_ready()
    except subprocess.TimeoutExpired:
        sys.exit("Android n’a pas répondu dans les cinq minutes. Vérifie adb devices et le journal de l’émulateur.")
    except (subprocess.CalledProcessError, ValueError) as error:
        sys.exit(str(error))
