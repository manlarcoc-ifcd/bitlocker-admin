====================================================================
  ADMINISTRADOR DE BITLOCKER - readme.txt
====================================================================

1. QUE ES EL PROYECTO
--------------------------------------------------------------------
Es una herramienta en PowerShell (bitlocker.ps1) con un lanzador
para Windows (Ejecutar-BitLocker-Admin.bat) que permite administrar
BitLocker desde un menu de texto, sin tener que recordar los comandos
de manage-bde.

Esta pensada para tecnicos que administran la unidad de Windows,
discos secundarios, pendrives y discos externos.

Ademas de las 101 pruebas automatizadas, se hicieron pruebas en
equipos reales. El script uso el TPM solo para la unidad de Windows:

  - C: se completo el cifrado con TPM y despues se descifro la unidad.
  - D: y E: se cifraron con contrasena y se descifraron correctamente.
  - USB: al ejecutar el script desde el pendrive, [2] pidio otro
    destino. Al pulsar ENTER sin indicar carpeta, mostro la clave
    y espero confirmacion. Se guardo la recuperacion fuera del USB
    y [1] confirmo el cifrado completo y la proteccion activa.
    En otro equipo se desbloqueo el USB con contrasena y, por
    separado, con la clave de 48 digitos. En ambos casos se
    pudieron leer los archivos.
  - Red: el programa arranco desde una unidad de red asignada con
    elevacion de permisos (UAC) y desde una ruta UNC.
  - Excel: dos exportaciones de la misma recuperacion con [8] dejaron
    una sola fila por protector. Cuando Excel bloqueo el CSV, se
    cerro Excel y se pulso R para completar la exportacion.

En una prueba anterior con C: y un pendrive USB se pauso el cifrado
al llegar aproximadamente al 2 % y despues se descifro cada unidad.

Quedan por comprobar el arranque y la recuperacion de C: con TPM,
asi como el desbloqueo de D: y E: con contrasena y con la clave de
recuperacion. La activacion de Windows sin TPM se ha probado mediante
simulaciones. Consulta README.md para mas detalles.

El script:

  - En Windows, usa TPM si esta presente o contrasena si esta ausente.
  - En unidades de datos, pide contrasena independientemente del TPM y
    permite cifrar solo el espacio utilizado o toda la unidad.
  - Identifica el equipo y el origen del programa (disco, USB o red).
  - Guarda y verifica un TXT y un CSV para Excel. Antes de cifrar
    comprueba que la recuperacion quede fuera del disco protegido,
    o la muestra en pantalla para copiarla si se omite la carpeta.
  - Incluye una opcion de menu para volver a ver esos datos, guardarlos
    en otra unidad, guardarlos junto al script si la unidad ya esta
    cifrada o dejarlos en pantalla para una foto.
  - Resume el resultado, el progreso y el estado de la proteccion.

La estructura del proyecto es:

  ps\bitlocker.ps1               El script principal (menu BitLocker).
  ps\Ejecutar-BitLocker-Admin.bat Lanzador: pide permisos de admin y
                                 ejecuta bitlocker.ps1.
  readme.txt                     Este archivo.
  ps\BitLocker_<nombre>_<letra>.txt
                                 Informe por nombre y unidad. Usa el
                                 nombre empresarial o el de Windows.
                                 Ejemplo: BitLocker_Recepcion 03_C.txt
  ps\BitLocker_Inventario.csv     Un CSV por carpeta para todos los
                                 equipos y unidades (seccion 5).

2. REQUISITOS
--------------------------------------------------------------------
  - Windows en una edicion que incluya BitLocker (p. ej. Pro,
    Enterprise o Education) y la herramienta manage-bde.exe.
  - Permisos de administrador. Sin ellos el script avisa y sale.
  - PowerShell (Windows PowerShell 5.1 es suficiente).
  - TPM 2.0/1.2 opcional para la unidad de Windows. Se usa el modulo
    Storage para identificar unidades y localizar los informes.
  - La unidad a cifrar debe existir y ser valida para BitLocker
    (el script comprueba que Get-BitLockerVolume la encuentra).

