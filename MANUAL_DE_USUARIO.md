# Administrador de BitLocker · Manual de usuario

Guía paso a paso para cifrar equipos Windows y unidades USB, guardar las claves de recuperación y consultar los informes en Excel.

**Primera intervención:** abre el lanzador, identifica el equipo, elige la unidad y consulta su estado con `[1]`. Si ya está cifrada, usa `[8]` para exportar la clave. Si está descifrada y quieres protegerla, prepara un destino externo para la clave y elige `[2]`.

| Quiero… | Consultar |
| --- | --- |
| Abrir el programa desde un PC, un USB o la red | [Puesta en marcha](#puesta-en-marcha) |
| Elegir la unidad y entender el menú | [Menú y estado de la unidad](#menú-y-estado-de-la-unidad) |
| Saber dónde guardar la clave | [Copia de recuperación](#copia-de-recuperación) |
| Proteger el sistema con o sin TPM | [Cifrar la unidad de Windows](#cifrar-la-unidad-de-windows) |
| Elegir entre espacio usado y unidad completa | [Cifrar un pendrive o un disco de datos](#cifrar-un-pendrive-o-un-disco-de-datos) |
| Pausar, suspender la protección o descifrar | [Progreso y mantenimiento](#progreso-y-mantenimiento) |
| Exportar la clave o usarla si Windows la pide | [Consultar y usar la clave de recuperación](#consultar-y-usar-la-clave-de-recuperación) |
| Consultar el inventario de equipos en Excel | [Informes TXT y Excel](#informes-txt-y-excel) |
| Resolver un error y terminar la intervención | [Solución de problemas](#solución-de-problemas) |

Edición de diciembre de 2026 · Los equipos, rutas y mensajes de ejemplo son ilustrativos.

## Puesta en marcha

Puedes llevar el programa en un pendrive o abrirlo desde una carpeta compartida. En ambos casos, comprueba el nombre del ordenador antes de elegir una unidad.

### Qué necesitas

- Windows Pro, Enterprise o Education con BitLocker y Windows PowerShell 5.1. Esta herramienta no permite activar BitLocker en Windows Home.
- Una cuenta con permisos de administrador y una copia de seguridad de los archivos importantes.
- Un destino de acceso restringido en otro disco físico o en un servidor, con permisos de lectura y escritura para la cuenta que ejecutará el programa.

### Cómo abrir el programa

1. Si has descargado el proyecto en ZIP, extráelo. Abre la carpeta `ps` y mantén juntos `Ejecutar-BitLocker-Admin.bat` y `bitlocker.ps1`.
2. Haz doble clic en `Ejecutar-BitLocker-Admin.bat`. Acepta la solicitud de permisos de Windows si aparece.
3. En la primera pantalla, comprueba **Equipo** y **Serie**. Revisa también el fabricante, el modelo, la edición de Windows y el estado del TPM. Si algún dato de hardware figura como `No disponible`, identifica el equipo por los demás datos.

### Si trabajas desde la red

```text
Equipo: PC01 | Serie: 001234
TPM: Presente
Ejecucion: Unidad de red | \\SERVIDOR\BitLocker
```

En este ejemplo, **Equipo** identifica el ordenador donde se ejecuta el programa. **Ejecución** indica dónde están los archivos del programa. Si seleccionas `C:` y confirmas el cifrado, actuarás sobre `C:` de `PC01`. El servidor puede recibir los informes de ese equipo.

> **Escritorio remoto.** Si abres el programa dentro de una sesión remota, administras el equipo de esa sesión. Comprueba siempre el campo **Equipo** antes de continuar.

## Menú y estado de la unidad

Debajo de la lista de unidades, escribe el nombre que la empresa da al equipo, por ejemplo `Recepción 03`, o pulsa **Enter** para omitirlo. Se pide una vez por sesión y no cambia el nombre de Windows. Para corregirlo, sal con `[0]` y vuelve a abrir el programa.

1. Identifica la unidad por su letra, tipo y capacidad. `OperatingSystem` indica la unidad de Windows; `Data` puede ser un disco interno o un USB.
2. Escribe la letra, por ejemplo `C` o `E`, y pulsa **Enter**. Comprueba la línea **Unidad de trabajo** en la cabecera del menú.
3. Escribe el número de la opción sin corchetes y pulsa **Enter**. Cuando aparezca la pregunta `Confirma la operacion? (S/N)`, escribe **S** para continuar o **N** para cancelar.

### Opciones del menú principal

| Tecla | Acción | Cuándo usarla |
| --- | --- | --- |
| `[1]` | Ver estado | Consultar el progreso y la protección. |
| `[2]` | Activar cifrado | Proteger una unidad descifrada y desbloqueada. |
| `[3]` | Pausar | Detener temporalmente el cifrado o descifrado. |
| `[4]` | Reanudar | Continuar una conversión pausada. |
| `[5]` | Descifrar | Quitar BitLocker de la unidad seleccionada. |
| `[6]` | Suspender protección | Hacer un mantenimiento que lo requiera. |
| `[7]` | Reactivar protección | Volver a proteger la unidad tras el mantenimiento. |
| `[8]` | Ver o exportar | Consultar la recuperación y guardar informes. |
| `[9]` | Cambiar unidad | Elegir otra letra sin repetir el nombre empresarial. |
| `[0]` | Salir | Cerrar el menú. Windows continúa el trabajo iniciado. |

### Qué hacer según el estado

- **Descifrada** (`FullyDecrypted`): si está desbloqueada y la protección está desactivada, puedes iniciar el cifrado con `[2]`.
- **En curso o en pausa:** consulta `[1]`. Si está en pausa, usa `[4]` para continuar.
- **Cifrada** (`FullyEncrypted`): comprueba que la protección esté activa (`On`). Si está suspendida, termina el mantenimiento y usa `[7]`. Para guardar la clave, usa `[8]`.

## Copia de recuperación

Guarda la clave donde puedas consultarla aunque Windows no arranque o el USB esté bloqueado. Una copia que solo esté dentro de la propia unidad no te servirá para desbloquearla.

### Tres datos distintos

| Dato | Para qué sirve |
| --- | --- |
| ID del protector de recuperación | Identifica qué clave corresponde a la pantalla de recuperación. |
| Clave de recuperación | Código de **48 dígitos**, en ocho grupos de seis. Permite recuperar el acceso cuando Windows lo solicita. |
| Contraseña de usuario | La eliges para el uso habitual de un USB, un disco de datos o el arranque de Windows sin TPM. |

### Cómo se elige la carpeta en [2]

La herramienta intenta usar la carpeta del programa si está en otro disco físico o en un servidor remoto. Lee la ruta que aparece **antes de confirmar**. Si no es la adecuada, cancela con **N** y abre el programa desde una ubicación apropiada.

| Si vas a cifrar… | Ejemplo de destino |
| --- | --- |
| `C:` de Windows | `E:\Custodia` en un pendrive independiente. |
| El pendrive `E:` | `C:\Custodia` si está en otro disco y tiene acceso restringido. |
| Varios ordenadores | `\\SERVIDOR\Soporte\Claves` en un servidor autorizado. |

Si te pide una carpeta, indica una que **ya exista**. Otra letra puede ser una partición del mismo disco. El programa rechaza ese destino y los recursos de red que identifica como locales.

### Si eliges mostrar los códigos en pantalla

Cuando la pregunta de carpeta indique **Enter para mostrar los códigos**, puedes pulsarlo para trabajar sin archivos. Copia el ID, los 48 dígitos y, si aparece, la contraseña. Comprueba la copia antes de pulsar **Enter** para iniciar o **N** para cancelar. Si el programa pide otra carpeta tras un fallo de escritura, **Enter cancela**.

> **Acceso a los informes.** El TXT y el CSV pueden contener la clave y la contraseña en texto plano. Limita quién puede leerlos. No los adjuntes a incidencias ni los publiques en GitHub.

## Cifrar la unidad de Windows

El TPM es un componente del equipo que puede proteger el arranque de Windows. La herramienta comprueba su presencia y elige el procedimiento correspondiente.

### Antes de confirmar

1. Selecciona la unidad marcada como `OperatingSystem`, normalmente `C:`. Abre `[1]` y comprueba que esté totalmente descifrada, desbloqueada y sin protección activa.
2. Pulsa cualquier tecla para volver. Elige `[2]` y revisa la ubicación de la copia de recuperación. Si te pide carpeta, indica el destino preparado.
3. Comprueba de nuevo la letra. Responde **S** a la confirmación solo si coinciden el equipo, la unidad y el destino.

### Qué ocurre según el TPM

| Estado | Qué debes hacer |
| --- | --- |
| Presente | El programa solicita la activación con TPM. No te pide que elijas una contraseña de arranque. |
| Ausente | Elige una contraseña de arranque. El programa habilita una directiva local para permitir el inicio sin TPM. El ajuste permanece después de salir. |
| No se pudo determinar | La activación de Windows se detiene. Revisa el TPM antes de reintentar. Puedes consultar la recuperación disponible con `[8]`. |

### Si te pide contraseña

Escríbela **una sola vez**. La entrada es visible y debe tener al menos ocho caracteres. Revisa las mayúsculas y los espacios: se conservan. Una contraseña vacía cancela la operación.

```text
[ENTER] Aceptar   [R] Rectificar   [N] Cancelar
```

### Después de confirmar

La herramienta verifica el TXT de recuperación o espera a que confirmes la copia en pantalla. Después solicita el cifrado sin la prueba de hardware previa y abre la vista en directo. Si elegiste contraseña y carpeta, comprueba también que se guardó la contraseña tras la activación.

> **Antes de reiniciar**, asegúrate de poder leer la clave desde otro dispositivo. Que Windows haya aceptado la solicitud no significa que el cifrado haya terminado.

## Cifrar un pendrive o un disco de datos

Las unidades de datos usan contraseña y clave de recuperación aunque el ordenador tenga TPM. Windows denomina **BitLocker To Go** al cifrado de unidades extraíbles.

### Ejemplo: proteger un USB de 64 GB

1. Conecta el dispositivo. Si ya tienes abierto el menú, elige `[9]`. Comprueba qué letra ha recibido el USB y selecciónala. En este ejemplo es `E:`.
2. Consulta `[1]`. Si el USB ya está cifrado, usa `[8]` para consultar la recuperación. Si está descifrado y desbloqueado, vuelve al menú y elige `[2]`.
3. Revisa el tipo y la capacidad que muestra la herramienta. Si no reconoces el dispositivo, elige `[0]` en el submenú de alcance y comprueba la unidad.

### Elige el alcance del cifrado

| Opción del submenú | Cuándo elegirla |
| --- | --- |
| `[1]` Solo espacio utilizado | Unidad nueva que nunca ha contenido datos sensibles. Los archivos que añadas después también se cifrarán. |
| `[2]` Toda la unidad | Unidad reutilizada o de uso anterior desconocido. Incluye el espacio libre donde podrían quedar restos de archivos borrados. |
| `[0]` Cancelar | Volver al menú sin iniciar el cifrado. |

### Confirma y comprueba

1. Elige un destino fuera del disco USB. Si el propio programa está en `E:`, usa otro disco físico o una carpeta de red.
2. Confirma con **S**. Escribe una contraseña visible de al menos ocho caracteres. Pulsa **Enter** para aceptarla, **R** para corregirla o **N** para cancelar.
3. Si optaste por la pantalla, copia los datos antes de continuar. Si elegiste carpeta, revisa las rutas del TXT y del CSV en el resumen.
4. Espera a que `[1]` indique **Unidad cifrada** y **protección activa**. Expulsa el dispositivo de forma segura. Al conectarlo de nuevo, comprueba que puedes abrir los archivos.

> **Si cambias de pendrive**, vuelve a elegirlo con `[9]` aunque Windows le haya asignado la misma letra. El número de serie del informe corresponde al ordenador.

## Progreso y mantenimiento

Usa `[1]` para consultar el estado. La vista también se abre cuando Windows acepta una activación, una reanudación o un descifrado. Pulsa cualquier tecla para volver al menú.

### Cómo leer el resultado

```text
RESULTADO DE LA OPERACION | PC01 (Recepcion 03) | C:
[OK] TXT de recuperacion verificado: E:\Kit\BitLocker_Recepcion 03_C.txt
[OK] Protectores de recuperacion verificados: 1
[OK] Windows acepto la solicitud de cifrado.
[OK] CSV verificado: E:\Kit\BitLocker_Inventario.csv | Nuevas: 1, ya registradas: 0
Cifrado en curso (35 % cifrado) | Proteccion: Activa
```

En este ejemplo, los informes se han verificado y el cifrado **sigue en curso**. La barra mide la parte ya cifrada: sube al cifrar y baja al descifrar. Incluso un 100 % redondeado puede aparecer antes del final.

### Qué opción necesitas

| Necesidad | Procedimiento |
| --- | --- |
| Interrumpir el trabajo y continuar después | Usa `[3]` para pausar el cifrado o descifrado. Cuando quieras continuar, elige `[4]`. Confirma cada operación con **S**. |
| Hacer un mantenimiento que exige suspender BitLocker | Comprueba primero la copia de recuperación. Elige `[6]` y confirma. Los datos siguen cifrados, pero la protección queda suspendida. |
| Terminar el mantenimiento | Elige `[7]`, confirma y comprueba con `[1]` que la protección vuelva a estar activa. En Windows, reiniciar no cancela la suspensión manual de este menú. |

### Descifrar la unidad con [5]

Selecciona la unidad correcta, pulsa `[5]` y confirma con **S**. Espera hasta que se indique **Unidad descifrada** y 0 % cifrado. Los informes anteriores y la directiva de arranque sin TPM se conservan.

> **Para una pausa temporal usa `[3]`.** La opción `[5]` descifra los datos. Si luego quieres volver a proteger esa unidad, tendrás que cifrarla de nuevo.

## Consultar y usar la clave de recuperación

Si Windows arranca y la unidad está accesible, puedes consultar la clave con `[8]`. Si Windows te pide la clave antes de arrancar, necesitas la copia externa.

### Si puedes acceder a la unidad

1. Comprueba la letra de trabajo o cámbiala con `[9]`. Elige `[8]`. Revisa el ID y la clave de 48 dígitos de cada protector de recuperación disponible.
2. Si te pregunta por la carpeta de un informe anterior, indica **la carpeta que contiene el TXT**, no el archivo. Pulsa **Enter** para omitir la búsqueda.
3. Elige qué hacer con los datos. Estos números pertenecen al submenú de `[8]`.

| Opción | Resultado |
| --- | --- |
| `[1]` Elegir carpeta | Guarda el TXT y el CSV en otro disco, en un USB independiente o en un servidor remoto. |
| `[2]` Junto al programa | Guarda en la carpeta indicada en pantalla. En el propio disco protegido solo se permite si la unidad ya está completamente cifrada y desbloqueada. Conserva además una copia externa. |
| `[0]` Solo pantalla | Deja los datos visibles sin crear archivos. Pulsa **Enter** al terminar. |

BitLocker no devuelve la contraseña. `[8]` busca el TXT por el nombre empresarial indicado al inicio y luego por el de Windows. Solo muestra la contraseña si coincide el ID del protector actual.

### Si Windows o un USB te piden la clave

1. Anota el **identificador de la clave de recuperación** que muestra Windows. Para un USB bloqueado, abre la unidad en el Explorador y busca la opción de introducir la clave de recuperación en **Más opciones**.
2. Desde otro equipo, abre la copia externa o pide a la persona responsable que consulte el registro de claves de la empresa.
3. Compara el identificador mostrado con el **ID del protector de clave** del TXT o `IDProtectorRecuperacion` del CSV. Si se muestra solo el inicio del ID, busca ese prefijo y confirma que la coincidencia sea única.
4. Introduce en Windows los **48 dígitos** asociados a ese ID. Si no hay coincidencia, consulta al responsable de las claves antes de continuar.

> **No elijas la clave solo por la fecha o la letra.** Dos pendrives pueden haber usado `E:` en el mismo ordenador. El identificador permite distinguirlos.

## Informes TXT y Excel

Guarda los informes de `[2]` y `[8]` en la misma carpeta. Con diez nombres distintos y una unidad por equipo tendrás **diez TXT y un solo CSV**. El resumen indica la ruta de cada archivo.

| Ejemplo | Contenido |
| --- | --- |
| `BitLocker_Recepción 03_C.txt` | TXT de `C:` con el nombre empresarial. Si lo omites, se usa el nombre de Windows: `BitLocker_PC01_C.txt`. |
| `BitLocker_Inventario.csv` | Todos los equipos y unidades, con ambos nombres, fabricante, modelo, serie, fecha y datos de los protectores. |

El TXT añade bloques por nombre y letra con la recuperación y, si se conoce, la contraseña literal. En el inventario, `Nuevas: 0, ya registradas: 1` indica que la fila ya existía y no se duplicó. Las claves nuevas se añaden sin borrar las anteriores.

### Abrir el inventario sin perder ceros iniciales

1. Abre un libro en blanco en Excel. Elige **Datos > Desde texto/CSV** y selecciona `BitLocker_Inventario.csv` en la carpeta de los informes.
2. Escoge **UTF-8** como origen y **punto y coma** (`;`) como delimitador. Comprueba que cada dato ocupe su columna.
3. Si aparece la opción de detección de tipos, elige **No detectar tipos de datos**. También puedes pulsar **Transformar datos**, quitar el paso automático **Tipo cambiado** y establecer la serie, los ID, las claves y las contraseñas como **Texto**.
4. Pulsa **Cargar** o **Cerrar y cargar**. Si un valor parece una fórmula, el CSV puede anteponer un apóstrofo. Consulta el TXT para ver el valor literal.

### Actualizar el libro y consultar CSV anteriores

Tras añadir equipos, usa **Datos > Actualizar todo**. Los CSV individuales anteriores se conservan sin importarse. Para añadir la recuperación actual, usa `[8]` en cada equipo y elige la carpeta del inventario.

Para reunir CSV anteriores con las mismas columnas, usa Power Query: **Datos > Obtener datos > Desde un archivo > Desde una carpeta**. Restringe el acceso al libro igual que a los informes.

> **Si Excel bloquea el CSV**, ciérralo y pulsa **R** para reintentar. Con **C** cambias solo la carpeta del CSV; con **M** mantienes solo el TXT. Estas opciones no vuelven a solicitar el cifrado.

## Solución de problemas

Si aparece un error, revisa qué pasos figuran como completados. Cuando Windows ya haya aceptado la solicitud, consulta `[1]` antes de repetir cualquier operación.

| Qué ocurre | Qué hacer |
| --- | --- |
| El menú no se abre | Comprueba que ambos archivos estén juntos. Usa el `.bat`, acepta la elevación y revisa el aviso sobre la edición de Windows o las herramientas de BitLocker. |
| No aparece la letra de red | Prueba la ruta completa, por ejemplo `\\SERVIDOR\Soporte\Claves`. Comprueba los permisos de la cuenta de administrador. |
| La unidad ha cambiado | Vuelve al menú y usa `[9]`. Verifica la letra, el tipo y la capacidad antes de confirmar. |
| La unidad ya tiene un protector de contraseña | Revisa `[1]` y `[8]`. No vuelvas a activar ni descifres la unidad solo para obtener el informe. |
| El destino no es válido o falla el TXT inicial | Indica una carpeta existente en otro disco físico o servidor. Si falla la escritura, el cifrado espera hasta que se verifique el TXT en otro destino. |
| `[8]` solo muestra el ID de contraseña | Ese ID no permite recuperar la unidad. Busca la clave de 48 dígitos en la copia externa o en el registro de claves de la empresa. |
| Falló el CSV o el bloque de contraseña después de activar | Conserva la recuperación y la contraseña por separado. Revisa `[1]` y utiliza `[8]` para exportar la recuperación disponible. |
| Cifrado pendiente de reinicio | Puede quedar una prueba de hardware anterior. Comprueba primero la copia externa, reinicia cuando proceda y vuelve a consultar `[1]`. |
| Progreso sin confirmar | Revisa el detalle de Windows en `[1]`. No des por terminada la operación hasta que puedas comprobar el estado y la protección. |

### Antes de pasar al siguiente equipo

- [ ] He comprobado el equipo, la unidad y el resultado real con `[1]`.
- [ ] Si la unidad debe quedar protegida, figura como cifrada y con protección activa. Si sigue en curso, he dejado indicado que falta comprobar el final.
- [ ] Puedo localizar la clave fuera del disco protegido y asociarla al ID correcto.
- [ ] He revisado la ruta de los informes, cerrado los archivos con claves y salido con `[0]`.

Al empezar en otro ordenador, abre el lanzador allí. La opción `[9]` cambia de unidad dentro del mismo equipo.
