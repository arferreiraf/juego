# Balloon Fight Remix

Remake moderno 2D inspirado en *Balloon Fight* (1984), desarrollado en **Godot 4.8** con física arcade cinemática pura, renderizado procedural retro-moderno en `640x360` (escala limpia a 1080p/4K), audio y VFX 100% procedurales en memoria y arquitectura desacoplada por eventos.

## Modos y Características Principales
- **Title Screen & Persistencia Local:** Menú principal animado (`src/ui/title_screen.tscn`) con selección de modo, récords guardados por modo (`user://balloon_fight_scores.json`) y toggle persistente de **2P Friendly Pop (ON/OFF)**.
- **1P Classic & 2P Co-op:** 6 niveles artesanales con atmósferas dinámicas (`day`, `sunset`, `night`, `storm`), flippers giratorios, 3 tiers de enemigos con escalado infinito de oleadas, vidas independientes en 2P (Game Over solo cuando ambos jugadores se quedan sin vidas) y paletas/insignias distintas para P1 y P2.
- **Peligros Completos:** Agua con **Pez Gigante** (FSM de 3 fases: `IDLE -> TELEGRAPH -> LUNGE` con burbujas, salto mordedor y salpicaduras) y **StormCloud** anti-stall que dispara chispas eléctricas rebotadoras (`LightningSpark`).
- **Bonus Stage (cada 3 oleadas):** Escenario de 20 segundos con 4 tuberías retro que lanzan 20 globos oscilantes (`+300` c/u y `+5000 PERFECT!` al reventar `20/20`), compatible con 1P y 2P.
- **Balloon Trip:** Modo infinito de scroll horizontal continuo con generador justo (`TripSpawner`, hueco vertical libre garantizado `>= 76 px`), globos en combo, burbujas de slow-mo (`+300`) y récord dedicado.
- **Pause & Game Over Overlays:** Menú de pausa (`Esc` o `P` en navegador) y pantalla de resumen con insignia parpadeante `NEW HIGH SCORE!`, restaurando siempre `get_tree().paused = false` y `Engine.time_scale = 1.0`.
- **Juice Procedural:** `VFXManager` (partículas, burbujas, screen-shake y mini hitstop) y `SFXSynthesizer` (10 efectos 16-bit mono generados en RAM sin archivos externos).

## Entorno Local Verificado
- **Motor:** Godot `4.8.stable.official.6b1d9928d`
- **Binario GUI:** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe`
- **Binario Consola:** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe`

## Jugar Online (GitHub Pages)
- **URL Pública:** https://arferreiraf.github.io/juego/ *(desplegada automáticamente por `.github/workflows/deploy-pages.yml` en cada push a `main`)*.

## Cómo Jugar en Local (PowerShell)
```powershell
& "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe" --path "C:\Users\ETCON-OPE\desktop\dev\juego"
```

## Exportar y Probar Build Web (HTML5) en Local
```powershell
New-Item -ItemType Directory -Force -Path build\web | Out-Null
& "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . --export-release "Web" build/web/index.html
python -m http.server 8000 --directory build/web
# Abrir http://localhost:8000 en el navegador
```

## Controles
- **Jugador 1 (1P / Co-op / Balloon Trip / Menús):**
  - Moverse / Navegar: `Flechas Izq/Der` o `A` / `D` (`Arriba/Abajo` en menús; Gamepad 0 D-Pad / Stick Izq)
  - Aletear / Confirmar: `Espacio`, `Z`, `W`, `Flecha Arriba` o `Enter` (Gamepad 0 Botón A)
- **Jugador 2 (2P Co-op & Bonus Stage):**
  - Moverse: `J` / `L` (Gamepad 1 D-Pad / Stick Izq)
  - Aletear: `I` o `/` (Gamepad 1 Botón A)
- **Pausa:** `Esc` (`ui_cancel`) o `P` (ideal en navegador / pantalla completa)
- **Móvil Horizontal (HTML5 Touch):** En dispositivos táctiles aparecen automáticamente un pad `◀` / `▶` (esquina inferior izquierda, con soporte de deslizamiento), botón `FLAP` multitouch (esquina inferior derecha) y botón `||` de pausa (arriba a la derecha), además de aviso de rotación si el teléfono está en vertical.
- **Reinicio rápido:** `R`

## Estructura del Proyecto
- `src/autoload/`: `EventBus` (15 señales tipadas) y `GameManager` (modos, puntuación, vidas 1P/2P, Bonus Stage, récords).
- `src/resources/`: `FlightConfig`, `LevelDefinition`, `LevelCatalog` (6 niveles) y presets `.tres` (`player_flight`, `enemy_tier1..3`).
- `src/components/`: `FlightMotor2D`, `ScreenWrap2D`, `BalloonHurtbox`, `FeetHitbox`, `BalloonVisual2D`.
- `src/systems/`: `VFXManager`, `SFXSynthesizer` (10 SFX procedurales) y `SaveManager` (JSON local).
- `src/entities/`: `Player` (P1/P2), `Enemy` (FSM + 3 tiers), `WaterZone` (Pez Gigante), `FlipperBumper`, `StormCloud`, `LightningSpark`.
- `src/modes/`: `classic_arena/`, `bonus_stage/`, `balloon_trip/`.
- `src/ui/`: `TitleScreen`, `HUD`, `PauseOverlay`, `GameOverOverlay`, `TouchControls`, `OrientationGuard`.
- `tests/`: Suite completa de tests unitarios y de integración en `--headless` (GUT v9.6.1).

## Tests Headless (PowerShell)
```powershell
& "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```
