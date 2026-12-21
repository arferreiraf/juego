# session-context.c.md — Bitácora de Sesión Autónoma

## Estado Actual
- **Fase:** Fases 0, 1, 2, 3 y 4 (Mobile Viewport, Arte Retro-Moderno, Audio Chiptune 8-Bit e Integración Completa) completadas e integradas.
- **Fecha:** 2026-12-21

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

## Fase 4 (Polishing Integral: Móvil Full-Screen, Arte Retro-Moderno y Audio 8-Bit)
- **Viewport Móvil Expansivo & UI Arcade (`feat(mobile-ui)`):**
  - `project.godot` actualizado a `stretch/aspect="expand"` (conservando capas 1–7, autoloads e input map congelados) y `ResponsiveArenaCamera` (`src/components/responsive_arena_camera.gd`) centrada en `(320, 180)` para expandir el paisaje simétricamente en móviles 20:9/21.5:9 sin barras negras ni cambiar la física de `640x360`.
  - `TouchControls` rediseñado con anclaje full-rect, medallones circulares tipo arcade (`◀`/`▶`, `FLAP`, `||`) y nuevo botón de pantalla completa `⛶` (`FullscreenPad` + señal `fullscreen_toggled`).
  - `HUD` responsivo full-rect con mini globos de vidas procedurales (`LivesIcons`) y ocultación automática de `HintLabel` en modo táctil.
  - Overlays (`PauseOverlay`, `GameOverOverlay`, `OrientationGuard`) y `TitleScreen` con anclajes centrados y fondos full-rect para pantallas ultrawide.
- **Upgrade de Arte Retro-Moderno (`feat(art)`):**
  - `SceneryBackdrop2D` (`src/systems/scenery_backdrop_2d.gd`, `z_index = -50`, cobertura `x in [-360, 1000]`): cielos multi-stop, 2 capas parallax de nubes cúmulo esponjosas, montañas lejanas, islas con palmeras/pinos/faros, aurora, lluvia/relámpagos, tinte slow-mo y guías atmosféricas sutiles de wrap en `x = 0` y `x = 640`.
  - `PlatformVisual2D` (`src/components/platform_visual_2d.gd`, `z_index = -5`, solo visual): islas flotantes en relieve con follaje/flores/escarcha/musgo según tema, mampostería agrietada y roca escalonada inferior.
  - `PlayerVisual`, `EnemyVisual`, `BalloonVisual2D` y `WaterZone`: siluetas ~1.25x con contornos `#141824`, casco/gafas metálicas, bufanda articulada de 4 segmentos, 3 tiers de aviadores (Scout, Ace, Baron), globos en gota con doble brillo especular y 3 bandas animadas de olas en `[-360, 1000]`.
- **Audio Chiptune 8-Bit & Stingers (`feat(audio)`):**
  - `BgmSequencer` (`src/systems/bgm_sequencer.gd`): 4 pistas NES procedurales en loop de 4 canales (`THEME_TITLE`, `THEME_CLASSIC`, `THEME_BALLOON_TRIP`, `THEME_BONUS_STAGE`), modo tensión (`pitch_scale = 1.08`), ducking automático vía `EventBus`, auto-reanudación Web tras gesto de usuario y caché PCM sin leaks en `--quit`.
  - `SFXSynthesizer`: 14 efectos totales (+4 stingers: `wave_start`, `last_balloon_warning`, `fish_telegraph`, `game_over`), escalado de pitch por combo en pops (`+1` semitono hasta `+7`) y soporte de mute.
  - `SaveManager` & `PauseOverlay`: toggles persistentes `MUSIC: ON/OFF` y `SFX: ON/OFF` sincronizados en vivo con los grupos `bgm_sequencer` y `sfx_synthesizer`.
- **Integración Total (`feat(integration)`):**
  - Cableado completo de `ResponsiveArenaCamera`, `SceneryBackdrop2D`, `PlatformVisual2D` y `BgmSequencer` en `ClassicArena`, `BonusStage`, `BalloonTrip` y `TitleScreen`.
  - `VFXManager` ahora sacude `Camera2D.offset` cuando el target es una cámara (`ArenaCamera`), evitando la cancelación del shake y preservando `ClassicArena.position == Vector2.ZERO`.
  - **Verificación Headless (GUT v9.6.1):** `--import` exit 0, `--quit` exit 0 (0 errores, 0 warnings), GUT **15 scripts, 86/86 tests PASS, 1910 asserts, 0 errores, 0 warnings**.