IMPORTANTE: ejecutar siempre bitlocker.ps1 como administrador.
La forma prevista es doble clic en Ejecutar-BitLocker-Admin.bat,
que solicita la elevacion (UAC) y lanza PowerShell con
-ExecutionPolicy Bypass solo para esa ejecucion (no cambia la
politica del equipo de forma permanente).

Lleva el .bat y el .ps1 juntos. Si arrancas desde una letra de red,
se convierte a su ruta UNC antes de pedir la elevacion para conservar
el acceso aunque Windows oculte la letra. La cuenta de administrador
debe poder leer el programa y leer y escribir en la carpeta elegida
para los informes. Puedes indicar directamente \\servidor\recurso.

Que equipo se administra al abrir el programa desde la red?
En la pantalla inicial, "Equipo" identifica el ordenador donde se
ejecuta PowerShell. "Ejecucion" identifica el origen del programa.
Si desde PC01 abres \\SERVIDOR\BitLocker\Ejecutar-BitLocker-Admin.bat
y confirmas el cifrado de C:, se cifra C: de PC01. El servidor puede
guardar los informes de PC01. Si abres el .bat dentro de Escritorio
remoto, se administran las unidades del equipo de esa sesion.

3. COMO FUNCIONA (FLUJO GENERAL)
--------------------------------------------------------------------
1. Al arrancar, bitlocker.ps1 comprueba el token de administrador.
   Si se abre con el .bat, solicita la elevacion solo si hace falta.
   Si se abre directamente sin esos permisos, muestra un aviso.
2. Detecta el origen del programa. Al cifrar, usa su carpeta si
   esta en otro disco fisico (incluido un USB) o en otro equipo de
   la red. Si no, solicita otro destino o permite mostrar los datos
   en pantalla antes de activar (seccion 5).
3. Muestra el nombre de Windows, fabricante, modelo y numero de serie
   del equipo. Si no se puede leer un dato de hardware, indica
   "No disponible". Muestra la edicion, version y compilacion si se
   pueden leer, y el estado del TPM. En Windows Home, si faltan
   herramientas de BitLocker o si no se puede obtener ninguna
   unidad, indica el motivo y espera una tecla para salir. La
   ausencia de TPM no impide continuar.
   Si puede continuar, muestra una tabla con letra, tipo, capacidad,
   estado de cifrado, proteccion y porcentaje. Bajo la lista pregunta
   el nombre asignado al equipo por la empresa (ENTER para omitir).
   Luego pide la letra de la unidad (C, D, E...) hasta que sea valida.
   El nombre se pide una sola vez por sesion, aunque cambies de unidad.
4. Muestra el menu principal agrupado por funciones hasta pulsar
   [0] Salir. Cada opcion limpia la pantalla y muestra el nombre de
   la operacion y la unidad de trabajo.
5. Casi todas las operaciones destructivas o de cifrado piden
   confirmacion previa ("Confirma la operacion? (S/N)"): solo se
   ejecuta si se responde S. Responder otra cosa cancela.
   Los comandos usan el ID del volumen que se guardo al elegir la
   unidad. Si la letra ahora pertenece a otro volumen, se cancela
   la operacion. Usa [9] para volver a seleccionar la unidad.
6. Si un comando falla, el error se captura y se muestra en rojo
   ("ERROR: ...") y el programa vuelve al menu.
7. El resumen de [2] a [8] muestra los pasos confirmados, los fallos
   y el estado que comunica Windows. En [2], [4] y [5] se abre la
   vista en directo tras aceptar Windows la solicitud. Pulsa cualquier
   tecla para volver desde esa vista; en el resto, pulsa ENTER.

4. QUE HACE CADA OPCION DEL MENU
--------------------------------------------------------------------

