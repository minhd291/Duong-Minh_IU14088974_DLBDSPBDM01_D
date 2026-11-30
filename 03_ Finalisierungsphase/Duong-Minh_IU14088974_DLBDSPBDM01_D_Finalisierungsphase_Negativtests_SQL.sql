/*
================================================================================
NEGATIVTESTS – Finalisierungsphase
================================================================================
Dieses Skript enthält die Negativtests zum Migrationsskript. Es setzt voraus,
dass die Migration bereits ausgeführt wurde.
================================================================================
*/

/*
Negativtest: Angebot 1 ist im Seed bereits aktiv verliehen.
Erwartet: Der zweite INSERT in ausleihe schlägt mit "duplicate key value violates unique constraint" fehl.
*/
BEGIN;
 
INSERT INTO anfrage (angebot_id, entleiher_id, ausleihdauer, status)
VALUES (1, 3, 7, 'angenommen');
 
INSERT INTO ausleihe (anfrage_id, angebot_id, von, bis)
VALUES ((SELECT MAX(id) FROM anfrage), 1, '2026-11-05', '2026-11-12');
 
ROLLBACK;


/*
Vorbereitung für Negativtest: Angebot erstellen inkl. Abholmöglichkeiten
Lisa Müller bietet 'Die Mitternachtsbibliothek' für max. 14 Tage an
*/
BEGIN;
WITH neues_angebot AS (
	INSERT INTO angebot (verleiher_id, buch_id, zustand_id, max_ausleihdauer, postversand_moeglich)
	SELECT n.id, b.id, z.id, 14, FALSE 
	FROM nutzer n 
	JOIN buch b ON b.isbn = '978-3426460641'
	JOIN zustand z ON z.bezeichnung = 'Sehr gut'
	WHERE n.email = 'lisa.mueller@example.de'
	RETURNING id, verleiher_id, buch_id
),
neue_abholung AS (
	INSERT INTO abholmoeglichkeit (angebot_id, adresse_id, zeitslot_id)
	SELECT na.id, nadr.adresse_id, zs.id
	FROM neues_angebot na 
	JOIN nutzer_adresse nadr ON nadr.nutzer_id = na.verleiher_id
	JOIN zeitslot zs ON (zs.wochentag, zs. von) IN (('Montag', TIME '17:00'), ('Mittwoch', TIME '17:00'))
)
INSERT INTO log (nutzer_id, meldung)
SELECT a.verleiher_id, 'Angebot erstellt (' || b.titel || ')'
FROM neues_angebot a
JOIN buch b ON b.id = a.buch_id;

COMMIT;

/*
Negativtest: Anfrage mit einer Ausleihdauer von 30 Tagen überschreitet die max. Ausleihdauer
Erwartet: Der Insert schlägt mit 'Ausleihdauer überschreitet das Maximum des Angebots' fehl.
*/
BEGIN;

INSERT INTO anfrage (angebot_id, entleiher_id, ausleihdauer) 
	SELECT a.id, n2.id, 30
	FROM angebot a 
	join nutzer n1 on n1.id = a.verleiher_id 
	JOIN buch b ON b.id = a.buch_id
	JOIN nutzer n2 ON n2.email = 'kevin.klein@example.de'
	WHERE n1.email = 'lisa.mueller@example.de'
	AND b.titel = 'Die Mitternachtsbibliothek' 
	AND a.status = 'verfügbar';
	
ROLLBACK;

/*
Vorbereitung für Negativtest: Anfrage stellen
Rita Dietrich fragt das verfügbare Angebot 'Die Mitternachtsbibliothek' an.
*/
BEGIN;

