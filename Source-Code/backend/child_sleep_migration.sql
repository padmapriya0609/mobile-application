CREATE TABLE IF NOT EXISTS child_sleep_records (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    child_id BIGINT UNSIGNED NOT NULL,
    record_date DATE NOT NULL,
    sleep_hours DECIMAL(4,1) NOT NULL,
    wake_time TIME NOT NULL,
    interruptions TINYINT UNSIGNED NOT NULL DEFAULT 0,
    sleep_quality VARCHAR(20) NOT NULL,
    notes VARCHAR(500) NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_child_sleep_date (child_id, record_date),
    CONSTRAINT fk_child_sleep_child
        FOREIGN KEY (child_id) REFERENCES children(id)
        ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
