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


def tour(mode):
    """mode: 'light' or 'dark'"""
    p = mode[0]
    launch()
    shot(f"{p}_home")
    adb("shell input swipe 603 1900 603 900 900"); time.sleep(3)
    shot(f"{p}_home2")
    adb("shell input swipe 603 900 603 1900 900"); time.sleep(3)
    for name in TABS[1:]:
        tab(name)
        shot(f"{p}_{name}")
    tab("more")
    adb("shell input swipe 603 1900 603 1000 900"); time.sleep(3)
    shot(f"{p}_more2")
    adb("shell input swipe 603 1000 603 1900 900"); time.sleep(3)
    # «المزيد» from the top: my page, then the mushaf card, the khatma, prayer, adhkar.
    for key, y in TAPS.get("more", []):
        tab("more", 4)
        tap(603, y, 8)
        shot(f"{p}_{key}")
        back()
    tab("home", 5)
    for key, y in TAPS.get("home", []):
        tap(603, y, 8)
        shot(f"{p}_{key}")
        back()


# Places inside pages (y in px), filled in after looking at the first pictures.
import json
TAPS = json.loads(os.environ.get("TAPS", "{}"))

adb("shell settings put secure immersive_mode_confirmations confirmed")
adb("shell settings put global policy_control immersive.full=*")
adb("shell cmd uimode night no")
tour("light")
adb("shell cmd uimode night yes")
time.sleep(3)
tour("dark")
print("alive:", adb(f"shell pidof {PKG}").strip() or "NOT RUNNING")
