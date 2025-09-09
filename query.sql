
CREATE SCHEMA IF NOT EXISTS `eloquent-marker-459300-k7.cymbal_pets`
OPTIONS(location='US');
CREATE OR REPLACE EXTERNAL TABLE `eloquent-marker-459300-k7.cymbal_pets.product_images`
WITH CONNECTION `US.cymbal_conn`
OPTIONS(
  object_metadata = 'SIMPLE',
  uris = ['gs://cloud-samples-data/bigquery/tutorials/cymbal-pets/images/*.png'],
  max_staleness = INTERVAL 30 MINUTE,
  metadata_cache_mode = AUTOMATIC
);

CREATE OR REPLACE EXTERNAL TABLE `eloquent-marker-459300-k7.cymbal_pets.product_manuals`
WITH CONNECTION `US.cymbal_conn`
OPTIONS(
  object_metadata = 'SIMPLE',
  uris = ['gs://cloud-samples-data/bigquery/tutorials/cymbal-pets/documents/*.pdf']
);
LOAD DATA OVERWRITE `eloquent-marker-459300-k7.cymbal_pets.products`
FROM FILES (
  format = 'AVRO',
  uris = ['gs://cloud-samples-data/bigquery/tutorials/cymbal-pets/tables/products/products_*.avro']
);

CREATE OR REPLACE MODEL `eloquent-marker-459300-k7.cymbal_pets.gemini`
  REMOTE WITH CONNECTION `US.cymbal_conn`
  OPTIONS(endpoint = 'gemini-2.5-flash');
CREATE OR REPLACE MODEL `eloquent-marker-459300-k7.cymbal_pets.embedding_model`
  REMOTE WITH CONNECTION `US.cymbal_conn`
  OPTIONS(endpoint = 'multimodalembedding@001');
CREATE OR REPLACE MODEL `eloquent-marker-459300-k7.cymbal_pets.text_embed`
  REMOTE WITH CONNECTION `US.cymbal_conn`
  OPTIONS(endpoint = 'text-embedding-005');
CREATE OR REPLACE TABLE `eloquent-marker-459300-k7.cymbal_pets.products_mm_base` AS
SELECT p.* EXCEPT(uri), img.ref AS image
FROM `eloquent-marker-459300-k7.cymbal_pets.products` p
JOIN `eloquent-marker-459300-k7.cymbal_pets.product_images` img
ON img.uri = p.uri;
CREATE OR REPLACE TABLE `eloquent-marker-459300-k7.cymbal_pets.products_mm` AS
SELECT
  product_id, product_name, brand, category, subcategory, animal_type,
  search_keywords, price, description, inventory_level, supplier_id,
  average_rating, image,
  AI.GENERATE(
    CONCAT(
      'Describe the product image in one concise sentence. Image URL: ',
      JSON_VALUE(OBJ.GET_ACCESS_URL(image,'r'), '$.access_urls.read_url')
    ),
    connection_id => 'us.cymbal_conn',
    endpoint      => 'gemini-2.5-flash'
  ).result AS image_description
FROM `eloquent-marker-459300-k7.cymbal_pets.products_mm_base`;
CREATE OR REPLACE TABLE `eloquent-marker-459300-k7.cymbal_pets.image_embeddings` AS
SELECT uri, ml_generate_embedding_result AS embedding
FROM ML.GENERATE_EMBEDDING(
  MODEL `eloquent-marker-459300-k7.cymbal_pets.embedding_model`,
  TABLE `eloquent-marker-459300-k7.cymbal_pets.product_images`
);

WITH q AS (SELECT 'aquarium gravel vacuum' AS content),
qv AS (
  SELECT ml_generate_embedding_result AS embedding
  FROM ML.GENERATE_EMBEDDING(
    MODEL `eloquent-marker-459300-k7.cymbal_pets.embedding_model`, TABLE q)
)
SELECT
  vs.base.uri AS uri,
  vs.distance
FROM VECTOR_SEARCH(
  TABLE `eloquent-marker-459300-k7.cymbal_pets.image_embeddings`,
  'embedding',
  TABLE qv,
  top_k => 5,
  distance_type => 'COSINE'
) AS vs
ORDER BY vs.distance;
CREATE OR REPLACE TABLE `eloquent-marker-459300-k7.cymbal_pets.manuals_summary` AS
SELECT
  uri,
  AI.GENERATE(
    CONCAT(
      'Summarize this product PDF for support agents in ~5 bullets. ',
      'Extract any SKU or model numbers if present. PDF URL: ',
      JSON_VALUE(OBJ.GET_ACCESS_URL(ref,'r'), '$.access_urls.read_url')
    ),
    connection_id => 'us.cymbal_conn',
    endpoint      => 'gemini-2.5-flash'
  ).result AS summary
