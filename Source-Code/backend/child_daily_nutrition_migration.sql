CREATE TABLE IF NOT EXISTS child_daily_nutrition (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    child_id BIGINT UNSIGNED NOT NULL,
    record_date DATE NOT NULL,
    meals VARCHAR(1000) NOT NULL,
    appetite VARCHAR(20) NOT NULL,
    water_ml SMALLINT UNSIGNED NOT NULL,
    notes VARCHAR(500) NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_child_nutrition_date (child_id, record_date),
    CONSTRAINT fk_child_nutrition_child
        FOREIGN KEY (child_id) REFERENCES children(id)
        ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
