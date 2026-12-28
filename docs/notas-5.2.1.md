# Vortexine's OS 5.2.1

Casi todo son arreglos, sin cosas nuevas que aprender. La pantalla de bloqueo cuida más lo tuyo, y el disco lleno o un apagón
ya no se llevan tus ajustes ni tus archivos.

## Pantalla de bloqueo

- **Importante:** con la pantalla bloqueada ya no se puede ver lo que tienes en el portapapeles. La casilla de la
  contraseña no enseña lo escrito, no copia y no pega.
- Sin la contraseña ya no se pueden borrar los avisos, abrir nada desde ellos ni desde los widgets, teclear el
  portapapeles ni hacer capturas. «Silenciar» sigue funcionando.
- En pantallas chicas, verticales o con la letra agrandada, el panel ya no se corta por los lados.

## En tu idioma

- Shared: un archivo con nombre en árabe se lee de corrido, con su extensión al final.
- La pantalla de inicio de sesión y los avisos que mandan los comandos del sistema salen en los 23 idiomas, según
  el idioma del sistema. Lo que se lee en la terminal sigue en español.
- Firefox sale en tu idioma: con «vortex actualizar» se instala el suyo. Si ya usabas Firefox, cambia la próxima vez que él se actualice.
- El aviso de atajos del primer inicio sale en inglés si el escritorio está en inglés.

## Con el disco lleno o si se va la luz

- Una cuenta regresiva a medias o un clima guardado a medias ya no rompen la barra ni el calendario; de la lista dañada queda copia.
- Camera: si no puede guardar tus cámaras, lo avisa (antes se perdían al reiniciar sin decir nada).
- Capturas del panel: si la captura falla ya no dice «Captura copiada», y el aviso de disco lleno sale en tu idioma.
- Vortexine Shared, al recibir con código: si se llena el disco, dice eso y no que revises el código.
- Camera: si la foto o la grabación no caben, dice que el disco está lleno (antes, que no se pudo leer la cámara).
- Si el disco está lleno, el escritorio te avisa que no pudo guardar (notas, recordatorios, dibujos, el diseño del
  bloqueo, widgets…). Lo escrito sigue en pantalla: libera espacio antes de cerrar. La nota rápida ya no vuelve
  sola a la versión vieja.
- Tus ajustes se guardan completos o no se tocan, y si no se pudieron guardar se te dice.
- Ya no se quedan cortados ni se pisan: tus acciones del clic derecho, los mods, los fondos nuevos, los recordatorios,
  cuentas, récords y colores. Si un archivo tuyo estaba dañado, primero se guarda una copia.
- «Listo» solo sale cuando de verdad quedó: respaldos, restaurar, Java para juegos, grabaciones.
- La pantalla de inicio y el nombre del sistema se cambian de una vez: con el disco lleno o un corte no quedan a
  medias (antes la PC podía no dejarte entrar).
- «Java para juegos» ya no deja a medias la configuración de TLauncher ni de Prism Launcher, y repetirlo ya no
  borra la copia de cómo lo tenías. «Limpiar», lo mismo con la del menú de arranque.
- `vortex restore volver` ya funciona aunque tengas una carpeta de ajustes enlazada a otro lado (dotfiles): regresa lo demás y esa no la toca.
- Volver a un punto de restauración ya no pisa lo que tienes ahora si antes no lo pudo guardar.
- El disco lleno ya no deja apagadas para siempre tareas como la limpieza semanal o la revisión de los discos.
- Secure Boot y los drivers de video se terminan de preparar aunque un apagón los haya dejado a medias.
- Dibujar y las fotos de los preajustes ya no dejan una imagen vacía o a medias: se borra y se avisa.

## Tus cosas

