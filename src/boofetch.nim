## boofetch — an 80s horror system fetch.
##
## No child processes and no allocations in the frame loop. All system info comes
## from /proc, /sys and a few small files. Each frame is built in one reused buffer,
## lines that did not change are skipped, and the result goes out in one write().
##
## The left panel is a small falling-sand fluid sim around a figure that each theme picks
## (a skull, a leaking drum, a ghost, a TV, an eye, a demon, a corgi; see figures.nim):
## something pours, drips and pools there. After the intro it keeps going quietly until a key.

import std/[os, strutils, monotimes, times, math, exitprocs]
from std/unicode import runeLenAt, runeLen, Rune, add
from std/terminal import terminalWidth, terminalHeight
import themes, sysinfo, term

const
  Version = "0.5.0"
  IntroFps = 30
  IdleFps = 15
  NoColor = 0xFFFF_FFFF'u32        # "transparent": leave the terminal background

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
  if buf.len > 0: writeAll(addr buf[0], buf.len)
  buf.setLen(0)

# ───────────────────────────── the readout ────────────────────────────

type
  Kind = enum kText, kBar, kPulse
  Field = object
    label, value: string
    kind: Kind
    pct: float32
    hot: bool

proc f1(x: float): string = formatFloat(x, ffDecimal, 1)

proc fmtUptime(sec: int; suffix: string): string =
  let d = sec div 86400
  let h = (sec mod 86400) div 3600
  let m = (sec mod 3600) div 60
  if d > 0: result.add $d & "d "
  if d > 0 or h > 0: result.add $h & "h "
  result.add $m & "m " & suffix

