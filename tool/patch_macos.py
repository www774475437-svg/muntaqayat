"""Settings of the Mac version: name, window size, permissions, sign-in, minimum system."""
import pathlib, plistlib, re

m = pathlib.Path('macos')
IOS_CLIENT = "581548975960-c9fut35d4qqov4qqe4pgs3mad1h8qam3"

cfg = m / 'Runner/Configs/AppInfo.xcconfig'
s = cfg.read_text()
s = re.sub(r'PRODUCT_NAME = .*', 'PRODUCT_NAME = Muntaqayat', s)
s = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = .*', 'PRODUCT_BUNDLE_IDENTIFIER = com.muntaqayat.muntaqayat', s)
cfg.write_text(s)

p = m / 'Runner/Info.plist'
d = plistlib.loads(p.read_bytes())
d['CFBundleDisplayName'] = 'منتقيات الشعر'
d['NSMicrophoneUsageDescription'] = 'يُستعمل الميكروفون للبحث بالصوت عن بيت من الشعر، ولتسميع ما تحفظه.'
d['NSSpeechRecognitionUsageDescription'] = 'يُحوَّل صوتك إلى نص للبحث عن البيت الذي تنطق به.'
d['LSApplicationCategoryType'] = 'public.app-category.books'
d['ITSAppUsesNonExemptEncryption'] = False
d['GIDClientID'] = IOS_CLIENT + '.apps.googleusercontent.com'
d['CFBundleURLTypes'] = [{'CFBundleTypeRole': 'Editor', 'CFBundleURLSchemes': ['com.googleusercontent.apps.' + IOS_CLIENT]}]
p.write_bytes(plistlib.dumps(d))

ent = {
    'com.apple.security.app-sandbox': True,
    'com.apple.security.network.client': True,
    'com.apple.security.device.audio-input': True,
    'com.apple.security.files.user-selected.read-write': True,
    'com.apple.developer.applesignin': ['Default'],
}
for name in ('DebugProfile.entitlements', 'Release.entitlements'):
    f = m / 'Runner' / name
    e = plistlib.loads(f.read_bytes()) if f.exists() else {}
    e.update(ent)
    f.write_bytes(plistlib.dumps(e))

# a laptop-shaped window to start with
w = m / 'Runner/MainFlutterWindow.swift'
s = w.read_text()
s = s.replace('let windowFrame = self.frame',
              'var windowFrame = self.frame\n    windowFrame.size = NSSize(width: 1280, height: 800)')
w.write_text(s)

pod = m / 'Podfile'
s = pod.read_text()
s = re.sub(r"#?\s*platform :osx, '[\d.]+'", "platform :osx, '10.15'", s, count=1)
pod.write_text(s)
pbx = m / 'Runner.xcodeproj/project.pbxproj'
s = pbx.read_text()
s = re.sub(r'MACOSX_DEPLOYMENT_TARGET = [\d.]+;', 'MACOSX_DEPLOYMENT_TARGET = 10.15;', s)
pbx.write_text(s)
print('mac patched')
