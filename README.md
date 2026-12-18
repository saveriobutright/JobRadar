# JobRadar

JobRadar collects data engineering and AI job listings, ranks them against your profile, and shows which role, skills, and preferences contributed to each score.

[![CI](https://github.com/saveriobutright/JobRadar/actions/workflows/ci.yml/badge.svg)](https://github.com/saveriobutright/JobRadar/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/saveriobutright/JobRadar?sort=semver)](https://github.com/saveriobutright/JobRadar/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

![JobRadar dashboard showing job listings, search filters, and relevance scores](docs/images/dashboard.png)

## Quick Start

With Docker running, start the published JobRadar image and PostgreSQL from this repository:

```bash
git clone https://github.com/saveriobutright/JobRadar.git
cd JobRadar
docker compose -p jobradar-demo -f compose.yml -f compose.release.yml up -d --wait
```

Import the first page of live listings. On PowerShell:

```powershell
Invoke-RestMethod -Method Post -Uri 'http://localhost:8080/api/ingestions/jobs?page=1'
```

On macOS or Linux:

```bash
curl --fail -X POST 'http://localhost:8080/api/ingestions/jobs?page=1'
```

Open the [dashboard](http://localhost:8080) or browse the [jobs API](http://localhost:8080/api/jobs). To stop the demo and retain the imported listings:

```bash
docker compose -p jobradar-demo -f compose.yml -f compose.release.yml down
```

## Why a listing ranks higher

For example, a remote, full-time **Data Engineer** listing that mentions **SQL, Python, and PostgreSQL** scores **71/100** with the default profile. It earns 45 points for the role, 11 for matching 3 of 11 configured skills, 10 for the job type, and 5 for remote work. The dashboard and API expose the signals behind each score. See [the scoring rules](#relevance-scoring).

## Features

- Imports listings from Arbeitnow and normalizes them behind a replaceable provider interface.
- Uses atomic PostgreSQL upserts to deduplicate listings and preserve when they were first seen.
- Supports manual and scheduled ingestion, with configurable scoring and deterministic pagination.
- Runs persistence tests against PostgreSQL via Testcontainers and smoke-tests the Docker stack in CI.

## Architecture

```mermaid
flowchart LR
    A[Arbeitnow API] --> B[ArbeitnowClient]
    B --> C[ArbeitnowJobMapper]
    C --> D[JobPosting]

    E[JobSearchService] --> B
    F["POST /api/ingestions/jobs"] --> G[JobIngestionController]
    H[JobIngestionScheduler] --> I[JobIngestionService]
    G --> I
    I --> E

    D --> J[JobRelevanceScorer]
    K[Configurable scoring profile] --> J
    J --> L[ScoredJobPosting]
    L --> M[JobPostingStore]

    N["GET /api/jobs"] --> O[JobController]
    O --> P[StoredJobSearchService]
    P --> M
    M --> Q[(PostgreSQL)]

    R[Browser] --> S["GET /"]
    S --> T[DashboardController]
    T --> U[Thymeleaf dashboard]
    U -->|JavaScript search requests| N
```

Provider-specific DTOs remain inside their integration package. The rest of the application works with the normalized `JobPosting` model and the common `JobSource` contract.

`ArbeitnowJobMapper` converts provider HTML into plain text and normalizes tags and job types before the data enters the application pipeline.

Manual requests and the opt-in scheduler both delegate to `JobIngestionService`. Each normalized job is evaluated by `JobRelevanceScorer` against the configured profile before `JobPostingStore` persists the listing and its score atomically.

`StoredJobSearchService` performs consistent read-only searches over PostgreSQL. `JobPostingStore` owns database-specific SQL, deterministic ordering, array conversion, filtering, and pagination. Flyway keeps the schema reproducible and versioned.

`DashboardController` serves the Thymeleaf page at the application root. The dashboard uses lightweight browser JavaScript to query the existing search API, render result cards, preserve filter state in the URL, and link each opportunity to its original provider page.

The multi-stage `Dockerfile` builds the Spring Boot artifact separately from the lightweight Java 17 runtime image. Docker Compose connects the non-root application container to PostgreSQL, waits for database readiness, and exposes health checks for both services.

## Local development

Use Docker Compose to build the current source alongside PostgreSQL:

```bash
docker compose up --build -d --wait
```

Java 17 is required when running directly from source. The repository includes the Maven Wrapper. Live ingestion requires internet access.

### Configure the stack

The repository provides `.env.example` with every supported Compose setting. To create local overrides on Windows:

```powershell
Copy-Item .env.example .env
```

On macOS or Linux:

```bash
cp .env.example .env
```

The local `.env` file is ignored by Git. Default database credentials are intended only for local development.

### Run the application from source

Start only PostgreSQL:

```bash
docker compose up -d postgres
```

Run the application on Windows:

```powershell
.\mvnw.cmd spring-boot:run
```

Run the application on macOS or Linux:

```bash
./mvnw spring-boot:run
```

The source-based application connects to PostgreSQL on `localhost:5432` by default. The datasource can be overridden through `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`, and `SPRING_DATASOURCE_PASSWORD`.

Stop the application with `Ctrl+C`. Stop PostgreSQL while preserving its data with:

```bash
docker compose stop postgres
```

## Web Dashboard

The application includes a responsive dashboard served directly by Spring Boot:

```text
http://localhost:8080
```

The dashboard provides:

- keyword and location filtering;
- remote and onsite work-model filtering;
- newest-first and relevance-first sorting;
- relevance scores with matched signals;
- result summaries and one-based pagination;
- URL-based search state that can be bookmarked or shared;
- direct links to the original provider listings;
- responsive layouts for desktop and mobile screens.

The dashboard reads persisted PostgreSQL records through the same `/api/jobs` endpoint documented below.

## API

### Search stored jobs

```http
GET /api/jobs
```

This endpoint searches jobs already persisted in PostgreSQL.

Supported query parameters:

| Parameter  |  Default | Description                                             |
|------------|---------:|---------------------------------------------------------|
| `page`     |      `1` | One-based page number                                   |
| `size`     |     `20` | Results per page, from 1 to 100                         |
| `query`    |        — | Case-insensitive text contained in the title or company |
| `location` |        — | Case-insensitive text contained in the location         |
| `remote`   |        — | `true` for remote jobs or `false` for onsite jobs       |
| `sort`     | `newest` | `newest` or `relevance`                                 |

Example:

```http
GET /api/jobs?page=1&size=5&query=data&sort=relevance
```

Example with PowerShell:

```powershell
Invoke-RestMethod `
    -Uri 'http://localhost:8080/api/jobs?page=1&size=5&query=data&sort=relevance'
```

Example with curl:

```bash
curl "http://localhost:8080/api/jobs?page=1&size=5&query=data&sort=relevance"
```

Example response:

```json
{
  "items": [
    {
      "id": 42,
      "source": "Arbeitnow",
      "sourceId": "data-engineer-example",
      "title": "Senior Data Engineer",
      "company": "Example Company",
      "description": "Build streaming platforms with Java and SQL.",
      "tags": [
        "Kafka",
        "Data"
      ],
      "jobTypes": [
        "Full-time"
      ],
      "location": "Berlin",
      "remote": true,
      "sourceUrl": "https://www.arbeitnow.com/jobs/data-engineer-example",
      "postedAt": "2026-09-20T08:00:00Z",
      "firstSeenAt": "2026-09-21T09:00:00Z",
      "lastSeenAt": "2026-09-23T09:00:00Z",
      "relevance": {
        "score": 90,
        "rolePoints": 45,
        "skillPoints": 30,
        "jobTypePoints": 10,
        "remotePoints": 5,
        "matchedRoles": [
          "data engineer"
        ],
        "matchedSkills": [
          "java",
          "sql",
          "kafka"
        ],
        "matchedJobTypes": [
          "full-time"
        ]
      },
      "scoredAt": "2026-09-23T09:00:00Z"
    }
  ],
  "page": 1,
  "size": 5,
  "totalItems": 26,
  "totalPages": 6
}
```

`sort=newest` orders results by `postedAt` from newest to oldest. `sort=relevance` orders results by descending relevance score. Both modes use stable database tie-breakers for deterministic pagination.

The database must contain ingested jobs before this endpoint can return results. Use the ingestion endpoint below to populate or refresh it.

Invalid pagination or sort values return an HTTP 400 Problem Detail response:

```json
{
  "detail": "page must be at least 1",
  "instance": "/api/jobs",
  "status": 400,
  "title": "Invalid request"
}
```

### Ingest jobs

```http
POST /api/ingestions/jobs
```

The optional `page` parameter selects the provider page to retrieve and persist:

```http
POST /api/ingestions/jobs?page=1
```

Example with PowerShell:

```powershell
Invoke-RestMethod `
    -Method Post `
    -Uri 'http://localhost:8080/api/ingestions/jobs?page=1'
```

Example with curl:

```bash
curl -X POST "http://localhost:8080/api/ingestions/jobs?page=1"
```

Example response:

```json
{
  "page": 1,
  "processedJobs": 250
}
```

`processedJobs` includes both newly inserted listings and existing listings updated during the ingestion.

Repeated ingestion of the same provider page does not create duplicates. Existing records retain their original `first_seen_at` value and receive an updated `last_seen_at` value.

## Relevance Scoring

Every normalized job is scored during ingestion before it is persisted. The algorithm is deterministic, requires no external AI service, and exposes the signals that produced the result.

| Component         | Maximum points | Rule                                                                           |
|-------------------|---------------:|--------------------------------------------------------------------------------|
| Target role       |             45 | At least one configured role appears in the job title                          |
| Skills            |             40 | Proportional to the configured skills found in the title, description, or tags |
| Job type          |             10 | At least one preferred job type matches                                        |
| Remote preference |              5 | The profile prefers remote work and the job is remote                          |

The final score is the sum of the four components and is always between 0 and 100.

Keyword matching is case-insensitive and uses token boundaries. For example, the skill `ai` does not accidentally match a word such as `maintain`.

The default profile targets data engineering and AI roles:

| Property                               | Environment variable                   | Default                                                                                                                 |
|----------------------------------------|----------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| `jobradar.scoring.target-roles`        | `JOBRADAR_SCORING_TARGET_ROLES`        | `Data Engineer, Analytics Engineer, Machine Learning Engineer, AI Engineer`                                             |
| `jobradar.scoring.skills`              | `JOBRADAR_SCORING_SKILLS`              | `SQL, Python, Java, Spring Boot, PostgreSQL, Docker, Apache Kafka, Apache Spark, Apache Airflow, AWS, Machine Learning` |
| `jobradar.scoring.preferred-job-types` | `JOBRADAR_SCORING_PREFERRED_JOB_TYPES` | `Full-time`                                                                                                             |
| `jobradar.scoring.remote-preferred`    | `JOBRADAR_SCORING_REMOTE_PREFERRED`    | `true`                                                                                                                  |

Comma-separated environment variables can override the list properties without changing the repository.

Example on Windows PowerShell:

```powershell
$env:JOBRADAR_SCORING_TARGET_ROLES='Data Engineer,AI Engineer'
$env:JOBRADAR_SCORING_SKILLS='SQL,Python,Java,Kafka'
.\mvnw.cmd spring-boot:run
```

Example on macOS or Linux:

```bash
JOBRADAR_SCORING_TARGET_ROLES='Data Engineer,AI Engineer' \
JOBRADAR_SCORING_SKILLS='SQL,Python,Java,Kafka' \
    ./mvnw spring-boot:run
```

Scores are persisted snapshots of the profile used during ingestion. After changing the profile, ingest the relevant provider pages again to refresh their scores.

## Scheduled Ingestion

Automatic ingestion is disabled by default. This prevents a freshly cloned application from sending unexpected requests to the public provider API.

The scheduler uses the same transactional ingestion service as the manual endpoint. It waits for each run to finish before starting the fixed-delay timer, preventing overlapping executions within one application instance.

| Property                                    | Environment variable                        | Default | Description                                       |
|---------------------------------------------|---------------------------------------------|---------|---------------------------------------------------|
| `jobradar.ingestion.schedule.enabled`       | `JOBRADAR_INGESTION_SCHEDULE_ENABLED`       | `false` | Enables automatic ingestion                       |
| `jobradar.ingestion.schedule.page`          | `JOBRADAR_INGESTION_SCHEDULE_PAGE`          | `1`     | Provider page ingested on each run                |
| `jobradar.ingestion.schedule.fixed-delay`   | `JOBRADAR_INGESTION_SCHEDULE_FIXED_DELAY`   | `PT1H`  | Delay measured after the previous run completes   |
| `jobradar.ingestion.schedule.initial-delay` | `JOBRADAR_INGESTION_SCHEDULE_INITIAL_DELAY` | `PT30S` | Delay before the first run after application boot |

Durations use the ISO 8601 format. For example, `PT30S` means 30 seconds and `PT1H` means one hour.

Enable the scheduler on Windows PowerShell:

```powershell
$env:JOBRADAR_INGESTION_SCHEDULE_ENABLED='true'
.\mvnw.cmd spring-boot:run
```

Enable it on macOS or Linux:

```bash
JOBRADAR_SCORING_TARGET_ROLES='Data Engineer,AI Engineer' \
JOBRADAR_SCORING_SKILLS='SQL,Python,Java,Kafka' \
    ./mvnw spring-boot:run
```

Each successful run logs the configured page and the number of processed jobs. Existing listings are updated through the same atomic upsert used by manual ingestion.

Each application instance owns its scheduler. Deployments with multiple replicas should coordinate ingestion externally or add distributed locking to ensure that only one replica contacts the provider.

## Persistence Design

PostgreSQL identifies a listing through the combination of:

```text
source + source_id
```

The database enforces this identity with a composite unique constraint. JobRadar uses PostgreSQL `INSERT ... ON CONFLICT ... DO UPDATE` to insert new listings or refresh existing ones atomically.

Normalized descriptions are stored as plain text. Provider tags, job types, and matched scoring signals use PostgreSQL `TEXT[]` columns.

The database stores both the total relevance score and its individual components. Check constraints guarantee a range from 0 to 100 and require the total to equal the sum of its components. A descending relevance index supports efficient ranked searches.

A complete provider page is persisted inside one transaction. If any listing cannot be stored, the entire page is rolled back.

Flyway applies the schema from:

```text
src/main/resources/db/migration
```

## Run the Tests

[Reproduce the HTTP benchmark](benchmarks/README.md) with an isolated PostgreSQL database.

Docker must be running because the persistence tests start an isolated PostgreSQL container.

On Windows:

```powershell
.\mvnw.cmd test
```

On macOS or Linux:

```bash
./mvnw test
```

The test suite covers:

- provider JSON deserialization;
- HTML description and metadata normalization;
- source-neutral job mapping;
- mocked HTTP communication;
- aggregation across multiple sources;
- deterministic relevance scoring and keyword boundaries;
- configurable profile binding;
- ingestion scoring and persistence orchestration;
- scheduled ingestion delegation, conditional activation, and configuration validation;
- PostgreSQL upsert and deduplication;
- transactional rollback;
- enriched content and explainable score persistence;
- newest-first and relevance-first ordering;
- stored filtering, pagination, and row mapping;
- pagination metadata calculation;
- REST success and Problem Detail error responses;
- dashboard route resolution;
- Flyway migrations and Spring application context startup.

The tests do not modify the PostgreSQL database created by `compose.yml`. Testcontainers provides a separate disposable database on a random port.

After Maven verification succeeds, GitHub Actions also validates the Compose configuration, builds the application image, starts the complete stack, waits for both health checks, and performs an HTTP smoke test against the dashboard. Container logs are printed automatically if this job fails.

## Project Structure

```text
.
├── .dockerignore
├── .env.example
├── .github/workflows
│   ├── ci.yml
│   └── publish-container.yml
├── CHANGELOG.md
├── Dockerfile
├── compose.yml
├── pom.xml
└── src
    ├── main
    │   ├── java/io/github/saveriobutright/jobradar
    │   │   ├── api
    │   │   │   └── ApiExceptionHandler.java
    │   │   ├── dashboard
    │   │   │   └── DashboardController.java
    │   │   ├── jobs
    │   │   │   ├── persistence
    │   │   │   │   └── JobPostingStore.java
    │   │   │   ├── scheduling
    │   │   │   │   ├── JobIngestionScheduleProperties.java
    │   │   │   │   ├── JobIngestionScheduler.java
    │   │   │   │   └── JobSchedulingConfiguration.java
    │   │   │   ├── scoring
    │   │   │   │   ├── JobRelevanceProfile.java
    │   │   │   │   ├── JobRelevanceScore.java
    │   │   │   │   ├── JobRelevanceScorer.java
    │   │   │   │   ├── JobScoringConfiguration.java
    │   │   │   │   ├── JobScoringProperties.java
    │   │   │   │   └── ScoredJobPosting.java
    │   │   │   ├── InvalidSearchCriteriaException.java
    │   │   │   ├── JobController.java
    │   │   │   ├── JobIngestionController.java
    │   │   │   ├── JobIngestionResult.java
    │   │   │   ├── JobIngestionService.java
    │   │   │   ├── JobPosting.java
    │   │   │   ├── JobSearchCriteria.java
    │   │   │   ├── JobSearchResult.java
    │   │   │   ├── JobSearchService.java
    │   │   │   ├── JobSort.java
    │   │   │   ├── StoredJobPosting.java
    │   │   │   └── StoredJobSearchService.java
    │   │   ├── sources
    │   │   │   ├── arbeitnow
    │   │   │   │   ├── ArbeitnowClient.java
    │   │   │   │   ├── ArbeitnowJob.java
    │   │   │   │   ├── ArbeitnowJobMapper.java
    │   │   │   │   └── ArbeitnowPage.java
    │   │   │   └── JobSource.java
    │   │   └── JobRadarApplication.java
    │   └── resources
    │       ├── db/migration
    │       │   ├── V1__create_job_postings.sql
    │       │   ├── V2__add_job_content.sql
    │       │   └── V3__add_job_relevance.sql
    │       ├── static
    │       │   ├── css
    │       │   │   └── dashboard.css
    │       │   └── js
    │       │       └── dashboard.js
    │       ├── templates
    │       │   └── dashboard.html
    │       └── application.properties
    └── test
        └── java/io/github/saveriobutright/jobradar
            └── TestcontainersConfiguration.java
```

## Data Source and Attribution

Job listings are currently provided by [Arbeitnow](https://www.arbeitnow.com/). JobRadar preserves the original listing URL so users can open the source posting directly.

Please use the public API responsibly and review the provider's terms before operating JobRadar at scale.

## Roadmap

- [x] Spring Boot REST API
- [x] Arbeitnow integration
- [x] Source-neutral job model
- [x] Continuous integration with GitHub Actions
- [x] Persistent PostgreSQL storage
- [x] Atomic deduplication and transactional ingestion
- [x] Manual ingestion endpoint
- [x] PostgreSQL integration tests with Testcontainers
- [x] Docker Compose development environment
- [x] Configurable scheduled ingestion pipeline
- [x] Persistent search, filtering, and pagination
- [x] Explainable relevance scoring for data engineering and AI roles
- [x] Responsive web dashboard
- [x] Multi-stage application container and full Compose stack

## Releases

The current stable release is `v0.1.1`.

The published [container image](https://github.com/saveriobutright/JobRadar/pkgs/container/jobradar) is available for Linux on AMD64 and ARM64.

Version history and notable changes are documented in [CHANGELOG.md](CHANGELOG.md). Published versions and downloadable source archives are available through [GitHub Releases](https://github.com/saveriobutright/JobRadar/releases).

## License

JobRadar is available under the [MIT License](LICENSE).

## Author

**Saverio Polito**

- [GitHub](https://github.com/saveriobutright)
- [LinkedIn](https://www.linkedin.com/in/saverio-polito-a407a53ba)
