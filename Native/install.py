"""Apply the station overlay after installing Godot's Android build template."""
from pathlib import Path
import shutil
import xml.etree.ElementTree as ET

here = Path(__file__).resolve().parent
build = here.parent / "android/build"
main = build / "src/main"
manifest = (main if main.is_dir() else build) / "AndroidManifest.xml"
android = "{http://schemas.android.com/apk/res/android}"
ET.register_namespace("android", android[1:-1])
ET.register_namespace("tools", "http://schemas.android.com/tools")
tree = ET.parse(manifest)
overlay = ET.parse(here / manifest.name)
for tag in ("uses-sdk", "uses-feature", "application/activity"):
    source = overlay.find(tag)
    target = tree.find(tag)
    if tag == "uses-feature":
        target = next((item for item in tree.findall(tag) if android+"glEsVersion" in item.attrib), None)
    elif tag == "application/activity":
        target = next((item for item in tree.findall(tag) if item.get(android+"name", "").split(".")[-1] == "GodotApp"), None)
        if target is None:
            raise RuntimeError("GodotApp activity missing from Android template")
    if target is None:
        tree.getroot().insert(0, source)
    else:
        for key, value in source.attrib.items():
            if key != android+"name":
                target.set(key, value)
tree.write(manifest, encoding="utf-8", xml_declaration=True)
dest = (main / "java" if main.is_dir() else build / "src") / "com/godot/game"
dest.mkdir(parents=True, exist_ok=True)
shutil.copyfile(here / "StationWindow.java", dest / "StationWindow.java")

# Godot 4.7 templates request 36.1.0. Use the installed API 36 tools on
# machines provisioned with the earlier revision of the same Android SDK.
import os
sdk = Path(os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME") or Path.home() / "Android/Sdk")
tools = sdk / "build-tools"
config = build / "config.gradle"
if config.exists() and (tools / "36.0.0").is_dir() and not (tools / "36.1.0").is_dir():
    config.write_text(config.read_text().replace("buildTools         : '36.1.0'", "buildTools         : '36.0.0'"))
