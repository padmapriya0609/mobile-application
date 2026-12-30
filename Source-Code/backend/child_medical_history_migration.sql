CREATE TABLE IF NOT EXISTS child_medical_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    child_id BIGINT UNSIGNED NOT NULL,
    record_type VARCHAR(20) NOT NULL,
    title VARCHAR(150) NOT NULL,
    description VARCHAR(1000) NULL,
    occurred_on DATE NULL,
    resolved_on DATE NULL,
    provider VARCHAR(150) NULL,
    hospital VARCHAR(150) NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Resolved',
    notes VARCHAR(500) NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT chk_medical_history_type CHECK (
        record_type IN ('Illness', 'Surgery', 'Medical condition')
    ),
    CONSTRAINT chk_medical_history_status CHECK (
        status IN ('Active', 'Resolved', 'Ongoing', 'Unknown')
    ),
    CONSTRAINT fk_medical_history_child
        FOREIGN KEY (child_id) REFERENCES children(id)
        ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
