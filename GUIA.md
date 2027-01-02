# Guía de VOTsidian

VOTsidian es una agenda personal para Mac. Todo lo que apuntas se guarda en notas Markdown (archivos `.md`) dentro de una carpeta tuya. Esas notas se abren igual con Obsidian o con cualquier editor de texto: la app no tiene una base de datos aparte.

Esta guía explica cómo empezar y qué formato tiene cada nota, por si prefieres escribirlas o arreglarlas a mano.

## Contenido

- [Empezar](#empezar)
- [Módulos y sus notas](#módulos-y-sus-notas)
- [Convenciones](#convenciones)
- [Formato de cada nota](#formato-de-cada-nota)
  - [Peso](#peso) · [Medidas](#medidas) · [Plan nutricional](#plan-nutricional) · [Medicación](#medicación) · [Salud y médicos](#salud-y-médicos)
  - [Casa](#casa) · [Lista de la compra](#lista-de-la-compra) · [Ropa](#ropa) · [Mascota](#mascota)
  - [Personas](#personas) · [Documentos](#documentos) · [Renta](#renta)
- [Tareas](#tareas) · [Mi día](#mi-día) · [Hábitos](#hábitos) · [La ventana](#la-ventana) · [Órdenes rápidas](#órdenes-rápidas-k)
- [Notas que crea la app](#notas-que-crea-la-app)
- [Gráficas en una nota](#gráficas-en-una-nota)
- [Lienzos](#lienzos)
- [Calendar y avisos](#calendar-y-avisos)
- [Siri y Atajos](#siri-y-atajos)
- [Copias y deshacer](#copias-y-deshacer)

## Empezar

1. Crea la app con `./scripts/build-app.sh`: queda instalada en Aplicaciones. Ábrela desde ahí.
2. La primera vez sale **Empecemos**:
   - **Carpeta.** Por defecto, `iCloud Drive/VOTsidian`, para tenerla en todos tus dispositivos. Con «Elegir otra carpeta…» puedes usar una que ya tengas (por ejemplo, tu vault de Obsidian) o crear una nueva.
   - **Qué quieres llevar.** Marca los módulos que te interesan. Si eliges Mascota, escribe también su nombre. Los medicamentos se añaden después, en su pantalla.
3. Pulsa **Crear notas y empezar**. La app crea una nota por módulo, con el formato que sabe leer, y oculta los módulos que no marcaste.

Si la carpeta ya tiene notas, no se cambia ninguna: solo se crean las que faltan.

Siempre están **la Agenda (Mi día, Planificar semana y Tareas), Calendario, Hábitos, Resumen del mes, Proyectos, Notas, Bases, Grafo, Lienzo, Enlaces rotos y Avisos**. Todo lo demás se cambia en **Ajustes → Módulos**: mostrar u ocultar módulos, crear la nota que falte o cambiar dónde está cada nota. Los módulos que lleguen en una actualización quedan ocultos en una carpeta ya configurada (la app avisa), salvo que ya tengas su nota: los activas cuando quieras.

## Módulos y sus notas

Si falta la nota de una pantalla, arriba sale un aviso con «Crear la nota». No hace falta pulsarlo: la nota se crea sola la primera vez que apuntas algo desde la pantalla.

| Módulo | Pantallas | Nota (ruta por defecto) |
|---|---|---|
| Peso y medidas | Peso, Correlaciones | `Salud/Peso.md` (y `Salud/Medidas.md` al activar las medidas; las fotos, en `Salud/Fotos`) |
| Plan nutricional | Plan nutricional | `Salud/Plan nutricional.md` |
| Medicación | Medicación | `Salud/Medicación.md` |
| Salud y médicos | Salud y médicos | `Salud/Médico.md` (las notas de visita y los PDF de análisis, en `Salud/`) |
| Casa | Casa | `Casa/Casa.md` |
| Lista de la compra | Compra | `Casa/Lista de la compra.md` |
| Ropa | Moda | `Moda/Armario.md` |
| Mascota | (nombre de la mascota) | `Mascota/Mascota.md` |
| Personas | Personas | `Organización/Personas.md` |
| Documentos | Documentos | `Organización/Documentos.md` |
| Renta | Renta | `Finanzas/Renta AAAA.md`, una por año (las facturas, en `Finanzas/Justificantes AAAA`) |

La ruta de Renta se pone sin el año: `Finanzas/Renta.md` crea `Finanzas/Renta 2026.md`.

Si tus notas tienen otros nombres o están en otras carpetas, ponlo en **Ajustes → Módulos → Rutas de las notas**. Cada ruta es relativa a la carpeta de notas, por ejemplo `Salud/Báscula.md`.

**Módulos retirados.** Finanzas y gastos, Suscripciones, Préstamos, Vehículo, Viajes, Lecturas, Trámites y seguros y Objetivos ya no existen: pedían rellenar mucho para lo que daban. Si tenías sus notas, siguen en tu carpeta tal como estaban y se abren desde Notas; la app no las borra ni las cambia, pero ya no avisa de lo que dicen sus tablas. Para no perder un plazo (la ITV, un seguro), apúntalo como tarea que se repite: «pasar la ITV el 15 de marzo cada año».

## Convenciones

Lo más cómodo es apuntar desde la app. Si escribes a mano, ten en cuenta esto:

- **Encabezado.** Va entre dos líneas `---` al principio de la nota (es YAML). Si un valor lleva `:`, ponlo entre comillas.
- **Tablas.** Las columnas se reconocen por su nombre, sin importar tildes ni mayúsculas. En Peso y Mascota cuenta además el orden.
- **Números.** Se acepta coma decimal y punto de millares: `105,5`, `1.234,50 €`.
- **Fechas.** Cada nota usa un formato. Donde pone «cualquiera», valen los dos.

| Nota | Formato de fecha |
|---|---|
| Peso, Medidas | `DD/MM/AAAA` |
| Mascota (`nacimiento`) | `DD/MM/AAAA` |
| Mascota (tabla), Medicación, Personas, Salud, Tareas | `AAAA-MM-DD` |
| Documentos | cualquiera |
| Renta | `AAAA-MM-DD` (al leer, cualquiera) |

## Formato de cada nota

### Peso

```markdown
---
peso_inicial_kg: 98
objetivo_peso_kg: 80
fecha_inicio: 01/09/2026
---

| Fecha | Peso (kg) | Notas |
| :---- | :-------: | :---- |
| 01/09/2026 | 98 | |
```

- Si no pones peso inicial, cuenta el primer pesaje.
- Si el objetivo está por encima del peso de partida (ganar músculo, recuperar peso), la app cuenta los kilos ganados, y la fecha estimada sale si el peso va subiendo.

Una tarea que empiece por «Pesarse…» y enlace `[[Peso]]`, o por «Medir…» y enlace `[[Medidas]]`, pide el número al completarla si no hay uno de los últimos tres días. Si apuntas antes el de hoy, la tarea se marca sola.

### Medidas

```markdown
| Fecha | Cintura (cm) | Cadera (cm) | Pecho (cm) | Brazo (cm) | Muslo (cm) | Grasa (%) | Notas |
| :---- | -----------: | ----------: | ---------: | ---------: | ---------: | --------: | :---- |
| 01/10/2026 | 98 | 104 | | | | | |
```

Una fila por día: si apuntas la cintura y luego la cadera, van a la misma, y repetir una medida la corrige.

Mídete una vez al mes, en ayunas, en los mismos puntos. Desde ⌘K también vale `cintura 98`.

### Plan nutricional

- **Encabezado:** `kcal_objetivo`, `proteina_g`, `carbohidratos_g` y `grasas_g`.
- **Tabla:** una sección `## Reparto del día` con las columnas `Comida | kcal | Proteína (g)`.

### Medicación

Sirve para varios medicamentos a la vez:
- una pastilla diaria, una o varias veces al día;
- una inyección semanal o cada N días;
- lo que solo tomas cuando hace falta.

Lo cómodo es añadirlos en la pantalla Medicación, con «Añadir medicamento». La nota tiene dos tablas:

```markdown
## Medicamentos

| Medicamento | Dosis | Forma | Cada | Horas | Desde | Hasta | Notas |
| :---------- | :---- | :---- | :--: | :---- | :---- | :---- | :---- |
| Metformina | 850 mg | Pastilla | 1 | 09:00, 21:00 | | | |
| Ozempic | 0,5 mg | Inyección | 7 | | 2026-09-01 | | |
| Ibuprofeno | 400 mg | Pastilla | Si hace falta | | | | |

## Registro

| Fecha | Medicamento | Dosis | Zona | Notas |
| :---- | :---------- | :---- | :--- | :---- |
| 2026-10-20 | Ozempic | 0,5 mg | Abdomen izquierdo | |
```

Columnas de **Medicamentos**:

| Columna | Qué poner |
|---|---|
| Cada | Días entre tomas: `1` es cada día y `7`, cada semana. También `diaria`, `semanal`, `cada 2 semanas` o `Si hace falta`. En horas, `cada 8 horas` es cada día (pon las tomas en «Horas») y `cada 48 horas`, cada dos. |
| Horas | Opcional. Con dos horas son dos tomas al día, cada una con su casilla y su aviso. Sin horas, una toma al día, avisada a la hora de Avisos. |
| Desde, Hasta | Fuera de esas fechas, el medicamento no sale en «Hoy» ni avisa. El día de «Hasta» aún se toma. |
| Forma | Si contiene «Inyección», la toma lleva zona y la app sugiere el lado contrario al del último pinchazo. |

En el día a día:
- **Hoy:** cada toma diaria tiene una casilla en la pantalla, en Inicio y en la barra de menús. Marcarla la apunta en el registro; desmarcarla quita la última de hoy.
- **Lo periódico:** avisa dos días antes y cuando va tarde, con el botón «Me pinché hoy» o «Tomada hoy». Si va tarde, sale hoy en el Calendario, Mi día y el panel Hoy («Toca pinchazo… · 3 días tarde»), y los siguientes se cuentan desde hoy.
- **Cumplimiento:** el de lo diario sale como días completos de los últimos 30, sin contar hoy.

Una nota con una sola tabla `Fecha | Dosis | Zona | Notas` (y `nombre` y `cada_dias` en el encabezado) se lee como un único medicamento inyectable. Al añadir otro desde la app, la nota pasa sola al formato de dos tablas, y se puede deshacer.

### Salud y médicos

Tiene tres secciones:
- **`## Próximas citas`:** una tarea con fecha por cita, y la hora si la sabes: `- [ ] Dentista 📅 2026-11-02 ⏰ 17:30`. Las citas avisan el día anterior y, con hora, también una hora antes (en Calendar y en las notificaciones).
- **`## Tratamientos`:** una lista con `- `.
- **`## Análisis`:** una tabla `Fecha | Prueba | Resultado | Notas`.

Las notas de cada visita se crean desde la pantalla, con «Nueva nota de visita»; en su encabezado, `fecha:` y `hora:` (`17:30`) las ponen en el Calendario. Los PDF o imágenes de análisis se copian a la carpeta `Análisis`; si ya hay un archivo con el mismo nombre que es otro distinto, el nuevo se numera («análisis 2.pdf») y nunca se pisa nada.

### Casa

Cuatro secciones, cada una con su tabla:

| Sección | Columnas |
|---|---|
| `## Reformas` | `Qué \| Estancia \| Prioridad \| Coste estimado \| Cuándo \| Estado` |
| `## Compras` | `Qué \| Estancia \| Prioridad \| Precio estimado \| Dónde \| Estado` |
| `## Electrodomésticos`, `## Pequeños electrodomésticos` | `Aparato \| Marca \| Modelo \| Comprado \| Garantía hasta`. Sirven para sugerir el mantenimiento. |

Las reformas y compras con fecha en «Cuándo» (`AAAA-MM-DD`) salen en el Calendario y avisan mientras no estén en «Comprado», «Hecho» o «Descartado».

### Lista de la compra

Una sección `## …` por pasillo (Fruta y verdura, Despensa, Limpieza y hogar…) con una casilla por artículo:

```markdown
## Lácteos y huevos

- [ ] Leche
- [x] Huevos
```

Desde ⌘K, `compra leche y pan` los añade. Si pegas una lista con un artículo por línea (con o sin viñetas), entra cada uno por separado. Si uno ya estaba marcado como comprado, vuelve a quedar pendiente (al completar la lista desde el menú, no). «Vaciar comprados» quita lo que ya está marcado.

Cada artículo va solo a su sección: a la que ya tiene uno parecido o, si tu lista va por pasillos, al que le toca. Lo que no se reconoce va a «Otros». En Compra, el menú «Automática» deja elegir una sección para mandarlo todo ahí. Al escribir varios seguidos se separan con comas o «y»; la coma de «leche 1,5 l» no separa.

#### Menú de la semana

La lista se completa con la nota **Menú y compra** (junto al plan nutricional; «Crear el menú» en Compra la crea si falta). Lee dos cosas:

```markdown
## Menú semanal
| Día | Comida | Cena |
| :-- | :----- | :--- |
| Lunes | Pollo + patata + pepino, tomate y maíz | Salmón fresco + cottage + verduras |
| Martes | Pavo o pollo + batata + ensalada | 2 huevos + 150 g de claras + tomate |

## Lista de la compra
- **Proteína:** pechuga de pollo y pavo, salmón fresco y ahumado, huevos.
- **Verdura y fruta:** tomate, pepino, ensalada.
```

- **El menú:** una fila por día y una columna por comida (las que quieras: Desayuno, Comida, Cena…). Cada plato se parte en ingredientes por «+», comas, «y», «con» y «o» (con «pollo o pavo» cuentan los dos). Se quitan las cantidades del principio («200 g de»), lo que va entre paréntesis y lo que va con «sin». Las celdas vacías, «—», «libre» o «comer fuera» no cuentan.
- **`## Lista de la compra`:** los básicos de cada semana, una línea `- **Sección:** artículo, artículo…` por sección.

En Compra, la tarjeta «Menú de la semana» enseña cada ingrediente con en cuántas comidas sale (×3) y si ya está en la lista (✓). «Completar la lista» añade los básicos que falten y después los ingredientes del menú que no estén ya, todo en un solo deshacer (⌥⌘Z). Un ingrediente ya está si un artículo lleva todas sus palabras, en singular o plural y aunque esté comprado: «Pechuga de pollo y pavo» cubre «Pavo», «Patatas» cubre «patata». Lo nuevo va a la sección de los básicos que comparta alguna palabra con él («YoPRO de fresa» a la de «YoPRO»); si no hay, al pasillo que le toca si tu lista va por pasillos, o a «Otros». «Abrir la nota» lleva a ella.

La semana se edita ahí mismo: un clic en una comida, escribe el plato e Intro lo guarda y pasa a la siguiente (Esc lo deja como estaba). Debajo salen platos que ya has usado, para ponerlos con un clic. Los que escribes se apuntan en la sección `## Platos guardados` de la misma nota, uno por línea; borra ahí los que no quieras que salgan más.

### Ropa

- **`## Por comprar`:** una tabla `Prenda | Modelo | Prioridad | Precio | Fecha objetivo | Estado`. Lo que tiene el estado «Comprado» o «Descartado» deja de contar en el presupuesto.
- **`## Armario`:** una tabla libre.
- **`## Estrategia`** y **`## Calzado y accesorios`:** listas.

### Mascota

```markdown
---
nombre: Luna
nacimiento: 15/03/2021
comida: Pienso senior
---

## Visitas y vacunas

| Fecha | Tipo | Detalle | Próxima | Coste |
| ----- | ---- | ------- | ------- | ----- |
| 2026-10-01 | Vacuna | Rabia | 2027-10-01 | 40 |
```

Con «Próxima», la app avisa cuando se acerca y cuando vence.

### Personas

Una tabla con una columna `Persona`, más `Relación`, `Cumpleaños` y `Última vez`. `Cumpleaños` admite `MM-DD` si no sabes el año. Quien nació un 29 de febrero sale el 28 los años que no son bisiestos; una fecha que no existe («02-30») no sale en el Calendario.

### Documentos

- Cualquier tabla con una columna que contenga «caduca», por ejemplo `Documento | Número o referencia | Caduca / renueva | Notas`.
- La app avisa 30 días antes de cada caducidad.
- Apunta solo la referencia, nunca el documento.

### Renta

Una nota por año con lo que puede servir para la declaración: lo de 2026 se presenta entre abril y junio de 2027. La app guarda y ordena; no calcula impuestos ni decide qué desgrava (el ⓘ de cada categoría dice para qué suele servir).

- **Apuntar.** Una frase en la pantalla Renta, o en ⌘K con «renta» delante. Antes de guardar se ve lo que ha entendido, y ahí mismo se cambian la categoría, la fecha y las cuotas.

| Escribe | Apunta |
|---|---|
| `ibi 312,40 el 5 de octubre` | Un gasto del último 5 de octubre |
| `derrama tejado 180,43 en 4 cuotas` | El total repartido en 4 meses, cuadrado al céntimo |
| `derrama fachada 200 en 4 cuotas cada trimestre` | Lo mismo, cada tres meses; las de otro año van a la nota de ese año |
| `dentista 4 cuotas de 50 €` | Cuatro pagos de 50 € |
| `comunidad 60 € cada mes` | 60 € cada mes hasta diciembre |

- **Desde el diario.** Las líneas con céntimos o con «€» de tus notas del día salen en «Lo escribiste en tu diario». «Añadir» las apunta, «Revisar» las pasa arriba para corregirlas y la ✕ las descarta. El título de encima («Derramas») da la categoría.
- **Facturas.** Arrastra el PDF o la foto a su línea, o pulsa «Factura»: se copia con la fecha y el concepto en el nombre.
- **Cuotas.** Cada una (`Derrama (2/4)`) sale en su día en el Calendario, Inicio y el panel Hoy.
- **Lo del año pasado.** Cuando llega la fecha de un gasto que apuntaste el año anterior y este no está, sale en «El año pasado sí lo apuntaste»: «Apuntar…» deja la frase escrita para cambiar el importe, y la ✕ lo descarta por este año. Una derrama terminada no sale.
- **Papeles.** Los certificados y recibos que suelen hacer falta, para marcarlos según llegan.
- **Resumen.** Todo por categorías, con lo que falta, para copiarlo o mandarlo a la gestoría. «Exportar» crea además `renta-AAAA.csv`.
- **Aviso.** De abril a junio, si la renta del año anterior no está marcada como presentada (`presentada:` en el encabezado; se pone en el menú ⋯).
- **Formato.** Tabla `Fecha | Concepto | Categoría | Importe | Justificante | Notas` en «Gastos» y `Papel | Lo tengo` en «Papeles». Puedes escribir una categoría tuya.

## Tareas

Una tarea es cualquier línea `- [ ] …` de cualquier nota. Las que apuntas desde la app van a `Organización/Inbox.md`. Las casillas de la lista de la compra no cuentan como tareas. Se escriben igual que en el plugin Tasks de Obsidian:

| Escribe | Significa |
|---|---|
| `📅 2026-11-02` | Fecha límite |
| `⏰ 17:30` | Hora, detrás de la fecha (opcional). Sin ella, la tarea es de todo el día. |
| `⏱ 1h30m` | Lo que calculas que dura (`45m`, `2h`, `1h30m`). Da la altura del bloque en Mi día y la duración del evento en Calendar (sin ella, 15 minutos). |
| `🔕` | Sin aviso: sigue en la app, pero no va a Calendar ni a las notificaciones de macOS. Se pone con «sin aviso» al escribirla o desde «Editar tarea». |
| `⏳ 2026-11-01` | Fecha en que piensas hacerla |
| `🔁 every week` | Se repite (`every day`, `every 2 weeks`, `every month`, `every week when done`…). `⏰`, `⏱` o `🔕` pueden ir antes o después. |
| `⏫`, `🔼`, `🔽` | Prioridad alta, media y baja |

En la captura rápida (⇧⌘N) puedes escribirlo en lenguaje natural: «llamar al dentista el viernes», «pagar el alquiler cada mes», «reunión mañana a las 17:30». También «el lunes 2 de noviembre», «el viernes que viene», «dentro de 3 días», «en una semana», «en enero» (el día 1), «reunión 9:00-10:30» (hora y duración) y «leer al día» (se repite cada día). «Esta semana» es el domingo; «la semana que viene», el lunes; «el finde», el sábado; y «a fin de mes», el último día. «En 10 minutos», «dentro de 2 horas» o «en media hora» ponen la hora contando desde ahora (si pasa de medianoche, al día siguiente).

La hora se entiende escrita así: «a las 17:30», «a las 5 de la tarde», «a las 9 y media», «a las 11 menos cuarto», «sobre las 10», «a mediodía» o «17:30» suelto. «A las 1» a «a las 6» sin «de la mañana» se toman como de la tarde, que es como se suele decir una cita. «A las 12 de la noche» es el final de ese día (se apunta a las 23:59) y «a las 2 de la noche», de madrugada. Si solo dices la hora, sin día, es para hoy. Las tareas con hora salen con ella en el Calendario, en Hoy y en Tareas, ordenadas por hora; en Calendar son un evento a esa hora con aviso una hora antes. «Por la mañana», «esta mañana» y «cada mañana» no se toman como el día siguiente: «el viernes por la mañana» es el viernes.

La duración se entiende así: «de 10 a 11:30» (pone la hora y la duración), «durante 45 min», «durante 2 horas», «durante hora y media», «durante media hora» o `⏱ 1h30m` tal cual. Un tramo que pasa de medianoche («de 22 a 2») no se toma como duración, ni uno de cantidades («subir de 3 a 5 kg», «leer de 10 a 20 páginas»). Las órdenes de ⌘K («tarea …») entienden lo mismo: hora, duración, repetición, prioridad y «sin aviso».

**Subtareas.** Una casilla con más sangría que la de encima es una subtarea suya:

```markdown
- [ ] Pedir presupuestos 📅 2026-12-28
  - [x] Fontanero
  - [ ] Azulejos
```

- La tarea enseña «1/2»; un clic las despliega, para marcarlas o añadir otra. También con el botón derecho, «Añadir subtarea…».
- Marcar una casilla al leer una nota (en Notas o en el panel) hace lo mismo que en las listas: si la tarea se repite, escribe la siguiente, y si tiene subtareas, las completa.
- Una subtarea sin fecha solo sale dentro de su tarea (o al buscarla). Con fecha propia sale además en su día.
- Completar la tarea completa sus subtareas, y eliminarla las elimina. Si se repite, la siguiente se lleva una copia sin marcar.

**Varias a la vez.** En Tareas, «Seleccionar» pone una casilla a cada una y una barra abajo: cambiar la fecha o la prioridad, completar o eliminar todas las marcadas, en un solo deshacer (⌥⌘Z). Arrastrar una marcada a «Hoy», «Mañana»… las lleva a todas. Solo cuentan las que se ven con el filtro puesto.

**Completadas.** Al final de Tareas, con el día en que se hicieron. El campo de buscar también busca en ellas.

**En un proyecto.** Cada tarjeta de Proyectos tiene su campo para añadir: la tarea se guarda en la nota del proyecto, detrás de las que tiene.

## Mi día

El día por horas, de 0 a 24 h. No guarda nada aparte: todo va en la línea de cada tarea, con `⏰` y `⏱`.

- **Bloques.** Cada tarea con hora es un bloque tan alto como lo que dura (30 minutos si no tiene `⏱`). Las citas de Médico también se mueven, porque son tareas. Las citas de una nota de visita, las tomas de medicación con hora y lo que viene de otros módulos salen fijos; pulsarlos lleva a su pantalla. Lo de todo el día (cumpleaños, renovaciones…) va en fichas arriba.
- **Sin hora.** A la izquierda, las tareas del día que aún no tienen hora y, si es hoy, las vencidas. Arrástralas a una franja para ponerles hora (en pasos de 15 minutos). Arrastrar un bloque a otra hora lo mueve; tirar del borde de abajo cambia lo que dura. Para quitarle la hora a una tarea, arrástrala de vuelta a «Sin hora». Con el botón derecho sobre un bloque: completar, quitar la hora, cuánto dura, editar o abrir su nota.
- **Ficha.** Un clic en un bloque (o en una ficha de todo el día) lo selecciona y abre su ficha en el panel, en lugar de «Sin hora». El doble clic, además, pone el cursor en el texto. Una tarea se edita entera: texto, día, hora, duración, prioridad y sin aviso, con «Guardar» (Intro) o «Cancelar» (Esc); también se completa, se elimina o se abre su nota. De una cita guardada como nota de visita se cambian la fecha y la hora (su `fecha:` y `hora:`). Lo que viene de otros módulos (una toma de medicación, un cumpleaños, una renovación) solo se ve, con un botón que lleva a su pantalla, porque se cambia allí. Un clic en un hueco, la ✕ o Esc cierran la ficha.
- **Jornada.** Arriba, lo planificado frente a las horas que quieres dedicar al día (8 por defecto, se cambia en el menú «de 8 h»). Cuentan las tareas y citas pendientes con hora, y las tareas sin hora que tienen duración; la medicación y lo hecho no. Si te pasas, la barra se pone roja.
- **Sin fecha.** Debajo del campo de añadir, las tareas sin fecha (las de más prioridad primero): se arrastran a una hora o, con «Este día», van a «Sin hora».
- **Repartir.** Sale cuando hay tareas sin hora y las coloca en los huecos libres, por orden (primero las vencidas y las de más prioridad), entre las 9:00 y las 20:00, o desde ahora si es hoy. Las que no caben se quedan sin hora. ⌥⌘Z lo deshace de una vez.
- **Empezar el día.** Desde el panel Hoy, Mi día, la barra de menús o ⌘K. Repasa en tres pasos lo que quedó pendiente (a hoy, a mañana o hecha), lo de hoy (con cuánto dura cada cosa) y lo de los próximos tres días (adelantar a hoy), y termina en Mi día para repartirlo.
- **Leyenda.** Encima del mes salen solo los tipos que hay ese mes; los que comparten color van juntos.
- **Días con nota.** En el Calendario, un icono de nota junto al número marca los días en los que has escrito algo en la nota del día, por mes y por semana; al pasar el ratón sale la primera línea. Si la nota solo tiene las horas de sueño, no se marca.
- **Nota del día en el panel.** En el Calendario, el panel enseña solo lo que escribes; el encabezado, el título y «Relacionado:» siguen en el archivo y no se tocan al guardar. «Abrir» lleva a la nota entera en Notas.
- **Del diario a tareas.** Debajo de la nota, «Pasar una línea a tarea» convierte la que elijas, en la misma nota. Entiende la fecha, la hora y la repetición («llamar al banco mañana a las 10:00»); «mañana» cuenta desde el día de la nota. Sin fecha va a ese día, o a hoy si ya pasó. La hora que pone la app al apuntar («- 10:30 …») se quita.
- **Semana por horas.** En Calendario, «Semana» enseña de lunes a domingo con las mismas columnas de horas. Soltar una tarea en una columna le pone ese día y esa hora; en la cabecera de un día, solo el día. «Por horas», en el panel de un día, lo abre en Mi día. Igual que en Mi día, un clic en un bloque, en una ficha de la cabecera o en una fila del panel (también en la vista de mes) abre su ficha arriba del panel derecho. El botón junto a «Mes / Semana» pliega ese panel para que la rejilla gane anchura (se recuerda); al abrir la ficha de un evento, vuelve a salir. Si la ventana es estrecha, el panel va encima de la rejilla, por la derecha. Pasar el ratón por un título cortado lo enseña entero.

## Hábitos

Los hábitos se marcan donde estés: en el panel Hoy, en la tarjeta de Inicio, en la barra de menús, en «Cerrar el día» o en la pantalla Hábitos.

- **Días en blanco.** Debajo de los hábitos de hoy salen los días de la última semana sin ninguno marcado, con un botón para darlos todos por hechos. La ✕ los deja en blanco y no vuelve a preguntar por ellos.
- **Todos de una vez.** «Todos hechos hoy» los marca todos; luego quita el que no. En la pantalla Hábitos, la letra de cada día hace lo mismo con ese día.
- **Se te olvidó ayer.** Elige el día en el mes del panel Hoy y márcalo ahí, o en la rejilla de la pantalla.
- **La nota se crea sola.** Cada semana, al abrir la app, sale una nota nueva con los hábitos de la anterior. «Cambiar hábitos» añade, quita o cambia el criterio.
- **El porcentaje va hasta hoy.** El cumplimiento de la semana en curso cuenta los días pasados, y hoy en cuanto marcas algo. Los días que faltan no restan.
- **La racha** son las semanas seguidas con el 80 % o más. La semana en curso no la corta; una semana sin nota, sí.
- **El año.** Un cuadro por día, con más color cuantos más hábitos cumpliste; en gris, los días sin apuntar. Se puede ver un solo hábito y pasar a otros años. Arriba, el cumplimiento, los días completos, la racha y la mejor racha; hoy no corta la racha hasta que acabe. Un clic en un día abre su semana.
- **Sin cuestionarios.** Las preguntas de la revisión semanal y mensual (logros, objetivos, fechas) ya no están. Lo que escribiste en notas antiguas se conserva: lo ves con «Abrir la nota de la semana».

**Resumen del mes** calcula solo el peso, las tomas, los hábitos y las tareas hechas, y los compara con el mes anterior. Del mes en curso compara los mismos días: el 10 de diciembre, con el 1 al 10 de noviembre. No crea ninguna nota.

## La ventana

- **Barra de arriba.** Atrás y adelante (⌘[ y ⌘]) recorren las pantallas que has visitado. Bajo el título sale la sección (Cuerpo, Hogar…). A la derecha: buscar (⌘K), añadir (⇧⌘N) y el panel Hoy (⌥⌘0). Con un enfoque en marcha, su cuenta atrás.
- **Agenda.** Mi día, Planificar semana y Tareas son una sola entrada de la barra lateral, con «Día · Semana · Lista» arriba. Al volver a la Agenda sale el último modo que usaste. Cambiar de modo no llena el historial de Atrás.
- **Panel Hoy.** A la derecha de todas las pantallas salvo Calendario, que tiene el suyo, Mi día, que ya es el día entero, y Lienzo, que necesita todo el ancho. Arriba, el mes con un punto por tipo de evento (los colores del Calendario); un clic en un día enseña lo de ese día y el campo de abajo añade a ese día. Si es hoy, también lo vencido. Debajo, «Próximos días»: lo de los tres días siguientes (un clic en la fecha lleva a ese día). Las tareas y los hábitos se marcan con un clic; con el botón derecho en una tarea, enfoque, pasar a mañana o ver su nota. Abajo: la nota de hoy, Empezar el día y Cerrar el día. Si la ventana es estrecha se esconde solo; ⌥⌘0 lo oculta del todo, y entonces Inicio vuelve a enseñar su tarjeta «Hoy». Con la app abierta pasada la medianoche (o al despertar el Mac), el panel, Mi día y el Calendario pasan solos al día nuevo si enseñaban hoy. Lo mismo la fecha de los formularios (Peso, Medicación, Mascota, medidas y fotos): lo que apuntes por la mañana va al día nuevo, no al de ayer.
- **Enlaces a otras apps.** En una nota, los enlaces web y de correo se abren directamente. Los que abren archivos u otras apps (`file:`, `obsidian:`, `shortcuts:`…) y los adjuntos que ejecutan o instalan algo (`.command`, `.sh`, `.dmg`, `.iso`…) enseñan antes la dirección y piden confirmación, por si la nota no es tuya. Vale también para las facturas de Renta, las tarjetas de un lienzo y un archivo que es solo un acceso directo a otro.
- **Renombrar.** Al cambiar el nombre de una nota se actualizan sus enlaces en las demás notas, los que tiene a sus propias secciones y sus tarjetas en los lienzos. Si hay otra nota con el mismo nombre en otra carpeta, los enlaces de esa no se tocan.
- **Dos sitios a la vez.** Si una nota cambia fuera de la app mientras la escribes, no se pierde nada: la nota del día junta lo añadido en los dos sitios y, cuando no se puede, lo tuyo queda en una nota «… (copia en conflicto …)», que sale en Avisos.
- **Notas al lado.** Con el panel visible, un enlace `[[nota]]` pulsado fuera de Notas abre la nota en la pestaña «Nota» del panel: se pueden marcar casillas y cambiar propiedades, y «Editar en Notas» la abre en el editor. «Otra ventana» la deja en una ventana aparte. De una nota muy larga se enseñan las primeras 250 líneas, con un enlace para seguir en Notas. Las notas con pantalla propia (Peso, Casa…) siguen abriendo su pantalla.
- **Índice y tareas en Notas.** Con dos títulos o más, el botón de índice de la barra de la nota salta a cualquiera, al leer y al editar. Al editar, el botón del calendario con un «+» convierte en tareas las líneas seleccionadas (o la del cursor), con la fecha que elijas; los títulos, las tablas y las citas se quedan igual.
- **Buscar y reemplazar en una nota.** ⌘F, la lupa de la barra de la nota o su menú ••• abren arriba del editor la barra de macOS. Intro pasa a la siguiente. Para reemplazar, marca «Reemplazar»: sale otro campo, con «Reemplazar» para cambiar una y «Todo» para cambiarlas todas. Si estabas leyendo, pasa a editar. Busca solo en la nota abierta; para buscar en todas, ⌘K. ⌘Z deshace lo reemplazado y lo escrito en esa nota; al cambiar de nota o usar un botón de formato, ⌘Z empieza de nuevo (⌥⌘Z sigue deshaciendo los cambios guardados).
- **Fijadas y recientes.** Con el botón derecho en una pantalla de la barra lateral, «Fijar arriba». Las fijadas son también ⌘2…⌘9, en su orden (⌘1 es Inicio), así que no cambian al ocultar un módulo. Debajo, las tres últimas notas abiertas. Al principio están fijadas la Agenda, Calendario y Notas. Lo fijado no se repite en su sección.
- **Otra ventana.** Botón derecho en una pantalla → «Abrir en otra ventana», por ejemplo para tener Calendario y Notas a la vez.
- **Enfoque.** Botón derecho en una tarea (en Tareas, Mi día o el panel) → «Empezar enfoque»: dura lo que la tarea (`⏱`) o 25 minutos. Suena al acabar y lo dice arriba. Un clic en la cuenta atrás lo para. No se guarda nada en las notas.
- **Campos de añadir.** Los de Inicio, Tareas, Mi día, el panel, Cerrar el día y la barra de menús entienden lo mismo que una tarea escrita a mano (fecha, hora, duración, repetición, prioridad, 🔕) y, mientras escribes, enseñan en etiquetas lo que van a guardar y en qué nota. En Mi día y en el panel, sin fecha en la frase, va al día que estás viendo.

## Órdenes rápidas (⌘K)

En el buscador, una frase corta que empieza por una palabra clave hace una acción. Antes de ejecutarla, la app enseña lo que va a hacer.

| Escribe | Hace |
|---|---|
| `peso 105,5` | Apunta el peso (también «ayer» o una fecha detrás). |
| `dormí 7,5` | Apunta las horas de sueño del día (también «ayer» o una fecha detrás). |
| `pinchazo hoy` | Apunta la toma del medicamento principal (también «ayer» o una fecha detrás). |
| `tarea llamar al dentista el viernes` | Crea una tarea con fecha, prioridad o repetición. |
| `cita dentista el 29/10 a las 17:30` | Añade una cita a Salud, con hora si la dices. |
| `compra leche y pan` | Añade a la lista de la compra. |
| `cintura 98` | Apunta una medida corporal. |
| `idea …`, `nota …` | Guarda una idea o añade a la nota de hoy. |

En lo que se apunta (peso, sueño, toma y medidas), la fecha es siempre pasada: `peso 105,5 el lunes` es el último lunes, no el que viene. Con una fecha que aún no ha llegado («pinchazo mañana») no se apunta nada: en la captura rápida, esa frase es una tarea.

La **captura rápida** (⇧⌘N), en «Libre», entiende estas mismas órdenes sin abrir el buscador, y cualquier otra frase como tarea. Antes de guardar enseña lo que ha entendido y la nota donde irá. Ojo: como en ⌘K, «compra …» va a la lista de la compra; para una tarea que empieza así, usa la pestaña «Tarea». «Comprar …» con una fecha («comprar regalo el 15 de noviembre») sí es una tarea.

## Notas que crea la app

| Nota | Dónde | Qué guarda |
|---|---|---|
| Hábitos de la semana | `Revisiones/Revisión semanal AAAA-Wnn.md` | Una tabla con los hábitos y sus siete días. Se llama como siempre para seguir con tus notas anteriores. |
| Nota del día | `Diario/AAAA-MM-DD.md` | Las horas de sueño (`sueno_h:`) y lo que escribas. |
| Plantillas | `Plantillas/` | Las 10 de ejemplo, si las pides en el asistente o en «Nueva nota». |
| Lienzos | `Lienzos/Nombre.canvas` | Los lienzos nuevos (ver [Lienzos](#lienzos)). Los que ya tengas en otra carpeta también salen. |

Una plantilla puede hacer preguntas al crear la nota (`{{?Pregunta}}` o `{{?Pregunta|valor por defecto}}`) y sugerir carpeta con `plantilla_carpeta:` en el encabezado.

## Gráficas en una nota

Un bloque de código `grafica` dibuja una tabla de la misma nota. En Obsidian se sigue viendo como código.

````markdown
```grafica
tabla: Sueño
x: Fecha
y: Horas, Ánimo
tipo: linea
titulo: Cómo duermo
```
````

Todas las líneas son opcionales:

| Línea | Qué hace |
|---|---|
| `tipo` | `linea` (por defecto), `barras`, `area`, `puntos` o `tarta`. |
| `tabla` | Título de la sección donde está la tabla. Sin él, la primera tabla de la nota. |
| `x` | Columna del eje horizontal. Sin ella, la primera. Si son fechas (`01/10/2026` o `2026-10-01`), el eje es de tiempo y se ordena. |
| `y` | Columnas que se dibujan, separadas por comas. Sin ellas, todas las que tienen números (hasta 8). |
| `titulo` | Título encima de la gráfica. |

- La app entiende números como «7,5», «1.234,5» y unidades detrás («12,50 €», «7,5 h»), y muestra la unidad en la gráfica.
- En barras y tartas por categoría, las filas con la misma categoría se suman (por ejemplo, varios gastos de «Comida»).
- La tarta usa una sola columna y junta en «Otros» lo que pase de 7 porciones.
- Si falta la tabla o una columna, la nota lo dice en lugar de la gráfica.

## Lienzos

Un lienzo es una pizarra libre: tarjetas de texto, notas, enlaces y grupos donde quieras, unidos con flechas. Se guarda como archivo `.canvas` ([JSON Canvas](https://jsoncanvas.org), el formato abierto de Obsidian): los lienzos que hagas en Obsidian se abren aquí y al revés. La lista de la izquierda enseña todos los `.canvas` de tu carpeta; «+» crea uno nuevo en `Lienzos/`.

- **Añadir.** «Tarjeta» (o doble clic en el fondo) crea una tarjeta de texto; «Nota» pone una de tus notas, con su resumen; «Grupo» dibuja un marco (si hay algo elegido, lo rodea).
- **Mover y ver.** Arrastra un nodo para moverlo; un grupo se lleva lo que tiene dentro. Arrastra el fondo para desplazarte; pellizca en el trackpad o usa la lupa para el zoom; «Ajustar» enseña todo.
- **Unir.** Elige un nodo, pulsa «Unir» y luego el de destino (o clic derecho → «Unir desde aquí»).
- **Editar.** Doble clic en una tarjeta la edita (Markdown sencillo: `# título`, `**negrita**`, `- viñetas`, `- [ ] casillas`); en un grupo, cambia su nombre; en una nota o un archivo, lo abre; en un enlace, lo abre si es web (`http`, `https`) o de correo (`mailto`): los demás, como `file:`, no se abren, por si el lienzo no es tuyo. «Color» usa los seis colores de Obsidian. «Borrar» (o la tecla ⌫) quita el nodo y sus flechas.
- Cada cambio se guarda al momento y se deshace con ⌥⌘Z. Los datos que la app no conoce (de Obsidian o de un plugin) se conservan; al guardar, el archivo se reescribe con las claves ordenadas, sin cambiar lo que dice. Si el archivo no es JSON válido, la app lo dice y no lo toca. Una tarjeta que apunta fuera de la carpeta de notas no se lee.

## Calendar y avisos

Los avisos (tareas, citas, medicación, cumpleaños, caducidades…) se pueden recibir de tres formas en **Avisos → Cómo recibirlos**, y se pueden combinar:

- **Calendario «VOTsidian» (opcional).** Al activarlo, macOS pide permiso para usar Calendarios y la app crea un calendario propio con ese nombre, en la cuenta de tu calendario por defecto (normalmente iCloud, así sale también en el iPhone) o, si esa cuenta no lo permite, en tu Mac. Lo mantiene al día sola: lo crea al abrir la app y cuando cambian tus notas, actualiza lo que cambia y quita lo que ya no toca, sin duplicados. Solo lee y cambia ese calendario, nunca los demás. Un evento que cambies a mano se queda como lo dejaste hasta que cambie el aviso en la app; uno que borres a mano, la app lo vuelve a crear. Si apagas el interruptor, deja de sincronizar pero los eventos se quedan; «Borrar el calendario…» los quita todos.
- **Archivo `.ics`.** «Añadir a Calendar» importa los avisos una sola vez, sin permisos. Si vuelves a importar, Calendar actualiza en vez de duplicar.
- **Notificaciones de macOS.** Para los próximos 30 días, hasta 60 avisos. Se ponen al día solas en cuanto cambia una nota, y salen también con la app delante. Llevan botones:
  - **Tareas:** «Hecha», «En 1 hora» (repite el aviso; la hora de la tarea no cambia) y «Mañana» (cambia la fecha en la nota).
  - **Citas médicas:** «Hecha» y «En 1 hora».
  - **Medicación:** «Tomada» o «Me pinché». Si ya marcaste la toma de hoy, su aviso no sale.

  macOS enseña los botones al pasar el ratón por la notificación. Los cambios se deshacen con ⌥⌘Z, como los demás.

La sincronización con Calendar y las notificaciones solo funcionan en la app empaquetada (`build-app.sh`), no con `swift run`. Lo que avisa cada módulo está en su sección de «Formato de cada nota».

Si algo no llega (Calendar no se actualiza, una copia falla, iCloud no baja un archivo), la app lo apunta en el registro del sistema. Ábrelo en Consola.app y filtra por el subsistema `com.votsidian.app`, o en Terminal: `log stream --predicate 'subsystem == "com.votsidian.app"' --level info`. Nunca se apunta el contenido de las notas, y las rutas salen ocultas salvo que macOS muestre los datos privados.

## Siri y Atajos

Con la app empaquetada (`build-app.sh`) y copiada en Aplicaciones, Siri entiende estas frases sin configurar nada. Si la abres desde otra carpeta (por ejemplo `build/`), Siri no puede abrirla y contesta que la función «está restringida». Todas llevan el nombre de la app; lo que falte, Siri lo pregunta.

| Di | Hace |
|---|---|
| «Añade una tarea en VOTsidian», «Nueva tarea en VOTsidian» | Pregunta la tarea y la guarda con lo que entienda: «llamar al taller el lunes a las 10». Siempre es una tarea, aunque empiece por «compra». |
| «Apunta en VOTsidian», «Anota en VOTsidian» | Como la captura rápida: «peso 101,2», «compra leche y huevos», «dentista el viernes a las 17:30». Dice lo que ha hecho. |
| «Qué tengo hoy en VOTsidian», «Qué tengo el miércoles en VOTsidian» | Lee lo de ese día en la agenda (primero lo de todo el día, luego lo que tiene hora). Sin día, hoy, y entonces también cuántas tareas están vencidas. |
| «Avisos de VOTsidian» | Lee los cinco avisos más urgentes. |
| «Abre Peso en VOTsidian» | Abre la app en esa pantalla (cualquiera de la barra lateral). |

Las mismas acciones están en la app Atajos, en la sección de VOTsidian, para usarlas en tus propios atajos: «Qué tengo» y «Avisos pendientes» devuelven el texto, por ejemplo para mandarlo en un mensaje. Siri escribe en las mismas notas que la app y cada cambio se deshace igual, con ⌥⌘Z. Con `swift run` no hay Siri: macOS solo ve las acciones de la app empaquetada.

## Copias y deshacer

- La app copia toda la carpeta antes del primer cambio de cada día y guarda las últimas 14 copias automáticas. Con la app abierta, la copia del día nuevo se hace sola a medianoche o al despertar el Mac. Se pueden cifrar con contraseña en Ajustes.
- Cada cambio hecho desde la app se deshace con ⌥⌘Z. Si algo cambió después fuera de la app, no se pisa: se queda como está y la app lo dice.
- Para recuperar una versión antigua de una nota: Notas → ⋯ → Historial.
- Para volver a una copia entera: Ajustes → Copias de seguridad. Antes de restaurar, la app guarda el estado actual.
- Para sacar tus datos: Ajustes → Exportar escribe un CSV por cada cosa que lleves (peso, medicación, hábitos…) y un resumen. Van en UTF-8 con BOM y separados por comas: Numbers los abre tal cual; en Excel en español, mejor con Datos → Desde texto/CSV (si no, todo sale en una columna).