FROM `eloquent-marker-459300-k7.cymbal_pets.product_manuals`;
DROP TABLE IF EXISTS `eloquent-marker-459300-k7.cymbal_pets.manuals_embed`;

CREATE OR REPLACE TABLE `eloquent-marker-459300-k7.cymbal_pets.manuals_embed` AS
SELECT doc_uri, ml_generate_embedding_result AS embedding
FROM ML.GENERATE_EMBEDDING(
  MODEL `eloquent-marker-459300-k7.cymbal_pets.text_embed`,
  (SELECT summary AS content, uri AS doc_uri
   FROM `eloquent-marker-459300-k7.cymbal_pets.manuals_summary`)
);

WITH q AS (SELECT 'how to clean an aquarium filter' AS content),
qv AS (
  SELECT ml_generate_embedding_result AS embedding
  FROM ML.GENERATE_EMBEDDING(
    MODEL `eloquent-marker-459300-k7.cymbal_pets.text_embed`, TABLE q)
)
SELECT
  vs.base.doc_uri AS uri,
  vs.distance
FROM VECTOR_SEARCH(
  TABLE `eloquent-marker-459300-k7.cymbal_pets.manuals_embed`,
  'embedding',
  TABLE qv,
  top_k => 5,
  distance_type => 'COSINE'
) AS vs
ORDER BY vs.distance;
WITH params AS (
  SELECT 'Steps to use the gravel vacuum safely?' AS question
),
q AS (SELECT question AS content FROM params),
qv AS (
  SELECT ml_generate_embedding_result AS embedding
  FROM ML.GENERATE_EMBEDDING(
    MODEL `eloquent-marker-459300-k7.cymbal_pets.text_embed`, TABLE q)
),
hits AS (
  SELECT vs.base.doc_uri AS uri, vs.distance
  FROM VECTOR_SEARCH(
    TABLE `eloquent-marker-459300-k7.cymbal_pets.manuals_embed`,
    'embedding', TABLE qv,
    top_k => 5, distance_type => 'COSINE'
  ) AS vs
),
ctx AS (
  SELECT STRING_AGG(ms.summary, '\n\n') AS context, ARRAY_AGG(ms.uri) AS sources
  FROM hits h JOIN `eloquent-marker-459300-k7.cymbal_pets.manuals_summary` ms
  ON ms.uri = h.uri
)
SELECT
  AI.GENERATE(
    CONCAT(
      'Answer concisely using only the context. If missing, say you do not know.',
      '\n\nContext:\n', context,
      '\n\nQuestion:\n', (SELECT question FROM params)
    ),
    connection_id => 'us.cymbal_conn',
    endpoint      => 'gemini-2.5-flash'
  ).result AS answer,
  sources
FROM ctx;

WITH params AS (
  SELECT 'What are the key safety warnings in the CritterCuisine 5000 manual?' AS question
),
q AS (SELECT question AS content FROM params),
qv AS (
  SELECT ml_generate_embedding_result AS embedding
  FROM ML.GENERATE_EMBEDDING(
    MODEL `eloquent-marker-459300-k7.cymbal_pets.text_embed`, TABLE q)
),
hits AS (
  SELECT vs.base.doc_uri AS uri, vs.distance
  FROM VECTOR_SEARCH(
    TABLE `eloquent-marker-459300-k7.cymbal_pets.manuals_embed`,
    'embedding', TABLE qv,
    top_k => 10, distance_type => 'COSINE'
  ) AS vs
),
ctx AS (
  SELECT STRING_AGG(ms.summary, '\n\n') AS context, ARRAY_AGG(ms.uri) AS sources
  FROM hits h JOIN `eloquent-marker-459300-k7.cymbal_pets.manuals_summary` ms
  ON ms.uri = h.uri
)
SELECT
  AI.GENERATE(
    CONCAT(
      'Answer concisely using only the context.',
      '\n\nContext:\n', context,
      '\n\nQuestion:\n', (SELECT question FROM params)
    ),
    connection_id => 'us.cymbal_conn',
    endpoint      => 'gemini-2.5-flash'
  ).result AS answer,
  sources
FROM ctx;
