#!/bin/zsh
# Download pinned dependencies as archives (Xcode's full git clone stalls on slow connections).
set -e
cd "$(dirname "$0")/.."
FLUID=20d4f0bd46d11d7f50a6eb4f7835cfdbd2b4ba14
if [ ! -d vendor/FluidAudio ]; then
  mkdir -p vendor
  curl -sL "https://codeload.github.com/FluidInference/FluidAudio/tar.gz/$FLUID" | tar -xz -C vendor
  mv "vendor/FluidAudio-$FLUID" vendor/FluidAudio
fi

# FluidAudio's prebuilt text normaliser: download once (checksum-verified) and use it locally.
NEMO=vendor/FluidAudio/Frameworks/NemoTextProcessing.xcframework
if [ ! -d "$NEMO" ]; then
  curl -L --retry 5 -s -o /tmp/nemo.zip https://github.com/FluidInference/text-processing-rs/releases/download/v0.3.1/NemoTextProcessing.xcframework.zip
  echo "5fa8c10d4ec26c1bb2413125f351a7222a4c68a23b74476680fbada7e26fc6aa  /tmp/nemo.zip" | shasum -a 256 -c -
  mkdir -p vendor/FluidAudio/Frameworks && unzip -q -o /tmp/nemo.zip -d vendor/FluidAudio/Frameworks
fi
for f in vendor/FluidAudio/Package.swift "vendor/FluidAudio/Package@swift-6.2.swift"; do
  perl -0pi -e 's/\.binaryTarget\(\s*name: "NemoTextProcessing",\s*url:\s*"[^"]+",\s*checksum: "[^"]+"\s*\)/.binaryTarget(name: "NemoTextProcessing", path: "Frameworks\/NemoTextProcessing.xcframework")/' "$f"
done

# Pinned model downloads: FluidAudio's direct file downloads (Kokoro voices, lexicons) ask for `main`; make them
# use ModelRegistry.revisionOverrides (set in EnglishPartnerApp) like its model downloads do. Checked by check_pins.py.
perl -0pi -e 's{\(mapRepoPath\(repoPath\)\)/resolve/\\\(revision\)/}{(mapRepoPath(repoPath))/resolve/\\(revision == "main" ? mapRevision(repoPath, default: revision) : revision)/}' \
  vendor/FluidAudio/Sources/FluidAudio/ModelRegistry.swift

# llama.cpp prebuilt iOS framework, for the optional Smarter brain.
LLAMA=b11205
if [ ! -d vendor/llama.xcframework ]; then
  curl -L --retry 5 -s -o /tmp/llama-xcf.zip "https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA/llama-$LLAMA-xcframework.zip"
  unzip -q -o /tmp/llama-xcf.zip -d /tmp/llama-xcf && mv /tmp/llama-xcf/build-apple/llama.xcframework vendor/
fi

# Avatar page assets (three.js, TalkingHead) bundled into the app.
[ -f EnglishPartner/Web/vendor/talkinghead/modules/talkinghead.mjs ] || python3 scripts/fetch_web_assets.py
