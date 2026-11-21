"""Build headless native libraries, including missing-symbol variants."""

from test.helpers import checked_command, read_text, repo_root, write_text


def native_libraries(directory: String) raises -> List[String]:
    var root = repo_root()
    var window = read_text(root + "/raylib/window.mojo")
    var symbols = window.split("var symbols:")[1].split("= [")[1].split("]")[0]
    var native = read_text(root + "/test/raylib/native_ownership.c")
    var index = 0
    for token in symbols.split('"'):
        # The quoted entries contain only C symbol names.
        var symbol = String(token.strip())
        if not symbol or "," in symbol:
            continue
        var implemented = False
        var prefixes: List[String] = [
            "void ",
            "void *",
            "bool ",
            "int ",
            "Mesh ",
            "Model ",
        ]
        for prefix in prefixes:
            if "\n" + prefix + symbol + "(" in native:
                implemented = True
        if implemented:
            continue
        var stub = (
            "\nvoid stub_"
            + String(index)
            + '(void) __asm__("'
            + symbol
            + '");\n'
        )
        stub += "void stub_" + String(index) + "(void) {}\n"
        if symbol == "SetConfigFlags":
            stub = "\n#ifndef OMIT_WINDOW_SYMBOL\n" + stub + "#endif\n"
        native += stub
        index += 1
    var source = directory + "/native.c"
    write_text(source, native)
    var libraries = List[String]()
    var variants: List[String] = [
        "complete",
        "OMIT_LOAD_MODEL",
        "OMIT_UNLOAD_MODEL",
        "OMIT_WINDOW_SYMBOL",
    ]
    for variant in variants:
        var library = directory + "/" + variant + ".so"
        var args: List[String] = [
            "cc",
            "-shared",
            "-fPIC",
            "-I",
            root + "/.pixi/raylib/include",
        ]
        if variant != "complete":
            args.append("-D" + variant)
        args.extend([source, "-o", library])
        checked_command(args)
        libraries.append(library)
    return libraries^
