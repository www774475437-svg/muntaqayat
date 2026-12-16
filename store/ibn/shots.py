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


def tour(mode):
    """mode: 'light' or 'dark'"""
    p = mode[0]
    launch()
    shot(f"{p}_home"); tree(f"{p}_home")
    adb("shell input swipe 603 1900 603 900 900"); time.sleep(3)
    shot(f"{p}_home2"); tree(f"{p}_home2")
    adb("shell input swipe 603 900 603 1900 900"); time.sleep(3)
    for lab in ("الكتب", "المحفوظات", "اسأل الشيخ", "المشايخ الثقات", "المزيد"):
        if tap_text(lab, below=2100, wait=7):
            key = {"الكتب": "books", "المحفوظات": "saved", "اسأل الشيخ": "ask", "المشايخ الثقات": "scholars", "المزيد": "more"}[lab]
            shot(f"{p}_{key}"); tree(f"{p}_{key}")
    # From «المزيد»: the tools the sheikh's readers use most.
    for lab, key in (("المصحف", "mushaf"), ("الأذكار", "adhkar"), ("الختمة", "khatma"), ("أوقات الصلاة", "prayer"), ("الدروس", "lessons")):
        tap_text("المزيد", below=2100, wait=5)
        if tap_text(lab, below=250, wait=8):
            shot(f"{p}_{key}"); tree(f"{p}_{key}")
            back()
    # Home: open the first answer / article shown.
    tap_text("الرئيسية", below=2100, wait=5)
    x = tree()
    cands = [n for n in nodes(x) if len(n[0]) > 60 and 500 < n[2] < 2000]
    if cands:
        _, cx, cy, _, _ = cands[0]
        adb(f"shell input tap {cx} {cy}"); time.sleep(7)
        shot(f"{p}_read"); tree(f"{p}_read")
        back()
    # A chapter (باب) of answers
    if tap_text("الأخلاق", "العقيدة", "الصيام", "النكاح", below=900, wait=7):
        shot(f"{p}_chapter"); tree(f"{p}_chapter")
        if not os.path.exists(f"{OUT}/{p}_read.png"):
            cands = [n for n in nodes(tree()) if len(n[0]) > 60 and 600 < n[2] < 2100]
            if cands:
                adb(f"shell input tap {cands[0][1]} {cands[0][2]}"); time.sleep(7)
                shot(f"{p}_read"); tree(f"{p}_read"); back()
        back()


adb("shell settings put secure immersive_mode_confirmations confirmed")
adb("shell settings put global policy_control immersive.full=*")
adb("shell cmd uimode night no")
tour("light")
adb("shell cmd uimode night yes")
time.sleep(3)
tour("dark")
print("alive:", adb(f"shell pidof {PKG}").strip() or "NOT RUNNING")
