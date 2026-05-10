# Backend

> AI-powered Pakistani Labour Law assistant. Workers ask questions in plain English; the backend retrieves relevant law provisions and returns a cited, plain-language answer.

---

## Project Structure

```
BACKEND/
├── backend/
│   ├── utils/
│   │   └── cleaner.py          # Text cleaning helpers
│   ├── chunker.py              # Splits law text into chunks for storage
│   ├── download_pdfs.py        # [Step 1] Downloads law PDFs from the web
│   ├── ingest.py               # [Step 4] Embeds chunks → saves to ChromaDB
│   ├── kaggle_extraction.py    # [Step 3] Extracts text from Kaggle dataset PDFs
│   ├── main.py                 # FastAPI app — the running API server
│   ├── pdf_extraction.py       # [Step 2] Extracts raw text from downloaded PDFs
│   └── verify_retrieval.py     # Debug helper: tests retrieval quality
├── data/
│   └── chroma_db/              # Vector database (auto-generated, do not edit)
├── venv/                       # Python virtual environment
├── .env                        # API keys 
└── requirements.txt            # Python dependencies
```

---

## Pipeline — How the Data Flows

Run these scripts **once** (in order) to build the knowledge base. You do **not** re-run them every time the server starts.

```
1. download_pdfs.py       →  Downloads Pakistani labour law PDFs
2. pdf_extraction.py      →  Extracts raw text from those PDFs
3. kaggle_extraction.py   →  Extracts text from supplementary Kaggle PDFs
4. ingest.py              →  Chunks text + creates embeddings → stores in ChromaDB
5. main.py                →  Starts the FastAPI server (run this to serve the API)
```

---

## Running the API Server

```bash
# 1. Activate virtual environment
venv\Scripts\activate          # Windows
source venv/bin/activate       # Mac/Linux

# 2. Add your Groq API key to .env
GROQ_API_KEY=your_key_here

# 3. Start the server
uvicorn backend.main:app --reload --port 8000
```

Server runs at: `http://localhost:8000`

---

## API Endpoints

### `GET /health`
Check if the server is running and how many law chunks are loaded.

**Response:**
```json
{
  "status": "ok",
  "chunks_in_db": 1042
}
```

---

### `POST /ask`
Ask a labour law question. Optionally include text extracted from an uploaded employment document to compare it against the law.

**Request Body:**
```json
{
  "question": "How many days of annual leave am I entitled to?",
  "session_document": "(optional) raw text of the user's employment contract"
}
```

**Response:**
```json
{
  "answer": "Under the Factories Act 1934, Section 49-B, every worker who has completed 12 months of continuous service is entitled to 14 days of annual leave with full wages...\n\n⚖️ Note: This is general legal information, not legal advice.",
  "citations": [
    {
      "law_name": "Factories Act 1934",
      "section_number": "49-B",
      "section_title": "Annual Leave with Wages",
      "excerpt": "Every adult worker who has worked for a period of 240 days or more..."
    }
  ]
}
```

**How it works internally:**
1. Question is embedded using `BAAI/bge-small-en-v1.5`
2. Top 12 matching law chunks are fetched from ChromaDB (cosine similarity ≥ 0.70)
3. A cross-encoder reranker (`ms-marco-MiniLM-L-6-v2`) re-scores and picks the top 5
4. Chunks + question are sent to **Groq (LLaMA 3.3 70B)** with a strict system prompt
5. Answer + deduplicated citations are returned

---

### `POST /upload`
Upload a PDF employment contract/document. Returns the extracted text, which the frontend should pass back as `session_document` in `/ask` calls.

**Request:** `multipart/form-data` with a `file` field (PDF only, max 5 MB)

**Response:**
```json
{
  "filename": "my_contract.pdf",
  "extracted_text": "This employment agreement is made between...",
  "char_count": 3821
}
```

**Typical frontend flow:**
```
User uploads PDF  →  POST /upload  →  store extracted_text in state
User asks question →  POST /ask (include extracted_text as session_document)
```

---

## Key Configuration (in `main.py`)

| Parameter | Value | What it does |
|---|---|---|
| `EMBED_MODEL` | `BAAI/bge-small-en-v1.5` | Converts text to vectors |
| `RERANK_MODEL` | `ms-marco-MiniLM-L-6-v2` | Re-scores retrieved chunks |
| `GROQ_MODEL` | `llama-3.3-70b-versatile` | LLM that generates the answer |
| `TOP_K_RETRIEVE` | `12` | Chunks fetched from DB before reranking |
| `TOP_K_FINAL` | `5` | Chunks passed to the LLM after reranking |
| `SCORE_THRESHOLD` | `0.70` | Minimum cosine similarity to include a chunk |

---

## Environment Variables

Create a `.env` file in the root:
```
GROQ_API_KEY=your_groq_api_key_here
```

Get a free Groq API key at: https://console.groq.com

---

## Dependencies

Install with:
```bash
pip install -r requirements.txt
```

Key packages: `fastapi`, `uvicorn`, `groq`, `chromadb`, `sentence-transformers`, `pdfplumber`, `python-dotenv`
