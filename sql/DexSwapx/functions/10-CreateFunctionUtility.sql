-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

USE DexSwapx;

DELIMITER $$

-- ============================================================================
-- Address cleaning and validation functions
-- ============================================================================

-- Enhanced address cleaning function
CREATE FUNCTION fn_clean_address(raw_address VARCHAR(255)) RETURNS VARCHAR(42)
READS SQL DATA
DETERMINISTIC
COMMENT 'Clean and validate blockchain address'
BEGIN
    DECLARE cleaned_address VARCHAR(42) DEFAULT '';
    
    IF raw_address IS NULL OR raw_address = '' THEN
        RETURN '';
    END IF;
    
    SET raw_address = TRIM(raw_address);
    
    IF (LENGTH(raw_address) - LENGTH(REPLACE(raw_address, '0x', ''))) > 2 THEN
        SET cleaned_address = SUBSTRING_INDEX(raw_address, '-', 1);
        IF LENGTH(cleaned_address) > 42 THEN
            SET cleaned_address = SUBSTRING(cleaned_address, 1, 42);
        END IF;
    ELSE
        SET cleaned_address = raw_address;
    END IF;
    
    IF NOT (cleaned_address REGEXP '^0x[a-fA-F0-9]{40}$') THEN
        IF cleaned_address REGEXP '^0x' AND LENGTH(cleaned_address) > 42 THEN
            SET cleaned_address = SUBSTRING(cleaned_address, 1, 42);
        ELSEIF NOT cleaned_address REGEXP '^0x' AND LENGTH(cleaned_address) = 40 THEN
            SET cleaned_address = CONCAT('0x', cleaned_address);
        ELSE
            RETURN '';
        END IF;
    END IF;
    
    SET cleaned_address = LOWER(cleaned_address);
    
    IF LENGTH(cleaned_address) != 42 THEN
        RETURN '';
    END IF;
    
    RETURN cleaned_address;
END$$

-- ============================================================================
-- Validate the Processing Rate
-- ============================================================================
CREATE FUNCTION fn_ValidateProcessingRate(rate DECIMAL(15,4))
RETURNS DECIMAL(15,4)
READS SQL DATA
DETERMINISTIC
BEGIN
    -- Return a reasonable processing rate
    CASE
        WHEN rate IS NULL OR rate < 0 THEN RETURN 0;
        WHEN rate > 10000000 THEN RETURN 10000000; -- Cap at 10M blocks/sec
        ELSE RETURN rate;
    END CASE;
END $$

-- ============================================================================
-- Address validation function
-- ============================================================================
CREATE FUNCTION fn_validate_address(input_address VARCHAR(255))
RETURNS BOOLEAN
READS SQL DATA
DETERMINISTIC
BEGIN
    DECLARE cleaned_address VARCHAR(42);

    -- Handle NULL input
    IF input_address IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Clean the address first
    SET cleaned_address = LOWER(TRIM(input_address));

    -- Ensure it starts with 0x
    IF NOT cleaned_address LIKE '0x%' THEN
        SET cleaned_address = CONCAT('0x', cleaned_address);
    END IF;

    -- Check length (must be exactly 42 characters: 0x + 40 hex chars)
    IF LENGTH(cleaned_address) != 42 THEN
        RETURN FALSE;
    END IF;

    -- Validate hex characters (0-9, a-f only)
    IF cleaned_address NOT REGEXP '^0x[0-9a-f]{40}$' THEN
        RETURN FALSE;
    END IF;

    -- Additional checks for obviously invalid addresses
    IF cleaned_address = '0x0000000000000000000000000000000000000000' THEN
        RETURN FALSE;
    END IF;

    IF cleaned_address = '0xffffffffffffffffffffffffffffffffffffffff' THEN
        RETURN FALSE;
    END IF;

    RETURN TRUE;
END$$

-- ============================================================================
-- Format number function
-- ============================================================================
CREATE FUNCTION fn_format_number(num DECIMAL(20,2)) RETURNS VARCHAR(20)
READS SQL DATA
DETERMINISTIC
COMMENT 'Format number with K, M, B suffixes'
BEGIN
    DECLARE result VARCHAR(20);
    
    IF num IS NULL THEN
        RETURN '0';
    END IF;
    
    IF num < 0 THEN
        SET num = ABS(num);
        SET result = '-';
    ELSE
        SET result = '';
    END IF;
    
    IF num >= 1000000000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000000000, 2), 'B');
    ELSEIF num >= 1000000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000000, 2), 'M');
    ELSEIF num >= 1000 THEN
        SET result = CONCAT(result, FORMAT(num / 1000, 2), 'K');
    ELSE
        SET result = CONCAT(result, FORMAT(num, 2));
    END IF;
    
    RETURN result;
END$$
-- ============================================================================
-- Format social links function
-- ============================================================================
CREATE FUNCTION fn_format_social_links(links_json JSON) RETURNS TEXT
READS SQL DATA
DETERMINISTIC
COMMENT 'Format social links JSON into readable text'
BEGIN
    DECLARE result TEXT DEFAULT '';
    DECLARE platform_url VARCHAR(1000);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RETURN '';
    END;

    IF links_json IS NULL THEN
        RETURN '';
    END IF;

    -- Extract and format each social platform
    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.website'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Website: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.twitter'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Twitter: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.telegram'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Telegram: ', platform_url, '\n');
    END IF;

    SET platform_url = JSON_UNQUOTE(JSON_EXTRACT(links_json, '$.discord'));
    IF platform_url IS NOT NULL AND platform_url != 'null' AND platform_url != '' THEN
        SET result = CONCAT(result, 'Discord: ', platform_url, '\n');
    END IF;

    RETURN TRIM(result);
END$$


DELIMITER ;