[1] Ver estado y progreso en directo
    Muestra el detalle de manage-bde -status <unidad> y consulta el
    progreso cada segundo. La barra representa la parte cifrada de la
    unidad: aumenta al cifrar y disminuye al descifrar.

    [#######-------------] Cifrado en curso (35 % cifrado)
    10:01:30 | Pulse cualquier tecla para volver al menu.

    La vista sigue abierta aunque se pause o termine la conversion.
    Pulsa cualquier tecla para volver directamente al menu. BitLocker
    continua trabajando. Un porcentaje redondeado al 100 % no
    significa por si solo que la unidad este cifrada y protegida.

    Si la unidad de Windows tiene TPM y BitLocker espera un reinicio
    para la prueba de hardware, la barra muestra "Cifrado pendiente de
    reinicio (0 % cifrado)" y un aviso. En ese estado la unidad sigue
    descifrada y la proteccion desactivada; guarda la clave y reinicia
    el equipo. El cifrado comenzara automaticamente tras la prueba.

    Si otra unidad ocupa la misma letra, la vista se detiene.
    Si Windows no facilita el progreso al entrar, se muestra el estado
    estatico de manage-bde. En consolas sin lectura de teclas, usa ENTER.

[2] Activar cifrado de la unidad
    Comprueba que la unidad esta desbloqueada, totalmente descifrada,
    sin proteccion activa ni un protector de contrasena previo.
    Si no reconoce el tipo de volumen, cancela.

    UNIDADES DE DATOS (incluidos USB y discos secundarios)
    -----------------------------------------------------
    Muestra letra, tipo, capacidad y proteccion. Consulta tambien el
    bus para distinguir discos USB que Windows presenta como fijos.
    El TPM no interviene y no se cambia la directiva de arranque.

      [1] Solo espacio usado: para unidades nuevas. Los archivos que
          se escriban despues tambien se cifraran.
      [2] Unidad completa: recomendado para unidades usadas, ya que el
          espacio libre puede contener restos de archivos borrados.
      [0] Cancelar sin modificar la unidad.

    Elige un destino para la recuperacion si se solicita (seccion 5).
    Si no se indica carpeta (ENTER), los codigos se muestran en
    pantalla antes de cifrar para copiarlos o fotografiarlos y se
    espera confirmacion: ENTER inicia el cifrado y N lo cancela.
    Confirma con S. Escribe una sola vez la contrasena visible (minimo
    8 caracteres). ENTER la acepta, R permite rectificar y N cancela.
    Una contrasena vacia cancela. Los espacios se conservan. Si hay
    carpeta, se guarda en el TXT y en el CSV al conocer su protector.

    Tras pedir la contrasena, el script vuelve a comprobar la unidad
    y lee los protectores actuales. Prepara o reutiliza la recuperacion
    antes de cifrar y comprueba que los protectores guardados sigan
    vigentes. Si han cambiado o el informe no se puede guardar, se
    cancela la activacion. Pueden quedar el protector y el archivo
    (o solo el protector si se cancela tras mostrarlo en pantalla).
    La opcion [8] puede volver a mostrar la clave mientras Windows y
    la unidad sean accesibles, pero no si Windows no arranca o el
    disco queda bloqueado. Comprueba el progreso y la proteccion con
    [1] antes de expulsar.

    UNIDAD DE WINDOWS
    -----------------
    Consulta el TPM antes de confirmar. Si Get-Tpm y la consulta
    alternativa por CIM fallan, muestra el motivo y cancela sin pedir
    contrasena ni cambiar la unidad o la directiva.

    Antes de activar BitLocker, tanto con TPM como sin el, el script
    intenta guardar el informe en una carpeta fuera del disco fisico
    de Windows. Si no se indica carpeta (ENTER), prepara o reutiliza
    el protector de recuperacion, muestra la clave (y la contrasena si
    no hay TPM) en pantalla, indica que [8] solo podra consultarla
    mientras Windows funcione y espera confirmacion: ENTER inicia el
    cifrado y N lo cancela. Justo antes de activar vuelve a comprobar
    que la recuperacion guardada sigue vigente. Si el protector cambia
    o si no se puede escribir el informe, no inicia el cifrado.
    Pueden quedar el protector y el archivo (o solo el protector si se
    cancela tras mostrarlo en pantalla) si falla un paso posterior.

    a) CON TPM detectado:
       - Avisa "TPM detectado" y NO pide contrasena.
       - Ejecuta: manage-bde -on <ID del volumen> -SkipHardwareTest
         La recuperacion ya se creo y se guardo o mostro en pantalla
         antes. No se pasa -RecoveryPassword para no generar otra
         clave distinta.
       - Se omite la prueba de hardware previa. La vista [1] reconoce
         tambien reinicios pendientes de activaciones anteriores.

    b) SIN TPM detectado:
       - Avisa que no hay TPM y pide una contrasena de BitLocker
         (Pedir-ClaveUsuario): se escribe visible en pantalla a
         proposito, para que el tecnico la vea al crearla; debe
         tener al menos 8 caracteres. Se escribe una sola vez:
         ENTER acepta, R rectifica y N cancela. Si se deja vacia
         se cancela la activacion sin tocar nada.
       - Reutiliza una clave de recuperacion legible o agrega un
         protector con Add-BitLockerKeyProtector
         -RecoveryPasswordProtector. Antes de cifrar guarda el
         informe o muestra la clave y la contrasena en pantalla.
       - Para la unidad de Windows, habilita la politica local que
         permite BitLocker sin TPM (seccion 6).
       - Solicita el cifrado con Enable-BitLocker -PasswordProtector
         -Password <clave> -SkipHardwareTest. La recuperacion se
         configura por separado porque Enable-BitLocker no admite
         ambos modos juntos.

    Cuando Windows acepta la activacion sin TPM, el script anade al
    informe un bloque con el ID del protector de contrasena y la
    contrasena. Si falla esa escritura, la clave de recuperacion ya
    estaba guardada fuera: revisa el estado con [1] y consulta [8].
    Si no se guardo archivo, la contrasena solo se mostro en pantalla
    antes de activar; [8] no puede recuperarla despues porque BitLocker
    no la devuelve. Si falla la activacion, el protector de recuperacion
    y los ajustes de directiva ya aplicados pueden permanecer.