- **Optimización Performance, Limpieza de Wrap y BGM Suave (`perf(render-audio)`):**
  - **Sin líneas verticales de wrap:** Eliminadas por completo las franjas/guías verticales translúcidas y rayitas en `x = 0` y `x = 640` en `SceneryBackdrop2D` (`are_wrap_guides_visible()` siempre `false`).
  - **Renderizado cacheado y ligero:** `SceneryBackdrop2D` dividido en capas cacheadas (`_StaticSkyLayer`, `_StaticTerrainLayer` dibujados una sola vez al cambiar de tema, `_CloudNode` opacos pre-mezclados que solo actualizan `position.x`, `_DynamicFxLayer` a ~20 Hz y `ColorRect` para slow-mo); `WaterZone` con buffers `PackedVector2Array` reutilizados, paso de `28–32 px` y throttling a 30 Hz en `IDLE`; `BalloonVisual2D`, `PlayerVisual` y `EnemyVisual` con LUTs trigonométricas estáticas, guard `if not visible: return` y throttling en reposo; `TouchControls` solo redibuja al cambiar visibilidad o estado táctil.
  - **Música 8-bit con silencios reales:** `BgmSequencer` en `BASE_VOLUME_DB = -16.0` (punto medio equilibrado), `TENSION_PITCH_SCALE = 1.045`, notas staccato/plucked suaves (`22050 Hz` en caché estática PCM) y silencios explícitos incluyendo pausa de cierre al final de cada bucle.
  - **Cero redibujado continuo en agua, nubes y lluvia (`perf(web)`):**
    - `WaterZone` dibuja la superficie y crestas de espuma estáticamente una sola vez; el pez gigante (`TELEGRAPH`/`LUNGE`) y salpicaduras se aíslan en `_FishFxLayer` (oculto y sin `_process()` en `IDLE`).
    - `SceneryBackdrop2D` renderiza cielo, estrellas/brillos y 7 nubes en `[-320, 960]` en capas estáticas cacheadas con `set_process(false)` en temas sin tormenta; en tormenta usa 2 paneles `draw_multiline()` pre-dibujados desplazados por transformada y `ColorRect` para relámpagos (0 `queue_redraw()` por frame).
    - `VFXManager` limitado a `MAX_PARTICLES = 40`, `MAX_BUBBLES = 16` y `set_process(false)` cuando está inactivo.
  - **Verificación:** `--quit` exit `0`, GUT **15 scripts, 87/87 tests PASS, 1938 asserts, 0 errores, 0 warnings**, export Web exit `0`.
- **Eliminación de Cuello de Botella WebGL 2.0 Single-Threaded (`perf(webgl)`):**
  - **Auditoría de `_draw()` / `queue_redraw()` / `_process()`:** Se identificaron como culpables por frame: ausencia de `window/dpi/allow_hidpi.web=false` en `project.godot`; `BalloonVisual2D` re-triangulado en cada frame dentro de `PlayerVisual`/`EnemyVisual`; `PlayerVisual` y `EnemyVisual` llamando `queue_redraw()` continuamente; `MirrorVisual` en `ScreenWrap2D` sin `set_process(false)` en el centro; `HUD` reescribiendo `Label.text` y redibujando vidas en cada frame sin dirty-checking; y `StormCloud`, `LightningSpark` y `FlipperBumper` llamando `queue_redraw()` continuo. (`SceneryBackdrop2D`, `PlatformVisual2D`, `WaterZone`, `VFXManager` y `TouchControls` ya estaban limpios con `0` usos de `antialiased = true`).
  - **Web HiDPI off (`project.godot`):** Agregado `window/dpi/allow_hidpi.web=false` bajo `[display]` sin alterar `640x360`, `canvas_items`, `expand`, capas físicas ni Input Map.
  - **Globos cacheados y pose discreta (`BalloonVisual2D`, `PlayerVisual`, `EnemyVisual`, `ScreenWrap2D`):** `BalloonVisual2D` ahora es un `Node2D` estático (`set_process(false)`) animado vía transformadas GPU (`apply_float_transform()`), con LUTs reducidas (`10/8/8`). `PlayerVisual` y `EnemyVisual` cuantizan su redraw a una clave discreta (~10 Hz) llamando `queue_redraw()` solo al cambiar `_compute_pose_key()`, simplifican detalles chicos a `draw_rect` y mantienen `MirrorVisual` oculto y con `set_process(false)` en el centro de la arena.
  - **Higiene de `_process()` en `HUD` y peligros (`StormCloud`, `LightningSpark`, `FlipperBumper`):** Dirty-checking estricto en `HUD` (solo actualiza texto/vidas al cambiar valor); `StormCloud`, `LightningSpark` y `FlipperBumper` usan hijos estáticos `Node2D` animados por `visible`/`modulate`/`scale`/`rotation` con `0` `queue_redraw()` por frame.
  - **Diagnóstico FPS opcional (`PauseOverlay`):** Toggle `SHOW FPS: OFF/ON` (índice 5, atajo `F3`, apagado por defecto) con actualización a 2 Hz y `set_process(false)` cuando está en `OFF`.
  - **Verificación:** `--quit` exit `0`, GUT **15 scripts, 90/90 tests PASS, 1961 asserts, 0 errores, 0 warnings**, export Web (`build/web/index.html`) exit `0`.
- **Movimiento Zero-Redraw de Nubes/Olas y BGM Frenética en Balloon Trip (`feat(polish)`):**
  - **Nubes en 2 tiras paralelas (`SceneryBackdrop2D`):** 7 nubes cúmulo opacas pre-dibujadas una sola vez en `FarCloudStrip` (`6 px/s`) y `NearCloudStrip` (`13 px/s`) con período `1480 px` y wrap por `fposmod` en `position.x` (`0` llamadas a `queue_redraw()` en `_process()`).
  - **Oleaje animado sin redibujado (`WaterZone`):** base estática en `[-424, 1064]` y 2 bandas periódicas (`WaveBackLayer` a `-18 px/s` y `WaveForeLayer` a `+26 px/s`, `WAVE_PERIOD = 64 px`, rango `[-448, 1088]`) animadas solo por `position.x` y sutil vaivén `position.y` (`±1.0–1.35 px`), manteniendo `_FishFxLayer` oculto y sin `_process()` en `IDLE`.
  - **BGM `BALLOON_TRIP` frenética (`BgmSequencer`):** nuevo tema en Mi menor a `164 BPM` (`BPM_BALLOON_TRIP`), bajo triángulo en octavas rápidas, arpegios de pulso 25% y percusión rítmica, manteniendo `BASE_VOLUME_DB = -16.0`, `22050 Hz` y caché `_shared_pcm_cache`.
  - **Verificación:** `--quit` exit `0`, GUT **15 scripts, 90/90 tests PASS, 1991 asserts, 0 errores, 0 warnings**, export Web (`build/web/index.html`) exit `0`.
