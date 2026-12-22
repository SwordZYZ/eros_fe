"""Package one unsigned iPhoneOS build without copying desktop metadata."""

import argparse
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
from zipfile import ZipFile


def is_metadata(name):
    return name.startswith("._") or name.casefold() in {
        "__macosx", ".ds_store", "thumbs.db", "ehthumbs.db", "desktop.ini", ".directory",
    }


def archive(app, stage):
    payload = stage / "Payload"
    payload.mkdir()
    shutil.copytree(app, payload / app.name, copy_function=shutil.copy,
                    ignore=lambda _, names: [n for n in names if is_metadata(n)])
    ipa = stage / "unsigned.ipa"
    subprocess.run(["zip", "-9", "-q", "-r", ipa, "Payload", "-x", "*/._*", "__MACOSX/*",
                    "*/__MACOSX/*"], cwd=stage, check=True, env=dict(os.environ, COPYFILE_DISABLE="1"))
    subprocess.run(["unzip", "-tq", ipa], check=True)
    with ZipFile(ipa) as package:
        for entry in package.namelist():
            if any(is_metadata(part) for part in entry.split("/")):
                sys.exit(f"System metadata found in IPA: {entry}")
    return ipa


def verify_app(directory, version, build):
    apps = list(directory.glob("*.app"))
    if len(apps) != 1 or not apps[0].is_dir() or apps[0].is_symlink():
        sys.exit(f"Expected a single device app, found {apps}")
    app = apps[0]
    with (app / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    expected = {
        "CFBundleName": "Eros-FE", "CFBundleDisplayName": "Eros-FE",
        "CFBundleIdentifier": "cn.honjow.fehv", "CFBundleExecutable": "fehviewer",
        "CFBundleShortVersionString": version,
        "CFBundleVersion": build,
        "MinimumOSVersion": "15.6", "DTPlatformName": "iphoneos",
        "CFBundlePackageType": "APPL",
    }
    for key, value in expected.items():
        if info.get(key) != value:
            sys.exit(f"{key}: expected {value!r}, found {info.get(key)!r}")
    schemes = [s for entry in info["CFBundleURLTypes"] for s in entry["CFBundleURLSchemes"]]
    if schemes != ["ShareMedia-cn.honjow.fehv"] or sorted(info["UIDeviceFamily"]) != [1, 2]:
        sys.exit("Unexpected URL schemes or device families")
    binary = app / "fehviewer"
    if not binary.is_file() or binary.is_symlink() or not os.access(binary, os.X_OK):
        sys.exit("Missing or invalid app executable")
    if subprocess.check_output(["lipo", "-archs", binary], text=True).split() != ["arm64"]:
        sys.exit("Device executable must be arm64 only")
    if (app / "_CodeSignature").exists() or any(app.rglob("*.mobileprovision")):
        sys.exit("Signature directory or embedded provisioning profile found")
    signature = subprocess.run(["codesign", "-d", app], capture_output=True, text=True)
    if signature.returncode != 1 or "code object is not signed at all" not in signature.stderr:
        sys.exit(f"Cannot confirm unsigned app: {signature.stderr}")
    print(f"Verified unsigned {app} ({info['CFBundleShortVersionString']}+{info['CFBundleVersion']})")
    return app


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("version")
    parser.add_argument("build")
    args = parser.parse_args()
    app = verify_app(args.directory, args.version, args.build)
    with tempfile.TemporaryDirectory(dir=args.output.absolute().parent) as temp:
        stage = Path(temp)
        ipa = archive(app, stage)
        subprocess.run(["unzip", "-q", ipa, "-d", stage / "verified"], check=True)
        verify_app(stage / "verified/Payload", args.version, args.build)
        ipa.replace(args.output)


if __name__ == "__main__":
    main()
