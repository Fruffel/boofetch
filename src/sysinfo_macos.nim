# macOS probe: sysctl, mach, IOKit and CoreGraphics. Included by sysinfo.nim.

import std/[times, math]

# The frameworks are loaded at runtime from their fixed system paths instead of linked:
# that way boofetch cross-compiles from Linux with zig and needs no Apple SDK.
const
  CF = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"
  IOK = "/System/Library/Frameworks/IOKit.framework/IOKit"
  CG = "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
  MACH = "<mach/mach.h>"
  Utf8 = 0x08000100'u32            # kCFStringEncodingUTF8
  SInt64 = 4                       # kCFNumberSInt64Type

proc sysctlbyname(name: cstring; oldp: pointer; oldlenp: ptr csize_t; newp: pointer;
                  newlen: csize_t): cint {.importc, header: "<sys/sysctl.h>".}

proc CFStringCreateWithCString(a: pointer; s: cstring; enc: uint32): pointer {.importc, dynlib: CF.}
proc CFRelease(p: pointer) {.importc, dynlib: CF.}
proc CFGetTypeID(p: pointer): culong {.importc, dynlib: CF.}
proc CFStringGetTypeID(): culong {.importc, dynlib: CF.}
proc CFDataGetTypeID(): culong {.importc, dynlib: CF.}
proc CFNumberGetTypeID(): culong {.importc, dynlib: CF.}
proc CFBooleanGetTypeID(): culong {.importc, dynlib: CF.}
proc CFStringGetCString(s: pointer; buf: cstring; size: clong; enc: uint32): uint8 {.importc, dynlib: CF.}
proc CFDataGetLength(d: pointer): clong {.importc, dynlib: CF.}
proc CFDataGetBytePtr(d: pointer): ptr UncheckedArray[uint8] {.importc, dynlib: CF.}
proc CFNumberGetValue(n: pointer; t: clong; v: pointer): uint8 {.importc, dynlib: CF.}
proc CFBooleanGetValue(b: pointer): uint8 {.importc, dynlib: CF.}

proc IOServiceMatching(name: cstring): pointer {.importc, dynlib: IOK.}
proc IOServiceGetMatchingService(port: cuint; matching: pointer): cuint {.importc, dynlib: IOK.}
proc IORegistryEntryFromPath(port: cuint; path: cstring): cuint {.importc, dynlib: IOK.}
proc IORegistryEntryCreateCFProperty(e: cuint; key: pointer; a: pointer; opts: cuint): pointer {.importc, dynlib: IOK.}
proc IOObjectRelease(o: cuint): cint {.importc, dynlib: IOK.}

proc CGGetActiveDisplayList(maxN: uint32; ids: ptr uint32; count: ptr uint32): int32 {.importc, dynlib: CG.}
proc CGDisplayCopyDisplayMode(id: uint32): pointer {.importc, dynlib: CG.}
proc CGDisplayModeGetPixelWidth(m: pointer): csize_t {.importc, dynlib: CG.}
proc CGDisplayModeGetPixelHeight(m: pointer): csize_t {.importc, dynlib: CG.}
proc CGDisplayModeGetRefreshRate(m: pointer): cdouble {.importc, dynlib: CG.}
proc CGDisplayModeRelease(m: pointer) {.importc, dynlib: CG.}

type VmStats {.importc: "vm_statistics64_data_t", header: MACH.} = object
  wire_count, compressor_page_count, internal_page_count, purgeable_count: uint32
proc mach_host_self(): cuint {.importc, header: MACH.}
proc host_statistics64(host: cuint; flavor: cint; info: pointer; count: ptr cuint): cint {.importc, header: MACH.}
var HOST_VM_INFO64 {.importc, header: MACH.}: cint
var HOST_VM_INFO64_COUNT {.importc, header: MACH.}: cuint

