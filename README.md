<p align="center">
  <img src="docs/icono.png" width="128" alt="Icono de Pulso">
</p>

<h1 align="center">Pulso</h1>

<p align="center">
  <b>El pulso de tu Mac, en la barra de menús.</b><br>
  CPU, memoria, red, disco y batería de un vistazo, y qué app está frenando tu Mac.
</p>

<p align="center">
  <a href="https://github.com/caraya05/pulso/releases/latest/download/Pulso.zip"><b>⬇︎ Descargar Pulso para Mac</b></a>
  · macOS 26 o posterior · Apple silicon e Intel · Gratis y de código abierto
</p>

<p align="center">
  <a href="https://github.com/caraya05/pulso/releases/latest"><img src="https://img.shields.io/github/v/release/caraya05/pulso?label=versi%C3%B3n&color=orange" alt="Versión"></a>
  <a href="https://github.com/caraya05/pulso/releases"><img src="https://img.shields.io/github/downloads/caraya05/pulso/total?label=descargas" alt="Descargas"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26 o posterior">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-blue" alt="Licencia MIT"></a>
</p>

<p align="center">
  <img src="docs/hero.png" width="560" alt="Pulso en la barra de menús, con su panel abierto: gráficos de CPU, memoria, red y disco, GPU, salud de la batería y las apps que más gastan">
</p>

---

## Qué hace

- **En la barra de menús**, siempre a la vista: CPU y memoria. Si quieres, también la velocidad de la red (subida y bajada) y el espacio libre del disco. Tú eliges qué se muestra.
- **Un clic y ves todo**, con gráficos del último minuto, los últimos 10 minutos o la última hora:
  - **CPU**: uso total, lo que gastan las apps y el sistema, y una barra por cada núcleo.
  - **Memoria**: cuánta se usa, la **presión de memoria** (normal, alta o crítica, en color) y el swap.
  - **Red**: bajada y subida por Wi‑Fi y Ethernet.
  - **Disco**: espacio libre, y lo que lee y escribe en cada momento.
  - **Batería**: porcentaje, si está cargando y cuánto le queda.
  - **Temperatura**: el aviso térmico de macOS (normal, templado, caliente o muy caliente).
  - **GPU**: cuánto trabaja la tarjeta gráfica. También puedes ponerla en la barra de menús.
  - **Salud de la batería**: la capacidad que le queda comparada con la de fábrica, y los ciclos de carga.
- **Te avisa cuando algo va mal**, con una notificación que dice qué app es la culpable:
  - la CPU lleva varios minutos al máximo,
  - la memoria está al límite,
  - el disco está casi lleno,
  - la batería está baja.
  Cada aviso se activa o desactiva en los ajustes, y no se repite a cada rato.
- **Animado y suave**: los gráficos se deslizan hacia la izquierda cuando llega cada dato nuevo (sin saltos, también cuando cambia la escala), las cifras de los números ruedan al cambiar, las barras de los núcleos suben y bajan suaves, la lista se reordena con una animación y el latido del logo se dibuja al abrir el panel. Si tienes activado *Reducir movimiento* en Accesibilidad, no anima.
- **Lo que más gasta**: las apps que más CPU o memoria usan, con sus procesos ayudantes sumados. Por ejemplo, las 14 pestañas y ayudantes de un navegador cuentan como una sola app.
  - Pasa el ratón por encima y salen los botones **Cerrar** y **Forzar** (con confirmación).
  - Con clic derecho también puedes mostrarla en el Finder.
- **Gasta muy poco**: alrededor del 1 % de un núcleo con el panel cerrado. Las apps solo se miden mientras el panel está abierto, y los gráficos, los números y las barras los anima macOS con Core Animation, sin gastar procesador de Pulso.
- **Sin icono en el Dock**. Si la muesca de la pantalla tapa el icono de la barra, abre Pulso desde Spotlight o Launchpad y el panel sale en una ventana.
- **Arrastra el panel** para dejarlo flotando como ventana mientras trabajas.
- Opción de **abrirse al iniciar sesión**.

Alternativa gratuita a iStat Menus y a otros monitores de pago.

## Instalación