WITH neue_anfrage AS (
    INSERT INTO anfrage (angebot_id, entleiher_id, ausleihdauer)
    SELECT a.id, n2.id, 10
    FROM angebot a
    JOIN nutzer n1 ON n1.id = a.verleiher_id
    JOIN buch b ON b.id = a.buch_id
    JOIN nutzer n2 ON n2.email = 'rita.dietrich@example.de'
    WHERE n1.email = 'lisa.mueller@example.de'
    AND b.titel = 'Die Mitternachtsbibliothek'
    AND a.status = 'verfügbar'
    AND 10 <= a.max_ausleihdauer
    RETURNING id, angebot_id, entleiher_id
)
INSERT INTO log (nutzer_id, meldung)
SELECT anf.entleiher_id, 'Anfrage gestellt (' || b.titel || ')'
FROM neue_anfrage anf
JOIN angebot a ON a.id = anf.angebot_id
JOIN buch b ON b.id = a.buch_id;

COMMIT;

/*
Vorbereitung für Negativtest: Anfrage annehmen 
Lisa Müller nimmt die offene Anfrage von Rita Dietrich  auf 'Die Mitternachtsbibliothek' an.
*/
BEGIN;
WITH anfrage_angenommen AS (
	UPDATE anfrage anf
	SET status = 'angenommen'
    FROM angebot ang, nutzer n1, nutzer n2, buch b
    WHERE anf.angebot_id   = ang.id
    AND n1.id            = ang.verleiher_id
    AND b.id             = ang.buch_id
    AND n2.id            = anf.entleiher_id
    AND n1.email = 'lisa.mueller@example.de'
    AND n2.email = 'rita.dietrich@example.de'
    AND b.titel  = 'Die Mitternachtsbibliothek'
	AND anf.status = 'offen'
	RETURNING anf.id, anf.angebot_id, anf.ausleihdauer 
),
angebot_verliehen AS (
	UPDATE angebot ang 
	SET status = 'verliehen'
	WHERE id IN (SELECT angebot_id FROM anfrage_angenommen)
	RETURNING id
),
neue_ausleihe AS (
	INSERT INTO ausleihe (anfrage_id, angebot_id, von, bis)
	SELECT id, angebot_id, CURRENT_DATE, CURRENT_DATE + ausleihdauer
	FROM anfrage_angenommen
	RETURNING id, anfrage_id
)
INSERT INTO log (nutzer_id, meldung)
SELECT a.verleiher_id, 'Anfrage angenommen (' || b.titel || ')'
FROM anfrage_angenommen anfang
JOIN angebot a ON a.id = anfang.angebot_id
JOIN buch    b ON b.id = a.buch_id;

COMMIT;

/*
Negativtest: Übergabetermin mit einem Zeitslot, der keine Abholmöglichkeit des Angebots ist
Erwartet: Der Insert schlägt mit 'Adresse/Zeitslot ist keine gültige Abholmöglichkeit des Angebots' fehl.
*/
BEGIN;

INSERT INTO uebergabetermin (ausleihe_id, adresse_id, zeitslot_id, datum, art)
SELECT aus.id, adr.id, zs.id, DATE '2026-11-27', 'Übergabe'
FROM ausleihe aus
JOIN anfrage anf ON anf.id = aus.anfrage_id
JOIN nutzer n1    ON n1.id = anf.entleiher_id
JOIN angebot a              ON a.id = aus.angebot_id
JOIN buch b                 ON b.id = a.buch_id
JOIN nutzer n2               ON n2.id = a.verleiher_id
JOIN adresse adr ON adr.strasse = 'Kaiserstraße 56'         
JOIN zeitslot zs ON zs.wochentag = 'Freitag'              
                AND zs.von = TIME '17:00'
WHERE n1.email = 'rita.dietrich@example.de'
AND n2.email = 'lisa.mueller@example.de'
AND b.titel = 'Die Mitternachtsbibliothek';

ROLLBACK;

/*
Negativtest: Bewertung für eine noch laufende Ausleihe
Erwartet: Der Insert schlägt mit 'Bewertung ist erst nach abgeschlossener Ausleihe möglich' fehl.
*/
BEGIN;

