# PetCompass – Einrichtung und Pflege (nur für dich)

## Einmalig einrichten

1. **Repo anlegen:** Auf GitHub `CompassFamilyDev/PetCompass` (öffentlich) erstellen. Den kompletten Inhalt dieses Ordners hochladen
   (Add file → Upload files, Ordner per Drag & Drop aus dem Explorer). Wichtig: Die Ordner `.github` und die Datei `pkgmeta.yaml` müssen mit hoch.
2. **CurseForge-Projekt** anlegen (falls noch nicht da) und die **Project ID** notieren (rechts auf der Projektseite unter „About Project“).
3. **CurseForge API-Token:** curseforge.com → Profil → *API Tokens* → neuen Token erzeugen.
4. **Blizzard API-Zugang:** develop.battle.net → *API Access* → *Create Client* (Name egal, Redirect-URL leer lassen bzw. `https://localhost`). Client ID und Secret notieren.
5. **Im GitHub-Repo eintragen:** Settings → Secrets and variables → Actions
   - Tab *Secrets*: `CF_API_KEY` (CurseForge-Token), `BNET_CLIENT_ID`, `BNET_CLIENT_SECRET`
   - Tab *Variables*: `CF_PROJECT_ID` (die CurseForge Project ID)
6. **Label anlegen:** Issues → Labels → `approved` (für freigegebene Fundort-Einreichungen).
7. **Erstes Release:** Actions → *Release* → *Run workflow*. Das wird **v1.0** und landet automatisch auf CurseForge.

## Wie es danach läuft

| Was | Wann | Was du tun musst |
|---|---|---|
| **Pet data** prüft neue/geänderte Haustiere bei Blizzard und übernimmt freigegebene Fundorte | täglich ~6–7 Uhr | nichts – nur wenn sich etwas geändert hat, gibt es automatisch ein Release (v1.x+1) mit Changelog |
| **Fundorte von Spielern** | wenn jemand ein Issue „Fundorte einreichen“ erstellt | kurz anschauen, Label `approved` setzen – fertig. Der Bot bedankt sich und schließt das Issue |
| **Eigene Code-Änderungen** | wann du willst | beim Hochladen eine Commit-Nachricht `English || Deutsch` schreiben, dann Actions → *Release* → *minor* (bzw. *major* bei neuem Content → v2.1) |

## Versionen und Changelog
- Schema wie bei MetaCompass: `v<Content>.<Update>` → v1.1, v1.2 … bei neuem Content v2.1.
- `CHANGELOG.md` = ganze Historie, `RELEASE_NOTES.md` = nur das aktuelle Release – das zeigt CurseForge an.
- Beides schreibt der Workflow selbst aus den Commit-Nachrichten seit dem letzten Release (`English || Deutsch`). GitHub-Standardtexte wie „Add files via upload“ oder „Update Core.lua“ werden übersprungen; bleibt nichts übrig, steht dort „Kleine Verbesserungen und Fehlerbehebungen“.

## Leicht im Spiel
- Haustiernamen, Texte und Händlernamen kommen aus dem Spielclient (in jeder Sprache) – die Datendateien enthalten nur IDs und Koordinaten.
- Daten werden erst entpackt, wenn eine Karte oder Funktion sie braucht. Es gibt keinen Hintergrund-Abgleich.
- Die Minimap-Pins laufen nur in Zonen, für die es Pins gibt.

## Sprachen
`Locales/` mit 10 Dateien (deDE, enUS, esES, frFR, itIT, koKR, ptBR, ruRU, zhCN, zhTW). `enUS.lua` ist die Basis; fehlt in einer Sprache ein Text, wird Englisch angezeigt. esMX nutzt esES, ptPT nutzt ptBR.
