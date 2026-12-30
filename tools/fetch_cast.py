#!/usr/bin/env python3
"""First half of making the people of the award ceremony: tools/fetch_cast.py <library>

Downloads rigged people and motion clips from github.com/microsoft/Microsoft-Rocketbox (MIT licence) into
<library>, about 400 MB, and writes their skins to godot_game/assets/cast. Then run
godot --headless --script res://tools/bake_cast.gd -- <library>, which makes the game's resources.
Needs Pillow.
"""
import concurrent.futures
import json
import os
import sys
import urllib.parse
import urllib.request

from PIL import Image

HOME = "https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/master/"
LIST = "https://api.github.com/repos/microsoft/Microsoft-Rocketbox/git/trees/master?recursive=1"
DRIVERS = ["Male_Adult_17", "Female_Adult_08", "Male_Adult_12", "Female_Adult_05", "Female_Adult_03", "Male_Adult_06", "Female_Adult_15"]
GUEST = ["Business_Female_02"]
STAFF = ["Business_Male_05", "Male_Adult_13", "Female_Adult_06"]
CLIPS = ["walk_neutral", "idle_neutral_01", "idle_breathe_01", "cheer_01", "cheer_03", "claphands_01", "take_picture", "sit_chair_idle_neutral_01"]


def get(job):
    source, target = job
    if not os.path.exists(target):
        os.makedirs(os.path.dirname(target), exist_ok=True)
        data = urllib.request.urlopen(HOME + urllib.parse.quote(source), timeout=120).read()
        with open(target + ".part", "wb") as f:
            f.write(data)
        os.rename(target + ".part", target)


def main():
    library = sys.argv[1]
    tree = json.load(urllib.request.urlopen(LIST, timeout=60))["tree"]
    paths = [x["path"] for x in tree if x["path"].startswith("Assets/")]
    jobs = []
    for who in DRIVERS + GUEST + STAFF:
        for p in paths:
            if f"/{who}/" in p and (p.endswith("_facial.fbx") or p.endswith("color.tga")):
                jobs.append((p, f"{library}/who/{who}/{p.split('/')[-1]}"))
    for clip in CLIPS:
        for sex in "mf":
            jobs += [(p, f"{library}/anim/{sex}_{clip}.fbx") for p in paths if p.endswith(f"/{sex}_{clip}.max.fbx")]
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        list(pool.map(get, jobs))
    out = os.path.join(os.path.dirname(__file__), "../godot_game/assets/cast")
    os.makedirs(out, exist_ok=True)
    for who in DRIVERS + GUEST + STAFF:
        folder = f"{library}/who/{who}"
        for file in os.listdir(folder):
            if not file.endswith("color.tga"):
                continue
            part = file.split("_", 1)[1].removesuffix("_color.tga")
            size = 1024 if part == "head" and who not in STAFF else 512
            skin = Image.open(f"{folder}/{file}").resize((size, size), Image.LANCZOS)
            skin.convert("RGBA" if "opacity" in part else "RGB").save(f"{out}/{who}_{part}.webp", quality=90)


main()
