# Buchtausch-App – Datenbank

Projektarbeit im Modul DLBDSPBDM01_D (Data-Mart-Erstellung in SQL), IU Internationale Hochschule

Die vorliegende Arbeit befasst sich mit der Konzeption, Implementierung und Absicherung einer
relationalen Datenbank für eine Buchtausch-App. Die Anwendung ermöglicht es Nutzer einer
lokalen Gemeinschaft, eigene Bücher zu verleihen und Bücher anderer Nutzer auszuleihen. Ziel
dieser Arbeit ist die Abbildung des gesamten Ausleihprozesses von der Bereitstellung eines
Buches über die Anfrage, Übergabe und Rückgabe bis zur anschließenden Bewertung in einer
relationalen Datenbank.

## Installation
Voraussetzung: Docker mit Docker Compose. 
Die Skripte laufen in dieser Reihenfolge auf einer frischen Datenbank.

```bash
docker compose up -d
docker cp "Duong-Minh_IU14088974_DLBDSPBDM01_D_Erarbeitungs_Reflexionsphase_SQL.sql" data-mart-db:/tmp/init.sql
docker exec data-mart-db psql -U postgres -d datamart -f /tmp/init.sql
docker cp "Duong-Minh_IU14088974_DLBDSPBDM01_D_Finalisierungsphase_SQL.sql" data-mart-db:/tmp/final.sql
docker exec data-mart-db psql -U postgres -d datamart -f /tmp/final.sql
```

Genauere Anleitung finden Sie in Installationsanleitung.pdf