- El explorador de archivos y la ventana para elegir archivos (la de Firefox y otras apps) ya no salen blancos: siguen el tema del sistema, claro u oscuro, desde la primera vez que entras.
- Con un tema claro, lo seleccionado en las apps ya se lee (salía oscuro sobre oscuro).
- Si vienes de la 5.1.9 y tu idioma no tenía traducida la Nota rápida, lo que escribiste (en «Quick note.md») se vuelve a ver; antes salía vacía.
- Web y Local AI avisan cuando no pueden guardar tus cuentas, ajustes o una contraseña (disco lleno o sin permiso), en vez de darlo por guardado.
- Web: cerrar la ventana con algo bajándose ya no tira la descarga; el navegador sigue por detrás hasta que termina.
- Local AI y Player: antes de guardar encima de un archivo cortado (proveedores y llaves de la nube, ajustes, aparatos del control remoto) queda una copia «.danado».
- Web: si el archivo de cuentas, pestañas o ajustes viene cortado o con un dato malo, se conserva todo lo que sí se entiende y queda una copia «.danado»; antes se perdía la lista de cuentas, las pestañas o tus sitios.
- La bóveda de notas y Codify ya no estropean los acentos de archivos antiguos ni rompen enlaces.
- El modo otaku solo borra lo que él bajó, y la memoria extra en disco nunca toca un archivo que no creó Vortexine's.
- OneDrive: si cambias de cuenta, lo pendiente de la anterior se aparta.
- Shop: instalar una app a la que Flathub le cambió el nombre ya no dice que falló; avisa que quedó con el nuevo.
- Runner: después de «Cambiar» el .exe de un programa, la ventana de configurar ya muestra el nuevo.
- Camera: al volver a «Grabaciones» el video sigue desde donde ibas (antes se quedaba en «Pidiéndole el video…»);
  «Buscar en mi red» avisa si no encuentra ninguna, y el filtro de cámaras ya no se queda puesto sin su casilla.
- Shop: sin red, «Actualizaciones» ya no dice «Todo está al día»; y «Mostrar más» no se salta apps si falló una vez.
- Player: si cambiabas de playlist mientras la renombrabas, la otra ya no se queda con ese nombre; y buscar sin resultados ahora lo dice.
- Player: Ajustes ya no dice «Tu 2026» fijo ni una versión vieja.
- Administrador de tareas: si no se pudo activar o quitar un servicio al arranque, el interruptor regresa a como está de verdad.
- Connect: un error de una búsqueda anterior ya no se queda escrito al volver a darle «Buscar».
- Local AI: si renombrabas una carpeta con una nota abierta, lo que escribías después se iba a una copia en la carpeta vieja (que volvía a aparecer). Ahora se guarda en la nota de verdad.
- Local AI: sin modelo instalado, lo que escribiste en el chat ya no se borra al darle mandar; y al cambiar de chat vuelve a seguir el final.
- Codify: si renombrabas o mandabas a la papelera un archivo abierto, «Guardar» volvía a crear el de antes y tus cambios se iban ahí. Ahora la pestaña sigue al archivo; lo borrado sin guardar se queda abierto para «Guardar como».
- Codify: al buscar con Ctrl+P algo que no existe, ahora lo dice.
- Ajustes › Capturas: al buscar un idioma de texto (OCR) que no existe ahora dice que no se encontró nada, y un «falló la descarga» viejo ya no se queda al volver a la pestaña.
- Vortex Player: el fondo grande de artista y álbum (y el de Tu año) ya no se queda sin imagen, o con la del álbum anterior, cuando la portada viene dentro del archivo.
- Vortexine Shared: con la ventana bajita, el cortafuegos cerrado y dos direcciones, el botón «Abrir lo que me han mandado» ya no queda cortado fuera de la ventana.
- Administrador de tareas: si no puede leer los servicios, lo dice y deja la lista anterior, en vez de «No hay servicios».
- Local AI: el resultado de «Probar» ya no cae en el formulario de otro proveedor (ni llena sus modelos).
- **Camera: vuelve a dejar agregar y editar cámaras** (decía «Ponle un nombre a la cámara.» aunque lo tuviera).
- Player: el despertador vuelve a encenderse, y «Agregar archivos» y arrastrar canciones a la ventana vuelven a funcionar.
- App Installer: arrastrar un archivo a la ventana vuelve a abrirlo, y «A otra carpeta…» ya usa la carpeta que elegiste.
- **Camera: vuelven tus cámaras guardadas.** Se habían quedado en ~/.config/vortex-camera y la app miraba en otra carpeta; si además agregaste alguna en la 5.2.0, se juntan.
- Vortex Player: en una playlist, «Borrar playlist» ya no sale cortado; en ventana angosta, Compartir, Renombrar y Borrar van solo con su ícono.
- Camera: en pantallas bajas, el aviso de error y los botones de «Agregar cámara» ya se ven sin desplazar.
- OneDrive: si desconectaste en la 5.2.0 con archivos sin subir, ya no pueden acabar en otra cuenta: no se suben y
  te quedan en la carpeta «OneDrive sin subir».
