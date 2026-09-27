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
TH = "https://cdn.jsdelivr.net/gh/met4citizen/TalkingHead@1.7/"
ENTRIES = [TH + "modules/talkinghead.mjs", TH + "modules/lipsync-en.mjs", TH + "modules/playback-worklet.js"]
AVATARS = [TH + "avatars/brunette.glb", "https://cdn.jsdelivr.net/gh/met4citizen/TalkingHead@main/avatars/vroid.glb",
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


def patch_talkinghead():
    """TalkingHead 1.7 can't open Meshopt-compressed avatars (like vroid.glb); newer versions
    register three.js's Meshopt decoder. Do the same here."""
    path = WEB / "talkinghead" / "modules" / "talkinghead.mjs"
    src = path.read_text()
    if "setMeshoptDecoder" in src:
        return
    src = src.replace("import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';",
                      "import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';\n"
                      "import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js';", 1)
    src = src.replace("    const loader = new GLTFLoader();",
                      "    const loader = new GLTFLoader();\n    loader.setMeshoptDecoder( MeshoptDecoder );", 1)
    path.write_text(src)


def wrap_in_armature(path):
    """TalkingHead 1.7 expects every avatar's parts under one node named "Armature". The VRoid
    avatar (made for a newer TalkingHead) has its body, face, hair and skeleton at the top
    level, so add that parent node. Only the glTF JSON chunk changes."""
    import json
    import struct

    data = path.read_bytes()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    if any(n.get("name") == "Armature" for n in gltf["nodes"]):
        return
    scene = gltf["scenes"][gltf.get("scene", 0)]
    gltf["nodes"].append({"name": "Armature", "children": scene["nodes"]})
    scene["nodes"] = [len(gltf["nodes"]) - 1]
    chunk = json.dumps(gltf, separators=(",", ":")).encode()
    chunk += b" " * (-len(chunk) % 4)
    rest = data[20 + json_len:]
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(chunk) + len(rest))
    out += struct.pack("<II", len(chunk), 0x4E4F534A) + chunk + rest
    path.write_bytes(out)


def main():
    import urllib.parse  # noqa: F401  (used by resolve)

    seen = set()
    fetch(ENTRIES[0], seen)
    patch_talkinghead()
    seen = set()  # scan again so the patched import is fetched too
    for e in ENTRIES:
        fetch(e, seen)
    for avatar in AVATARS:
        fetch(avatar, seen)
    wrap_in_armature(WEB / "talkinghead" / "avatars" / "vroid.glb")
    print(f"Done: {len(seen)} files in {WEB}")


if __name__ == "__main__":
    sys.exit(main())
