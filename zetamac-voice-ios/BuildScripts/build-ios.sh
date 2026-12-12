#!/bin/bash
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "$0")/.." && pwd)"
mkdir -p "${1:?Pass an output directory}"
output_dir="$(cd "$1" && pwd)"
cd "$project_dir"

# Select the newest installed stable Xcode for this process only.
developer_dir="$(python3 - <<'PY'
from pathlib import Path
import plistlib,re
choices=[]
for app in Path('/Applications').glob('Xcode*.app'):
    if 'beta' in app.name.lower(): continue
    try:
        info=plistlib.loads((app/'Contents/Info.plist').read_bytes())
        version=tuple(int(x) for x in re.findall(r'\d+', info['CFBundleShortVersionString']))
        choices.append((version,str(app/'Contents/Developer')))
    except (OSError,KeyError,ValueError): pass
if not choices: raise SystemExit('No installed Xcode application was found.')
print(max(choices)[1])
PY
)"
export DEVELOPER_DIR="$developer_dir"
{
    printf 'Developer directory: %s\n' "$DEVELOPER_DIR"
    xcodebuild -version
    xcodebuild -showsdks
    xcrun --sdk iphoneos --show-sdk-version
    swift --version
} 2>&1 | tee "$output_dir/preflight.txt"
xcrun --sdk iphoneos --show-sdk-path >/dev/null
bash BuildScripts/fetch-voice-model.sh
xcodebuild -list -project ZetamacVoice.xcodeproj > "$output_dir/project-targets.txt"

swift test 2>&1 | tee "$output_dir/CoreTests.log"
node --test Server/openai-tts.test.mjs 2>&1 | tee "$output_dir/SpeechServerTests.log"

simulator_json="$output_dir/simulator.json"
python3 - "$simulator_json" <<'PY'
import json,subprocess,sys
data=json.loads(subprocess.check_output(['xcrun','simctl','list','runtimes','--json']))
runtimes=[r for r in data['runtimes'] if r.get('isAvailable') and r['identifier'].startswith('com.apple.CoreSimulator.SimRuntime.iOS-')]
if not runtimes: raise SystemExit('No available iOS simulator runtime is installed.')
runtime=max(runtimes,key=lambda r:tuple(int(x) for x in r['version'].split('.')))
device_type='com.apple.CoreSimulator.SimDeviceType.iPhone-14-Pro'
device_id=subprocess.check_output(['xcrun','simctl','create','Zetamac Voice iPhone 14 Pro',device_type,runtime['identifier']],text=True).strip()
with open(sys.argv[1],'w') as f: json.dump({'device_id':device_id,'device':'iPhone 14 Pro','runtime':runtime['version']},f,indent=2)
print('Created iPhone 14 Pro simulator with iOS '+runtime['version'])
PY
simulator_id="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["device_id"])' "$simulator_json")"
xcrun simctl boot "$simulator_id"
xcrun simctl bootstatus "$simulator_id" -b
derived="${RUNNER_TEMP:-$output_dir}/ZetamacVoice-DerivedData"

node Server/openai-tts.test.mjs --serve > "$output_dir/SpeechFixture.log" 2>&1 &
fixture_pid=$!
trap 'kill "$fixture_pid" 2>/dev/null || true' EXIT
for attempt in {1..20}; do
    status=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 -X POST http://127.0.0.1:8787/speech || true)
    [ "$status" = 401 ] && break
    sleep 0.25
done
[ "$status" = 401 ] || { cat "$output_dir/SpeechFixture.log"; exit 1; }

ui_test_selection=()
if [ -n "${ZETAMAC_UI_TESTS:-}" ]; then
    read -r -a requested_tests <<< "$ZETAMAC_UI_TESTS"
    for test_method in "${requested_tests[@]}"; do
        ui_test_selection+=("-only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/$test_method")
    done
elif [ "${ZETAMAC_KEYPAD_TESTS_ONLY:-0}" = 1 ]; then
    ui_test_selection+=(
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testRaisedCircularKeypadFastAnswersDeletionAndSavedHeight
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testCustomKeypadPreviewUsesBothLayouts
    )
elif [ "${ZETAMAC_ADAPTIVE_TESTS_ONLY:-0}" = 1 ]; then
    ui_test_selection+=(
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testAdaptiveFocusQuestionCanBeAddedAndDrilledOnItsOwn
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testAdaptivePracticeSavesSkippedFactsAndKeepsClassicAvailable
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testAnswerStreakSurvivesRelaunchAndBreaksOnWrongAnswer
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testRapidKeypadEntryWithAnswerSoundsEnabled
        -only-testing:ZetamacVoiceUITests/ZetamacVoiceUITests/testAdaptiveOnlyStreakCanBeTurnedOffAndResumed
    )
fi
set +e
xcodebuild test \
    ${ui_test_selection[@]+"${ui_test_selection[@]}"} \
    -project ZetamacVoice.xcodeproj -scheme ZetamacVoice -configuration Debug \
    -sdk iphonesimulator -destination "id=$simulator_id" \
    -derivedDataPath "$derived" -resultBundlePath "$output_dir/UITests.xcresult" \
    -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
    -maximum-test-execution-time-allowance 240 \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO 'CODE_SIGN_IDENTITY=' \
    2>&1 | tee "$output_dir/UITests.log"
