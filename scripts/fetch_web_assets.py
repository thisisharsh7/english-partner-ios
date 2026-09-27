"""Download three.js, TalkingHead and the avatars into EnglishPartner/Web/vendor (bundled in the app).

Follows each module's imports recursively, so only the files actually used are fetched.
"""

import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path

WEB = Path(__file__).resolve().parent.parent / "EnglishPartner" / "Web" / "vendor"
THREE = "https://cdn.jsdelivr.net/npm/three@0.180.0/"
# TalkingHead main (pinned): opens Meshopt avatars and avatars without an "Armature" node by itself.
TH_SHA = "b3e277b3b46f88e557bf28a2c5612a5b04e075c3"
TH = f"https://cdn.jsdelivr.net/gh/met4citizen/TalkingHead@{TH_SHA}/"
ENTRIES = [TH + "modules/talkinghead.mjs", TH + "modules/lipsync-en.mjs", TH + "modules/playback-worklet.js"]
AVATARS = [TH + "avatars/brunette.glb", TH + "avatars/vroid.glb",
           "https://cdn.jsdelivr.net/gh/met4citizen/HeadAudio@main/avatars/david.glb"]
IMPORT = re.compile(r"""(?:import|export)[^'"]*?from\s*['"]([^'"]+)['"]|import\(\s*['"]([^'"]+)['"]\s*\)""")


def local(url):
    if url.startswith(THREE):
        return WEB / "three" / url[len(THREE):]
    if url.endswith(".glb"):
        return WEB / "talkinghead" / "avatars" / url.rsplit("/", 1)[1]
    return WEB / "talkinghead" / url[len(TH):]


def resolve(spec, base):
    if spec == "three":
        return THREE + "build/three.module.js"
    if spec.startswith("three/addons/"):
        return THREE + "examples/jsm/" + spec[len("three/addons/"):]
    if spec.startswith("."):
        return urllib.parse.urljoin(base, spec)
    return None


def fetch(url, seen):
    if url in seen:
        return
    seen.add(url)
    path = local(url)
    if not path.exists():
        print("  fetching", url)
        path.parent.mkdir(parents=True, exist_ok=True)
        urllib.request.urlretrieve(url, path)
    if path.suffix in (".js", ".mjs"):
        for a, b in IMPORT.findall(path.read_text(errors="ignore")):
            dep = resolve(a or b, url)
            if dep:
                fetch(dep, seen)


def main():
    seen = set()
    for e in ENTRIES:
        fetch(e, seen)
    for avatar in AVATARS:
        fetch(avatar, seen)
    print(f"Done: {len(seen)} files in {WEB}")


if __name__ == "__main__":
    sys.exit(main())
