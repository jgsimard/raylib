"""Collect module failures while allowing the remaining tests to run."""

from std.sys import is_defined


def module_selected[name: StaticString]() -> Bool:
    return (
        not is_defined["RAYLIB_TEST_FILTERED"]()
        or is_defined["RAYLIB_TEST_" + name]()
    )


struct TestRunner(
    not Deinitable else "Call tests^.finish() to report all test results"
):
    var modules: Int
    var failures: Int

    def __init__(out self):
        self.modules = 0
        self.failures = 0

    def run[Fn: def() raises -> None](mut self, name: String, test: Fn):
        self.modules += 1
        print("\nRunning:", name)
        try:
            test()
        except error:
            self.failures += 1
            print("FAIL:", name, error)

    def finish(deinit self) raises:
        print("\nRan", self.modules, "test modules;", self.failures, "failed.")
        if self.modules == 0:
            raise Error("No Mojo test modules selected")
        if self.failures:
            raise Error("Mojo tests failed")