- «Crear reporte» quita mejor tus direcciones de internet antes de guardar el archivo.

## Red, teléfono y compartir

- Vortexine Shared: «Abrir carpeta» ya funciona si el nombre de tu carpeta de descargas lleva un apóstrofo.
- Vortexine Shared: cerrar la ventana a media bajada o envío ya no deja archivos a medias escondidos (pueden pesar
  gigas).
- **Red oculta:** al final de la lista de Wi-Fi está «Red oculta…», para escribir el nombre y la contraseña
  (redes abiertas, WPA2 o WPA3).
- En redes de hotel o café que piden iniciar sesión, sale un aviso con un botón que abre su página.
- Si la contraseña estaba mal y ya habías cerrado el panel, un aviso lo dice.

- «Arreglar red» y Vortexine Connect ya no te dejan sin internet o sin protección si algo falla a la mitad.
- Las redes Wi-Fi con «:» en el nombre o la clave ya funcionan bien.
- Mandar archivos al teléfono y compartir aguantan cortes y nombres muy largos.

## Ventanas y pantalla

- Un aviso con una palabra larguísima en el título (una ruta, un enlace) ya no se sale de la tarjeta ni tapa la hora.
- Task Manager en ventana angosta: la tarjeta «Tu PC» ya enseña la RAM completa.
- Vortex Player en ventana angosta: el volumen ya no se sale de la pantalla.
- Task Manager: en «Servicios», la lista ya no salta arriba cuando un servicio cambia (o al detener uno).
- La escala que eliges en Ajustes → Pantalla ya no se pierde al reiniciar o al actualizar (volvía a 100 %).
- En pantallas chicas, Camera, Codify, Local AI, Runner, el buscaminas y los mods ya no salen cortados.
- Los fondos .webp ya aparecen.
- Capturas y grabaciones van a «Imágenes» y «Vídeos», y si la grabación no pudo empezar, avisa.
- Grabar pantalla ya no puede cerrar otro programa por error después de un apagón, ni corta el video antes de que
  termine de guardarse.
- En los selectores, «Descargas», «Imágenes», «Música» y «Documentos» abren la carpeta de verdad.
- Cambiar de escritorio (como KDE o Windows) respeta tus atajos y apariencia si algo falla.

## Juegos

- Vortexine's Runner ya no da por cerrado un programa que sigue abierto mientras cambia de proceso («Detener» podía
  no cerrarlo).
- Los juegos y programas que abres desde las apps de Vortexine's ya no heredan su ahorro de memoria, que podía
  frenarlos.

## Más cosas

- Abrir Ajustes → Tema ya no cambia solo las esquinas.
- Algunas letras especiales ya no cierran el reproductor, Tareas ni Miku.
- El buscador de Ajustes ya no se queda en blanco si buscas antes de que termine de cargar.
- Escribir tu ubicación a mano ya no puede borrar otros ajustes, y un «&» en un nombre ya no se cambia por otro
  texto.
- En Tareas, cerrar algo del sistema pide la contraseña una sola vez.
- Quitar el sonido «Dr» ya no quita también «Dr. Who».
- App Installer: un comprimido dañado ya no dice que le falta la contraseña.
- Después de reiniciarse el vigilante del sistema, los avisos ya no se quedan callados.

## Recordatorios

- «a las 6 y media», «a las 9 y cuarto» y «en 1 hora y 20 minutos» ya suenan a esa hora (antes se perdían los
  minutos). «A las 12 de la noche» es medianoche (sonaba a mediodía) y «a la 1 de la noche» ya no es la 1 de la tarde.

## La terminal

