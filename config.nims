# Release build: small and stripped. Static on Linux and Windows; macOS links only
# libSystem (the frameworks are loaded at runtime). Cross builds go through zig
# (scripts/dist.sh passes -d:zig), which handles linking without LTO.
switch("mm", "arc")
switch("define", "release")
switch("opt", "size")
switch("panics", "on")
let lto = if defined(zig): "" else: "-flto "
switch("passC", lto & "-fno-asynchronous-unwind-tables")
when defined(macosx):
  switch("passL", lto & "-Wl,-dead_strip")
else:
  switch("passL", lto & "-s -static")
switch("out", "bin/boofetch")
