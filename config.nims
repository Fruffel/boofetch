# Release build: small, static, stripped.
switch("mm", "arc")
switch("define", "release")
switch("opt", "size")
switch("panics", "on")
switch("passC", "-flto -fno-asynchronous-unwind-tables")
switch("passL", "-flto -s -static")
switch("out", "bin/boofetch")
