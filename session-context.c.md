# session-context.c.md — Bitácora de Sesión Autónoma

## Estado Actual
- **Fase:** Fases 0, 1, 2 y 3 completadas e integradas (juego completo jugable con TitleScreen, 1P Classic, 2P Co-op, Bonus Stage cada 3 oleadas, Balloon Trip, peligros completos, persistencia local JSON, audio/VFX procedurales).
- **Fecha:** 2026-12-17

## Entorno / Rutas Instaladas (Godot 4)
- **Versión Godot 4:** `4.8.stable.official.6b1d9928d` (`4.8`)
- **Binario Consola (Headless/CI):** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe`
- **Binario GUI (Ventana):** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe`
- **PATH de Usuario:** Actualizado con `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4`.
- **Framework de Tests:** GUT `v9.6.1` en `res://addons/gut/`.

## Hitos Completados
- [x] **Fase 0 & Fase 1 (Hitos 0–5):** Toolchain Godot 4.8, `EventBus`, `GameManager`, física cinemática (`FlightConfig`, `FlightMotor2D`), `ScreenWrap2D`, zonas de combate (`BalloonHurtbox`, `FeetHitbox`), `Player`, `Enemy` FSM, `WaterZone`, `ClassicArena`, `HUD`.
- [x] **Fase 2:** 6 niveles artesanales (`LevelCatalog`) con 4 atmósferas (`day`, `sunset`, `night`, `storm`), `FlipperBumper`, 3 tiers de enemigos (`enemy_tier1..3.tres`) con IA mejorada, visuales expresivos (`PlayerVisual`, `EnemyVisual`, `BalloonVisual2D`), `VFXManager` y `SFXSynthesizer` procedural.
- [x] **Fase 3 (Integración Completa):**
  - **Game Flow & 2P Co-op:** `SaveManager` (JSON local con récords por modo + `friendly_fire_pop`), `TitleScreen` (escena principal en `project.godot`), `PauseOverlay` (layer 20), `GameOverOverlay` (layer 21), soporte 2P simultáneo en `Player`/`PlayerVisual`/`GameManager`/`ClassicArena` con vidas independientes y toggle de Friendly Pop.
  - **Peligros Completos:** `StormCloud` anti-stall en `ClassicArena`, `LightningSpark` rebotador (Layer 7) y `WaterZone` con Pez Gigante en FSM de 3 fases (`IDLE -> TELEGRAPH -> LUNGE`, burbujas y salpicaduras).
  - **Modos Extra:** `BonusStage` cada 3 oleadas (4 tuberías, 20 globos, `+5000 PERFECT!`, 1P/2P) y `BalloonTrip` con `TripSpawner` justo (`>= 76 px` hueco libre), combos, burbujas slow-mo y overlays integrados.
  - **Audio Fase 3:** 3 nuevos streams procedurales en `SFXSynthesizer` (`&"thunder"`, `&"fish_leap"`, `&"bonus_clear"`) conectados a las 4 nuevas señales de `EventBus` (`lightning_spark_spawned`, `fish_attack_started`, `bonus_stage_finished`, `game_over_triggered`).

## Comando Listo para Jugar (PowerShell)
```powershell
& "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe" --path "C:\Users\ETCON-OPE\desktop\dev\juego"
```

## Controles Rápidos
- **P1:** `Flechas` o `A`/`D` (mover), `Espacio`/`Z`/`W`/`Arriba` (aletear), Gamepad 0.
- **P2:** `J`/`L` (mover), `I` o `/` (aletear), Gamepad 1.
- **Pausa / Reinicio:** `Esc` (pausa) / `R` (reiniciar).

## Qué Afinar en `src/resources/presets/player_flight.tres`
1. `flap_impulse_two_balloons` (`-115.0`) y `gravity_two_balloons` (`180.0`): definen qué tan "flotante" vs "reactivo" se siente cada aleteo.
2. `air_horizontal_drag` (`45.0`): controla cuánto derrapa el jugador en el aire al soltar la dirección.
3. `body_bounce_restitution` (`0.85`): regula qué tan elástico es el rebote cuerpo a cuerpo contra enemigos y compañeros.

## Resultados de Tests Headless (Fase 3 Integrada)
- **Comandos verificados:**
  ```powershell
  & "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . --import
  & "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . --quit
  & "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
  ```
