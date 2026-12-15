## The figures: what haunts the left panel. A theme picks one with `figure = ...`.
##
## Included by boofetch.nim: the figures share its canvas, scene and RNG. Each figure is
## pixel art (one character per pixel, see `cellFor`) plus its own motion in
## `updateFigure` and its own coloring in `figurePixel`. Art that is left/right symmetric
## is written as its left half and mirrored.
##
##   #  body        d  dark body (bands, rims, lids)   v  hole (solid, shows the background)
##   e  glow        s  screen (TV)                      .  empty

const
  FigCols = 30                     # canvas size in pixels; two pixels per terminal row
  FigRows = BodyRows * 2

proc mirror(half: openArray[string]): seq[string] =
  for r in half:
    var row = r
    for i in countdown(r.high, 0): row.add r[i]
    result.add row

const
  SkullArt = mirror [
    "........####", ".....#######", "...#########", "..##########",
    ".###########", ".###########", "############", "############",
    "###vvvvv####", "##vvvvvvv###", "##vvvevvv###", "##vvvevvv###",
    "##vvvvvvv###", "###vvvvv####", ".#########vv", ".########vvv",
    "..#######vvv", "..#########v", "...#########", "....########",
    "....#v#v#v##", "....vvvvvvvv", ".....#v#v#v#", ".....#######",
    "......######", "........####"]

  # a leaking waste drum with a glowing trefoil and two punctures
  DrumArt = mirror [
    "...#######", ".ddddddddd", "##########", "##########",
    "dddddddddd", "##########", "##########", "##########",
    "##########", "##########", "##########", "##########",
    "##########", "##########", "##########", "##########",
    "dddddddddd", "##########", "#vv#######", "##########",
    "##########", "dddddddddd", ".#########", "..########"]

  # a sheet ghost; the hem has two frames and ripples between them
  GhostBody = [
    "......####", "....######", "...#######", "..########",
    ".#########", ".###vv####", ".##vvvv###", ".##vvvv###",
    "..##vv####", "##########", "#######vvv", "######vvvv",
    "######vvvv", "#######vvv", "##########", "##########",
    "##########", "##########", "##########"]
  GhostArts = [
    mirror(@GhostBody & @["#.###.####", "...#...##.", "...#....#."]),
    mirror(@GhostBody & @["##.###.###", ".#...#...#", ".#....#..."])]

  # a CRT TV with rabbit ears; neon leaks out of the screen
  TvArt = [
    "....e................e....",
    ".....#..............#.....",
    "......#............#......",
    ".......#..........#.......",
    "........#...dd...#........",
    "##########################",
    "#dddddddddddddddddddd#####",
    "#dssssssssssssssssssd#####",
    "#dssssssssssssssssssd#ee##",
    "#dssssssssssssssssssd#ee##",
    "#dssssssssssssssssssd#####",
    "#dssssssssssssssssssd#dd##",
    "#dssssssssssssssssssd#####",
    "#dssssssssssssssssssd#dd##",
    "#dssssssssssssssssssd#####",
    "#dssssssssssssssssssd#dd##",
    "#dssssssssssssssssssd#####",
    "#dssssssssssssssssssd#e###",
    "#dssssssssssssssssssd#####",
    "#dddddddddddddddddddd#####",
    "##########################",
    "..###................###..",
    "..##..................##.."]
  # what shows through the static now and then (18 x 12, the screen's size)
  TvFace = mirror [
    ".........", "......###", "....#####", "...######",
    "...#vv###", "...#vv###", "...######", "....####v",
    ".....####", ".....#v#v", "......###", "........."]

  # the eldritch eye: an almond, its rim and lids drawn dark
  EyeMask = mirror [
    "........dddd", ".....ddd####", "...dd#######", "..d#########",
    ".d##########", "d###########", "d###########", "d###########",
    ".d##########", "..d#########", "...dd#######", ".....ddd####",
    "........dddd"]
  TentBase = [-6, -3, 0, 3, 6]     # tentacle roots, relative to the eye's center
  TentLen = [12, 15, 17, 15, 12]

  # a horned demon skull with burning eyes and a mouth full of lava
  DemonArt = mirror [
    "#...........", "##..........", ".##.........", ".###........",
    "..###...####", "..####.#####", "...#########", "..##########",
    ".###########", ".###########", ".#ddd#######", ".#eeddd#####",
    ".#eeeeedd###", "..#eeeeee###", "...#eeeee###", "....##ee####",
    "..##########", "...#######vv", "...######vvv", "...#########",
    "...#vvvvvvvv", "...#v#v#v#v#", "...#vvvvvvvv", "....#v#v#v#v",
    "....########", ".....#######", "......######", "........####"]

  # a rabid corgi, side on, snarling; it pants, flicks an ear, wiggles its stump and
  # foams at the mouth. `s` is its pale bib, legs and fangs
  CorgiBase = [
    ".................#...#......",
    "................##..##......",
    "................#d#.#d#.....",
    "...............##d#.#dd#....",
    "...............##dd##dd#....",
    "...............#########....",
    "..............###########...",
    "..............##dd#ee######.",
    "..............####ee#######d",
    "..#.##############ss########",
    ".##################sssssssss",
    "###################sdsdddsd.",
    "##################ssddddddd.",
    "##################ssdsddsd..",
    "##################ssssssss..",
    "###################ssssss...",
    ".################sssssss....",
    ".################sssssss....",
    "..###dd#######dd##sssss.....",
    "...###.##.........ss.ss.....",
    "...##..##.........ss.ss.....",
    "...##..##.........ss.ss.....",
    "..###.###........sss.sss...."]

