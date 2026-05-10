import os
import re
import tempfile
import pdfplumber
from fastapi import FastAPI, HTTPException, UploadFile, File
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from groq import Groq
import chromadb
from sentence_transformers import SentenceTransformer, CrossEncoder
from dotenv import load_dotenv
load_dotenv()

# ── Config ───────────────────────────────────────────────────────────────────
CHROMA_PATH      = "../data/chroma_db"
COLLECTION_NAME  = "qanoon_labour"
EMBED_MODEL      = "BAAI/bge-small-en-v1.5"
RERANK_MODEL     = "cross-encoder/ms-marco-MiniLM-L-6-v2"   # lightweight reranker
GROQ_MODEL       = "llama-3.3-70b-versatile"                 # ← upgrade from 8b
TOP_K_RETRIEVE   = 12   # fetch more, then rerank down to TOP_K_FINAL
TOP_K_FINAL      = 5
SCORE_THRESHOLD  = 0.70  # cosine similarity floor before reranking
EXCERPT_LEN      = 500   # longer excerpts for better citations

# ── Init ─────────────────────────────────────────────────────────────────────
print("Loading embedding model...")
embedder  = SentenceTransformer(EMBED_MODEL)

print("Loading reranker...")
reranker  = CrossEncoder(RERANK_MODEL)

chroma     = chromadb.PersistentClient(path=CHROMA_PATH)
collection = chroma.get_collection(COLLECTION_NAME)
groq       = Groq(api_key=os.environ["GROQ_API_KEY"])

