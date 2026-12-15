## boofetch — an 80s horror system fetch.
##
## No child processes and no allocations in the frame loop. All system info comes
## from /proc, /sys and a few small files. Each frame is built in one reused buffer,
## lines that did not change are skipped, and the result goes out in one write().
##
## The left panel is a small falling-sand fluid sim: something (blood, slime,
## ectoplasm, ...) rains on a skull, weeps from its sockets and pools at the bottom.
## After the intro it keeps going quietly until you press a key.

import std/[os, posix, strutils, monotimes, times, math, termios]
from std/unicode import runeLenAt, Rune, add
from std/terminal import terminalWidth, terminalHeight

const
  Version = "0.2.0"
  IntroFps = 30
  IdleFps = 15
  NoColor = 0xFFFF_FFFF'u32        # "transparent": leave the terminal background

# ───────────────────────────── themes ─────────────────────────────────

type
  C = tuple[r, g, b: int]
  FieldId = enum
    fUser, fHost, fOs, fKernel, fUptime, fPkgs, fWm, fShell, fTerm, fCpu,
    fGpu1, fGpu2, fGpu3, fDisplay, fMem, fDisk, fBattery, fTemp, fPulse
  Theme = object
    name, desc, sep, heart, awake, termNote: string
    labels: array[FieldId, string]
    battery: array[4, string]      # charging, discharging, full, otherwise
    fever: array[3, string]        # < 50°C, < 75°C, hotter
    taglines: seq[string]
    titleTop, titleBot, wet, fresh, dry, boneTop, boneBot, boneRim,
      eyeLo, eyeHi, label, sepC, value, hot, flash: C
    viscosity: float32             # chance per step that a settled drop creeps sideways

