"""Attendre que l’AVD puisse réellement installer et lancer une application."""
import os
import subprocess
import sys
import time

serial = os.environ.get("ANDROID_SERIAL")
device = ["adb", "-s", serial] if serial else ["adb", "-e"]
deadline = time.monotonic() + 300
probe = ('[ "$(getprop sys.boot_completed)" = 1 ] && '
         '[ "$(am get-started-user-state 0 2>/dev/null)" = RUNNING_UNLOCKED ] && '
         'pm path android >/dev/null && wm dismiss-keyguard')

while time.monotonic() < deadline:
    try:
        result = subprocess.run([*device, "shell", probe], timeout=10,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if result.returncode == 0:
            print("Android est prêt.")
            sys.exit(0)
    except subprocess.TimeoutExpired:
        pass
    time.sleep(1)
sys.exit("Android indisponible après cinq minutes. Consulte adb devices et le journal de l’émulateur.")
