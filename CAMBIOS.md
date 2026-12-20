# Cambios del Administrador de BitLocker

## 20 de diciembre de 2026 · Trabajo con varios equipos y exportación para Excel

Cambios desde la [publicación inicial](https://github.com/manlarcoc-ifcd/bitlocker-admin/commit/fd395609f7bac549cbecce8bf775dc2452e8ce78).

**Para actualizar el kit**, copia juntos los dos archivos de [`ps/`](ps/): `Ejecutar-BitLocker-Admin.bat` y `bitlocker.ps1`. En el menú, **[8]** consulta o exporta la recuperación y **[9]** cambia de unidad.

### Inicio y selección de equipo

- El lanzador solicita elevación solo cuando hace falta. Admite rutas con espacios, pendrives, discos USB y carpetas de red. Convierte las letras de red a rutas UNC antes de elevar.
- El programa administra las unidades del ordenador donde se ejecuta PowerShell. La pantalla distingue el equipo de trabajo de la ubicación del programa.
- Al inicio se muestran Windows, TPM, fabricante, modelo y número de serie. Se explica si la edición de Windows o las herramientas disponibles impiden continuar.
- El nombre asignado por la empresa es opcional, se pide una sola vez por sesión y se conserva al cambiar de unidad. Los informes mantienen también el nombre de Windows.

### Cifrado y recuperación

- Se distingue entre Windows con o sin TPM, discos de datos y BitLocker To Go. En datos y USB se puede cifrar solo el espacio utilizado o toda la unidad.
- En Windows sin TPM y en datos se escribe la contraseña visible una vez: **Enter** acepta, **R** rectifica y **N** cancela. Con TPM, Windows no solicita contraseña de inicio desde este menú.
- Antes de cifrar se prepara o reutiliza el protector de recuperación. Se verifica el TXT en otro disco físico o servidor, o se muestran los datos en pantalla y se espera confirmación. Si falla la escritura, se puede elegir otra carpeta.
- Se comprueban la identidad del volumen y la vigencia de la recuperación antes de activar. En Windows se usa `-SkipHardwareTest` con y sin TPM. La vista de estado reconoce pruebas de hardware pendientes de activaciones anteriores.
- La vista en directo se abre al activar, reanudar o descifrar. El resumen distingue la solicitud aceptada por Windows, el progreso, la protección y el resultado de cada archivo.

### Informes TXT y CSV

- **[2]** y **[8]** generan informes por equipo y letra de unidad. El TXT añade bloques y el CSV usa UTF-8 y separador `;`. Ambos pueden contener la clave de recuperación y la contraseña en texto plano.
- El CSV evita filas repetidas y conserva los registros anteriores cuando cambia la recuperación. Si la cabecera es de una versión anterior, se mantiene el archivo y se usa `_v2.csv` o `_v3.csv`.
- Se bloquea el archivo durante la escritura y se vuelve a leer lo añadido. Si Excel bloquea el CSV, se puede reintentar, cambiar la carpeta o conservar solo el TXT sin repetir el cifrado.
- Git excluye por nombre los informes TXT, CSV y los historiales LOG generados por la herramienta.

### Validación

- La [batería de pruebas](tests/SinTPM.Tests.ps1) incluye 97 casos automatizados en Windows PowerShell 5.1 con datos ficticios.
- En las [pruebas en dispositivos reales](README.md#pruebas-en-dispositivos-reales), tanto en una unidad USB como en `C:` con TPM, el cifrado avanzó hasta aproximadamente el 2 %. A continuación se pausó y se descifró cada unidad. Quedan pendientes el cifrado completo, el desbloqueo y la recuperación con la clave de 48 dígitos.
