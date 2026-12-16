import asyncio
import base64
from collections.abc import Awaitable, Callable
from typing import Protocol, TypeVar

import httpx

_T = TypeVar("_T")
DEFAULT_BACKOFF_DELAYS: tuple[float, ...] = (1.0, 2.0)


def _is_transient_provider_error(exc: Exception) -> bool:
    if isinstance(exc, (httpx.TimeoutException, httpx.TransportError)):
        return True
    if isinstance(exc, httpx.HTTPStatusError):
        return exc.response.status_code in {429, 500, 502, 503, 504}
    return False


async def retry_with_backoff(
    operation: Callable[[], Awaitable[_T]],
    *,
    backoff_delays: tuple[float, ...] = DEFAULT_BACKOFF_DELAYS,
    sleep_fn: Callable[[float], Awaitable[None]] = asyncio.sleep,
    should_retry: Callable[[Exception], bool] = _is_transient_provider_error,
) -> tuple[_T, int]:
    """Run an async provider operation with controlled exponential backoff."""
    retries_used = 0
    while True:
        try:
            result = await operation()
            return result, retries_used
        except Exception as exc:
            if retries_used < len(backoff_delays) and should_retry(exc):
                await sleep_fn(backoff_delays[retries_used])
                retries_used += 1
                continue
            raise


SONG_SECTIONS_SCHEMA = {
    "type": "array",
    "items": {
        "type": "object",
        "additionalProperties": False,
        "required": ["name", "lines"],
        "properties": {
            "name": {"type": "string"},
            "lines": {
                "type": "array",
                "items": {
                    "type": "object",
                    "additionalProperties": False,
                    "required": ["text", "chords"],
                    "properties": {
                        "text": {"type": "string"},
                        "chords": {
                            "type": "array",
                            "items": {
                                "type": "object",
                                "additionalProperties": False,
                                "required": ["chord", "position"],
                                "properties": {
                                    "chord": {"type": "string"},
                                    "position": {"type": "integer"},
                                },
                            },
                        },
                    },
                },
            },
        },
    },
}

OUTPUT_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["title", "key", "sections"],
    "properties": {
        "title": {"type": ["string", "null"]},
        "key": {"type": ["string", "null"]},
        "sections": SONG_SECTIONS_SCHEMA,
    },
}

MEDLEY_OUTPUT_SCHEMA = {
    "type": "object",
    "additionalProperties": False,
    "required": ["medley_name", "songs"],
    "properties": {
        "medley_name": {"type": ["string", "null"]},
        "songs": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["title", "author", "key", "sections"],
                "properties": {
                    "title": {"type": "string"},
                    "author": {"type": ["string", "null"]},
                    "key": {"type": ["string", "null"]},
                    "sections": SONG_SECTIONS_SCHEMA,
                },
            },
        },
    },
}


def _gemini_schema(schema: dict) -> dict:
    """Keep only schema fields accepted by Gemini's structured output API."""
    def clean(value):
        if isinstance(value, dict):
            cleaned = {
                key: clean(child)
                for key, child in value.items()
                if key not in {"additionalProperties", "type"}
            }
            schema_type = value.get("type")
            if isinstance(schema_type, list):
                non_null_types = [item for item in schema_type if item != "null"]
                if len(non_null_types) != 1:
                    raise ValueError("Gemini schema fields must have one non-null type.")
                cleaned["type"] = non_null_types[0]
                cleaned["nullable"] = "null" in schema_type
            elif schema_type is not None:
                cleaned["type"] = schema_type
            return cleaned
        if isinstance(value, list):
            return [clean(item) for item in value]
        return value

    return clean(schema)


_SINGLE_SONG_PROMPT = (
    "Read this song sheet. Return only the requested JSON. Preserve the visible "
    "lyrics and chord names. Each chord position is its zero-based character "
    "column above the lyric line. Keep line order and group lines into visible "
    "sections. Identify the musical key precisely: if explicitly written (e.g. 'Tono: G', "
    "'Key: D', 'F#m'), use it; otherwise deduce the tonality accurately from the tonal center "
    "and chord progression. If the title is not visible, use null. Never invent lyrics or chords."
)

