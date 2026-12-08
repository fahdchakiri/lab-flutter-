import re
import unicodedata

from pydantic import BaseModel


class Portrait(BaseModel):
    slug: str
    name: str
    page: int


# Portraits identified by the captions printed in the brochure.
PORTRAITS = (
    Portrait(slug="daissaoui", name="Kamal Daissaoui", page=4),
    Portrait(slug="kebaili", name="Ayoub Kebaili", page=10),
    Portrait(slug="marrachi", name="Ibrahim Marrachi", page=11),
    Portrait(slug="haddou", name="Hicham Haddou", page=12),
    Portrait(slug="rhouni", name="Marwane Rhouni", page=13),
    Portrait(slug="moukhtari", name="Safae El Moukhtari", page=15),
    Portrait(slug="assouane", name="Salma Assouane", page=18),
    Portrait(slug="benali", name="Benali", page=24),
    Portrait(slug="rharzouz", name="Fayssal Rharzouz", page=24),
    Portrait(slug="bakri", name="Houda El Hasnae Bakri", page=24),
    Portrait(slug="lachkar", name="Alami Lachkar", page=24),
    Portrait(slug="jabri", name="Rkia Jabri", page=24),
    Portrait(slug="tabaa", name="Mohamed Tabaa", page=27),
    Portrait(slug="sauter", name="Dominique Sauter", page=31),
    Portrait(slug="buffa", name="Michel Buffa", page=31),
)
PORTRAIT_BY_SLUG = {portrait.slug: portrait for portrait in PORTRAITS}
IMAGE_REQUEST = re.compile(r"\b(?:photos?|images?|portraits?|photographies?)\b")
DOCUMENT_IMAGE = re.compile(
    r"\b(?:cartes?|campus|sites?|pages?|logos?|laboratoires?)\b|\b(?:image|photo) de la brochure\b"
)
FOUNDER = re.compile(r"\b(?:president\s+fondateur|fondateur\s+de\s+l\s+emsi|du\s+fondateur)\b")


def normalized(text: str) -> str:
    ascii_text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    return " ".join(re.findall(r"[a-z0-9]+", ascii_text.lower()))


def find_portraits(question: str) -> list[Portrait] | None:
    text = normalized(question)
    if not IMAGE_REQUEST.search(text):
        return None

    words = set(text.split())
    matches = [
        portrait
        for portrait in PORTRAITS
        if portrait.slug in words or f" {normalized(portrait.name)} " in f" {text} "
    ]
    if matches:
        return matches
    if FOUNDER.search(text):
        return [PORTRAIT_BY_SLUG["daissaoui"]]
    if DOCUMENT_IMAGE.search(text):
        return None
    return []