INSERT INTO bewertung (nutzer_id, ausleihe_id, buch_id, kommentar)
SELECT n2.id, aus.id, b.id, 'Tolles Buch'
FROM ausleihe aus
JOIN anfrage anf ON anf.id = aus.anfrage_id
JOIN nutzer n2   ON n2.id = anf.entleiher_id
JOIN angebot a   ON a.id = aus.angebot_id
JOIN buch b      ON b.id = a.buch_id
JOIN nutzer n1   ON n1.id = a.verleiher_id
WHERE n2.email = 'rita.dietrich@example.de'
  AND n1.email = 'lisa.mueller@example.de'
  AND b.titel  = 'Die Mitternachtsbibliothek'
  AND aus.status = 'aktiv';

ROLLBACK;

/*
Negativtest: Ausleihe mit einer angebot_id, die nicht zur Anfrage passt.
Kevin Klein hat eine angenommene Anfrage auf 'Eine Frage der Chemie', welches die angebot_id = 2 hat. 
Die Ausleihe wird aber mit angebot_id = 1 angelegt. 
Wir setzen hier den Status 'storniert', damit der Unique-Index auf aktive Ausleihen nicht vorher greift und wir dadurch das Falsche testen.
Erwartet: Der Insert in ausleihe schlägt mit "violates foreign key constraint fk_ausleihe_anfrage_angebot" fehl.
*/
BEGIN;

INSERT INTO anfrage (angebot_id, entleiher_id, ausleihdauer, status)
SELECT a.id, n2.id, 7, 'angenommen'
FROM angebot a
JOIN nutzer n1 ON n1.id = a.verleiher_id
JOIN buch b    ON b.id = a.buch_id
JOIN nutzer n2 ON n2.email = 'kevin.klein@example.de'
WHERE n1.email = 'max.mustermann@example.de'
AND b.titel = 'Eine Frage der Chemie';

INSERT INTO ausleihe (anfrage_id, angebot_id, von, bis, status)
SELECT anf.id, 1, '2026-12-01', '2026-12-08', 'storniert'
FROM anfrage anf
WHERE anf.id = (SELECT MAX(id) FROM anfrage);

ROLLBACK;

/*
Negativtest: Ausleihe zu einer abgelehnten Anfrage
Kevin Klein hat eine abgelehnte Anfrage auf 'Eine Frage der Chemie'.
Erwartet: Der Insert in ausleihe schlägt mit 'Ausleihe ist nur für eine angenommene Anfrage möglich' fehl.
*/
BEGIN;

INSERT INTO anfrage (angebot_id, entleiher_id, ausleihdauer, status)
SELECT a.id, n2.id, 7, 'abgelehnt'
FROM angebot a
JOIN nutzer n1 ON n1.id = a.verleiher_id
JOIN buch b    ON b.id = a.buch_id
JOIN nutzer n2 ON n2.email = 'kevin.klein@example.de'
WHERE n1.email = 'max.mustermann@example.de'
AND b.titel = 'Eine Frage der Chemie';

INSERT INTO ausleihe (anfrage_id, angebot_id, von, bis, status)
SELECT anf.id, anf.angebot_id, '2026-12-01', '2026-12-08', 'storniert'
FROM anfrage anf
WHERE anf.id = (SELECT MAX(id) FROM anfrage);

ROLLBACK;

/*
Negativtest: Ausleihe als 'zurückgegeben' markieren, ohne Rückgabedatum
Erwartet: Das Update schlägt mit "violates check constraint ck_ausleihe_rueckgabe" fehl.
*/
BEGIN;

UPDATE ausleihe aus 
SET status = 'zurückgegeben'
FROM angebot a 
JOIN buch b ON b.id = a.buch_id 
JOIN nutzer n ON n.id = a.verleiher_id 
WHERE a.id = aus.angebot_id  
AND b.titel = 'Die Mitternachtsbibliothek'
AND n.email = 'lisa.mueller@example.de'
AND aus.status = 'aktiv';

ROLLBACK;