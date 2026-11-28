"""Exercise linear sessions and native resource transfers without a display."""

from std.ffi import OwnedDLHandle, c_char, c_int
from std.sys import size_of
from std.testing import TestSuite, assert_equal, assert_true
from std.utils import StaticTuple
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
from raylib.abi import (
    BoneInfo,
    ModelAnimation,
    VrDeviceInfo,
    VrStereoConfig,
    AutomationEvent,
)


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
        # Instantiate fixed-array layouts too: unused types can hide trait errors.
        assert_equal(
            size_of[BoneInfo](), Int(inspect.call["TestBoneInfoSize", c_int]())
        )
        assert_equal(
            size_of[ModelAnimation](),
            Int(inspect.call["TestModelAnimationSize", c_int]()),
        )
        assert_equal(
            size_of[VrDeviceInfo](),
            Int(inspect.call["TestVrDeviceInfoSize", c_int]()),
        )
        assert_equal(
            size_of[VrStereoConfig](),
            Int(inspect.call["TestVrStereoConfigSize", c_int]()),
        )
        assert_equal(
            size_of[AutomationEvent](),
            Int(inspect.call["TestAutomationEventSize", c_int]()),
        )


def test_static_tuple_abi() raises:
    comptime assert conforms_to(BoneInfo, TrivialRegisterPassable)
    comptime assert conforms_to(ModelAnimation, TrivialRegisterPassable)
    comptime assert conforms_to(VrDeviceInfo, TrivialRegisterPassable)
    comptime assert conforms_to(VrStereoConfig, TrivialRegisterPassable)
    comptime assert conforms_to(AutomationEvent, TrivialRegisterPassable)
    var bone = BoneInfo(StaticTuple[c_char, 32](fill=0), 37)
    var animation = ModelAnimation(StaticTuple[c_char, 32](fill=0), 2, 3, 0)
    for i in range(32):
        bone.name[i] = c_char(i)
        animation.name[i] = c_char(31 - i)
    var device = VrDeviceInfo(
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        StaticTuple[Float32, 4](fill=0),
        StaticTuple[Float32, 4](fill=0),
    )
    var event = AutomationEvent(20, 21, StaticTuple[c_int, 4](fill=0))
    for i in range(4):
        device.lens_distortion_values[i] = Float32(8 + i)
        device.chroma_ab_correction[i] = Float32(12 + i)
        event.params[i] = c_int(22 + i)
    var stereo = VrStereoConfig(
        StaticTuple[Matrix, 2](fill=identity()),
        StaticTuple[Matrix, 2](fill=identity()),
        StaticTuple[Float32, 2](fill=10),
        StaticTuple[Float32, 2](fill=11),
        StaticTuple[Float32, 2](fill=12),
        StaticTuple[Float32, 2](fill=13),
        StaticTuple[Float32, 2](fill=14),
        StaticTuple[Float32, 2](fill=15),
    )
    for i in range(2):
        var projection = identity()
        projection.m0 = Float32(1 + i)
        stereo.projection[i] = projection
        var offset = identity()
        offset.m15 = Float32(3 + i)
        stereo.view_offset[i] = offset
    with ScratchDirectory(prefix="raylib-arrays-") as directory:
        var libraries = native_libraries(directory)
        var inspect = OwnedDLHandle(libraries[0])
        var result = inspect.call["TestStaticTupleABI", VrStereoConfig](
            bone, animation, device, stereo, event
        )
        for i in range(2):
            assert_equal(result.projection[i].m0, Float32(101 + i))
            assert_equal(result.view_offset[i].m15, Float32(3 + i))
            assert_equal(result.scale_in[i], Float32(15 + i))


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