- `vortex claude navegador` ahora sí abre el navegador, y «desactivar Claude» ya no se queda a la mitad.
- `vortex windows`, `vortex fondo`, `vortex java` y otros dicen qué pasa en vez de salir callados o con un error
  en inglés.

## `vortex actualizar`

- Si se bloquea la pantalla a media actualización, el shell espera a que la desbloquees para reiniciarse (salía un
  aviso en inglés de que el bloqueo había fallado). Y avisa mientras prepara el arranque: parecía trabado.
- Si no alcanza el disco para poner al día los comandos, ya no dice que salió bien.
- Si a la PC le faltan las herramientas para construir las novedades, las instala en vez de quedarse sin ellas.

## Instalador (en la próxima ISO)

- En español de México ya sale completo: más de la mitad de sus textos salían en inglés, hasta el resumen de lo que le
  va a hacer a tu disco. Los nombres de los teclados también salen ya en tu idioma.
- El sistema instalado ya trae `smartmontools` (el que avisa si tu disco empieza a fallar): se iba al quitar el
  instalador y solo volvía con la primera actualización.
- La primera vez que entras ya no sale la plática de `sudo` mitad en inglés; te avisa que tu contraseña no se ve.
- Instalar con «xfs» ya no falla al preparar el disco: a la USB le faltaba el programa para formatearlo.
- Al «Volver a intentar», el instalador ya no repite el aviso de Secure Boot ni el fallo del intento anterior.
- Si la instalación falla, la ventana siempre dice qué pasó (o en qué paso se quedó), deja «Volver a intentar» y
  «Guardar en una USB» para llevarte el registro entero, y suelta el disco para poder repetir.
- Con Secure Boot activado, si no se pudo dejar lista la llave, avisa antes de reiniciar que hay que desactivarlo en
  la BIOS. El aviso de antes de instalar dice qué hacer si sale «Verification failed».
- Con Windows: «Instalar junto a» recuerda apagarlo del todo (sin «Inicio rápido»), y si tiene BitLocker avisa antes
  de que necesitarás tu clave de recuperación. Si falla porque Windows quedó a medio apagar, dice qué hacer.
- Si se corta internet a media instalación, ya no se cae.
- En PCs o memorias USB lentas ya no corta la instalación porque un paso tardó de más.
- No deja como arranque un sistema al que le faltan piezas, y dice qué hacer si un paso falla.
- Si la instalación falla, dice en español qué pasó (internet o falta de espacio) y cómo volver a intentarlo.
- Reconoce más formas de arranque que ya tenías.
- Al reinstalar en la misma PC, Secure Boot vuelve a pedir que aceptes la llave.

## Seguridad

- Los nombres que vienen de fuera (canciones, redes Wi-Fi, aparatos, ventanas, archivos, mods) ahora se muestran
  siempre como texto simple. Antes, uno preparado con mala intención podía hacer que la PC visitara una página.
- En la IA local, las respuestas y las notas ya no descargan nada de internet al mostrarse, y sus enlaces solo
  abren páginas web o correo.

- Las portadas de música y las imágenes de los avisos ya no pueden hacer que la PC abra direcciones de tu red ni
  archivos raros. A cambio, no se ve la portada que venga de un servidor de música de tu propia red, ni las
  imágenes de internet dentro de un aviso.

## Arranque y respaldos

- Si un corte dejó a medias el archivo con el que arranca el kernel (initramfs), `vortex actualizar` ahora lo nota
  y lo rehace.
- Si se corta la luz o se llena la partición de arranque mientras se escriben las entradas, la PC sigue arrancando.
- Con Secure Boot, un corte a media actualización ya no deja un kernel sin firmar.
- Si ya hay otro CachyOS (o un Vortexine's) en la PC, la página «Tu disco» lo avisa antes de formatear nada. Si
  aun así comparten la partición de arranque, el instalador se detiene sin pisar su kernel.
- Si un corte dejó el kernel a medio copiar, `vortex actualizar` lo nota y lo vuelve a instalar. Si la PC no
  arranca por eso, elige en el menú «Vortexine's OS (kernel de Arch, respaldo)», si tu instalación lo tiene (con la
  partición de arranque chica, o si ya estaba CachyOS u otro Linux, puede no estar), y actualiza desde ahí.