_MEDLEY_PROMPT = (
    "Read these worship medley song sheet image(s) in sequence from page 1 to the last page. "
    "Return only the requested JSON. Identify each distinct song included in the medley and assign "
    "every section, lyric line, and chord to the exact song it belongs to—even if one song starts at "
    "the bottom of one page and continues onto the next page. For every song, preserve the visible "
    "lyrics and chord names, set each chord position as its zero-based character column above the lyric "
    "line, group lines into visible sections, identify its title (or 'Canción N' if unnamed), identify "
    "its author/artist if visible (otherwise null), and determine its musical key (written or deduced "
    "from the tonal center and chords). If a medley title is visible, set medley_name; otherwise null. "
    "Never invent lyrics or chords."
)


def _with_correction(prompt: str, correction: str | None) -> str:
    if not correction:
        return prompt
    return f"{prompt} Correct the previous result to satisfy the schema: {correction}"


class SongDigitizer(Protocol):
    async def generate(
        self, image: bytes, mime_type: str, correction: str | None = None
    ) -> str: ...

    async def generate_medley(
        self, images: list[tuple[bytes, str]], correction: str | None = None
    ) -> str: ...


class OpenAISongDigitizer:
    def __init__(
        self,
        api_key: str,
        model: str,
        timeout_seconds: float = 120,
        backoff_delays: tuple[float, ...] = DEFAULT_BACKOFF_DELAYS,
        sleep_fn: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ):
        self._api_key = api_key
        self._model = model
        self._timeout_seconds = timeout_seconds
        self._backoff_delays = backoff_delays
        self._sleep_fn = sleep_fn
        self.last_retries_used = 0

    async def generate(
        self, image: bytes, mime_type: str, correction: str | None = None
    ) -> str:
        result, retries = await retry_with_backoff(
            lambda: self._post_images(
                images=[(image, mime_type)],
                prompt=_with_correction(_SINGLE_SONG_PROMPT, correction),
                schema_name="song_digitization",
                schema=OUTPUT_SCHEMA,
                max_output_tokens=8000,
            ),
            backoff_delays=self._backoff_delays,
            sleep_fn=self._sleep_fn,
        )
        self.last_retries_used = retries
        return result

    async def generate_medley(
        self, images: list[tuple[bytes, str]], correction: str | None = None
    ) -> str:
        result, retries = await retry_with_backoff(
            lambda: self._post_images(
                images=images,
                prompt=_with_correction(_MEDLEY_PROMPT, correction),
                schema_name="medley_digitization",
                schema=MEDLEY_OUTPUT_SCHEMA,
                max_output_tokens=16000,
                timeout_seconds=max(self._timeout_seconds, 240.0),
            ),
            backoff_delays=self._backoff_delays,
            sleep_fn=self._sleep_fn,
        )
        self.last_retries_used = retries
        return result

    async def _post_images(
        self,
        *,
        images: list[tuple[bytes, str]],
        prompt: str,
        schema_name: str,
        schema: dict,
        max_output_tokens: int,
        timeout_seconds: float | None = None,
    ) -> str:
        if not self._api_key:
            raise RuntimeError("The server model API key is not configured.")

        content: list[dict] = [{"type": "input_text", "text": prompt}]
        for image, mime_type in images:
            encoded_image = base64.b64encode(image).decode("ascii")
            content.append(
                {
                    "type": "input_image",
                    "image_url": f"data:{mime_type};base64,{encoded_image}",
                    "detail": "high",
                }
            )

        payload = {
            "model": self._model,
            "input": [{"role": "user", "content": content}],
            "text": {
                "format": {
                    "type": "json_schema",
                    "name": schema_name,
                    "strict": True,
                    "schema": schema,
                }
            },
            "max_output_tokens": max_output_tokens,
            "store": False,
        }

        timeout = timeout_seconds or self._timeout_seconds
        async with httpx.AsyncClient(timeout=timeout) as client:
            response = await client.post(
                "https://api.openai.com/v1/responses",
                headers={"Authorization": f"Bearer {self._api_key}"},
                json=payload,
            )
            response.raise_for_status()

        result = response.json()
        if result.get("status") == "incomplete":
            raise ValueError("The model returned an incomplete result.")
        for item in result.get("output", []):
            if item.get("type") != "message":
                continue
            for part in item.get("content", []):
                if part.get("type") == "refusal":
                    raise ValueError("The model refused the image request.")
                if part.get("type") == "output_text":
                    return part["text"]
        raise ValueError("The model returned no structured text.")


