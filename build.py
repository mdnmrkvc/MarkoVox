import subprocess, pathlib, plistlib, shutil, glob, sys, zipfile, os, struct
from PIL import Image
P = pathlib.Path(__file__).resolve().parent
MAC = sys.platform == 'darwin'     # Xcode's tools and SDK, needed for Apple Intelligence
I = P/'tc/linux/iphone'
if MAC: SDK = subprocess.check_output(['xcrun', '--sdk', 'iphoneos', '--show-sdk-path'], text=True).strip()
else: SDK = P/'sdks/iPhoneOS16.5.sdk'
app = P/'app'; out = P/'out'
shutil.rmtree(out, ignore_errors=True)
A = out/'Payload/LocalWhisper.app'; X = A/'PlugIns/LocalWhisperKeyboard.appex'; X.mkdir(parents=True)
ID = 'com.medin.MarkoVox'; KID = ID+'.Keyboard'; GROUP = 'group.'+ID

def compile(module, dirs, dest, extra):
    src = [f for d in dirs for f in sorted(glob.glob(str(app/d/'*.swift')))]
    tool = ['xcrun', '--sdk', 'iphoneos', 'swiftc'] if MAC else [str(I/'bin/swiftc'), '-resource-dir', str(I/'lib/swift'), '-use-ld='+str(I/'bin/ld')]
    cmd = [*tool, '-target', 'arm64-apple-ios16.0', '-sdk', str(SDK), '-swift-version', '5', '-O', '-wmo', '-parse-as-library', '-module-name', module,
           '-Xlinker', '-rpath', '-Xlinker', '/usr/lib/swift', *extra, *src, '-o', str(dest)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    errs = [l for l in r.stderr.splitlines() if 'error:' in l]
    if os.environ.get('GITHUB_ACTIONS'):
        for l in errs[:10]: print('::error::' + l)
    print(module, 'exit', r.returncode); print('\n'.join(errs[:40]) if errs else r.stderr[-2000:])
    if r.returncode: sys.exit(1)

compile('LocalWhisper', ['LocalWhisper', 'Shared'], A/'LocalWhisper', [])
compile('LocalWhisperKeyboard', ['LocalWhisperKeyboard', 'Shared'], X/'LocalWhisperKeyboard',
        ['-application-extension', '-Xlinker', '-e', '-Xlinker', '_NSExtensionMain'])

def plist(srcdir, dest, exe, bid, ptype, extra):
    d = plistlib.loads((app/srcdir/'Info.plist').read_bytes())
    d.pop('LWDefaultServerURL', None); d.pop('NSLocalNetworkUsageDescription', None)
    d.update(CFBundleDevelopmentRegion='en', CFBundleExecutable=exe, CFBundleIdentifier=bid, CFBundleName='MarkoVox', CFBundleDisplayName='MarkoVox',
             CFBundlePackageType=ptype, CFBundleShortVersionString='1.0.5', CFBundleVersion='42',
             CFBundleSupportedPlatforms=['iPhoneOS'], MinimumOSVersion='16.0', UIDeviceFamily=[1], DTPlatformName='iphoneos',
             LWAppGroupID=GROUP, LWKeyboardBundleID=KID,
             NSMicrophoneUsageDescription='MarkoVox records your voice to turn it into text.',
             NSSpeechRecognitionUsageDescription='Offline mode turns your speech into text on this iPhone.', **extra)
    if 'CFBundleURLTypes' in d: d['CFBundleURLTypes'][0]['CFBundleURLName'] = bid
    if 'NSExtension' in d: d['NSExtension']['NSExtensionPrincipalClass'] = exe+'.KeyboardViewController'
    (dest/'Info.plist').write_bytes(plistlib.dumps(d))
    shutil.copy(app/'Shared/PrivacyInfo.xcprivacy', dest)

icon = Image.open(app/'LocalWhisper/Assets.xcassets/AppIcon.appiconset/AppIcon.png').convert('L').convert('RGB')
for n, px in (('AppIcon60x60@2x.png', 120), ('AppIcon60x60@3x.png', 180)):
    icon.resize((px, px), Image.LANCZOS).save(A/n)
plist('LocalWhisper', A, 'LocalWhisper', ID, 'APPL',
      {'CFBundleIcons': {'CFBundlePrimaryIcon': {'CFBundleIconFiles': ['AppIcon60x60']}}})
for f in ('words.txt', 'bigrams.bin'): shutil.copy(app/'LocalWhisperKeyboard'/f, X)
plist('LocalWhisperKeyboard', X, 'LocalWhisperKeyboard', KID, 'XPC!', {})

def mark_sdk(path, major):
    # Tell iOS to use the current system design (it keys this off the linked SDK version).
    d = bytearray(path.read_bytes()); n = struct.unpack_from('<I', d, 16)[0]; o = 32; done = False
    for _ in range(n):
        c, size = struct.unpack_from('<II', d, o)
        if c == 0x32: struct.pack_into('<I', d, o + 16, major << 16); done = True
        o += size
    assert done; path.write_bytes(d)

for b in (X/'LocalWhisperKeyboard', A/'LocalWhisper'):
    mark_sdk(b, 26)

ent = out/'ent.plist'
ent.write_bytes(plistlib.dumps({'com.apple.security.application-groups': [GROUP]}))
for b in (X/'LocalWhisperKeyboard', A/'LocalWhisper'):
    subprocess.run(['ldid' if MAC else str(I/'bin/ldid'), '-S'+str(ent), str(b)], check=True)
ipa = P/'MarkoVox.ipa'; ipa.unlink(missing_ok=True)
with zipfile.ZipFile(ipa, 'w', zipfile.ZIP_DEFLATED) as z:
    for f in sorted((out/'Payload').rglob('*')):
        z.write(f, f.relative_to(out))
print('built', ipa, ipa.stat().st_size)
