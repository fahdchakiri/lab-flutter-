import os
from typing import Annotated

import httpx
from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, StringConstraints

from brochure import PDF_PATH, ChatAnswer, answer_question
from portraits import PORTRAIT_BY_SLUG

app = FastAPI(title="Smart App API")
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("FRONTEND_ORIGINS", "").split(","),
    allow_origin_regex=os.getenv(
        "FRONTEND_ORIGIN_REGEX", r"http://(?:localhost|127\.0\.0\.1)(?::[0-9]+)?"
    ),
    allow_methods=["GET", "PUT", "POST"],
    allow_headers=["Authorization", "Content-Type"],
)
bearer = HTTPBearer(auto_error=False)
SessionCredentials = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)]


class Profile(BaseModel):
    id: str
    email: str | None = None
    display_name: str | None = None


class ProfileUpdate(BaseModel):
    display_name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]


QuestionText = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]


class ChatQuestion(BaseModel):
    question: QuestionText
    previous_questions: list[QuestionText] = Field(default_factory=list, max_length=3)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/api/chat", response_model=ChatAnswer)
async def chat(
    question: ChatQuestion, response: Response, credentials: SessionCredentials
) -> ChatAnswer:
    await request_profile(response, credentials)
    return await answer_question(question.question, question.previous_questions)


@app.get("/api/brochure/pages/{page}")
def brochure_page(page: int) -> FileResponse:
    image = PDF_PATH.parent / "pages" / f"page-{page:02}.jpg"
    if page < 1 or not image.is_file():
        raise HTTPException(404, "Page de brochure introuvable")
    return FileResponse(image, media_type="image/jpeg")


@app.get("/api/brochure/portraits/{slug}")
def brochure_portrait(slug: str) -> FileResponse:
    if slug not in PORTRAIT_BY_SLUG:
        raise HTTPException(404, "Portrait introuvable")
    image = PDF_PATH.parent / "portraits" / f"{slug}.jpg"
    if not image.is_file():
        raise HTTPException(404, "Portrait introuvable")
    return FileResponse(image, media_type="image/jpeg")


@app.post("/api/chat/audio", response_model=ChatAnswer)
async def chat_audio(
    request: Request, response: Response, credentials: SessionCredentials, format: str
) -> ChatAnswer:
    await request_profile(response, credentials)
    if format not in {"mp3", "mp4", "m4a", "wav", "webm", "mpeg", "mpga", "ogg", "flac"}:
        raise HTTPException(415, "Format audio non pris en charge")
    api_key = os.getenv("OPENAI_API_KEY", "").strip()
    if not api_key:
        raise HTTPException(503, "Transcription indisponible. Configure OPENAI_API_KEY sur FastAPI.")
    audio = bytearray()
    async for chunk in request.stream():
        if len(audio) + len(chunk) > 10 * 1024 * 1024:
            raise HTTPException(413, "Le fichier audio dépasse 10 Mo")
        audio.extend(chunk)
    if not audio:
        raise HTTPException(422, "Le fichier audio est vide")

    try:
        async with httpx.AsyncClient(timeout=45.0) as client:
            transcription = await client.post(
                "https://api.openai.com/v1/audio/transcriptions",
                headers={"Authorization": f"Bearer {api_key}"},
                files={"file": (f"question.{format}", bytes(audio), "application/octet-stream")},
                data={"model": os.getenv("OPENAI_TRANSCRIPTION_MODEL", "gpt-4o-mini-transcribe")},
            )
        if transcription.status_code in (400, 415, 422):
            raise HTTPException(422, "Le fichier audio n’a pas pu être lu")
        transcription.raise_for_status()
        transcript = transcription.json()["text"].strip()
    except (httpx.HTTPError, ValueError, KeyError, TypeError, AttributeError) as exc:
        raise HTTPException(502, "Service de transcription indisponible") from exc
    if not transcript:
        raise HTTPException(422, "Aucune parole comprise dans le fichier")
    answer = await answer_question(transcript[:500])
    answer.transcript = transcript
    return answer


@app.get("/api/me")
async def me(
    response: Response,
    credentials: SessionCredentials,
) -> Profile:
    return await request_profile(response, credentials)


@app.put("/api/me")
async def update_me(
    update: ProfileUpdate,
    response: Response,
    credentials: SessionCredentials,
) -> Profile:
    return await request_profile(response, credentials, update)


async def request_profile(
    response: Response,
    credentials: HTTPAuthorizationCredentials | None,
    update: ProfileUpdate | None = None,
) -> Profile:
    unauthorized = HTTPException(
        401, "Session Supabase manquante ou invalide", headers={"WWW-Authenticate": "Bearer"}
    )
    if credentials is None:
        raise unauthorized

    url = os.getenv("SUPABASE_URL", "").rstrip("/")
    key = os.getenv("SUPABASE_PUBLISHABLE_KEY", "")
    if not url.startswith("https://") or not key.startswith("sb_publishable_"):
        raise HTTPException(503, "Configuration Supabase manquante")

    try:
        async with httpx.AsyncClient(timeout=5.0) as client:
            auth = await client.request(
                "GET" if update is None else "PUT",
                f"{url}/auth/v1/user",
                headers={"apikey": key, "Authorization": f"Bearer {credentials.credentials}"},
                json=None if update is None else {"data": update.model_dump()},
            )
        if auth.status_code in (401, 403):
            raise unauthorized
        auth.raise_for_status()
        user = auth.json()
        if not isinstance(user, dict):
            raise ValueError("Réponse Supabase inattendue")
        metadata = user.get("user_metadata")
        name = None
        if isinstance(metadata, dict):
            for field in ("display_name", "full_name"):
                value = metadata.get(field)
                if isinstance(value, str) and value.strip():
                    name = value.strip()
                    break
        profile = Profile(id=user["id"], email=user.get("email"), display_name=name)
    except (httpx.HTTPError, ValueError, KeyError) as exc:
        raise HTTPException(502, "Service Supabase indisponible") from exc

    response.headers["Cache-Control"] = "no-store"
    return profile
