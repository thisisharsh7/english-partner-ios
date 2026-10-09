#!/usr/bin/env python3
"""Every model download is pinned to a Hugging Face commit, never a branch like `main` (pocketty_learnings.md 1).

Reads the app's Swift sources: each huggingface.co URL must resolve at a 40-hex commit, each FluidAudio repo the
app uses must have a commit in ModelRegistry.revisionOverrides, and nothing may ask for revision "main".
fetch_vendor.sh must carry the patch that makes FluidAudio's direct file downloads use those pins, and a
fetched vendor/FluidAudio must have it applied. Fails if fewer pins than the app has are found.

    python3 scripts/check_pins.py
"""
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMIT = re.compile(r"[0-9a-f]{40}")
FLUID_REPOS = ["FluidInference/kokoro-82m-coreml", "FluidInference/silero-vad-coreml"]  # Kokoro, the VAD
MIN_PINS = 5  # Smart Turn, Basic, Smarter, Kokoro, VAD
PATCH = 'revision == "main" ? mapRevision(repoPath, default: revision) : revision'

bad, pins, overrides = [], 0, {}
for path in sorted(glob.glob(os.path.join(ROOT, "EnglishPartner", "**", "*.swift"), recursive=True)):
    rel, text = os.path.relpath(path, ROOT), open(path).read()
    for url in re.findall(r"https://huggingface\.co/[^\"\s]*", text):
        m = re.search(r"/resolve/([^/]+)/", url)
        if m and COMMIT.fullmatch(m.group(1)):
            pins += 1
        else:
            bad.append(f"{rel}: not pinned to a commit: {url}")
    for repo, rev in re.findall(r'"(FluidInference/[^"]+)"\s*:\s*"([^"]*)"', text):
        overrides[repo] = rev
    if re.search(r'revision\s*:\s*"main"|resolve/main', text):
        bad.append(f"{rel}: asks for main")
for repo in FLUID_REPOS:
    if not COMMIT.fullmatch(overrides.get(repo, "")):
        bad.append(f"{repo}: no commit in ModelRegistry.revisionOverrides (got {overrides.get(repo)!r})")
    else:
        pins += 1
if PATCH not in open(os.path.join(ROOT, "scripts", "fetch_vendor.sh")).read():
    bad.append("scripts/fetch_vendor.sh: FluidAudio resolveModel patch missing")
registry = os.path.join(ROOT, "vendor", "FluidAudio", "Sources", "FluidAudio", "ModelRegistry.swift")
if os.path.exists(registry) and PATCH not in open(registry).read():
    bad.append("vendor/FluidAudio: resolveModel not patched; run scripts/fetch_vendor.sh")

for line in bad:
    print("FAIL", line)
if pins < MIN_PINS:
    print(f"FAIL only {pins} pinned downloads found, expected {MIN_PINS}")
    bad.append("count")
if bad:
    sys.exit(1)
print(f"check_pins: {pins} downloads pinned to commits")