proc buildFields(th: Theme; si: SysInfo; bpm: int): seq[Field] =
  ## The machine's facts, in the theme's voice.
  template add(id: FieldId; v: string; k = kText; p = 0'f32; h = false) =
    if v.len > 0: result.add Field(label: th.labels[id], value: v, kind: k, pct: p, hot: h)

  add fUser, si.user & "@" & si.host, h = true
  add fHost, si.vessel
  add fOs, si.os
  add fKernel, si.kernel
  add fUptime, fmtUptime(si.uptime, th.awake)
  add fPkgs, (if si.pkgs.len > 0: si.pkgs.join(" · ") else: "none... yet")
  add fWm, si.wm
  add fShell, si.shell
  add fTerm, si.term & " " & th.termNote
  add fCpu, si.cpu
  for k, g in si.gpus: add FieldId(ord(fGpu1) + min(k, 2)), g
  add fDisplay, si.screens.join(", ")
  if si.memTotal > 0:
    let pct = float32(si.memUsed / si.memTotal)
    add fMem, f1(si.memUsed) & " / " & f1(si.memTotal) & " GiB  " & $int(pct * 100) & "%", kBar, pct
  if si.diskTotal > 0:
    let pct = float32(si.diskUsed / si.diskTotal)
    add fDisk, $int(si.diskUsed.round) & " / " & $int(si.diskTotal.round) & " GiB  " &
               $int(pct * 100) & "%", kBar, pct
  if si.battery >= 0:
    add fBattery, $si.battery & "% " & th.battery[ord(si.power)]
  if si.tempC > 0:
    add fTemp, $si.tempC & "°C " &
      (if si.tempC < 50: th.fever[0] elif si.tempC < 75: th.fever[1] else: th.fever[2])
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
  cDark = 7'u8     # darker body: bands, rims, lids
  cScreen = 8'u8   # a TV screen: static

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
    floor, stainable: bool
    viscosity, emitRate: float32
    drips: seq[Drip]
    streams: seq[Stream]

proc newCanvas(w, h: int; floor: bool; viscosity: float32): Canvas =
  Canvas(w: w, h: h, floor: floor, viscosity: viscosity, emitRate: 0.4, stainable: true,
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
      if c.stainable and y + 1 < c.h and c.cell[a + c.w] in {cBone, cDark} and
         c.stain[a + c.w] == 0 and chance(0.15):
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
      of cBone, cDark:
        if c.stainable and c.stain[i] == 0: c.stain[i] = 1
      of cDrip, cVoid, cGlyph, cScreen: discard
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
  Scramble = ["▓", "▒", "░", "╳", "#", "%", "&", "@", "$", "?", "!", "§", "Ж", "Ψ", "†"]
  # rows of the ECG trace, 0 = top: baseline 2, P bump, QRS spike, T wave
  Ecg = [2, 2, 1, 1, 2, 2, 2, 3, 0, 0, 3, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2]

type
  Spout = object             # a point that pours fluid, during the intro and while idle
    x, y, jitter, start, stop: int
    rate, idleRate: float32
    follow: bool             # moves with the figure (the ghost bobs)
  SparkKind = enum skEmber, skBubble, skPop, skWisp, skFly
  Spark = object             # a particle drawn over empty space: no physics, no collisions
    x, y, vx, vy, life, span: float32
    kind: SparkKind

  Scene = object
    th: Theme
    title, fig: Canvas
    fields: seq[Field]
    tagline, titleText: string
    bpm, valMax, tagMax, width, frame, lines: int
    time, eyePhase: float
    showFig, showTitle, idle, done: bool
    flash, k: float32         # k: timeline scale (short intros reveal faster)
    glitchRow, glitchPos, glitchLeft: int
    lastHash: seq[uint64]
    # the figure
    ox, oy, artH, tearAt: int
    stamped: seq[int32]
    spouts: seq[Spout]
    sparks: seq[Spark]
    glow: seq[uint32]
    bob, hem: int                                      # ghost
    fadeT: float32
    lookX, lookY, lookTX, lookTY, blink, blinkT: float32  # eye
    lookAt: float
    tips: array[5, (int, int)]
    trackY: float32                                    # tv
    faceLeft, shiftRow, shiftBy, shiftLeft: int
    pose: int                                          # corgi: which of CorgiArts is up
    earT, wagT: float32

include figures

proc newScene(th: Theme; titleText: string; fields: seq[Field]; user: string;
              souls, bpm, width, frames: int): Scene =
  result.th = th
  result.titleText = titleText
  result.fields = fields
  result.bpm = bpm
  result.glitchRow = -1
  result.showFig = width >= 82
  result.showTitle = width >= titleWidth(titleText) + 4
  result.k = clamp(float32(frames) / 84'f32, 0.2'f32, 1'f32)
  result.lines = (if result.showTitle: TitleRows + 1 else: 2) + max(BodyRows, fields.len) + 2
  result.lastHash = newSeq[uint64](result.lines)
  result.width = width
  let infoCol = 3 + (if result.showFig: FigCols + 2 else: 0)   # 3px pad accounts for flash jolt
  result.valMax = max(0, width - infoCol - 12)
  result.tagMax = max(0, width - 29)                           # 3 pad + 24 palette + 2 gap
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

  result.blinkT = -1
  result.setupFigure()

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

  if s.showFig: s.updateFigure(float32(dt))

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

proc pixel(s: Scene; c: Canvas; x, y: int; isFig: bool): uint32 =
  let i = y * c.w + x
  let th = s.th
  if isFig and s.glow[i] != NoColor and c.cell[i] in {cEmpty, cFluid}: return s.glow[i]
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
  of cBone, cDark:
    if c.stain[i] > 0: return s.fluidCol(uint8(min(255, int(c.stain[i]) + 30)), i)
    let fade = clamp(float32(s.frame) / (12'f32 * s.k), 0'f32, 1'f32)
    mixc((0, 0, 0), s.bodyCol(c, x, y, i).toC, fade).toward(s.flash * 0.5, th.flash)
  of cEye:
    s.eyeCol(x, y, i).toward(s.flash, (255, 255, 255))
  of cScreen:
    s.screenCol(x, y, i).toward(s.flash * 0.5, th.flash)
  else: NoColor

proc putCanvasRow(s: Scene; c: Canvas; row: int; isFig = false; shift = 0) =
  ## One terminal row: two pixel rows as half blocks. `shift` slides it sideways (VHS tracking).
  for x in 0 ..< c.w:
    let sx = x - shift
    let inside = sx >= 0 and sx < c.w
    let top = if inside: s.pixel(c, sx, row * 2, isFig) else: NoColor
    let bot = if inside and row * 2 + 1 < c.h: s.pixel(c, sx, row * 2 + 1, isFig) else: NoColor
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

proc ecgSample(x: int; period: float): int {.inline.} =
  let ph = ((float(x) mod period) + period) mod period / period
  Ecg[clamp(int(ph * float(Ecg.len)), 0, Ecg.high)]

proc putField(s: Scene; f: Field; row: int) =
  let th = s.th
  let t = if s.done: 999'f32 else: float32(s.frame) - float32(6 + row * 3) * s.k
  if t < 0: return
  fg(if t < 1.5: rgb(th.wet) else: rgb(th.label))     # labels flash as they appear
  buf.add "\e[1m"; buf.add f.label; buf.add "\e[22m"
  for _ in f.label.runeLen .. LabelMax: buf.add ' '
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
    let x0 = int(s.time * 30)
    var prev = ecgSample(x0 - 1, period)
    for b in 0 ..< W:
      var bits = 0
      for half in 0 .. 1:
        let y = ecgSample(x0 + b * 2 + half, period)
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
    let maxChars = max(1, (s.width - 2) div 2)
    for i, ch in s.titleText:
      if i >= maxChars: break
      if i > 0: buf.add ' '
      buf.add ch
    s.endLine(line, m); inc line
  let m0 = beginLine(""); s.endLine(line, m0); inc line
  let body = max(BodyRows, s.fields.len)
  let off = (body - s.fields.len) div 2
  for r in 0 ..< body:
    let m = beginLine(pad)
    if s.showFig:
      if r < BodyRows:
        let torn = s.shiftLeft > 0 and r >= s.shiftRow and r < s.shiftRow + 3
        s.putCanvasRow(s.fig, r, isFig = true, shift = if torn: s.shiftBy else: 0)
      else:
        for _ in 0 ..< FigCols: buf.add ' '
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
    s.putText(s.tagline, int(t * 3), 4, mixc(s.th.sepC, s.th.label, 0.5), s.tagMax)
  s.endLine(line, m2)

# ───────────────────────────── terminal plumbing ──────────────────────

proc onInterrupt() {.noconv.} =
  termRestore()
  const bye = "\e[0m\e[?25h"
  writeAll(bye.cstring, bye.len)
  termExit(130)

# ───────────────────────────── main ───────────────────────────────────

proc configPath(): string =
  ## ~/.config/boofetch/config, or %APPDATA%\boofetch\config on Windows.
  getConfigDir() / "boofetch" / "config"

proc usage() =
  var names: seq[string]
  for t in Builtins: names.add t.name
  echo "boofetch " & Version & " — system info, served cursed\n\n" &
    "  -t, --theme NAME    " & names.join(", ") & ", one of yours, random,\n" &
    "                      or a path to a .theme file\n" &
    "      --themes        show every theme, yours included\n" &
    "      --set-theme NAME\n" &
    "                      make NAME the default, saved in the config\n" &
    "      --title TEXT    what bleeds at the top (default BOOFETCH)\n" &
    "  -d, --duration SEC  length of the intro (default 2.8)\n" &
    "  -1, --once          stop after the intro instead of idling until a key\n" &
    "  -s, --static        no animation, just the final frame (automatic when piped)\n" &
    "  -h, --help          this\n" &
    "  -v, --version       version\n\n" &
    "Make your own:\n" &
    "      --new-theme NAME     write a full copy of the current theme (-t) to your\n" &
    "                           theme folder as NAME, ready to edit\n" &
    "      --check-theme FILE   check theme files (or names) for mistakes\n" &
    "      --themes-dir         print your theme folder\n\n" &
    "Config: " & configPath() & "  (theme = slime, title = ..., duration = 2, idle = false)\n" &
    "Themes: " & (userThemeDir() / "NAME.theme") & "   (format: docs/themes.md)\n" &
    "Env:    BOOFETCH_THEME"

proc padTo(s: string; n: int): string =
  result = s
  for _ in s.runeLen ..< n: result.add ' '

proc red(s: string): string = "\e[38;2;240;40;50m" & s & "\e[0m"
proc dim(s: string): string = "\e[38;2;140;120;120m" & s & "\e[0m"

proc themeRow(th: Theme; current: bool; tag: string) =
  buf.add (if current: "▸ " else: "  ")
  for n in 0 .. 7:
    fg(mixc((0, 0, 0), th.fresh, 0.15 + float32(n) / 8).toward(
      max(0'f32, float32(n) - 5) / 4, th.wet))
    buf.add "██"
  curFg = -2
  fg(rgb(th.hot)); buf.add "\e[1m  "; buf.add th.name.padTo(15); buf.add "\e[22m"
  fg(rgb(th.value)); buf.add (th.desc & tag).padTo(53)
  fg(rgb(th.label)); buf.add "\e[1m"; buf.add th.labels[fUser]; buf.add "\e[22m "
  fg(rgb(th.sepC)); buf.add th.sep; buf.add ' '
  fg(rgb(th.label)); buf.add th.labels[fMem]
  buf.add "\e[0m\n"
  curFg = -1; curBg = -1

proc showThemes(current: string) =
  var shadowed: seq[string]
  let mine = userThemes()
  for p in mine: shadowed.add p.splitFile.name.toLowerAscii
  for th in Builtins:
    if th.name notin shadowed: themeRow(th, th.name == current, "")
  if mine.len > 0:
    buf.add "\n  " & dim("yours, from " & userThemeDir()) & "\n"
  for p in mine:
    let l = loadTheme(p)
    let name = p.splitFile.name.toLowerAscii
    if l.errors.len > 0:
      buf.add "  " & red("✗ " & name.padTo(15)) & "   " & dim(l.errors[^1]) & "\n"
    else:
      themeRow(l.theme, name == current, if builtinIndex(name) >= 0: " (replaces built-in)" else: "")
  buf.add "\nuse one:   boofetch -t NAME     or make it the default:   boofetch --set-theme NAME\n"
  buf.add "make one:  boofetch -t " & (if current.len > 0: current else: "blood") &
          " --new-theme my-theme\n"
  flushBuf()

proc checkThemes(specs: seq[string]): int =
  ## Prints what's wrong with each theme; returns how many had errors.
  for spec in specs:
    let l = loadTheme(spec)
    let shown = if l.path.len > 0: l.path else: spec
    if l.errors.len == 0:
      echo "\e[38;2;90;200;90m✓\e[0m ", shown, (if l.path.len == 0: dim("  (built-in)") else: "")
    else:
      echo red("✗ " & shown)
      inc result
    for e in l.errors: echo "  ", red("error"), "    ", e
    for w in l.warnings: echo "  ", "\e[38;2;230;180;60mwarning\e[0m  ", w

proc newTheme(name, base: string) =
  let name = name.toLowerAscii
  if not validName(name):
    stderr.writeLine "boofetch: call it something like toxic-sludge: lowercase a-z, 0-9, - or _"
    quit(2)
  let l = loadTheme(base)
  if l.errors.len > 0:
    for e in l.errors: stderr.writeLine "boofetch: ", e
    quit(1)
  let path = userThemeDir() / name & ".theme"
  if fileExists(path):
    stderr.writeLine "boofetch: ", path, " already exists; not touching it"
    quit(1)
  var th = l.theme
  th.name = name
  if th.desc.len == 0 or th.desc.startsWith("a variant of"): th.desc = "a variant of " & l.theme.name
  let header = "# " & name & ": a boofetch theme. It started as a copy of '" & l.theme.name & "'.\n" &
    "# Change anything. Or delete the lines you don't care about and add\n" &
    "#   extends = " & l.theme.name & "\n" &
    "# to borrow them instead. Every key: https://github.com/Fruffel/boofetch/blob/main/docs/themes.md\n" &
    "#\n# try it:   boofetch -t " & name & "\n# check it: boofetch --check-theme " & name & "\n\n"
  try:
    createDir(userThemeDir())
    writeFile(path, toThemeFile(th, header))
  except IOError, OSError:
    stderr.writeLine "boofetch: can't write ", path, ": ", getCurrentExceptionMsg()
    quit(1)
  echo "† wrote ", path
  echo dim("  edit it, then:  boofetch -t " & name)

proc stripComment(s: string): string =
  ## Strip `#` comments outside quotes so values like `title = "C#"` survive.
  var quote = '\0'
  for i, ch in s:
    if quote != '\0':
      if ch == quote: quote = '\0'
    elif ch in {'"', '\''}: quote = ch
    elif ch == '#': return s[0 ..< i]
  s

proc setDefaultTheme(spec: string) =
  ## Writes `theme = spec` into the config, keeping every other line as it was.
  var val = spec
  if val.toLowerAscii == "random": val = "random"
  else:
    let l = loadTheme(val)
    if l.errors.len > 0:
      for e in l.errors: stderr.writeLine "boofetch: ", e
      quit(1)
    val = if isPath(val): absolutePath(val) else: val.toLowerAscii
  let path = configPath()
  var lines = try: readFile(path).splitLines except IOError, OSError: @[]
  while lines.len > 0 and lines[^1].len == 0: lines.setLen(lines.len - 1)
  var found = false
  for ln in lines.mitems:
    let eq = stripComment(ln).find('=')
    if eq >= 0 and ln[0 ..< eq].strip.toLowerAscii == "theme":
      ln = "theme = " & val; found = true
  if not found: lines.add "theme = " & val
  try:
    createDir(path.parentDir)
    writeFile(path, lines.join("\n") & "\n")
  except IOError, OSError:
    stderr.writeLine "boofetch: can't write ", path, ": ", getCurrentExceptionMsg()
    quit(1)
  echo "† default theme: ", val, dim("  (" & path & ")")
  if getEnv("BOOFETCH_THEME").len > 0:
    echo dim("  BOOFETCH_THEME=" & getEnv("BOOFETCH_THEME") & " is set, and it wins over the config")

proc main() =
  var
    animate = false
    idleOn = true
    secs = 2.8
    themeName = "blood"
    title = "BOOFETCH"
    listThemes = false
    newName = ""
    checks: seq[string]
    checking = false

  termInit()
  addExitProc(termRestore)
  animate = stdoutIsTty()
  # config file, then environment, then flags
  let cfg = try: readFile(configPath()) except IOError, OSError: ""
  for raw in cfg.splitLines:
    let ln = stripComment(raw)
    let eq = ln.find('=')
    if eq < 0: continue
    let key = ln[0 ..< eq].strip.toLowerAscii
    let val = ln[eq + 1 .. ^1].strip.strip(chars = {'"', '\''})
    case key
    of "theme": themeName = val
    of "title": title = val
    of "duration": secs = clamp(parseNum(val), 0.3, 30.0)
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
    of "--set-theme": setDefaultTheme(arg()); quit(0)
    of "--new-theme": newName = arg()
    of "--check-theme": checking = true; checks.add arg()
    of "--themes-dir": echo userThemeDir(); quit(0)
    of "-d", "--duration": secs = clamp(parseNum(arg()), 0.3, 30.0)
    of "-h", "--help": usage(); quit(0)
    of "-v", "--version": echo "boofetch ", Version; quit(0)
    else:
      if checking and not paramStr(i).startsWith("-"): checks.add paramStr(i)
      else: (usage(); quit(2))
    inc i

  if checking: quit(if checkThemes(checks) > 0: 1 else: 0)
  if newName.len > 0: (newTheme(newName, themeName); quit(0))

  var stackAddr: int
  rngState = uint32(getMonoTime().ticks and 0x7FFF_FFFF) xor uint32(cast[uint](addr stackAddr) shr 4) or 1
  if themeName.toLowerAscii == "random":
    var pool, shadowed: seq[string]
    for p in userThemes():
      if loadTheme(p).errors.len == 0:     # a broken one would just fall back to blood
        pool.add p
        shadowed.add p.splitFile.name.toLowerAscii
    for t in Builtins:
      if t.name notin shadowed: pool.add t.name
    themeName = pool[rndi(pool.len)]
  var loaded = loadTheme(themeName)
  if loaded.errors.len > 0:
    for e in loaded.errors: stderr.writeLine "boofetch: ", e
    if not listThemes: stderr.writeLine "boofetch: using blood instead"
    loaded = Loaded(theme: Builtins[0])
  if listThemes: (showThemes(loaded.theme.name); termRestore(); return)
  let th = loaded.theme
  title = title.toUpperAscii
  if title.len == 0: title = "BOOFETCH"

  let si = probe()
  let bpm = if si.load >= 0: clamp(58 + int(si.load * 9), 50, 190) else: 66
  let fields = buildFields(th, si, bpm)
  let frames = int(secs * IntroFps)
  let width = if animate: terminalWidth() else: 100
  var s = newScene(th, title, fields, si.user, si.souls, bpm, width, frames)

  if animate and terminalHeight() <= s.lines: animate = false   # no room to animate in place

  if not animate:
    for f in 0 ..< max(frames, 84):
      s.frame = f; s.update(1 / IntroFps)
    s.flash = 0; s.done = true
    s.compose(first = true)
    flushBuf()
    termRestore()
    return

  var keys = stdinIsTty()
  if not keys: idleOn = false                   # nobody could stop it
  if keys: rawMode()
  setControlCHook(onInterrupt)
  installResizeHandler()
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
    if last or resized(): break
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
  buf.add "\e[0m\e[?25h"
  flushBuf()
  termRestore()

when isMainModule:
  main()
