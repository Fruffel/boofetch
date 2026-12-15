"""Render boofetch to an image, so you (or an agent) can see a theme without a terminal.

    uv run --with pillow scripts/preview.py -t slime                 # final frame → preview-slime.png
    uv run --with pillow scripts/preview.py -t ./my.theme --gif 6    # 6 s of animation → .gif
    uv run --with pillow scripts/preview.py -t vhs --sheet 8         # 8 frames side by side → .png
    uv run --with pillow scripts/preview.py --gallery -o assets/themes.png --anonymize
    uv run --with pillow scripts/preview.py --gallery --gif 4 -o assets/figures.gif   # every figure, idling

It runs bin/boofetch (build it first: mise run build) in a pseudo-terminal of a fixed size,
reads the escape codes it writes, and draws them. Linux and macOS.
"""
import argparse, fcntl, getpass, os, pty, re, select, shutil, socket, struct, subprocess, termios, time
from PIL import Image, ImageDraw, ImageFont

COLS, ROWS, CW, CH = 100, 30, 10, 20
BG, DEF = (8, 6, 6), (200, 200, 200)
TOK = re.compile(r"\x1b\[([0-9;?]*)([A-Za-z])|(.)", re.S)


def find_font(bold=False):
    """A monospace font from fontconfig, or Pillow's built-in one."""
    if shutil.which("fc-match"):
        style = "Bold" if bold else "Regular"
        path = subprocess.run(["fc-match", "-f", "%{file}", f"monospace:style={style}"],
                              capture_output=True, text=True).stdout.strip()
        if path and os.path.exists(path):
            return ImageFont.truetype(path, 16)
    return ImageFont.load_default(size=16)


FONT, BOLD = find_font(), find_font(bold=True)


def run(args, seconds):
    """Run boofetch in a pty of COLS x ROWS; press a key after `seconds` (0: let it finish)."""
    pid, fd = pty.fork()
    if pid == 0:   # the child: size its terminal before boofetch looks at it
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", ROWS, COLS, 0, 0))
        os.environ["TERM"] = "xterm-256color"
        os.execv(args[0], args)
    out, start, sent = b"", time.time(), False
    while True:
        if seconds and not sent and time.time() - start > seconds:
            os.write(fd, b"q"); sent = True
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try:
                chunk = os.read(fd, 65536)
            except OSError:
                break
            if not chunk:
                break
            out += chunk
        elif os.waitpid(pid, os.WNOHANG)[0]:
            break
    return out.decode("utf-8", "replace")


REPLACE = []   # (old, new) pairs applied to the output before drawing


def scrub(text):
    for old, new in REPLACE:
        text = text.replace(old, new)
    return text


