-- Databricks notebook source
-- MAGIC %md
-- MAGIC ## Configure Access to Azure SQL Database via Lakehouse Federation
-- MAGIC 1. Create Connection - asql_gizmobox_db_conn_sql
-- MAGIC 1. Create Foreign Catalog - asql_gizmobox_db_catalog_sql

-- COMMAND ----------

CREATE CONNECTION asql_gizmobox_db_conn_sql TYPE sqlserver
OPTIONS (
  host 'gizmobox-srv.database.windows.net',
  port '1433',
  user 'gizmoboxadm',
  password 'Gizmobox@Adm'
);

-- COMMAND ----------

CREATE FOREIGN CATALOG IF NOT EXISTS asql_gizmobox_db_catalog_sql USING CONNECTION asql_gizmobox_db_conn_sql
OPTIONS (database 'gizmobox-db');

-- COMMAND ----------

SHOW CATALOGS;
USE CATALOG asql_gizmobox_db_catalog_sql;
SHOW SCHEMAS;
USE SCHEMA dbo;
SHOW TABLES;
SELECT * FROM refunds;

-- COMMAND ----------

SELECT p.*, r.*
  FROM asql_gizmobox_db_catalog_sql.dbo.refunds r 
  JOIN gizmobox.silver.payments p ON r.payment_id = p.payment_id;