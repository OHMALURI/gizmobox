# gizmobox
End-to-end Azure Databricks Data Engineering | PySpark | Delta Lake | Unity Catalog | Medallion Architecture | ETL Pipelines


I built this project to design and implement a complete, production-style **data lakehouse on Databricks** for **GizmoBox**, a fictional e-commerce business. Rather than following isolated tutorials, I wanted a single, coherent project where I could carry a realistic dataset (customers, addresses, memberships, orders, payments, refunds) all the way from raw cloud storage to governed, secure, business-ready tables — using the medallion architecture, Unity Catalog, Spark, Delta Lake, and orchestration, and documenting every step along the way.

Everything in this repo is my own implementation: the environment setup, the ingestion and transformation code (in both SQL and PySpark), the streaming pipelines, the Delta table management, the multi-task job, the declarative pipeline for a second dataset (CircuitBox), and the security layer. The `README.md` you're reading is my write-up of what I built and what I learned.

---

## 🎯 Why I Built This

My goal was to get hands-on experience with the entire Databricks Lakehouse Platform, not just fragments of it. Concretely, I set out to:

* Stand up a **governed lakehouse** with Unity Catalog — catalogs, schemas, volumes, external locations, and storage credentials — on top of Azure Data Lake Storage Gen2
* Ingest a variety of real-world source formats (JSON, nested JSON, CSV, images, JDBC) into a **bronze layer**
* Clean, validate, and normalize that data into a **silver layer**, then build business aggregates in **gold**
* Handle both **batch and streaming** ingestion, including schema evolution
* Understand **Delta Lake internals** — the transaction log, time travel, MERGE, OPTIMIZE/ZORDER, VACUUM — at a mechanical level, not just the API level
* Orchestrate everything with **multi-task Databricks Jobs** and a **declarative pipeline**
* Finish with **federation** and **fine-grained data security** (row filters, column masks, ABAC)

---

## 📐 The Architecture I Designed

I implemented a **medallion architecture** (Bronze → Silver → Gold) on Databricks, governed end-to-end by Unity Catalog:

```
Azure Data Lake Storage Gen2 (deacourseextdl)
│
├── container: gizmobox    → landing/operational_data/{customers, addresses, memberships, orders, payments, refunds}
├── container: circuitbox   → landing/, lakehouse/
└── container: demo        → landing/companies
        │
        ▼  (External Locations + Storage Credential: dea_course_ext_sc)
Unity Catalog
├── catalog: gizmobox    → schemas: landing, bronze, silver, gold
├── catalog: circuitbox  → schemas: landing, lakehouse
└── catalog: demo       → schemas: bronze, silver, gold
```

How I layered the data:

* **Landing** — raw files exactly as delivered by source systems. I mounted these into the workspace via external volumes so the lakehouse reads them without copying.
* **Bronze** — I ingested raw data with provenance columns I added myself (`input_file_path`, `ingestion_timestamp`) so every row is traceable back to its source file.
* **Silver** — I applied my cleaning, validation, and normalization rules: parsing JSON strings with `from_json`, exploding the orders `items` array, standardizing dates/types, joining customers to addresses, and enforcing data-quality expectations.
* **Gold** — I built the business-level aggregates: a monthly order summary and a customer order summary.

### Source formats I ingested

| Source | How I ingested it |
| --- | --- |
| Customers | JSON via `read_files`, Structured Streaming, and Auto Loader |
| Orders | Complex/nested JSON ingested as text, then parsed with `from_json` and exploded |
| Addresses | CSV via the `read_files` table function and external tables |
| Payments | CSV via external tables and `read_files` |
| Refunds | JDBC extract from a relational database |
| Memberships | Images (binary files) |

Using images and JDBC alongside plain CSV/JSON was deliberate — I wanted to handle the awkward sources, not just the easy ones.

---

## 🗂️ Repo Structure

One folder per phase of the project:

```text
├── 01-platform-foundations/   # Notebooks, dbutils, Git folders
├── 02-unity-catalog/         # Metastore, external locations, storage access
├── 03-batch-etl-spark/       # Batch ETL in SQL + PySpark (the core implementation)
├── 04-streaming-ingestion/   # Structured Streaming & Auto Loader
├── 05-delta-lake/            # Time travel, MERGE, OPTIMIZE, VACUUM
├── 06-jobs-orchestration/    # Multi-task bronze/silver/gold job
├── 07-declarative-pipelines/ # CircuitBox lakehouse pipeline
├── 08-databricks-sql/        # Planned — not yet implemented
├── 09-federation/            # Query federation
└── 10-data-security/         # Dynamic views, row filters/masks, ABAC
```

---

## 📚 What I Built, Phase by Phase

### Phase 1 — Platform Foundations
Before touching data, I got fluent with the workspace itself:

* Notebook mechanics — cell types, languages, execution context, and **magic commands** (`%sql`, `%python`, `%fs`, `%sh`, `%md`, `%run`, `%pip`)
* **Environment variables and functions** — how to parameterize notebook behavior
* **Databricks Utilities** (`dbutils`) — filesystem ops, widgets, secrets, and notebook utilities
* **Debugging** notebooks — inspecting errors and tracing failures
* **Git folders** — cloning a repo into the workspace and the commit/pull workflow, which is how I'd source-control this project

### Phase 2 — Governance with Unity Catalog
I set up the governance backbone for the whole project:

* Verified the workspace's **metastore** attachment (`current_metastore()`)
* Created a **storage credential** and **external locations** mapping UC onto the ADLS containers (`abfss://gizmobox@deacourseextdl...`), so all subsequent storage access flows through Unity Catalog instead of ad-hoc keys or mounts

### Phase 3 — Batch ETL with Apache Spark
This is the heart of the project. I implemented every step twice — once in Spark SQL and once in PySpark — so I could compare the two approaches on the same problem.

**Environment setup**
* Created the `gizmobox` catalog with managed locations, the landing/bronze/silver/gold schemas, and the external `operational_data` volume

**Extraction (Landing → Bronze)** — six sources, six different techniques:
* Customers (JSON), orders (complex JSON as text), memberships (images), addresses (CSV via `read_files`), payments (CSV via external tables), refunds (JDBC)

**Profiling**
* Before transforming anything, I profiled the data — schemas, nulls, distributions, `DESCRIBE`, summary stats — so my transformation rules were grounded in what the data actually looked like

**Transformation (Bronze → Silver)**
* Cleaned customers, payments, refunds, memberships, and addresses
* Parsed the orders JSON strings with `from_json` and **exploded the items array** into one row per order item
* Joined customers to addresses

**Gold aggregation**
* Built the monthly order summary — bronze → silver → gold in one flow

**Advanced techniques I explored**
* **UDFs** — and when they hurt performance vs. built-ins
* **Higher-order functions** — `transform`, `filter`, `exists`, `aggregate` on array columns, as a faster alternative to UDFs

### Phase 4 — Streaming Ingestion
I extended the customers pipeline to streaming:
* Ingested with the **DataStreamReader API** (`spark.readStream`)
* Re-implemented with **Auto Loader** (`cloud_files`) — the production-grade approach
* Explored **file notification vs. directory listing** modes
* Handled **schema evolution** — streams whose source schema changes over time

### Phase 5 — Delta Lake Internals
I dug under the API surface to understand how Delta actually works:
* **Transaction log** — read the `_delta_log` JSON action files directly
* **History & time travel** — `DESCRIBE HISTORY`, `VERSION AS OF`, `TIMESTAMP AS OF` queries against past table states
* **Constraints & properties** — table and column properties that enforce data quality at write time
* **`CREATE OR REPLACE` & CTAS**, **`INSERT OVERWRITE`** — the table lifecycle patterns
* **`COPY INTO` + `MERGE`** — idempotent ingestion and CDC-style upserts
* **`OPTIMIZE` + ZORDER** — compaction and clustering for data skipping
* **`VACUUM`** — cleaning up unreferenced files safely, with retention settings

### Phase 6 — Orchestration with Databricks Jobs
To prove the ETL works end-to-end unattended, I built a **multi-task job** over a second dataset (companies, in the `demo` catalog):
* Task 1: `bronze_companies` — ingest the landing CSV via `read_files`
* Task 2: `silver_companies` — clean and standardize
* Task 3: `gold_companies` — business aggregate

