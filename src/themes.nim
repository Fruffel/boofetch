## Themes: the .theme file format, its parser and validator, and the built-in set.
##
## Every built-in theme is a plain file in themes/ that is parsed and checked at compile
## time, so a broken one fails the build. The same parser loads your own themes at run
## time from ~/.config/boofetch/themes/NAME.theme (Windows: %APPDATA%\boofetch\themes),
## or from any path given to --theme. The format is documented in docs/themes.md.

import std/[os, strutils, parseutils, algorithm]
from std/unicode import runeLen, validateUtf8

type
  C* = tuple[r, g, b: int]
  Figure* = enum                   # what haunts the left panel, each with its own animation
    figSkull = "skull", figDrum = "drum", figGhost = "ghost", figTv = "tv", figEye = "eye",
    figDemon = "demon", figCorgi = "corgi"
  FieldId* = enum
    fUser, fHost, fOs, fKernel, fUptime, fPkgs, fWm, fShell, fTerm, fCpu,
    fGpu1, fGpu2, fGpu3, fDisplay, fMem, fDisk, fBattery, fTemp, fPulse
  Theme* = object
    name*, desc*: string
    figure*: Figure
    sep*, heart*: string           # separator glyph, pulse glyph
    awake*, termNote*: string      # "4h 12m <awake>", "ghostty <termNote>"
    labels*: array[FieldId, string] # at most 9 characters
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

  Loaded* = object
    theme*: Theme
    path*: string                  # "" for a built-in
    errors*, warnings*: seq[string]

const
  LabelMax* = 9
  LabelKeys: array[FieldId, string] = ["user", "host", "os", "kernel", "uptime",
    "packages", "wm", "shell", "terminal", "cpu", "gpu", "gpu2", "gpu3", "display",
    "memory", "disk", "battery", "temperature", "pulse"]
  BatteryKeys = ["charging", "discharging", "full", "idle"]
  FeverKeys = ["cold", "warm", "hot"]
  ColorKeys = ["title-top", "title-bottom", "wet", "fluid", "fluid-dry", "bone-top",
    "bone-bottom", "bone-rim", "eye-dim", "eye-bright", "label", "separator", "value",
    "hot", "flash"]
  TextKeys = ["description", "figure", "separator", "heart", "awake", "terminal-note"]

proc allKeys(): seq[string] =
  for k in TextKeys: result.add k
  for k in LabelKeys: result.add "label." & k
  for k in BatteryKeys: result.add "battery." & k
  for k in FeverKeys: result.add "fever." & k
  for k in ColorKeys: result.add "color." & k
  result.add "viscosity"
  result.add "tagline"

proc color(th: var Theme; key: string): var C =
  case key
  of "title-top": return th.titleTop
  of "title-bottom": return th.titleBot
  of "wet": return th.wet
  of "fluid": return th.fresh
  of "fluid-dry": return th.dry
  of "bone-top": return th.boneTop
  of "bone-bottom": return th.boneBot
  of "bone-rim": return th.boneRim
  of "eye-dim": return th.eyeLo
  of "eye-bright": return th.eyeHi
  of "label": return th.label
  of "separator": return th.sepC
  of "value": return th.value
  of "hot": return th.hot
  else: return th.flash

proc hex(c: C): string = "#" & toHex(c.r, 2).toLowerAscii & toHex(c.g, 2).toLowerAscii &
                         toHex(c.b, 2).toLowerAscii

proc luma(c: C): float = (0.2126 * float(c.r) + 0.7152 * float(c.g) + 0.0722 * float(c.b)) / 255

proc validName*(name: string): bool =
  name.len in 1 .. 32 and name[0] in {'a'..'z', '0'..'9'} and
    name.allCharsInSet({'a'..'z', '0'..'9', '-', '_'})

# ───────────────────────────── parsing ────────────────────────────────

type Entry = tuple[key, val: string; line: int]

