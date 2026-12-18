# Local HTTP comparison

Run `bash benchmarks/compare.sh` from a clean full clone (Bash, Git, tar, JDK 17, Maven 3.9+, Docker, curl, Python 3.10+ and free port 18480). The script builds both versions, starts a temporary PostgreSQL 15.12 container and applies Flyway migrations. It compares f6f768801ebfe96331db43c09e8b71309435eda3 against the current checkout sequentially on the same synthetic rows. It stops the container on exit and leaves CSV samples and server logs in the printed temporary directory.

The first page contains 20 of 100,000 postings. The literal Java substring matches 25,000. Generated lowercase columns preserve literal % and _ semantics but add storage and write costs. V4 rewrites the table and requires an exclusive lock. This is still a scan for an arbitrary substring.

Each scenario uses one HTTP client on localhost, 20 warmups and 300 timed responses including body transfer. CSV columns are request and milliseconds without a header. P95 is sorted sample 285. Compare multiple runs on idle hardware. These are not production throughput estimates.