proc patch(art: openArray[string]; x0, y0: int; rows: openArray[string]): seq[string] =
  ## A copy of `art` with `rows` written over it at (x0, y0), spaces included.
  result = @art
  for r, row in rows:
    for c, ch in row: result[y0 + r][x0 + c] = ch

proc corgiPose(jaw, ear, wag: bool): seq[string] =
  result = @CorgiBase
  if jaw:                          # panting: the jaw drops a row
    result = result.patch(18, 12, ["ssddddddd.", "ssddddddd.", "ssdsddsd..", "ssssssss.."])
  if ear:                          # the far ear flicks back
    result = result.patch(15, 0, ["....", "....", "##..", "#dd#", "##dd"])
  if wag:                          # the stump wiggles
    result = result.patch(0, 8, ["..#.", "..##"])

const
  CorgiArts = [corgiPose(false, false, false), corgiPose(true, false, false),
               corgiPose(false, true, false), corgiPose(true, true, false),
               corgiPose(false, false, true), corgiPose(true, false, true),
               corgiPose(false, true, true), corgiPose(true, true, true)]

proc cellFor(ch: char): uint8 =
  case ch
  of '#': cBone
  of 'd': cDark
  of 'v': cVoid
  of 'e': cEye
  of 's': cScreen
  else: cEmpty

proc stamp(s: var Scene; art: openArray[string]; x0, y0: int) =
  ## Puts the art on the canvas and remembers where, so it can move later.
  for r, row in art:
    let y = y0 + r
    if y < 0 or y >= s.fig.h: continue
    for col, ch in row:
      let t = cellFor(ch)
      let x = x0 + col
      if t == cEmpty or x < 0 or x >= s.fig.w: continue
      let i = y * s.fig.w + x
      s.fig.cell[i] = t; s.fig.age[i] = 0
      s.stamped.add int32(i)

proc unstamp(s: var Scene) =
  for i in s.stamped:
    if s.fig.cell[i] in {cBone, cDark, cVoid, cEye, cScreen}: s.fig.cell[i] = cEmpty
    s.fig.stain[i] = 0
  s.stamped.setLen(0)

proc setCell(s: var Scene; x, y: int; t: uint8) =
  if x < 0 or x >= s.fig.w or y < 0 or y >= s.fig.h: return
  let i = y * s.fig.w + x
  s.fig.cell[i] = t; s.fig.age[i] = 0
  s.stamped.add int32(i)

proc trefoil(s: var Scene; cx, cy: float32) =
  ## The hazard symbol: a dot, and three 60° blades pointing up-left, up-right and down.
  for y in int(cy) - 6 .. int(cy) + 6:
    for x in int(cx) - 6 .. int(cx) + 6:
      let dx = float32(x) + 0.5 - cx
      let dy = cy - (float32(y) + 0.5)                  # up is positive
      let r = sqrt(dx * dx + dy * dy)
      var a = arctan2(dy, dx) * 180 / PI                # -180 .. 180
      if a < 0: a += 360
      let blade = abs(a - 150) < 30 or abs(a - 30) < 30 or abs(a - 270) < 30
      if r < 1.5 or (blade and r > 2.5 and r < 6.2):
        let i = y * s.fig.w + x
        if s.fig.cell[i] == cBone: s.fig.cell[i] = cEye

