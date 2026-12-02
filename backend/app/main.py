import logging

from fastapi import FastAPI, File, HTTPException, Request, UploadFile
from fastapi.responses import JSONResponse
import httpx
from pydantic import ValidationError

from .config import Settings
from .provider import GeminiSongDigitizer, OpenAISongDigitizer, SongDigitizer
from .quota import DailyQuota
from .schemas import DigitizeResponse, MedleyDigitizeResponse


ALLOWED_TYPES = {
    "image/jpeg",
    "image/png",
    "image/webp",
    "image/heic",
    "image/heif",
}
HEIF_TYPES = {"image/heic", "image/heif"}
MAX_MEDLEY_IMAGES = 10


def _image_type(data: bytes) -> str | None:
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    if len(data) >= 12 and data[4:8] == b"ftyp":
        brands = {data[8:12]}
        brands.update(data[offset : offset + 4] for offset in range(16, len(data) - 3, 4))
        if brands & {b"heic", b"heix", b"hevc", b"hevx", b"heim", b"heis"}:
            return "image/heic"
        if brands & {b"mif1", b"msf1", b"mif2"}:
            return "image/heif"
    return None


async def _validate_upload(
    image: UploadFile,
    *,
    config: Settings,
    has_custom_provider: bool,
) -> tuple[bytes, str]:
    declared_type = (image.content_type or "").lower()
    if declared_type not in ALLOWED_TYPES and declared_type not in {
        "",
        "application/octet-stream",
    }:
        raise HTTPException(
            status_code=415,
            detail="Use a JPEG, PNG, WebP, HEIC, or HEIF image.",
        )

    data = await image.read(config.max_image_bytes + 1)
    if len(data) > config.max_image_bytes:
        raise HTTPException(status_code=413, detail="Image is larger than the allowed limit.")
    if not data:
        raise HTTPException(status_code=400, detail="The image is empty.")
    mime_type = _image_type(data)
    if mime_type is None or (
        declared_type in ALLOWED_TYPES and mime_type != declared_type
    ):
        raise HTTPException(status_code=415, detail="The uploaded file is not a valid supported image.")
    if mime_type in HEIF_TYPES and config.provider != "gemini" and not has_custom_provider:
        raise HTTPException(
            status_code=415,
            detail="HEIC and HEIF require Gemini. Choose Gemini or upload a JPEG, PNG, or WebP image.",
        )
    return data, mime_type


def _ensure_ready_and_consume_quota(
    *,
    request: Request,
    config: Settings,
    has_custom_provider: bool,
    request_quota: DailyQuota,
) -> None:
    configured_key = (
        (config.gemini_api_keys or (config.gemini_api_key,))
        if config.provider == "gemini"
        else config.openai_api_key
    )
    if not any(configured_key) and not has_custom_provider:
        raise HTTPException(status_code=503, detail="Digitization service is not configured.")
    if not request_quota.consume(request.client.host if request.client else None):
        raise HTTPException(status_code=429, detail="Daily digitization limit reached.")


