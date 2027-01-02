# VOTsidian

**Agenda personal para macOS sobre notas Markdown.** Tareas, calendario, hábitos, notas, salud y casa en una sola app nativa. Todo se guarda como archivos `.md` en una carpeta tuya.

![macOS 27+](https://img.shields.io/badge/macOS-27%2B-black)
![Swift 6.4](https://img.shields.io/badge/Swift-6.4-orange)

- **Tus datos, en texto plano.** No hay base de datos ni formato propio. Cada pantalla lee y escribe notas Markdown que puedes abrir con cualquier editor.
- **Compatible con Obsidian.** Usa los mismos enlaces (`[[Nota]]`), propiedades YAML y tareas del plugin Tasks. Puedes usar las dos apps a la vez sobre la misma carpeta.
- **Privada.** No hay cuentas, servidores ni analítica, y la app no hace peticiones de red. La sincronización de las notas, si la quieres, la pone iCloud Drive o la carpeta que elijas. Solo pide acceso a Calendarios si activas la sincronización con Calendar, y entonces solo toca su propio calendario.
- **Poco que rellenar.** Lo de cada día se apunta en un clic o con una frase; no hay cuestionarios ni presupuestos que mantener.
- **Modular.** Activa solo lo que vas a usar. Cada módulo crea su nota con un formato documentado en la [guía](GUIA.md).

![Las 10 plantillas de ejemplo; las que llevan gráfica, con datos de ejemplo](docs/plantillas.jpg)

## Contenido

- [Requisitos](#requisitos)
- [Instalación](#instalación)
- [Primeros pasos](#primeros-pasos)
- [Funciones](#funciones)
- [Módulos](#módulos)
- [Atajos de teclado](#atajos-de-teclado)
- [Tus datos](#tus-datos)
- [Desarrollo](#desarrollo)

## Requisitos

- macOS 27 o posterior.
- Para compilar: Xcode 27.1 o las herramientas de línea de comandos con Swift 6.4.

## Instalación

**Desde una release.** Cuando haya versiones publicadas, descarga el `.dmg` de [Releases](https://github.com/VictorOrts/VOTsidian/releases) y arrastra la app a Aplicaciones. Si esa versión no está notarizada, macOS la bloquea la primera vez: intenta abrirla, cierra el aviso y ve a **Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente**.

**Desde el código.**

```bash
git clone https://github.com/VictorOrts/VOTsidian.git
cd VOTsidian
./scripts/build-app.sh       # crea la app y la instala en /Applications (INSTALL=0: solo build/VOTsidian.app)
open /Applications/VOTsidian.app
```

Para probar sin empaquetar, `swift run VOTsidian`. Las notificaciones de macOS solo funcionan en la app empaquetada.

## Primeros pasos

1. Al abrir la app por primera vez sale el asistente **Empecemos**.
2. Elige la carpeta de notas: por defecto `iCloud Drive/VOTsidian`, o una que ya tengas, como tu vault de Obsidian.
3. Marca los módulos que quieres. La app crea una nota por módulo y no toca las que ya existen.

Los módulos que lleguen en una actualización quedan ocultos en una carpeta ya configurada, y la app avisa: los activas cuando quieras en **Ajustes → Módulos**.

Todo se cambia después en **Ajustes → Módulos**. La [guía](GUIA.md) explica el formato de cada nota, por si prefieres escribirlas a mano.

## Funciones

### Organización

| Función | Qué hace |
|---|---|
| **Inicio** | Lo que pide atención y una tarjeta por módulo. «Personalizar» reordena y oculta las tarjetas. La tarjeta «Hoy» solo sale si ocultas el panel Hoy. |
| **Panel Hoy** (⌥⌘0) | A la derecha de todas las pantallas: el mes en pequeño con un punto por tipo de evento, lo del día que elijas (con lo vencido, si es hoy), tareas que se marcan con un clic, un campo para añadir y lo de los tres días siguientes. Los enlaces a notas se abren en su pestaña «Nota», sin salir de la pantalla. En una ventana estrecha, en Calendario (que tiene su propio panel), en Mi día (que ya es el día entero) y en Lienzo se esconde solo. A medianoche pasa solo al día nuevo. |
| **Agenda** | Mi día, Planificar semana y Tareas en una sola entrada, con «Día · Semana · Lista» arriba. |
| **Mi día** (Día) | El día por horas: arrastra las tareas sin hora (o las que no tienen fecha, en la lista de la izquierda) a una franja, estira un bloque para cambiar lo que dura y mira si te pasas de las horas que quieres trabajar. «Repartir» (si hay tareas sin hora) las coloca solas en los huecos, y «Empezar el día» repasa lo de ayer, lo de hoy y lo que viene. |
| **Planificar semana** (Semana) | Tablero de lunes a domingo para repartir las tareas arrastrándolas. |
| **Tareas** (Lista) | Con subtareas, selección múltiple y búsqueda también en las completadas. Fecha, hora, duración, prioridad y repetición («cada mes», «cada 2 semanas»), escritas en lenguaje natural: «llamar al dentista el viernes a las 17:30», «reunión mañana de 10 a 11:30». Arrastra una tarea a «Hoy», «Mañana», «El lunes», «En una semana» o «Sin fecha» para cambiarle la fecha. |
| **Enfoque** | Con el botón derecho en una tarea, «Empezar enfoque»: una cuenta atrás en la barra de arriba (lo que dura la tarea, o 25 minutos) que suena al acabar. Un clic la para. |
| **Calendario** | Tareas, citas, eventos, cumpleaños, medicación y caducidades, por mes o por semana con horas, con la nota del día (un icono marca los días que tienen algo escrito). Un clic en un evento abre su ficha en el panel para editarlo; el panel se pliega para ver la rejilla más ancha y, si la ventana es estrecha, va encima de la rejilla. |
| **Hábitos** | La semana en una rejilla: un clic marca un día y la letra del día, todos los hábitos. También se marcan en el panel Hoy, Inicio, la barra de menús y «Cerrar el día», con «Todos hechos hoy». La nota de cada semana se crea sola. Cumplimiento, racha, las últimas semanas y el año entero, un cuadro por día, sin nada que escribir. |
| **Resumen del mes** | Peso, tomas, hábitos y tareas hechas del mes, calculado solo y comparado con el mes anterior. |
| **Empezar y Cerrar el día** | Planificar por la mañana y repasar lo pendiente por la noche. |
| **Proyectos** | Lista o tablero, con las tareas de cada proyecto y un campo para añadirle más. |
| **Captura rápida** (⇧⌘N) | «Libre»: escribe una frase («dentista el viernes a las 17:30», «peso 101,2», «compra leche y pan») y, antes de guardar, enseña lo que ha entendido y en qué nota irá. Las pestañas Tarea, Peso, Toma e Idea siguen para lo concreto. Todos los campos de añadir tareas enseñan igual lo que van a guardar. |
| **Navegación** | Atrás y adelante (⌘[ y ⌘]), la sección de la pantalla bajo el título, y buscar, añadir y el panel Hoy en la barra de arriba. En la barra lateral, «Fijadas» (botón derecho → «Fijar arriba») y las tres últimas notas abiertas. «Abrir en otra ventana», con el botón derecho en una pantalla, y «Otra ventana» en una nota, para tener dos cosas a la vista. |
| **Barra de menús** | Tareas, hábitos y tomas de hoy, y añadir tareas sin abrir la ventana. |
| **Siri y Atajos** | «Añade una tarea en VOTsidian», «Apunta en VOTsidian» (lo mismo que la captura rápida), «Qué tengo el miércoles en VOTsidian», «Avisos de VOTsidian» y «Abre Peso en VOTsidian». Las mismas acciones, en la app Atajos. |
| **Avisos** | Lista por urgencia con botón para resolver cada aviso. También en un calendario propio «VOTsidian» de Calendar que la app mantiene al día sola (opcional y sin duplicados), como archivo `.ics` o como notificaciones de macOS, con botones para marcar la tarea o la toma, o aplazarla, sin abrir la app. |

### Notas

| Función | Qué hace |
|---|---|
| **Editor** | Pestañas, guardado automático, sugerencias al escribir `[[` y `#`, notas fijadas, índice para saltar a un título, buscar y reemplazar en la nota (⌘F), líneas que se convierten en tareas con fecha y exportación a PDF. Si la nota cambia fuera de la app mientras la editas, avisa en vez de pisarla. |
| **Enlaces e incrustados** | `![[Nota]]`, `![[Nota#Sección]]` y `![[foto.png]]`. «Enlazada desde» muestra la línea que enlaza, con vista previa. |
| **Plantillas** | 10 de ejemplo (Reunión, Idea, Lectura, Viaje, Receta, Película o serie, Entrenamiento, Comparar opciones, Curso y Meta de ahorro). Pueden hacer preguntas al crear la nota y sugerir carpeta. |
| **Gráficas** | Un bloque `grafica` dibuja una tabla de la nota en línea, barras, área, puntos o tarta. |
| **Búsqueda** (⌘K) | Notas, tareas y pantallas, con sinónimos y filtros (`#etiqueta`, `carpeta:casa`, `tipo:evento`, «el viernes»). |
| **Órdenes rápidas** (⌘K) | `peso 105,5`, `dormí 7,5`, `pinchazo hoy`, `tarea … el viernes`, `cita dentista el 29/10 a las 17:30`, `cintura 98`, `compra leche y pan`. |
| **Lienzo** | Pizarra libre con tarjetas de texto, notas, enlaces y grupos colocados a mano y unidos con flechas. Se guarda como `.canvas`, el formato abierto de Obsidian, y abre los lienzos que ya tengas. |
| **Bases, Grafo y Enlaces rotos** | Las notas de un mismo tipo en tabla editable, calendario (por una propiedad de fecha) o tablero (por estado u otra propiedad), arrastrando para cambiar la fecha o la columna; con filtros y vistas guardadas, mapa de enlaces y sugerencias para arreglar, o quitar, los enlaces que no llevan a nada. |

## Módulos

Cada módulo es opcional y se activa o desactiva en **Ajustes → Módulos**. Los ocultos no muestran pantallas, tarjetas, avisos ni eventos en el calendario.

| Módulo | Lo principal |
|---|---|
| **Peso y medidas** | El peso de hoy se apunta desde su tarjeta de Inicio. Al completar «Pesarse» o «Medir cintura» se pide el número, y al apuntarlo antes la tarea se marca sola. Tendencia suavizada, ritmo de 4 y 2 meses, fecha estimada de llegada al objetivo (para bajar o para subir), hitos, medidas corporales, fotos de progreso y correlaciones con la dosis y el sueño. |
| **Plan nutricional** | Calorías y macros diarios y reparto por comidas. |
| **Medicación** | Varios medicamentos a la vez: pastillas diarias con una casilla por toma, inyecciones cada N días con la zona alternada y tomas cuando hace falta. Avisos por medicamento y hora y cumplimiento de 30 días. |
| **Salud y médicos** | Próximas citas con hora (aviso el día antes y una hora antes), tratamientos, análisis en PDF, notas de cada visita y un resumen para llevar a la consulta. |
| **Casa** | Reformas y compras en lista o tablero, electrodomésticos con garantía y mantenimiento sugerido según tus aparatos. |
| **Lista de la compra** | Lista por secciones con casillas, también desde ⌘K; cada artículo va solo a su sección. El menú de la semana se edita ahí, con los platos que ya has usado a un clic. Se completa con el menú de la semana: los ingredientes de cada plato que no estén ya en la lista, con en cuántas comidas salen. |
| **Ropa** | Lo que quieres comprar, con precio, prioridad y estado. |
| **Mascota** | Ficha, visitas y vacunas con aviso de la próxima. |
| **Personas** | Cumpleaños y última vez que hablasteis. |
| **Documentos** | Caducidades de DNI, pasaporte, seguros… con aviso 30 días antes. Solo la referencia, nunca el documento. |
| **Renta** | Los gastos, facturas y papeles de cada año para la declaración. Se apuntan con una frase («derrama tejado 180,43 en 4 cuotas»), las cuotas se reparten solas y los importes que escribas en la nota del día se añaden con un clic. Las cuotas salen en el Calendario y avisa de lo que apuntaste el año pasado y falta en este. Resumen por categorías para copiar. No calcula impuestos. |

Las versiones anteriores tenían además Finanzas y gastos, Suscripciones, Préstamos, Vehículo, Viajes, Lecturas, Trámites y Objetivos. Se quitaron porque daban más trabajo del que ahorraban. Sus notas no se borran: siguen en tu carpeta y se abren desde Notas, y lo que tenga fecha se puede llevar como tarea.

## Atajos de teclado

| Atajo | Acción |
|---|---|
| ⌘K | Buscar y órdenes rápidas |
| ⇧⌘N | Captura rápida |
| ⌘1 | Inicio |
| ⌘2 … ⌘9 | Las pantallas fijadas, en su orden (menú «Ir a»): no cambian al ocultar módulos |
| ⌘[ / ⌘] | Atrás / adelante |
| ⌥⌘0 | Mostrar u ocultar el panel Hoy |
| ⌘F | Buscar y reemplazar en la nota abierta |
| ⌘S | Guardar la nota |
| ⌘Z | En el editor, deshacer lo escrito en esa nota |
| ⌥⌘Z | Deshacer el último cambio de la app |
| ⌘T / ⌘W | Nueva pestaña / cerrar pestaña en Notas |

## Tus datos

- **Copias automáticas.** Antes del primer cambio de cada día se copia la carpeta entera (un clon APFS: unos milisegundos y sin ocupar espacio hasta que algo cambia). Se guardan las últimas 14, fuera de iCloud, y se pueden cifrar con una contraseña guardada en el Llavero. La app avisa si una copia falla o la última es antigua.
- **Deshacer.** Cualquier cambio hecho desde la app se deshace con ⌥⌘Z, también los que tocan varias notas a la vez.
- **Recuperar.** El historial de una nota restaura versiones anteriores. También se puede restaurar una copia entera; antes, la app guarda el estado actual.
- **iCloud.** Avisa de notas duplicadas por conflicto y de archivos que aún no se han descargado.
- **Diagnóstico.** Los errores al guardar, las copias, iCloud y la sincronización con Calendar quedan en el registro del sistema (Consola.app, subsistema `com.votsidian.app`), sin el contenido de las notas.
- **Exportar.** Resumen del año en PDF, datos en CSV (un archivo por módulo) y todas las notas en `.zip`.

## Desarrollo

Paquete de Swift sin dependencias externas: SwiftUI, Swift Charts y AppKit.

```text
Sources/VOTsidian/    la app, en carpetas:
  App/                arranque, ventana, barra lateral, ⌘K y Ajustes
  Store/              estado, lectura y escritura de la carpeta, deshacer, copias y módulos
  Formato/            leer y transformar notas (Parse, Edit, Markdown, fechas): lo puro, lo que se testea
  UI/                 componentes compartidos
  Planificacion/      Inicio, Mi día, Tareas, Calendario, hábitos y proyectos
  Avisos/             avisos, notificaciones y Calendar
  Conocimiento/       Notas, Bases, Grafo, Enlaces y Lienzo
  Modulos/            Cuerpo y Hogar: el modelo (X.swift) y la pantalla (XView.swift) de cada módulo
Tests/VOTsidianTests/ tests con Swift Testing sobre carpetas temporales
scripts/              build-app.sh (empaqueta y firma) y make-icon.swift (genera el icono)
```

```bash
swift test                                                            # todos los tests
VAULT_COPY=/ruta/a/tus/notas swift test                               # además, sobre una copia de tus notas
VOT_SHOTS=/carpeta VAULT_COPY=/ruta swift test --filter screenshots   # capturas de cada pantalla, en claro y oscuro
VOT_FUZZ=20 VOT_FUZZ_SEED=3 swift test --filter FuzzTests             # fuzz a fondo: 20 veces más casos y otra semilla
VOT_BENCH=1 swift test -c release --filter heavyUserBenchmark          # tiempos con una carpeta de 3 años de uso
```

Los tests nunca tocan tus notas: trabajan sobre copias temporales. Además de los tests por función, hay un fuzz con semilla fija: notas deformadas (tablas rotas, cifras absurdas, dígitos de otros alfabetos, emojis compuestos, bytes inválidos) pasan por todos los lectores y editores y por todas las pantallas, y cada operación de la app se deshace y se repite comprobando la carpeta byte a byte.

**Siri.** SwiftPM no genera los metadatos de las acciones (`Metadata.appintents`) que lee macOS: `build-app.sh` compila con `-emit-const-values-path` y los crea con `appintentsmetadataprocessor`, como haría Xcode. Las acciones están en [Siri.swift](Sources/VOTsidian/App/Siri.swift).

**Firma.** `build-app.sh` firma con el primer certificado «Apple Development» del llavero, o ad hoc si no hay ninguno. Para distribuir, `SIGN_ID="Developer ID Application: …" ./scripts/build-app.sh` firma con runtime endurecido, sello de tiempo y el permiso de Calendarios ([VOTsidian.entitlements](scripts/VOTsidian.entitlements)), listo para notarizar.

**Publicar una versión.** `git tag v1.2 && git push origin v1.2`. GitHub pasa los tests, crea `VOTsidian-1.2.dmg` y lo adjunta a una release ([release.yml](.github/workflows/release.yml)). Si el repositorio tiene los secretos de firma y notarización que lista ese archivo, el `.dmg` sale firmado y notarizado.