- Volver a «antes de actualizar» no quita la última entrada que funciona.
- `vortex limpiar` no toca el arranque si antes no puede guardar una copia, y lo dice.
- Las tareas automáticas que se quedaron sin encender por un corte se encienden solas; las que apagaste siguen
  apagadas (el ayudante de Bluetooth se volvía a encender).

## El escritorio

- Las apps y juegos que abres desde el shell ya no heredan los ajustes que son solo del shell (memoria y, con
  NVIDIA, la sincronización de imagen).
- El aviso de «tus ajustes estaban dañados» sale en tu idioma.
- Quitar una pantalla ya no deja errores.

## Batería y ventiladores

- **El aviso de batería al 5 % ya sale aunque tengas «No molestar» o estés jugando** (antes se quedaba callado), y
  vuelve a avisar si cargaste un poco y la gastaste otra vez.
- Con Ajustes o un panel abierto y sin tocar nada, la PC ya casi no trabaja. Los adornos siguen (el título de
  Bienvenida, el latido del reloj y los fondos que flotan en el calendario, los brillos de volumen y red): se mueven
  unos segundos al abrir, o al cambiar el volumen o la red, y se quedan quietos donde iban.
- Con la laptop enchufada, la ola de la batería se mueve unos segundos y se queda quieta.
- Los widgets de procesador, RAM, temperatura y disco del escritorio gastaban procesador todo el tiempo; ahora
  casi nada (de 11 % a 2 % en la prueba) y se ven igual. También las tarjetas del bloqueo y de las acciones
  rápidas. Si tu PC no tiene sensor de temperatura dicen «--» en vez de «0°».
- Un aviso urgente, el punto de «grabando» y el disco del widget de música ya no gastan procesador de más.

## Sin ratón

- Vortex Player: con Tab en un botón, Espacio lo aprieta (antes pausaba la música). Video: con un error de cámara,
  Enter aprieta «Reintentar».
- En las apps de Vortexine's, los botones e interruptores responden a Enter además de Espacio.
- En la tienda, los cuadros de «¿Quitar?» y «¿Salir?» se llevan el foco a «Cancelar»; Tab ya no recorre los botones
  de atrás y al cerrar regresa a donde estaba.
- Widgets HTML: se puede elegir un archivo y escribir en él solo con el teclado. La lista ya se ve la primera vez,
  y «Nuevo widget» no pisa el que ya tenías.
- En «¿Algo no funciona?», Restore, OneDrive, Widgets HTML y Mods de Minecraft, Tab y Shift+Tab recorren los
  botones (se marca en cuál estás) y Enter o espacio lo pulsan. Esc cierra.
- El Buscaminas se juega con el teclado: flechas para moverte, Enter para abrir y espacio para la bandera.

## La primera vez

- La presentación se pasa con un clic o con Enter (antes había que mantener apretado el botón, que decía «Iniciar
  vista previa»; ahora dice «Empezar»).
- La Bienvenida dice cómo abrir las apps y la terminal, dónde está el Wi-Fi y cómo pedir ayuda.
- En la USB, si la instalación falla, la ventana dice cómo abrir una terminal y dónde pedir ayuda.

## Avisos

- Un aviso cuya imagen no existe ya no sale con un cuadro magenta.

## Apps y tienda

- En la tienda, «Instaladas» sale casi al momento aunque tengas muchas apps (con 40 tardaba unos 17 segundos en la
  prueba; ahora menos de 1).
- App Installer: cerrar la ventana a media instalación ya no la corta; termina por detrás y, si algo falla o pide contraseña, vuelve a salir.
- App Installer: si cerraste la ventana a media instalación, lo que quedó a medias (podían ser varios GB escondidos) se quita en la siguiente instalación.
- Vortex Player: si abres un audio dañado, te lo dice (antes no pasaba nada).
- Si se corta internet a media descarga en la tienda, lo dice en español.
- App Installer: si una app no se instala por falta de espacio o de internet, lo dice. Si abres otro archivo mientras
  está instalando, te pide volver a abrirlo cuando termine (antes no pasaba nada).