[3] Pausar cifrado o descifrado
    Pide confirmacion y ejecuta:  manage-bde -pause <unidad>
    Detiene temporalmente un cifrado o descifrado en curso. El
    porcentaje ya cifrado se conserva; no descifra lo ya hecho.

[4] Reanudar cifrado o descifrado
    Pide confirmacion y ejecuta:  manage-bde -resume <unidad>
    Continua el cifrado o descifrado pausado con la opcion [3].

[5] Descifrar unidad (quitar BitLocker)
    Avisa en rojo de que la unidad quedara sin cifrar al finalizar,
    pide confirmacion y ejecuta:  manage-bde -off <unidad>
    El descifrado de una unidad grande puede tardar; usa [1] para
    ver el progreso y [3]/[4] para pausarlo/reanudarlo.
    Nota: esta opcion NO borra los informes generados al cifrar
    ni deshace la politica de la seccion 6.

[6] Suspender proteccion
    Pide confirmacion y ejecuta Suspend-BitLocker. Solo en la
    unidad de Windows usa -RebootCount 0, para que siga suspendida
    tras reiniciar. En datos se omite ese parametro. Usa [7] para
    reactivar la proteccion tras el mantenimiento.

[7] Reactivar proteccion
    Pide confirmacion y ejecuta Resume-BitLocker. Vuelve a exigir
    el protector configurado (TPM o contrasena) tras la suspension
    de la opcion [6].

