## The themes. Adding one is the best kind of PR: copy an entry, change everything.
## Colors are (r, g, b). Labels should stay at 9 characters or fewer.

import std/strutils

type
  C* = tuple[r, g, b: int]
  FieldId* = enum
    fUser, fHost, fOs, fKernel, fUptime, fPkgs, fWm, fShell, fTerm, fCpu,
    fGpu1, fGpu2, fGpu3, fDisplay, fMem, fDisk, fBattery, fTemp, fPulse
  Theme* = object
    name*, desc*: string
    sep*, heart*: string           # separator glyph, pulse glyph
    awake*, termNote*: string      # "4h 12m <awake>", "ghostty <termNote>"
    labels*: array[FieldId, string] # keep them at 9 characters or fewer
    battery*: array[4, string]     # charging, discharging, full, otherwise
    fever*: array[3, string]       # < 50°C, < 75°C, hotter
    taglines*: seq[string]         # $SOULS and $USER are filled in
    titleTop*, titleBot*, wet*: C  # title gradient, highlight on anything wet
    fresh*, dry*: C                # the fluid, fresh and dried
    boneTop*, boneBot*, boneRim*: C
    eyeLo*, eyeHi*: C              # pupil glow, dim and bright
    label*, sepC*, value*, hot*: C # text colors
    flash*: C                      # lightning tint
    viscosity*: float32            # chance per step that settled fluid creeps sideways

const Themes* = [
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

proc findTheme*(name: string): int =
  for i, t in Themes:
    if t.name == name.toLowerAscii: return i
  -1