def frames(text):
    """Yield an image per frame: boofetch moves the cursor up to start each new one."""
    text = scrub(text)
    grid = [[(" ", DEF, None, False) for _ in range(COLS)] for _ in range(ROWS)]
    row = col = 0
    fg, bg, bold = DEF, None, False

    def snap():
        img = Image.new("RGB", (COLS * CW + 24, ROWS * CH + 16), BG)
        d = ImageDraw.Draw(img)
        for r in range(ROWS):
            for c in range(COLS):
                ch, f, b, bo = grid[r][c]
                x, y = 12 + c * CW, 8 + r * CH
                if b: d.rectangle([x, y, x + CW - 1, y + CH - 1], fill=b)
                if ch == "▀": d.rectangle([x, y, x + CW - 1, y + CH // 2 - 1], fill=f)
                elif ch == "▄": d.rectangle([x, y + CH // 2, x + CW - 1, y + CH - 1], fill=f)
                elif ch == "█": d.rectangle([x, y, x + CW - 1, y + CH - 1], fill=f)
                elif ch == "░": d.rectangle([x + 1, y + 3, x + CW - 2, y + CH - 4], fill=f)
                elif "⠀" <= ch <= "⣿":
                    bits = ord(ch) - 0x2800
                    for k, (dx, dy) in enumerate([(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2), (0, 3), (1, 3)]):
                        if bits >> k & 1:
                            d.rectangle([x + 2 + dx * 5, y + 2 + dy * 5, x + 4 + dx * 5, y + 4 + dy * 5], fill=f)
                elif ch != " ": d.text((x, y + 1), ch, font=BOLD if bo else FONT, fill=f)
        return img

    for m in TOK.finditer(text):
        if m.group(3) is not None:
            ch = m.group(3)
            if ch == "\n": row = min(ROWS - 1, row + 1)
            elif ch == "\r": col = 0
            elif ch >= " " and col < COLS:
                grid[row][col] = (ch, fg, bg, bold); col += 1
            continue
        args, cmd = m.group(1), m.group(2)
        if cmd == "A":
            yield snap()
            row = max(0, row - int(args or 1))
        elif cmd == "K":
            for c in range(col, COLS): grid[row][c] = (" ", fg, bg, bold)
        elif cmd == "m":
            p = [int(x) for x in args.split(";") if x] or [0]
            i = 0
            while i < len(p):
                if p[i] in (38, 48) and i + 4 < len(p) and p[i + 1] == 2:
                    if p[i] == 38: fg = tuple(p[i + 2:i + 5])
                    else: bg = tuple(p[i + 2:i + 5])
                    i += 5; continue
                if p[i] == 0: fg, bg, bold = DEF, None, False
                elif p[i] == 1: bold = True
                elif p[i] == 22: bold = False
                elif p[i] == 39: fg = DEF
                elif p[i] == 49: bg = None
                i += 1
    yield snap()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-t", "--theme", default="blood", help="a theme name or a path to a .theme file")
    ap.add_argument("--gif", type=float, metavar="SECONDS", help="record this long into an animated GIF")
    ap.add_argument("--sheet", type=int, metavar="N", help="N frames from intro and idle, side by side")
    ap.add_argument("--gallery", action="store_true", help="every built-in theme's final frame in a grid")
    ap.add_argument("--anonymize", action="store_true", help="show victim@crypt instead of your user and host")
    ap.add_argument("--replace", action="append", default=[], metavar="OLD=NEW", help="swap text before drawing")
    ap.add_argument("-o", "--out", help="output file (default preview-THEME.png/.gif)")
    ap.add_argument("--bin", default=os.path.join(os.path.dirname(__file__), "..", "bin", "boofetch"))
    a = ap.parse_args()
    name = os.path.splitext(os.path.basename(a.theme))[0]
    exe = os.path.abspath(a.bin)
    if not os.path.exists(exe):
        raise SystemExit(f"{exe} doesn't exist yet: run 'mise run build' first")
    if a.anonymize:
        user, host = getpass.getuser(), socket.gethostname().split(".")[0]
        # longer, more specific strings first: user@host before the bare user name
        REPLACE.extend([(f"{user}@{host}", "victim@crypt"), (user.upper(), "VICTIM"), (user, "victim")])
    for r in a.replace:
        old, _, new = r.partition("=")
        REPLACE.append((old, new))

    if a.gallery:
        # only the built-ins: a theme of yours with the same name would replace one
        import tempfile
        os.environ["XDG_CONFIG_HOME"] = tempfile.mkdtemp(prefix="boofetch-preview-")
        here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "themes")
        names = sorted(f[:-6] for f in os.listdir(here) if f.endswith(".theme"))
        names.remove("blood"); names.insert(0, "blood")
        if a.gif:
            # just the figures, idling side by side: crop each frame to the left panel
            box = (12 + 1 * CW, 8 + 8 * CH, 12 + 33 * CW, 8 + 25 * CH)
            clips = []
            for n in names:
                imgs = list(frames(run([exe, "-t", n], 3 + a.gif)))[1:]
                clips.append([im.crop(box) for im in imgs[84:]])    # past the 84-frame intro
            count = min(len(c) for c in clips)
            w, h = clips[0][0].size
            cols = 3
            out_frames = []
            for f in range(count):
                sheet = Image.new("RGB", (w * cols, (h + 26) * -(-len(clips) // cols)), BG)
                d = ImageDraw.Draw(sheet)
                for i, (n, c) in enumerate(zip(names, clips)):
                    x, y = (i % cols) * w, (i // cols) * (h + 26)
                    d.text((x + 14, y + 6), n, font=BOLD, fill=(150, 140, 140))
                    sheet.paste(c[f], (x, y + 26))
                out_frames.append(sheet.resize((sheet.width * 2 // 3, sheet.height * 2 // 3), Image.LANCZOS))
            # one palette for every frame, from a few frames stacked: six themes' colors stay put
            picks = out_frames[::max(1, len(out_frames) // 6)]
            stack = Image.new("RGB", (picks[0].width, picks[0].height * len(picks)))
            for i, im in enumerate(picks): stack.paste(im, (0, i * im.height))
            pal = stack.quantize(colors=256, method=Image.Quantize.MEDIANCUT)
            out_frames = [im.quantize(palette=pal, dither=Image.Dither.NONE) for im in out_frames]
            out = a.out or "figures.gif"
            out_frames[0].save(out, save_all=True, append_images=out_frames[1:], duration=66,
                               loop=0, optimize=True)
            print(out)
            return
        shots = [list(frames(run([exe, "-s", "-t", n], 0)))[-1] for n in names]
        w, h = shots[0].size
        cols = 2
        grid = Image.new("RGB", (w * cols + 12, (h + 34) * -(-len(shots) // cols)), BG)
        d = ImageDraw.Draw(grid)
        for i, (n, im) in enumerate(zip(names, shots)):
            x, y = (i % cols) * (w + 12), (i // cols) * (h + 34)
            d.text((x + 14, y + 8), f"--theme {n}", font=BOLD, fill=(150, 140, 140))
            grid.paste(im, (x, y + 30))
        out = a.out or "themes.png"
        grid.resize((grid.width * 2 // 3, grid.height * 2 // 3), Image.LANCZOS).save(out, optimize=True)
    elif a.gif or a.sheet:
        secs = a.gif or 7
        imgs = list(frames(run([exe, "-t", a.theme], secs)))[1:]
        if a.gif:
            out = a.out or f"preview-{name}.gif"
            durs = [33 if i < 84 else 66 for i in range(len(imgs))]
            pal = [im.convert("P", palette=Image.ADAPTIVE, colors=96) for im in imgs]
            pal[0].save(out, save_all=True, append_images=pal[1:], duration=durs, loop=0, optimize=True)
        else:
            out = a.out or f"preview-{name}.png"
            picks = [imgs[round(i * (len(imgs) - 1) / (a.sheet - 1))] for i in range(a.sheet)]
            crop = [im.crop((0, 0, 44 * CW, im.height)) for im in picks]     # just the figure
            cols = min(4, a.sheet)
            sheet = Image.new("RGB", (crop[0].width * cols, crop[0].height * -(-a.sheet // cols)), BG)
            for i, im in enumerate(crop):
                sheet.paste(im, ((i % cols) * im.width, (i // cols) * im.height))
            sheet.save(out)
    else:
        out = a.out or f"preview-{name}.png"
        list(frames(run([exe, "-s", "-t", a.theme], 0)))[-1].save(out)
    print(out)


if __name__ == "__main__":
    main()
