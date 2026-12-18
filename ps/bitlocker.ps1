# ==============================================
# ADMINISTRADOR DE BITLOCKER
# Ejecutar como administrador
# ==============================================

# Usar la carpeta del .ps1 para guardar los informes junto al lanzador,
# independientemente del directorio desde el que se ejecute.
$CarpetaScript = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

# Funcion para seleccionar unidad
function Seleccionar-Unidad {
    do {
        Clear-Host

        Write-Host "UNIDADES DISPONIBLES" -ForegroundColor Cyan

        Get-BitLockerVolume |
            Format-Table MountPoint, VolumeStatus,
            ProtectionStatus, EncryptionPercentage -AutoSize |
            Out-Host

        $u = (Read-Host "Introduzca la unidad (C, D, E...)").Trim().ToUpper()

        if ($u -match '^[A-Z]:?$') {
            $u = $u.TrimEnd(':') + ':'

            try {
                $null = Get-BitLockerVolume -MountPoint $u -ErrorAction Stop
                return $u
            }
            catch {
                Write-Host "Unidad no disponible." -ForegroundColor Red
            }
        }
        else {
            Write-Host "Unidad incorrecta." -ForegroundColor Red
        }

        Read-Host "Pulse ENTER para continuar" | Out-Null

    } while ($true)
}

# Funcion para pedir confirmacion
function Confirmar-Operacion {
    param([string]$Mensaje)

    Write-Host ""
    Write-Host $Mensaje -ForegroundColor Yellow

    $respuesta = Read-Host "Confirma la operacion? (S/N)"

    return ($respuesta -eq "S")
}

# Funcion para ejecutar manage-bde
function Ejecutar-BDE {
    param([string[]]$Argumentos)

    & manage-bde.exe @Argumentos

    if ($LASTEXITCODE -ne 0) {
        throw "manage-bde devolvio el error $LASTEXITCODE"
    }
}

