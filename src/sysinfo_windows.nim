# Windows probe: the registry, a few kernel32/user32 calls and a process snapshot.
# Included by sysinfo.nim.

const
  WIN = "<windows.h>"
  RegSz = 0x0000_0002'u32          # RRF_RT_REG_SZ
  RegDword = 0x0000_0010'u32       # RRF_RT_REG_DWORD
  KeyRead = 0x0002_0019'u32
  NtKey = "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion"
  DisplayClass = "SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}\\"

type
  DWORD = culong                   # unsigned long: 32-bit on Windows, and clang wants the exact type
  HKEY {.importc, header: WIN.} = pointer
  ULargeInt {.importc: "ULARGE_INTEGER", header: WIN.} = object
    QuadPart: uint64
  MemStatus {.importc: "MEMORYSTATUSEX", header: WIN.} = object
    dwLength: uint32
    ullTotalPhys, ullAvailPhys: uint64
  PowerStatus {.importc: "SYSTEM_POWER_STATUS", header: WIN.} = object
    ACLineStatus, BatteryFlag, BatteryLifePercent: uint8
  DisplayDevice {.importc: "DISPLAY_DEVICEW", header: WIN.} = object
    cb: uint32
    DeviceName: array[32, uint16]
    StateFlags: uint32
  DevMode {.importc: "DEVMODEW", header: WIN.} = object
    dmSize: uint16
    dmPelsWidth, dmPelsHeight, dmDisplayFrequency: uint32
  ProcEntry {.importc: "PROCESSENTRY32W", header: "<tlhelp32.h>".} = object
    dwSize, th32ProcessID, th32ParentProcessID: uint32
    szExeFile: array[260, uint16]

var
  HKLM {.importc: "HKEY_LOCAL_MACHINE", header: WIN.}: pointer
  HKCU {.importc: "HKEY_CURRENT_USER", header: WIN.}: pointer
  ENUM_CURRENT_SETTINGS {.importc, header: WIN.}: DWORD

proc RegGetValueW(key: pointer; sub, val: ptr uint16; flags: DWORD; typ: ptr DWORD;
                  data: pointer; size: ptr DWORD): int32 {.importc, header: WIN.}
proc RegOpenKeyExW(key: pointer; sub: ptr uint16; opts, sam: DWORD; res: ptr HKEY): int32 {.importc, header: WIN.}
proc RegQueryInfoKeyW(key: pointer; cls: ptr uint16; clsLen, reserved, subKeys, maxSubLen,
                      maxClsLen, values, maxValNameLen, maxValLen, secDesc: ptr DWORD;
                      lastWrite: pointer): int32 {.importc, header: WIN.}
proc RegCloseKey(key: pointer): int32 {.importc, header: WIN.}
proc GlobalMemoryStatusEx(m: ptr MemStatus): int32 {.importc, header: WIN.}
proc GetSystemPowerStatus(p: ptr PowerStatus): int32 {.importc, header: WIN.}
proc GetTickCount64(): uint64 {.importc, header: WIN.}
proc GetDiskFreeSpaceExW(dir: ptr uint16; avail, total, free: ptr ULargeInt): int32 {.importc, header: WIN.}
proc EnumDisplayDevicesW(dev: ptr uint16; i: DWORD; dd: ptr DisplayDevice; flags: DWORD): int32 {.importc, header: WIN.}
proc EnumDisplaySettingsW(dev: ptr uint16; mode: DWORD; dm: ptr DevMode): int32 {.importc, header: WIN.}
proc CreateToolhelp32Snapshot(flags, pid: DWORD): pointer {.importc, header: "<tlhelp32.h>".}
proc Process32FirstW(h: pointer; e: ptr ProcEntry): int32 {.importc, header: "<tlhelp32.h>".}
proc Process32NextW(h: pointer; e: ptr ProcEntry): int32 {.importc, header: "<tlhelp32.h>".}
proc CloseHandle(h: pointer): int32 {.importc, header: WIN.}
proc GetCurrentProcessId(): DWORD {.importc, header: WIN.}

proc wide(s: string): seq[uint16] =
  ## UTF-8 → NUL-terminated UTF-16.
  var i = 0
  while i < s.len:
    var c = uint32(s[i])
    var extra = 0
    if c >= 0xF0: (c = c and 7; extra = 3)
    elif c >= 0xE0: (c = c and 15; extra = 2)
    elif c >= 0xC0: (c = c and 31; extra = 1)
    for _ in 1 .. extra:
      inc i
      if i < s.len: c = (c shl 6) or (uint32(s[i]) and 63)
    if c >= 0x10000:
      c -= 0x10000
      result.add uint16(0xD800 + (c shr 10)); result.add uint16(0xDC00 + (c and 0x3FF))
    else: result.add uint16(c)
    inc i
  result.add 0

