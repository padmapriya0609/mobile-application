ALTER TABLE child_symptoms
    ADD COLUMN description VARCHAR(500) NULL AFTER symptom;

ALTER TABLE child_symptoms
    ADD COLUMN observation_details VARCHAR(500) NULL AFTER description;

ALTER TABLE child_symptoms
    ADD COLUMN onset_at DATETIME NULL AFTER notes;

UPDATE child_symptoms
SET onset_at = recorded_at
WHERE onset_at IS NULL;

ALTER TABLE child_symptoms
    MODIFY COLUMN onset_at DATETIME NOT NULL;