class GeminiSongDigitizer:
    def __init__(
        self,
        api_keys: str | list[str] | tuple[str, ...],
        model: str,
        timeout_seconds: float = 120,
        backoff_delays: tuple[float, ...] = DEFAULT_BACKOFF_DELAYS,
        sleep_fn: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ):
        if isinstance(api_keys, str):
            api_keys = [api_keys]
        self._api_keys = [key.strip() for key in api_keys if key.strip()]
        self._model = model
        self._timeout_seconds = timeout_seconds
        self._backoff_delays = backoff_delays
        self._sleep_fn = sleep_fn
        self._next_key = 0
        self.last_retries_used = 0

    async def generate(
        self, image: bytes, mime_type: str, correction: str | None = None
    ) -> str:
        result, retries = await retry_with_backoff(
            lambda: self._post_images(
                images=[(image, mime_type)],
                prompt=_with_correction(_SINGLE_SONG_PROMPT, correction),
                schema=OUTPUT_SCHEMA,
                max_output_tokens=8000,
            ),
            backoff_delays=self._backoff_delays,
            sleep_fn=self._sleep_fn,
        )
        self.last_retries_used = retries
        return result

    async def generate_medley(
        self, images: list[tuple[bytes, str]], correction: str | None = None
    ) -> str:
        result, retries = await retry_with_backoff(
            lambda: self._post_images(
                images=images,
                prompt=_with_correction(_MEDLEY_PROMPT, correction),
                schema=MEDLEY_OUTPUT_SCHEMA,
                max_output_tokens=32768,
                timeout_seconds=max(self._timeout_seconds, 240.0),
            ),
            backoff_delays=self._backoff_delays,
            sleep_fn=self._sleep_fn,
        )
        self.last_retries_used = retries
        return result

    async def _post_images(
        self,
        *,
        images: list[tuple[bytes, str]],
        prompt: str,
        schema: dict,
        max_output_tokens: int,
        timeout_seconds: float | None = None,
    ) -> str:
        if not self._api_keys:
            raise RuntimeError("The server model API key is not configured.")

        parts: list[dict] = [{"text": prompt}]
        for image, mime_type in images:
            parts.append(
                {
                    "inline_data": {
                        "mime_type": mime_type,
                        "data": base64.b64encode(image).decode("ascii"),
                    }
                }
            )

        payload = {
            "contents": [{"role": "user", "parts": parts}],
            "generationConfig": {
                "responseMimeType": "application/json",
                "responseSchema": _gemini_schema(schema),
                "maxOutputTokens": max_output_tokens,
            },
        }
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self._model}:generateContent"
        )

        def safe_error_message(response: httpx.Response) -> str:
            try:
                message = str(response.json().get("error", {}).get("message", ""))
            except (ValueError, AttributeError):
                message = ""
            for secret in self._api_keys:
                if secret:
                    message = message.replace(secret, "[redacted]")
            return message[:500] or "No provider error message was returned."

        timeout = timeout_seconds or self._timeout_seconds
        last_error: httpx.HTTPStatusError | None = None
        async with httpx.AsyncClient(timeout=timeout) as client:
            for attempt in range(len(self._api_keys)):
                key_index = (self._next_key + attempt) % len(self._api_keys)
                response = await client.post(
                    url,
                    headers={"x-goog-api-key": self._api_keys[key_index]},
                    json=payload,
                )
                if response.is_success:
                    self._next_key = (key_index + 1) % len(self._api_keys)
                    break
                message = safe_error_message(response)
                key_error = response.status_code == 400 and any(
                    term in message.lower() for term in ("api key", "api_key", "key not valid")
                )
                retryable_status = response.status_code in {401, 403, 429, 500, 502, 503, 504}
                if not retryable_status and not key_error:
                    raise RuntimeError(f"Gemini HTTP {response.status_code}: {message}")
                last_error = httpx.HTTPStatusError(
                    f"Gemini HTTP {response.status_code}: {message}",
                    request=response.request,
                    response=response,
                )
            else:
                assert last_error is not None
                raise last_error

        result = response.json()
        candidates = result.get("candidates", [])
        if not candidates:
            raise ValueError("The model returned no candidates.")
        if candidates[0].get("finishReason") == "MAX_TOKENS":
            raise ValueError("The model output exceeded max tokens and was truncated.")
        parts = candidates[0].get("content", {}).get("parts", [])
        for part in parts:
            if "text" in part:
                return part["text"]
        raise ValueError("The model returned no structured text.")
