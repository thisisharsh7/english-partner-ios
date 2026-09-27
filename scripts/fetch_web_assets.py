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
# More Ready Player Me avatars in the same style (with ARKit + Oculus viseme morphs), from DialogLab.
# Like brunette.glb: free for non-commercial use only (CC BY-NC 4.0).
DIALOGLAB = "https://raw.githubusercontent.com/ecruhue/DialogLab/78194340a1b8806d80bcfe638497a9c95b79c996/client/public/assets/"
AVATARS = [TH + "avatars/brunette.glb", TH + "avatars/vroid.glb", DIALOGLAB + "female-avatar3.glb",
           DIALOGLAB + "male-avatar6.glb", DIALOGLAB + "male-avatar4.glb"]
# More of the same style from other repos, saved under the character's name.
RAW = "https://raw.githubusercontent.com/"
NAMED_AVATARS = {
    "priya.glb": RAW + "DevanshYadav07/AssistantFrontend/c367567542be9ef674057732919fcc3dfe6bc2b9/public/models/Radhika.glb",
    "mia.glb": RAW + "entelecheia/lecture-synth/64d44fe239bf6f3fddfe3ae72ae3c4bb42cef433/frontend/app/assets/avatars/woman.glb",
    "zoe.glb": RAW + "GigaNinidze/Kanguroo-animated-AI-bot/aa59b3edc5687cb3d8afd8a27ec3b2a3c4f8c019/AI-3DAvatar/dist/models/64f1a714fe61576b46f27ca2.glb",
    "ethan.glb": RAW + "entelecheia/lecture-synth/64d44fe239bf6f3fddfe3ae72ae3c4bb42cef433/frontend/app/assets/avatars/man.glb",
    "arjun.glb": RAW + "joshcooper6/3d_threejs/6fdd16d95926c29657b5da00abdb32c48282d45e/public/untitled.glb",
    "holly.glb": RAW + "kiangkiangkiang/avatar-chatbot/426d3c3ce7694d89796e80a2c40c31f5539751a8/frontend/public/models/676e118e2b22980c45f7246b.glb",
}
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
    for name, url in NAMED_AVATARS.items():
        path = WEB / "talkinghead" / "avatars" / name
        if not path.exists():
            print("  fetching", url)
            urllib.request.urlretrieve(url, path)
    print(f"Done: {len(seen)} files in {WEB}")


if __name__ == "__main__":
    sys.exit(main())
