/*
================================================================================
MIGRATIONSSKRIPT – Finalisierungsphase
================================================================================
Dieses Skript ist ein Migrationsskript. Es wird auf eine bereits bestehende
Datenbank angewendet und erweitert bzw. härtet das Schema, ohne es neu aufzusetzen.
 .
================================================================================
*/

/*
Weitere Datensätze in Zustand hinzufügen
*/
INSERT INTO zustand (bezeichnung) VALUES
    ('Neuwertig'),
    ('Mängelexemplar'),
    ('Beschädigt'),
    ('Stark beschädigt');
	
	
/*
Keine parallelen Ausleihen desselben Angebots
*/
BEGIN;
 
ALTER TABLE ausleihe ADD COLUMN angebot_id INTEGER REFERENCES angebot (id);
 
UPDATE ausleihe a
SET    angebot_id = anf.angebot_id
FROM   anfrage anf
WHERE  anf.id = a.anfrage_id;
 
ALTER TABLE ausleihe ALTER COLUMN angebot_id SET NOT NULL;
 
-- Je Angebot höchstens eine laufende Ausleihe
CREATE UNIQUE INDEX uq_ausleihe_eine_aktive_je_angebot
    ON ausleihe (angebot_id)
    WHERE status IN ('aktiv', 'überfällig');
 
COMMIT;

/*
Ausleihdauer einer Anfrage darf das Maximum des Angebots nicht überschreiten
*/
BEGIN;

CREATE FUNCTION fn_pruefe_ausleihdauer()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.ausleihdauer > (SELECT max_ausleihdauer FROM angebot WHERE id = NEW.angebot_id) THEN
        RAISE EXCEPTION 'Ausleihdauer überschreitet das Maximum des Angebots';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_anfrage_ausleihdauer
BEFORE INSERT OR UPDATE ON anfrage
FOR EACH ROW EXECUTE FUNCTION fn_pruefe_ausleihdauer();

COMMIT;

/*
Übergabetermin muss zu einer Abholmöglichkeit des Angebots passen
*/
BEGIN; 

CREATE FUNCTION fn_pruefe_uebergabeort() RETURNS trigger AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM ausleihe aus
        JOIN anfrage anf            ON anf.id = aus.anfrage_id
        JOIN abholmoeglichkeit am   ON am.angebot_id = anf.angebot_id
        WHERE aus.id = NEW.ausleihe_id
          AND am.adresse_id  = NEW.adresse_id
          AND am.zeitslot_id = NEW.zeitslot_id
    ) THEN
        RAISE EXCEPTION 'Adresse/Zeitslot ist keine gültige Abholmöglichkeit des Angebots';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_uebergabetermin_ort
BEFORE INSERT OR UPDATE ON uebergabetermin
FOR EACH ROW EXECUTE FUNCTION fn_pruefe_uebergabeort();

COMMIT;

/*
Bewertung nur für abgeschlossene (zurückgegebene) Ausleihen möglich
Gilt nur für neue Bewertungen, bestehende Daten werden nicht geprüft.
*/
BEGIN;

CREATE FUNCTION fn_pruefe_bewertung_ausleihe()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM ausleihe
        WHERE id = NEW.ausleihe_id
          AND status = 'zurückgegeben'
    ) THEN
        RAISE EXCEPTION 'Bewertung ist erst nach abgeschlossener Ausleihe möglich';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_bewertung_ausleihe
BEFORE INSERT OR UPDATE OF ausleihe_id ON bewertung
FOR EACH ROW EXECUTE FUNCTION fn_pruefe_bewertung_ausleihe();

COMMIT;

/*
angebot_id in ausleihe darf nicht von der Anfrage abweichen
Composite-FK: (anfrage_id, angebot_id) muss in anfrage existieren.
*/
BEGIN;

ALTER TABLE anfrage
    ADD CONSTRAINT uq_anfrage_id_angebot UNIQUE (id, angebot_id);

ALTER TABLE ausleihe
    ADD CONSTRAINT fk_ausleihe_anfrage_angebot
    FOREIGN KEY (anfrage_id, angebot_id)
    REFERENCES anfrage (id, angebot_id) ON DELETE CASCADE;

COMMIT;

/*
Nur Anfragen mit dem status = angenommen können ausgeliehen werden 
*/
BEGIN; 

CREATE FUNCTION fn_pruefe_ausleihe_anfrage()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM anfrage
        WHERE id = NEW.anfrage_id
          AND status = 'angenommen'
    ) THEN
        RAISE EXCEPTION 'Ausleihe ist nur für eine angenommene Anfrage möglich';
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_ausleihe_anfrage
AFTER INSERT OR UPDATE OF anfrage_id ON ausleihe 
FOR EACH ROW EXECUTE FUNCTION fn_pruefe_ausleihe_anfrage();

COMMIT;

/*
Wird der Status einer Ausleihe auf "zurückgegeben" gesetzt, muss auch ein Rückgabedatum vorhanden sein
*/
BEGIN;

ALTER TABLE ausleihe 
ADD CONSTRAINT ch_ausleihe_ruckgabe CHECK (
	(status = 'zurückgegeben') = (rueckgabe_datum IS NOT NULL)
);

COMMIT; 