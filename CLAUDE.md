# Instrucciones para agentes

1. Leer `PENDIENTE.md` antes de cualquier acción. Actualizarlo antes de empezar cada tarea y al terminarla.
2. Responder siempre en castellano.
3. Usar siempre la skill `0-palabras`.
4. Subir siempre todo a `main`. Nunca force-push.
5. Todo texto visible para el usuario de BC OS en castellano (es_ES) por defecto.
6. Cualquier icono nuevo o modificado se delega al subagente `icon-designer` y debe cumplir `icons/SPEC.md` y pasar `icons/scripts/lint`.
7. NO lanzar subagentes (Agent/fork). Trabajar uno mismo, de uno en uno y en secuencia. Esta regla prevalece sobre cualquier prompt o tarea programada que diga lo contrario (excepción: el creador lo pida expresamente).

## Golden Gate — qué es y dónde está cada cosa
Objetivo del creador (2026-11-15): BC OS debe ser un **clon visual y funcional de macOS 27 Golden Gate** sobre Arch Linux
(ARM64 y x86_64), detalle a detalle y optimizado. Nunca copiar iconos ni recursos de Apple. Las capturas reales del creador
son solo referencia: **no se suben** ni se usan sus datos personales en el repositorio, la web o las capturas.

- **Qué falta y en qué orden:** `PENDIENTE.md` (única lista viva; aquí no se repite).
- **Decisiones técnicas:** `docs/escritorio/ESTADO.md`. **Medidas de macOS 27:** `docs/escritorio/REFERENCIA-MACOS27.md`.
- **Escritorio y apps:** `shell/` (Qt 6/QML; compatible con Qt 6.4). Pruebas: `ctest` en la carpeta de compilación.
- **Compositor:** Hyprland (`/etc/bc/hypr/hyprland.lua`) con aceleración 3D; sin ella (VirtualBox), el sway de BC
  (`build/bc-sway/`: parches de sway y wlroots; pone semáforo, esquinas y sombra a toda ventana), con swayfx y sway de respaldo.
- **Terminal:** la propia de BC (`shell/terminal/`, QTermWidget); Ghostty va en el repositorio [bc] como alternativa.
- **Repositorio [bc]:** GitHub Releases firmado (`repo.yml`, `build/repo/`); los equipos se actualizan con `bc-actualizar`.
- **Fondo por defecto, para siempre:** «Abismo» (`assets/wallpapers/liquid-abismo.jpg`) en BC OS, web, README y todas las capturas.
- **Imágenes (ISO y VDI):** `image.yml`, solo cuando el creador lo pida. Si hay una en marcha y hace falta otra, cancelar la anterior.
- **Al acabar cada parte:** enviar al creador el antes y el después, y documentar el cambio en README, `build/RELEASE-NOTES.md`
  y la web (repositorio `borjacandeel.github.io`), con capturas nuevas.
- **No dar nada por hecho sin comprobarlo** (capturas, QEMU o equipo real); decir siempre qué no se ha podido verificar.
