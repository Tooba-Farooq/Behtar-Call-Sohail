import chromadb
from sentence_transformers import SentenceTransformer

CHROMA_PATH     = "data/chroma_db"
COLLECTION_NAME = "qanoon_labour"
EMBED_MODEL     = "BAAI/bge-small-en-v1.5"

model      = SentenceTransformer(EMBED_MODEL)
client     = chromadb.PersistentClient(path=CHROMA_PATH)
collection = client.get_collection(COLLECTION_NAME)

print(f"Collection has {collection.count()} chunks\n")

TEST_QUERIES = [
    "Can my employer fire me without notice?",
    "What is the legal minimum wage in Pakistan?",
    "Am I entitled to maternity leave?",
    "What are overtime rules for factory workers?",
    "Can children be employed in factories?",
    "What compensation do I get for workplace injury?",
    "How many annual leave days am I entitled to?",
    "What is the notice period for termination?",
    "Can my employer deduct from my wages?",
    "What are the rules for working hours in shops?",
]

def retrieve(query: str, n: int = 3) -> list[dict]:
    embedding = model.encode(query).tolist()
    results   = collection.query(
        query_embeddings = [embedding],
        n_results        = n,
        include          = ["documents", "metadatas", "distances"],
    )
    hits = []
    for doc, meta, dist in zip(
        results["documents"][0],
        results["metadatas"][0],
        results["distances"][0],
    ):
        hits.append({"text": doc, "meta": meta, "score": round(1 - dist, 3)})
    return hits

print("=" * 60)
for query in TEST_QUERIES:
    print(f"\nQ: {query}")
    hits = retrieve(query)
    for i, h in enumerate(hits, 1):
        law  = h["meta"]["law_name"][:50]
        sec  = h["meta"]["section_number"]
        scr  = h["score"]
        snip = h["text"][:120].replace('\n', ' ')
        print(f"  [{i}] {scr:.3f} | {law} § {sec}")
        print(f"       {snip}...")
    print("-" * 60)