====================================================================
  ADMINISTRADOR DE BITLOCKER - readme.txt
====================================================================

1. QUE ES EL PROYECTO
--------------------------------------------------------------------
Es una herramienta en PowerShell (bitlocker.ps1) con un lanzador
para Windows (Ejecutar-BitLocker-Admin.bat) que permite administrar
BitLocker desde un menu de texto, sin tener que recordar los comandos
de manage-bde.

Esta pensada para tecnicos que activan BitLocker en equipos de
usuarios, con una ruta para equipos SIN chip TPM. Esta ruta se ha
verificado con mocks; falta probar el arranque y la recuperacion en
Windows sin TPM. Consulta README.md para la prueba reproducible.
El script:

  - Comprueba si el equipo tiene TPM disponible.
  - Con TPM: activa BitLocker con TPM y crea protector de clave de
    recuperacion, sin pedir ninguna contrasena al usuario.
  - Sin TPM: pide una contrasena de BitLocker (dos veces, visible
    en pantalla para que el tecnico la vea al escribirla), la usa
    para cifrar y la guarda en el informe.
  - Al activar, genera un informe .txt junto al script con el ID del
    protector y la clave de recuperacion (y la contrasena de usuario
    si el equipo no tiene TPM), para que quede constancia escrita.
  - Incluye una opcion de menu para volver a ver esos datos.

La estructura del proyecto es:

  ps\bitlocker.ps1               El script principal (menu BitLocker).
  ps\Ejecutar-BitLocker-Admin.bat Lanzador: pide permisos de admin y
                                 ejecuta bitlocker.ps1.
  readme.txt                     Este archivo.
  ps\BitLocker_<equipo>_<unidad>.txt
                                 Informes que genera el script al
                                 activar BitLocker, uno por unidad.
                                 Ejemplo: BitLocker_PC01_C.txt

2. REQUISITOS
--------------------------------------------------------------------
  - Windows en una edicion que incluya BitLocker (p. ej. Pro,
    Enterprise o Education) y la herramienta manage-bde.exe.
  - Permisos de administrador. Sin ellos el script avisa y sale.
  - PowerShell (Windows PowerShell 5.1 es suficiente).
  - TPM 2.0/1.2 disponible para Windows (opcional): si no hay TPM,
    el script cifra con contrasena en lugar de con TPM.
  - La unidad a cifrar debe existir y ser valida para BitLocker
    (el script comprueba que Get-BitLockerVolume la encuentra).

IMPORTANTE: ejecutar siempre bitlocker.ps1 como administrador.
La forma prevista es doble clic en Ejecutar-BitLocker-Admin.bat,
que solicita la elevacion (UAC) y lanza PowerShell con
-ExecutionPolicy Bypass solo para esa ejecucion (no cambia la
politica del equipo de forma permanente).

3. COMO FUNCIONA (FLUJO GENERAL)
--------------------------------------------------------------------
1. Al arrancar, bitlocker.ps1 comprueba que se ejecuta como
   administrador. Si no, muestra un aviso y termina.
2. Calcula la carpeta del script ($PSScriptRoot): ahi se guardaran
   los informes .txt, estes donde estes al ejecutar el .bat.
3. Pide la unidad de trabajo (Seleccionar-Unidad): muestra una tabla
   con las unidades que conoce BitLocker (MountPoint, VolumeStatus,
   ProtectionStatus y EncryptionPercentage) y valida la letra escrita
   (C, D, E...). Se repite hasta introducir una unidad valida.
4. Muestra el menu principal y repite hasta pulsar [0] Salir.
5. Casi todas las operaciones destructivas o de cifrado piden
   confirmacion previa ("Confirma la operacion? (S/N)"): solo se
   ejecuta si se responde S. Responder otra cosa cancela.
6. Si un comando falla, el error se captura y se muestra en rojo
   ("ERROR: ...") y el programa vuelve al menu.
7. Tras cada opcion (excepto Salir y Cambiar unidad) el script hace
   una pausa con "Pulse ENTER para volver al menu" para que se pueda
   leer el resultado.

4. QUE HACE CADA OPCION DEL MENU
--------------------------------------------------------------------

[1] Comprobar estado de BitLocker
    Ejecuta:  manage-bde -status <unidad>
    Muestra el estado de la unidad: si esta cifrada, en cifrado o en
    descifrado, el porcentaje, el metodo de cifrado y los protectores
    activos. Es la opcion de solo lectura; no cambia nada.

