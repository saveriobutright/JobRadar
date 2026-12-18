BEGIN;
DO $$ BEGIN
    IF current_database() <> 'jobradar_bench' OR EXISTS (SELECT FROM job_postings)
    THEN RAISE EXCEPTION 'Use a fresh jobradar_bench database'; END IF;
END $$;
INSERT INTO job_postings(source, source_id, title, company, location, remote,
                         source_url, posted_at, description, tags, job_types)
SELECT 'bench', i::text, CASE WHEN i%4=0 THEN 'Java Engineer' ELSE 'Analyst' END,
       'Firm'||(i%100), 'Rende', i%2=0, 'https://example.invalid/'||i,
       to_timestamp(1700000000+i), 'Description 4', ARRAY['SQL'], ARRAY['Full-time']
FROM generate_series(0,99999) i;
COMMIT;
ANALYZE job_postings;
