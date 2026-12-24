# Instrucciones para Claude (y cualquier IA) en este repositorio

Serie JB: una sola app Flutter (Windows + Android) con las secciones Trabajo, Gastos,
Presupuestos y Calendario (`lib/<sección>/`) y la pantalla general (`lib/serie/`).
Flutter no está instalado en las sesiones de Claude: todo se compila y se prueba en GitHub Actions.

## Ramas: NUNCA crear ramas nuevas

GitHub muestra el cartel amarillo «*rama* had recent pushes — Compare & pull request» cada vez
que se sube una rama que no es la principal. Javier no quiere verlo (dic 2026). Por eso:

- La rama principal del repositorio es **`revisar/inicio`**. Las revisiones se suben **ahí**, y
  nunca a ramas nuevas (`revisar/algo-nuevo`, `claude/…`, etc.).
- Flujo de cada cambio:
  1. Commits con asunto que empiece con «Revisión: …» (no salen en las notas de la versión).
  2. `git push origin HEAD:revisar/inicio` → corre «Revisar código» (pruebas + capturas en la rama
     `capturas-pruebas`, que sube el robot de Actions y no genera el cartel).
  3. Con todo en verde y las capturas revisadas: un commit vacío (`--allow-empty`) con el asunto
     en castellano que describe la versión, y
     `git -c push.negotiate=true push origin HEAD:main HEAD:revisar/inicio`.
  4. Esperar «Compilar app» y comprobar la versión nueva en Releases (APK + instalador).
- Antes de empezar, partir de lo último: `git fetch origin main` y trabajar encima de `origin/main`.
- No abrir pull requests.

## Datos

- Nunca subir datos reales de Javier ni de sus clientes (DNI, teléfono, mail, direcciones,
  respaldos). Las pruebas usan datos inventados.
- Nada de Mac / iPhone.
- Responder en castellano rioplatense.