- **Resultado:** **68/68 tests PASS (1478 asserts)** across **14 test scripts**, 0 errores, 0 warnings (`GUT_EXIT=0`).

## Fase 4: Exportación Web (HTML5) y GitHub Pages
- **Export Templates 4.8-stable:** Instalados en `%APPDATA%\Godot\export_templates\4.8.stable\` (`web_nothreads_release.zip`, `web_nothreads_debug.zip`).
- **`export_presets.cfg`:** Preset `"Web"` single-threaded (`variant/thread_support=false`), `html/canvas_resize_policy=2`, `html/focus_canvas_on_start=true`, excluyendo `addons/gut/*`, `tests/*` y `*.md`.
- **`project.godot`:** Activado `textures/vram_compression/import_etc2_astc=true` bajo `[rendering]` manteniendo `gl_compatibility`, las 7 Physics Layers y el Input Map intactos.
- **Ergonomía Web:** `PauseOverlay` acepta `P` además de `Esc` (`ui_cancel`) para pausar sin salir de pantalla completa en navegadores.
- **Workflow CI/CD:** `.github/workflows/deploy-pages.yml` descarga y cachea Godot `4.8-stable` Linux + Web templates, exporta `build/web/index.html` y publica en `github-pages` (`https://arferreiraf.github.io/juego/`).
- **Verificación Local:** Export Web exitoso (`index.html`, `index.js`, `index.wasm`, `index.pck`) y suite GUT `60/60` PASS (`1392` asserts, exit code `0`).

## Soporte Móvil Horizontal (Multitouch HTML5)
- **`TouchControls` (`src/ui/touch_controls.{gd,tscn}`):** `CanvasLayer` (capa 15) oculto en PC y activado automáticamente en dispositivos táctiles o al primer `InputEventScreenTouch`. Soporta multitouch simultáneo (`◀`/`▶` + `FLAP`), deslizamiento de pulgar izquierda/derecha sin despegarlo, botón de pausa `||`, y liberación segura de acciones (`Input.action_release`) al pausar, morir o salir de escena.
- **`OrientationGuard` (`src/ui/orientation_guard.{gd,tscn}`):** `CanvasLayer` (capa 30) que detecta orientación vertical en dispositivos táctiles, muestra `"ROTATE DEVICE TO LANDSCAPE"`, pausa la partida activa y reanuda limpiamente al girar a horizontal.
- **Integración & Menús:** Conectado en `ClassicArena`, `BalloonTrip`, `BonusStage` y `TitleScreen`; botones táctiles ampliados en `TitleScreen`, `PauseOverlay` y `GameOverOverlay`; CSS anti-zoom/anti-overscroll en `export_presets.cfg`.
- **Corrección HTML5 Móvil (Transformada, GUI Routing y Tap Ultracorto):**
  - **Causa raíz 1 (Doble transformada inversa):** `TouchControls._to_canvas_pos()` invertía `get_viewport().get_final_transform()` sobre `event.position`, pero en Godot 4 `_input(event)` ya entrega `InputEventScreenTouch`/`InputEventScreenDrag` en coordenadas de Viewport (`640x360`), encogiendo los toques hacia la esquina superior izquierda en pantallas móviles escaladas/pillarbox. Corregido convirtiendo directamente cada evento al espacio local de cada control (`DpadZone`, `LeftPad`, `RightPad`, `FlapPad`, `PausePad`) con `control.get_global_transform_with_canvas().affine_inverse() * event.position` y llamando `get_viewport().set_input_as_handled()`.
  - **Causa raíz 2 (Tap ultracorto en `FLAP`):** Un toque rápido (press + release entre ticks de 60 Hz) liberaba `p1_flap` antes de que `Player._physics_process()` leyera `Input.is_action_pressed("p1_flap")`. Corregido manteniendo `p1_flap` activo al menos 1 tick de física (`_flap_pending_release` + `call_deferred("_complete_deferred_flap_release")`).
  - **Causa raíz 3 (Higiene `mouse_filter` y feedback visual):** `OrientationGuard` ahora desactiva `Root.visible` y cambia `Root`/`Backdrop` a `MOUSE_FILTER_IGNORE` en horizontal, y `TouchControls` expande/ilumina los pads al instante al tocarlos.
