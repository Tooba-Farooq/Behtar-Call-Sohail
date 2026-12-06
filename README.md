# QanoonSahib

An Explainable AI assistant for **Pakistani labour law**. Ask a workplace-rights question in plain English and get an answer grounded in the actual statute, with the law name and section number attached so you can verify it yourself.

Built as a Flutter mobile app on top of a Retrieval-Augmented Generation (RAG) backend.

> **Backend repo:** (https://github.com/Tooba-Farooq/Behtar-Call-Sohail/tree/Ayesha)

---

## Features

- **Plain-English Q&A** on Pakistani labour law (notice periods, overtime, leave, maternity, workplace safety, wages, termination, and more)
- **Citation trail (XAI):** every answer cites `[Law Name] · Section [N] — [Section Title]`
- **Confidence label:** High / Medium / Low trust signal per answer
- **Per-citation relevance bar** and a one-line "why relevant" explanation for each cited provision
- **Document upload:** upload a PDF of your employment document and ask questions against both it and the statutes
- **Camera capture:** photograph a printed contract or letter; text is extracted with Tesseract OCR
- **Out-of-scope handling:** declines non-labour-law questions (criminal, family, tax, civil) and refers you elsewhere when a law isn't in the corpus (e.g. EOBI)

---

## How It Works

```
Flutter app ──► /ask endpoint (FastAPI)
                   │
                   ├─ Embed query        BAAI/bge-small-en-v1.5
                   ├─ Retrieve           ChromaDB, cosine similarity, 12 chunks per collection
                   ├─ Rerank             cross-encoder/ms-marco-MiniLM-L-6-v2 → top 5
                   ├─ XAI layer          noise floor, confidence, relevance, why-relevant
                   └─ Generate           llama-3.3-70b-versatile via Groq API
```

### Corpus
- 136 labour laws and acts from the [Centre for Labour Research](https://clr.org.pk/pakistan-labour-laws/)
- 31 labour statutes from [Pakistan Code](https://pakistancode.gov.pk)
- 12 statutes from a [Kaggle dataset](https://www.kaggle.com/datasets/ayeshajadoon/pakistan-law-data)

### Pipeline details
- **Extraction:** pdfplumber → PyMuPDF fallback → Tesseract OCR fallback, plus gazette-artefact cleaning
- **Chunking:** section-aware splitting (800 chars, 100 overlap) with metadata: `law_name`, `section_number`, `section_title`, `source_type`
- **Retrieval:** two ChromaDB collections queried in parallel, merged before reranking
- **XAI signals (no extra API calls):**
  - Noise floor filter (rerank score < -3.0 dropped)
  - Sigmoid-mapped confidence label from the top rerank score
  - Min-max normalised relevance score per citation
  - LLM-generated "why relevant" line parsed from an `<xai>` block
- **Prompting:** answer in plain English, use only retrieved context, cite inline `[1]`, `[2]`, and state uncertainty if context is insufficient

---

## Evaluation

Tested on 30 labour law questions plus 10 out-of-scope questions.

| Metric | Result |
|---|---|
| Answer relevance | 30/30 (100%) |
| Citation fully correct | 15/27 (55.6%) |
| Citation partially correct | 9/27 (33.3%) |
| Citation incorrect | 2/27 (7.4%) |
| Out-of-scope refusal | 10/10 (100%) |
| High / Medium / Low confidence | 18 / 4 / 8 of 30 |

The citation denominator is 27 because the three EOBI questions correctly returned zero citations (law not in corpus).

---

## Known Limitations

- **Partial corpus coverage:** federal and provincial labour laws only partially covered; EOBI provisions missing
- **Fixed chunk size:** operative subsections can be split from their section heading, so the right subsection may miss the top 5
- **Residual citation errors:** a cited excerpt may not support the specific claim made
- **Overconfidence edge case:** confidence comes only from the top rerank score, so it can't catch the LLM citing wrongly from a relevant batch
- **Grounding transparency, not full interpretability:** the citation trail shows *where* an answer came from, not how the model reasoned internally (unlike SHAP/LIME-style attribution)

> This app provides general information, not legal advice. Always verify against the cited statute or consult a qualified lawyer.

---

## Tech Stack

| Layer | Tools |
|---|---|
| Mobile app | Flutter, camera API |
| Backend | FastAPI, Python |
| Vector DB | ChromaDB |
| Embeddings | BAAI/bge-small-en-v1.5 |
| Reranker | cross-encoder/ms-marco-MiniLM-L-6-v2 |
| LLM | llama-3.3-70b-versatile (Groq) |
| OCR / PDF | Tesseract, pdfplumber, PyMuPDF, pdf2image |

---

## Getting Started

### 1. Run the backend
Follow the setup instructions in the [backend repo](https://github.com/Tooba-Farooq/Behtar-Call-Sohail/tree/Ayesha).

### 2. Run the app
```bash
git clone <this-repo-url>
cd <repo-folder>
flutter pub get
flutter run
```
Point the app at your running backend's URL before launching.

---

## Future Work

- Expand the corpus (EOBI and remaining provincial laws)
- Smarter chunking so subsections stay attached to their parent section
- Chain-of-thought prompting to expose intermediate reasoning alongside citations
- Confidence scoring that also checks citation-to-claim support

---