[8] Ver o exportar la clave de recuperacion
    Muestra por pantalla, para la unidad seleccionada:
      - Estado del TPM en la unidad de Windows. En datos no aplica.
      - Por cada protector de clave de recuperacion: su ID
        (KeyProtectorId) y su clave numerica de 48 digitos.
      - ID del protector de contrasena, si existe. BitLocker nunca
        devuelve la contrasena de usuario. En Windows y datos se lee
        del TXT si coincide el ID del protector actual. Busca por
        el nombre empresarial indicado al inicio y despues por el
        nombre de Windows. Si no la encuentra junto al script,
        permite indicar otra carpeta donde buscar el informe.
    Despues pregunta que hacer:
      [1] Elegir una carpeta en otro disco, en un USB o en la red.
      [2] Guardar junto al script. Dentro de la unidad protegida solo
          se permite si ya esta completamente cifrada y desbloqueada;
          esa copia no sirve si Windows no arranca.
      [0] No guardar archivo y dejar los datos en pantalla para una
          foto o anotacion. La pantalla no se cierra hasta pulsar
          ENTER para volver al menu.
    Si no hay ningun protector, avisa de que hay que activar
    BitLocker primero con la opcion [2].

[9] Cambiar unidad de trabajo
    Vuelve a mostrar la tabla de unidades y pide otra letra, igual
    que al arrancar. El resto de opciones actuara sobre la nueva
    unidad. Conserva el nombre empresarial, incluso si se dejo vacio.

[0] Salir del programa
    Cierra la herramienta. Una conversion ya iniciada continua en
    Windows. Al abrir de nuevo, [1] muestra el estado actual.

5. INFORMES TXT Y CSV PARA EXCEL
--------------------------------------------------------------------
Las opciones [2] y [8] crean o anaden datos a los informes. La carpeta
del script se usa por defecto solo si esta fuera del disco fisico
protegido. Si no lo esta, se pide una carpeta existente en otro disco
o USB o en un servidor remoto, por ejemplo \\servidor\Soporte\Claves.
No se aceptan como destino de red recursos del propio equipo.

    BitLocker_Recepcion 03_C.txt  Con nombre empresarial Recepcion 03.
    BitLocker_PC02_C.txt          Sin nombre empresarial, en PC02.
    BitLocker_Inventario.csv      Todos los equipos de la carpeta.

El TXT usa el nombre empresarial o, si se omite, el de Windows.
Los caracteres no validos para un archivo se sustituyen por _ solo
en la ruta. Si coinciden nombre y letra, se anaden bloques al mismo
TXT. Con diez nombres distintos y una unidad por equipo en la misma
carpeta se generan diez TXT y un unico CSV para Excel.

El campo Equipo conserva el nombre de Windows. El nombre asignado por
la empresa se incluye en el TXT y en la columna NombreEquipoEmpresa
del CSV para Excel. Si se omite, no aparece la linea en el TXT y la
celda queda vacia. Tambien se incluyen fabricante, modelo y numero
de serie del equipo. No es el numero de serie del pendrive.

El inventario evita repetir registros al exportar los mismos datos,
incluso al usar [8] despues de [2]. Se conservan los anteriores si
cambia la recuperacion o se aporta informacion nueva como la
contrasena o el nombre empresarial. El resumen muestra la ruta
utilizada y cuantas filas se anadieron o ya estaban registradas.
Si el inventario tiene otras columnas, el programa avisa y no lo
modifica. Los CSV individuales anteriores se conservan sin importarse.
Para incluir la recuperacion actual de un equipo, usa [8] y elige
la carpeta del inventario.

El CSV usa UTF-8 y separador ";". En Excel: Datos > Desde texto/CSV.
Importa como Texto los identificadores, las contrasenas y el numero
de serie para conservar los ceros iniciales. Los campos que parecen
formulas llevan un apostrofo de proteccion. El TXT conserva el valor
literal.

Cada escritura se comprueba leyendo de nuevo lo anadido. Si falla el
TXT de recuperacion antes de activar (p. ej. en una carpeta de solo
lectura), [2] pide otro destino. ENTER en ese momento cancela el
cifrado. Si el CSV esta abierto en Excel o falla su verificacion:
    [R] Cerrar Excel y reintentar solo el CSV.
    [C] Indicar otra carpeta para el CSV.
    [M] Mantener solo el TXT.
Ninguna de estas respuestas vuelve a solicitar el cifrado.