proc entries(text: string; origin: string; errors: var seq[string]): seq[Entry] =
  ## "key = value" lines. A line starting with # is a comment; a # after the = is part of
  ## the value (colors are #rrggbb). Surrounding quotes are optional.
  var text = text
  if text.startsWith("\xEF\xBB\xBF"): text = text[3 .. ^1]    # a BOM from Notepad
  if validateUtf8(text) >= 0:
    errors.add origin & ": not UTF-8 text"
    return
  var n = 0
  for raw in text.splitLines:
    inc n
    let ln = raw.strip
    if ln.len == 0 or ln[0] == '#': continue
    let eq = ln.find('=')
    if eq < 0:
      errors.add origin & ":" & $n & ": expected 'key = value', got '" & ln & "'"
      continue
    var val = ln[eq + 1 .. ^1].strip
    if val.len >= 2 and val[0] == val[^1] and val[0] in {'"', '\''}: val = val[1 .. ^2]
    result.add (ln[0 ..< eq].strip.toLowerAscii, val, n)

proc extendsOf(es: seq[Entry]; origin: string; errors: var seq[string]): Entry =
  var seen = false
  for e in es:
    if e.key != "extends": continue
    if seen:
      errors.add origin & ":" & $e.line & ": 'extends' is set twice"
      continue
    seen = true
    if e.val.len == 0:
      errors.add origin & ":" & $e.line & ": 'extends' is empty"
      continue
    result = e

proc apply(es: seq[Entry]; origin, name: string; base: Theme; hasBase: bool;
           errors, warnings: var seq[string]): Theme =
  var th = base
  th.name = name
  if hasBase: th.desc = "a variant of " & base.name
  var seen: seq[string]
  var newTaglines = false
  let known = allKeys()
  template err(e: Entry; msg: string) = errors.add origin & ":" & $e.line & ": " & msg

  for e in es:
    if e.key == "extends": continue
    if e.key notin known:
      e.err "unknown key '" & e.key & "' (every key is listed in docs/themes.md)"
      continue
    if e.key != "tagline":
      if e.key in seen: (e.err "'" & e.key & "' is set twice"; continue)
      seen.add e.key
    if e.val.len == 0: (e.err "'" & e.key & "' is empty"; continue)
    let dot = e.key.find('.')
    let group = if dot < 0: e.key else: e.key[0 ..< dot]
    let sub = if dot < 0: "" else: e.key[dot + 1 .. ^1]
    case group
    of "description": th.desc = e.val
    of "figure":
      var ok = false
      for fig in Figure:
        if $fig == e.val.toLowerAscii: (th.figure = fig; ok = true)
      if not ok:
        var names: seq[string]
        for fig in Figure: names.add $fig
        e.err "no figure called '" & e.val & "'; pick one of " & names.join(", ")
    of "separator", "heart":
      if e.val.runeLen != 1: (e.err "'" & e.key & "' must be a single character"; continue)
      if group == "heart": th.heart = e.val else: th.sep = e.val
    of "awake": th.awake = e.val
    of "terminal-note": th.termNote = e.val
    of "label":
      if e.val.runeLen > LabelMax:
        e.err "label '" & e.val & "' is " & $e.val.runeLen & " characters; " & $LabelMax &
              " is the most that fits"
        continue
      for id, k in LabelKeys:
        if k == sub: th.labels[id] = e.val
    of "battery": th.battery[BatteryKeys.find(sub)] = e.val
    of "fever": th.fever[FeverKeys.find(sub)] = e.val
    of "tagline":
      if not newTaglines: (th.taglines = @[]; newTaglines = true)
      th.taglines.add e.val
      if e.val.runeLen > 64:
        warnings.add origin & ":" & $e.line & ": tagline is " & $e.val.runeLen &
                     " characters; narrow terminals cut it off after about 60"
      var i = e.val.find('$')
      while i >= 0:
        var word: string
        discard parseWhile(e.val, word, {'A'..'Z'}, i + 1)
        if word notin ["SOULS", "USER"]:
          warnings.add origin & ":" & $e.line & ": '$" & word &
                       "' isn't filled in; only $SOULS and $USER are"
        i = e.val.find('$', i + 1)
    of "color":
      let v = e.val
      var c: int
      if v.len != 7 or v[0] != '#' or parseHex(v, c, 1) != 6:
        e.err "color '" & v & "' should look like #a80e1c"
        continue
      th.color(sub) = (c shr 16 and 255, c shr 8 and 255, c and 255)
    of "viscosity":
      var f: float
      if parseFloat(e.val, f) != e.val.len or f < 0 or f > 1:
        e.err "viscosity must be a number from 0 (tar) to 1 (water), got '" & e.val & "'"
        continue
      th.viscosity = float32(f)
    else: discard

  if not hasBase:
    var missing: seq[string]
    for k in known:
      if k != "tagline" and k notin seen: missing.add k
    if not newTaglines: missing.add "tagline (at least one)"
    if missing.len > 0:
      errors.add origin & ": missing " & missing.join(", ") & ". Set " &
                 (if missing.len == 1: "it" else: "them") &
                 ", or add 'extends = blood' to borrow what's missing from a theme"
  if errors.len == 0:
    if luma(th.value) < 0.35:
      warnings.add origin & ": color.value " & hex(th.value) &
                   " is dark; the system info may be hard to read on a black terminal"
    if luma(th.label) < 0.15:
      warnings.add origin & ": color.label " & hex(th.label) & " is very dark"
    if luma(th.dry) > luma(th.fresh):
      warnings.add origin & ": color.fluid-dry is brighter than color.fluid; " &
                   "dried fluid usually darkens"
  th

