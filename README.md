# Balloon Fight Remix

Remake moderno 2D inspirado en *Balloon Fight* (1984), desarrollado en **Godot 4.8** con física arcade cinemática pura, renderizado procedural retro-moderno en `640x360` (escala limpia a 1080p/4K) y arquitectura desacoplada por eventos.

## Entorno Local Verificado
- **Motor:** Godot `4.8.stable.official.6b1d9928d`
- **Binario GUI:** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe`
- **Binario Consola:** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe`

## Cómo Jugar (PowerShell)
```powershell
& "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe" --path "C:\Users\ETCON-OPE\desktop\dev\juego"
```

## Controles
- **Jugador 1:**
  - Moverse: `Flechas Izq/Der` o `A` / `D` (Gamepad 0 D-Pad / Stick Izq)
  - Aletear: `Espacio`, `Z`, `W` o `Flecha Arriba` (Gamepad 0 Botón A)
- **Jugador 2 (listo en InputMap):**
  - Moverse: `J` / `L` (Gamepad 1 D-Pad / Stick Izq)
  - Aletear: `I` o `/` (Gamepad 1 Botón A)
- **Reiniciar partida:** `R`

## Estructura del Proyecto
- `src/autoload/`: `EventBus` y `GameManager`.
- `src/resources/`: `FlightConfig` y presets `.tres` (`player_flight.tres`, `enemy_tier1.tres`).
- `src/components/`: `FlightMotor2D`, `ScreenWrap2D`, `BalloonHurtbox`, `FeetHitbox`.
- `src/entities/`: `Player`, `Enemy` (FSM), `WaterZone` (agua y pez gigante).
- `src/modes/classic_arena/`: Arena clásica Fase 1 y spawner de oleadas.
- `src/ui/`: `HUD` conectado a `EventBus`.
- `tests/`: Suite de tests unitarios y de integración en `--headless`.

## Tests Headless (PowerShell)
```powershell
& "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```
