#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR="$(python3 - <<'PY'
import pathlib,re,plistlib
paths = [x for x in pathlib.Path('/Applications').glob('Xcode*.app') if 'beta' not in x.name.lower()]
def version(x):
 return tuple(map(int,re.findall(r'\d+',plistlib.loads((x/'Contents/Info.plist').read_bytes())['CFBundleShortVersionString'])))
print(max(paths,key=version)/'Contents/Developer')
PY
)"
xcodebuild -version
arch="$(uname -m)"
OUT="$PWD/out"
SIM="$PWD/Smoke.app"
mkdir -p "$OUT" "$SIM/Lessons"
python3 - "$SIM" <<'PY'
import plistlib,sys,pathlib
info=dict(CFBundleExecutable="OfflineHost",CFBundleIdentifier="org.example.offlinehost",CFBundleName="OfflineHost",CFBundleVersion="2",CFBundleShortVersionString="1.1",CFBundlePackageType="APPL",CFBundleDevelopmentRegion="en",UIDeviceFamily=[1],MinimumOSVersion="17.0",UILaunchScreen={},UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=False,UISceneConfigurations={"UIWindowSceneSessionRoleApplication":[dict(UISceneConfigurationName="Main",UISceneDelegateClassName="HostScene")]}))
(pathlib.Path(sys.argv[1])/'Info.plist').write_bytes(plistlib.dumps(info))
PY
echo '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"></head><body><h1>Offline content</h1><main></main><script src="check.js"></script></body></html>' > "$SIM/Lessons/index.html"
cat > "$SIM/Lessons/check.js" <<'JS'
const post = m => window.webkit.messageHandlers.trainer.postMessage(m)
const nodes = Array.from({length:64},()=>document.createElement('button'))
document.querySelector('main').append(...nodes)
const last = window.savedTraining
const second = localStorage.getItem('launched')==='yes'
localStorage.setItem('launched','yes')
if (document.querySelectorAll('button').length===64 && (!second || (last && JSON.parse(last).ok))) {
 post({action:'stop'})
 post({action:'save',state:JSON.stringify({ok:true})})
 post({action:'smoke',value:'ready'})
}
JS
common=(-fobjc-arc -fblocks -Os -framework Foundation -framework UIKit -framework CoreGraphics -framework AVFAudio -framework WebKit)
xcrun --sdk iphoneos clang -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios17.0 "${common[@]}" main.m -o "$OUT/OfflineHost"
xcrun --sdk iphonesimulator clang -isysroot "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$arch-apple-ios17.0-simulator" "${common[@]}" main.m -o "$SIM/OfflineHost"
codesign -s - --force "$SIM"
xcrun vtool -show-build "$OUT/OfflineHost"
xcrun --sdk iphoneos --show-sdk-version > "$OUT/sdk.txt"
runtime=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys; print(max((r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and ".iOS-" in r["identifier"]),key=lambda r:tuple(map(int,r["version"].split("."))))["identifier"])')
echo "Testing on $runtime"
id=$(xcrun simctl create TestPhone com.apple.CoreSimulator.SimDeviceType.iPhone-14-Pro "$runtime")
trap 'xcrun simctl shutdown "$id" || true; xcrun simctl delete "$id" || true' EXIT
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$SIM"
for attempt in 1 2; do
  xcrun simctl launch "$id" org.example.offlinehost
  dir="$(xcrun simctl get_app_container "$id" org.example.offlinehost data)"
  for tick in {1..45}; do
    if test -f "$dir/Documents/ready"; then break; fi
    sleep 1
  done
  test -f "$dir/Documents/ready" || { echo "Launch $attempt failed"; xcrun simctl spawn "$id" log show --last 60s --predicate 'process == "OfflineHost"' | tail -60; exit 1; }
  sleep 5
  xcrun simctl terminate "$id" org.example.offlinehost
  rm "$dir/Documents/ready"
  echo "Launch $attempt passed"
done
echo "Two launches, local content and script bridge passed on $runtime" > "$OUT/result.txt"
(cd "$OUT"; shasum -a 256 OfflineHost > SHA256SUMS)
