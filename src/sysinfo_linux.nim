# Linux probe: /proc, /sys, /etc/os-release, the pacman db and pci.ids. Included by sysinfo.nim.

proc keyVal(text, key: string): string =
  ## `KEY=value` or `key : value` lookup in a small text blob.
  var i = 0
  while i < text.len:
    var e = text.find('\n', i)
    if e < 0: e = text.len
    if e - i > key.len and text.continuesWith(key, i):
      let v = text[i + key.len ..< e].strip(chars = {' ', '\t', ':', '='})
      return v.strip(chars = {'"', '\''})
    i = e + 1

proc procStat(pid: int): (string, int) =
  ## (comm, ppid) of a process.
  let s = readSmall("/proc/" & $pid & "/stat", 512)
  let a = s.find('('); let b = s.rfind(')')
  if a < 0 or b < 0 or b + 2 >= s.len: return ("", 0)
  let rest = s[b + 2 .. ^1].split(' ')
  (s[a + 1 ..< b], (if rest.len > 1: (try: parseInt(rest[1]) except ValueError: 0) else: 0))

proc probe*(): SysInfo =
  result = newSysInfo()
  let (host, release) = unameParts()
  result.host = host
  result.kernel = "Linux " & release
  result.user = getEnv("USER", "victim")

  let osr = readSmall("/etc/os-release")
  var osName = osr.keyVal("PRETTY_NAME")
  if osName.len == 0: osName = osr.keyVal("NAME")
  if osName.len == 0: osName = "Linux"
  let osId = osr.keyVal("ID")

  var wm = getEnv("XDG_CURRENT_DESKTOP", getEnv("DESKTOP_SESSION"))
  if ':' in wm: wm = wm.split(':')[^1]
  let wayland = getEnv("WAYLAND_DISPLAY").len > 0 or getEnv("XDG_SESSION_TYPE") == "wayland"
  let shell = getEnv("SHELL", "sh").extractFilename

  var term = getEnv("TERM_PROGRAM")
  if term.len == 0:
    var (comm, pid) = procStat(getppid().int)
    for _ in 0 .. 6:
      if comm.len == 0 or comm notin ["bash", "zsh", "fish", "sh", "dash", "nu", "sudo", "su",
                     "doas", "login", "script", "tmux: server", "boofetch", "boo"]: break
      if pid <= 1: (comm = ""; break)
      (comm, pid) = procStat(pid)
    term = if comm.len > 0: comm else: getEnv("TERM", "tty")

  # one pass over the pacman db: count packages and pick up versions on the way
  let wanted = [osId, wm.toLowerAscii, shell, term.toLowerAscii]
  var versions: array[4, string]
  var pacman = 0
  for kind, name in walkDir("/var/lib/pacman/local", relative = true):
    if kind != pcDir: continue
    inc pacman
    let r = name.rfind('-')
    if r <= 0: continue
    let v = name.rfind('-', last = r - 1)
    if v <= 0: continue
    for k in 0 .. wanted.high:
      if wanted[k].len > 0 and v == wanted[k].len and name.startsWith(wanted[k]):
        versions[k] = name[v + 1 ..< r]
  if versions[0].len > 0: osName.add " " & versions[0]
  if versions[1].len > 0: wm.add " " & versions[1]
  if wayland and wm.len > 0: wm.add " (Wayland)"
  result.os = osName
  result.wm = wm
  result.shell = shell & (if versions[2].len > 0: " " & versions[2] else: "")
  result.term = term & (if versions[3].len > 0: " " & versions[3] else: "")

  var dpkg = 0
  if pacman == 0 and fileExists("/var/lib/dpkg/status"):   # Debian & friends
    for ln in lines("/var/lib/dpkg/status"):
      if ln == "Status: install ok installed": inc dpkg
  var flat = 0
  for base in ["/var/lib/flatpak", getHomeDir() / ".local/share/flatpak"]:
    flat += countDirs(base / "app") + countDirs(base / "runtime")
  let brew = countDirs("/home/linuxbrew/.linuxbrew/Cellar")
  result.souls = pacman + dpkg + flat + brew
  if pacman > 0: result.pkgs.add $pacman & " pacman"
  if dpkg > 0: result.pkgs.add $dpkg & " dpkg"
  if flat > 0: result.pkgs.add $flat & " flatpak"
  if brew > 0: result.pkgs.add $brew & " brew"

  # hardware
  var vessel = line1("/sys/class/dmi/id/product_version")
  if vessel.len < 4 or vessel.toLowerAscii in ["none", "to be filled by o.e.m.", "default string"]:
    vessel = line1("/sys/class/dmi/id/sys_vendor") & " " & line1("/sys/class/dmi/id/product_name")
  result.vessel = vessel.strip()

  var cpu = readSmall("/proc/cpuinfo", 2048).keyVal("model name")
  for junk in ["(R)", "(TM)", "(tm)", " CPU", " Processor"]: cpu = cpu.replace(junk, "")
  if "@" in cpu: cpu = cpu.split('@')[0]
  cpu = cpu.splitWhitespace.join(" ")
  if cpu.len == 0: cpu = "unknown"
  cpu.add " (" & $sysconf(SC_NPROCESSORS_ONLN) & ")"
  let khz = parseNum(line1("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq"))
  if khz > 0: cpu.add " @ " & formatFloat(khz / 1e6, ffDecimal, 2) & " GHz"
  result.cpu = cpu

  # GPUs: pci ids from sysfs, names from hwdata in a single streamed pass
  var gpuIds: seq[(string, string)]
  for n in 0 .. 7:
    let d = "/sys/class/drm/card" & $n & "/device/"
    let ven = line1(d & "vendor")
    let dev = line1(d & "device")
    if ven.len < 6 or dev.len < 6: continue
    gpuIds.add (ven[2 .. ^1].toLowerAscii, dev[2 .. ^1].toLowerAscii)
  var gpuNames = newSeq[string](gpuIds.len)
  for ids in ["/usr/share/hwdata/pci.ids", "/usr/share/misc/pci.ids"]:
    if gpuIds.len == 0 or not fileExists(ids): continue
    var vend = ""
    var left = gpuIds.len
    for ln in lines(ids):
      if ln.len < 6 or ln[0] == '#': continue
      if ln[0] != '\t':
        vend = ln[0 .. 3]
      elif ln[1] != '\t':
        for k, (v, d) in gpuIds:
          if gpuNames[k].len == 0 and v == vend and ln.continuesWith(d, 1):
            var nm = ln[6 .. ^1].strip()
            let a = nm.find('['); let b = nm.rfind(']')
            if a >= 0 and b > a: nm = nm[a + 1 ..< b]
            gpuNames[k] = nm
            dec left
        if left == 0: break
    break
  for k, (v, d) in gpuIds:
    let brand = case v
      of "10de": "NVIDIA "
      of "8086": "Intel "
      of "1002": "AMD "
      else: ""
    result.gpus.add brand & (if gpuNames[k].len > 0: gpuNames[k] else: v & ":" & d)

  for kind, name in walkDir("/sys/class/drm", relative = true):
    if '-' in name and name.startsWith("card") and
       line1("/sys/class/drm" / name / "status") == "connected":
      let m = line1("/sys/class/drm" / name / "modes")
      if m.len > 0: result.screens.add m

  let mi = readSmall("/proc/meminfo", 1024)
  let memT = max(1.0, parseNum(mi.keyVal("MemTotal")))
  let memA = parseNum(mi.keyVal("MemAvailable"))
  result.memTotal = memT / 1048576.0
  result.memUsed = (memT - memA) / 1048576.0

  result.disk("/")

  for n in 0 .. 3:
    let cap = line1("/sys/class/power_supply/BAT" & $n & "/capacity")
    if cap.len == 0: continue
    result.battery = int(parseNum(cap))
    result.power = case line1("/sys/class/power_supply/BAT" & $n & "/status")
      of "Charging": pwCharging
      of "Discharging": pwDischarging
      of "Full": pwFull
      else: pwOther
    break

  var best = 99
  for n in 0 .. 15:
    let h = "/sys/class/hwmon/hwmon" & $n & "/"
    let rank = ["coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz"].find(line1(h & "name"))
    if rank < 0 or rank >= best: continue
    let t = parseNum(line1(h & "temp1_input"))
    if t <= 0: continue
    best = rank
    result.tempC = int(t) div 1000

  result.load = loadAvg()
  result.uptime = int(parseNum(readSmall("/proc/uptime", 64)))
