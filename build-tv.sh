#!/bin/bash
set -euo pipefail

setup_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
source_dir="${1:?Pass the official Moonlight checkout directory}"
output_dir="${2:?Pass an output directory}"
repository_id="${3:?Pass the numeric GitHub repository ID}"
if [[ ! "$repository_id" =~ ^[0-9]+$ ]]; then
    printf 'Repository ID must be numeric.\n' >&2
    exit 1
fi
if [ "$(uname -s)" != 'Darwin' ]; then
    printf 'This build runs on a GitHub Mac runner.\n' >&2
    exit 1
fi
cd "$setup_dir"
/usr/bin/tr -d '\r' < SHA256SUMS | /usr/bin/shasum -a 256 -c -
revision="$(/usr/bin/tr -d '\r\n' < source-revision.txt)"
if [ "$(git -C "$source_dir" rev-parse HEAD)" != "$revision" ]; then
    printf 'The Moonlight checkout is not the prepared revision.\n' >&2
    exit 1
fi
git -C "$source_dir" apply --check "$setup_dir/siri-remote.patch"
git -C "$source_dir" apply "$setup_dir/siri-remote.patch"
git -C "$source_dir" diff --check

# Exercise the actual direction selector on the Mac runner before compiling tvOS.
# Up has UIKit's numeric value 0, so neutral must use its own sentinel.
test_dir="$(/usr/bin/mktemp -d "${RUNNER_TEMP:-/tmp}/remote-input.XXXXXX")"
python3 - "$source_dir/Limelight/Input/StreamView.m" "$test_dir/cardinal.c" <<'PY'
from pathlib import Path
import sys
text = Path(sys.argv[1]).read_text()
start = text.index('static const UIPressType TV_REMOTE_NONE')
body = text.index('{', start)
depth, end = 1, body + 1
while depth:
    depth += (text[end] == '{') - (text[end] == '}')
    end += 1
harness = '''#include <math.h>
#include <assert.h>
typedef enum { UIPressTypeUpArrow=0, UIPressTypeDownArrow=1,
    UIPressTypeLeftArrow=2, UIPressTypeRightArrow=3 } UIPressType;
'''
harness += text[start:end]
harness += '''
int main(void) {
    assert(TvCardinalDirection(0,0) == TV_REMOTE_NONE);
    assert(TvCardinalDirection(0,1) == UIPressTypeUpArrow);
    assert(TvCardinalDirection(0,-1) == UIPressTypeDownArrow);
    assert(TvCardinalDirection(-1,0) == UIPressTypeLeftArrow);
    assert(TvCardinalDirection(1,0) == UIPressTypeRightArrow);
    assert(TvCardinalDirection(0.49f,-0.49f) == TV_REMOTE_NONE);
    assert(TvCardinalDirection(1,1) == UIPressTypeUpArrow);
    assert(TvCardinalDirection(-1,-1) == UIPressTypeDownArrow);
    return 0;
}
'''
Path(sys.argv[2]).write_text(harness)
PY
/usr/bin/clang -Wall -Werror "$test_dir/cardinal.c" -o "$test_dir/cardinal"
"$test_dir/cardinal"
printf 'Physical ring direction tests passed.\n'

mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"
bundle_id="local.moonlightremote.tv${repository_id}"
derived="${RUNNER_TEMP:-$output_dir}/MoonlightRemote-DerivedData"

{
    xcodebuild -version
    xcrun --sdk appletvos --show-sdk-path
    xcodebuild \
        -project "$source_dir/Moonlight.xcodeproj" \
        -scheme 'Moonlight TV' \
        -configuration Release \
        -sdk appletvos \
        -destination 'generic/platform=tvOS' \
        -derivedDataPath "$derived" \
        CODE_SIGNING_ALLOWED=NO \
        CODE_SIGNING_REQUIRED=NO \
        'CODE_SIGN_IDENTITY=' \
        CURRENT_PROJECT_VERSION=4 \
        "PRODUCT_BUNDLE_IDENTIFIER=$bundle_id" \
        build
} 2>&1 | tee "$output_dir/build.log"

product="$derived/Build/Products/Release-appletvos/Moonlight TV.app"
platform="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleSupportedPlatforms:0' "$product/Info.plist")"
if [ "$platform" != 'AppleTVOS' ]; then
    printf 'The product is not a physical Apple TV build.\n' >&2
    exit 1
fi
stage="$(/usr/bin/mktemp -d "$output_dir/package.XXXXXX")"
mkdir "$stage/Payload"
/usr/bin/ditto "$product" "$stage/Payload/Moonlight Remote.app"
/usr/bin/ditto -c -k --keepParent "$stage/Payload" "$output_dir/MoonlightRemote-unsigned.ipa"

# Include the exact modified source and checked-out submodules with the build.
/usr/bin/tar --exclude='.git' -czf "$output_dir/CorrespondingSource.tar.gz" -C "$source_dir" .
cp "$source_dir/LICENSE.txt" "$output_dir/LICENSE.txt"
python3 - "$output_dir" "$revision" "$bundle_id" <<'PY'
from pathlib import Path
import json
import sys

out = Path(sys.argv[1])
metadata = {
    "upstream": "https://github.com/moonlight-stream/moonlight-ios",
    "revision": sys.argv[2],
    "bundle_identifier": sys.argv[3],
    "platform": "AppleTVOS",
    "signed": False,
    "hardware_controls_tested": False,
    "remote_controls_revision": 4,
    "installation": "Requires signing and installation from Windows; test before relying on it",
}
(out / "BuildInfo.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
PY
cd "$output_dir"
/usr/bin/shasum -a 256 MoonlightRemote-unsigned.ipa CorrespondingSource.tar.gz BuildInfo.json LICENSE.txt > SHA256SUMS
printf '\nApple TV build complete. Download the MoonlightRemote-AppleTV artifact.\n'
