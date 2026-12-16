"""Pictures of «ابن الشابرة» for its store page, taken on an Android emulator
(1206x2622, the size of a 6.1-inch iPhone screen). Moves through the app by
the names of its buttons (read from the screen's accessibility tree), keeps a
picture and the tree of each page in out/."""
import os, re, subprocess, sys, time

PKG = "com.ibnalshabira.ibn_alshabira"
OUT = "out"
os.makedirs(OUT, exist_ok=True)


def sh(cmd, check=False):
    r = subprocess.run(cmd, shell=True, capture_output=True, text=True)
    return r.stdout


def adb(cmd):
    return sh("adb " + cmd)


def shot(name):
    sh(f"adb exec-out screencap -p > {OUT}/{name}.png")
    print("picture", name, flush=True)


def tree(name=None):
    adb("shell uiautomator dump /sdcard/u.xml")
    x = adb("shell cat /sdcard/u.xml")
    if name:
        open(f"{OUT}/{name}.xml", "w").write(x)
    return x


def nodes(x):
    for m in re.finditer(r'<node [^>]*?(?:text="([^"]*)")[^>]*?(?:content-desc="([^"]*)")[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
        t, d, a, b, c, e = m.groups()
        yield (t or "") + " " + (d or ""), (int(a) + int(c)) // 2, (int(b) + int(e)) // 2, int(c) - int(a), int(e) - int(b)


def tap_text(*labels, below=0, wait=5, x=None):
    x = x or tree()
    for lab in labels:
        for txt, cx, cy, w, h in nodes(x):
            if lab in txt and cy > below and w > 0 and h > 0:
                adb(f"shell input tap {cx} {cy}")
                print("tap", lab, cx, cy, flush=True)
                time.sleep(wait)
                return True
    print("not found:", labels, flush=True)
    return False


def dismiss():
    for _ in range(3):
        if not tap_text("حسنًا", "حسناً", "إغلاق", "لاحقًا", "لاحقاً", "متابعة", "ابدأ", "تخطي", "Allow", "السماح", wait=3):
            break


def back(n=1):
    for _ in range(n):
        adb("shell input keyevent 4")
        time.sleep(3)


def launch(wait=45):
    adb(f"shell am force-stop {PKG}")
    adb(f"shell monkey -p {PKG} -c android.intent.category.LAUNCHER 1")
    time.sleep(wait)
    print("running:", adb(f"shell pidof {PKG}").strip() or "NO", "| screen:", adb("shell wm size").strip(), flush=True)
    x = tree()
    print("nodes:", len(list(nodes(x))), "app nodes:", x.count(PKG), flush=True)
    dismiss()


# The app draws its own bottom bar (Flutter), so its buttons are tapped by place:
# screen 402x874 dp at 3 px/dp; the bar is 66 dp high, 10 dp above the bottom, 12 dp in from
# each side; the round search button (66 dp) is on the left, and the six places fill the rest
# from the right: home, books, saved, ask, scholars, more.
BAR_Y = (874 - 10 - 33) * 3
def bar(i):
    return int((390 - 5 - (i + 0.5) * (302 - 10) / 6) * 3)

TABS = ["home", "books", "saved", "ask", "scholars", "more"]


def tab(name, wait=7):
    adb(f"shell input tap {bar(TABS.index(name))} {BAR_Y}")
    time.sleep(wait)


def tap(x, y, wait=7):
    adb(f"shell input tap {x} {y}")
    time.sleep(wait)


def tour():
    launch()
    tap(100, 60, 5)            # «تخطي»: past the welcome pages
    tab("home", 6)
    shot("l_home")
    adb("shell input swipe 603 1900 603 900 900"); time.sleep(3)
    shot("l_home2")
    adb("shell input swipe 603 900 603 1900 900"); time.sleep(3)
    tap(804, 804, 8); shot("l_read"); back()           # the newest post of the channel
    tap(804, 1729, 8); shot("l_chapter")               # a chapter (باب) of answers
    tap(603, 1150, 8); shot("l_read2"); back(); back()
    for name in ("books", "saved", "ask", "scholars", "more"):
        tab(name)
        shot(f"l_{name}")
    for key, y in (("mushaf", 631), ("khatma", 872), ("prayer", 1113), ("adhkar", 1355)):
        tab("more", 4)
        tap(603, y, 9)
        shot(f"l_{key}")
        back()
    # the dark look, by the moon button at the top of home
    tab("home", 5)
    tap(270, 100, 6)
    shot("d_home")
    tap(804, 804, 8); shot("d_read"); back()
    tab("more"); shot("d_more")
    tab("more", 4); tap(603, 631, 9); shot("d_mushaf"); back()
    tab("home", 4); tap(270, 100, 4)   # back to light


# The emulator can take a while to be ready after boot: wait, and install (again) if needed.
for _ in range(30):
    sh("adb wait-for-device")
    if adb("shell getprop sys.boot_completed").strip() == "1" and adb("shell pm path android").strip():
        break
    time.sleep(10)
for _ in range(5):
    if PKG in adb(f"shell pm list packages {PKG}"):
        break
    print(sh("adb install -r app.apk 2>&1"), flush=True)
    time.sleep(10)
adb("shell wm density 480")
adb("shell settings put secure immersive_mode_confirmations confirmed")
adb("shell settings put global policy_control immersive.full=*")
tour()
print("alive:", adb(f"shell pidof {PKG}").strip() or "NOT RUNNING")
