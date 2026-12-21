# Administrador de BitLocker

Menú de consola en PowerShell para técnicos de soporte que administran BitLocker en equipos Windows. Reúne las operaciones habituales de `manage-bde` y los cmdlets de BitLocker sin tener que recordar su sintaxis. El código y el lanzador están en [`ps/`](ps/).

**Manual de usuario:** [Leer en línea](MANUAL_DE_USUARIO.md) · [Abrir PDF para imprimir](MANUAL_DE_USUARIO.pdf)

[Resumen de cambios](CAMBIOS.md) · [Manual del técnico](readme.txt) · [Uso desde un pendrive o la red](#pendrive-y-unidad-de-red) · [Pruebas en dispositivos reales](#pruebas-en-dispositivos-reales)

## Uso rápido

1. En un equipo con Windows Pro, Enterprise o Education y el módulo BitLocker de Windows PowerShell 5.1, abre [`ps/Ejecutar-BitLocker-Admin.bat`](ps/Ejecutar-BitLocker-Admin.bat) y acepta la solicitud de elevación.
2. Bajo la lista de unidades, escribe el **nombre que la empresa asignó al equipo** o pulsa **Enter** para omitirlo. Se pregunta una sola vez por sesión, aunque cambies de unidad. Selecciona la letra y pulsa **[1] Ver estado y progreso en directo**. Pulsa **cualquier tecla** para volver al menú.
3. Usa **[2]** para activar BitLocker. El script distingue la unidad de Windows de los discos de datos, incluidos los USB. La unidad debe estar desbloqueada, totalmente descifrada y sin protección activa.
4. Usa **[8]** para consultar los protectores, la clave de recuperación y la contraseña si consta en un informe accesible. Puedes exportar a TXT y CSV o dejar los datos en pantalla.
5. Usa **[9]** para cambiar la unidad de trabajo o **[0]** para salir.

La pantalla inicial muestra el nombre de Windows, **fabricante, modelo y número de serie del equipo**, la edición, la versión y la compilación de Windows, el estado del TPM y el origen del programa (disco local, USB o red). Los datos de hardware se consultan una vez por sesión. Si la BIOS no proporciona un valor útil, aparece `No disponible`. En Windows Home, si faltan herramientas de BitLocker o si no se puede obtener ninguna unidad, se explica el motivo y se espera una tecla para salir. La ausencia de TPM no bloquea la selección.

El menú agrupa las opciones por función. Cada opción abre una pantalla limpia con el nombre de la operación y la unidad de trabajo.

El script conserva el identificador de la unidad elegida. Si Windows reasigna su letra, la operación se cancela y se puede elegir la unidad de nuevo con **[9]**. El lanzador admite carpetas con espacios o apóstrofos y solicita elevación solo si hace falta.

Antes de cifrar cualquier unidad se prepara el protector de recuperación. El script guarda y vuelve a leer el TXT en **otro disco físico o un servidor remoto**. Si pide carpeta y pulsas **Enter**, muestra el ID, la clave y la contraseña cuando corresponda. Cópialos antes de confirmar con **Enter**. Con **N** se cancela el cifrado.

Suspender con **[6]** deja la protección suspendida hasta reactivarla con **[7]**. El contador de reinicios se utiliza solo en la unidad de Windows.

Consulta [`readme.txt`](readme.txt) para el detalle de las opciones del menú.

## Estado en directo y resultado de la intervención

La opción **[1]** muestra el estado de protección, los detalles de `manage-bde -status` y una barra que indica qué parte de la unidad está cifrada. Durante el descifrado, la barra disminuye hasta el 0 %. Si Windows ha activado BitLocker con TPM y espera un reinicio para la prueba de hardware, la barra muestra **Cifrado pendiente de reinicio** y un aviso; hasta ese reinicio la unidad sigue descifrada, al 0 % y con la protección desactivada.

```text
[#######-------------] Cifrado en curso (35 % cifrado)
10:01:30 | Pulse cualquier tecla para volver al menu.
```

Las opciones **[2]**, **[4]** y **[5]** abren automáticamente la vista en directo tras aceptar Windows la operación. El resumen permanece al refrescar la pantalla. Por ejemplo:

```text
RESULTADO DE LA OPERACION | PC01 (Recepcion 03) | C:
[OK] TXT de recuperacion verificado: E:\Kit\BitLocker_Recepcion 03_C.txt
[OK] Protectores de recuperacion verificados: 1
[OK] Windows acepto la solicitud de cifrado.
[OK] CSV verificado: E:\Kit\BitLocker_Inventario.csv | Nuevas: 1, ya registradas: 0
Cifrado en curso (35 % cifrado) | Proteccion: Activa
```

El resumen distingue la aceptación de la solicitud, el progreso, la protección y la escritura de cada archivo. Un 100 % redondeado no confirma por sí solo el fin del cifrado. Si no se puede leer el progreso, se indica y se muestra el detalle de `manage-bde`. Pulsa cualquier tecla para volver al menú; BitLocker continúa trabajando.

## Pendrives, discos externos y unidades de datos

En **[2]**, comprueba la letra, el tipo de unidad y la capacidad antes de elegir el alcance. Los discos de datos usan **contraseña y clave de recuperación**, incluso en equipos con TPM. Los pendrives extraíbles usan BitLocker To Go. Algunos discos USB se presentan como fijos: el script también consulta el tipo de conexión.

| Opción del submenú | Cuándo usarla |
| --- | --- |
| **[1] Solo espacio utilizado** | Unidad nueva que nunca ha contenido datos sensibles. Los datos nuevos se cifran al escribirlos. |
| **[2] Unidad completa** | Unidad reutilizada. También cifra el espacio libre, donde podrían quedar restos de archivos borrados. |
| **[0] Cancelar** | Volver al menú sin modificar la unidad. |

En datos, USB y Windows sin TPM, escribe la **contraseña visible una sola vez** (mínimo ocho caracteres). Revisa el texto y pulsa **Enter** para aceptarlo, **R** para rectificar o **N** para cancelar. Dejar vacía la contraseña también cancela. Se respetan los espacios. Si se eligió carpeta, se añade la contraseña a los informes tras identificar su protector.

Después de pedir la contraseña, el script comprueba la identidad de la unidad y vuelve a leer sus protectores. Prepara o reutiliza el de recuperación y guarda su ID y su clave de 48 dígitos **antes** de solicitar el cifrado. Si no indicas carpeta, los muestra en pantalla y espera confirmación (**Enter** para iniciar, **N** para cancelar). Justo antes de activar BitLocker verifica que los protectores guardados siguen vigentes. Si han cambiado, si no puede verificarlos o si no se puede escribir el informe, no inicia el cifrado. Un fallo posterior puede dejar un protector y un informe ya creados. Comprueba el resultado con **[1]** antes de desconectar la unidad.

## Unidad de Windows y TPM

En las [pruebas en equipos reales](#pruebas-en-dispositivos-reales) se completó el cifrado de `C:` con TPM y después se descifró la unidad. La activación de Windows sin TPM se ha probado mediante simulaciones.

Solo la unidad de Windows utiliza el TPM. Si está presente, **[2]** solicita el cifrado con recuperación sin pedir contraseña. Si `Get-Tpm` falla o no devuelve un valor válido, se consulta `Win32_Tpm` por CIM. Si las dos consultas fallan, **[2]** muestra los errores y cancela la activación. La opción **[8]** sigue permitiendo consultar y exportar los protectores disponibles.

Antes de activar BitLocker en `C:`, tanto con TPM como sin él, el script intenta guardar el informe en una carpeta fuera del disco físico de Windows. Si no indicas carpeta, prepara o reutiliza el protector de recuperación, muestra la clave (y la contraseña si no hay TPM) en pantalla, indica que **[8]** solo podrá consultarla mientras Windows funcione y espera a que pulses **Enter** para iniciar o **N** para cancelar. Justo antes de activar vuelve a comprobar que la recuperación sigue vigente. Si el protector cambia o si no se puede escribir el informe, no se inicia el cifrado. Un fallo posterior o una cancelación tras mostrar la clave pueden dejar el protector (y el informe, si se llegó a escribir) ya creados.

Si Windows confirma la ausencia de TPM:

1. Si se cancela al pedir la contraseña, la herramienta no hace cambios. Para continuar, la unidad debe estar totalmente descifrada, sin protección activa y sin un protector de contraseña previo.
2. Se reutiliza un protector de recuperación existente si se puede leer su clave. Si hace falta crear uno, se usa `Add-BitLockerKeyProtector -RecoveryPasswordProtector` y se comprueba que la clave se puede leer antes de continuar.
3. Solo para la unidad del sistema, el script fija `EnableBDEWithNoTPM` y `UseAdvancedStartup` a `1` bajo `HKLM\SOFTWARE\Policies\Microsoft\FVE`. En una unidad de datos no cambia esta directiva de arranque. La [directiva de Windows](https://learn.microsoft.com/windows/security/operating-system-security/data-protection/bitlocker/configure?tabs=os#require-additional-authentication-at-startup) determina qué protectores acepta el equipo.
4. Se llama a `Enable-BitLocker` con `-PasswordProtector`, la contraseña y `-SkipHardwareTest`. `-RecoveryPasswordProtector` pertenece a [otro conjunto de parámetros](https://learn.microsoft.com/powershell/module/bitlocker/enable-bitlocker).
5. Cuando Windows acepta la activación, se añade al informe un bloque con el ID del protector de contraseña y la contraseña. Si falla esa escritura, la clave de recuperación ya estaba guardada fuera: el menú avisa, comprueba el estado con **[1]** y permite consultar la recuperación con **[8]**. Si no se guardó archivo, la contraseña se mostró en pantalla antes de activar; **[8]** no puede recuperarla después porque BitLocker no la devuelve.

Con TPM se solicita la activación con `manage-bde -on <id> -SkipHardwareTest` sin `-RecoveryPassword`, porque el protector de recuperación ya se comprobó. En ambas rutas de Windows se omite la prueba de hardware previa. La opción **[1]** reconoce también un reinicio pendiente de una activación anterior.

Si la activación falla después de preparar la recuperación o aplicar la directiva, esos cambios pueden quedar aplicados. El script conserva el protector de recuperación para poder reutilizarlo. Si tras un fallo aparece un protector de contraseña previo, revisa el estado antes de reintentar: el script no lo sustituye ni asocia al informe una contraseña nueva que Windows no haya aplicado.

## Informes y custodia de claves

Si guardas los informes de **[2]** o **[8]** en la misma carpeta, todos los equipos y unidades comparten **`BitLocker_Inventario.csv`**. Por ejemplo, al exportar `C:` de diez equipos con nombres distintos, obtienes **10 TXT individuales y 1 CSV para Excel**.

| Equipo de Windows | Nombre empresarial | Informe individual |
| --- | --- | --- |
| `PC01` | `Recepción 03` | `BitLocker_Recepción 03_C.txt` |
| `PC02` | Omitido con **Enter** | `BitLocker_PC02_C.txt` |

El TXT se identifica por el nombre y la letra de unidad. Usa nombres distintos para cada equipo: si coinciden el nombre y la letra, se añaden bloques al mismo TXT. Los caracteres que Windows no admite en un nombre de archivo se sustituyen por `_` solo en la ruta.

Dentro de los informes, `Equipo` siempre conserva el nombre de Windows. Si omites el nombre empresarial, se omite su línea en el TXT y la columna `NombreEquipoEmpresa` queda vacía en el CSV. Ambos archivos incluyen fabricante, modelo y número de serie del ordenador, también al trabajar con un USB.

### Pendrive y unidad de red

**¿Qué equipo se cifra si abro el programa desde la red?** BitLocker actúa sobre la unidad que selecciones y confirmes en el equipo donde se ejecuta PowerShell. En la pantalla inicial, `Equipo` identifica ese ordenador y `Ejecucion` indica dónde está guardado el programa.

Por ejemplo, si desde `PC01` abres `\\SERVIDOR\BitLocker\Ejecutar-BitLocker-Admin.bat` y eliges `C:`, **[2]** actúa sobre `C:` de `PC01`. El servidor aloja el programa y puede recibir los informes de `PC01`. Si abres el lanzador dentro de una sesión de Escritorio remoto, se administran las unidades del equipo de esa sesión.

Lleva el `.bat` y el `.ps1` juntos. En **[2]** se propone automáticamente su carpeta si está en otro disco físico (incluido un pendrive) o en un servidor remoto. El destino aparece antes de confirmar. Si el script está en el disco que vas a cifrar, elige una carpeta existente como `E:\Custodia` o `\\servidor\Soporte\Claves`. Se rechazan otras particiones del mismo disco y recursos de red identificados como locales.

Al arrancar desde una letra de red, el lanzador resuelve su ruta UNC antes de solicitar elevación. Si una letra de red no aparece después de elevar, indica directamente `\\servidor\recurso\carpeta`. La cuenta elevada necesita acceso al programa y permisos de lectura y escritura para verificar los informes. Si la carpeta es de solo lectura o falla la verificación del TXT de recuperación, **[2]** permite elegir otro destino. En ese momento **Enter** cancela la activación.

La opción **[8]** muestra el ID y la clave de recuperación de cada protector. Para localizar la contraseña, busca el TXT con el nombre empresarial indicado al inicio y después con el nombre de Windows, como en versiones anteriores. Solo muestra la contraseña si coincide el ID del protector actual. Si no la encuentra junto al script, permite indicar otra carpeta. BitLocker no devuelve esta contraseña. Después pregunta qué hacer:

- **[1] Elegir una carpeta** en otro disco, USB o red.
- **[2] Guardar junto al script**. Solo se permite dentro de la unidad protegida si ya está **completamente cifrada y desbloqueada**. Esa copia sirve mientras Windows arranque, pero no para recuperar el equipo si la unidad queda bloqueada.
- **[0] No guardar archivo** y dejar los datos en pantalla para una foto o anotación.

Cuando no se guarda archivo durante **[2]**, **[8]** puede volver a mostrar la clave de recuperación mientras Windows funcione y la unidad esté accesible. Si no existe un TXT que contenga la contraseña, **[8]** no puede recuperarla.

**Los dos archivos contienen claves y, cuando se conoce, la contraseña en texto plano.** Usa un destino de acceso restringido fuera del disco protegido. Git excluye los informes por nombre. No subas los informes ni fotos de las claves a GitHub. El script no hace copias automáticas en Active Directory ni Microsoft Entra ID.

### CSV para Excel

- En Excel usa **Datos → Desde texto/CSV** y selecciona `BitLocker_Inventario.csv` con UTF-8 y separador `;`. Importa como **Texto** los identificadores, las contraseñas y el número de serie para conservar los ceros iniciales. Los campos que podrían interpretarse como fórmulas llevan un apóstrofo de protección en el CSV; el TXT conserva el valor literal.
- Repetir una exportación con los mismos datos, incluso desde **[8]** después de **[2]**, no duplica filas. Se conserva la fila anterior cuando cambia la clave, el protector o se aporta información nueva como la contraseña o el nombre empresarial.
- Los CSV individuales de versiones anteriores se conservan y no se importan automáticamente. Para incorporar la recuperación actual de un equipo, usa **[8]** y elige la carpeta del inventario.
- El resumen indica la ruta efectiva y el número de filas nuevas y ya registradas. Si el inventario tiene columnas incompatibles, el programa avisa y conserva el archivo sin modificarlo.
- La herramienta bloquea el archivo durante la comprobación y escritura, y vuelve a leer lo añadido. Si Excel tiene el CSV bloqueado, ciérralo y pulsa **R** para reintentar, **C** para cambiar solo la carpeta del CSV o **M** para mantener solo el TXT. Estas opciones no repiten el cifrado.

## Pruebas automatizadas

Para ejecutar los 101 casos automatizados desde la raíz del proyecto:

```powershell
powershell.exe -NoProfile -File .\tests\SinTPM.Tests.ps1
```

Las pruebas simulan la consola, el TPM, el almacenamiento, el registro, BitLocker y `manage-bde`. No requieren permisos de administrador, Pester ni un USB conectado. Cubren ambos modos de cifrado, sustitución de la unidad, cambios del protector, destino externo o visualización en pantalla, suspensión y reactivación, consulta de recuperación con `manage-bde` y progreso pendiente de reinicio.

Las pruebas de arranque comprueban la salida en Home, la falta de herramientas, los errores al listar unidades y la selección con un TPM ausente o indeterminado.

Los informes se escriben y leen en memoria con datos ficticios. Se simulan diez equipos que comparten un inventario, varias letras y la consulta de TXT anteriores. También se prueban las rutas USB y de red, los datos de hardware, la rectificación de la contraseña, la detección de duplicados, los reintentos, los fallos de verificación y los resúmenes sin claves.

## Pruebas en dispositivos reales

En los equipos probados, el script utilizó el **TPM solo para la unidad de Windows**. Las unidades de datos solicitaron contraseña aunque el equipo tuviera TPM.

| Unidad | Protección | Resultado |
| --- | --- | --- |
| `C:` (Windows) | TPM | Cifrado completo y descifrado posterior correctos. |
| `D:` (datos) | Contraseña | Cifrado y descifrado correctos. |
| `E:` (datos) | Contraseña | Cifrado y descifrado correctos. |
| Pendrive USB (BitLocker To Go) | Contraseña y clave de recuperación | Cifrado completo, protección activa y desbloqueo correcto con ambos métodos en otro equipo. |

En una prueba anterior de **pausa** en `C:` con TPM y en un pendrive USB, se inició el cifrado con **[2]**, se pausó con **[3]** al llegar aproximadamente al **2 %** y se descifró cada unidad con **[5]**.

### Pendrive USB

- Al ejecutar el script desde el propio pendrive, **[2]** pidió otro destino para la recuperación. Al pulsar **Enter** sin indicar carpeta, mostró la clave en pantalla y esperó confirmación antes de cifrar.
- Se guardó la recuperación fuera del USB. La opción **[1]** confirmó que el cifrado había terminado y la protección estaba activa.
- Tras expulsar el pendrive de forma segura, se conectó a otro equipo Windows. Se comprobó el desbloqueo con la contraseña y, por separado, con la clave de recuperación de 48 dígitos. En ambos casos se pudieron leer los archivos.

### Red y Excel

- **Inicio desde la red:** el programa se inició correctamente desde una unidad de red asignada con elevación de permisos (UAC) y desde una ruta UNC.
- **Exportación sin duplicados:** al exportar dos veces la misma recuperación con **[8]**, `BitLocker_Inventario.csv` conservó una sola fila por protector.
- **CSV abierto en Excel:** cuando Excel bloqueó el archivo, se cerró Excel y se pulsó **R**. El reintento guardó y verificó el CSV.

### Pruebas reales pendientes

**Windows con TPM:** con `C:` cifrada y la protección activa, verifica el arranque normal y, por separado, la recuperación con la clave de 48 dígitos.

**Unidades de datos:** comprueba el desbloqueo de `D:` y `E:` con la contraseña y, por separado, con la clave de recuperación de 48 dígitos. Desbloquear permite acceder a los archivos manteniendo el cifrado; descifrar con **[5]** elimina el cifrado.

**Windows sin TPM:** en una VM de pruebas sin TPM virtual, toma una instantánea y confirma que `Get-Tpm` indica `TpmPresent = False`. Conecta un USB o añade un segundo disco y ejecuta **[2]** sobre `C:`; si solo existe `C:`, comprueba que pide otro destino, que al pulsar **Enter** muestra la clave y la contraseña en pantalla y espera confirmación (con **N** se cancela sin cifrar). Custodia la clave de recuperación fuera de la VM antes de reiniciar. Comprueba que:

1. Windows acepta la contraseña en el arranque y la protección figura activa en **[1]**.
2. La unidad tiene los protectores de contraseña y recuperación.
3. La clave de recuperación permite arrancar desde la pantalla de recuperación, provocada únicamente en la VM de pruebas.

El mock verifica las decisiones y las llamadas del script; la prueba real valida que Windows y la directiva del equipo admiten el método de arranque elegido.

## Contribuciones

Para proponer un cambio, abre una incidencia o un *pull request* con la versión de Windows, la opción del menú y el comportamiento esperado. Ejecuta las pruebas con mocks antes de enviar cambios y usa datos ficticios en los ejemplos: no adjuntes informes reales, contraseñas ni claves de recuperación.

## Licencia

El código y la documentación de este repositorio se publican bajo la [licencia MIT](LICENSE). Puedes usarlos, modificarlos y redistribuirlos, también con fines comerciales. Al redistribuir copias o partes sustanciales, conserva el aviso de copyright y el texto de la licencia. El proyecto se ofrece sin garantía.

La licencia del repositorio no cambia las condiciones de uso de Windows ni de BitLocker, que son componentes de Microsoft.