app = FastAPI(title="QanoonAI", version="2.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── Schemas ──────────────────────────────────────────────────────────────────
class AskRequest(BaseModel):
    question: str
    session_document: str | None = None

class Citation(BaseModel):
    law_name:       str
    section_number: str
    section_title:  str
    excerpt:        str

class AskResponse(BaseModel):
    answer:    str
    citations: list[Citation]

# ── Junk filter (catches any gazette noise that slips through chunking) ────────
_JUNK_RE = re.compile(
    r'(gazette of pakistan'
    r'|(ISLAMABAD|KARACHI|LAHORE|RAWALPINDI|PESHAWAR),?\s+(MONDAY|TUESDAY|WEDNESDAY|THURSDAY|FRIDAY|SATURDAY|SUNDAY)'
    r'|No\.\s*(F\.|Legis)'
    r'|assent of the president'
    r'|hereby published for general)',
    re.IGNORECASE
)

def _is_junk(text: str) -> bool:
    return bool(_JUNK_RE.search(text[:300]))


# ── Retrieval + reranking ─────────────────────────────────────────────────────
def retrieve(query: str) -> list[dict]:
    embedding = embedder.encode(query).tolist()
    results   = collection.query(
        query_embeddings = [embedding],
        n_results        = TOP_K_RETRIEVE,
        include          = ["documents", "metadatas", "distances"],
    )

    candidates = []
    for doc, meta, dist in zip(
        results["documents"][0],
        results["metadatas"][0],
        results["distances"][0],
    ):
        score = round(1 - dist, 3)
        if score < SCORE_THRESHOLD:
            continue
        if _is_junk(doc):
            continue
        if meta.get("ocr_quality", 1.0) < 0.45:   # skip known-bad OCR chunks
            continue
        candidates.append({
            "text":           doc,
            "law_name":       meta.get("law_name",       "Unknown Act"),
            "section_number": meta.get("section_number", ""),
            "section_title":  meta.get("section_title",  ""),
            "score":          score,
        })

    if not candidates:
        return []

    # ── Rerank with cross-encoder ─────────────────────────────────────────────
    pairs  = [(query, c["text"]) for c in candidates]
    scores = reranker.predict(pairs)
    for c, s in zip(candidates, scores):
        c["rerank_score"] = float(s)

    candidates.sort(key=lambda x: x["rerank_score"], reverse=True)
    return candidates[:TOP_K_FINAL]


# ── Context builder ───────────────────────────────────────────────────────────
def build_context(chunks: list[dict], session_doc: str | None) -> str:
    parts = []

    if session_doc:
        parts.append(
            "=== UPLOADED EMPLOYMENT DOCUMENT ===\n"
            + session_doc[:3000]
            + "\n=== END OF DOCUMENT ===\n"
        )

    parts.append("=== RELEVANT PAKISTANI LABOUR LAW PROVISIONS ===")
    for i, c in enumerate(chunks, 1):
        sec = f"§ {c['section_number']}" if c["section_number"] not in ("", "N/A") else ""
        title = f"— {c['section_title']}" if c.get("section_title") and c["section_title"] not in ("", "N/A") else ""
        parts.append(
            f"\n[{i}] {c['law_name']} {sec} {title}\n"
            f"{c['text']}\n"
        )

    return "\n".join(parts)


# ── System prompt ─────────────────────────────────────────────────────────────
SYSTEM_PROMPT = """You are QanoonAI, a Pakistani labour law assistant helping workers understand their legal rights.

INSTRUCTIONS:
- Answer in plain, simple English. Avoid jargon; if you must use a legal term, define it.
- ALWAYS cite the specific law name and section number your answer is based on.
- Synthesize across multiple provisions when relevant — don't just quote one section.
- Do NOT invent legal rules or fill gaps with assumptions.
- If an uploaded employment document is present, explicitly compare its terms against what the law requires.
- If the law sets a minimum standard, state it clearly (e.g. exact days, notice period, rate).
- Keep answers focused: 3–6 sentences for simple questions, up to 10 for complex ones.

WHEN THE CONTEXT IS INSUFFICIENT:
- If the context contains procedural rules (how wages are set, who sets them) but NOT the actual current figure/rate the user is asking about, say exactly this:
  "The laws in my database cover how [X] is set, but not the current [X] amount — this is updated periodically by government notification. For the latest figure, check: [suggest exact source]."
- Useful Pakistani government sources to suggest by topic:
  • Minimum wage → Ministry of Overseas Pakistanis & Human Resource Development (mohrd.gov.pk) or relevant Provincial Labour Department
  • Tax rates → Federal Board of Revenue (fbr.gov.pk)
  • EOBI pension → Employees Old-Age Benefits Institution (eobi.gov.pk)

- End every answer with: "⚖️ Note: This is general legal information, not legal advice. For your specific situation, consult a qualified labour lawyer."
"""


def ask_groq(question: str, context: str) -> str:
    user_msg = (
        f"Pakistani labour law context:\n\n{context}\n\n"
        f"Worker's question: {question}\n\n"
        f"Answer based strictly on the provisions above. "
        f"Mention specific law names and section numbers in your answer."
    )

    resp = groq.chat.completions.create(
        model    = GROQ_MODEL,
        messages = [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user",   "content": user_msg},
        ],
        temperature = 0.1,
        max_tokens  = 768,
    )
    return resp.choices[0].message.content.strip()


# ── PDF extraction ────────────────────────────────────────────────────────────
def extract_pdf_text(file_bytes: bytes) -> str:
    with tempfile.NamedTemporaryFile(suffix=".pdf", delete=False) as tmp:
        tmp.write(file_bytes)
        tmp_path = tmp.name
    text = ""
    try:
        with pdfplumber.open(tmp_path) as pdf:
            for page in pdf.pages:
                t = page.extract_text()
                if t:
                    text += t + "\n"
    finally:
        os.unlink(tmp_path)
    return text.strip()


# ── Routes ────────────────────────────────────────────────────────────────────
@app.get("/health")
def health():
    return {"status": "ok", "chunks_in_db": collection.count()}


@app.post("/ask", response_model=AskResponse)
def ask(req: AskRequest):
    if not req.question.strip():
        raise HTTPException(status_code=400, detail="Question cannot be empty")

    chunks  = retrieve(req.question)
    context = build_context(chunks, req.session_document)
    answer  = ask_groq(req.question, context)

    # Build deduplicated citations
    seen, citations = set(), []
    for c in chunks:
        key = f"{c['law_name']}_{c['section_number']}"
        if key not in seen:
            seen.add(key)
            # Trim excerpt at sentence boundary for cleaner display
            raw_excerpt = c["text"][:EXCERPT_LEN]
            last_period = raw_excerpt.rfind('.')
            excerpt = raw_excerpt[:last_period + 1] if last_period > 100 else raw_excerpt
            citations.append(Citation(
                law_name       = c["law_name"],
                section_number = c["section_number"],
                section_title  = c.get("section_title", ""),
                excerpt        = excerpt,
            ))

    return AskResponse(answer=answer, citations=citations)


@app.post("/upload")
async def upload_document(file: UploadFile = File(...)):
    if not file.filename.endswith(".pdf"):
        raise HTTPException(status_code=400, detail="Only PDF files accepted")
    contents = await file.read()
    if len(contents) > 5 * 1024 * 1024:
        raise HTTPException(status_code=400, detail="File too large (max 5 MB)")
    text = extract_pdf_text(contents)
    if len(text.strip()) < 50:
        raise HTTPException(
            status_code=422,
            detail="Could not extract text from this PDF. It may be scanned/image-based."
        )
    return {"filename": file.filename, "extracted_text": text, "char_count": len(text)}