Se descartan el propio volumen protegido y las otras particiones de su
mismo disco fisico. Ejemplo: al cifrar E: desde E:\Herramienta, indicar
C:\Custodia si existe. Si solo existe C: y el script esta en C:, hay que
conectar un USB, usar otro disco o la red. Si se pulsa ENTER sin indicar
carpeta en [2], no se crea archivo: el ID y la clave de recuperacion
(y la contrasena cuando corresponda) se muestran en pantalla para
copiarlos o fotografiarlos, se indica que [8] solo podra volver a
mostrar la clave mientras Windows y la unidad sean accesibles, y se
espera confirmacion (ENTER inicia el cifrado; N cancela). Si se cancela
tras crear el protector, este se conserva para un proximo intento.
En la opcion [8], si la unidad ya esta completamente cifrada y
desbloqueada, se permite guardar una copia adicional dentro de ella con
la opcion [2]; no sirve para recuperar el equipo si esa unidad queda
bloqueada.

Ejemplo de bloques de Windows sin TPM (la recuperacion se escribe antes
de cifrar y la contrasena se anade despues en otro bloque):

    ========================================
    BitLocker - Clave de recuperacion
    Fecha: 2026-12-18 12:17:29
    Equipo: PC01
    Nombre asignado por la empresa: Recepcion 03
    Fabricante: Fabricante de ejemplo
    Modelo: Portatil 15
    Numero de serie: 001234
    Unidad: C:
    TPM disponible: No
    Tipo de proteccion: Contrasena (sin TPM)
    ----------------------------------------
    ID del protector de clave: {11111111-2222-3333-4444-...}
    Clave de recuperacion: 123456-234567-345678-...

    ID del protector de contrasena: {AAAAAAAA-BBBB-CCCC-...}
    Contrasena de usuario: ClaveQueEscribioElUsuario

    - "ID del protector de clave" + "Clave de recuperacion":
      es la pareja que Windows pide si hay que recuperar el disco
      (p. ej. cambio de hardware o arranque con otro protector).
      Se obtiene con Get-BitLockerVolume; si ese cmdlet falla, el
      script lo intenta leyendo manage-bde -protectors -get.
    - "Contrasena de usuario": se registra en datos, USB y Windows
      sin TPM. Al exportar con [8] solo se incluye si existe un
      informe TXT accesible que coincida con el protector actual.
    - "TPM disponible" / "Tipo de proteccion": deja constancia de
      la proteccion solicitada. Para datos, y para la recuperacion de
      Windows, el informe se escribe antes de iniciar el cifrado y no
      acredita que se haya completado. Si hay contrasena se anade
      despues un segundo bloque con el ID del protector de contrasena
      y la contrasena, una vez aceptada la activacion.

6. POLITICA LOCAL "BITLOCKER SIN TPM" (UNIDAD DEL SISTEMA)
--------------------------------------------------------------------
Windows no permite BitLocker en la unidad del sistema sin TPM salvo
que se autorice con la politica "Permitir BitLocker sin un TPM
compatible". Antes de cifrar la unidad de Windows en un equipo sin TPM,
el script fija en el registro local (HKLM\SOFTWARE\Policies\Microsoft\FVE):

    EnableBDEWithNoTPM   = 1
    UseAdvancedStartup   = 1

Esto equivale a activar esa casilla de la directiva de grupo local.
El ajuste queda aplicado en el equipo (no se revierte al salir) y
solo afecta a permitir el arranque con contrasena/llave USB en
lugar de TPM. En equipos CON TPM el script no toca el registro.

