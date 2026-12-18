-- 01_create_db_and_schemas.sql
-- In MySQL a "schema" and a "database" are the same object, so the two isolated
-- layers of the analytical database are two MySQL schemas: stg (raw) and dw (star schema).
-- Safe to re-run (IF NOT EXISTS).
CREATE SCHEMA IF NOT EXISTS stg CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE SCHEMA IF NOT EXISTS dw  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
