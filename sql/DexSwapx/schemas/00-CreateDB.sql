-- ============================================================================
-- DEXSCREENER DATABASE MAIN SCHEMA v1.7.0
-- ============================================================================
-- Main database creation and initialization
-- Author: Enhanced DexScreener Team with Live Coin Watch Integration
-- Date: 2025-08-01
-- ============================================================================

CREATE DATABASE DexSwapx
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE DexSwapx;

-- Set session variables for optimal performance
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_DATE,NO_ZERO_IN_DATE,ERROR_FOR_DIVISION_BY_ZERO';
SET SESSION time_zone = '+00:00';

