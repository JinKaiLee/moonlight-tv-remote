#!/bin/bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "$0")/.." && pwd)"
model_name=kitten-nano-en-v0_8-int8
model_url="https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$model_name.tar.bz2"
checksum=6fa5be852612ce761094ba74ee6123b4fc4acafefa79bf64dc63acae4a83af2fd
destination="$project_dir/App/VoiceModel"
if [ -f "$destination/.archive-sha256" ] &&
   [ "$(cat "$destination/.archive-sha256")" = "$checksum" ] &&
   [ -s "$destination/model.int8.onnx" ] && [ -s "$destination/voices.bin" ] &&
   [ -s "$destination/tokens.txt" ]; then
    cp "$project_dir/App/ArithmeticPronunciations.txt" "$destination/"
    exit 0
fi

staging="$(mktemp -d)"
trap 'rm -rf -- "$staging"' EXIT
curl --fail --silent --show-error --location --retry 3 "$model_url" -o "$staging/model.tar.bz2"
printf '%s  %s\n' "$checksum" "$staging/model.tar.bz2" | shasum -a 256 -c -
tar -xjf "$staging/model.tar.bz2" -C "$staging"
mkdir -p "$destination"
cp "$staging/$model_name/"{model.int8.onnx,voices.bin,tokens.txt,LICENSE} "$destination/"
cp "$project_dir/App/ArithmeticPronunciations.txt" "$destination/"
printf '%s\n' "$checksum" > "$destination/.archive-sha256"