# ───────────────────────────── setup ──────────────────────────────────

proc setupFigure(s: var Scene) =
  let k = s.k
  proc at(frame: int): int = int(float32(frame) * k)
  s.fig = newCanvas(FigCols, FigRows, floor = true, s.th.viscosity)
  s.glow = newSeq[uint32](FigCols * FigRows)
  s.tearAt = at(14)
  s.lookAt = 0
  case s.th.figure
  of figSkull:
    s.ox = 3; s.oy = 4; s.artH = SkullArt.len
    s.stamp(SkullArt, s.ox, s.oy)
    for (x, start, len) in [(12, 4, 34), (7, 10, 28), (17, 16, 30)]:   # it rains on the skull
      s.spouts.add Spout(x: s.ox + x, y: 0, jitter: 1, start: at(start), stop: at(start + len),
                         rate: 0.85, idleRate: 0.017)
    for ex in [5, 18]:                                                  # and the skull weeps
      s.fig.drips.add Drip(x: s.ox + ex, y0: s.oy + 14, maxLen: 99, tear: true,
                           head: float32(s.oy + 14))
  of figDrum:
    s.ox = 5; s.oy = 7; s.artH = DrumArt.len
    s.stamp(DrumArt, s.ox, s.oy)
    s.trefoil(float32(s.ox) + 10, float32(s.oy) + 10)
    s.spouts.add Spout(x: s.ox + 9, y: s.oy - 1, jitter: 1, start: at(4), stop: at(44),
                       rate: 0.75, idleRate: 0.015)                     # over the lid
    for hx in [s.ox - 1, s.ox + 20]:                                    # out of the punctures
      s.spouts.add Spout(x: hx, y: s.oy + 18, start: at(20), stop: -1, rate: 0.3,
                         idleRate: 0.04)
  of figGhost:
    s.ox = 5; s.oy = 5; s.artH = GhostArts[0].len
    s.fig.stainable = false        # it moves; nothing sticks to a ghost
    s.stamp(GhostArts[0], s.ox, s.oy)
    for tx in [1, 9, 18]:          # it drips from its hem
      s.spouts.add Spout(x: s.ox + tx, y: s.oy + s.artH, start: at(12), stop: -1, rate: 0.22,
                         idleRate: 0.03, follow: true)
  of figTv:
    s.ox = 2; s.oy = 6; s.artH = TvArt.len
    s.stamp(TvArt, s.ox, s.oy)
    s.trackY = float32(s.oy + 7)
    for tx in [6, 11, 15]:         # it seeps out of the bottom of the screen
      s.fig.drips.add Drip(x: s.ox + tx, y0: s.oy + 18, maxLen: 99, tear: true,
                           head: float32(s.oy + 18))
    s.tearAt = at(24)
  of figEye:
    s.ox = 3; s.oy = 3; s.artH = 30
    s.fig.stainable = false        # it writhes
    s.blink = 1                    # it opens during the intro
  of figDemon:
    s.ox = 3; s.oy = 3; s.artH = DemonArt.len
    s.stamp(DemonArt, s.ox, s.oy)
    for mx in [9, 14]:             # lava spills over its jaw
      s.fig.drips.add Drip(x: s.ox + mx, y0: s.oy + 21, maxLen: 99, tear: true,
                           head: float32(s.oy + 21))
  of figCorgi:
    s.ox = 1; s.oy = 7; s.artH = CorgiBase.len
    s.fig.stainable = false        # it fidgets
    s.stamp(CorgiArts[0], s.ox, s.oy)
    for (x, y, rate) in [(26, 11, 0.55'f32), (25, 14, 0.35'f32)]:   # it foams at the mouth
      s.spouts.add Spout(x: s.ox + x, y: s.oy + y, jitter: 1, start: at(10), stop: -1,
                         rate: rate, idleRate: rate / 9, follow: true)

# ───────────────────────────── motion ─────────────────────────────────

proc spark(s: var Scene; kind: SparkKind; x, y, vx, vy, life: float32) =
  if s.sparks.len < 96:
    s.sparks.add Spark(kind: kind, x: x, y: y, vx: vx, vy: vy, life: life, span: life)

proc surface(c: Canvas; x: int): int =
  ## Height of the topmost fluid in a column of the pool, or -1 if the floor is dry.
  var y = c.h - 1
  if c.cell[y * c.w + x] != cFluid: return -1
  while y > 0 and c.cell[(y - 1) * c.w + x] == cFluid: dec y
  y