proc narrow(w: openArray[uint16]): string =
  ## NUL-terminated UTF-16 → UTF-8.
  var i = 0
  while i < w.len and w[i] != 0:
    var c = uint32(w[i])
    if c in 0xD800'u32 .. 0xDBFF'u32 and i + 1 < w.len and
       w[i + 1] in 0xDC00'u16 .. 0xDFFF'u16:
      inc i
      c = 0x10000 + ((c - 0xD800) shl 10) + (uint32(w[i]) - 0xDC00)
    if c < 0x80: result.add char(c)
    elif c < 0x800:
      result.add char(0xC0 or (c shr 6)); result.add char(0x80 or (c and 63))
    elif c < 0x10000:
      result.add char(0xE0 or (c shr 12)); result.add char(0x80 or ((c shr 6) and 63))
      result.add char(0x80 or (c and 63))
    else:
      result.add char(0xF0 or (c shr 18)); result.add char(0x80 or ((c shr 12) and 63))
      result.add char(0x80 or ((c shr 6) and 63)); result.add char(0x80 or (c and 63))
    inc i

proc regStr(root: pointer; sub, name: string): string =
  var buf: array[512, uint16]
  var size = DWORD(sizeof(buf))
  var s = wide(sub)
  var n = wide(name)
  if RegGetValueW(root, addr s[0], addr n[0], RegSz, nil, addr buf[0], addr size) == 0:
    result = narrow(buf).strip()

proc regDword(root: pointer; sub, name: string): int64 =
  var v: DWORD
  var size = DWORD(sizeof(v))
  var s = wide(sub)
  var n = wide(name)
  if RegGetValueW(root, addr s[0], addr n[0], RegDword, nil, addr v, addr size) == 0: int64(v)
  else: -1

proc subkeyCount(root: pointer; sub: string): int =
  var h: HKEY
  var s = wide(sub)
  if RegOpenKeyExW(root, addr s[0], 0, KeyRead, addr h) != 0: return 0
  var n: DWORD
  if RegQueryInfoKeyW(h, nil, nil, nil, addr n, nil, nil, nil, nil, nil, nil, nil) == 0:
    result = int(n)
  discard RegCloseKey(h)

proc ancestors(): seq[string] =
  ## Executable names of our parent, grandparent, ... (lowercase).
  let snap = CreateToolhelp32Snapshot(2, 0)          # TH32CS_SNAPPROCESS
  if snap == nil or cast[int](snap) == -1: return
  var procs: seq[(DWORD, DWORD, string)]
  var e: ProcEntry
  e.dwSize = uint32(sizeof(ProcEntry))
  if Process32FirstW(snap, addr e) != 0:
    while true:
      procs.add (e.th32ProcessID, e.th32ParentProcessID, narrow(e.szExeFile).toLowerAscii)
      if Process32NextW(snap, addr e) == 0: break
  discard CloseHandle(snap)
  var pid = GetCurrentProcessId()
  for _ in 0 .. 8:
    var parent: DWORD = 0
    for (p, pp, _) in procs:
      if p == pid: parent = pp
    if parent == 0: break
    var found = false
    for (p, _, name) in procs:
      if p == parent: (result.add name; found = true)
    if not found: break
    pid = parent

