import tempfile
import unittest
from pathlib import Path

from configure_full_fidelity_imports import configure_assets, configure_import, REQUIRED_SETTINGS


def import_sidecar(path: Path) -> None:
    lines = [
        "[remap]",
        'importer="scene"',
        'type="PackedScene"',
        "[params]",
        "meshes/generate_lods=true",
        "meshes/force_disable_compression=false",
        "animation/trimming=true",
        "animation/remove_immutable_tracks=true",
    ]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


class ConfigureFullFidelityImportTests(unittest.TestCase):
    def test_disables_geometry_reduction_and_animation_track_optimizations(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            sidecar = Path(temporary) / "player.glb.import"
            import_sidecar(sidecar)
            result = configure_import(sidecar)
            self.assertEqual(result, REQUIRED_SETTINGS)
            saved = sidecar.read_text(encoding="utf-8")
            for key, value in REQUIRED_SETTINGS.items():
                self.assertIn(f"{key}={value}", saved)

    def test_configures_multiple_original_assets(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            project = Path(temporary)
            relative_assets = ["assets/player.glb", "assets/helmet.fbx"]
            for relative in relative_assets:
                asset = project / relative
                asset.parent.mkdir(parents=True, exist_ok=True)
                asset.write_bytes(b"original source model")
                import_sidecar(Path(str(asset) + ".import"))
            self.assertEqual(configure_assets(project, relative_assets), 2)

    def test_rejects_missing_import_setting(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            sidecar = Path(temporary) / "bad.glb.import"
            sidecar.write_text("[params]\nmeshes/generate_lods=true\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "force_disable_compression"):
                configure_import(sidecar)


if __name__ == "__main__":
    unittest.main()