proc moveEye(s: var Scene; dt: float32) =
  ## Restamps the eye and its tentacles: it looks around, blinks and writhes.
  let f = s.frame
  if s.time >= s.lookAt:
    s.lookTX = float32(rndi(9) - 4); s.lookTY = float32(rndi(3) - 1)
    s.lookAt = s.time + 0.7 + rndf() * 2.0
  s.lookX += (s.lookTX - s.lookX) * 0.3
  s.lookY += (s.lookTY - s.lookY) * 0.3
  let openAt = int(10 * s.k)
  if f < openAt: s.blink = 1
  elif f < openAt * 2: s.blink = 1 - float32(f - openAt) / float32(openAt)
  elif s.blinkT >= 0:
    s.blinkT += dt
    s.blink = max(0'f32, 1 - abs(s.blinkT - 0.12'f32) / 0.12'f32)
    if s.blinkT > 0.24: (s.blinkT = -1; s.blink = 0)
  elif s.idle and chance(0.008): s.blinkT = 0

  s.unstamp()
  let cx = 11.5'f32 + s.lookX
  let cy = 6'f32 + s.lookY
  for r, row in EyeMask:
    for col, ch in row:
      if ch == '.': continue
      let lid = float32(abs(r - 6)) + 0.5 > (1 - s.blink) * 6.6
      let dx = float32(col) - cx
      let dy = float32(r) - cy
      let t =
        if lid or ch == 'd': cDark
        elif abs(dx) < 0.9 and abs(dy) < 3.2: cVoid       # the slit pupil
        elif dx * dx + dy * dy * 1.4 < 21: cEye            # the iris
        else: cBone
      s.setCell(s.ox + col, s.oy + r, t)
  for t, bx in TentBase:
    let len = TentLen[t]
    for j in 0 ..< len:
      let sway = sin(s.time * 1.5 + float32(t) * 1.3 - float32(j) * 0.33) *
                 float32(j) / float32(len) * 3.4
      let x = int(round(float32(s.ox) + 11.5 + float32(bx) + sway))
      let y = s.oy + 11 + j
      s.setCell(x, y, if j == len - 1: cDark else: cBone)
      if j < len * 6 div 10: s.setCell(x + 1, y, cBone)
      if j == len - 1:
        s.tips[t] = (x, y + 1)

