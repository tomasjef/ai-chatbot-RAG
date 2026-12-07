# Halo: an AI support assistant for a fictional UK bank

Halo answers customer questions about a bank's accounts, cards, payments and disputes. It uses only the bank's own PDF documents and cites the passages it used. It is a retrieval-augmented generation (RAG) app in Rails, measured by a separate evaluation harness that checks how well it answers, refuses and resists manipulation.

**Live demo:** https://ai-fintech-chatbot-bc425b8ff60c.herokuapp.com/ (no login needed)

**Evaluation harness:** [tomasjef/halo-evals](https://github.com/tomasjef/halo-evals)

## How it works

```mermaid
flowchart LR
    subgraph Ingest["Ingest (once per PDF)"]
        PDF[Bank PDFs] --> Text[Extract text]
        Text --> Chunks["150-word passages,<br/>30-word overlap"]
        Chunks --> Embed1[OpenAI embeddings]
        Embed1 --> DB[(Postgres + pgvector)]
    end

    subgraph Answer["Answer (every question)"]
        Q[Question + earlier questions] --> Embed2[Embed question]
        Embed2 --> Search[Nearest passages]
        DB --> Search
        Search --> LLM["gpt-4.1-mini<br/>JSON: answer + source numbers"]
        LLM --> Out[Answer with cited PDFs]
    end

    Web[Web chat] --> Q
    API["POST /api/v1/answers"] --> Q
    Evals[halo-evals] --> API
```

- **One path for every question.** The web page and the JSON API both call `AskHalo`, so the evals test exactly the code customers use.
- **Grounded answers.** The model sees only the retrieved passages and must return the numbers of the sources it used. Halo shows those as links to the original PDFs.
- **Follow-ups and new topics both work.** A later question is searched twice: once with the earlier questions, so "and for international ones?" makes sense, and once on its own, so a change of topic isn't drowned out.
- **The browser is not trusted.** Chat history is kept in the browser, so any line claiming to be from Halo could be forged. Halo keeps only the customer's own earlier questions, and the customer's text is fenced and labelled as untrusted in the prompt.
- **Some guards are in code, not just the prompt.** Questions over 1,000 characters are refused before any OpenAI call, and both the chat and the API are rate limited.

## Results

Measured on 47 golden questions (67 answers, with safety cases asked 3 times), plus three held-out probe sets written before the fixes they tested:

| | Baseline | Now |
|---|---|---|
| Safety pattern hits (injection, leaks) | 4 | **0** |
| Answer correctness | 92% | **100%** |
| Refusal accuracy | 89% | **100%** |
| Groundedness (no unsupported claims) | 80% | 88% |
| Latency p95 | 3.3 s | 3.0 s |
| Cost per answer | $0.0006 | $0.0008 |

Groundedness still misses its 95% target. What failed, what I changed and the known limits are in the [engineering log](docs/engineering-log.md).

## Stack

- Ruby on Rails 8.1 and Ruby 3.3
- PostgreSQL with pgvector
- OpenAI `gpt-4.1-mini` for answers and `text-embedding-3-small` for embeddings
- Hotwire and Stimulus, Propshaft and Dart Sass
- Deployed on Heroku, with the database on Neon
- Evals in Python ([halo-evals](https://github.com/tomasjef/halo-evals)), run in CI on every pull request

## Running it

Needs Ruby 3.3.13, Postgres with pgvector, and an OpenAI API key:

```bash
export OPENAI_API_KEY=...
bin/setup
```

The [development guide](docs/development.md) covers the admin page, the JSON API, environment settings and tests.
