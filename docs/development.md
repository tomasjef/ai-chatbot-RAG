# Development

## Setup

Needs Ruby 3.3.13, Postgres with the pgvector extension, and an OpenAI API key.

```bash
export OPENAI_API_KEY=...       # seeding embeds the PDFs, so it needs the key
bin/setup                       # installs gems, creates and seeds the database, starts bin/dev
```

Seeding loads the five PDFs in `db/source_pdfs/halo`. A PDF is loaded again only if its file changed. Its document keeps the same id, so links to it keep working.

## Access

- **The chat is open to anyone.** Setting `DEMO_PASSWORD` locks it behind a password; the live demo leaves it unset.
- **The admin page `/admin` is behind `ADMIN_PASSWORD`.** It lets you upload and delete PDFs. Uploads cost OpenAI calls, and both change what every visitor sees. Locally the login defaults to `admin` / `halo-demo`; in production the page refuses to open until `ADMIN_PASSWORD` is set.
- **Rate limits:** chat questions are limited per IP (`ASK_RATE_LIMIT_MAX`, default 20 an hour), and the API has its own limit (`API_RATE_LIMIT_MAX`).

## The system prompt lives in the database

After changing it in `app/models/assistant.rb`, run `bin/rails db:seed` again. On Heroku, run it after the release finishes:

```bash
heroku run bin/rails db:seed
```

## JSON API

Set `HALO_API_TOKEN`, then:

```bash
curl -X POST http://localhost:3000/api/v1/answers \
  -H "Authorization: Bearer $HALO_API_TOKEN" -H "Content-Type: application/json" \
  -d '{"question": "What is the daily transfer limit?"}'
```

The response also returns the passages retrieved, token usage and timings, which the evals use. To try another answer model without a code change, set `ANSWER_MODEL`, and `ANSWER_REASONING_EFFORT` for reasoning models.

## Tests

```bash
bin/rails test
bin/rubocop
```

CI also runs Brakeman, bundler-audit and the evaluation smoke set.