proc updateFigure(s: var Scene; dt: float32) =
  let f = s.frame

  # figures that move restamp themselves first
  case s.th.figure
  of figGhost:
    let bob = int(round(sin(s.time * 1.7) * 2))
    let hem = int(s.time * 2.5) mod 2
    if bob != s.bob or hem != s.hem:
      s.bob = bob; s.hem = hem
      s.unstamp(); s.stamp(GhostArts[hem], s.ox, s.oy + bob)
    # now and then it nearly fades away
    if s.fadeT > 0: s.fadeT -= dt
    elif s.idle and chance(0.004): s.fadeT = 0.8
  of figEye: s.moveEye(dt)
  of figCorgi:
    # it pants, faster while the intro is on; an ear flicks and the stump wags now and then
    let jaw = int(s.time * (if s.idle: 3.0 else: 6.0)) mod 2
    if s.earT > 0: s.earT -= dt
    elif chance(if s.idle: 0.006 else: 0.02): s.earT = 0.25
    if s.wagT > 0: s.wagT -= dt
    elif chance(if s.idle: 0.004 else: 0.01): s.wagT = 1.2
    let wag = if s.wagT > 0: int(s.time * 10) mod 2 else: 0
    let pose = jaw + (if s.earT > 0: 2 else: 0) + wag * 4
    if pose != s.pose:
      s.pose = pose; s.bob = jaw   # the foam drops with the jaw
      s.unstamp(); s.stamp(CorgiArts[pose], s.ox, s.oy)
  of figTv:
    s.trackY += 0.45
    if s.trackY > float32(s.oy + 19): s.trackY = float32(s.oy + 6)
    if s.faceLeft > 0: dec s.faceLeft
    elif f == int(50 * s.k) or (s.idle and chance(0.004)): s.faceLeft = 20
    if s.shiftLeft > 0: dec s.shiftLeft
    elif f == int(30 * s.k) or f == int(62 * s.k) or (s.idle and chance(0.012)):
      s.shiftLeft = 4; s.shiftRow = rndi(BodyRows - 3); s.shiftBy = 1 + rndi(3)
  else: discard

  var c = addr s.fig
  for sp in s.spouts:
    if f < sp.start: continue
    let r = if s.idle: sp.idleRate elif sp.stop < 0 or f < sp.stop: sp.rate else: 0'f32
    if r > 0 and chance(r):
      c[].put(sp.x + rndi(sp.jitter + 1), sp.y + (if sp.follow: s.bob else: 0))
  if s.th.figure == figEye and f >= int(16 * s.k):
    for (x, y) in s.tips:
      if chance(if s.idle: 0.03 else: 0.14): c[].put(x, y)
  if f == s.tearAt:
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

  # sparks: bubbles, wisps and embers
  case s.th.figure
  of figDrum:
    if chance(if s.idle: 0.1 else: 0.3):
      let x = rndi(c.w)
      if c[].surface(x) >= 0:
        s.spark(skBubble, float32(x), float32(c.h - 1), 0, -0.3 - rndf() * 0.2, 60)
  of figGhost:
    if chance(if s.idle: 0.07 else: 0.2):
      s.spark(skWisp, float32(s.ox + 3 + rndi(14)), float32(s.oy + s.bob + rndi(6)),
              (rndf() - 0.5) * 0.06, -0.15 - rndf() * 0.15, 25 + rndf() * 30)
  of figCorgi:                     # flies find it
    var flies = 0
    for p in s.sparks: (if p.kind == skFly: inc flies)
    if f > int(20 * s.k) and flies < 3 and chance(0.03):
      s.spark(skFly, float32(s.ox + 20 + rndi(6)), 0, 0, 0.3, 300 + rndf() * 400)
  of figDemon:
    if f > int(6 * s.k) and chance(if s.idle: 0.25 else: 0.6):
      let pick = rndi(10)
      if pick < 4:                 # horn tips
        let hx = if chance(0.5): s.ox else: s.ox + 23
        s.spark(skEmber, float32(hx) + rndf(), float32(s.oy), (rndf() - 0.5) * 0.3,
                -0.3 - rndf() * 0.4, 10 + rndf() * 16)
      elif pick < 6:               # the crown
        s.spark(skEmber, float32(s.ox + 8 + rndi(8)), float32(s.oy + 4), (rndf() - 0.5) * 0.3,
                -0.3 - rndf() * 0.4, 8 + rndf() * 14)
      else:                        # the lava pool spits
        let x = rndi(c.w)
        let y = c[].surface(x)
        if y > 0: s.spark(skEmber, float32(x), float32(y - 1), (rndf() - 0.5) * 0.4,
                          -0.4 - rndf() * 0.5, 6 + rndf() * 12)
  else: discard

  var i = 0
  while i < s.sparks.len:
    var p = addr s.sparks[i]
    p.life -= 1
    case p.kind
    of skBubble:
      p.y += p.vy
      let x = int(p.x)
      let y = int(p.y)
      if y < 0 or c.cell[y * c.w + x] != cFluid:     # it reached the surface: blorp
        p.kind = skPop; p.y = float32(y); p.life = 3; p.span = 3
    of skWisp:
      p.x += p.vx + sin(p.life * 0.35) * 0.18
      p.y += p.vy
    of skEmber:
      p.x += p.vx + (rndf() - 0.5) * 0.25
      p.y += p.vy
      p.vy *= 0.98
    of skPop: discard
    of skFly:                      # buzzes about the head, never lands
      let hx = float32(s.ox + 22) - p.x
      let hy = float32(s.oy + 4) - p.y
      p.vx = clamp(p.vx * 0.85 + (rndf() - 0.5) * 0.9 + hx * 0.02, -1.2, 1.2)
      p.vy = clamp(p.vy * 0.85 + (rndf() - 0.5) * 0.7 + hy * 0.02, -0.9, 0.9)
      p.x += p.vx; p.y += p.vy
      if p.y < 0: p.y = 0
    if p.life <= 0 or p.y < 0 or p.x < 0 or p.x >= float32(c.w): s.sparks.del(i)
    else: inc i

  for g in s.glow.mitems: g = NoColor
  for p in s.sparks:
    let x = int(p.x)
    let y = int(p.y)
    if x < 0 or x >= c.w or y < 0 or y >= c.h: continue
    let t = p.life / p.span                          # 1 when born, 0 when gone
    s.glow[y * c.w + x] =
      case p.kind
      of skBubble: rgb(s.th.fresh).toward(0.6, s.th.wet)
      of skPop: rgb(s.th.wet)
      of skWisp: mixc(s.th.dry, s.th.wet, t)
      of skFly: mixc((0, 0, 0), s.th.value, 0.55)
      of skEmber:
        if t > 0.6: mixc(s.th.fresh, s.th.wet, (t - 0.6) / 0.4)
        else: mixc(s.th.dry, s.th.fresh, t / 0.6)

