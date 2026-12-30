CREATE TABLE IF NOT EXISTS child_allergies (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    child_id BIGINT UNSIGNED NOT NULL,
    allergy_category VARCHAR(20) NOT NULL,
    allergen VARCHAR(150) NOT NULL,
    reaction VARCHAR(500) NULL,
    severity VARCHAR(20) NOT NULL,
    diagnosed_by VARCHAR(150) NULL,
    notes VARCHAR(500) NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT chk_child_allergy_category CHECK (
        allergy_category IN ('Food', 'Medicine', 'Other')
    ),
    CONSTRAINT chk_child_allergy_severity CHECK (
        severity IN ('Mild', 'Moderate', 'Severe')
    ),
    CONSTRAINT fk_child_allergy_child
        FOREIGN KEY (child_id) REFERENCES children(id)
        ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