- «Preparar Android» mientras se actualiza el sistema dice que hay que esperar.
- La tienda ya no dice «Listo» si la app no quedó instalada.
- App Installer: un `.exe` se abre con el Vortexine's Runner que ya trae el sistema, aunque no lo tengas en tus apps
  (antes pedía instalar Wine con un comando).
- Vortexine's Runner: si el motor no se puede instalar, dice la causa (sin internet, el instalador de paquetes
  ocupado, lista atrasada o falta de espacio).

## Memorias USB

- Si una memoria no abre, el aviso ahora explica en español qué pasa y qué hacer.

## Pantallas y apagado

- Al apagar un monitor desde Ajustes se pregunta «¿Conservar el cambio?»; si no contestas, vuelve solo en 15 s.
- Mientras se actualiza el sistema, no se apaga ni se reinicia, y los botones lo dicen.

## Bluetooth

- Si no se puede emparejar, conectar, desconectar o encender (por ejemplo, bloqueado por el modo avión), un aviso lo dice en vez de dejar solo de girar.

## Wi-Fi

- Una contraseña de menos de 8 caracteres se avisa al momento.
- Con el interruptor de Wi-Fi del equipo apagado, ya no sale como encendido, y los botones (panel, panel del sistema, teclas y modo avión) lo
  dicen en vez de no hacer nada. Con Bluetooth bloqueado, igual.

## Ajustes

- Con una parte de los ajustes escrita con un tipo equivocado (p. ej. "theme": "oscuro"), el diseño se pone con lo de fábrica en esa parte y ya no dice «¿disco lleno?». Cambiar de diseño desde una TTY tampoco falla.
- Al bajar una página con la rueda, la barra o el número que queda bajo el puntero ya no cambia solo (la escala de
  la interfaz saltaba de 1.0 a 0.5).
- Sin el paquete de Miku, su interruptor ya no sale encendido.
- Si el filtro de luz azul no se puede poner en tu PC, un aviso lo dice.
- La música de la presentación ya no se queda sonando si el escritorio se cierra de golpe.
- Con un tema claro, el título, el artista y los tiempos del panel de música se leen (salían casi invisibles), y
  lo mismo los íconos de la búsqueda de Ajustes y de «Acerca de», que eran blancos sobre blanco.
- En alemán, ruso y árabe ya no se cortan botones ni nombres de la barra lateral, y «ningún fondo elegido» sale traducido.
- Canciones, reproductores y redes Wi-Fi con saltos de línea en el nombre ya no deforman la barra ni los paneles.
- Un valor sin sentido en los ajustes de la barra ya no la hace desaparecer: se usa el de fábrica y se avisa.
- Si el archivo de idioma o la lista de atajos están cortados, el escritorio abre igual: la hoja de atajos dice qué
  pasó y cómo repararlo, y sin el inglés se leen palabras y no claves.
- Sin internet y con los ajustes mal escritos, el clima ya no se queda llamándose sin fin.

## Para actualizar

```
vortex actualizar
```

- Si habías cambiado a mano ~/.config/hypr/hyprland.lua o atajos.lua, se ponen los nuevos y los tuyos quedan en ~/.config/vortex/respaldo-…; copia de ahí lo tuyo.

- Los fondos de fábrica que borraste ya no vuelven al actualizar, ni salen como «Fondo nuevo» los que ya tenías
  (pasaba en la primera actualización de una instalación nueva).

- Vortex Web también se vuelve a compilar: antes, su arreglo de los ajustes dañados no llegaba a una PC ya instalada.

- Palomear o agregar una tarea en una nota hecha en Windows ya no le cambia todos los renglones.

- Si al instalar no se pudo bajar una app que elegiste, la primera actualización la pone y te lo dice; antes faltaba
  y nadie avisaba.

- Si no escribes tu contraseña al actualizar, se detiene a la primera y lo dice; antes la pedía otra vez y al
  final culpaba a tu internet.

- En una instalación nueva, la primera actualización ya no regresa la barra, el tema ni la letra que hubieras
  cambiado en Ajustes.

Al terminar, el shell se reinicia solo. Si tienes cambios que no se pudieron guardar (disco lleno), no se reinicia
y lo dice.
