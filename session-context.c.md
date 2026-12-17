# session-context.c.md — Bitácora de Sesión Autónoma

## Estado Actual
- **Fase:** Hito 3 completado. Iniciando Hito 4 (Prototipo Jugable Fase 1).
- **Fecha:** 2026-12-17

## Entorno / Rutas Instaladas (Godot 4)
- **Versión Godot 4:** `4.8.stable.official.6b1d9928d` (`4.8`)
- **Binario Consola (Headless/CI):** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe`
- **Binario GUI (Ventana):** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe`
- **PATH de Usuario:** Actualizado con `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4`.
- **Framework de Tests:** GUT `v9.6.1` en `res://addons/gut/`.

## Hitos Completados
- [x] **Hito 0:** Instalación desatendida de Godot `4.8-stable` (win64 estándar, sin mono) fuera del repositorio y verificada con `--version`.
- [x] **Hito 1:** Repositorio Git, remoto `origin` (`https://github.com/arferreiraf/juego.git`) y documentación base.
- [x] **Hito 2:** Proyecto Godot 4 base (`project.godot`), `EventBus`, `GameManager` y harness de tests headless (GUT v9.6.1).
- [x] **Hito 3:** Núcleo de física arcade (`FlightConfig`, `FlightMotor2D`), `ScreenWrap2D` y zonas de combate (`BalloonHurtbox`, `FeetHitbox`).
- [ ] **Hito 4:** Prototipo jugable Fase 1 (Jugador, Enemigo FSM, Agua/Pez, Arena Clásica, HUD).
- [ ] **Hito 5:** Verificación final, sincronización GitHub y handoff matutino.

## Decisiones de Diseño / Defaults Tomados
- Se instaló Godot `4.8-stable` estándar desde GitHub Releases en `$env:LOCALAPPDATA\Programs\Godot4`.
- Se configuró `git config user.name` (`arferreiraf`) y `user.email` (`arferreiraf@users.noreply.github.com`) localmente en el repositorio.
- GUT `v9.6.1` funcionó nativamente en Godot `4.8.0` headless sin necesidad de Plan B.
- `FlightConfig` incluye los 19 parámetros calibrados de `<initial_flight_calibration>` más `terminal_fall_no_balloons` y los parámetros de `INFLATE`/`PARACHUTE`/`LANDED`/IA en `.tres`.

## Estado de Push a GitHub
- Hitos 1 y 2 pusheados exitosamente a `origin/main`.

## Resultados de Tests
- Hito 3 Suite (`tests/unit/`): **12/12 passed (53 asserts)** en `0.408s` (`test_smoke`, `test_flight_motor`, `test_screen_wrap`, `test_combat_zones`).

## Próximos Pasos Exactos
1. Construir `Player`, `Enemy` (FSM), `WaterZone`, `ClassicArena`, `HUD` y tests de integración (Hito 4).
