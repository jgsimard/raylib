"""Check headers and C/Mojo calls from a separate Pixi consumer project."""

from std.os.path import isfile
from std.testing import TestSuite, assert_true
from test.helpers import (
    ScratchDirectory,
    checked_command,
    repo_root,
    write_text,
)


def test_installed_consumer() raises:
    var root = repo_root()
    with ScratchDirectory(prefix="raylib consumer ") as consumer:
        var manifest = consumer + "/pixi.toml"
        var escaped_root = root.replace("\\", "\\\\").replace('"', '\\"')
        write_text(
            manifest,
            """[workspace]
name = "raylib-consumer-test"
channels = ["https://conda.modular.com/max-nightly", "conda-forge"]
platforms = [{ platform = "linux-64", glibc = "2.38" }]
preview = ["pixi-build"]

[dependencies]
raylib = { path = """
            + '"'
            + escaped_root
            + '" }\n',
        )
        checked_command(["pixi", "install", "--manifest-path", manifest])
        var prefix = consumer + "/.pixi/envs/default"
        assert_true(isfile(prefix + "/lib/libraylib.so"))
        var headers: List[String] = ["raylib.h", "raymath.h", "rlgl.h"]
        for header in headers:
            assert_true(isfile(prefix + "/include/" + header), msg=header)
        write_text(
            consumer + "/native.c",
            """#include <raylib.h>
#if RAYLIB_VERSION_MAJOR != 6 || RAYLIB_VERSION_MINOR != 2
#error Unexpected native raylib version
#endif
int main(void) { return GetRandomValue(13, 13) != 13; }
""",
        )
        checked_command(
            [
                "cc",
                consumer + "/native.c",
                "-I" + prefix + "/include",
                "-L" + prefix + "/lib",
                "-Wl,-rpath," + prefix + "/lib",
                "-lraylib",
                "-o",
                consumer + "/native",
            ]
        )
        checked_command([consumer + "/native"])
        write_text(
            consumer + "/smoke.mojo",
            """from std.ffi import c_int
from std.os import getenv
from std.testing import assert_equal
from raylib import Raylib


def main() raises:
    var api = Raylib(getenv("CONDA_PREFIX") + "/lib/libraylib.so")
    assert_equal(api.GetRandomValue(c_int(13), c_int(13)), c_int(13))
""",
        )
        checked_command(
            [
                "pixi",
                "run",
                "--manifest-path",
                manifest,
                "mojo",
                "run",
                consumer + "/smoke.mojo",
            ],
            cwd=consumer,
        )


def run_tests[_discovery: Bool = True]() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
