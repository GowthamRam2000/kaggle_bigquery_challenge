# Warehouse-Native Multimodal Copilot in BigQuery

## What
SQL-only pipeline using BigQuery Object Tables + ObjectRef, Gemini 2.5 Flash (`AI.GENERATE`, `AI.GENERATE_TABLE`), and embeddings + `VECTOR_SEARCH`.

## How to run
1) Create connection `US.cymbal_conn` in US.
2) Grant roles: BigQuery ObjectRef Reader to your user.
3) Run `bq_multimodal_pipeline.ipynb` (or `full_pipeline.sql`) against project `eloquent-marker-459300-k7` in US.

## Artifacts
- Notebook: link here
- SQL: `sql/full_pipeline.sql`
- Screenshots: `/assets`

## License
Code: CC BY 4.0. See LICENSE.