[2] Activar cifrado de la unidad
    Pide confirmacion y consulta el TPM. Si Get-Tpm y la consulta
    alternativa por CIM no permiten determinar el estado, muestra el
    motivo y cancela sin pedir contrasena ni cambiar la unidad o
    la directiva. Si puede confirmar el estado:

    a) CON TPM detectado:
       - Avisa "TPM detectado" y NO pide contrasena.
       - Ejecuta: manage-bde -on <unidad> -RecoveryPassword
         Esto activa BitLocker protegiendo la unidad con el TPM y
         crea un protector de clave de recuperacion numerica
         (48 digitos, en 8 grupos de 6).

    b) SIN TPM detectado:
       - Avisa que no hay TPM y pide una contrasena de BitLocker
         (Pedir-ClaveUsuario): se escribe visible en pantalla a
         proposito, para que el tecnico la vea al crearla; debe
         tener al menos 8 caracteres y hay que repetirla
         confirmando que coincide. Si se deja vacia, se cancela
         la activacion sin tocar nada.
       - Comprueba que la unidad esta totalmente descifrada y sin
         proteccion. Si existe un protector de contrasena, cancela
         para no atribuirle una contrasena que no le corresponde.
       - Reutiliza una clave de recuperacion legible o agrega un
         protector con Add-BitLockerKeyProtector
         -RecoveryPasswordProtector. Verifica la clave antes de cifrar.
       - Para la unidad de Windows, habilita la politica local que
         permite BitLocker sin TPM (seccion 6).
       - Solicita el cifrado con Enable-BitLocker -PasswordProtector
         -Password <clave>. La recuperacion se configura por separado
         porque Enable-BitLocker no admite ambos modos juntos.

    En ambos casos, tras activar llama a Guardar-Id-Clave, que
    espera unos segundos a que BitLocker cree el protector de
    recuperacion, obtiene su ID y su clave y los escribe en el
    informe .txt (seccion 5). Tambien los muestra en pantalla junto
    a la ruta del archivo generado.

     Si falla el informe despues de activar, el script avisa. Revisa
     el estado con [1] y custodia la clave consultandola con [9].
     Si falla la activacion sin TPM, el protector de recuperacion y
     los ajustes de directiva ya aplicados pueden permanecer.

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
    Nota: esta opcion NO borra el informe .txt generado al cifrar
    ni deshace la politica de la seccion 6.

[6] Suspender proteccion de BitLocker
    Pide confirmacion y ejecuta Suspend-BitLocker con
    -RebootCount 0. La proteccion queda suspendida de forma
    indefinida (tambien tras reiniciar) hasta que se reactive con
    la opcion [7]: el equipo arrancara sin pedir el protector
    (TPM/contrasena). Es util para mantenimiento, pero mientras
    este suspendido el disco NO esta realmente protegido.

[7] Reactivar proteccion de BitLocker
    Pide confirmacion y ejecuta Resume-BitLocker. Vuelve a exigir
    el protector configurado (TPM o contrasena) tras la suspension
    de la opcion [6].

[8] Cambiar unidad de trabajo
    Vuelve a mostrar la tabla de unidades y pide otra letra, igual
    que al arrancar. El resto de opciones actuara sobre la nueva
    unidad. No activa ni desactiva nada.

[9] Mostrar ID y clave de recuperacion (exportar a .txt)
    Muestra por pantalla, para la unidad seleccionada:
       - Si hay TPM disponible, no lo hay o no se pudo determinar.
      - Por cada protector de clave de recuperacion: su ID
        (KeyProtectorId) y su clave numerica de 48 digitos.
      - Si existe protector de contrasena (equipos sin TPM):
        su ID y la contrasena de usuario LEIDA DEL INFORME .txt,
        porque BitLocker nunca devuelve la contrasena de usuario
        (solo el ID del protector). Si el informe no existe o no
        contiene una contrasena asociada al ID del protector actual,
        avisa de que no consta en el informe.
    Despues de mostrar los datos, permite exportarlos con confirmacion
    al mismo informe BitLocker_<equipo>_<unidad>.txt que usa la opcion
    [2], junto al .bat y al .ps1 en ps\. Si ya existe, anade un bloque
    en texto plano al final.
    Si no hay ningun protector, avisa de que hay que activar
    BitLocker primero con la opcion [2].

[0] Salir del programa
    Termina el script. No cambia el estado de ninguna unidad.