The tasks are chained with dependencies and run on job compute — each task is a separate notebook, which is how I'd structure a real production pipeline.

### Phase 7 — Declarative Pipelines
I rebuilt the whole pattern declaratively for a third dataset, **CircuitBox**, to compare code-first ETL against declarative definitions:
* Set up the `circuitbox` catalog with landing/lakehouse schemas and the `operational_data` volume
* Ingested customers, addresses, and orders as **streaming tables** via Auto Loader (`cloud_files`)
* Applied **data-quality expectations** on orders — quarantining bad records into `silver_orders_clean`
* Exploded the items array into `silver_orders`
* Materialized the **customer order summary** as a gold-level view

### Phase 8 — Databricks SQL
Planned but not yet implemented — DBSQL warehouses, queries, dashboards, and alerts would be the analytics consumption layer on top of the gold tables.

### Phase 9 — Federation
I configured **query federation** so external systems can be queried in place through Unity Catalog — no copying data into the lakehouse.

### Phase 10 — Data Security
I locked the lakehouse down with layered, fine-grained security:
* **Dynamic views** — restricting rows/columns per user without duplicating tables
* **Row filters & column masks** — UC-native functions applied directly to tables
* **ABAC with governed tags** — attribute-based access control policies driven by governed tags, so access follows the data's attributes rather than manual grants

---

## ✅ What It Takes to Run This

* A Databricks workspace attached to a **Unity Catalog metastore**
* An **Azure Data Lake Storage Gen2** account with the `deacourseextdl` containers (`gizmobox`, `circuitbox`, `demo`)
* The **storage credential** (`dea_course_ext_sc`) referenced by the external locations
* Permission to create external locations, catalogs, schemas, and volumes
* Compute with Unity Catalog access (cluster or serverless SQL warehouse)

## 🚀 How to Reproduce It

1. Start with the Unity Catalog notebooks — confirm metastore attachment, then create the storage credential and external location
2. Run the phase's `01. Set-up Project Environment` notebook to create that environment's catalogs, schemas, and volumes
3. Work through the remaining notebooks in numbered order — later notebooks depend on objects created earlier

> Phase 3 exists in two parallel implementations: SQL (`NN.`) and PySpark (`PyNN.`) — pick either track, or both.

## 🧰 Skills This Project Demonstrates

* Designing a **medallion architecture** on Databricks
* **Unity Catalog governance** — catalogs, schemas, volumes, external locations, storage credentials
* Batch ETL in **Spark SQL & PySpark** — `read_files`, JDBC, images, external tables
* **Structured Streaming & Auto Loader** with schema evolution
* **Delta Lake internals** — transaction log, time travel, MERGE, COPY INTO, OPTIMIZE/ZORDER, VACUUM
* Orchestration with **multi-task Databricks Jobs**
* **Declarative pipelines** with data-quality expectations
* **Lakehouse Federation**
* Fine-grained **data security** — dynamic views, row filters, column masks, ABAC with governed tags

## 📁 Environments & Objects I Created

| Object | Name | Location |
| --- | --- | --- |
| Storage credential | `dea_course_ext_sc` | Unity Catalog |
| External location | `dea_course_ext_dl_gizmobox` | `abfss://gizmobox@deacourseextdl.dfs.core.windows.net/` |
| External location | `dea_course_ext_dl_circuitbox` | `abfss://circuitbox@deacourseextdl.dfs.core.windows.net/` |
| Catalog | `gizmobox` | schemas: landing, bronze, silver, gold |
| Catalog | `circuitbox` | schemas: landing, lakehouse |
| Catalog | `demo` | schemas: bronze, silver, gold |
| Volume | `operational_data` | `<catalog>.landing` (per environment) |

## 🔭 What's Next

* **Databricks SQL**: build the consumption layer — DBSQL queries, dashboards, and alerts on the gold tables
* Convert the batch pipeline into a fully scheduled, monitored production job
* Add CI/CD via Git folders and automated deployment

