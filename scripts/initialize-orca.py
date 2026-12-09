"""Choisir Codex et les permissions natives une seule fois sur un profil Orca neuf."""
import json
import os
import socket
import struct
import time
import uuid
from pathlib import Path


def call(metadata, method, params=None):
    endpoint = next(t["endpoint"] for t in metadata["transports"] if t["kind"] == "unix")
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(4)
        client.connect(endpoint)
        peer = client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("3i"))
        if struct.unpack("3i", peer)[1] != os.getuid():
            raise PermissionError("Le socket Orca appartient à un autre compte.")
        request = {"id": str(uuid.uuid4()), "authToken": metadata["authToken"],
                   "method": method, "params": params}
        client.sendall(json.dumps(request).encode() + b"\n")
        with client.makefile("rb") as stream:
            reply = json.loads(stream.readline(2**20))
    if not reply["ok"]:
        raise RuntimeError(reply["error"]["code"])
    return reply["result"]["settings"]


def initialize():
    profile = Path(os.environ["ORCA_USER_DATA_PATH"])
    marker = profile / ".devbox-initialized"
    deadline = time.monotonic() + 120
    while True:
        try:
            metadata = json.loads((profile / "orca-runtime.json").read_bytes())
            settings = call(metadata, "settings.getAgentLaunch")
            break
        except (FileNotFoundError, ConnectionError, TimeoutError, RuntimeError,
                StopIteration, json.JSONDecodeError):
            if time.monotonic() >= deadline:
                raise SystemExit("Orca n’a pas rendu son API locale disponible en deux minutes.")
            time.sleep(0.5)

    if marker.is_file():
        return
    # Mutation conditionnelle amont, qui respecte les choix déjà faits dans Orca.
    call(metadata, "settings.mutateAgentLaunch",
         {"type": "seed-permission", "choice": "own", "overrides": {}})
    if not settings.get("defaultTuiAgent"):
        call(metadata, "settings.mutateAgentLaunch", {"type": "default", "agent": "codex"})
    marker.touch(mode=0o600)
    print("Profil Orca initialisé.")


if __name__ == "__main__":
    initialize()
