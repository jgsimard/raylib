"""Compiler checks for non-raising calls and invalid linear lifetimes."""

from test.helpers import ScratchDirectory
from std.testing import TestSuite, assert_equal, assert_true
from test.helpers import compile_source, read_text, repo_root


def test_nonraising_window_and_drawing() raises:
    with ScratchDirectory(prefix="raylib-compile-") as directory:
        var result = compile_source(
            directory,
            "nonraising",
            read_text(repo_root() + "/test/raylib/nonraising.mojo"),
        )
        assert_equal(result.status, 0, msg=result.output)


def _reject(
    name: String, body: String, diagnostic: String, session: Bool
) raises:
    var source = String(
        "from raylib import Mesh, Raylib, Window, Camera3D, Vector3\n\ndef"
        " main() raises:\n"
    )
    if session:
        source += (
            "    var camera = Camera3D(Vector3(0,0,1), Vector3(0,0,0),"
            " Vector3(0,1,0), 45, 0)\n"
        )
        source += '    var window = Window("not-run", 64, 64, "linear", 60)\n'
        source += "    var frame = window^.begin_drawing()\n"
    else:
        source += '    var api = Raylib("not-run")\n'
    for line in body.split("\n"):
        source += "    " + line + "\n"
    with ScratchDirectory(prefix="raylib-compile-") as directory:
        var result = compile_source(directory, name, source)
        assert_true(
            result.status != 0, msg="Invalid resource use compiled: " + name
        )
        assert_true(diagnostic in result.output, msg=result.output)


def test_forgot_mesh() raises:
    _reject("forgot_mesh", "var mesh = Mesh()", "Unload this mesh", False)


def test_double_mesh_unload() raises:
    _reject(
        "double_mesh_unload",
        "var mesh = Mesh()\napi.UnloadMesh(mesh^)\napi.UnloadMesh(mesh^)",
        "mesh",
        False,
    )


def test_copy_mesh() raises:
    _reject(
        "copy_mesh",
        (
            "var mesh = Mesh()\nvar other ="
            " mesh\napi.UnloadMesh(mesh^)\napi.UnloadMesh(other^)"
        ),
        "copy",
        False,
    )


def test_forgot_model() raises:
    _reject(
        "forgot_model",
        "var model = api.LoadModelFromMesh(Mesh())",
        "Unload this model",
        False,
    )


def test_copy_model() raises:
    _reject(
        "copy_model",
        (
            "var model = api.LoadModelFromMesh(Mesh())\nvar other ="
            " model\napi.UnloadModel(model^)\napi.UnloadModel(other^)"
        ),
        "copy",
        False,
    )


def test_double_model_unload() raises:
    _reject(
        "double_model_unload",
        (
            "var model ="
            " api.LoadModelFromMesh(Mesh())\napi.UnloadModel(model^)\napi.UnloadModel(model^)"
        ),
        "model",
        False,
    )


def test_reuse_transferred_mesh() raises:
    _reject(
        "reuse_transferred_mesh",
        (
            "var mesh = Mesh()\nvar model ="
            " api.LoadModelFromMesh(mesh^)\napi.UnloadMesh(mesh^)\napi.UnloadModel(model^)"
        ),
        "mesh",
        False,
    )


def test_exception_abandons_mesh() raises:
    _reject(
        "exception_abandons_mesh",
        'var mesh = Mesh()\nraise Error("failure")',
        "Unload this mesh",
        False,
    )


def test_forgot_clip() raises:
    _reject(
        "forgot_clip",
        "var clip = frame^.begin_scissor(0, 0, 32, 32)",
        "scissor^.end()",
        True,
    )


def test_end_parent_while_clipped() raises:
    _reject(
        "end_parent_while_clipped",
        (
            "var clip = frame^.begin_scissor(0, 0, 32, 32)\nwindow ="
            " frame^.end()\nwindow^.close()"
        ),
        "frame",
        True,
    )


def test_forgot_scene() raises:
    _reject(
        "forgot_scene",
        "var scene = frame^.begin_3d(camera)",
        "scene^.end()",
        True,
    )


def test_double_scene_end() raises:
    _reject(
        "double_scene_end",
        (
            "var scene = frame^.begin_3d(camera)\nframe = scene^.end()\nframe ="
            " scene^.end()\nwindow = frame^.end()\nwindow^.close()"
        ),
        "scene",
        True,
    )


def test_nested_scissor() raises:
    _reject(
        "nested_scissor",
        (
            "var clip = frame^.begin_scissor(0, 0, 32, 32)\nvar scene ="
            " clip^.begin_3d(camera)\nvar again = scene^.begin_scissor(0, 0,"
            " 32, 32)\nscene = again^.end()\nclip = scene^.end()\nframe ="
            " clip^.end()\nwindow = frame^.end()\nwindow^.close()"
        ),
        "Scissor mode is already active",
        True,
    )


def run_tests[_discovery: Bool = True]() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
