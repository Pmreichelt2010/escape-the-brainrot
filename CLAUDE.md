## Code-Qualitäts-Tools (Pflicht)

Nach jedem .luau-Edit musst du in dieser Reihenfolge laufen lassen:
1. `stylua src/` — Auto-Format
2. `selene src/` — Lint-Check (bei Warnungen: fixen)
3. `luau-lsp analyze src/` — Type-Check

Jedes Script beginnt mit `--!strict`.

## UI-Eigentum (Pflicht-Hands-off)

Die Screen-UIs liegen ab jetzt als reale Instanzen in Roblox Studios
`game.StarterGui` und werden von Patrick per Hand editiert (Bilder, Layout,
Farben, Icons). Die Instanzen sind in der `.rbxl`-Datei persistiert, nicht im
Repo — sie gehören Patrick, nicht dem Code.

**Niemals**:
- Instanzen unter `game.StarterGui.*` via MCP, Script oder Plugin verändern,
  löschen oder regenerieren, ohne explizite Anweisung von Patrick.
- `Instance.new("ScreenGui")` + `Parent = playerGui` für UIs wiedereinführen,
  die bereits in StarterGui existieren (derzeit: `MainMenuGui`). Roblox klont
  StarterGui beim Spawn automatisch in PlayerGui — der Code soll auf die
  vorhandene Instanz warten, nicht selbst bauen.
- Funktionen namens `buildIntoStarterGui`, `createUI`, `createWindow`,
  `createCard` o. Ä. wiederbeleben. Die sind bewusst weg.

**Wenn ein UI-Element Logikänderung braucht**: Events an die vorhandenen
statischen Instanzen binden. Siehe `extractRefs` und `wireWindowDynamics` in
[src/client/MainMenu.luau](src/client/MainMenu.luau) als Muster — walk den
Baum via `:FindFirstChild` / `:WaitForChild` und verdrahte `MouseButton1Click`
bzw. starte `task.spawn`-Updates direkt auf den gefundenen Labels.

**Wenn eine Instanz fehlt**: das ist kein Grund, sie im Code zu
regenerieren. Frag Patrick — die Instanz existiert mutmaßlich in Studio und
wurde versehentlich entfernt oder ist noch nicht gemerged.

## Lösch-Verbot (Pflicht-Hands-off, global)

**Claude Code darf in Patricks Projekt nichts löschen** — weder Dateien,
Code-Blöcke, Funktionen, Variablen, Instanzen (Workspace, StarterGui,
ReplicatedStorage, ServerScriptService etc.), Ordner, Modelle, Parts, GUIs,
Attribute, Tags noch sonstige Strukturen.

Das gilt für **alle** Werkzeuge: Edit, Write, Bash (`rm`, `git rm`, `Remove-Item`),
MCP-Calls (`delete_object`, `delete_attribute`, `remove_tag`, `edit_script_lines`
mit Delete-Intent, `execute_luau` mit `:Destroy()` / `table.remove` auf
persistente Instanzen).

**Ausnahme — explizite Patrick-Anweisung**: Patrick muss das Wort **"Lösche"**
(case-insensitive, "loesche" / "losche" auch ok) im User-Prompt schreiben,
damit Claude etwas entfernen darf. Beispiele erlaubter Prompts:

- *"Lösche die alte ShopUI.luau"* → Datei löschen OK.
- *"Losche den unused import"* → Code-Zeile löschen OK.
- *"Lösche den Walls_Mountain aus Workspace"* → MCP-Delete OK.

Alles andere ist verboten, auch wenn es logisch/sauber aussieht:

- Dead Code, unused variables, unreachable branches → **stehen lassen** bis
  Patrick explizit löschen sagt.
- Neue Workspace-Objekte die Patrick hinzugefügt hat (aktuell: `walls`,
  `Shops`, `Steal A Brainrot Base`, `Walls_Mountain`, diverse `Part`/`Base`/
  `Model`-Instanzen) → **nicht anfassen**, nicht mal berühren.
- Alte Module (`ShopUI.luau`, `GearShopUI.luau`, Legacy-Frames in
  `MainMenuGui`) → liegen lassen für Rollback.

**Wenn Code etwas brauchen würde das nur durch Löschen zu erreichen ist**:
Patrick fragen. Nicht von selbst entscheiden.

**Refactors die Code ersetzen**: Ersetzen ≠ Löschen wenn der alte Code
logisch durch neuen ersetzt wird (z. B. eine Funktion umschreiben). Aber:
komplette Funktionen/Module die ersatzlos verschwinden sollen → Patrick
fragen.
