-- =========================================================
-- Migration: 010_index_reads
-- Description: Keep the i7 and i5 index reads, and store the
--              purity of each index read separately.
--
--              The facility sends four FASTQs per well: the
--              sample reads R1 and R2, and the index reads I1
--              (i7) and I2 (i5). Only R1 and R2 were archived,
--              so a low `index_purity` could not be pinned on
--              the i7 or the i5 read, and nothing recorded at
--              which cycle of the index read the base calls go
--              wrong. noxingest now merges and archives I1 and
--              I2 as well, as `fastq_i1` and `fastq_i2` members
--              of the run's tar, and noxqc reports the purity of
--              each index read and the cycle that fails most.
--
--              `index_purity` keeps its meaning: the share of a
--              well's reads carrying the main i7+i5 pair.
--              `purity_i7` and `purity_i5` are the shares whose
--              i7, respectively i5, is exactly the barcode from
--              the run sheet, so both are >= index_purity.
--              `worst_cycle_i7` and `worst_cycle_i5` are 1-based
--              cycles within the 10-base index read.
--
-- Author: Mateusz F. Kołek
-- Created: 2026-12-01
-- Version: 10.0
--
-- Compatible with:
--   - MariaDB >= 10.5
--   - InnoDB storage engine
--   - Galera cluster
--
-- Notes:
-- The file_type ENUM is only extended; existing values keep
--   their order, so no stored row changes.
-- The four new columns are nullable and stay NULL for every
--   well QC'd before this, and for every run archived before
--   noxingest kept the index reads (SQR01-37).
-- The per-cycle base counts behind the two worst_cycle columns
--   are not stored per row: they live in
--   <work root>/ccr/mariaDB/index_cycles/SQR<nn>.csv.
-- The undetermined reads go to their own archive tar
--   (BACKUP__SQR<nn>_undetermined.tar) and get no row here:
--   they belong to no sample.
--
-- How to run (PRODUCTION database is `ccr_metadata`; the dev
-- database is `dbmaria_project` — change the USE below for dev):
--   mysql -u <user> -p ccr_metadata < 010_index_reads.sql
--   OR inside MariaDB:
--   SOURCE 010_index_reads.sql;
--
-- =========================================================

USE ccr_metadata;

ALTER TABLE sample_files
    MODIFY COLUMN file_type ENUM(
        'fastq_r1',
        'fastq_r2',
        'fastq_single',
        'bam',
        'counts',
        'beer_norm',
        'zigp_norm',
        'edger_norm',
        'zigp_loose',
        'fastq_qc',
        'fastq_i1',
        'fastq_i2'
    ) NOT NULL;

ALTER TABLE sample_fastq_qc
    ADD COLUMN purity_i7      DECIMAL(6,5) NULL AFTER index_purity,
    ADD COLUMN purity_i5      DECIMAL(6,5) NULL AFTER purity_i7,
    ADD COLUMN worst_cycle_i7 TINYINT UNSIGNED NULL AFTER purity_i5,
    ADD COLUMN worst_cycle_i5 TINYINT UNSIGNED NULL AFTER worst_cycle_i7,
    ADD CONSTRAINT chk_sample_fastq_qc_index_read_purity
        CHECK ((purity_i7 IS NULL OR purity_i7 BETWEEN 0 AND 1)
           AND (purity_i5 IS NULL OR purity_i5 BETWEEN 0 AND 1));

-- ---------------------------------------------------------
-- Post-flight: 'fastq_i1' and 'fastq_i2' must be listed last.
--   SHOW COLUMNS FROM sample_files LIKE 'file_type';
--   SHOW CREATE TABLE sample_fastq_qc;
--   SELECT COUNT(*) FROM sample_fastq_qc WHERE purity_i7 IS NOT NULL;   -- 0
-- ---------------------------------------------------------