proc probe*(): SysInfo =
  result = newSysInfo()
  result.user = getEnv("USERNAME", "victim")
  result.host = getEnv("COMPUTERNAME", "crypt")
  result.wm = "DWM"

  let build = regStr(HKLM, NtKey, "CurrentBuildNumber")
  var product = regStr(HKLM, NtKey, "ProductName")
  if product.len == 0: product = "Windows"
  if (try: parseInt(build) except ValueError: 0) >= 22000:
    product = product.replace("Windows 10", "Windows 11")  # the registry never got the memo
  let disp = regStr(HKLM, NtKey, "DisplayVersion")
  result.os = product & (if disp.len > 0: " " & disp else: "")
  let ubr = regDword(HKLM, NtKey, "UBR")
  result.kernel = "NT 10.0." & build & (if ubr >= 0: "." & $ubr else: "")

  let bios = "HARDWARE\\DESCRIPTION\\System\\BIOS"
  var vessel = regStr(HKLM, bios, "SystemFamily")
  if vessel.len < 4 or vessel.toLowerAscii in ["default string", "to be filled by o.e.m."]:
    vessel = regStr(HKLM, bios, "SystemManufacturer") & " " & regStr(HKLM, bios, "SystemProductName")
  result.vessel = vessel.strip()

  let cpuKey = "HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0"
  var cpu = regStr(HKLM, cpuKey, "ProcessorNameString")
  for junk in ["(R)", "(TM)", "(tm)", " CPU", " Processor"]: cpu = cpu.replace(junk, "")
  if "@" in cpu: cpu = cpu.split('@')[0]
  cpu = cpu.splitWhitespace.join(" ")
  if cpu.len == 0: cpu = "unknown"
  cpu.add " (" & getEnv("NUMBER_OF_PROCESSORS", "?") & ")"
  let mhz = regDword(HKLM, cpuKey, "~MHz")
  if mhz > 0: cpu.add " @ " & formatFloat(float(mhz) / 1000, ffDecimal, 2) & " GHz"
  result.cpu = cpu

  for n in 0 .. 9:
    let g = regStr(HKLM, DisplayClass & "000" & $n, "DriverDesc")
    if g.len > 0 and g notin result.gpus and not g.startsWith("Microsoft"):
      result.gpus.add g

  var dd: DisplayDevice
  for i in 0 .. 15:
    dd.cb = uint32(sizeof(DisplayDevice))
    if EnumDisplayDevicesW(nil, DWORD(i), addr dd, 0) == 0: break
    if (dd.StateFlags and 1) == 0: continue          # not attached to the desktop
    var dm: DevMode
    dm.dmSize = uint16(sizeof(DevMode))
    if EnumDisplaySettingsW(addr dd.DeviceName[0], ENUM_CURRENT_SETTINGS, addr dm) != 0:
      var s = $dm.dmPelsWidth & "x" & $dm.dmPelsHeight
      if dm.dmDisplayFrequency > 1: s.add " @ " & $dm.dmDisplayFrequency & "Hz"
      result.screens.add s

  # shell and terminal from the process tree
  let up = ancestors()
  for name in up:
    let sh = case name
      of "pwsh.exe": "PowerShell 7"
      of "powershell.exe": "Windows PowerShell"
      of "cmd.exe": "cmd"
      of "nu.exe": "nushell"
      of "bash.exe": "bash"
      of "zsh.exe": "zsh"
      of "fish.exe": "fish"
      else: ""
    if sh.len > 0: (result.shell = sh; break)
  if result.shell.len == 0: result.shell = "cmd"
  if getEnv("WT_SESSION").len > 0: result.term = "Windows Terminal"
  elif getEnv("TERM_PROGRAM").len > 0: result.term = getEnv("TERM_PROGRAM")
  else:
    for name in up:
      let t = case name
        of "windowsterminal.exe": "Windows Terminal"
        of "wezterm-gui.exe": "WezTerm"
        of "alacritty.exe": "Alacritty"
        of "code.exe": "VS Code"
        of "conemu64.exe", "conemu.exe": "ConEmu"
        else: ""
      if t.len > 0: (result.term = t; break)
  if result.term.len == 0: result.term = "conhost"

  var ms: MemStatus
  ms.dwLength = uint32(sizeof(MemStatus))
  if GlobalMemoryStatusEx(addr ms) != 0:
    result.memTotal = float(ms.ullTotalPhys) / 1073741824.0
    result.memUsed = float(ms.ullTotalPhys - ms.ullAvailPhys) / 1073741824.0

  var drive = wide(getEnv("SystemDrive", "C:") & "\\")
  var avail, total, free: ULargeInt
  if GetDiskFreeSpaceExW(addr drive[0], addr avail, addr total, addr free) != 0:
    result.diskTotal = float(total.QuadPart) / 1073741824.0
    result.diskUsed = float(total.QuadPart - free.QuadPart) / 1073741824.0

  result.uptime = int(GetTickCount64() div 1000)

  var ps: PowerStatus
  if GetSystemPowerStatus(addr ps) != 0 and ps.BatteryFlag != 128 and
     ps.BatteryFlag != 255 and ps.BatteryLifePercent <= 100:
    result.battery = int(ps.BatteryLifePercent)
    result.power =
      if (ps.BatteryFlag and 8) != 0: pwCharging
      elif ps.ACLineStatus == 0: pwDischarging
      elif ps.BatteryLifePercent == 100: pwFull
      else: pwOther

  let uninstall = "SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall"
  let programs = subkeyCount(HKLM, uninstall) + subkeyCount(HKCU, uninstall) +
                 subkeyCount(HKLM, "SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall")
  let scoop = max(0, countDirs(getEnv("SCOOP", getHomeDir() / "scoop") / "apps") - 1)
  let choco = countDirs(getEnv("ChocolateyInstall", "C:\\ProgramData\\chocolatey") / "lib")
  result.souls = programs + scoop + choco
  if programs > 0: result.pkgs.add $programs & " programs"
  if scoop > 0: result.pkgs.add $scoop & " scoop"
  if choco > 0: result.pkgs.add $choco & " choco"