proc sysStr(name: string): string =
  var n: csize_t = 0
  if sysctlbyname(name.cstring, nil, addr n, nil, 0) != 0 or n == 0: return ""
  result = newString(int(n))
  if sysctlbyname(name.cstring, addr result[0], addr n, nil, 0) != 0: return ""
  let z = result.find('\0')
  if z >= 0: result.setLen(z)

proc sysInt(name: string): int64 =
  var v: int64 = 0
  var n = csize_t(sizeof(v))
  if sysctlbyname(name.cstring, addr v, addr n, nil, 0) != 0: return -1
  if n == csize_t(sizeof(int32)): int64(cast[ptr int32](addr v)[]) else: v

proc ioGet(e: cuint; key: string): pointer =
  if e == 0: return nil
  let k = CFStringCreateWithCString(nil, key.cstring, Utf8)
  result = IORegistryEntryCreateCFProperty(e, k, nil, 0)
  CFRelease(k)

proc ioStr(e: cuint; key: string): string =
  ## A string property, whether stored as CFString or as NUL-terminated CFData.
  let v = ioGet(e, key)
  if v == nil: return ""
  let t = CFGetTypeID(v)
  if t == CFStringGetTypeID():
    var b: array[256, char]
    if CFStringGetCString(v, cast[cstring](addr b[0]), 256, Utf8) != 0:
      result = $cast[cstring](addr b[0])
  elif t == CFDataGetTypeID():
    let p = CFDataGetBytePtr(v)
    for i in 0 ..< int(CFDataGetLength(v)):
      if p[i] == 0: break
      result.add char(p[i])
  CFRelease(v)

proc ioInt(e: cuint; key: string): int64 =
  ## A number or boolean property; -1 when missing.
  let v = ioGet(e, key)
  if v == nil: return -1
  result = -1
  let t = CFGetTypeID(v)
  if t == CFNumberGetTypeID():
    var x: int64
    if CFNumberGetValue(v, SInt64, addr x) != 0: result = x
  elif t == CFBooleanGetTypeID():
    result = int64(CFBooleanGetValue(v))
  CFRelease(v)

proc service(name: string): cuint = IOServiceGetMatchingService(0, IOServiceMatching(name.cstring))