5. EL INFORME .txt GENERADO AL CIFRAR
--------------------------------------------------------------------
Al activar BitLocker (opcion [2]) se crea o se ANADEN datos al
archivo, en la misma carpeta que bitlocker.ps1:

    BitLocker_<nombre-del-equipo>_<letra>.txt
    Ejemplo:  BitLocker_PC01_C.txt

Cada activacion anade un bloque como este (historico: no borra los
anteriores, solo los anade al final):

    ========================================
    BitLocker - Clave de recuperacion
    Fecha: 2026-12-18 12:17:29
    Equipo: PC01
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
    - "ID del protector de contrasena" + "Contrasena de usuario":
      solo aparece en equipos sin TPM. Es la contrasena que el
      usuario escribio al activar y que el script guardo, porque
      BitLocker ya no la muestra despues.
    - "TPM disponible" / "Tipo de proteccion": deja constancia de
      como se protegio la unidad en ese equipo.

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
  - El informe .txt guarda la clave de recuperacion (y, sin TPM, la
    contrasena) EN TEXTO PLANO. Quien tenga ese archivo tiene acceso
    al disco. Guardalo fuera de la carpeta compartida del equipo,
    idealmente en un lugar seguro (gestor de contrasenas, sobre
    sellado, AD/Azure AD si la organizacion lo usa) y valora borrar
    el .txt de la carpeta del script una vez custodiado.
  - La clave de recuperacion de 48 digitos es la unica salida si se
    pierde la contrasena o falla el arranque: sin ella (y sin la
    contrasena en equipos sin TPM) los datos del disco se pierden.
  - La opcion [9] muestra las claves en pantalla: cuidado con
    miradas/prisas en salas compartidas.
  - La opcion [6] deja el disco sin proteccion hasta reactivarla
    con [7]: no olvidar reactivarla.
  - Descifrar con [5] deja la unidad legible sin clave al terminar.

8. NOTAS Y LIMITACIONES
--------------------------------------------------------------------
   - La deteccion comprueba si el TPM es visible para Windows
     (Get-Tpm.TpmPresent, con respaldo CIM Win32_Tpm). Un TPM
     deshabilitado en BIOS/UEFI puede no ser visible. Solo se pide
     contrasena si la consulta confirma que no hay TPM visible.
  - En equipos sin TPM la contrasena la elige el tecnico/usuario en
    el momento de cifrar (minimo 8 caracteres); BitLocker puede
    rechazar contrasenas que no cumplan la complejidad del equipo,
    en cuyo caso el script muestra el error devuelto.
  - Si BitLocker se activa por otra via (no con la opcion [2]),
    la contrasena de usuario no quedara en el informe y la opcion
    [9] solo podra mostrar su ID; la clave de recuperacion si se
    lee siempre del sistema.
  - Guardar-Id-Clave reintenta durante unos 10 segundos por si el
    protector tarda en crearse; si aun asi no hay clave de
    recuperacion y no hubo contrasena de usuario, avisa y sugiere
    revisar con:  manage-bde -protectors -get <unidad>
   - Los informes se anaden (append): si se re-cifra una unidad, el
     .txt acumula bloques con su fecha. La opcion [9] muestra la
     ultima contrasena del informe que coincide con el ID actual.
  - El script ejecuta los comandos incluidos en Windows
    (manage-bde.exe, cmdlets BitLocker/Tpm) y no necesita internet
    ni instalacion adicional.

9. RESUMEN RAPIDO DE USO
--------------------------------------------------------------------
  1. Doble clic en Ejecutar-BitLocker-Admin.bat (aceptar UAC).
  2. Elegir la unidad (normalmente C:).
  3. [1] para ver el estado si no se conoce.
  4. [2] para cifrar: confirmar con S. Si no hay TPM, escribir y
     repetir la contrasena. Apuntar/guardar el .txt generado:
     BitLocker_<equipo>_<unidad>.txt junto a bitlocker.ps1.
  5. [1] para comprobar que el cifrado avanza.
  6. [9] cuando haya que consultar el ID o la clave despues.
  7. [0] para salir.

10. LICENCIA
--------------------------------------------------------------------
  Este proyecto se distribuye bajo la licencia MIT (archivo LICENSE
  en la raiz del repositorio). Permite el uso, la modificacion y la
  redistribucion, incluso comercial, conservando el aviso de copyright
  y el texto de la licencia. Se entrega sin garantia.

====================================================================
  Sin este informe (o copia segura de sus claves) guardado,
  perder la contrasena y la clave de recuperacion significa
  perder el acceso a los datos cifrados.
====================================================================