1. [Descarga **Pulso.zip**](https://github.com/caraya05/pulso/releases/latest/download/Pulso.zip) y ábrelo.
2. Arrastra **Pulso** a **Aplicaciones**.
3. **La primera vez**, macOS dirá que no puede comprobar la app (no está firmada con una cuenta de pago de Apple). Ve a **Ajustes del Sistema › Privacidad y seguridad** y pulsa **«Abrir igualmente»**. O en el Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Pulso.app
   ```
4. Busca el icono en la **barra de menús**, arriba a la derecha. Clic izquierdo abre el panel; clic derecho abre un menú con Ajustes y Salir.

## Privacidad

Lee los mismos contadores que el Monitor de Actividad. El único permiso que pide es el de **notificaciones**, para los avisos (si los desactivas todos, no lo pide). Nada sale de tu Mac: sin internet, sin cuentas, sin estadísticas.

## Preguntas frecuentes

- **¿Por qué macOS dice que no puede comprobar la app?** Porque no está firmada con una cuenta de desarrollador de pago de Apple (cuesta 99 $ al año). El código está aquí, a la vista. Ábrela una vez con «Abrir igualmente» (ver arriba) y no vuelve a preguntar.
- **¿Cómo la actualizo?** Descarga la versión nueva y reemplaza la app en **Aplicaciones**. Tus ajustes se conservan.
- **¿Cómo la desinstalo?** Haz clic derecho en el icono de la barra, pulsa **Salir de Pulso** y arrástrala a la Papelera.
- **No veo el icono en la barra de menús.** Si tienes muchos iconos, la muesca de la pantalla puede taparlo. Desactiva alguno de los datos en ⚙︎ para que ocupe menos, o abre Pulso desde Spotlight: el panel sale en una ventana. Revisa también **Ajustes del Sistema › Barra de menús**, por si está oculto.
- **¿Por qué la memoria está casi llena?** Es normal: macOS usa la memoria libre para ir más rápido. Fíjate en la **presión de memoria**: si está en normal, todo va bien aunque el porcentaje sea alto.
- **¿Por qué no muestra la temperatura en grados?** macOS no deja leer los sensores sin permisos especiales. Pulso muestra el aviso térmico del propio macOS: cuando sube, el Mac baja la velocidad para enfriarse.
- **¿Por qué no salen procesos como WindowServer?** Pulso muestra tus apps y procesos. Los del sistema los protege macOS, y los puedes ver en el Monitor de Actividad (hay un botón en el panel).
- **¿El porcentaje de cada app es igual que en el Monitor de Actividad?** Allí el 100 % es un núcleo, así que una app puede pasar del 100 %. En Pulso el 100 % es todo el Mac, y la suma de las apps coincide con el gráfico de CPU.

## Compilar desde el código

```bash
xcode-select --install
git clone https://github.com/caraya05/pulso.git
cd pulso
./compilar.sh
open build/Pulso.app
```

Al subir cambios a `main`, GitHub compila la app y, si la versión de `Info.plist` es nueva, publica esa versión con el `.zip` listo para descargar ([`publicar.yml`](.github/workflows/publicar.yml)). Si activas el hook con `git config core.hooksPath .githooks`, cada `git push` además la compila e instala en `/Applications`.

## Más apps de la misma familia

Todas gratis, de código abierto y sin enviar nada a internet.

| | | |
|---|---|---|
| <img src="https://raw.githubusercontent.com/caraya05/faro/main/docs/icono.png" width="40" alt=""> | [**Faro**](https://github.com/caraya05/faro) | Avisos a pantalla completa que no se te escapan. |
| <img src="https://raw.githubusercontent.com/caraya05/barrido/main/docs/icono.png" width="40" alt=""> | [**Barrido**](https://github.com/caraya05/barrido) | Desinstala apps del todo, con los archivos que dejan escondidos. |
| <img src="https://raw.githubusercontent.com/caraya05/transforma/main/docs/icono.png" width="40" alt=""> | [**Transforma**](https://github.com/caraya05/transforma) | Convierte fotos, vídeos y audio arrastrando y soltando. |
| <img src="https://raw.githubusercontent.com/caraya05/folio/main/docs/icono.png" width="40" alt=""> | [**Folio**](https://github.com/caraya05/folio) | Une, ordena, firma y comprime PDFs. |
| <img src="https://raw.githubusercontent.com/caraya05/burbuja/main/docs/icono.png" width="40" alt=""> | [**Burbuja**](https://github.com/caraya05/burbuja) | Graba tu pantalla con tu cámara en una burbuja. |

## Desarrollador

<table>
  <tr>
    <td><img src="docs/desarrollador.png" width="72" alt="caraya05"></td>
    <td>
      <b>Creado por <a href="https://github.com/caraya05">caraya05</a></b><br>
      Apps nativas para Mac, gratuitas, de código abierto y sin rastreo.
    </td>
  </tr>
</table>

## Licencia

[MIT](LICENSE).

---

<details>
<summary><b>English</b></summary>

**Pulso** is a lightweight menu bar system monitor for macOS: CPU (total, user/system, per core), memory (used, pressure, swap), network up/down, disk free space and read/write, battery (with health and cycle count), GPU usage and macOS thermal state, with graphs for the last minute, 10 minutes or hour. It lists the apps using the most CPU or memory (helpers grouped into their app) and lets you quit or force quit them. Optional notifications warn you when the CPU stays maxed out, memory pressure is critical, the disk is almost full or the battery is low, naming the app to blame. Only the notifications permission is needed, no network, no tracking; about 1% of one core while idle. macOS 26+, universal. [Download](https://github.com/caraya05/pulso/releases/latest/download/Pulso.zip). MIT license.

</details>
