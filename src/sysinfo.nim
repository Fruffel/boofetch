## Platform probes. Each one gathers plain facts about the machine, without starting
## any processes. boofetch.nim then dresses them up for the chosen theme.

import std/[os, strutils]

type
  Power* = enum pwCharging, pwDischarging, pwFull, pwOther
  SysInfo* = object
    user*, host*, os*, kernel*, vessel*, wm*, shell*, term*, cpu*: string
    pkgs*: seq[string]          # "1420 pacman", "56 brew", ...
    souls*: int                 # all packages together
    gpus*, screens*: seq[string]
    uptime*: int                # seconds
    memUsed*, memTotal*: float  # GiB
    diskUsed*, diskTotal*: float # GiB; total 0 = unknown
    battery*: int               # percent; -1 = no battery
    power*: Power
    tempC*: int                 # -1 = unknown
    load*: float                # 1-minute load average; -1 = unknown

proc countDirs(path: string; suffix = ""): int =
  for kind, name in walkDir(path, relative = true):
    if kind in {pcDir, pcLinkToDir} and (suffix.len == 0 or name.endsWith(suffix)):
      inc result

proc parseNum*(s: string): float =
  try: parseFloat(s.strip.split(' ')[0]) except ValueError: 0.0

proc newSysInfo(): SysInfo =
  SysInfo(battery: -1, tempC: -1, load: -1, power: pwOther)

when not defined(windows):
  import std/posix

  proc readSmall(path: string; cap = 4096): string =
    ## Read up to `cap` bytes, including from /proc files that report size 0.
    let fd = posix.open(path.cstring, O_RDONLY)
    if fd < 0: return ""
    result = newString(cap)
    var n = 0
    while n < cap:
      let r = posix.read(fd, addr result[n], cap - n)
      if r <= 0: break
      n += r
    discard posix.close(fd)
    result.setLen(n)

  proc line1(path: string): string =
    let s = readSmall(path, 256)
    let i = s.find('\n')
    (if i < 0: s else: s[0 ..< i]).strip()

  proc disk(si: var SysInfo; path: string) =
    var st: Statvfs
    if statvfs(path.cstring, st) == 0 and st.f_blocks > 0:
      let gb = float(st.f_frsize) / 1073741824.0
      si.diskTotal = float(st.f_blocks) * gb
      si.diskUsed = si.diskTotal - float(st.f_bfree) * gb

  proc getloadavg(a: ptr cdouble; n: cint): cint {.importc, header: "<stdlib.h>".}

  proc loadAvg(): float =
    var a: array[3, cdouble]
    if getloadavg(addr a[0], 3) >= 1: float(a[0]) else: -1

  proc unameParts(): (string, string) =
    var u: Utsname
    discard uname(u)
    ($cast[cstring](addr u.nodename[0]), $cast[cstring](addr u.release[0]))

when defined(windows):
  include sysinfo_windows
elif defined(macosx):
  include sysinfo_macos
else:
  include sysinfo_linux