const Themes = [
  Theme(name: "blood", desc: "80s slasher. The original.",
    sep: "†", heart: "♥", awake: "without sleep", termNote: "(it's terminal)",
    labels: [fUser: "VICTIM", fHost: "VESSEL", fOs: "CULT", fKernel: "CURSE",
      fUptime: "AWAKE", fPkgs: "SOULS", fWm: "DEMON", fShell: "HUSK",
      fTerm: "TERMINAL", fCpu: "BRAIN", fGpu1: "EYE", fGpu2: "OTHER EYE",
      fGpu3: "3RD EYE", fDisplay: "GAZE", fMem: "BLOOD", fDisk: "GRAVE",
      fBattery: "LIFE", fTemp: "FEVER", fPulse: "PULSE"],
    battery: ["feeding", "bleeding out", "gorged", "dormant"],
    fever: ["cold as the grave", "feverish", "BURNING"],
    taglines: @["THE CALL IS COMING FROM INSIDE THE KERNEL", "IT CAME FROM /dev/null",
      "IN THE TERMINAL, NO ONE CAN HEAR YOU SEGFAULT", "THEY LIVE... IN /proc",
      "EVERY ZOMBIE PROCESS WAS SOMEONE'S CHILD", "DON'T. RUN. AS. ROOT.",
      "$SOULS SOULS CLAIMED. ONE MORE WON'T HURT.",
      "WE'RE ALL OUT OF SWAP DOWN HERE, $USER", "SLEEP IS FOR THE UNPATCHED",
      "HE WHO READS THE MAN PAGE SHALL NOT RETURN"],
    titleTop: (236, 30, 42), titleBot: (104, 0, 10), wet: (255, 80, 80),
    fresh: (196, 10, 26), dry: (70, 2, 9), boneTop: (94, 56, 56), boneBot: (30, 12, 14),
    boneRim: (150, 92, 90), eyeLo: (110, 0, 14), eyeHi: (255, 18, 24),
    label: (168, 14, 28), sepC: (80, 10, 16), value: (206, 178, 178), hot: (240, 40, 50),
    flash: (210, 160, 156), viscosity: 0.4),

  Theme(name: "slime", desc: "Toxic waste, zombies, things in drums.",
    sep: "☣", heart: "☢", awake: "since the outbreak", termNote: "(no cure)",
    labels: [fUser: "PATIENT 0", fHost: "HOST", fOs: "STRAIN", fKernel: "MUTATION",
      fUptime: "INCUBATED", fPkgs: "INFECTED", fWm: "HIVE MIND", fShell: "CARRIER",
      fTerm: "TERMINAL", fCpu: "BRAAAINS", fGpu1: "EYEBALL", fGpu2: "SPARE EYE",
      fGpu3: "3RD EYE", fDisplay: "STARE", fMem: "OOZE", fDisk: "SPILL",
      fBattery: "ROT", fTemp: "GLOW", fPulse: "GROANS"],
    battery: ["regenerating", "rotting", "fully reanimated", "undead"],
    fever: ["dormant", "glowing", "MELTDOWN"],
    taglines: @["THEY'RE COMING TO COMPILE YOU", "BRAAAINS... AND ALSO RAM",
      "THE OUTBREAK STARTED IN node_modules", "$SOULS INFECTED. NO CURE IN THE REPOS.",
      "DON'T GET BITTEN BY A DANGLING POINTER", "AIM FOR THE HEAD: kill -9",
      "DO NOT OPEN THE DRUM, $USER"],
    titleTop: (160, 255, 70), titleBot: (20, 90, 10), wet: (220, 255, 150),
    fresh: (110, 220, 30), dry: (26, 64, 8), boneTop: (72, 82, 58), boneBot: (18, 24, 14),
    boneRim: (130, 150, 100), eyeLo: (40, 110, 0), eyeHi: (190, 255, 60),
    label: (90, 200, 40), sepC: (34, 76, 16), value: (196, 214, 184), hot: (160, 255, 70),
    flash: (220, 255, 200), viscosity: 0.22),

  Theme(name: "ectoplasm", desc: "Haunted house. Pale things that flow.",
    sep: "✧", heart: "♡", awake: "haunting this place", termNote: "(beyond the veil)",
    labels: [fUser: "MEDIUM", fHost: "MANOR", fOs: "SPIRIT", fKernel: "HEX",
      fUptime: "HAUNTING", fPkgs: "GHOSTS", fWm: "PRESENCE", fShell: "SHROUD",
      fTerm: "TERMINAL", fCpu: "PSYCHE", fGpu1: "VISION", fGpu2: "2ND SIGHT",
      fGpu3: "3RD EYE", fDisplay: "MIRROR", fMem: "ECTOPLASM", fDisk: "CRYPT",
      fBattery: "AURA", fTemp: "CHILL", fPulse: "HEARTBEAT"],
    battery: ["manifesting", "fading", "fully possessed", "lingering"],
    fever: ["icy presence", "lukewarm spirit", "HELLISH"],
    taglines: @["THERE'S A GHOST IN YOUR SHELL", "I SEE DEAD PROCESSES",
      "SOMETHING IS WRITING TO YOUR TTY. IT ISN'T YOU.", "DON'T LOOK BEHIND THE CURSOR",
      "THIS HOUSE HAS $SOULS GHOSTS. ALL OF THEM NEED UPDATES.",
      "THE CHILL YOU FEEL IS JUST THE FAN, $USER. PROBABLY."],
    titleTop: (214, 250, 255), titleBot: (40, 110, 160), wet: (240, 255, 255),
    fresh: (140, 236, 255), dry: (28, 58, 90), boneTop: (72, 82, 100), boneBot: (16, 20, 32),
    boneRim: (140, 160, 190), eyeLo: (60, 160, 200), eyeHi: (220, 255, 255),
    label: (96, 186, 226), sepC: (30, 62, 84), value: (204, 218, 228), hot: (170, 240, 255),
    flash: (230, 245, 255), viscosity: 0.75),

  Theme(name: "vhs", desc: "Video nasty. Neon, tape hiss, banned in 14 distros.",
    sep: "▶", heart: "●", awake: "and still rolling", termNote: "(rated X)",
    labels: [fUser: "STARRING", fHost: "FILMED ON", fOs: "STUDIO", fKernel: "CUT",
      fUptime: "RUNTIME", fPkgs: "CAST", fWm: "VFX", fShell: "SCRIPT",
      fTerm: "TERMINAL", fCpu: "SYNTH", fGpu1: "SCREEN", fGpu2: "SCREEN 2",
      fGpu3: "SCREEN 3", fDisplay: "FORMAT", fMem: "TAPE", fDisk: "ARCHIVE",
      fBattery: "POWER", fTemp: "HEAT", fPulse: "TRACKING"],
    battery: ["rewinding", "playing", "fully rewound", "paused"],
    fever: ["cool", "overheating VCR", "TAPE MELTING"],
    taglines: @["BE KIND. REWIND YOUR GIT HISTORY.", "UNRATED DIRECTOR'S CUT, NOW WITH MORE SEGFAULTS",
      "BANNED IN 14 DISTROS", "STRAIGHT TO VHS SINCE 1987",
      "TRACKING... TRACKING... PERMISSION DENIED", "A $USER PRODUCTION",
      "$SOULS EXTRAS. NONE OF THEM GOT PAID."],
    titleTop: (255, 90, 210), titleBot: (90, 20, 170), wet: (120, 240, 255),
    fresh: (255, 40, 170), dry: (60, 10, 72), boneTop: (82, 52, 104), boneBot: (20, 10, 34),
    boneRim: (150, 110, 190), eyeLo: (20, 120, 170), eyeHi: (90, 250, 255),
    label: (224, 56, 176), sepC: (84, 30, 116), value: (212, 192, 232), hot: (80, 236, 255),
    flash: (255, 220, 255), viscosity: 0.5),

  Theme(name: "eldritch", desc: "Cosmic horror. Purple ichor, too many eyes.",
    sep: "◉", heart: "◈", awake: "of dreaming", termNote: "(it's terminal)",
    labels: [fUser: "CULTIST", fHost: "SHRINE", fOs: "FAITH", fKernel: "SIGIL",
      fUptime: "DREAMING", fPkgs: "TOMES", fWm: "OLD GOD", fShell: "VESSEL",
      fTerm: "TERMINAL", fCpu: "MIND", fGpu1: "EYE", fGpu2: "MANY EYES",
      fGpu3: "MORE EYES", fDisplay: "ABYSS", fMem: "ICHOR", fDisk: "THE DEEP",
      fBattery: "SANITY", fTemp: "FERVOR", fPulse: "CHANT"],
    battery: ["returning", "slipping", "intact (for now)", "suspended"],
    fever: ["cold stars", "fevered dreams", "THE STARS ARE RIGHT"],
    taglines: @["THAT IS NOT DEAD WHICH CAN ETERNAL IDLE", "THE KERNEL DREAMS. DO NOT WAKE IT.",
      "$SOULS TOMES. NONE OF THEM IS THE MAN PAGE YOU NEED.", "IA! IA! sudo pacman -Syu!",
      "YOUR SANITY CHECK FAILED", "IT HAS SEEN YOUR DOTFILES, $USER"],
    titleTop: (196, 150, 255), titleBot: (50, 10, 110), wet: (230, 210, 255),
    fresh: (150, 60, 255), dry: (30, 8, 60), boneTop: (64, 52, 84), boneBot: (14, 10, 26),
    boneRim: (130, 110, 170), eyeLo: (120, 160, 20), eyeHi: (230, 255, 90),
    label: (146, 84, 236), sepC: (52, 26, 92), value: (204, 192, 224), hot: (220, 255, 110),
    flash: (240, 230, 255), viscosity: 0.35),

  Theme(name: "inferno", desc: "Hellfire. Lava that cools as it pools.",
    sep: "♨", heart: "♥", awake: "in the fire", termNote: "(it's terminal)",
    labels: [fUser: "SINNER", fHost: "PIT", fOs: "CIRCLE", fKernel: "PACT",
      fUptime: "BURNING", fPkgs: "DAMNED", fWm: "OVERLORD", fShell: "TORMENT",
      fTerm: "TERMINAL", fCpu: "FURNACE", fGpu1: "EYE", fGpu2: "OTHER EYE",
      fGpu3: "3RD EYE", fDisplay: "GLARE", fMem: "MAGMA", fDisk: "ASHES",
      fBattery: "SOUL", fTemp: "HEAT", fPulse: "PULSE"],
    battery: ["stoking", "smoldering", "ablaze", "embers"],
    fever: ["lukewarm (hell is disappointed)", "toasty", "HELLFIRE"],
    taglines: @["THE ROAD TO PROD IS PAVED WITH GOOD INTENTIONS",
      "ABANDON ALL HOPE, YE WHO git push --force", "$SOULS DAMNED. THE PIT HAS ROOM.",
      "IT'S NOT A BUG. IT'S ETERNAL PUNISHMENT.", "HELL IS OTHER PEOPLE'S CODE",
      "YOUR SEAT IS WARM, $USER"],
    titleTop: (255, 224, 96), titleBot: (190, 30, 0), wet: (255, 250, 200),
    fresh: (255, 168, 36), dry: (80, 8, 0), boneTop: (72, 46, 36), boneBot: (20, 10, 8),
    boneRim: (150, 96, 60), eyeLo: (160, 40, 0), eyeHi: (255, 230, 80),
    label: (240, 110, 20), sepC: (100, 30, 0), value: (232, 204, 172), hot: (255, 204, 60),
    flash: (255, 240, 200), viscosity: 0.3)]

proc findTheme(name: string): int =
  for i, t in Themes:
    if t.name == name.toLowerAscii: return i
  -1

# ───────────────────────────── tiny PRNG ──────────────────────────────

var rngState = 0x9E37_79B9'u32

proc rnd(): uint32 {.inline.} =
  var x = rngState
  x = x xor (x shl 13); x = x xor (x shr 17); x = x xor (x shl 5)
  rngState = x
  x

