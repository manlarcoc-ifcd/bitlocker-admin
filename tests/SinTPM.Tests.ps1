$ErrorActionPreference = 'Stop'

# Cargar las funciones que llama el menu, sin arrancarlo.
function Read-Host { throw 'La prueba no debe abrir el menu interactivo.' }
$rutaScript = Join-Path $PSScriptRoot '..\ps\bitlocker.ps1'
. $rutaScript
$activar = { Activar-BitLocker-EnUnidad -Unidad $unidad }
$consultar = { Mostrar-Id-Clave -Unidad $unidad }

function Confirmar-Operacion { param($Mensaje) return $caso.Confirmar }
function Get-Tpm {
    [CmdletBinding()]
    param()
    if ($caso.ErrorGetTpm) { throw 'Fallo simulado de Get-Tpm.' }
    return [pscustomobject]@{ TpmPresent = $caso.TpmPresent }
}

function Get-CimInstance {
    [CmdletBinding()]
    param($Namespace, $ClassName)
    if ($Namespace -ne 'root\cimv2\Security\MicrosoftTpm' -or $ClassName -ne 'Win32_Tpm') {
        throw 'Consulta CIM inesperada.'
    }
    $caso.ConsultasCim++
    if ($caso.ErrorCim) { throw 'Fallo simulado de CIM.' }
    if ($caso.TpmCim) { return [pscustomobject]@{ IsEnabled_InitialValue = $true } }
}

function Pedir-ClaveUsuario {
    if ($caso.NoPedirClave) { throw 'No se esperaba pedir una contrasena.' }
    return $caso.Clave
}
function Write-Host { param($Mensaje, $ForegroundColor) }
function Start-Sleep { param($Seconds) }
function Ejecutar-BDE {
    param([string[]]$Argumentos)
    if (-not $caso.ActivarConTpm -or ($Argumentos -join ',') -ne "-on,$unidad,-RecoveryPassword") {
        throw 'Llamada inesperada a manage-bde.'
    }
    $caso.Llamadas.Add('Cifrado con TPM')
}
function manage-bde.exe {
    if (($args -join ',') -ne "-protectors,-get,$unidad") {
        throw 'Consulta de protectores inesperada.'
    }

    $caso.ConsultasManageBde++
    if ($caso.RecuperacionPorManageBde) {
        "  ID: $($recuperacionFicticia.KeyProtectorId)"
        "  $($recuperacionFicticia.RecoveryPassword)"
    }
}

function Get-Content {
    [CmdletBinding()]
    param($LiteralPath, [switch]$Raw)
    if ((Split-Path -Path $LiteralPath -Parent) -ne $CarpetaScript) {
        throw "Se esperaba leer el informe existente en la carpeta del script: $LiteralPath"
    }
    return $caso.InformeAnterior
}

function Get-BitLockerVolume {
    [CmdletBinding()]
    param($MountPoint)
    if ($MountPoint -ne $unidad) { throw "Unidad inesperada: $MountPoint" }
    $caso.ConsultasVolumen++
    if ($caso.ErrorVolumen) { throw 'Fallo simulado de Get-BitLockerVolume.' }
    return $caso.Volumen
}

function Test-Path {
    [CmdletBinding()]
    param($LiteralPath)
    if ($LiteralPath -ne 'HKLM:\SOFTWARE\Policies\Microsoft\FVE') { throw "Ruta inesperada: $LiteralPath" }
    return $true
}

function New-Item { throw 'No se esperaba crear la clave del registro.' }

function New-ItemProperty {
    [CmdletBinding()]
    param($Path, $Name, $Value, $PropertyType, [switch]$Force)
    if ($Path -ne 'HKLM:\SOFTWARE\Policies\Microsoft\FVE' -or
        $Value -ne 1 -or $PropertyType -ne 'DWord') {
        throw 'Configuracion FVE inesperada.'
    }
    $caso.Llamadas.Add($Name)
    if ($caso.ErrorEn -eq 'Directiva') { throw 'Fallo simulado al escribir la directiva.' }
}

function Add-BitLockerKeyProtector {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$MountPoint, [switch]$RecoveryPasswordProtector)
    if ($MountPoint -ne $unidad -or -not $RecoveryPasswordProtector) {
        throw 'Se esperaba un protector de recuperacion en la unidad de prueba.'
    }
    $caso.Llamadas.Add('Recuperacion')
    if ($caso.ErrorEn -eq 'Recuperacion') { throw 'Fallo simulado al agregar el protector.' }
    if ($caso.ErrorEn -ne 'Verificacion') { $caso.Volumen.KeyProtector += $recuperacionFicticia }
}

