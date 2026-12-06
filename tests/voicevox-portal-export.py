"""Run with python3 tests/voicevox-portal-export.py /path/to/bin/voicevox.

In a Wayland session, export one spoken line to the printed absolute filename.
Requires dbus-monitor on PATH. An external UI driver may perform the same steps.
"""

import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time
import wave


def verify(executable, directory):
    destination = directory / "speech.wav"
    state = directory / "state"
    env = dict(os.environ, XDG_STATE_HOME=str(state))
    env.pop("VOICEVOX_EXPORT_DIR", None)
    print(f"Export one spoken line to {destination}", flush=True)
    with socket.socket() as host, tempfile.TemporaryFile() as trace:
        host.bind(("127.0.0.1", 50021))
        host.listen()
        monitor = subprocess.Popen(
            ["dbus-monitor", "--session", "interface='org.freedesktop.portal.FileChooser',member='SaveFile'"],
            stdout=trace,
        )
        try:
            editor = subprocess.Popen([executable], env=env, start_new_session=True)
            try:
                deadline = time.monotonic() + 180
                while time.monotonic() < deadline:
                    if editor.poll() is not None:
                        raise RuntimeError(f"editor exited with {editor.returncode}")
                    if destination.exists() and destination.stat().st_size > 44:
                        with wave.open(str(destination)) as audio:
                            frames = audio.getnframes()
                            data = audio.readframes(frames)
                            frame_size = audio.getsampwidth() * audio.getnchannels()
                            if frames and len(data) == frames * frame_size:
                                break
                    time.sleep(0.25)
                else:
                    raise TimeoutError("no complete exported WAV")
            finally:
                if editor.poll() is None:
                    os.killpg(editor.pid, signal.SIGTERM)
                editor.wait(timeout=20)
        finally:
            monitor.terminate()
            monitor.wait()
        trace.seek(0)
        if b"member=SaveFile" not in trace.read():
            raise RuntimeError("no FileChooser.SaveFile request observed")
        print(f"Verified portal export of {frames} audio frames")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        verify(sys.argv[1], Path(directory))
