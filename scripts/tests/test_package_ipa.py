from pathlib import Path
import sys
import tempfile
import unittest
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from package_ipa import archive, verify_app


class PackageTest(unittest.TestCase):
    def test_filters_metadata_at_any_depth_without_editing_source(self):
        with tempfile.TemporaryDirectory() as root:
            app = Path(root) / "Demo.app"
            assets = app / "assets"
            assets.mkdir(parents=True)
            for name in ("._Info.plist", ".DS_Store", ".ds_store", "Thumbs.db",
                         "ehthumbs.db", "Desktop.ini", ".directory"):
                (assets / name).touch()
            (app / "__MACOSX").mkdir()
            (app / "__MACOSX/file").touch()
            (assets / ".config").write_text("keep")
            (assets / "Thumbs.db.png").touch()
            binary = app / "Demo"
            binary.touch(mode=0o755)
            with ZipFile(archive(app, Path(root))) as ipa:
                files = {n for n in ipa.namelist() if not n.endswith("/")}
                prefix = "Payload/Demo.app/"
                self.assertEqual(files, {prefix + name for name in
                                         ("Demo", "assets/.config", "assets/Thumbs.db.png")})
                self.assertTrue((ipa.getinfo(prefix + "Demo").external_attr >> 16) & 0o111)
            self.assertTrue((assets / ".DS_Store").exists())

    def test_rejects_ambiguous_build(self):
        with tempfile.TemporaryDirectory() as root:
            for name in ("One.app", "Two.app"):
                (Path(root) / name).mkdir()
            with self.assertRaisesRegex(SystemExit, "single device app"):
                verify_app(Path(root), "1.0.0", "1")