7. SEGURIDAD (MUY IMPORTANTE)
--------------------------------------------------------------------
  - Los archivos TXT y CSV guardan la clave de recuperacion y, cuando
    se conoce, la contrasena EN TEXTO PLANO. Guardalos fuera del
    disco protegido y restringe el acceso a la carpeta de destino.
    No publiques estos archivos en GitHub.
  - La clave de recuperacion de 48 digitos es la unica salida si se
    pierde la contrasena o falla el arranque: sin ella (y sin la
    contrasena en equipos sin TPM) los datos del disco se pierden.
  - La opcion [8] muestra las claves en pantalla: cuidado con
    miradas/prisas en salas compartidas. Si se hace una foto, debe
    guardarse en un lugar seguro y no subirse a servicios publicos ni
    a GitHub.
  - Si no se guarda informe durante [2], la clave solo queda en
    pantalla o en la copia o foto que se haga. La opcion [8] puede
    volver a leerla mientras Windows y la unidad funcionen, pero no
    si Windows no arranca o el disco queda bloqueado. Sin el TXT,
    [8] tampoco puede recuperar la contrasena del usuario.
  - Guardar una copia del informe dentro de una unidad ya cifrada
    solo sirve mientras esa unidad se pueda desbloquear. Si Windows no
    arranca o el USB esta bloqueado, la clave queda inaccesible.
  - La opcion [6] deja el disco sin proteccion hasta reactivarla
    con [7]: no olvidar reactivarla.
  - Descifrar con [5] deja la unidad legible sin clave al terminar.

8. NOTAS Y LIMITACIONES
--------------------------------------------------------------------
  - Para la unidad de Windows se comprueba si el TPM es visible
    (Get-Tpm.TpmPresent, con respaldo CIM Win32_Tpm). Un TPM
    deshabilitado en BIOS/UEFI puede no ser visible.
  - En datos y en Windows sin TPM la contrasena se elige en
    el momento de cifrar (minimo 8 caracteres); BitLocker puede
    rechazar contrasenas que no cumplan la complejidad del equipo,
    en cuyo caso el script muestra el error devuelto.
  - En datos y Windows sin TPM, el bloque con la contrasena se anade
    al informe despues de que Windows acepte la activacion. Si no se
    guardo archivo, la contrasena solo se mostro en pantalla antes de
    activar y [8] no podra recuperarla despues. Si no se puede
    identificar el protector de contrasena, la recuperacion ya
    guardada sigue siendo valida y el menu muestra un aviso. Si
    BitLocker se activa por otra via (no con la opcion [2]), la
    contrasena de usuario no quedara en el informe y la opcion [8]
    solo podra mostrar su ID; la clave de recuperacion si se lee
    siempre del sistema.
  - Distintos USB que usen la misma letra en el mismo equipo pueden
    compartir archivo. Comprueba el
    ID del protector de recuperacion para identificar la clave.
  - El script ejecuta los comandos incluidos en Windows
    (manage-bde.exe, cmdlets BitLocker/Tpm) y no necesita internet
    ni instalacion adicional.

9. RESUMEN RAPIDO DE USO
--------------------------------------------------------------------
  1. Doble clic en Ejecutar-BitLocker-Admin.bat (aceptar UAC).
  2. Indicar el nombre empresarial si se desea y elegir la unidad.
  3. [1] para ver el estado si no se conoce.
  4. [2] para cifrar: en datos, elegir alcance y destino del informe
     si se solicita. Confirmar con S. En datos o Windows sin TPM,
     escribir la contrasena y revisarla. Guarda los informes fuera
     del disco protegido o pulsa ENTER para ver los codigos en pantalla,
     copiarlos o fotografiarlos y confirmar con ENTER antes de iniciar
     el cifrado (N cancela).
  5. [1] para comprobar que el cifrado avanza.
  6. [8] cuando haya que consultar el ID, la clave o la contrasena
     despues. Permite guardar en otra unidad, guardar junto al script
     si ya esta cifrada o dejar los datos para una foto.
  7. [9] para cambiar la unidad de trabajo.
  8. [0] para salir.

10. LICENCIA
--------------------------------------------------------------------
  Este proyecto se distribuye bajo la licencia MIT (archivo LICENSE
  en la raiz del repositorio). Permite el uso, la modificacion y la
  redistribucion, incluso comercial, conservando el aviso de copyright
  y el texto de la licencia. Se entrega sin garantia.

====================================================================
  Sin este informe (o copia segura de sus claves, aunque sea una foto
  o anotacion) guardado, perder la contrasena y la clave de
  recuperacion significa perder el acceso a los datos cifrados.
====================================================================
