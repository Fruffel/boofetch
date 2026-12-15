## Terminal plumbing: writing, "is this a terminal?", and waiting for a key without
## blocking the animation. POSIX (Linux, macOS) and Windows console flavors.

when defined(windows):
  const WIN = "<windows.h>"
  type DWORD = culong              # unsigned long: 32-bit on Windows
  var
    STD_OUTPUT_HANDLE {.importc, header: WIN.}: DWORD
    STD_INPUT_HANDLE {.importc, header: WIN.}: DWORD
  proc GetStdHandle(n: DWORD): pointer {.importc, header: WIN.}
  proc GetConsoleMode(h: pointer; m: ptr DWORD): int32 {.importc, header: WIN.}
  proc SetConsoleMode(h: pointer; m: DWORD): int32 {.importc, header: WIN.}
  proc GetConsoleOutputCP(): cuint {.importc, header: WIN.}
  proc SetConsoleOutputCP(cp: cuint): int32 {.importc, header: WIN.}
  proc WriteFile(h: pointer; buf: pointer; n: DWORD; written: ptr DWORD; ov: pointer): int32 {.importc, header: WIN.}
  proc WaitForSingleObject(h: pointer; ms: DWORD): DWORD {.importc, header: WIN.}
  proc FlushConsoleInputBuffer(h: pointer): int32 {.importc, header: WIN.}
  proc GetTickCount64(): uint64 {.importc, header: WIN.}
  proc kbhit(): cint {.importc: "_kbhit", header: "<conio.h>".}
  proc getch(): cint {.importc: "_getch", header: "<conio.h>".}

  var
    outH, inH: pointer
    origOutMode: DWORD
    origCP: cuint
    outConsole, inConsole: bool

  proc termInit*() =
    ## Switch the console to UTF-8 and ANSI escape processing; termRestore undoes it.
    outH = GetStdHandle(STD_OUTPUT_HANDLE)
    inH = GetStdHandle(STD_INPUT_HANDLE)
    var m: DWORD
    outConsole = GetConsoleMode(outH, addr origOutMode) != 0
    inConsole = GetConsoleMode(inH, addr m) != 0
    origCP = GetConsoleOutputCP()
    discard SetConsoleOutputCP(65001)
    if outConsole:                                   # ENABLE_VIRTUAL_TERMINAL_PROCESSING
      outConsole = SetConsoleMode(outH, origOutMode or 0x0001 or 0x0004) != 0

  proc stdoutIsTty*(): bool = outConsole
  proc stdinIsTty*(): bool = inConsole

  proc writeAll*(p: pointer; n: int) =
    var off = 0
    while off < n:
      var w: DWORD
      if WriteFile(outH, cast[pointer](cast[uint](p) + uint(off)), DWORD(n - off), addr w, nil) == 0 or w == 0:
        break
      off += int(w)

  proc rawMode*() = discard          # _getch reads keys without echo or line buffering

  proc termRestore*() =
    if outConsole:
      discard SetConsoleMode(outH, origOutMode)
      outConsole = false
    if origCP != 0:
      discard SetConsoleOutputCP(origCP)
      origCP = 0

  proc keyWithin*(ms: int): int =
    ## Wait up to `ms` for a keypress and swallow it: 1 key, 0 timeout, -1 no console.
    if not inConsole: return -1
    let deadline = GetTickCount64() + uint64(max(0, ms))
    while true:
      if kbhit() != 0:
        while kbhit() != 0: discard getch()
        return 1
      let now = GetTickCount64()
      if now >= deadline: return 0
      if WaitForSingleObject(inH, DWORD(deadline - now)) != 0: return 0
      if kbhit() == 0: discard FlushConsoleInputBuffer(inH)   # mouse/focus noise

  proc installResizeHandler*() = discard
  proc resized*(): bool = false
  proc termExit*(code: cint) {.noreturn.} = quit(int(code))

else:
  import std/[posix, termios, volatile]

  var
    origTio: Termios
    rawOn = false
    gotWinch = false
    SIGWINCH {.importc, header: "<signal.h>".}: cint

  proc posixExit(code: cint) {.importc: "_exit", header: "<unistd.h>", noreturn.}

  proc termInit*() = discard
  proc stdoutIsTty*(): bool = isatty(1) == 1
  proc stdinIsTty*(): bool = isatty(0) == 1

  proc writeAll*(p: pointer; n: int) =
    var off = 0
    while off < n:
      let w = posix.write(1, cast[pointer](cast[uint](p) + uint(off)), n - off)
      if w <= 0:
        if errno == EINTR: continue
        break
      off += w

  proc rawMode*() =
    if tcGetAttr(0, addr origTio) != 0: return
    var t = origTio
    t.c_lflag = t.c_lflag and not (ICANON or ECHO)
    t.c_cc[VMIN] = 0.char
    t.c_cc[VTIME] = 0.char
    rawOn = tcSetAttr(0, TCSANOW, addr t) == 0

  proc termRestore*() =
    if rawOn:
      discard tcSetAttr(0, TCSANOW, addr origTio)
      rawOn = false

  proc keyWithin*(ms: int): int =
    ## Wait up to `ms` for a keypress and swallow it: 1 key, 0 timeout, -1 stdin closed.
    ## select(), not poll(): poll() can't wait on a tty on macOS.
    var fds: TFdSet
    FD_ZERO(fds)
    FD_SET(0, fds)
    var tv = Timeval(tv_sec: posix.Time(ms div 1000), tv_usec: Suseconds((ms mod 1000) * 1000))
    let r = select(1, addr fds, nil, nil, addr tv)
    if r <= 0: return 0
    var junk: array[64, char]
    if posix.read(0, addr junk[0], junk.len) > 0: 1 else: -1

  proc onWinch(sig: cint) {.noconv.} = volatileStore(addr gotWinch, true)
  proc installResizeHandler*() = discard signal(SIGWINCH, onWinch)
  proc resized*(): bool = volatileLoad(addr gotWinch)
  proc termExit*(code: cint) {.noreturn.} = posixExit(code)
