import json
from pathlib import Path
import tempfile
import unittest

from fastapi.testclient import TestClient
import httpx

from app.config import Settings
from app.main import create_app
from app.quota import DailyQuota


VALID_RESULT = {
    "title": "Canto de prueba",
    "key": "G",
    "sections": [
        {
            "name": "Verso",
            "lines": [
                {"text": "Tu amor permanece", "chords": [{"chord": "G", "position": 0}]}
            ],
        }
    ],
}
JPEG = b"\xff\xd8\xff" + b"test image bytes"
HEIC = b"\x00\x00\x00\x18ftypheic\x00\x00\x00\x00heic"
HEIF = b"\x00\x00\x00\x18ftypmif1\x00\x00\x00\x00mif1"


class FakeDigitizer:
    def __init__(self, *results: object):
        self.results = list(results)
        self.calls: list[tuple[bytes, str, str | None]] = []
        self.medley_calls: list[tuple[list[tuple[bytes, str]], str | None]] = []

    async def generate(self, image: bytes, mime_type: str, correction: str | None = None) -> str:
        self.calls.append((image, mime_type, correction))
        result = self.results.pop(0)
        return result if isinstance(result, str) else json.dumps(result)

    async def generate_medley(
        self, images: list[tuple[bytes, str]], correction: str | None = None
    ) -> str:
        self.medley_calls.append((images, correction))
        result = self.results.pop(0)
        return result if isinstance(result, str) else json.dumps(result)


class DigitizeApiTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp_dir = tempfile.TemporaryDirectory()
        database = str(Path(self.temp_dir.name) / "quota.sqlite3")
        self.settings = Settings(
            openai_api_key="test-key",
            openai_model="test-model",
            daily_request_limit=10,
            max_image_bytes=1024,
            quota_database_path=database,
        )

    def tearDown(self) -> None:
        self.temp_dir.cleanup()

    def make_client(self, provider: FakeDigitizer, limit: int = 10) -> TestClient:
        quota = DailyQuota(self.settings.quota_database_path, limit)
        return TestClient(create_app(self.settings, provider, quota))

    def test_valid_image_returns_typed_song_json(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", JPEG, "image/jpeg")},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), VALID_RESULT)
        self.assertEqual(provider.calls[0][0:2], (JPEG, "image/jpeg"))

    def test_real_song_png_is_accepted_by_the_functional_endpoint(self) -> None:
        image_path = (
            Path(__file__).parents[2]
            / "docs"
            / "fotos-prueba"
            / "Screenshot 2026-10-28 at 10.27.24 PM.png"
        )
        image = image_path.read_bytes()
        settings = Settings(
            openai_api_key="test-key",
            openai_model="test-model",
            daily_request_limit=10,
            max_image_bytes=10 * 1024 * 1024,
            quota_database_path=self.settings.quota_database_path,
        )
        provider = FakeDigitizer(VALID_RESULT)
        with TestClient(create_app(settings, provider, DailyQuota(
            settings.quota_database_path, settings.daily_request_limit
        ))) as client:
            response = client.post(
                "/digitize",
                files={"image": (image_path.name, image, "image/png")},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), VALID_RESULT)
        self.assertEqual(provider.calls[0][0:2], (image, "image/png"))

    def test_invalid_model_json_is_retried_once_then_validated(self) -> None:
        provider = FakeDigitizer({"sections": []}, VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", JPEG, "image/jpeg")},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(provider.calls), 2)
        self.assertIsNotNone(provider.calls[1][2])

    def test_invalid_model_json_after_retry_is_rejected(self) -> None:
        provider = FakeDigitizer({"sections": []}, {"sections": []})
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", JPEG, "image/jpeg")},
            )

        self.assertEqual(response.status_code, 502)
        self.assertEqual(len(provider.calls), 2)
        self.assertNotIn("test-key", response.text)

    def test_empty_song_content_is_rejected(self) -> None:
        empty_result = {
            "title": None,
            "key": None,
            "sections": [{"name": "Verso", "lines": [{"text": "", "chords": []}]}],
        }
        provider = FakeDigitizer(empty_result, empty_result)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", JPEG, "image/jpeg")},
            )
        self.assertEqual(response.status_code, 502)
        self.assertEqual(len(provider.calls), 2)

    def test_unsupported_mime_type_is_rejected(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.txt", b"not an image", "text/plain")},
            )
        self.assertEqual(response.status_code, 415)
        self.assertEqual(provider.calls, [])

    def test_heic_image_is_accepted_and_forwarded_with_its_mime_type(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.heic", HEIC, "image/heic")},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(provider.calls[0][0:2], (HEIC, "image/heic"))

    def test_heif_image_is_accepted_and_forwarded_with_its_mime_type(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.heif", HEIF, "image/heif")},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(provider.calls[0][0:2], (HEIF, "image/heif"))

    def test_openai_configuration_rejects_heic_with_clear_guidance(self) -> None:
        quota = DailyQuota(self.settings.quota_database_path, self.settings.daily_request_limit)
        with TestClient(create_app(self.settings, quota=quota)) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.heic", HEIC, "image/heic")},
            )

        self.assertEqual(response.status_code, 415)
        self.assertIn("require Gemini", response.json()["detail"])

    def test_mime_type_must_match_the_actual_image(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.png", JPEG, "image/png")},
            )
        self.assertEqual(response.status_code, 415)
        self.assertEqual(provider.calls, [])

    def test_generic_multipart_type_is_resolved_from_image_signature(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", JPEG, "application/octet-stream")},
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(provider.calls[0][0:2], (JPEG, "image/jpeg"))

    def test_image_size_limit_is_enforced_before_model_call(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        large_jpeg = b"\xff\xd8\xff" + b"x" * self.settings.max_image_bytes
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", large_jpeg, "image/jpeg")},
            )
        self.assertEqual(response.status_code, 413)
        self.assertEqual(provider.calls, [])

    def test_missing_provider_key_disables_digitization_safely(self) -> None:
        settings = Settings(
            openai_api_key="",
            openai_model="test-model",
            daily_request_limit=10,
            max_image_bytes=1024,
            quota_database_path=self.settings.quota_database_path,
        )
        with TestClient(create_app(settings)) as client:
            response = client.post(
                "/digitize",
                files={"image": ("song.jpg", JPEG, "image/jpeg")},
            )
        self.assertEqual(response.status_code, 503)
        self.assertNotIn("OPENAI_API_KEY", response.text)

    def test_per_client_daily_limit_is_enforced(self) -> None:
        provider = FakeDigitizer(VALID_RESULT, VALID_RESULT)
        with self.make_client(provider, limit=1) as client:
            first = client.post("/digitize", files={"image": ("song.jpg", JPEG, "image/jpeg")})
            second = client.post("/digitize", files={"image": ("song.jpg", JPEG, "image/jpeg")})

        self.assertEqual(first.status_code, 200)
        self.assertEqual(second.status_code, 429)
        self.assertEqual(len(provider.calls), 1)

    def test_multi_image_medley_returns_separated_structured_songs(self) -> None:
        valid_medley = {
            "medley_name": "Medley de Júbilo",
            "songs": [
                {
                    "title": "Cantemos al Rey",
                    "author": "Ministerio Vida",
                    "key": "G",
                    "sections": [
                        {
                            "name": "Coro",
                            "lines": [
                                {
                                    "text": "Cantemos al Rey",
                                    "chords": [{"chord": "G", "position": 0}],
                                }
                            ],
                        }
                    ],
                },
                {
                    "title": "Bueno es Dios",
                    "author": None,
                    "key": "D",
                    "sections": [
                        {
                            "name": "Verso 1",
                            "lines": [
                                {
                                    "text": "Bueno es Dios todo el tiempo",
                                    "chords": [{"chord": "D", "position": 0}],
                                }
                            ],
                        }
                    ],
                },
            ],
        }
        provider = FakeDigitizer(valid_medley)
        page2 = b"\xff\xd8\xff" + b"page two bytes"
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize-medley",
                files=[
                    ("images", ("page1.jpg", JPEG, "image/jpeg")),
                    ("images", ("page2.jpg", page2, "image/jpeg")),
                ],
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), valid_medley)
        self.assertEqual(len(provider.medley_calls), 1)
        self.assertEqual(
            provider.medley_calls[0][0],
            [(JPEG, "image/jpeg"), (page2, "image/jpeg")],
        )

    def test_medley_invalid_json_is_retried_once(self) -> None:
        valid_medley = {
            "medley_name": None,
            "songs": [
                {
                    "title": "Cantemos",
                    "author": None,
                    "key": "C",
                    "sections": [
                        {
                            "name": "Coro",
                            "lines": [
                                {
                                    "text": "Santo es el Señor",
                                    "chords": [{"chord": "C", "position": 0}],
                                }
                            ],
                        }
                    ],
                }
            ],
        }
        provider = FakeDigitizer({"songs": []}, valid_medley)
        with self.make_client(provider) as client:
            response = client.post(
                "/digitize-medley",
                files=[("images", ("page1.jpg", JPEG, "image/jpeg"))],
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(provider.medley_calls), 2)
        self.assertIsNotNone(provider.medley_calls[1][1])

    def test_empty_images_list_or_oversized_upload_returns_json_error(self) -> None:
        provider = FakeDigitizer(VALID_RESULT)
        with self.make_client(provider) as client:
            response = client.post("/digitize-medley")
        self.assertEqual(response.status_code, 422)
        self.assertIsInstance(response.json()["detail"], list)

    def test_provider_timeout_returns_504_with_clear_guidance(self) -> None:
        class TimeoutDigitizer(FakeDigitizer):
            async def generate_medley(
                self, images: list[tuple[bytes, str]], correction: str | None = None
            ) -> str:
                raise httpx.ReadTimeout("timed out")

        with self.make_client(TimeoutDigitizer()) as client:
            response = client.post(
                "/digitize-medley",
                files=[("images", ("page1.jpg", JPEG, "image/jpeg"))],
            )
        self.assertEqual(response.status_code, 504)
        self.assertIn("tardó demasiado", response.json()["detail"])

    def test_usage_endpoint_tracks_daily_quota_and_sanitized_traces(self) -> None:
        provider = FakeDigitizer(VALID_RESULT, VALID_RESULT)
        with self.make_client(provider, limit=1) as client:
            initial = client.get("/usage")
            self.assertEqual(initial.status_code, 200)
            self.assertEqual(initial.json()["daily_limit"], 1)
            self.assertEqual(initial.json()["used_today"], 0)
            self.assertEqual(initial.json()["remaining_today"], 1)
            self.assertEqual(initial.json()["recent_traces"], [])

            ok_resp = client.post("/digitize", files={"image": ("song.jpg", JPEG, "image/jpeg")})
            self.assertEqual(ok_resp.status_code, 200)

            blocked_resp = client.post(
                "/digitize", files={"image": ("song.jpg", JPEG, "image/jpeg")}
            )
            self.assertEqual(blocked_resp.status_code, 429)

            after = client.get("/usage")
            self.assertEqual(after.status_code, 200)
            body = after.json()
            self.assertEqual(body["used_today"], 1)
            self.assertEqual(body["remaining_today"], 0)
            self.assertEqual(len(body["recent_traces"]), 2)
            self.assertEqual(body["recent_traces"][0]["decision"], "blocked_daily_limit")
            self.assertEqual(body["recent_traces"][1]["decision"], "completed")
            self.assertIn("Canto de prueba", body["recent_traces"][1]["output_summary"])


if __name__ == "__main__":
    unittest.main()
