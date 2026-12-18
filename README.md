# Administrador de BitLocker

Menú de consola en PowerShell para técnicos de soporte que administran BitLocker en equipos Windows. Reúne las operaciones habituales de `manage-bde` y los cmdlets de BitLocker sin tener que recordar su sintaxis. El código y el lanzador están en [`ps/`](ps/).

## Uso rápido

1. En un equipo con Windows Pro, Enterprise o Education y el módulo BitLocker de Windows PowerShell 5.1, abre [`ps/Ejecutar-BitLocker-Admin.bat`](ps/Ejecutar-BitLocker-Admin.bat) y acepta la solicitud de elevación.
2. Selecciona la unidad. Usa **[1] Comprobar estado** para consultar el porcentaje de cifrado y el estado de protección.
3. El menú también permite activar o quitar el cifrado, pausar o reanudar una conversión y suspender o reactivar la protección. Suspender con **[6]** deja la protección suspendida hasta reactivarla con **[7]**.
4. Usa **[9]** para consultar los protectores y la clave de recuperación de la unidad. Si confirmas la exportación, se crea `ps/BitLocker_<equipo>_<unidad>.txt`, junto al `.bat` y al `.ps1`, o se añade un bloque al archivo existente.

Consulta [`readme.txt`](readme.txt) para el detalle de las opciones del menú.

## Cifrado sin TPM

La opción **[2]** con contraseña está **verificada con mocks**. El cifrado, el arranque y la recuperación en un equipo sin TPM quedan pendientes de validación real.

La activación distingue **TPM presente**, **TPM ausente** y **estado indeterminado**. Primero consulta `Get-Tpm` y, si falla o no devuelve un valor válido, consulta `Win32_Tpm` por CIM. Si las dos consultas fallan, la opción **[2]** muestra los errores y se detiene antes de pedir una contraseña, modificar la directiva o cifrar. La opción **[9]** sigue permitiendo consultar y exportar los protectores disponibles, indicando que el estado del TPM no se pudo determinar.

1. Si se cancela al pedir la contraseña, la herramienta no hace cambios. Para continuar, la unidad debe estar totalmente descifrada, sin protección activa y sin un protector de contraseña previo.
2. Se reutiliza un protector de recuperación existente si se puede leer su clave. Si hace falta crear uno, se usa `Add-BitLockerKeyProtector -RecoveryPasswordProtector` y se comprueba que la clave se puede leer antes de habilitar el cifrado.
3. Solo para la unidad del sistema, el script fija `EnableBDEWithNoTPM` y `UseAdvancedStartup` a `1` bajo `HKLM\SOFTWARE\Policies\Microsoft\FVE`. En una unidad de datos no cambia esta directiva de arranque. La [directiva de Windows](https://learn.microsoft.com/windows/security/operating-system-security/data-protection/bitlocker/configure?tabs=os#require-additional-authentication-at-startup) determina qué protectores acepta el equipo.
4. Se llama a `Enable-BitLocker` solo con `-PasswordProtector` y la contraseña. `-RecoveryPasswordProtector` pertenece a [otro conjunto de parámetros](https://learn.microsoft.com/powershell/module/bitlocker/enable-bitlocker); combinarlos en una sola llamada causaba un error.
5. Si Windows acepta la activación, el script intenta generar el informe. Si falla la escritura, el menú avisa de que la activación ya fue aceptada: comprueba el estado con **[1]** y custodia la clave consultándola con **[9]** antes de reiniciar.

Si la activación falla después de preparar la recuperación o aplicar la directiva, esos cambios pueden quedar aplicados. El script conserva el protector de recuperación para poder reutilizarlo. Si tras un fallo aparece un protector de contraseña previo, revisa el estado antes de reintentar: el script no lo sustituye ni asocia al informe una contraseña nueva que Windows no haya aplicado.

### Custodia de claves

El script puede mostrar secretos en pantalla y guardarlos en texto plano. Las opciones **[2]** y **[9]** escriben en el mismo informe por equipo y unidad, en `ps/`. Al exportar con **[9]**, solo se incluye la contraseña de desbloqueo si un bloque anterior la identifica con el protector actual. Git excluye los informes por nombre. Guarda las claves en el sistema de custodia aprobado por tu organización; el script no hace copias automáticas en Active Directory ni Microsoft Entra ID.

## Pruebas automatizadas

Desde la raíz, ejecuta:

```powershell
powershell.exe -NoProfile -File .\tests\SinTPM.Tests.ps1
```

La prueba llama directamente a las funciones de las opciones **[2]** y **[9]**, sin abrir el menú ni depender de su estructura. Sustituye la detección de TPM, la entrada de contraseña, el registro, los cmdlets de BitLocker, `manage-bde` y la lectura y escritura de informes. No requiere permisos de administrador, Pester ni un equipo sin TPM; no cifra unidades ni escribe informes. Para **[2]**, comprueba la cancelación, el orden de las operaciones, el reintento y el manejo de errores. Para **[9]**, verifica que se consulta el volumen una sola vez y que se recurre a `manage-bde` si falla la consulta o falta la clave. También comprueba la confirmación, la ubicación del informe y que solo se incluya la contraseña asociada al protector actual.

### Prueba real pendiente

En una VM de Windows de pruebas sin TPM virtual, toma una instantánea y confirma que `Get-Tpm` indica `TpmPresent = False`. Ejecuta **[2]** sobre `C:` y custodia la clave de recuperación fuera de la VM antes de reiniciar. Comprueba que:

1. Windows acepta la contraseña en el arranque y la protección figura activa en **[1]**.
2. La unidad tiene los protectores de contraseña y recuperación.
3. La clave de recuperación permite arrancar desde la pantalla de recuperación, provocada únicamente en la VM de pruebas.

El mock verifica las decisiones y las llamadas del script; la prueba real valida que Windows y la directiva del equipo admiten el método de arranque elegido.

## Contribuciones

Para proponer un cambio, abre una incidencia o un *pull request* con la versión de Windows, la opción del menú y el comportamiento esperado. Ejecuta las pruebas con mocks antes de enviar cambios y usa datos ficticios en los ejemplos: no adjuntes informes reales, contraseñas ni claves de recuperación.

## Licencia

El código y la documentación de este repositorio se publican bajo la [licencia MIT](LICENSE). Puedes usarlos, modificarlos y redistribuirlos, también con fines comerciales. Al redistribuir copias o partes sustanciales, conserva el aviso de copyright y el texto de la licencia. El proyecto se ofrece sin garantía.

La licencia del repositorio no cambia las condiciones de uso de Windows ni de BitLocker, que son componentes de Microsoft.
