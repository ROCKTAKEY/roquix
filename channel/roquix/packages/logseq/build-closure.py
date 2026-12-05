"""Build Closure Compiler's unshaded jar and compile its JavaScript runtime."""
from pathlib import Path
from shutil import copyfile
from subprocess import run
from zipfile import ZipFile
import os
import sys
import tarfile

output, upstream, jdk, protoc, dependencies, *source_jars = sys.argv[1:]
with tarfile.open(upstream) as archive:
    archive.extractall(filter="data")
root = next(Path.cwd().glob("closure-compiler-*"))
classes = root / "classes"
classes.mkdir()
for jar in dependencies.split(":"):
    with ZipFile(jar) as archive:
        for name in archive.namelist():
            if not name.startswith("META-INF/"):
                archive.extract(name, classes)

sources = []
for index, jar in enumerate(source_jars):
    directory = root / ("sources-" + str(index))
    with ZipFile(jar) as archive:
        for name in archive.namelist():
            if name.endswith(".properties") and not name.startswith("META-INF/"):
                archive.extract(name, classes)
            if not name.endswith(".java") or "/super/" in name or name.endswith("module-info.java"):
                continue
            if "auto-value-annotations" in jar and not (
                Path(name).parent.as_posix() == "com/google/auto/value" or name.endswith("/Memoized.java")
            ):
                continue
            sources.append(archive.extract(name, directory))

os.chdir(root)
Path("generated").mkdir()
run([protoc, "--java_out=generated", *sorted(Path("src").rglob("*.proto"))], check=True)
sources.extend(str(path) for path in sorted(Path("generated").rglob("*.java")))
Path("sources.list").write_text("\n".join(sources))
run([jdk + "/bin/javac", "--release", "11", "-proc:none", "-cp", str(classes),
     "-d", str(classes), "@sources.list"], check=True)

with ZipFile(classes / "externs.zip", "w") as archive:
    for path in sorted(Path("externs").rglob("*.js")):
        archive.write(path, path.relative_to("externs"))
runtime = Path("src/com/google/javascript/jscomp/js")
for path in [*runtime.rglob("*.js"), runtime / "polyfills.txt", *Path("src").rglob("*.properties")]:
    dest = classes / path.relative_to("src")
    dest.parent.mkdir(parents=True, exist_ok=True)
    copyfile(path, dest)
main = "com.google.javascript.jscomp.CommandLineRunner"
run([jdk + "/bin/java", "-cp", str(classes), main, "--checks_only", "--strict_mode_input",
     "--env=CUSTOM", "--language_out=ES_NEXT", "--inject_libraries=false",
     "--jscomp_error=checkTypes", "--jscomp_off=uselessCode",
     "--typed_ast_output_file__INTENRNAL_USE_ONLY=" + str(classes / "runtime_libs.typedast"),
     *("--js=" + str(p) for p in sorted(runtime.rglob("*.js"))
       if p.name not in ("runtime_type_check.js", "build_polyfill_table.js"))], check=True)
run([jdk + "/bin/jar", "cfe", output, main, "-C", str(classes), "."], check=True)