proc themeName(path: string): string = path.splitFile.name.toLowerAscii

# ───────────────────────────── built-in themes ────────────────────────

proc upDir(path: string): string =
  ## parentDir without os: when cross-compiling for Windows, os rewrites paths with
  ## backslashes, which the build machine (Linux or macOS) can't open.
  path[0 ..< max(path.rfind('/'), path.rfind('\\'))]

const ThemeDir = currentSourcePath().upDir.upDir & "/themes"

proc builtinFiles(): seq[string] {.compileTime.} =
  for kind, p in walkDir(ThemeDir, relative = true):
    if p.endsWith(".theme"): result.add ThemeDir & "/" & p
  result.sort
  # blood is the default and always comes first
  for i, p in result:
    if themeName(p) == "blood": (result.delete(i); result.insert(p, 0); break)

proc loadBuiltin(name: string; depth: int): Loaded {.compileTime.} =
  let path = ThemeDir & "/" & name & ".theme"
  if depth > 8 or path notin builtinFiles():
    result.errors.add "themes/" & name & ".theme: no such built-in theme"
    return
  let origin = "themes/" & name & ".theme"
  let es = entries(readFile(path), origin, result.errors)
  let ext = extendsOf(es, origin, result.errors)
  var base: Loaded
  if ext.val.len > 0:
    base = loadBuiltin(ext.val, depth + 1)
    result.errors.add base.errors
  result.theme = apply(es, origin, name, base.theme, ext.val.len > 0, result.errors,
                       result.warnings)

const Builtins*: seq[Theme] = static:
  var all: seq[Theme]
  for p in builtinFiles():
    let name = themeName(p)
    doAssert validName(name), "themes/" & name & ".theme: name the file in lowercase a-z, 0-9, - or _"
    let l = loadBuiltin(name, 0)
    doAssert l.errors.len == 0, "\n  " & l.errors.join("\n  ")
    doAssert l.warnings.len == 0, "\n  " & l.warnings.join("\n  ")
    all.add l.theme
  doAssert all.len > 0 and all[0].name == "blood", "themes/blood.theme is missing"
  all

# ───────────────────────────── your themes ────────────────────────────

proc userThemeDir*(): string =
  ## ~/.config/boofetch/themes, or %APPDATA%\boofetch\themes on Windows.
  getConfigDir() / "boofetch" / "themes"

proc isPath*(spec: string): bool =
  spec.endsWith(".theme") or '/' in spec or '\\' in spec

proc builtinIndex*(name: string): int =
  for i, t in Builtins:
    if t.name == name: return i
  -1

