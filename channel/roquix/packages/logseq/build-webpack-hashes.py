"""Compile webpack's integer-only AssemblyScript hash functions with Clang."""
import base64
from pathlib import Path
import re
import subprocess
import sys

clang, linker = sys.argv[1:]
prelude = """
using u8 = unsigned char;
using u32 = unsigned int;
using u64 = unsigned long long;
template<typename T> T load(u32 address) {
    T value;
    __builtin_memcpy(&value, (const void*)address, sizeof(T));
    return value;
}
template<typename T> void store(u32 address, T value) {
    __builtin_memcpy((void*)address, &value, sizeof(T));
}
template<typename T> T rotl(T x, u32 n) {
    return (x << n) | (x >> (sizeof(T)*8-n));
}
"""

def signature(match):
    export, name, args, result = match.groups()
    args = re.sub(r"(\w+): (u\d+)", r"\2 \1", args)
    return ('extern "C" ' if export else "static ") + f"{result} {name}({args})"

for name in ("md4", "xxhash64"):
    source = Path(f"assembly/hash/{name}.asm.ts").read_text()
    source = re.sub(r"(export )?function (\w+)\(([^()]*)\): (\w+)", signature, source)
    source = re.sub(r"\b(let|const) (\w+): (u\d+)", lambda m:
                    ("const " if m[1] == "const" else "") + m[3] + " " + m[2], source)
    source = re.sub(r"\blet (\w+) =", r"auto \1 =", source)
    source = re.sub(r"\bconst (\w+) =", r"const auto \1 =", source)
    source = source.replace("!==", "!=").replace("===", "==")
    source = re.sub(r"\b(\d{19,})\b", r"\1ULL", source)
    declarations = re.findall(r"^(static \w+ \w+\([^()]*\)) \{", source, re.M)
    cpp = Path(name + ".cpp")
    cpp.write_text(prelude + "\n".join(d + ";" for d in declarations) + "\n" + source)
    wasm = Path(name + ".wasm")
    # The JS wrapper uses the entire first page for input and result bytes.
    obj = name + ".o"
    subprocess.run([clang, "--target=wasm32", "-Oz", "-ffreestanding",
                    "-fno-delete-null-pointer-checks", "-c", cpp, "-o", obj], check=True)
    subprocess.run([linker, "--no-entry", "--global-base=65536", "-z", "stack-size=0",
                    "--export=init", "--export=update", "--export=final", "--export-memory",
                    "-o", wasm, obj], check=True)
    wrapper = Path(f"lib/util/hash/{name}.js")
    text, count = re.subn(r'"AGFzbQE[A-Za-z0-9+/=]+"',
                          '"' + base64.b64encode(wasm.read_bytes()).decode() + '"',
                          wrapper.read_text())
    if count != 1:
        raise ValueError(f"Expected one embedded module in {wrapper}")
    wrapper.write_text(text)