function Enable-BitLocker {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$MountPoint,
        [Parameter(Mandatory, ParameterSetName = 'Password')][switch]$PasswordProtector,
        [Parameter(Mandatory, ParameterSetName = 'Password')][securestring]$Password,
        [Parameter(Mandatory, ParameterSetName = 'Recovery')][switch]$RecoveryPasswordProtector
    )
    if ($MountPoint -ne $unidad -or -not $PasswordProtector -or $Password.Length -ne $caso.Clave.Length) {
        throw 'Se esperaba la contrasena de prueba en la unidad seleccionada.'
    }
    $caso.Llamadas.Add('Cifrado')
    if ($caso.ErrorEn -eq 'Cifrado') { throw 'Fallo simulado al activar BitLocker.' }
    $caso.Volumen.KeyProtector += [pscustomobject]@{
        KeyProtectorType = 'Password'
        KeyProtectorId = '{22222222-2222-2222-2222-222222222222}'
    }
}

function Out-File {
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipeline)]$InputObject,
        $LiteralPath,
        [switch]$Append,
        $Encoding
    )
    begin {
        $rutaEsperada = Join-Path $CarpetaScript ("BitLocker_{0}_C.txt" -f $env:COMPUTERNAME)
        if ($LiteralPath -ne $rutaEsperada -or -not $Append) {
            throw 'El informe debe anadirse al archivo de la unidad junto al script.'
        }
        $caso.Llamadas.Add('Informe')
        if ($caso.ErrorEn -eq 'Informe') { throw 'Fallo simulado de escritura.' }
    }
    process {
        $caso.Informe.Add($InputObject)
    }
}

function Probar-Caso {
    param(
        $Nombre, [scriptblock]$Preparar, $LlamadasEsperadas, $ErrorEsperado,
        [scriptblock]$Opcion = $activar, [scriptblock]$Comprobar = {}
    )

    $caso = @{
        Clave = 'ContrasenaSoloDePrueba'
        Confirmar = $true
        ErrorEn = ''
        TpmPresent = $false
        ConsultasCim = 0
        ConsultasVolumen = 0
        ConsultasManageBde = 0
        Volumen = [pscustomobject]@{
            VolumeType = 'OperatingSystem'
            VolumeStatus = 'FullyDecrypted'
            ProtectionStatus = 'Off'
            KeyProtector = @()
        }
        Llamadas = [System.Collections.Generic.List[string]]::new()
        Informe = [System.Collections.Generic.List[string]]::new()
    }

    & $Preparar
    $errorRecibido = ''
    try { & $Opcion } catch { $errorRecibido = $_.Exception.Message }

    $llamadas = $caso.Llamadas -join ','
    if ($llamadas -cne $LlamadasEsperadas) {
        throw "$($Nombre): se esperaba '$LlamadasEsperadas'; se obtuvo '$llamadas'. Error: $errorRecibido"
    }
    if (($ErrorEsperado -and $errorRecibido -notlike "*$ErrorEsperado*") -or
        (-not $ErrorEsperado -and $errorRecibido)) {
        throw "$($Nombre): error inesperado: $errorRecibido"
    }
    if ($LlamadasEsperadas -like '*Informe' -and -not $ErrorEsperado -and
        -not $caso.Informe.Contains("Clave de recuperacion: $($recuperacionFicticia.RecoveryPassword)")) {
        throw "$($Nombre): falta la clave de recuperacion en el informe simulado."
    }
    & $Comprobar
    Write-Output "OK: $Nombre"
}

$unidad = 'C:'
$recuperacionFicticia = [pscustomobject]@{
    KeyProtectorType = 'RecoveryPassword'
    KeyProtectorId = '{11111111-1111-1111-1111-111111111111}'
    RecoveryPassword = '000011-000022-000033-000044-000055-000066-000077-000088'
}

Probar-Caso 'Cancelar sin cambios' { $caso.Clave = '' } ''
Probar-Caso 'Preparar recuperacion antes de activar' {} 'Recuperacion,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe'
Probar-Caso 'Reutilizar recuperacion existente' { $caso.Volumen.KeyProtector += $recuperacionFicticia } `
    'EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe'
Probar-Caso 'Unidad de datos sin cambiar directiva de arranque' { $caso.Volumen.VolumeType = 'FixedData' } `
    'Recuperacion,Cifrado,Informe'
Probar-Caso 'Rechazar unidad ya cifrada' { $caso.Volumen.VolumeStatus = 'FullyEncrypted' } `
    '' 'totalmente descifrada'
Probar-Caso 'Rechazar contrasena preexistente' {
    $caso.Volumen.KeyProtector += [pscustomobject]@{ KeyProtectorType = 'Password' }
} '' 'ya tiene un protector de contrasena'
Probar-Caso 'No activar si falla la creacion del protector' { $caso.ErrorEn = 'Recuperacion' } `
    'Recuperacion' 'Fallo simulado al agregar'
Probar-Caso 'No activar sin verificar la recuperacion' { $caso.ErrorEn = 'Verificacion' } `
    'Recuperacion' 'No se pudo verificar'
Probar-Caso 'No activar si falla la directiva' { $caso.ErrorEn = 'Directiva' } `
    'Recuperacion,EnableBDEWithNoTPM' 'Fallo simulado al escribir la directiva'
