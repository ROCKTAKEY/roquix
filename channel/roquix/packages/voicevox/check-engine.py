"""Exercise the installed command, Japanese dictionary, model and CPU runtime."""

import io
import json
import subprocess
import sys
import time
import wave
from urllib.error import URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen


def check_engine(command, version):
    # Guix gives each build its own network namespace.
    base = "http://127.0.0.1:50021"
    engine = subprocess.Popen([command, "--host", "127.0.0.1", "--cpu_num_threads", "2"])
    try:
        for _ in range(120):
            if engine.poll() is not None:
                raise RuntimeError(f"engine exited with status {engine.returncode}")
            try:
                with urlopen(base + "/version", timeout=1) as response:
                    assert json.load(response) == version
                    break
            except URLError:
                time.sleep(0.5)
        else:
            raise RuntimeError("engine did not start")

        with urlopen(base + "/speakers") as response:
            speaker = json.load(response)[0]["styles"][0]["id"]
        query = urlencode({"speaker": speaker, "text": "こんにちは。"})
        with urlopen(base + "/audio_query?" + query, data=b"", timeout=30) as response:
            request = Request(
                base + "/synthesis?" + urlencode({"speaker": speaker}),
                data=response.read(),
                headers={"Content-Type": "application/json"},
            )
        with urlopen(request, timeout=120) as response:
            with wave.open(io.BytesIO(response.read())) as audio:
                assert audio.getnframes() > 0
                assert any(audio.readframes(audio.getnframes()))
    finally:
        if engine.poll() is None:
            engine.terminate()
        engine.wait(timeout=30)


if __name__ == "__main__":
    check_engine(*sys.argv[1:])
