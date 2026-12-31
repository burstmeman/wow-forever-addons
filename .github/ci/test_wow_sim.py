import hashlib
import io
from pathlib import Path
import sys
import tempfile
import unittest
import urllib.error
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import wow_sim


class FakeResponse(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


class WowSimTests(unittest.TestCase):
    def test_download_retries_transient_http_errors_and_verifies_sha(self):
        payload = b"ok-payload"
        sha = hashlib.sha256(payload).hexdigest()
        error = urllib.error.HTTPError("https://example.invalid", 503, "Unavailable", {}, None)
        with tempfile.TemporaryDirectory() as temp:
            target = Path(temp) / "pkg.deb"
            with patch.object(wow_sim.urllib.request, "urlopen", side_effect=[error, FakeResponse(payload)]) as open_mock, \
                 patch.object(wow_sim.time, "sleep") as sleep_mock:
                wow_sim.download("https://example.invalid/pkg.deb", target, sha)
            self.assertEqual(target.read_bytes(), payload)
            self.assertEqual(open_mock.call_count, 2)
            sleep_mock.assert_called_once_with(1)

    def test_download_does_not_retry_404(self):
        error = urllib.error.HTTPError("https://example.invalid", 404, "Not Found", {}, None)
        with tempfile.TemporaryDirectory() as temp:
            target = Path(temp) / "pkg.deb"
            with patch.object(wow_sim.urllib.request, "urlopen", side_effect=error) as open_mock, \
                 patch.object(wow_sim.time, "sleep") as sleep_mock:
                with self.assertRaises(urllib.error.HTTPError):
                    wow_sim.download("https://example.invalid/pkg.deb", target, "0" * 64)
            self.assertEqual(open_mock.call_count, 1)
            sleep_mock.assert_not_called()
            self.assertFalse(target.exists())

    def test_download_cleans_up_on_checksum_mismatch_or_size_limit(self):
        with tempfile.TemporaryDirectory() as temp:
            target = Path(temp) / "pkg.deb"
            with patch.object(wow_sim.urllib.request, "urlopen", return_value=FakeResponse(b"bad")):
                with self.assertRaisesRegex(ValueError, "Checksum mismatch"):
                    wow_sim.download("https://example.invalid/pkg.deb", target, "0" * 64)
            self.assertFalse(target.exists())

            with patch.object(wow_sim.urllib.request, "urlopen", return_value=FakeResponse(b"123456")):
                with self.assertRaisesRegex(ValueError, "size limit"):
                    wow_sim.download("https://example.invalid/pkg.deb", target, "0" * 64, limit=4)
            self.assertFalse(target.exists())

    def test_assert_result_accepts_passing_run_and_rejects_addon_errors(self):
        wow_sim.assert_result("\x1b[32m3 tests, 3 passed, 0 failed\x1b[0m\n", 0, "CompactAddonButtons", 3)
        with self.assertRaisesRegex(ValueError, "addon Lua error"):
            wow_sim.assert_result("Lua error: CompactAddonButtons/Collection.lua:1\n3 tests, 3 passed, 0 failed\n",
                                  0, "CompactAddonButtons", 3)
        with self.assertRaisesRegex(ValueError, "did not pass all 3 tests"):
            wow_sim.assert_result("3 tests, 2 passed, 1 failed\n", 1, "CompactAddonButtons", 3)


if __name__ == "__main__":
    unittest.main()
