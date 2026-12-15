# Release build: small and stripped. Static on Linux and Windows. macOS has no static
# libc, so there it links libSystem and the system frameworks dynamically.
switch("mm", "arc")
switch("define", "release")
switch("opt", "size")
switch("panics", "on")
switch("passC", "-flto -fno-asynchronous-unwind-tables")
when defined(macosx):
  switch("passL", "-flto -Wl,-dead_strip")
  switch("out", "bin/boofetch")
elif defined(windows) or defined(mingw):   # cross-compiled from Linux with -d:mingw
  switch("passL", "-flto -s -static")
  switch("out", "bin/boofetch.exe")
else:
  switch("passL", "-flto -s -static")
  switch("out", "bin/boofetch")
