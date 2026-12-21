# Cambios del Administrador de BitLocker

## 21 de diciembre de 2026 · Pruebas en equipos reales

- En `C:` de Windows se completó el cifrado con TPM y después se descifró la unidad.
- En las unidades de datos `D:` y `E:` se verificaron el cifrado con contraseña y el descifrado. El script utilizó el TPM solo para la unidad de Windows.
- En un pendrive USB se probaron las dos opciones de recuperación previa al cifrado: guardar la clave fuera del USB y mostrarla en pantalla con confirmación. Tras completar el cifrado, se verificó en otro equipo que tanto la contraseña como la clave de 48 dígitos permitían desbloquear el USB y leer los archivos.
- Se verificó el inicio desde una unidad de red asignada con elevación de permisos (UAC) y desde una ruta UNC.
- Dos exportaciones de la misma recuperación con **[8]** dejaron una sola fila por protector en el inventario. El reintento con **R** funcionó tras cerrar Excel.

Consulta los [resultados y las pruebas pendientes](README.md#pruebas-en-dispositivos-reales).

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

- El TXT individual usa el nombre empresarial y la letra de unidad. Si se omite el nombre empresarial, usa el de Windows. **[8]** también consulta los TXT anteriores con el nombre de Windows.
- **[2]** y **[8]** añaden las exportaciones de todos los equipos y unidades a `BitLocker_Inventario.csv`, uno por carpeta, con UTF-8 y separador `;`. El TXT y el CSV pueden contener la clave de recuperación y la contraseña en texto plano.
- El inventario evita filas repetidas y conserva los registros anteriores cuando cambia la recuperación. Si la cabecera es incompatible, se avisa sin modificar el archivo. Los CSV individuales anteriores se conservan sin importarlos automáticamente.
- Se bloquea el archivo durante la escritura y se vuelve a leer lo añadido. Si Excel bloquea el CSV, se puede reintentar, cambiar la carpeta o conservar solo el TXT sin repetir el cifrado.
- Git excluye por nombre los informes TXT, CSV y los historiales LOG generados por la herramienta.

### Validación

- La [batería de pruebas](tests/SinTPM.Tests.ps1) incluye 101 casos automatizados en Windows PowerShell 5.1 con datos ficticios, entre ellos la exportación de diez equipos a una misma carpeta.
- En las primeras pruebas con un USB y `C:` con TPM se pausó el cifrado al llegar aproximadamente al 2 % y después se descifró cada unidad.
