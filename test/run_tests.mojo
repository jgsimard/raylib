"""Run the selected raylib test modules in one Mojo process."""

from test.runner import TestRunner, module_selected
import test.raylib.test_linear as test_linear
import test.raylib.test_runtime as test_runtime
import test.test_install as test_install


def main() raises:
    var tests = TestRunner()
    comptime if module_selected["test_linear"]():
        tests.run("test/raylib/test_linear.mojo", test_linear.run_tests[True])
    comptime if module_selected["test_runtime"]():
        tests.run("test/raylib/test_runtime.mojo", test_runtime.run_tests[True])
    comptime if module_selected["test_install"]():
        tests.run("test/test_install.mojo", test_install.run_tests[True])
    tests^.finish()
