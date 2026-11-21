# Mojo raylib

Bindings for raylib 6.2: the full C API, constants, and linear window/resource types.
Linux x86-64, glibc 2.38+, Mojo 1.3 nightly. See `pixi.lock` for the exact compiler.

## Run the example

```bash
pixi install --locked
pixi run example
```

Requires a display and OpenGL. See [examples/raylib_window.mojo](examples/raylib_window.mojo).

## Install in a project

Add to `pixi.toml`:

```toml
[workspace]
name = "my-raylib-app"
channels = ["https://conda.modular.com/max-nightly", "conda-forge"]
platforms = [{ platform = "linux-64", glibc = "2.38" }]
preview = ["pixi-build"]

[dependencies]
raylib = { git = "https://github.com/jgsimard/raylib.git", branch = "main" }
```

Run `pixi install`. The package includes Mojo bindings, native raylib, and C headers.

## Usage

```mojo
from std.os import getenv
from raylib import Color, Window


def main() raises:
    var window = Window(
        getenv("CONDA_PREFIX") + "/lib/libraylib.so", 640, 360, "Mojo raylib", 60
    )
    while not window.should_close():
        var frame = window^.begin_drawing()
        frame.clear_background(Color(24, 27, 33, 255))
        window = frame^.end()
    window^.close()
```

- `begin_drawing()` consumes the window; `frame^.end()` returns it.
- `begin_scissor(...)` and `begin_3d(camera)` consume their parent session. End nested sessions in reverse order.
- `Window`, sessions, `Mesh`, and `Model` require explicit cleanup on every path, including errors.
- `TextFont` and `Texture2D` clean up automatically. Release GPU resources before closing the window.

Mesh-to-model transfer consumes the mesh:

```mojo
var mesh = window.sphere_mesh(1, 8, 8)
var model = library.model_from_mesh(mesh^)
library.unload_model(model^)
```

`Raylib` exposes C names such as `api.CheckCollisionCircles(...)` and
`api.UnloadMesh(mesh^)`. `Library` provides helpers such as `model_from_mesh`.
Both take a native library path. Raw pointers and callbacks use `UInt` addresses;
`String` overloads copy returned C strings. Constants use namespaces such as `KEY.SPACE`.
Use linear sessions for drawing; raw C begin/end calls bypass their ownership checks.

## Development

```bash
pixi run test                             # all tests, including consumer installation
pixi run test test/raylib                  # ownership and ABI tests only
pixi run test test/raylib/test_linear.mojo  # compiler lifetime checks only
pixi run fmt
pixi run update_toolchain
pixi publish --target-dir .pixi/dist
```

Tests use one Mojo runner: [test/run_tests.mojo](test/run_tests.mojo).
They require `cc` and no display. Consumer installation may need network access.
Pass test files or directories to filter; register new test modules in the runner.