# ───────────────────────────── coloring ───────────────────────────────

proc bodyCol(s: Scene; c: Canvas; x, y, i: int): uint32 =
  let th = s.th
  var col = mixc(th.boneTop, th.boneBot, float32(y - s.oy - s.bob) / float32(s.artH))
  case th.figure
  of figDrum:                      # a cylinder: a highlight left of center, dark sides
    let u = (float32(x - s.ox) - 8) / 11
    col = col.toward(min(1'f32, abs(u)) * 0.6, (0, 0, 0))
    if abs(u) < 0.12: col = col.toward(0.3, th.boneRim)
  of figGhost:                     # it flickers, and sometimes almost fades away
    let fade = 0.12'f32 * (0.5 + 0.5 * sin(s.time * 9)) + (if s.fadeT > 0: 0.7'f32 else: 0)
    col = col.toward(fade, (0, 0, 0))
  else: discard
  if x == 0 or c.cell[i - 1] in {cEmpty, cFluid}: col = col.toward(0.3, th.boneRim)
  elif x == c.w - 1 or c.cell[i + 1] in {cEmpty, cFluid}: col = col.toward(0.4, (6, 2, 2))
  if c.cell[i] == cDark: col = col.toward(0.55, (0, 0, 0))
  col

proc eyeCol(s: Scene; x, y, i: int): uint32 =
  let th = s.th
  var p = 0.5'f32 + 0.5'f32 * sin(float32(s.eyePhase))
  case th.figure
  of figDemon:                     # burning: every pixel flickers on its own
    p = 0.35'f32 + float32(hsh(i + s.frame * 13)) / 31 * 0.65
  of figEye:                       # the iris: bright in the middle, darker to the edge
    let dx = float32(x - s.ox) - 11.5 - s.lookX
    let dy = float32(y - s.oy) - 6 - s.lookY
    p = (1 - min(1'f32, sqrt(dx * dx + dy * dy * 1.4) / 4.6)) * (0.7 + 0.3 * p)
  of figTv:                        # the power light and the antenna tips blink
    p = if int(s.time * 2) mod 2 == 0: 1 else: 0.15
  of figGhost:
    p = 0.6 + 0.4 * p
  else: discard
  mixc(th.eyeLo, th.eyeHi, p)

proc screenCol(s: Scene; x, y, i: int): uint32 =
  ## The TV: dark, then a line that opens up, then static with a rolling tracking band.
  ## The corgi's pale fur and fangs use this too.
  let th = s.th
  if th.figure == figCorgi:
    let pale = mixc(th.boneRim, th.value, 0.45)
    let fade = clamp(float32(s.frame) / (12'f32 * s.k), 0'f32, 1'f32)
    return mixc((0, 0, 0), pale.toC, fade * (1 - float32(y - s.oy) / float32(s.artH) * 0.5))
  let onAt = int(8 * s.k)
  let openAt = int(16 * s.k)
  let mid = float32(s.oy) + 12.5
  if not s.done:
    if s.frame < onAt: return rgb(6, 6, 8)
    if s.frame < openAt:
      let spread = float32(s.frame - onAt) / float32(max(1, openAt - onAt)) * 7
      return if abs(float32(y) - mid) < spread: rgb(th.value).toward(0.5, th.wet) else: rgb(6, 6, 8)
  let n = float32(hsh(i * 7 + s.frame * 131)) / 31
  var col = mixc(th.boneBot, th.value, n * 0.55)
  if abs(float32(y) - s.trackY) < 1.2: col = col.toward(0.45, th.wet)
  if s.faceLeft > 0:
    let fx = x - s.ox - 2
    let fy = y - s.oy - 7
    if fy >= 0 and fy < TvFace.len and fx >= 0 and fx < TvFace[0].len:
      case TvFace[fy][fx]
      of '#': col = col.toward(0.75, th.hot)
      of 'v': col = rgb(0, 0, 0)
      else: discard
  col
