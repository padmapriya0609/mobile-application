ALTER TABLE child_symptoms
    ADD COLUMN description VARCHAR(500) NULL AFTER symptom;

ALTER TABLE child_symptoms
    ADD COLUMN observation_details VARCHAR(500) NULL AFTER description;