Probar-Caso 'No informar exito si falla el cifrado' { $caso.ErrorEn = 'Cifrado' } `
    'Recuperacion,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado' 'Fallo simulado al activar'
Probar-Caso 'Distinguir error de informe despues de activar' { $caso.ErrorEn = 'Informe' } `
    'Recuperacion,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe' 'no se pudo completar el informe'

Probar-Caso 'TPM presente confirmado por Get-Tpm' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.Volumen.KeyProtector += $recuperacionFicticia
} 'Cifrado con TPM,Informe' -Comprobar {
    if ($caso.ConsultasCim -ne 0 -or -not $caso.Informe.Contains('TPM disponible: Si')) {
        throw 'Se esperaba un TPM confirmado sin consultar CIM.'
    }
}

Probar-Caso 'TPM presente confirmado por CIM tras un fallo de Get-Tpm' {
    $caso.ErrorGetTpm = $true
    $caso.TpmCim = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.Volumen.KeyProtector += $recuperacionFicticia
} 'Cifrado con TPM,Informe' -Comprobar {
    if ($caso.ConsultasCim -ne 1 -or -not $caso.Informe.Contains('TPM disponible: Si')) {
        throw 'Se esperaba un TPM confirmado por CIM.'
    }
}

Probar-Caso 'CIM confirma ausencia tras una respuesta de Get-Tpm incompleta' {
    $caso.TpmPresent = $null
} 'Recuperacion,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe' -Comprobar {
    if ($caso.ConsultasCim -ne 1 -or -not $caso.Informe.Contains('TPM disponible: No')) {
        throw 'Se esperaba una consulta CIM que confirmase la ausencia del TPM.'
    }
}

Probar-Caso 'TPM indeterminado: cancelar sin pedir clave ni hacer cambios' {
    $caso.ErrorGetTpm = $true
    $caso.ErrorCim = $true
    $caso.NoPedirClave = $true
} '' 'no se pudo determinar si hay TPM. Get-Tpm: Fallo simulado de Get-Tpm.; CIM: Fallo simulado de CIM.'

Probar-Caso 'Opcion 9: registrar TPM indeterminado sin impedir la exportacion' {
    $caso.ErrorGetTpm = $true
    $caso.ErrorCim = $true
    $caso.Volumen.KeyProtector += $recuperacionFicticia
} 'Informe' -Opcion $consultar -Comprobar {
    if (-not $caso.Informe.Contains('TPM disponible: No se pudo determinar')) {
        throw 'El informe debe identificar el estado indeterminado del TPM.'
    }
}

Probar-Caso 'Opcion 9: no escribir sin confirmacion' {
    $caso.Volumen.KeyProtector += $recuperacionFicticia
    $caso.Confirmar = $false
} '' -Opcion $consultar

Probar-Caso 'Opcion 9: exportar junto al script y usar solo la contrasena del protector actual' {
    $caso.Volumen.KeyProtector = @($recuperacionFicticia, [pscustomobject]@{
        KeyProtectorType = 'Password'
        KeyProtectorId = '{22222222-2222-2222-2222-222222222222}'
    })
    $caso.InformeAnterior = @'
ID del protector de contrasena: {22222222-2222-2222-2222-222222222222}
Contrasena de usuario: ValidaDePrueba

ID del protector de contrasena: {33333333-3333-3333-3333-333333333333}
Contrasena de usuario: AntiguaDePrueba
'@
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.ConsultasVolumen -ne 1 -or $caso.ConsultasManageBde -ne 0) {
        throw 'La opcion 9 debe resolver ambos protectores con una sola consulta al volumen.'
    }
    if (-not $caso.Informe.Contains('Contrasena de usuario: ValidaDePrueba') -or
        $caso.Informe.Contains('Contrasena de usuario: AntiguaDePrueba')) {
        throw 'El informe no usa la contrasena esperada.'
    }
}

Probar-Caso 'Opcion 9: usar manage-bde si falla la consulta al volumen' {
    $caso.ErrorVolumen = $true
    $caso.RecuperacionPorManageBde = $true
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.ConsultasVolumen -ne 1 -or $caso.ConsultasManageBde -ne 1) {
        throw 'Se esperaba un unico intento de consulta y una llamada de respaldo.'
    }
}

Probar-Caso 'Opcion 9: usar manage-bde si la consulta no devuelve la clave' {
    $caso.Volumen.KeyProtector = @([pscustomobject]@{ KeyProtectorType = 'RecoveryPassword' })
    $caso.RecuperacionPorManageBde = $true
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.ConsultasVolumen -ne 1 -or $caso.ConsultasManageBde -ne 1) {
        throw 'Se esperaba una consulta al volumen y una llamada de respaldo.'
    }
}