# Distinguir una ausencia confirmada de un fallo al consultar Windows.
function Obtener-EstadoTPM {
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        if ($tpm.TpmPresent -isnot [bool]) {
            throw "Get-Tpm no devolvio un valor valido para TpmPresent."
        }

        return [pscustomobject]@{
            Estado = if ($tpm.TpmPresent) { "Si" } else { "No" }
        }
    }
    catch {
        $errorGetTpm = $_.Exception.Message
    }

    try {
        $tpmCim = Get-CimInstance -Namespace "root\cimv2\Security\MicrosoftTpm" `
            -ClassName "Win32_Tpm" -ErrorAction Stop
        return [pscustomobject]@{
            Estado = if ($tpmCim) { "Si" } else { "No" }
        }
    }
    catch {
        return [pscustomobject]@{
            Estado = "No se pudo determinar"
            Detalle = "Get-Tpm: $errorGetTpm; CIM: $($_.Exception.Message)"
        }
    }
}

# Habilitar el arranque sin TPM en la directiva local. Los valores
# persistiran al salir del menu, incluso si falla la activacion posterior.
function Habilitar-BitLocker-SinTPM {
    $rutaFVE = "HKLM:\SOFTWARE\Policies\Microsoft\FVE"

    if (-not (Test-Path -LiteralPath $rutaFVE -ErrorAction Stop)) {
        New-Item -Path $rutaFVE -Force -ErrorAction Stop | Out-Null
    }

    New-ItemProperty -Path $rutaFVE -Name "EnableBDEWithNoTPM" `
        -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
    New-ItemProperty -Path $rutaFVE -Name "UseAdvancedStartup" `
        -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
}

# Funcion para pedir la contrasena de BitLocker (equipos sin TPM)
# La contrasena se escribe visible, para que el tecnico la vea al crearla
function Pedir-ClaveUsuario {
    Write-Host ""
    Write-Host "Este equipo NO tiene TPM: la unidad se cifrara con una contrasena." -ForegroundColor Yellow
    Write-Host "Minimo 8 caracteres. Dejela vacia para cancelar."

    do {
        $clave1 = Read-Host "Introduzca la contrasena de BitLocker"

        if (-not $clave1) { return $null }

        if ($clave1.Length -lt 8) {
            Write-Host "La contrasena debe tener al menos 8 caracteres." -ForegroundColor Red
            continue
        }

        $clave2 = Read-Host "Repita la contrasena"

        if ($clave1 -ceq $clave2) { return $clave1 }

        Write-Host "Las contrasenas no coinciden. Intentelo de nuevo." -ForegroundColor Red
    } while ($true)
}

# La consulta puede fallar; manage-bde aun puede ofrecer datos de recuperacion.
function Consultar-VolumenBitLocker {
    param([string]$Unidad)

    try {
        return Get-BitLockerVolume -MountPoint $Unidad -ErrorAction Stop
    }
    catch {
        return $null
    }
}

# Obtener los protectores de recuperacion (ID + clave) a partir de la consulta.
function Obtener-Protectores-Recuperacion {
    param([string]$Unidad, $Volumen)

    $protectores = @(
        $Volumen.KeyProtector | Where-Object {
            $_.KeyProtectorType -eq "RecoveryPassword" -and $_.RecoveryPassword
        }
    )

    if ($protectores.Count -gt 0) {
        return $protectores
    }

    # Respaldo: leer la salida de manage-bde -protectors -get
    $salida = & manage-bde.exe "-protectors" "-get" $Unidad 2>$null
    $lista = @()
    $idActual = $null

    foreach ($linea in $salida) {
        if ($linea -match '(\{[0-9A-Fa-f\-]{36}\})') {
            $idActual = $Matches[1]
        }

        if ($idActual -and $linea -match '(\d{6}(?:-\d{6}){7})') {
            $lista += [PSCustomObject]@{
                KeyProtectorId     = $idActual
                KeyProtectorType   = "RecoveryPassword"
                RecoveryPassword   = $Matches[1]
            }
            $idActual = $null
        }
    }

    return $lista
}

# Funcion para obtener el ID del protector de contrasena (equipos sin TPM)
function Obtener-Protector-ClaveUsuario {
    param($Volumen)

    $protector = $Volumen.KeyProtector |
        Where-Object { $_.KeyProtectorType -eq "Password" } |
        Select-Object -First 1
    return $protector.KeyProtectorId
}

# Las opciones [2] y [9] anaden bloques al mismo informe por equipo y unidad,
# de modo que cada consulta guardada conserva el historial anterior.
function Escribir-InformeBitLocker {
    param(
        [string]$Unidad,
        [object[]]$Protectores,
        [string]$EstadoTPM,
        [string]$TipoProteccion,
        [string]$IdClaveUsuario,
        [string]$ClaveUsuario = $null
    )

    $nombreArchivo = "BitLocker_{0}_{1}.txt" -f $env:COMPUTERNAME, ($Unidad.TrimEnd(':'))
    $rutaArchivo = Join-Path $CarpetaScript $nombreArchivo

    $lineas = @(
        "========================================"
        "BitLocker - Clave de recuperacion"
        "Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
        "Equipo: $env:COMPUTERNAME"
        "Unidad: $Unidad"
        "TPM disponible: $EstadoTPM"
    )
    if ($TipoProteccion) {
        $lineas += "Tipo de proteccion: $TipoProteccion"
    }
    $lineas += "----------------------------------------"

    foreach ($protector in $protectores) {
        $lineas += "ID del protector de clave: $($protector.KeyProtectorId)"
        $lineas += "Clave de recuperacion: $($protector.RecoveryPassword)"
        $lineas += ""
    }

    if ($IdClaveUsuario -or $ClaveUsuario) {
        $lineas += "ID del protector de contrasena: $(if ($idClaveUsuario) { $idClaveUsuario } else { '(no encontrado)' })"
        if ($ClaveUsuario) {
            $lineas += "Contrasena de usuario: $ClaveUsuario"
        }
        $lineas += ""
    }

    $lineas | Out-File -LiteralPath $rutaArchivo -Append -Encoding UTF8 -ErrorAction Stop
    return $rutaArchivo
}

# Funcion para guardar en un .txt el ID y la clave de recuperacion
function Guardar-Id-Clave {
    param(
        [string]$Unidad,
        [string]$EstadoTPM,
        [string]$ClaveUsuario = $null
    )

    # Windows puede tardar en devolver el protector tras aceptar la activacion.
    $protectores = @()
    for ($i = 1; $i -le 5; $i++) {
        $volumen = Consultar-VolumenBitLocker -Unidad $Unidad
        $protectores = @(Obtener-Protectores-Recuperacion -Unidad $Unidad -Volumen $volumen)
        if ($protectores.Count -gt 0) { break }
        Start-Sleep -Seconds 2
    }

    if ($protectores.Count -eq 0 -and -not $ClaveUsuario) {
        Write-Host "No se encontro ninguna clave de recuperacion en $Unidad." -ForegroundColor Yellow
        Write-Host "Ejecute: manage-bde -protectors -get $Unidad" -ForegroundColor Yellow
        return
    }

    if ($protectores.Count -eq 0) {
        throw "No se pudo leer la clave de recuperacion en $Unidad. No se genero el informe; revise los protectores antes de reiniciar."
    }

    $idClaveUsuario = $null
    if ($ClaveUsuario) {
        $idClaveUsuario = Obtener-Protector-ClaveUsuario -Volumen (Consultar-VolumenBitLocker -Unidad $Unidad)
    }

    $tipoProteccion = if ($ClaveUsuario) { 'Contrasena (sin TPM)' } else { 'TPM' }
    $rutaArchivo = Escribir-InformeBitLocker -Unidad $Unidad `
        -Protectores $protectores -EstadoTPM $EstadoTPM -TipoProteccion $tipoProteccion `
        -IdClaveUsuario $idClaveUsuario -ClaveUsuario $ClaveUsuario
    Write-Host ""
    Write-Host "ID y clave guardados en: $rutaArchivo" -ForegroundColor Green

    foreach ($protector in $protectores) {
        Write-Host "ID del protector: $($protector.KeyProtectorId)"
        Write-Host "Clave de recuperacion: $($protector.RecoveryPassword)" -ForegroundColor Yellow
    }

    if ($ClaveUsuario) {
        if ($idClaveUsuario) {
            Write-Host "ID del protector de contrasena: $idClaveUsuario"
        }
        Write-Host "Contrasena de usuario: $ClaveUsuario" -ForegroundColor Yellow
    }
}

# Funcion para mostrar en pantalla el ID y la clave de recuperacion
function Mostrar-Id-Clave {
    param([string]$Unidad)

    $tpm = Obtener-EstadoTPM
    Write-Host "ID y clave de recuperacion de la unidad $Unidad" -ForegroundColor Cyan
    Write-Host "TPM disponible: $($tpm.Estado)"

    $volumen = Consultar-VolumenBitLocker -Unidad $Unidad
    $protectores = @(Obtener-Protectores-Recuperacion -Unidad $Unidad -Volumen $volumen)
    $idClaveUsuario = Obtener-Protector-ClaveUsuario -Volumen $volumen

    if ($protectores.Count -eq 0 -and -not $idClaveUsuario) {
        Write-Host "No se encontro ninguna clave de recuperacion en $Unidad." -ForegroundColor Yellow
        Write-Host "Active BitLocker primero con la opcion [2]."
        return
    }

    foreach ($protector in $protectores) {
        Write-Host ""
        Write-Host "ID del protector: $($protector.KeyProtectorId)"
        Write-Host "Clave de recuperacion: $($protector.RecoveryPassword)" -ForegroundColor Yellow
    }

    $claveEnInforme = $null
    if ($idClaveUsuario) {
        Write-Host ""
        Write-Host "ID del protector de contrasena: $idClaveUsuario"

        # BitLocker no devuelve la contrasena de desbloqueo. Buscar el ultimo
        # bloque con el ID actual evita mostrar una contrasena de otro protector.
        $rutaInforme = Join-Path $CarpetaScript ("BitLocker_{0}_{1}.txt" -f $env:COMPUTERNAME, ($Unidad.TrimEnd(':')))
        $contenido = Get-Content -LiteralPath $rutaInforme -Raw -ErrorAction SilentlyContinue
        $idEscapado = [regex]::Escape($idClaveUsuario)
        $patron = "(?im)^ID del protector de contrasena: $idEscapado\r?\nContrasena de usuario: ([^\r\n]+)"
        $coincidencia = [regex]::Matches([string]$contenido, $patron) | Select-Object -Last 1
        if ($coincidencia) {
            $claveEnInforme = $coincidencia.Groups[1].Value
        }

        if ($claveEnInforme) {
            Write-Host "Contrasena de usuario (segun informe): $claveEnInforme" -ForegroundColor Yellow
        }
        else {
            Write-Host "Contrasena de usuario: no consta en el informe .txt" -ForegroundColor Yellow
        }
    }

    if (Confirmar-Operacion "Guardar la informacion en un .txt en texto plano en $CarpetaScript") {
        $rutaArchivo = Escribir-InformeBitLocker -Unidad $Unidad `
            -Protectores $protectores -EstadoTPM $tpm.Estado `
            -IdClaveUsuario $idClaveUsuario -ClaveUsuario $claveEnInforme
        Write-Host "Informe guardado en: $rutaArchivo" -ForegroundColor Green
    }
}

# Preparar la recuperacion antes de habilitar el cifrado sin TPM.
function Activar-BitLocker-SinTPM {
    param(
        [string]$Unidad,
        [string]$ClaveUsuario
    )

    $volumen = Get-BitLockerVolume -MountPoint $Unidad -ErrorAction Stop
    if ($volumen.VolumeStatus -ne "FullyDecrypted" -or $volumen.ProtectionStatus -ne "Off") {
        throw "Para activar BitLocker sin TPM, $Unidad debe estar totalmente descifrada y sin proteccion."
    }

    if ($volumen.KeyProtector | Where-Object { $_.KeyProtectorType -eq "Password" }) {
        throw "$Unidad ya tiene un protector de contrasena. Revise los protectores existentes antes de continuar."
    }

    # Si un intento anterior preparo la recuperacion pero no llego a cifrar,
    # reutilizar su protector evita crear otra clave en cada reintento.
    $recuperacion = @(
        $volumen.KeyProtector | Where-Object {
            $_.KeyProtectorType -eq "RecoveryPassword" -and $_.KeyProtectorId -and $_.RecoveryPassword
        }
    )

    if ($recuperacion.Count -eq 0) {
        # Preparar y comprobar la clave antes de cifrar para que la unidad
        # tenga un medio de recuperacion desde el inicio.
        Add-BitLockerKeyProtector -MountPoint $Unidad -RecoveryPasswordProtector `
            -Confirm:$false -ErrorAction Stop | Out-Null

        $volumenActual = Consultar-VolumenBitLocker -Unidad $Unidad
        $recuperacion = @(Obtener-Protectores-Recuperacion -Unidad $Unidad -Volumen $volumenActual)
        if ($recuperacion.Count -eq 0) {
            throw "No se pudo verificar el protector de recuperacion en $Unidad. No se inicio el cifrado."
        }
    }

    # La directiva afecta al arranque; una unidad de datos no la necesita.
    if ($volumen.VolumeType -eq "OperatingSystem") {
        Habilitar-BitLocker-SinTPM
    }

    $claveSegura = ConvertTo-SecureString $ClaveUsuario -AsPlainText -Force
    try {
        # Enable-BitLocker no admite el protector de contrasena y el de
        # recuperacion en la misma llamada. La recuperacion ya esta preparada.
        Enable-BitLocker -MountPoint $Unidad -PasswordProtector `
            -Password $claveSegura -Confirm:$false -ErrorAction Stop | Out-Null
    }
    finally {
        $claveSegura.Dispose()
    }

    try {
        Guardar-Id-Clave -Unidad $Unidad -EstadoTPM "No" -ClaveUsuario $ClaveUsuario
    }
    catch {
        # Un fallo de escritura no deshace la activacion aceptada por Windows.
        throw "Windows acepto la activacion de BitLocker en $Unidad, pero no se pudo completar el informe. Revise el estado y custodie la clave antes de reiniciar. Detalle: $($_.Exception.Message)"
    }
}

# Flujo de activacion de la opcion [2], independiente del bucle del menu.
function Activar-BitLocker-EnUnidad {
    param([string]$Unidad)

    if (-not (Confirmar-Operacion "Activar cifrado en $Unidad")) {
        return
    }

    $tpm = Obtener-EstadoTPM
    switch ($tpm.Estado) {
        "Si" {
            Write-Host "TPM detectado: se activara BitLocker con TPM, sin pedir contrasena." -ForegroundColor Green
            Ejecutar-BDE -Argumentos @("-on", $Unidad, "-RecoveryPassword")
            Guardar-Id-Clave -Unidad $Unidad -EstadoTPM $tpm.Estado
        }
        "No" {
            Write-Host "No se detecto TPM en este equipo." -ForegroundColor Yellow
            $claveUsuario = Pedir-ClaveUsuario
            if (-not $claveUsuario) {
                Write-Host "Activacion cancelada: no se introdujo ninguna contrasena." -ForegroundColor Yellow
                return
            }

            Activar-BitLocker-SinTPM -Unidad $Unidad -ClaveUsuario $claveUsuario
        }
        default {
            throw "Activacion cancelada: no se pudo determinar si hay TPM. $($tpm.Detalle)"
        }
    }
}

# Permitir cargar las funciones para las pruebas sin iniciar el menu.
if ($MyInvocation.InvocationName -eq '.') {
    return
}

# Comprobar permisos de administrador antes de iniciar el menu.
$admin = New-Object Security.Principal.WindowsPrincipal(
    [Security.Principal.WindowsIdentity]::GetCurrent()
)

if (-not $admin.IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)) {
    Write-Host "Ejecute PowerShell como administrador." -ForegroundColor Red
    Read-Host "Pulse ENTER para salir"
    exit
}

# Seleccionar unidad inicial
$unidad = Seleccionar-Unidad

# Menu principal
do {
    Clear-Host

    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "       ADMINISTRADOR DE BITLOCKER" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    Write-Host "Unidad seleccionada: $unidad" -ForegroundColor Yellow
    Write-Host ""

    Write-Host "[1] Comprobar estado de BitLocker"
    Write-Host "[2] Activar cifrado de la unidad"
    Write-Host "[3] Pausar cifrado o descifrado"
    Write-Host "[4] Reanudar cifrado o descifrado"
    Write-Host "[5] Descifrar unidad (quitar BitLocker)"
    Write-Host "[6] Suspender proteccion de BitLocker"
    Write-Host "[7] Reactivar proteccion de BitLocker"
    Write-Host "[8] Cambiar unidad de trabajo"
    Write-Host "[9] Mostrar ID y clave de recuperacion (exportar a .txt)"
    Write-Host ""
    Write-Host "[0] Salir del programa"
    Write-Host "========================================" -ForegroundColor Cyan

    $opcion = Read-Host "Seleccione una opcion"

    Write-Host ""

    try {
        switch ($opcion) {

            "1" {
                Write-Host "Estado de la unidad $unidad" -ForegroundColor Cyan

                Ejecutar-BDE -Argumentos @(
                    "-status", $unidad
                )
            }

            "2" {
                Activar-BitLocker-EnUnidad -Unidad $unidad
            }

            "3" {
                if (Confirmar-Operacion "Pausar cifrado o descifrado de $unidad") {

                    Ejecutar-BDE -Argumentos @(
                        "-pause", $unidad
                    )
                }
            }

            "4" {
                if (Confirmar-Operacion "Reanudar cifrado o descifrado de $unidad") {

                    Ejecutar-BDE -Argumentos @(
                        "-resume", $unidad
                    )
                }
            }

            "5" {
                Write-Host "ATENCION: La unidad quedara sin cifrar al finalizar." -ForegroundColor Red

                if (Confirmar-Operacion "Descifrar completamente $unidad") {

                    Ejecutar-BDE -Argumentos @(
                        "-off", $unidad
                    )
                }
            }

            "6" {
                Write-Host "La proteccion quedara suspendida hasta su reactivacion manual." -ForegroundColor Yellow

                if (Confirmar-Operacion "Suspender proteccion de $unidad") {

                    Suspend-BitLocker `
                        -MountPoint $unidad `
                        -RebootCount 0 `
                        -ErrorAction Stop

                    Write-Host "Proteccion suspendida." -ForegroundColor Green
                }
            }

            "7" {
                if (Confirmar-Operacion "Reactivar proteccion de $unidad") {

                    Resume-BitLocker `
                        -MountPoint $unidad `
                        -ErrorAction Stop

                    Write-Host "Proteccion reactivada." -ForegroundColor Green
                }
            }

            "8" {
                $unidad = Seleccionar-Unidad
            }

            "9" {
                Mostrar-Id-Clave -Unidad $unidad
            }

            "0" {
                Write-Host "Saliendo del programa..." -ForegroundColor Cyan
            }

            default {
                Write-Host "Opcion incorrecta." -ForegroundColor Red
            }
        }
    }
    catch {
        Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    }

    if ($opcion -ne "0" -and $opcion -ne "8") {
        Write-Host ""
        Read-Host "Pulse ENTER para volver al menu"
    }

} while ($opcion -ne "0")