proc loadTheme*(spec: string; chain: seq[string] = @[]; skipUser = false): Loaded =
  ## A theme by name (yours first, then the built-ins) or by path.
  var path: string
  let name = if isPath(spec): themeName(spec) else: spec.toLowerAscii
  if name in chain and not skipUser:
    result.errors.add "'extends' goes around in a circle: " & (chain & name).join(" → ")
    return
  if isPath(spec):
    path = spec
  else:
    let mine = userThemeDir() / name & ".theme"
    if not skipUser and fileExists(mine):
      path = mine
    else:
      let i = builtinIndex(name)
      if i < 0:
        result.errors.add "no theme called '" & spec & "' (see boofetch --themes)"
      else:
        result.theme = Builtins[i]
      return
  result.path = path
  if not validName(name):
    result.errors.add path & ": name the file in lowercase a-z, 0-9, - or _ (like toxic-sludge.theme)"
    return
  let text = try: readFile(path)
             except IOError, OSError:
               result.errors.add path & ": can't read it (" & getCurrentExceptionMsg() & ")"
               return
  let es = entries(text, path, result.errors)
  let ext = extendsOf(es, path, result.errors)
  var base: Loaded
  if ext.val.len > 0:
    # a theme may extend the built-in it shadows: blood.theme with "extends = blood"
    base = loadTheme(ext.val.toLowerAscii, chain & name, skipUser = ext.val.toLowerAscii == name)
    if base.errors.len > 0:
      result.errors.add path & ":" & $ext.line & ": can't extend '" & ext.val & "', because:"
      result.errors.add base.errors
  result.theme = apply(es, path, name, base.theme, ext.val.len > 0, result.errors,
                       result.warnings)

proc userThemes*(): seq[string] =
  ## Paths of the .theme files in your theme folder.
  for kind, p in walkDir(userThemeDir()):
    if kind in {pcFile, pcLinkToFile} and p.endsWith(".theme"): result.add p
  result.sort

# ───────────────────────────── writing one ────────────────────────────

proc toThemeFile*(th: Theme; header: string): string =
  ## A complete, commented theme file. Parsing it gives back the same theme.
  var s = header
  template kv(k, v: string) =
    s.add k.alignLeft(20); s.add "= "; s.add v; s.add '\n'
  template note(t: string) = (s.add '\n'; s.add "# "; s.add t; s.add '\n')
  kv "description", th.desc
  var figs: seq[string]
  for fig in Figure: figs.add $fig
  note "what haunts the left side, each with its own animation: " & figs.join(", ")
  kv "figure", $th.figure
  note "one character each: between label and value, and next to the heartbeat"
  kv "separator", th.sep
  kv "heart", th.heart
  note "UPTIME reads \"4h 12m <awake>\"; TERMINAL reads \"ghostty <terminal-note>\""
  kv "awake", th.awake
  kv "terminal-note", th.termNote
  note "the labels, " & $LabelMax & " characters at most"
  for id, k in LabelKeys: kv "label." & k, th.labels[id]
  note "after the battery percentage: plugged in, on battery, full, anything else"
  for i, k in BatteryKeys: kv "battery." & k, th.battery[i]
  note "after the CPU temperature (Linux only): under 50°C, under 75°C, hotter"
  for i, k in FeverKeys: kv "fever." & k, th.fever[i]
  note "the line at the bottom; one is picked at random. $SOULS = package count, $USER = you"
  for t in th.taglines: kv "tagline", t
  var c = th
  note "colors, #rrggbb. The dripping title fades from top to bottom; 'wet' is the shine"
  s.add "# on fresh fluid and drip tips"
  s.add '\n'
  for k in ["title-top", "title-bottom", "wet"]: kv "color." & k, hex(c.color(k))
  note "the fluid as it falls, and once it has fully dried"
  for k in ["fluid", "fluid-dry"]: kv "color." & k, hex(c.color(k))
  note "the skull fades from top to bottom; the rim is its lit edge. Keep it dark."
  for k in ["bone-top", "bone-bottom", "bone-rim"]: kv "color." & k, hex(c.color(k))
  note "the eyes pulse between these"
  for k in ["eye-dim", "eye-bright"]: kv "color." & k, hex(c.color(k))
  note "the readout: labels, the separator glyph, values, and highlights (user@host, bar ends)"
  for k in ["label", "separator", "value", "hot"]: kv "color." & k, hex(c.color(k))
  note "what lightning tints everything toward"
  kv "color.flash", hex(c.flash)
  note "how runny the fluid is: 0 is tar, 1 is water"
  kv "viscosity", formatFloat(float(th.viscosity), ffDecimal, 2)
  s