proc rndf(): float32 {.inline.} = float32(rnd() shr 8) / 16777216'f32
proc rndi(n: int): int {.inline.} = int(rnd() mod uint32(max(1, n)))
proc chance(p: float32): bool {.inline.} = rndf() < p
proc hsh(i: int): int {.inline.} = int((uint32(i) * 2654435761'u32) shr 27)  # 0..31

# ───────────────────────────── output buffer ──────────────────────────

var
  buf = newStringOfCap(1 shl 16)
  curFg, curBg = -1'i64

proc rgb(r, g, b: int): uint32 {.inline.} =
  (uint32(clamp(r, 0, 255)) shl 16) or (uint32(clamp(g, 0, 255)) shl 8) or
    uint32(clamp(b, 0, 255))

proc rgb(c: C): uint32 {.inline.} = rgb(c.r, c.g, c.b)

proc mixc(a, b: C; t: float32): uint32 =
  let t = clamp(t, 0'f32, 1'f32)
  rgb(a.r + int(float32(b.r - a.r) * t), a.g + int(float32(b.g - a.g) * t),
      a.b + int(float32(b.b - a.b) * t))

proc toC(c: uint32): C {.inline.} = (int(c shr 16), int((c shr 8) and 255), int(c and 255))
proc toward(c: uint32; t: float32; x: C): uint32 {.inline.} = mixc(c.toC, x, t)

proc addColor(c: uint32) =
  buf.addInt(int(c shr 16)); buf.add ';'
  buf.addInt(int((c shr 8) and 255)); buf.add ';'
  buf.addInt(int(c and 255)); buf.add 'm'

proc fg(c: uint32) =
  if int64(c) == curFg: return
  curFg = int64(c)
  buf.add "\e[38;2;"; addColor(c)

proc bg(c: uint32) =
  if int64(c) == curBg: return
  curBg = int64(c)
  buf.add "\e[48;2;"; addColor(c)

proc bgDef() =
  if curBg != -1: buf.add "\e[49m"; curBg = -1

proc flushBuf() =
  var off = 0
  while off < buf.len:
    let n = posix.write(1, addr buf[off], buf.len - off)
    if n <= 0:
      if errno == EINTR: continue
      break
    off += n
  buf.setLen(0)

# ───────────────────────────── system probes ──────────────────────────

proc readSmall(path: string; cap = 4096): string =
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

proc countDirs(path: string): int =
  for kind, _ in walkDir(path, relative = true):
    if kind in {pcDir, pcLinkToDir}: inc result

proc procStat(pid: int): (string, int) =
  ## (comm, ppid) of a process.
  let s = readSmall("/proc/" & $pid & "/stat", 512)
  let a = s.find('('); let b = s.rfind(')')
  if a < 0 or b < 0: return ("", 0)
  let rest = s[b + 2 .. ^1].split(' ')
  (s[a + 1 ..< b], (if rest.len > 1: parseInt(rest[1]) else: 0))

proc parseNum(s: string): float =
  try: parseFloat(s.strip.split(' ')[0]) except ValueError: 0.0

type
  Kind = enum kText, kBar, kPulse
  Field = object
    label, value: string
    kind: Kind
    pct: float32
    hot: bool

proc gib(kb: float): float = kb / 1048576.0
proc f1(x: float): string = formatFloat(x, ffDecimal, 1)

proc fmtUptime(sec: int; suffix: string): string =
  let d = sec div 86400
  let h = (sec mod 86400) div 3600
  let m = (sec mod 3600) div 60
  if d > 0: result.add $d & "d "
  if d > 0 or h > 0: result.add $h & "h "
  result.add $m & "m " & suffix

proc gather(th: Theme; user: var string; souls, bpm: var int): seq[Field] =
  var u: Utsname
  discard uname(u)
  let host = $cast[cstring](addr u.nodename[0])
  let kernel = $cast[cstring](addr u.release[0])
  user = getEnv("USER", "victim")

  # OS + desktop + shell + terminal (versions come from the pacman db scan)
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
      (comm, pid) = procStat(pid)
      if comm notin ["bash", "zsh", "fish", "sh", "dash", "nu", "sudo", "su",
                     "doas", "login", "script", "tmux: server", "boofetch", "boo"]: break
    term = if comm.len > 0: comm else: getEnv("TERM", "tty")

  # one pass over the pacman db: count souls and steal versions on the way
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
  var shellS = shell
  if versions[2].len > 0: shellS.add " " & versions[2]
  var termS = term
  if versions[3].len > 0: termS.add " " & versions[3]

  var flat = 0
  for base in ["/var/lib/flatpak", getHomeDir() / ".local/share/flatpak"]:
    flat += countDirs(base / "app") + countDirs(base / "runtime")
  let brew = countDirs("/home/linuxbrew/.linuxbrew/Cellar")
  souls = pacman + flat + brew
  var pk: seq[string]
  if pacman > 0: pk.add $pacman & " pacman"
  if flat > 0: pk.add $flat & " flatpak"
  if brew > 0: pk.add $brew & " brew"
  if pk.len == 0: pk.add "none... yet"

  # hardware
  var vessel = line1("/sys/class/dmi/id/product_version")
  if vessel.len < 4 or vessel.toLowerAscii in ["none", "to be filled by o.e.m.", "default string"]:
    vessel = line1("/sys/class/dmi/id/sys_vendor") & " " & line1("/sys/class/dmi/id/product_name")
  vessel = vessel.strip()

  var cpu = readSmall("/proc/cpuinfo", 2048).keyVal("model name")
  for junk in ["(R)", "(TM)", "(tm)", " CPU", " Processor"]: cpu = cpu.replace(junk, "")
  if "@" in cpu: cpu = cpu.split('@')[0]
  cpu = cpu.splitWhitespace.join(" ")
  cpu.add " (" & $sysconf(SC_NPROCESSORS_ONLN) & ")"
  let khz = parseNum(line1("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq"))
  if khz > 0: cpu.add " @ " & formatFloat(khz / 1e6, ffDecimal, 2) & " GHz"

  # GPUs: pci ids from sysfs, names from hwdata in a single streamed pass
  var gpuIds: seq[(string, string)]
  for n in 0 .. 7:
    let d = "/sys/class/drm/card" & $n & "/device/"
    let ven = line1(d & "vendor")
    let dev = line1(d & "device")
    if ven.len < 6 or dev.len < 6: continue
    gpuIds.add (ven[2 .. ^1].toLowerAscii, dev[2 .. ^1].toLowerAscii)
  var gpuNames = newSeq[string](gpuIds.len)
  if gpuIds.len > 0 and fileExists("/usr/share/hwdata/pci.ids"):
    var vend = ""
    var left = gpuIds.len
    for ln in lines("/usr/share/hwdata/pci.ids"):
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
  for k, (v, d) in gpuIds:
    let brand = case v
      of "10de": "NVIDIA "
      of "8086": "Intel "
      of "1002": "AMD "
      else: ""
    gpuNames[k] = brand & (if gpuNames[k].len > 0: gpuNames[k] else: v & ":" & d)

  var screens: seq[string]
  for kind, name in walkDir("/sys/class/drm", relative = true):
    if '-' in name and name.startsWith("card") and
       line1("/sys/class/drm" / name / "status") == "connected":
      let m = line1("/sys/class/drm" / name / "modes")
      if m.len > 0: screens.add m

  let mi = readSmall("/proc/meminfo", 1024)
  let memT = max(1.0, parseNum(mi.keyVal("MemTotal")))
  let memA = parseNum(mi.keyVal("MemAvailable"))
  let memPct = float32((memT - memA) / memT)

  var st: Statvfs
  var diskS = ""
  var diskPct = 0'f32
  if statvfs("/", st) == 0 and st.f_blocks > 0:
    let gb = float(st.f_frsize) / 1073741824.0
    let total = float(st.f_blocks) * gb
    let free = float(st.f_bavail) * gb
    let used = total - float(st.f_bfree) * gb
    diskPct = float32(used / max(1e-9, used + free))
    diskS = $int(used.round) & " / " & $int(total.round) & " GiB  " & $int(diskPct * 100) & "%"

  var life = ""
  for n in 0 .. 3:
    let cap = line1("/sys/class/power_supply/BAT" & $n & "/capacity")
    if cap.len == 0: continue
    let mood = case line1("/sys/class/power_supply/BAT" & $n & "/status")
      of "Charging": th.battery[0]
      of "Discharging": th.battery[1]
      of "Full": th.battery[2]
      else: th.battery[3]
    life = cap & "% " & mood
    break

  var fever = ""
  var best = 99
  for n in 0 .. 15:
    let h = "/sys/class/hwmon/hwmon" & $n & "/"
    let rank = ["coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz"].find(line1(h & "name"))
    if rank < 0 or rank >= best: continue
    let t = parseNum(line1(h & "temp1_input"))
    if t <= 0: continue
    best = rank
    let c = int(t) div 1000
    fever = $c & "°C " & (if c < 50: th.fever[0] elif c < 75: th.fever[1] else: th.fever[2])

  bpm = clamp(58 + int(parseNum(readSmall("/proc/loadavg", 64)) * 9), 50, 190)
  let up = int(parseNum(readSmall("/proc/uptime", 64)))

  template add(id: FieldId; v: string; k = kText; p = 0'f32; h = false) =
    if v.len > 0: result.add Field(label: th.labels[id], value: v, kind: k, pct: p, hot: h)

  add fUser, user & "@" & host, h = true
  add fHost, vessel
  add fOs, osName
  add fKernel, "Linux " & kernel
  add fUptime, fmtUptime(up, th.awake)
  add fPkgs, pk.join(" · ")
  add fWm, wm
  add fShell, shellS
  add fTerm, termS & " " & th.termNote
  add fCpu, cpu
  for k, g in gpuNames: add FieldId(ord(fGpu1) + min(k, 2)), g
  add fDisplay, screens.join(", ")
  add fMem, f1(gib(memT - memA)) & " / " & f1(gib(memT)) & " GiB  " &
            $int(memPct * 100) & "%", kBar, memPct
  if diskS.len > 0: add fDisk, diskS, kBar, diskPct
  add fBattery, life
  add fTemp, fever
  add fPulse, $bpm & " BPM", kPulse

# ───────────────────────────── the fluid canvas ───────────────────────

const
  cEmpty = 0'u8
  cBone = 1'u8     # skull: solid, stainable
  cVoid = 2'u8     # sockets, nose, mouth: solid, invisible
  cEye = 3'u8      # glowing pupil
  cFluid = 4'u8    # free-flowing particle
  cDrip = 5'u8     # stalactite hanging from a surface
  cGlyph = 6'u8    # title letter

type
  Drip = object
    x, y0, maxLen, emitY: int
    head, speed: float32
    tear, emitting, done: bool

  Stream = object
    x, start, stop: int

  Canvas = object
    w, h: int
    cell, age, stain, stamp: seq[uint8]
    floor: bool
    viscosity, emitRate: float32
    drips: seq[Drip]
    streams: seq[Stream]

proc newCanvas(w, h: int; floor: bool; viscosity: float32): Canvas =
  Canvas(w: w, h: h, floor: floor, viscosity: viscosity, emitRate: 0.4,
         cell: newSeq[uint8](w * h), age: newSeq[uint8](w * h),
         stain: newSeq[uint8](w * h), stamp: newSeq[uint8](w * h))

proc free(c: Canvas; x, y: int): bool {.inline.} =
  x >= 0 and x < c.w and y >= 0 and y < c.h and c.cell[y * c.w + x] == cEmpty

proc put(c: var Canvas; x, y: int) =
  if c.free(x, y):
    let i = y * c.w + x
    c.cell[i] = cFluid; c.age[i] = uint8(rndi(20))

proc move(c: var Canvas; a, b: int; tick: uint8) {.inline.} =
  c.cell[b] = cFluid; c.age[b] = c.age[a]; c.stamp[b] = tick
  c.cell[a] = cEmpty; c.age[a] = 0

proc stepSand(c: var Canvas; tick: uint8) =
  ## Bottom-up falling sand with viscosity: thick fluids creep sideways less.
  let ltr = (tick and 1) == 0
  for y in countdown(c.h - 1, 0):
    for k in 0 ..< c.w:
      let x = if ltr: k else: c.w - 1 - k
      let a = y * c.w + x
      if c.cell[a] != cFluid or c.stamp[a] == tick: continue
      if y == c.h - 1 and not c.floor:
        c.cell[a] = cEmpty; c.age[a] = 0
        continue
      if y + 1 < c.h and c.cell[a + c.w] == cBone and c.stain[a + c.w] == 0 and chance(0.15):
        c.stain[a + c.w] = 1                     # it soaks into what it touches
      if c.free(x, y + 1): c.move(a, a + c.w, tick); continue
      let d = if chance(0.5): 1 else: -1
      if c.free(x + d, y + 1): c.move(a, a + c.w + d, tick); continue
      if c.free(x - d, y + 1): c.move(a, a + c.w - d, tick); continue
      if chance(c.viscosity):
        if c.free(x + d, y): c.move(a, a + d, tick)
        elif c.free(x - d, y): c.move(a, a - d, tick)

proc stepDrips(c: var Canvas) =
  for d in c.drips.mitems:
    if d.emitting:
      if chance(c.emitRate): c.put(d.x, d.emitY)
      continue
    if d.done:
      if not d.tear and chance(0.02):          # a fat drop lets go
        c.put(d.x, d.y0 + d.maxLen)
      continue
    if d.speed <= 0: continue                  # not started yet
    d.speed = min(d.speed * 1.06 + 0.004, 0.7)
    d.head += d.speed
    let last = min(int(d.head), c.h - 1)
    for y in d.y0 .. last:
      let i = y * c.w + d.x
      case c.cell[i]
      of cEmpty:
        if d.tear:
          d.emitting = true; d.emitY = y
          break
        c.cell[i] = cDrip; c.age[i] = 0
      of cBone:
        if c.stain[i] == 0: c.stain[i] = 1
      of cDrip, cVoid, cGlyph: discard
      else:
        d.done = true
        break
    if not d.tear and (int(d.head) >= d.y0 + d.maxLen - 1 or int(d.head) >= c.h - 1):
      d.done = true
      d.maxLen = min(int(d.head), c.h - 1) - d.y0 + 1

proc evaporate(c: var Canvas; k: int) =
  ## A finished title drip dries up and vanishes, making room for a new one.
  let d = c.drips[k]
  for y in d.y0 ..< min(c.h, d.y0 + d.maxLen):
    if c.cell[y * c.w + d.x] == cDrip: c.cell[y * c.w + d.x] = cEmpty
  c.drips.del(k)

proc age(c: var Canvas; rate: int) =
  for i in 0 ..< c.cell.len:
    if c.cell[i] in {cFluid, cDrip}:
      c.age[i] = uint8(min(255, int(c.age[i]) + rate))
    if c.stain[i] > 0 and c.stain[i] < 200: inc c.stain[i]

# ───────────────────────────── art ────────────────────────────────────

const
  SkullW = 24
  SkullH = 26
  # left half of the skull; the right half is mirrored.  # bone, v void, e eye
  SkullHalf = [
    "........####", ".....#######", "...#########", "..##########",
    ".###########", ".###########", "############", "############",
    "###vvvvv####", "##vvvvvvv###", "##vvvevvv###", "##vvvevvv###",
    "##vvvvvvv###", "###vvvvv####", ".#########vv", ".########vvv",
    "..#######vvv", "..#########v", "...#########", "....########",
    "....#v#v#v##", "....vvvvvvvv", ".....#v#v#v#", ".....#######",
    "......######", "........####"]

proc glyph(ch: char): seq[string] =
  ## A chunky 7-row pixel font, two-pixel strokes. Unknown characters become spaces.
  case ch
  of 'A': @[".####.", "##..##", "##..##", "######", "##..##", "##..##", "##..##"]
  of 'B': @["#####.", "##..##", "##..##", "#####.", "##..##", "##..##", "#####."]
  of 'C': @[".#####", "##....", "##....", "##....", "##....", "##....", ".#####"]
  of 'D': @["#####.", "##..##", "##..##", "##..##", "##..##", "##..##", "#####."]
  of 'E': @["######", "##....", "##....", "#####.", "##....", "##....", "######"]
  of 'F': @["######", "##....", "##....", "#####.", "##....", "##....", "##...."]
  of 'G': @[".#####", "##....", "##....", "##.###", "##..##", "##..##", ".####."]
  of 'H': @["##..##", "##..##", "##..##", "######", "##..##", "##..##", "##..##"]
  of 'I': @["######", "..##..", "..##..", "..##..", "..##..", "..##..", "######"]
  of 'J': @["....##", "....##", "....##", "....##", "##..##", "##..##", ".####."]
  of 'K': @["##..##", "##.##.", "####..", "###...", "####..", "##.##.", "##..##"]
  of 'L': @["##....", "##....", "##....", "##....", "##....", "##....", "######"]
  of 'M': @["##...##", "###.###", "#######", "##.#.##", "##...##", "##...##", "##...##"]
  of 'N': @["##..##", "###.##", "######", "##.###", "##..##", "##..##", "##..##"]
  of 'O': @[".####.", "##..##", "##..##", "##..##", "##..##", "##..##", ".####."]
  of 'P': @["#####.", "##..##", "##..##", "#####.", "##....", "##....", "##...."]
  of 'Q': @[".####.", "##..##", "##..##", "##..##", "##.###", "##..##", ".###.#"]
  of 'R': @["#####.", "##..##", "##..##", "#####.", "####..", "##.##.", "##..##"]
  of 'S': @[".#####", "##....", "##....", ".####.", "....##", "....##", "#####."]
  of 'T': @["######", "..##..", "..##..", "..##..", "..##..", "..##..", "..##.."]
  of 'U': @["##..##", "##..##", "##..##", "##..##", "##..##", "##..##", ".####."]
  of 'V': @["##..##", "##..##", "##..##", "##..##", "##..##", ".####.", "..##.."]
  of 'W': @["##...##", "##...##", "##...##", "##.#.##", "#######", "###.###", "##...##"]
  of 'X': @["##..##", "##..##", ".####.", "..##..", ".####.", "##..##", "##..##"]
  of 'Y': @["##..##", "##..##", "##..##", ".####.", "..##..", "..##..", "..##.."]
  of 'Z': @["######", "....##", "...##.", "..##..", ".##...", "##....", "######"]
  of '!': @["##", "##", "##", "##", "##", "..", "##"]
  of '0'..'9':
    const D = [
      [".####.", "##..##", "##.###", "######", "###.##", "##..##", ".####."],
      ["..##..", ".###..", "..##..", "..##..", "..##..", "..##..", "######"],
      [".####.", "##..##", "....##", "...##.", "..##..", ".##...", "######"],
      ["#####.", "....##", "....##", ".####.", "....##", "....##", "#####."],
      ["##..##", "##..##", "##..##", "######", "....##", "....##", "....##"],
      ["######", "##....", "#####.", "....##", "....##", "##..##", ".####."],
      [".####.", "##....", "#####.", "##..##", "##..##", "##..##", ".####."],
      ["######", "....##", "...##.", "..##..", "..##..", "..##..", "..##.."],
      [".####.", "##..##", "##..##", ".####.", "##..##", "##..##", ".####."],
      [".####.", "##..##", "##..##", ".#####", "....##", "....##", ".####."]]
    @(D[ord(ch) - ord('0')])
  else: @["...", "...", "...", "...", "...", "...", "..."]

proc titleWidth(text: string): int =
  for ch in text: result += glyph(ch)[0].len + 1
  result += 1                                   # 1px margin each side, minus last gap

# ───────────────────────────── scene ──────────────────────────────────

const
  TitleRows = 7
  BodyRows = 17
  SkullCols = 30
  SkullX = 3
  SkullY = 4
  Scramble = ["▓", "▒", "░", "╳", "#", "%", "&", "@", "$", "?", "!", "§", "Ж", "Ψ", "†"]
  # rows of the ECG trace, 0 = top: baseline 2, P bump, QRS spike, T wave
  Ecg = [2, 2, 1, 1, 2, 2, 2, 3, 0, 0, 3, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2]

type
  Scene = object
    th: Theme
    title, skull: Canvas
    fields: seq[Field]
    tagline, titleText: string
    bpm, valMax, frame, lines: int
    time, eyePhase: float
    showSkull, showTitle, idle, done: bool
    flash, k: float32         # k: timeline scale (short intros reveal faster)
    glitchRow, glitchPos, glitchLeft: int
    lastHash: seq[uint64]

proc newScene(th: Theme; titleText: string; fields: seq[Field]; user: string;
              souls, bpm, width, frames: int): Scene =
  result.th = th
  result.titleText = titleText
  result.fields = fields
  result.bpm = bpm
  result.glitchRow = -1
  result.showSkull = width >= 82
  result.showTitle = width >= titleWidth(titleText) + 4
  result.k = clamp(float32(frames) / 84'f32, 0.2'f32, 1'f32)
  result.lines = (if result.showTitle: TitleRows + 1 else: 2) + max(BodyRows, fields.len) + 2
  result.lastHash = newSeq[uint64](result.lines)
  let infoCol = 2 + (if result.showSkull: SkullCols + 2 else: 0)
  result.valMax = max(12, width - infoCol - 13)
  result.tagline = th.taglines[rndi(th.taglines.len)].replace("$SOULS", $souls)
                                                    .replace("$USER", user.toUpperAscii)

  # title: dripping letters
  result.title = newCanvas(titleWidth(titleText), TitleRows * 2, floor = false, th.viscosity)
  var x0 = 1
  for ch in titleText:
    let g = glyph(ch)
    for y in 0 .. 6:
      for x in 0 ..< g[y].len:
        if g[y][x] == '#': result.title.cell[(y + 1) * result.title.w + x0 + x] = cGlyph
    x0 += g[0].len + 1

  # skull: sand box with a floor
  result.skull = newCanvas(SkullCols, BodyRows * 2, floor = true, th.viscosity)
  for r, half in SkullHalf:
    for col in 0 ..< SkullW:
      let ch = if col < 12: half[col] else: half[SkullW - 1 - col]
      let t = case ch
        of '#': cBone
        of 'v': cVoid
        of 'e': cEye
        else: cEmpty
      if t != cEmpty: result.skull.cell[(SkullY + r) * SkullCols + SkullX + col] = t
  let k = result.k
  for (x, s, len) in [(SkullX + 12, 4, 34), (SkullX + 7, 10, 28), (SkullX + 17, 16, 30)]:
    result.skull.streams.add Stream(x: x, start: int(float32(s) * k),
                                    stop: int(float32(s + len) * k))
  for ex in [SkullX + 5, SkullX + SkullW - 1 - 5]:  # tears from both sockets
    result.skull.drips.add Drip(x: ex, y0: SkullY + 14, maxLen: 99, tear: true,
                                head: float32(SkullY + 14), speed: 0)

proc revealY(s: Scene; x: int): float32 =
  float32(s.frame) * 0.75'f32 / s.k - float32(hsh(x * 7) and 3) + 1

proc update(s: var Scene; dt: float) =
  let f = s.frame
  s.time += dt
  s.eyePhase += dt * (if s.idle: 2.4 else: 6.6)

  # title: once a column has filled, its edges start to drip
  if s.showTitle:
    var live = 0
    for d in s.title.drips:
      if not d.done: inc live
    if live < (if s.idle: 2 else: 6) and chance(if s.idle: 0.05 else: 0.45):
      let x = rndi(s.title.w)
      for y in countdown(7, 1):
        let i = y * s.title.w + x
        if s.title.cell[i] == cGlyph:
          if y == 7 and s.revealY(x) > 9:            # baseline only: keeps letters legible
            var dup = false
            for d in s.title.drips: dup = dup or d.x == x
            if not dup:
              let room = s.title.h - (y + 1)
              let len = if chance(0.3): room else: 1 + rndi(max(1, room - 1))
              s.title.drips.add Drip(x: x, y0: y + 1, maxLen: len,
                                     head: float32(y + 1), speed: 0.03 + rndf() * 0.05)
          break
    if s.idle and s.title.drips.len > 0 and chance(0.012):
      let k = rndi(s.title.drips.len)
      if s.title.drips[k].done: s.title.evaporate(k)
    s.title.stepDrips()
    s.title.stepSand(uint8((f * 2) mod 250 + 1))
    if not s.idle or f mod 8 == 0: s.title.age(2)

  if s.showSkull:
    var c = addr s.skull
    for st in c.streams:
      if f >= st.start and f < st.stop and chance(0.85): c[].put(st.x + rndi(2), 0)
    if s.idle and chance(0.05):                     # drip... drip... from the ceiling
      c[].put(c.streams[rndi(c.streams.len)].x, 0)
    if f == int(14 * s.k):
      for d in c.drips.mitems: d.speed = 0.06
    c.emitRate = if s.idle: 0.08 else: 0.4
    c[].stepDrips()
    for sub in 0 .. (if s.idle: 0 else: 1): c[].stepSand(uint8((f * 2 + sub) mod 250 + 1))
    if not s.idle or f mod 8 == 0: c[].age(3)
    # the floor drinks, so the pool never fills the frame
    var pool = 0
    for x in 0 ..< c.w:
      if c.cell[(c.h - 4) * c.w + x] == cFluid: inc pool
    if pool > c.w div 2:
      for x in 0 ..< c.w:
        let i = (c.h - 1) * c.w + x
        if c.cell[i] == cFluid and chance(0.3): c.cell[i] = cEmpty

  # lightning: twice in the intro, then now and then
  if f == int(26 * s.k) or f == int(54 * s.k): s.flash = 1
  elif s.idle and chance(0.003): s.flash = 0.8
  else: s.flash *= 0.55

  # in idle, a letter of the readout glitches for a moment
  if s.glitchLeft > 0: dec s.glitchLeft
  else:
    s.glitchRow = -1
    if s.idle and chance(0.02):
      s.glitchRow = rndi(s.fields.len); s.glitchPos = rndi(24); s.glitchLeft = 2

# ───────────────────────────── rendering ──────────────────────────────

proc fluidCol(s: Scene; age: uint8; i: int): uint32 {.inline.} =
  let v = float32(hsh(i) - 16) / 160'f32
  mixc(s.th.fresh, s.th.dry, float32(age) / 255'f32 + v)

proc pixel(s: Scene; c: Canvas; x, y: int): uint32 =
  let i = y * c.w + x
  let th = s.th
  case c.cell[i]
  of cEmpty, cVoid: NoColor
  of cFluid:
    var col = s.fluidCol(c.age[i], i)
    if y > 0 and c.cell[i - c.w] == cEmpty: col = col.toward(0.28, th.wet)        # wet surface
    elif y > 1 and c.cell[i - 2 * c.w] == cFluid: col = col.toward(0.25, (10, 0, 2)) # depth
    col.toward(s.flash * 0.3, th.wet)
  of cDrip:
    let tip = y + 1 >= c.h or c.cell[i + c.w] != cDrip
    let col = s.fluidCol(c.age[i], i)
    if tip: col.toward(0.35, th.wet) else: col
  of cGlyph:
    let ry = s.revealY(x)
    if float32(y) > ry: return NoColor
    var col = mixc(th.titleTop, th.titleBot, float32(y - 1) / 6'f32)
    if float32(y) > ry - 1.5: col = col.toward(0.45, th.wet)                      # wet front
    col.toward(s.flash * 0.55, th.flash)
  of cBone:
    if c.stain[i] > 0: return s.fluidCol(uint8(min(255, int(c.stain[i]) + 30)), i)
    var col = mixc(th.boneTop, th.boneBot, float32(y - SkullY) / float32(SkullH))
    if x == 0 or c.cell[i - 1] in {cEmpty, cFluid}: col = col.toward(0.3, th.boneRim)
    elif x == c.w - 1 or c.cell[i + 1] in {cEmpty, cFluid}: col = col.toward(0.4, (6, 2, 2))
    let fade = clamp(float32(s.frame) / (12'f32 * s.k), 0'f32, 1'f32)
    col = mixc((0, 0, 0), col.toC, fade)
    col.toward(s.flash * 0.5, th.flash)
  of cEye:
    let p = 0.5'f32 + 0.5'f32 * sin(float32(s.eyePhase))
    mixc(th.eyeLo, th.eyeHi, p).toward(s.flash, (255, 255, 255))
  else: NoColor

proc putCanvasRow(s: Scene; c: Canvas; row: int) =
  for x in 0 ..< c.w:
    let top = s.pixel(c, x, row * 2)
    let bot = if row * 2 + 1 < c.h: s.pixel(c, x, row * 2 + 1) else: NoColor
    if top == NoColor and bot == NoColor:
      bgDef(); buf.add ' '
    elif bot == NoColor:
      fg(top); bgDef(); buf.add "▀"
    elif top == NoColor:
      fg(bot); bgDef(); buf.add "▄"
    elif top == bot:
      fg(top); buf.add "█"
    else:
      fg(top); bg(bot); buf.add "▀"
  bgDef()

proc putText(s: Scene; v: string; shown, noise: int; col: uint32; limit: int; glitchAt = -1) =
  ## First `shown` runes of v, then `noise` runes of static, capped at `limit`.
  var i, n = 0
  while i < v.len and n < limit:
    let l = runeLenAt(v, i)
    if n == limit - 1 and i + l < v.len:
      fg(col); buf.add "…"; return
    if n < shown and n != glitchAt:
      fg(col)
      for j in i ..< i + l: buf.add v[j]
    elif n < shown + noise or n == glitchAt:
      fg(mixc(s.th.sepC, s.th.hot, rndf()))
      buf.add Scramble[rndi(Scramble.len)]
    else: return
    i += l; inc n

proc putField(s: Scene; f: Field; row: int) =
  let th = s.th
  let t = if s.done: 999'f32 else: float32(s.frame) - float32(6 + row * 3) * s.k
  if t < 0: return
  fg(if t < 1.5: rgb(th.wet) else: rgb(th.label))     # labels flash as they appear
  buf.add "\e[1m"; buf.add f.label; buf.add "\e[22m"
  for _ in f.label.len .. 9: buf.add ' '
  fg(rgb(th.sepC)); buf.add th.sep; buf.add ' '
  let shown = int(t * 4)
  let valCol = rgb(if f.hot: th.hot else: th.value)
  let glitch = if s.glitchRow == row: s.glitchPos else: -1
  case f.kind
  of kText:
    s.putText(f.value, shown, 3, valCol, s.valMax, glitch)
  of kBar:
    const W = 14
    let fill = int(round(f.pct * W * clamp(t / 10, 0, 1)))
    for b in 0 ..< W:
      if b < fill:
        fg(mixc(th.dry, th.fresh, float32(b) / W).toward(float32(b) / W * 0.3, th.wet))
        buf.add "█"
      else:
        fg(mixc((0, 0, 0), th.sepC, 0.75)); buf.add "░"
    buf.add ' '
    s.putText(f.value, shown, 3, valCol, s.valMax - W - 1, glitch)
  of kPulse:
    # braille ECG trace: 2 dots wide and 4 tall per char, scrolling at 30 dots/s
    const W = 16
    const Bits = [[0x01, 0x02, 0x04, 0x40], [0x08, 0x10, 0x20, 0x80]]
    let period = 1800.0 / float(s.bpm)
    proc ecg(x: int): int =
      let ph = (float(x) mod period) / period
      Ecg[min(Ecg.high, int(ph * float(Ecg.len)))]
    let x0 = int(s.time * 30)
    var prev = ecg(x0 - 1)
    for b in 0 ..< W:
      var bits = 0
      for half in 0 .. 1:
        let y = ecg(x0 + b * 2 + half)
        for yy in min(y, prev) .. max(y, prev): bits = bits or Bits[half][yy]
        prev = y
      fg(mixc(th.dry, th.fresh, float32(b) / W).toward(float32(b) / W * 0.5, th.wet))
      buf.add Rune(0x2800 + bits)
    fg(if prev == 0: rgb(th.hot) else: rgb(th.sepC))
    buf.add ' '; buf.add th.heart; buf.add ' '
    s.putText(f.value, shown, 3, valCol, s.valMax - W - 3)

proc beginLine(pad: string): int =
  result = buf.len
  curFg = -2; curBg = -2                        # every line sets its own colors
  buf.add '\r'; buf.add pad

proc endLine(s: var Scene; line, mark: int) =
  ## Lines identical to last frame are dropped: the cursor just moves on.
  buf.add "\e[K\e[0m"
  var h = 1469598103934665603'u64
  for i in mark ..< buf.len: h = (h xor uint64(buf[i])) * 1099511628211'u64
  if h == s.lastHash[line]: buf.setLen(mark)
  else: s.lastHash[line] = h
  buf.add '\n'

proc compose(s: var Scene; first: bool) =
  if not first:
    buf.add "\e["; buf.addInt(s.lines); buf.add 'A'
  let pad = if s.flash > 0.6: "   " else: "  "    # the frame jolts on lightning
  var line = 0
  if s.showTitle:
    for r in 0 ..< TitleRows:
      let m = beginLine(pad); s.putCanvasRow(s.title, r); s.endLine(line, m); inc line
  else:
    let m = beginLine(pad)
    fg(rgb(s.th.hot)); buf.add "\e[1m"
    for i, ch in s.titleText:
      if i > 0: buf.add ' '
      buf.add ch
    s.endLine(line, m); inc line
  let m0 = beginLine(""); s.endLine(line, m0); inc line
  let body = max(BodyRows, s.fields.len)
  let off = (body - s.fields.len) div 2
  for r in 0 ..< body:
    let m = beginLine(pad)
    if s.showSkull:
      if r < BodyRows: s.putCanvasRow(s.skull, r)
      else:
        for _ in 0 ..< SkullCols: buf.add ' '
      buf.add "  "
    let fi = r - off
    if fi >= 0 and fi < s.fields.len: s.putField(s.fields[fi], fi)
    s.endLine(line, m); inc line
  let m1 = beginLine(""); s.endLine(line, m1); inc line
  # palette + tagline, revealed last
  let m2 = beginLine(pad)
  let t = if s.done: 999'f32 else: float32(s.frame) - float32(8 + s.fields.len * 3) * s.k
  if t >= 0:
    for n in 0 .. 7:
      if float32(n) <= t * 2:
        fg(mixc((0, 0, 0), s.th.fresh, 0.15 + float32(n) / 8).toward(
          max(0'f32, float32(n) - 5) / 4, s.th.wet))
        buf.add "███"
    buf.add "  \e[3m"
    s.putText(s.tagline, int(t * 3), 4, mixc(s.th.sepC, s.th.label, 0.5), 999)
  s.endLine(line, m2)

# ───────────────────────────── terminal plumbing ──────────────────────

var
  origTio: Termios
  rawOn = false
  gotWinch = false

proc rawMode() =
  if tcGetAttr(0, addr origTio) != 0: return
  var t = origTio
  t.c_lflag = t.c_lflag and not (ICANON or ECHO)
  t.c_cc[VMIN] = 0.char
  t.c_cc[VTIME] = 0.char
  rawOn = tcSetAttr(0, TCSANOW, addr t) == 0

proc cookedMode() =
  if rawOn:
    discard tcSetAttr(0, TCSANOW, addr origTio)
    rawOn = false

proc keyWithin(ms: int): int =
  ## Wait up to `ms` for a keypress and swallow it: 1 key, 0 timeout, -1 stdin closed.
  var p = TPollfd(fd: 0, events: POLLIN)
  if poll(addr p, 1, ms.cint) > 0:
    if (p.revents and POLLIN) == 0: return -1
    var junk: array[64, char]
    return if posix.read(0, addr junk[0], junk.len) > 0: 1 else: -1

proc onInterrupt() {.noconv.} =
  cookedMode()
  const bye = "\e[0m\e[?25h"
  discard posix.write(1, bye.cstring, bye.len)
  quit(130)

var SIGWINCH {.importc, header: "<signal.h>".}: cint
proc onWinch(sig: cint) {.noconv.} = gotWinch = true

# ───────────────────────────── main ───────────────────────────────────

proc configPath(): string =
  getEnv("XDG_CONFIG_HOME", getHomeDir() / ".config") / "boofetch" / "config"

proc usage() =
  var names: seq[string]
  for t in Themes: names.add t.name
  echo "boofetch " & Version & " — system info, served cursed\n\n" &
    "  -t, --theme NAME    " & names.join(", ") & ", or random\n" &
    "      --themes        show every theme\n" &
    "      --title TEXT    what bleeds at the top (default BOOFETCH)\n" &
    "  -d, --duration SEC  length of the intro (default 2.8)\n" &
    "  -1, --once          stop after the intro instead of idling until a key\n" &
    "  -s, --static        no animation, just the final frame (automatic when piped)\n" &
    "  -h, --help          this\n" &
    "  -v, --version       version\n\n" &
    "Config: " & configPath() & "  (theme = slime, title = ..., duration = 2, idle = false)\n" &
    "Env:    BOOFETCH_THEME"

proc showThemes(current: int) =
  for i, th in Themes:
    buf.add (if i == current: "▸ " else: "  ")
    for n in 0 .. 7:
      fg(mixc((0, 0, 0), th.fresh, 0.15 + float32(n) / 8).toward(
        max(0'f32, float32(n) - 5) / 4, th.wet))
      buf.add "██"
    curFg = -2
    fg(rgb(th.hot)); buf.add "\e[1m  "; buf.add th.name.alignLeft(11); buf.add "\e[22m"
    fg(rgb(th.value)); buf.add th.desc.alignLeft(53)
    fg(rgb(th.label)); buf.add "\e[1m"; buf.add th.labels[fUser]; buf.add "\e[22m "
    fg(rgb(th.sepC)); buf.add th.sep; buf.add ' '
    fg(rgb(th.label)); buf.add th.labels[fMem]
    buf.add "\e[0m\n"
    curFg = -1; curBg = -1
  buf.add "\nset one with:  boofetch -t NAME   or   echo 'theme = NAME' > " & configPath() & "\n"
  flushBuf()

proc main() =
  var
    animate = isatty(1) == 1
    idleOn = true
    secs = 2.8
    themeName = "blood"
    title = "BOOFETCH"
    listThemes = false

  # config file, then environment, then flags
  for raw in readSmall(configPath()).splitLines:
    let ln = raw.split('#')[0]
    let eq = ln.find('=')
    if eq < 0: continue
    let key = ln[0 ..< eq].strip.toLowerAscii
    let val = ln[eq + 1 .. ^1].strip.strip(chars = {'"', '\''})
    case key
    of "theme": themeName = val
    of "title": title = val
    of "duration": secs = max(0.3, parseNum(val))
    of "idle": idleOn = val.toLowerAscii notin ["false", "no", "off", "0"]
    else: discard
  if getEnv("BOOFETCH_THEME").len > 0: themeName = getEnv("BOOFETCH_THEME")

  var i = 1
  proc arg(): string =
    inc i
    if i > paramCount(): (usage(); quit(2))
    paramStr(i)
  while i <= paramCount():
    case paramStr(i)
    of "-s", "--static": animate = false
    of "-1", "--once": idleOn = false
    of "-t", "--theme": themeName = arg()
    of "--title": title = arg()
    of "--themes": listThemes = true
    of "-d", "--duration": secs = max(0.3, parseNum(arg()))
    of "-h", "--help": usage(); quit(0)
    of "-v", "--version": echo "boofetch ", Version; quit(0)
    else: usage(); quit(2)
    inc i

  rngState = uint32(getMonoTime().ticks and 0x7FFF_FFFF) xor uint32(getpid()) or 1
  var ti = if themeName.toLowerAscii == "random": rndi(Themes.len) else: findTheme(themeName)
  if ti < 0:
    stderr.writeLine "boofetch: no theme called '" & themeName & "' (try --themes)"
    ti = 0
  if listThemes: showThemes(ti); return
  let th = Themes[ti]
  title = title.toUpperAscii
  if title.len == 0: title = "BOOFETCH"

  var user: string
  var souls, bpm: int
  let fields = gather(th, user, souls, bpm)
  let frames = int(secs * IntroFps)
  let width = if animate: terminalWidth() else: 100
  var s = newScene(th, title, fields, user, souls, bpm, width, frames)

  if animate and terminalHeight() <= s.lines: animate = false   # no room to animate in place

  if not animate:
    for f in 0 ..< max(frames, 84):
      s.frame = f; s.update(1 / IntroFps)
    s.flash = 0; s.done = true
    s.compose(first = true)
    flushBuf()
    return

  var keys = isatty(0) == 1
  if not keys: idleOn = false                   # nobody could stop it
  if keys: rawMode()
  setControlCHook(onInterrupt)
  discard signal(SIGWINCH, onWinch)
  buf.add "\e[?25l"
  for _ in 0 ..< s.lines: buf.add '\n'
  buf.add "\e["; buf.addInt(s.lines); buf.add 'A'
  flushBuf()

  var next = getMonoTime()
  var f = 0
  while true:
    s.frame = f
    s.idle = f >= frames
    let fps = if s.idle: IdleFps else: IntroFps
    s.update(1 / fps)
    let last = not idleOn and f == frames - 1
    if last: (s.flash = 0; s.done = true)
    s.compose(first = f == 0)
    flushBuf()
    if last or gotWinch: break
    inc f
    next = next + initDuration(nanoseconds = 1_000_000_000 div fps)
    let wait = max(0, int((next - getMonoTime()).inMilliseconds))
    let key = if keys: keyWithin(wait) else: 0
    if key == 1:
      s.flash = 0; s.done = true                 # any key: settle on the final frame
      s.compose(first = false)
      flushBuf()
      break
    if key == -1:                                # stdin went away: finish the intro, then stop
      keys = false
      idleOn = false
      if f >= frames: (s.flash = 0; s.done = true; s.compose(false); flushBuf(); break)
    if not keys: sleep(wait)
  cookedMode()
  buf.add "\e[0m\e[?25h"
  flushBuf()

when isMainModule:
  main()