proc probe*(): SysInfo =
  result = newSysInfo()
  let (host, release) = unameParts()
  result.host = host.split('.')[0]
  result.kernel = "Darwin " & release
  result.user = getEnv("USER", "victim")
  result.wm = "Aqua"
  result.shell = getEnv("SHELL", "zsh").extractFilename

  # macOS 15.1 Sequoia, straight from the plist
  let plist = readSmall("/System/Library/CoreServices/SystemVersion.plist", 2048)
  var ver = ""
  let k = plist.find("<key>ProductVersion</key>")
  if k >= 0:
    let a = plist.find("<string>", k)
    if a >= 0:
      let b = plist.find("</string>", a)
      if b > a: ver = plist[a + 8 ..< b]
  let codename = case ver.split('.')[0]
    of "26": " Tahoe"
    of "15": " Sequoia"
    of "14": " Sonoma"
    of "13": " Ventura"
    of "12": " Monterey"
    of "11": " Big Sur"
    else: ""
  result.os = "macOS " & ver & codename

  # terminal: every mac terminal worth haunting sets TERM_PROGRAM
  let tp = getEnv("TERM_PROGRAM")
  result.term = case tp
    of "Apple_Terminal": "Terminal"
    of "iTerm.app": "iTerm2"
    of "": (if getEnv("KITTY_WINDOW_ID").len > 0: "kitty"
            elif getEnv("ALACRITTY_WINDOW_ID").len > 0: "Alacritty"
            else: getEnv("TERM", "tty"))
    else: tp
  let tv = getEnv("TERM_PROGRAM_VERSION")
  if tp.len > 0 and tv.len > 0: result.term.add " " & tv

  # the machine: "MacBook Pro (14-inch, M3 Pro, Nov 2023)" where macOS knows it
  let prod = IORegistryEntryFromPath(0, "IODeviceTree:/product")
  result.vessel = ioStr(prod, "product-name")
  if prod != 0: discard IOObjectRelease(prod)
  if result.vessel.len == 0: result.vessel = sysStr("hw.model")

  var cpu = sysStr("machdep.cpu.brand_string")
  for junk in ["(R)", "(TM)", " CPU"]: cpu = cpu.replace(junk, "")
  if "@" in cpu: cpu = cpu.split('@')[0]
  cpu = cpu.splitWhitespace.join(" ")
  let p0 = sysInt("hw.perflevel0.logicalcpu")
  let p1 = sysInt("hw.perflevel1.logicalcpu")
  cpu.add(if p0 > 0 and p1 > 0: " (" & $p0 & "P+" & $p1 & "E)" else: " (" & $sysInt("hw.ncpu") & ")")
  result.cpu = cpu

  let gpu = service("IOAccelerator")
  var gname = ioStr(gpu, "model")
  let cores = ioInt(gpu, "gpu-core-count")
  if gpu != 0: discard IOObjectRelease(gpu)
  if gname.len == 0 and cpu.startsWith("Apple"): gname = cpu.split(" (")[0]
  if gname.len > 0:
    result.gpus.add gname & (if cores > 0: " (" & $cores & " cores)" else: "")

  var ids: array[8, uint32]
  var n: uint32
  if CGGetActiveDisplayList(8, addr ids[0], addr n) == 0:
    for i in 0 ..< int(n):
      let m = CGDisplayCopyDisplayMode(ids[i])
      if m == nil: continue
      var s = $CGDisplayModeGetPixelWidth(m) & "x" & $CGDisplayModeGetPixelHeight(m)
      let hz = CGDisplayModeGetRefreshRate(m)
      if hz > 0: s.add " @ " & $int(round(hz)) & "Hz"
      result.screens.add s
      CGDisplayModeRelease(m)

  # memory the way Activity Monitor counts it: app + wired + compressed
  let page = float(max(4096'i64, sysInt("hw.pagesize")))
  result.memTotal = float(sysInt("hw.memsize")) / 1073741824.0
  var vm: VmStats
  var cnt = HOST_VM_INFO64_COUNT
  if host_statistics64(mach_host_self(), HOST_VM_INFO64, addr vm, addr cnt) == 0:
    let pages = float(vm.internal_page_count) - float(vm.purgeable_count) +
                float(vm.wire_count) + float(vm.compressor_page_count)
    result.memUsed = pages * page / 1073741824.0

  result.disk(if dirExists("/System/Volumes/Data"): "/System/Volumes/Data" else: "/")

  var boot: Timeval
  var bl = csize_t(sizeof(boot))
  if sysctlbyname("kern.boottime", addr boot, addr bl, nil, 0) == 0:
    result.uptime = max(0, int(epochTime()) - int(boot.tv_sec))

  let bat = service("AppleSmartBattery")
  if bat != 0:
    let cur = ioInt(bat, "CurrentCapacity")
    let mx = ioInt(bat, "MaxCapacity")
    if cur >= 0:
      result.battery = if mx > 100: int(cur * 100 div mx) else: int(cur)
      result.power =
        if ioInt(bat, "IsCharging") == 1: pwCharging
        elif ioInt(bat, "FullyCharged") == 1: pwFull
        elif ioInt(bat, "ExternalConnected") == 0: pwDischarging
        else: pwOther
    discard IOObjectRelease(bat)

  var brew, casks = 0
  for prefix in ["/opt/homebrew", "/usr/local"]:
    brew += countDirs(prefix / "Cellar")
    casks += countDirs(prefix / "Caskroom")
  let apps = countDirs("/Applications", ".app")
  result.souls = brew + casks + apps
  if brew > 0: result.pkgs.add $brew & " brew"
  if casks > 0: result.pkgs.add $casks & " casks"
  if apps > 0: result.pkgs.add $apps & " apps"

  result.load = loadAvg()