def create_app(
    settings: Settings | None = None,
    provider: SongDigitizer | None = None,
    quota: DailyQuota | None = None,
) -> FastAPI:
    config = settings or Settings.from_env()
    if provider is not None:
        model_provider = provider
    elif config.provider == "gemini":
        gemini_keys = config.gemini_api_keys or config.gemini_api_key
        model_provider = GeminiSongDigitizer(gemini_keys, config.gemini_model)
    elif config.provider == "openai":
        model_provider = OpenAISongDigitizer(config.openai_api_key, config.openai_model)
    else:
        raise ValueError("AI_PROVIDER must be 'openai' or 'gemini'.")
    request_quota = quota or DailyQuota(config.quota_database_path, config.daily_request_limit)
    app = FastAPI(title="MSW Digitize API", version="1.0.0")

    @app.get("/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    @app.get("/usage")
    async def usage(request: Request) -> dict:
        client_host = request.client.host if request.client else None
        return request_quota.get_usage_summary(client_host)

    provider_label = "custom" if provider is not None else config.provider

    async def _run_with_schema_retry(
        generate_fn,
        validate_fn,
        schema_label: str,
        *,
        endpoint: str,
        input_summary: str,
        summarize_output,
    ):
        correction: str | None = None
        for attempt in range(2):
            try:
                raw_result = await generate_fn(correction)
                validated = validate_fn(raw_result)
                retries_used = getattr(model_provider, "last_retries_used", 0)
                request_quota.record_trace(
                    endpoint=endpoint,
                    provider=provider_label,
                    input_summary=input_summary,
                    output_summary=summarize_output(validated),
                    decision="completed",
                    retries_used=retries_used,
                )
                return validated
            except ValidationError as error:
                if attempt == 0:
                    correction = str(error)[:1500]
                    continue
                request_quota.record_trace(
                    endpoint=endpoint,
                    provider=provider_label,
                    input_summary=input_summary,
                    output_summary=f"Schema inválido ({schema_label})",
                    decision="error",
                    retries_used=getattr(model_provider, "last_retries_used", 0),
                    error_message=f"Schema validation error ({schema_label})",
                )
                raise HTTPException(
                    status_code=502,
                    detail=f"The model returned data that does not match the {schema_label} schema.",
                ) from None
            except HTTPException:
                raise
            except httpx.TimeoutException:
                logging.exception("Song digitization provider request timed out.")
                request_quota.record_trace(
                    endpoint=endpoint,
                    provider=provider_label,
                    input_summary=input_summary,
                    output_summary="Tiempo de espera agotado en proveedor",
                    decision="error",
                    retries_used=getattr(model_provider, "last_retries_used", 0),
                    error_message="Provider request timed out",
                )
                raise HTTPException(
                    status_code=504,
                    detail="La IA tardó demasiado en procesar las fotos del medley. Intenta con menos páginas a la vez o vuelve a intentarlo.",
                ) from None
            except Exception:
                logging.exception("Song digitization provider request failed.")
                request_quota.record_trace(
                    endpoint=endpoint,
                    provider=provider_label,
                    input_summary=input_summary,
                    output_summary="Fallo en solicitud al proveedor",
                    decision="error",
                    retries_used=getattr(model_provider, "last_retries_used", 0),
                    error_message="Provider request failed",
                )
                raise HTTPException(
                    status_code=502,
                    detail="Could not digitize this image. Please try again.",
                ) from None
        raise HTTPException(status_code=502, detail="Could not digitize this image.")

    @app.post("/digitize", response_model=DigitizeResponse)
    async def digitize(request: Request, image: UploadFile = File(...)) -> DigitizeResponse:
        data, mime_type = await _validate_upload(
            image, config=config, has_custom_provider=provider is not None
        )
        input_summary = f"1 imagen ({mime_type}, {len(data)} bytes)"
        try:
            _ensure_ready_and_consume_quota(
                request=request,
                config=config,
                has_custom_provider=provider is not None,
                request_quota=request_quota,
            )
        except HTTPException as error:
            if error.status_code == 429:
                request_quota.record_trace(
                    endpoint="/digitize",
                    provider=provider_label,
                    input_summary=input_summary,
                    output_summary="Bloqueado por límite diario",
                    decision="blocked_daily_limit",
                    error_message=str(error.detail),
                )
            raise
        return await _run_with_schema_retry(
            lambda correction: model_provider.generate(data, mime_type, correction),
            DigitizeResponse.model_validate_json,
            "song",
            endpoint="/digitize",
            input_summary=input_summary,
            summarize_output=lambda res: f"Título: {res.title or 'sin título'} · {len(res.sections)} secciones",
        )

    @app.post("/digitize-medley", response_model=MedleyDigitizeResponse)
    async def digitize_medley(
        request: Request, images: list[UploadFile] = File(...)
    ) -> MedleyDigitizeResponse:
        if not images:
            raise HTTPException(status_code=400, detail="Upload at least one medley image.")
        if len(images) > MAX_MEDLEY_IMAGES:
            raise HTTPException(
                status_code=400,
                detail=f"A medley request supports at most {MAX_MEDLEY_IMAGES} images.",
            )

        validated: list[tuple[bytes, str]] = []
        for image in images:
            validated.append(
                await _validate_upload(
                    image, config=config, has_custom_provider=provider is not None
                )
            )

        total_bytes = sum(len(chunk) for chunk, _ in validated)
        input_summary = f"{len(validated)} imágenes ({total_bytes} bytes)"
        try:
            _ensure_ready_and_consume_quota(
                request=request,
                config=config,
                has_custom_provider=provider is not None,
                request_quota=request_quota,
            )
        except HTTPException as error:
            if error.status_code == 429:
                request_quota.record_trace(
                    endpoint="/digitize-medley",
                    provider=provider_label,
                    input_summary=input_summary,
                    output_summary="Bloqueado por límite diario",
                    decision="blocked_daily_limit",
                    error_message=str(error.detail),
                )
            raise
        return await _run_with_schema_retry(
            lambda correction: model_provider.generate_medley(validated, correction),
            MedleyDigitizeResponse.model_validate_json,
            "medley",
            endpoint="/digitize-medley",
            input_summary=input_summary,
            summarize_output=lambda res: f"Medley: {res.medley_name or 'sin título'} · {len(res.songs)} canciones",
        )

    @app.exception_handler(HTTPException)
    async def safe_http_errors(request: Request, error: HTTPException) -> JSONResponse:
        return JSONResponse(status_code=error.status_code, content={"detail": error.detail})

    @app.exception_handler(Exception)
    async def safe_unhandled_errors(request: Request, error: Exception) -> JSONResponse:
        logging.exception("Unhandled error in digitization API.")
        return JSONResponse(
            status_code=500,
            content={"detail": "Internal server error while processing the request."},
        )

    return app


app = create_app()
