"""Native command execution and temporary source files for integration tests."""

from std.ffi import c_int, external_call
from std.os import getenv, listdir, remove, rmdir
from std.os.path import isdir, islink
from std.pathlib import Path
from std.tempfile import mkdtemp
from std.testing import assert_equal


def _remove_tree(path: String) raises:
    # Pixi builds contain symlinks, including dangling ones. Unlink them
    # directly rather than following them into directories or skipping them.
    if islink(path) or not isdir(path):
        remove(path)
        return
    for entry in listdir(path):
        _remove_tree(path + "/" + entry)
    rmdir(path)


struct ScratchDirectory:
    """Clean up test artifacts and always propagate assertion failures."""

    var name: String

    def __init__(out self, prefix: String = "raylib-") raises:
        self.name = mkdtemp(prefix=prefix)

    def __enter__(self) -> String:
        return self.name

    def __exit__(self) raises:
        _remove_tree(self.name)

    def __exit__(self, var error: Error) raises -> Bool:
        try:
            _remove_tree(self.name)
        except cleanup_error:
            print("Temporary directory cleanup failed:", cleanup_error)
        raise error^


def quote(value: String) -> String:
    return "'" + value.replace("'", "'\"'\"'") + "'"


def read_text(path: String) raises -> String:
    with open(path, "r") as file:
        return file.read()


def write_text(path: String, text: String) raises:
    with open(path, "w") as file:
        file.write(text)


struct CommandResult:
    var status: Int
    var output: String

    def __init__(out self, status: Int, var output: String):
        self.status = status
        self.output = output^


def command(arguments: List[String], cwd: String = "") raises -> CommandResult:
    var shell = String()
    for argument in arguments:
        shell += quote(argument) + " "
    if cwd:
        shell = "cd " + quote(cwd) + " && " + shell
    with ScratchDirectory(prefix="raylib-command-") as directory:
        var log = directory + "/output"
        shell = "(" + shell + ") > " + quote(log) + " 2>&1"
        var status = Int(
            external_call["system", c_int](shell.as_c_string_span())
        )
        return CommandResult(status, read_text(log))
    raise Error("Command did not return a result")


def checked_command(arguments: List[String], cwd: String = "") raises:
    var result = command(arguments, cwd)
    assert_equal(result.status, 0, msg=result.output)


def repo_root() raises -> String:
    # The task launcher always runs from the checkout root.
    return String(Path())


def compiler() -> String:
    var prefix = getenv("CONDA_PREFIX")
    return prefix + "/bin/mojo" if prefix else String("mojo")


def compile_source(
    directory: String, name: String, source: String
) raises -> CommandResult:
    var path = directory + "/" + name + ".mojo"
    write_text(path, source)
    return command(
        [
            compiler(),
            "build",
            "-I",
            repo_root(),
            path,
            "-o",
            directory + "/" + name,
        ]
    )
