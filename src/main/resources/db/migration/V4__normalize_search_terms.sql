-- Keep literal substring matching (including % and _) and the database collation.
ALTER TABLE job_postings
    ADD COLUMN search_title text GENERATED ALWAYS AS (lower(title)) STORED,
    ADD COLUMN search_company text GENERATED ALWAYS AS (lower(company)) STORED;
