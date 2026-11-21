"""Exercise linear sessions and native resource transfers without a display."""

from std.ffi import OwnedDLHandle, c_int
from std.sys import size_of
from std.testing import TestSuite, assert_equal, assert_true
from test.helpers import ScratchDirectory
from test.raylib.fixtures import native_libraries
from raylib import (
    Window,
    Library,
    Raylib,
    Mesh,
    Model,
    Material,
    Shader,
    Matrix,
    Camera3D,
    Vector3,
    Color,
    BoundingBox,
)
from raylib.abi import Mesh as ABIMesh, Model as ABIModel


def camera() -> Camera3D:
    return Camera3D(Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(0, 1, 0), 45, 0)


def identity() -> Matrix:
    return Matrix(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)


def check_events(api: OwnedDLHandle, expected: List[Int]) raises:
    assert_equal(Int(api.call["TestEventCount", c_int]()), len(expected))
    for i in range(len(expected)):
        assert_equal(Int(api.call["TestEvent", c_int](c_int(i))), expected[i])
    assert_equal(api.call["TestOutstanding", c_int](), c_int(0))


def _sessions(path: String, inspect: OwnedDLHandle) raises:
    inspect.call["TestReset"]()
    var window = Window(path, 64, 64, "linear", 60)
    var frame = window^.begin_drawing()
    var clip = frame^.begin_scissor(0, 0, 32, 32)
    clip.draw_rectangle(0, 0, 16, 16, Color(42, 0, 0, 255))
    var scene = clip^.begin_3d(camera())
    scene.draw_box(
        BoundingBox(Vector3(0, 0, 0), Vector3(1, 1, 1)),
        Color(42, 0, 0, 255),
    )
    clip = scene^.end()
    frame = clip^.end()
    var scene2 = frame^.begin_3d(camera())
    var clip2 = scene2^.begin_scissor(0, 0, 32, 32)
    # Exercise explicit unwinding with both modes active.
    try:
        raise Error("intentional drawing failure")
    except:
        scene2 = clip2^.end()
        frame = scene2^.end()
    window = frame^.end()
    window^.close()
    check_events(inspect, [1, 3, 7, 5, 14, 6, 4, 5, 3, 4, 6, 2, 13])


def _resources(path: String, inspect: OwnedDLHandle) raises:
    inspect.call["TestReset"]()
    var api = Raylib(path)
    var window = Window(path, 64, 64, "linear", 60)
    try:
        var mesh = window.sphere_mesh(1, 8, 8)
        var frame = window^.begin_drawing()
        var scene = frame^.begin_3d(camera())
        scene.draw_mesh(mesh, Material(Shader(0, 0), 0, 0, 0, 0, 0), identity())
        frame = scene^.end()
        window = frame^.end()
        var model = api.LoadModelFromMesh(mesh^)
        frame = window^.begin_drawing()
        var scene2 = frame^.begin_3d(camera())
        try:
            assert_equal(model.skeleton.bone_count, 23)
            assert_equal(model.current_pose, UInt(0x1234))
            assert_equal(model.bone_matrices, UInt(0x5678))
            scene2.draw_model(model, Vector3(0, 0, 0), 1, Color(42, 0, 0, 255))
        except error:
            frame = scene2^.end()
            window = frame^.end()
            api.UnloadModel(model^)
            raise error
        frame = scene2^.end()
        window = frame^.end()
        api.UnloadModel(model^)
    except error:
        window^.close()
        raise error
    window^.close()
    check_events(inspect, [1, 5, 8, 6, 2, 11, 1, 5, 9, 6, 2, 10, 12, 13])


def _allocations(path: String, inspect: OwnedDLHandle) raises:
    inspect.call["TestReset"]()
    var library = Library(path)
    var api = Raylib(path)
    var window = Window(path, 64, 64, "linear", 60)
    try:
        var vertices: List[Float32] = [1, 0, 0, 0, 1, 0, 0, 0, 1]
        var normals: List[Float32] = [0, 0, 1, 0, 0, 1, 0, 0, 1]
        var colors = List[UInt8](length=12, fill=42)
        for i in range(3):
            inspect.call["TestFailAllocAfter"](c_int(i))
            var failed = False
            try:
                var mesh = window.create_mesh(vertices, normals, colors)
                library.unload_mesh(mesh^)
            except:
                failed = True
            assert_true(failed)
            assert_equal(inspect.call["TestOutstanding", c_int](), c_int(0))
        var mesh = window.create_mesh(vertices, normals, colors)
        api.UnloadMesh(mesh^)
        var sphere = window.sphere_mesh(1, 8, 8)
        var model = library.model_from_mesh(sphere^)
        library.unload_model(model^)
        var sphere2 = window.sphere_mesh(1, 8, 8)
        library.unload_mesh(sphere2^)
    except error:
        window^.close()
        raise error
    window^.close()
    check_events(inspect, [10, 10, 10, 10, 11, 10, 12, 10, 13])


def _transfer_failure(path: String) raises:
    var inspect = OwnedDLHandle(path)
    var api = Raylib(path)
    var window = Window(path, 64, 64, "linear", 60)
    var failed = False
    try:
        var mesh = window.sphere_mesh(1, 8, 8)
        var model = api.LoadModelFromMesh(mesh^)
        api.UnloadModel(model^)
    except:
        failed = True
    window^.close()
    assert_true(failed)
    check_events(inspect, [10, 13])


def test_native_abi() raises:
    comptime assert Mesh == ABIMesh
    comptime assert Model == ABIModel
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        var inspect = OwnedDLHandle(libraries[0])
        assert_equal(
            size_of[Mesh](), Int(inspect.call["TestMeshSize", c_int]())
        )
        assert_equal(
            size_of[Model](), Int(inspect.call["TestModelSize", c_int]())
        )


def test_sessions() raises:
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        var inspect = OwnedDLHandle(libraries[0])
        _sessions(libraries[0], inspect)


def test_resources() raises:
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        var inspect = OwnedDLHandle(libraries[0])
        _resources(libraries[0], inspect)


def test_allocations() raises:
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        var inspect = OwnedDLHandle(libraries[0])
        _allocations(libraries[0], inspect)


def test_missing_load_model_cleans_up_transferred_mesh() raises:
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        _transfer_failure(libraries[1])


def test_missing_unload_model_cleans_up_transferred_mesh() raises:
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        _transfer_failure(libraries[2])


def test_missing_window_symbol_raises_before_initialization() raises:
    with ScratchDirectory(prefix="raylib-native-") as directory:
        var libraries = native_libraries(directory)
        var inspect = OwnedDLHandle(libraries[3])
        var failed = False
        try:
            var window = Window(libraries[3], 64, 64, "linear", 60)
            window^.close()
        except:
            failed = True
        assert_true(failed)
        assert_equal(inspect.call["IsWindowReady", Bool](), False)
        check_events(inspect, [])


def run_tests[_discovery: Bool = True]() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
