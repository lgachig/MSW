import unittest
from unittest.mock import patch

import httpx

from app.provider import GeminiSongDigitizer, OpenAISongDigitizer, _gemini_schema


class FakeAsyncClient:
    responses: list[httpx.Response] = []
    calls: list[dict] = []

    def __init__(self, *args, **kwargs):
        pass

    async def __aenter__(self):
        type(self).calls = []
        return self

    async def __aexit__(self, *args):
        return None

    async def post(self, url, headers, json):
        type(self).calls.append({"url": url, "headers": headers, "json": json})
        return type(self).responses.pop(0)


def response(status: int, body: dict) -> httpx.Response:
    request = httpx.Request("POST", "https://generativelanguage.googleapis.com/test")
    return httpx.Response(status, json=body, request=request)


class GeminiProviderTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        FakeAsyncClient.responses = []
        FakeAsyncClient.calls = []

    async def test_uses_next_key_after_quota_error_and_sends_supported_schema(self):
        FakeAsyncClient.responses = [
            response(429, {"error": {"message": "quota exceeded"}}),
            response(200, {"candidates": [{"content": {"parts": [{"text": "{}"}]}}]}),
        ]
        provider = GeminiSongDigitizer(["first-test-key", "second-test-key"], "test-model")

        with patch("app.provider.httpx.AsyncClient", FakeAsyncClient):
            result = await provider.generate(b"image", "image/png")

        self.assertEqual(result, "{}")
        self.assertEqual(
            [call["headers"]["x-goog-api-key"] for call in FakeAsyncClient.calls],
            ["first-test-key", "second-test-key"],
        )
        schema = FakeAsyncClient.calls[-1]["json"]["generationConfig"]["responseSchema"]
        self.assertNotIn("additionalProperties", schema)
        self.assertNotIn("additionalProperties", schema["properties"]["sections"]["items"])

    async def test_does_not_rotate_keys_for_schema_request_errors(self):
        FakeAsyncClient.responses = [
            response(400, {"error": {"message": "Invalid response schema"}}),
            response(200, {"candidates": [{"content": {"parts": [{"text": "{}"}]}}]}),
        ]
        provider = GeminiSongDigitizer(["first-test-key", "second-test-key"], "test-model")

        with patch("app.provider.httpx.AsyncClient", FakeAsyncClient):
            with self.assertRaisesRegex(RuntimeError, "Invalid response schema"):
                await provider.generate(b"image", "image/png")

        self.assertEqual(len(FakeAsyncClient.calls), 1)

    async def test_rotates_keys_when_model_is_temporarily_unavailable(self):
        FakeAsyncClient.responses = [
            response(503, {"error": {"message": "high demand"}}),
            response(200, {"candidates": [{"content": {"parts": [{"text": "{}"}]}}]}),
        ]
        provider = GeminiSongDigitizer(["first-test-key", "second-test-key"], "test-model")

        with patch("app.provider.httpx.AsyncClient", FakeAsyncClient):
            result = await provider.generate(b"image", "image/png")

        self.assertEqual(result, "{}")
        self.assertEqual(
            [call["headers"]["x-goog-api-key"] for call in FakeAsyncClient.calls],
            ["first-test-key", "second-test-key"],
        )

    def test_converts_nullable_json_schema_types_for_gemini(self):
        schema = _gemini_schema({"type": "object", "properties": {
            "title": {"type": ["string", "null"]},
        }})

        self.assertEqual(schema["properties"]["title"], {"type": "string", "nullable": True})

    async def test_generate_medley_sends_all_images_and_valid_medley_schema(self):
        FakeAsyncClient.responses = [
            response(200, {"candidates": [{"content": {"parts": [{"text": "{}"}]}}]}),
        ]
        provider = GeminiSongDigitizer(["first-test-key"], "test-model")

        with patch("app.provider.httpx.AsyncClient", FakeAsyncClient):
            result = await provider.generate_medley(
                [(b"page1", "image/jpeg"), (b"page2", "image/png")]
            )

        self.assertEqual(result, "{}")
        parts = FakeAsyncClient.calls[0]["json"]["contents"][0]["parts"]
        self.assertEqual(len(parts), 3)
        self.assertEqual(parts[1]["inline_data"]["mime_type"], "image/jpeg")
        self.assertEqual(parts[2]["inline_data"]["mime_type"], "image/png")
        schema = FakeAsyncClient.calls[0]["json"]["generationConfig"]["responseSchema"]
        self.assertNotIn("additionalProperties", schema)
        self.assertIn("songs", schema["properties"])

    async def test_gemini_retries_with_exponential_backoff_when_all_keys_fail_transiently(self):
        class PersistentFakeAsyncClient(FakeAsyncClient):
            all_calls: list[dict] = []

            async def __aenter__(self):
                return self

            async def post(self, url, headers, json):
                type(self).all_calls.append({"url": url, "headers": headers, "json": json})
                return type(self).responses.pop(0)

        PersistentFakeAsyncClient.all_calls = []
        PersistentFakeAsyncClient.responses = [
            response(429, {"error": {"message": "rate limit 1"}}),
            response(503, {"error": {"message": "rate limit 2"}}),
            response(200, {"candidates": [{"content": {"parts": [{"text": "{\"ok\": true}"}]}}]}),
        ]
        waits: list[float] = []

        async def record_sleep(seconds: float) -> None:
            waits.append(seconds)

        provider = GeminiSongDigitizer(
            ["only-test-key"],
            "test-model",
            backoff_delays=(1.0, 2.0),
            sleep_fn=record_sleep,
        )

        with patch("app.provider.httpx.AsyncClient", PersistentFakeAsyncClient):
            result = await provider.generate(b"image", "image/png")

        self.assertEqual(result, '{"ok": true}')
        self.assertEqual(waits, [1.0, 2.0])
        self.assertEqual(provider.last_retries_used, 2)
        self.assertEqual(len(PersistentFakeAsyncClient.all_calls), 3)

    async def test_openai_retries_transient_timeout_and_503_with_backoff(self):
        class OpenAIFakeAsyncClient:
            events: list[object] = []

            def __init__(self, *args, **kwargs):
                pass

            async def __aenter__(self):
                return self

            async def __aexit__(self, *args):
                return None

            async def post(self, url, headers, json):
                item = type(self).events.pop(0)
                if isinstance(item, Exception):
                    raise item
                return item

        waits: list[float] = []

        async def record_sleep(seconds: float) -> None:
            waits.append(seconds)

        OpenAIFakeAsyncClient.events = [
            httpx.ReadTimeout("timeout"),
            response(503, {"error": {"message": "unavailable"}}),
            response(
                200,
                {
                    "status": "completed",
                    "output": [
                        {
                            "type": "message",
                            "content": [{"type": "output_text", "text": "{\"title\": \"Ok\"}"}],
                        }
                    ],
                },
            ),
        ]
        provider = OpenAISongDigitizer(
            "openai-test-key",
            "gpt-test",
            backoff_delays=(1.0, 2.0),
            sleep_fn=record_sleep,
        )

        with patch("app.provider.httpx.AsyncClient", OpenAIFakeAsyncClient):
            result = await provider.generate(b"image", "image/png")

        self.assertEqual(result, '{"title": "Ok"}')
        self.assertEqual(waits, [1.0, 2.0])
        self.assertEqual(provider.last_retries_used, 2)


if __name__ == "__main__":
    unittest.main()