test_status=${PIPESTATUS[0]}
set -e
mkdir -p "$output_dir/Screenshots"
if [ -d "$output_dir/UITests.xcresult" ]; then
    xcrun xcresulttool export attachments --path "$output_dir/UITests.xcresult" \
        --output-path "$output_dir/Screenshots" || true
fi
if [ "$test_status" -ne 0 ]; then
    printf 'iPhone UI tests failed with status %s. See the test results artifact.\n' "$test_status" >&2
    exit "$test_status"
fi

# Also capture a production-layout setup screen, without the UI-test counter.
xcrun simctl terminate "$simulator_id" app.zetamacvoice.practice || true
xcrun simctl launch "$simulator_id" app.zetamacvoice.practice -reset-preferences
sleep 2
xcrun simctl io "$simulator_id" screenshot "$output_dir/Screenshots/Setup-production.png"
xcrun simctl terminate "$simulator_id" app.zetamacvoice.practice || true

xcodebuild build -project ZetamacVoice.xcodeproj -scheme ZetamacVoice -configuration Release \
    -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$derived" \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO 'CODE_SIGN_IDENTITY=' \
    2>&1 | tee "$output_dir/DeviceBuild.log"
product="$derived/Build/Products/Release-iphoneos/ZetamacVoice.app"
test -f "$product/ZetamacVoice"
architectures="$(lipo -archs "$product/ZetamacVoice")"
if [ "$architectures" != 'arm64' ]; then printf 'Unexpected device architecture: %s\n' "$architectures" >&2; exit 1; fi
platform="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleSupportedPlatforms:0' "$product/Info.plist")"
if [ "$platform" != 'iPhoneOS' ]; then printf 'Not a physical iPhone build.\n' >&2; exit 1; fi
python3 - "$product" <<'PY'
from pathlib import Path
import json, plistlib, sys
app = Path(sys.argv[1])
info = plistlib.loads((app / 'Info.plist').read_bytes())
icons = info['CFBundleIcons']['CFBundleAlternateIcons']
assert set(icons) == {'AppIconOcean', 'AppIconViolet', 'AppIconSunset', 'AppIconMidnight'}
for name in ('model.int8.onnx', 'voices.bin', 'tokens.txt', 'ArithmeticPronunciations.txt'):
    assert (app / 'VoiceModel' / name).stat().st_size > 0, name
assert (app / 'OpenAITTSCatalog.json').stat().st_size > 0
clips = json.loads((app / 'MarinCalm.json').read_text())
assert set(clips) == set(map(str, range(2, 201))) | {'plus', 'minus', 'times', 'divided by'}
position = 0
for clip in sorted(clips.values(), key=lambda clip: clip['start']):
    assert clip['start'] == position and clip['length'] > 0 and clip['length'] % 2 == 0
    position += clip['length']
assert (app / 'MarinCalm.pcm').stat().st_size == position
PY

stage="$(mktemp -d "$output_dir/package.XXXXXX")"
mkdir "$stage/Payload"
ditto "$product" "$stage/Payload/ZetamacVoice.app"
ditto -c -k --keepParent "$stage/Payload" "$output_dir/ZetamacVoice-unsigned.ipa"
python3 - "$project_dir" "$output_dir" "$product" <<'PY'
from pathlib import Path
import hashlib,json,os,plistlib,subprocess,sys,zipfile
project,out,app=map(Path,sys.argv[1:])
info=plistlib.loads((app/'Info.plist').read_bytes())
excluded={'.build','.derived','.swiftpm','dist','.git','xcuserdata','__pycache__','VoiceModel','Package.resolved'}
with zipfile.ZipFile(out/'ZetamacVoice-Source.zip','w',zipfile.ZIP_DEFLATED) as archive:
    for path in sorted(project.rglob('*')):
        relative=path.relative_to(project)
        if path.is_file() and not any(x in excluded or x == '.env' or x.startswith('.env.') for x in relative.parts): archive.write(path,relative.as_posix())
meta={'name':'Zetamac Voice','version':info['CFBundleShortVersionString'],'build':info['CFBundleVersion'],
      'bundle_identifier':info['CFBundleIdentifier'],'platform':info['CFBundleSupportedPlatforms'][0],
      'architecture':'arm64','minimum_ios':info['MinimumOSVersion'],'signed':False,
      'xcode':subprocess.check_output(['xcodebuild','-version'],text=True).strip(),
      'ios_sdk':subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-version'],text=True).strip(),
      'simulator':json.loads((out/'simulator.json').read_text()),
      'core_tests_passed':True,'iphone_ui_tests_passed':True,'physical_audio_verified':False,
      'commit':os.environ.get('GITHUB_SHA','local'),'runtime_dependencies':['Sherpa-ONNX','KittenTTS 0.8']}
(out/'BuildInfo.json').write_text(json.dumps(meta,indent=2)+'\n')
names=['ZetamacVoice-unsigned.ipa','ZetamacVoice-Source.zip','BuildInfo.json','preflight.txt']
(out/'SHA256SUMS').write_text(''.join(hashlib.sha256((out/n).read_bytes()).hexdigest()+'  '+n+'\n' for n in names))
print(json.dumps(meta,indent=2))
PY
printf '\nBuilt and tested an unsigned ARM64 iPhone IPA for Signulous.\n'
