$ErrorActionPreference = 'Stop'

# Cargar las funciones que llama el menu, sin arrancarlo.
function Read-Host { throw 'La prueba no debe abrir el menu interactivo.' }
$rutaScript = Join-Path $PSScriptRoot '..\ps\bitlocker.ps1'
. $rutaScript
$leerTextoOriginal = ${function:Leer-TextoInforme}
$activar = { Ejecutar-OpcionUnidad -Unidad $unidad -Opcion '2' -IdVolumen $caso.IdVolumen }
$consultar = { Ejecutar-OpcionUnidad -Unidad $unidad -Opcion '8' -IdVolumen $caso.IdVolumen }
$verEstado = { Ejecutar-OpcionUnidad -Unidad $unidad -Opcion '1' -IdVolumen $caso.IdVolumen }
$seleccionar = { $caso.UnidadElegida = Seleccionar-Unidad }

function Confirmar-Operacion {
    param($Mensaje)
    if ($caso.ErrorEn -eq 'Sustitucion') { $caso.IdMontado = 'Otra' }
    return $caso.Confirmar
}
function Get-Tpm {
    [CmdletBinding()]
    param()
    $caso.ConsultasTpm++
    if ($caso.ErrorGetTpm) { throw 'Fallo simulado de Get-Tpm.' }
    return [pscustomobject]@{ TpmPresent = $caso.TpmPresent }
}

function Get-CimInstance {
    [CmdletBinding()]
    param($Namespace, $ClassName, $Filter)
    if ($ClassName -eq 'Win32_OperatingSystem') {
        return $caso.Sistema
    }
    if ($ClassName -eq 'Win32_ComputerSystem') {
        $caso.ConsultasEquipo++
        return $caso.Equipo
    }
    if ($ClassName -eq 'Win32_BIOS') {
        $caso.ConsultasBios++
        if ($caso.ErrorEn -eq 'BIOS') { throw 'BIOS inaccesible.' }
        return $caso.Bios
    }
    if ($ClassName -eq 'Win32_EncryptableVolume') {
        if ($Namespace -ne 'root\cimv2\Security\MicrosoftVolumeEncryption' -or
            $Filter -ne "DriveLetter = '$($caso.Unidad)'") { throw 'Consulta de progreso inesperada.' }
        if ($caso.Estados.Count) { return $caso.Estados.Dequeue() }
        return
    }
    if ($Namespace -ne 'root\cimv2\Security\MicrosoftTpm' -or $ClassName -ne 'Win32_Tpm') {
        throw 'Consulta CIM inesperada.'
    }
    $caso.ConsultasCim++
    if ($caso.ErrorCim) { throw 'Fallo simulado de CIM.' }
    if ($caso.TpmCim) { return [pscustomobject]@{ IsEnabled_InitialValue = $true } }
}

function Get-ItemProperty {
    [CmdletBinding()]
    param($LiteralPath)
    if ($LiteralPath -ne 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion') {
        throw "Ruta de Windows inesperada: $LiteralPath"
    }
    if (-not $caso.RegistroWindows) { throw 'No se pudo leer la version de Windows.' }
    return $caso.RegistroWindows
}

function Get-Command {
    [CmdletBinding()]
    param([string[]]$Name)
    foreach ($comando in $Name) {
        if ($comando -notin $caso.ComandosFaltantes) {
            [pscustomobject]@{ Name = $comando }
        }
    }
}

function Invoke-CimMethod {
    [CmdletBinding()]
    param($InputObject, $MethodName, $Arguments)
    if ($MethodName -ne 'GetConversionStatus') { throw 'Metodo CIM inesperado.' }
    return $InputObject
}

# Cada lectura devuelve el siguiente estado de Windows. Sin estados pendientes
# equivale a desconectar el dispositivo o no tener acceso a la consulta.
function Simular-Progreso {
    param([int]$Codigo, [int]$Porcentaje, [string]$Id = $caso.IdVolumen, [int]$Proteccion = 0)
    $caso.Estados.Enqueue([pscustomobject]@{
        DeviceID = $Id
        ReturnValue = [uint32]0
        ConversionStatus = [uint32]$Codigo
        EncryptionPercentage = [uint32]$Porcentaje
        ProtectionStatus = [uint32]$Proteccion
    })
}

function Read-Host {
    param([string]$Prompt, [switch]$AsSecureString)

    $caso.Prompts.Add($Prompt)
    if ($Prompt -like 'Introduzca la contrasena*') {
        if ($caso.NoPedirClave) { throw 'No se esperaba pedir una contrasena.' }
        if ($AsSecureString) { throw 'La contrasena debe poder revisarse.' }
        $caso.PeticionesClave++
        if ($caso.PeticionesClave -gt 6) { throw 'Demasiadas peticiones de contrasena.' }
        if ($caso.PeticionesClave -eq 1) {
            if ($caso.ErrorEn -eq 'Rectificar') { return 'CorregirPrueba' }
            if ($caso.ErrorEn -eq 'Corta') { return 'corta' }
        }
        return $caso.Clave
    }
    if ($Prompt -like '*Rectificar*') {
        if ($caso.ErrorEn -eq 'Rectificar' -and $caso.PeticionesClave -eq 1) { return 'R' }
        if ($caso.ErrorEn -eq 'CancelarClave') { return 'N' }
        if ($caso.ErrorEn -eq 'RotacionRecuperacion') {
            $caso.Volumen.KeyProtector = @($recuperacionRenovada)
        }
        return ''
    }

    if (-not $caso.Respuestas.Count) { throw "Pregunta inesperada: $Prompt" }
    return $caso.Respuestas.Dequeue()
}
function Write-Host {
    param($Mensaje, $ForegroundColor, [switch]$NoNewline)
    $caso.Mensajes.Add($Mensaje)
}
function Clear-Host {}
function Out-Host {}
function Esperar-Tecla {
    param([switch]$SinRefresco, [string]$Accion = 'volver al menu')
    $caso.Esperas++
    $caso.VistaEstatica = $SinRefresco.IsPresent
    $caso.AccionTecla = $Accion
    return ($SinRefresco -or $caso.Esperas -gt $caso.Refrescos)
}
function Write-Warning { param($Mensaje) $caso.Avisos.Add($Mensaje) }
function Start-Sleep { param($Seconds) }

function Get-PSDrive {
    [CmdletBinding()]
    param($Name, $PSProvider)
    if ($Name -eq 'Z') { return [pscustomobject]@{ DisplayRoot = '\\192.0.2.16\Tecnicos'; Root = 'Z:\' } }
    return [pscustomobject]@{ Root = "${Name}:\" }
}

function Ejecutar-BDE {
    param([string[]]$Argumentos)
    if ($Argumentos[0] -in '-status', '-pause', '-resume', '-off' -and $Argumentos[1] -eq $caso.IdVolumen) {
        $caso.Llamadas.Add($Argumentos[0])
        if ($caso.ErrorEn -eq 'BDE') { throw "Fallo simulado con informacion privada: $($caso.Clave)" }
        if ($Argumentos[0] -eq '-status') { return $caso.DetalleEstado }
        return
    }
    if (-not $caso.ActivarConTpm -or ($Argumentos -join ',') -ne "-on,$($caso.IdVolumen),-SkipHardwareTest") {
        throw 'Llamada inesperada a manage-bde.'
    }
    $caso.Llamadas.Add('Cifrado con TPM')
    if ($caso.TpmPendienteReinicio) {
        $caso.Volumen.KeyProtector += [pscustomobject]@{
            KeyProtectorType = 'Tpm'
            KeyProtectorId = '{33333333-3333-3333-3333-333333333333}'
        }
    }
}
function Suspend-BitLocker {
    [CmdletBinding()]
    param($MountPoint, $RebootCount)
    if ($MountPoint -ne $caso.IdVolumen) { throw 'La suspension debe usar el ID del volumen.' }
    if ($caso.Volumen.VolumeType -eq 'OperatingSystem') {
        if (-not $PSBoundParameters.ContainsKey('RebootCount') -or $RebootCount -ne 0) {
            throw 'En la unidad de Windows se esperaba RebootCount 0.'
        }
    }
    elseif ($PSBoundParameters.ContainsKey('RebootCount')) {
        throw 'En datos no se debe enviar RebootCount.'
    }
    $caso.Llamadas.Add('Suspender')
}
function Resume-BitLocker {
    [CmdletBinding()]
    param($MountPoint)
    if ($MountPoint -ne $caso.IdVolumen) { throw 'La reactivacion debe usar el ID del volumen.' }
    $caso.Llamadas.Add('Reactivar')
}

function manage-bde.exe {
    if (($args -join ',') -ne "-protectors,-get,$($caso.IdVolumen)") {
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
    param($LiteralPath, [switch]$Raw, $Encoding)
    if ($caso.Archivos.ContainsKey($LiteralPath)) { return Leer-ArchivoSimulado $LiteralPath }
    $padre = [IO.Path]::GetDirectoryName($LiteralPath)
    if ($padre -eq $CarpetaScript) {
        return $caso.InformeAnterior
    }
    if ($caso.CarpetaInformeAlternativa -and $padre -eq $caso.CarpetaInformeAlternativa) {
        return $caso.InformeAlternativo
    }
    if ($LiteralPath -notlike '*.txt') { throw "Lectura inesperada del informe: $LiteralPath" }
}

function Get-BitLockerVolume {
    [CmdletBinding()]
    param($MountPoint)
    if (-not $MountPoint) {
        $caso.ListadosVolumen++
        if ($caso.ErrorListado) {
            Write-Error 'Fallo simulado al listar las unidades.'
            if ($caso.ErrorListado -eq 'Total') { return }
        }
        return $caso.Volumen
    }
    if ($MountPoint -ne $caso.IdVolumen) { throw "ID de volumen inesperado: $MountPoint" }
    $caso.ConsultasVolumen++
    if ($caso.ErrorVolumen) { throw 'Fallo simulado de Get-BitLockerVolume.' }
    # Windows devuelve una instantanea, no una referencia a un objeto que
    # se actualice cuando cambien los protectores durante las preguntas.
    return ($caso.Volumen | Select-Object *)
}

# Las unidades y carpetas de los casos USB son ficticias. E: y F: comparten disco.
function Get-Volume {
    [CmdletBinding()]
    param([char]$DriveLetter, [string]$FilePath)
    if ($FilePath) {
        if ($FilePath -like '\\*') { throw 'No se debe consultar Get-Volume para la red.' }
        $letra = $FilePath[0]
        $id = if ($letra -eq $caso.Unidad[0]) { $caso.IdMontado } else { $letra.ToString() }
        return [pscustomobject]@{ UniqueId = $id; DriveLetter = $letra; DriveType = $caso.Origen }
    }
    if ($DriveLetter -ne $caso.Unidad[0]) { throw "Letra inesperada: $DriveLetter" }
    return [pscustomobject]@{
        UniqueId = $caso.IdMontado
        DriveLetter = $DriveLetter
        DriveType = $caso.Tipo
        Size = 64GB
    }
}

function Get-Partition {
    [CmdletBinding()]
    param($Volume)
    $numero = if ($Volume.DriveLetter -in 'E', 'F') { 3 } elseif ($Volume.DriveLetter -eq 'X') { 4 } else { 0 }
    return [pscustomobject]@{ DiskNumber = $numero }
}

function Get-Disk {
    [CmdletBinding()]
    param($Number)
    return [pscustomobject]@{ Number = $Number; BusType = $caso.Bus }
}

function Get-Item {
    [CmdletBinding()]
    param($LiteralPath)
    if ($LiteralPath -eq 'X:\Inexistente') { throw 'Carpeta inexistente.' }
    return [pscustomobject]@{
        PSIsContainer = $true
        PSProvider = [pscustomobject]@{ Name = 'FileSystem' }
        FullName = $LiteralPath
    }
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
    if ($MountPoint -ne $caso.IdVolumen -or -not $RecoveryPasswordProtector) {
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
        [switch]$UsedSpaceOnly,
        [switch]$SkipHardwareTest,
        [Parameter(Mandatory, ParameterSetName = 'Password')][switch]$PasswordProtector,
        [Parameter(Mandatory, ParameterSetName = 'Password')][securestring]$Password,
        [Parameter(Mandatory, ParameterSetName = 'Recovery')][switch]$RecoveryPasswordProtector
    )
    if ($MountPoint -ne $caso.IdVolumen -or -not $PasswordProtector -or
        [Net.NetworkCredential]::new('', $Password).Password -cne $caso.Clave) {
        throw 'Se esperaba la contrasena de prueba en la unidad seleccionada.'
    }
    if ($SkipHardwareTest.IsPresent -ne ($caso.Volumen.VolumeType -eq 'OperatingSystem')) {
        throw 'SkipHardwareTest solo se usa en Windows.'
    }
    $caso.SoloUsado = $UsedSpaceOnly.IsPresent
    $caso.Llamadas.Add('Cifrado')
    if ($caso.ErrorEn -eq 'Cifrado') { throw 'Fallo simulado al activar BitLocker.' }
    $caso.Volumen.KeyProtector += [pscustomobject]@{
        KeyProtectorType = 'Password'
        KeyProtectorId = '{22222222-2222-2222-2222-222222222222}'
    }
}

# Ejecutar la serializacion, escritura y relectura reales sobre archivos
# en memoria. Nunca abrir rutas de red o discos de los casos simulados.
function Leer-ArchivoSimulado {
    param($Ruta)
    return [Text.Encoding]::UTF8.GetString($caso.Archivos[$Ruta].ToArray()).TrimStart([char]0xfeff)
}

function Abrir-ArchivoInforme {
    param([string]$Ruta)
    if ($Ruta -like '*.txt') {
        if ($caso.ErrorEn -eq 'SoloLectura' -and $Ruta -like '\\192.0.2.16\Tecnicos\*.txt') {
            $caso.Llamadas.Add('SoloLectura')
            throw 'Carpeta de solo lectura.'
        }
        $nombre = if ($caso.NombreTxtEsperado) { $caso.NombreTxtEsperado } else { $env:COMPUTERNAME }
        $rutaEsperada = [IO.Path]::Combine($caso.CarpetaEsperada, ("BitLocker_{0}_{1}.txt" -f $nombre, $caso.Unidad[0]))
        if ($Ruta -ne $rutaEsperada) { throw "Destino de informe inesperado: $Ruta" }
        $caso.RutaTxt = $Ruta
        $caso.Llamadas.Add('Informe')
        if ($caso.ErrorEn -eq 'Informe') { throw 'Fallo simulado de escritura.' }
        if ($caso.ErrorEn -eq 'InformeTrasCifrado' -and
            @($caso.Llamadas | Where-Object { $_ -eq 'Informe' }).Count -gt 1) {
            throw 'Fallo simulado al anadir la contrasena.'
        }
        if ($caso.ErrorEn -eq 'SustitucionFinal') { $caso.IdMontado = 'Otra' }
        if ($caso.ErrorEn -eq 'RotacionTrasInforme') { $caso.Volumen.KeyProtector = @($recuperacionRenovada) }
    }
    elseif ($Ruta -like '*.csv') {
        if ([IO.Path]::GetFileName($Ruta) -cne 'BitLocker_Inventario.csv') { throw "CSV inesperado: $Ruta" }
        $caso.RutaCsv = $Ruta
        $caso.IntentosCsv++
        if ($caso.ErrorEn -eq 'CsvOcupado' -and $caso.IntentosCsv -eq 1) { throw 'Cierre Excel.' }
    }
    else { throw "Archivo inesperado: $Ruta" }
    $archivo = [IO.MemoryStream]::new()
    if ($caso.Archivos.ContainsKey($Ruta)) {
        $bytes = $caso.Archivos[$Ruta].ToArray()
        $archivo.Write($bytes, 0, $bytes.Length)
    }
    $caso.Archivos[$Ruta] = $archivo
    return $archivo
}

function Leer-TextoInforme {
    param($Archivo, [long]$Posicion)
    $texto = & $leerTextoOriginal -Archivo $Archivo -Posicion $Posicion
    if ($caso.ErrorEn -eq 'LecturaTXT' -and $texto) { return 'Bloque incompleto' }
    if ($caso.ErrorEn -eq 'LecturaCSV' -and $texto -like '*IDProtectorRecuperacion*') { return 'Fila incompleta' }
    return $texto
}

function Probar-Caso {
    param(
        $Nombre, [scriptblock]$Preparar, $LlamadasEsperadas, $ErrorEsperado,
        [scriptblock]$Opcion = $activar, [scriptblock]$Comprobar = {}
    )

    $script:NombreEquipoEmpresa = $null
    $script:HardwareEquipo = $null
    $script:Resultado = [ordered]@{}
    $caso = @{
        Unidad = 'C:'
        IdVolumen = '\\?\Volume{aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa}\'
        CarpetaScript = 'C:\Herramienta'
        CarpetaEsperada = 'C:\Herramienta'
        Respuestas = [System.Collections.Generic.Queue[string]]::new()
        Mensajes = [System.Collections.Generic.List[string]]::new()
        Prompts = [System.Collections.Generic.List[string]]::new()
        Avisos = [System.Collections.Generic.List[string]]::new()
        Estados = [System.Collections.Generic.Queue[object]]::new()
        Archivos = @{}
        IntentosCsv = 0
        ConsultasEquipo = 0
        ConsultasBios = 0
        Equipo = [pscustomobject]@{Manufacturer = 'Fabricante ficticio'; Model = 'Modelo de prueba'}
        Bios = [pscustomobject]@{SerialNumber = ' 00123 '}
        Refrescos = 0
        Esperas = 0
        PeticionesClave = 0
        ConsultasTpm = 0
        Clave = 'ContrasenaSoloDePrueba'
        Confirmar = $true
        ErrorEn = ''
        TpmPresent = $false
        ConsultasCim = 0
        ConsultasVolumen = 0
        ListadosVolumen = 0
        ConsultasManageBde = 0
        Volumen = [pscustomobject]@{
            VolumeType = 'OperatingSystem'
            VolumeStatus = 'FullyDecrypted'
            LockStatus = 'Unlocked'
            ProtectionStatus = 'Off'
            KeyProtector = @()
        }
        Llamadas = [System.Collections.Generic.List[string]]::new()
        Informe = @()
        FilasCsv = @()
    }

    $caso.IdMontado = $caso.IdVolumen
    & $Preparar
    $unidad = $caso.Unidad
    $CarpetaScript = $caso.CarpetaScript
    # En la activacion de Windows se usa por defecto un destino en otro disco.
    if (-not $caso.EsDatos -and $Opcion -eq $activar -and $caso.Respuestas.Count -eq 0) {
        $caso.Respuestas.Enqueue('X:\Custodia')
        $caso.CarpetaEsperada = 'X:\Custodia'
    }
    if ($caso.ErrorEn -in 'Informe', 'LecturaTXT') { $caso.Respuestas.Enqueue('') }
    $errorRecibido = ''
    try { & $Opcion } catch { $errorRecibido = $_.Exception.Message }

    if ($caso.RutaTxt -and $caso.Archivos.ContainsKey($caso.RutaTxt)) {
        $caso.Informe = (Leer-ArchivoSimulado $caso.RutaTxt) -split '\r?\n'
    }
    if ($caso.RutaCsv -and $caso.Archivos.ContainsKey($caso.RutaCsv)) {
        $texto = Leer-ArchivoSimulado $caso.RutaCsv
        if ($texto) { $caso.FilasCsv = @(ConvertFrom-Csv -InputObject $texto -Delimiter ';') }
    }
    $llamadas = $caso.Llamadas -join ','
    if ($llamadas -cne $LlamadasEsperadas) {
        throw "$($Nombre): se esperaba '$LlamadasEsperadas'; se obtuvo '$llamadas'. Error: $errorRecibido"
    }
    if (($ErrorEsperado -and $errorRecibido -notlike "*$ErrorEsperado*") -or
        (-not $ErrorEsperado -and $errorRecibido)) {
        throw "$($Nombre): error inesperado: $errorRecibido"
    }
    if ($caso.Llamadas.Contains('Informe') -and $caso.ErrorEn -notin 'Informe', 'LecturaTXT' -and
        -not ($caso.Informe -match '^Clave de recuperacion: (?:\d{6}-){7}\d{6}$')) {
        throw "$($Nombre): falta la clave de recuperacion en el informe simulado."
    }
    if ($caso.Avisos.Count) {
        throw "$($Nombre): aviso inesperado: $($caso.Avisos)"
    }
    $resumen = $script:Resultado.Values -join "`n"
    if (($caso.Clave -and $resumen.Contains($caso.Clave)) -or
        $resumen -match '(\d{6}-){7}\d{6}|\{[0-9a-f-]{36}\}|ValidaDePrueba|AntiguaDePrueba') {
        throw "$($Nombre): el resumen contiene datos privados."
    }
    if ($caso.EsDatos) {
        if ($caso.ConsultasTpm -or $caso.ConsultasCim) { throw "$($Nombre): consulta de TPM para datos." }
    }
    & $Comprobar
    Write-Output "OK: $Nombre"
}

function Simular-Datos {
    param([string]$Modo = '2', [string]$Tipo = 'Removable', [string]$Bus = 'USB')
    $caso.Unidad = 'E:'
    $caso.CarpetaScript = 'C:\Herramienta'
    $caso.CarpetaEsperada = $caso.CarpetaScript
    $caso.EsDatos = $true
    $caso.Volumen.VolumeType = 'Data'
    $caso.Tipo = $Tipo
    $caso.Bus = $Bus
    if ($Modo) { $caso.Respuestas.Enqueue($Modo) }
}

function Comprobar-SalidaInicial {
    param([string]$Motivo, [int]$ListadosEsperados = 0)

    $pantalla = $caso.Mensajes -join "`n"
    if ($caso.UnidadElegida -or $caso.ListadosVolumen -ne $ListadosEsperados -or
        $caso.Esperas -ne 1 -or -not $caso.VistaEstatica -or $caso.AccionTecla -ne 'salir' -or
        $pantalla -notlike "*$Motivo*" -or $pantalla -notmatch 'Pulse cualquier tecla para salir' -or
        $pantalla -match 'Unidades disponibles:') {
        throw 'El arranque debia explicar el motivo, esperar una tecla y salir sin elegir unidad.'
    }
}

$recuperacionFicticia = [pscustomobject]@{
    KeyProtectorType = 'RecoveryPassword'
    KeyProtectorId = '{11111111-1111-1111-1111-111111111111}'
    RecoveryPassword = '000011-000022-000033-000044-000055-000066-000077-000088'
}
$recuperacionRenovada = [pscustomobject]@{
    KeyProtectorType = 'RecoveryPassword'
    KeyProtectorId = '{44444444-4444-4444-4444-444444444444}'
    RecoveryPassword = '000099-000110-000121-000132-000143-000154-000165-000176'
}

Probar-Caso 'Inicio: mostrar Windows 11 y permitir seleccionar una unidad sin TPM' {
    $caso.Sistema = [pscustomobject]@{ Caption = 'Microsoft Windows 11 Pro'; BuildNumber = '26200'; OperatingSystemSKU = 48 }
    $caso.RegistroWindows = [pscustomobject]@{ ProductName = 'Windows 10 Pro'; DisplayVersion = '25H2'; EditionID = 'Professional' }
    $caso.ErrorListado = 'Parcial'
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('C')
} '' -Opcion $seleccionar -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($caso.UnidadElegida.Letra -ne 'C:' -or $caso.UnidadElegida.IdVolumen -ne $caso.IdMontado -or $caso.Esperas -or
        $pantalla -notmatch '(?s)Windows 11 Pro \| version 25H2 \| compilacion 26200.*TPM: Ausente.*Unidades disponibles:') {
        throw 'No se mostro el equipo correcto o se bloqueo un Windows compatible.'
    }
}

Probar-Caso 'Inicio: Windows Home con TPM espera una tecla y no lista unidades' {
    $caso.RegistroWindows = [pscustomobject]@{ DisplayVersion = '25H2'; EditionID = 'Core'; CurrentBuildNumber = '26200' }
    $caso.TpmPresent = $true
} '' -Opcion $seleccionar -Comprobar {
    Comprobar-SalidaInicial 'Windows Home no permite activar BitLocker'
    if ($caso.Mensajes -notcontains 'TPM: Presente') { throw 'No se mostro el estado del TPM.' }
}

Probar-Caso 'Inicio: reconocer Home Single Language sin acceso al registro' {
    $caso.Sistema = [pscustomobject]@{ Caption = 'Microsoft Windows 11 Home Single Language'; OperatingSystemSKU = 100 }
} '' -Opcion $seleccionar -Comprobar {
    Comprobar-SalidaInicial 'Windows Home no permite activar BitLocker'
}

Probar-Caso 'Inicio: avisar si falta una herramienta de BitLocker' {
    $caso.Sistema = [pscustomobject]@{ Caption = 'Microsoft Windows 10 IoT Enterprise LTSC'; OperatingSystemSKU = 191 }
    $caso.ComandosFaltantes = 'Enable-BitLocker'
} '' -Opcion $seleccionar -Comprobar {
    Comprobar-SalidaInicial 'Faltan herramientas de BitLocker: Enable-BitLocker'
}

Probar-Caso 'Inicio: la imposibilidad de consultar unidades se explica antes de salir' {
    $caso.ErrorListado = 'Total'
} '' -Opcion $seleccionar -Comprobar {
    Comprobar-SalidaInicial 'No se pudieron consultar las unidades' -ListadosEsperados 1
}

Probar-Caso 'Inicio: TPM indeterminado no bloquea la seleccion' {
    $caso.Sistema = [pscustomobject]@{ Caption = 'Microsoft Windows 10 IoT Enterprise LTSC'; OperatingSystemSKU = 191 }
    $caso.ErrorGetTpm = $true
    $caso.ErrorCim = $true
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('C')
} '' -Opcion $seleccionar -Comprobar {
    if ($caso.UnidadElegida.Letra -ne 'C:' -or $caso.Esperas -or
        $caso.Mensajes -notcontains 'TPM: No se pudo determinar') {
        throw 'Un TPM indeterminado debe mostrarse sin bloquear el menu.'
    }
}

foreach ($nombreEmpresa in '  Oficina; Mesa 3  ', '') {
    Probar-Caso "Inicio y [8]: una sola pregunta al cambiar de unidad con nombre '$nombreEmpresa'" {
        $caso.CarpetaScript = 'C:\Herramienta'
        $caso.CarpetaEsperada = $caso.CarpetaScript
        $caso.Volumen.KeyProtector = @($recuperacionFicticia, $recuperacionRenovada)
        $caso.NombreTxtEsperado = $nombreEmpresa.Trim()
        # Repetir una letra incorrecta, elegir C:, cambiar a E: y exportar junto al script.
        foreach ($respuesta in $nombreEmpresa, '??', '', 'C', 'E', '2') {
            $caso.Respuestas.Enqueue($respuesta)
        }
    } 'Informe' -Opcion {
        $primera = Seleccionar-Unidad
        $caso.Unidad = 'E:'
        $caso.Volumen.VolumeType = 'Data'
        $otra = Seleccionar-Unidad -UnidadActual $primera.Letra
        Mostrar-Id-Clave -Unidad $otra.Letra -IdVolumen $otra.IdVolumen
    } -Comprobar {
        if (@($caso.Prompts -like '*empresa*').Count -ne 1 -or $caso.Respuestas.Count) {
            throw 'El nombre del equipo solo debe pedirse una vez por sesion.'
        }
        $nombreEsperado = $nombreEmpresa.Trim()
        if (($nombreEsperado -and $caso.Informe -cnotcontains "Nombre asignado por la empresa: $nombreEsperado") -or
            (-not $nombreEsperado -and ($caso.Informe -like 'Nombre asignado por la empresa:*')) -or
            $caso.Informe -notcontains "Equipo: $env:COMPUTERNAME") {
            throw 'El TXT no conserva correctamente los nombres del equipo.'
        }
        if ($caso.RutaCsv -ne 'C:\Herramienta\BitLocker_Inventario.csv' -or $caso.FilasCsv.Count -ne 2 -or
            ($caso.FilasCsv | Where-Object { $_.Equipo -ne $env:COMPUTERNAME -or $_.NombreEquipoEmpresa -cne $nombreEsperado })) {
            throw 'El inventario debe conservar ambos nombres en cada fila.'
        }
    }
}

Probar-Caso 'Cancelar sin cambios' { $caso.Clave = '' } ''
Probar-Caso 'Preparar recuperacion antes de activar' {} 'Recuperacion,Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe,-status' -Comprobar {
    if ($caso.PeticionesClave -ne 1 -or $caso.FilasCsv[0].Contrasena -cne $caso.Clave -or
        $resumen -notmatch 'TXT de recuperacion y contrasena verificado' -or
        $resumen -notmatch 'CSV verificado' -or $resumen -notmatch 'Windows acepto') {
        throw 'El resumen o la exportacion de Windows sin TPM no reflejan la activacion.'
    }
}
Probar-Caso 'Reutilizar recuperacion existente' { $caso.Volumen.KeyProtector += $recuperacionFicticia } `
    'Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe,-status'
Probar-Caso 'Disco secundario: contrasena sin directiva de arranque' {
    Simular-Datos -Tipo 'Fixed' -Bus 'SATA'
    $caso.Volumen.VolumeType = 'FixedData'
} 'Recuperacion,Informe,Cifrado,Informe,-status'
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
    'Recuperacion,Informe,EnableBDEWithNoTPM' 'Fallo simulado al escribir la directiva'
Probar-Caso 'No informar exito si falla el cifrado' { $caso.ErrorEn = 'Cifrado' } `
    'Recuperacion,Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado' 'Fallo simulado al activar'
Probar-Caso 'No iniciar el cifrado si falla el informe de recuperacion' { $caso.ErrorEn = 'Informe' } `
    'Recuperacion,Informe' 'No se pudo guardar la recuperacion'
Probar-Caso 'Avisar si falla el informe de contrasena tras activar' { $caso.ErrorEn = 'InformeTrasCifrado' } `
    'Recuperacion,Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe,-status' -Comprobar {
    if ($resumen -notmatch 'no se pudo completar el informe con la contrasena' -or
        $resumen -notmatch 'Windows acepto' -or $resumen -notmatch 'TXT de recuperacion verificado' -or
        $caso.FilasCsv[0].Contrasena -cne $caso.Clave) {
        throw 'Tras aceptar Windows se debe conservar el resultado parcial de la escritura.'
    }
}

Probar-Caso 'Windows sin carpeta: mostrar la recuperacion en pantalla y esperar antes de cifrar' {
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('')
} 'Recuperacion,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,-status' -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'otro disco fisico' -or
        $pantalla -notmatch 'No se guardara ningun archivo' -or
        $pantalla -notmatch 'Clave de recuperacion: 000011-000022-' -or
        $pantalla -notmatch 'opcion \[8\]' -or
        ($caso.Prompts -join "`n") -notmatch 'Pulse ENTER para iniciar el cifrado' -or
        $pantalla -notmatch 'Contrasena de usuario: ContrasenaSoloDePrueba' -or
        $pantalla -notmatch 'no puede volver a mostrarla') {
        throw 'Se debio mostrar la recuperacion y la contrasena en pantalla antes de cifrar.'
    }
    if ($caso.Informe.Count) { throw 'No se debio crear un informe sin carpeta.' }
}

Probar-Caso 'Windows sin carpeta: cancelar tras ver la recuperacion sin iniciar el cifrado' {
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('N')
} 'Recuperacion' -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'Clave de recuperacion: 000011-000022-' -or
        $pantalla -notmatch 'Cifrado cancelado' -or
        $caso.Informe.Count) {
        throw 'La cancelacion debio conservar la clave en pantalla y no cifrar.'
    }
}

Probar-Caso 'Windows: rechazar otra particion del mismo disco y aceptar otro disco' {
    $caso.Respuestas.Enqueue('D:\Custodia')
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.CarpetaEsperada = 'X:\Custodia'
} 'Recuperacion,Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe,-status' -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'otro disco fisico que el de C:') {
        throw 'No se rechazo la carpeta de otra particion del mismo disco.'
    }
}

Probar-Caso 'TPM presente confirmado por Get-Tpm' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.Volumen.KeyProtector += $recuperacionFicticia
} 'Informe,Cifrado con TPM,-status' -Comprobar {
    if ($caso.ConsultasCim -ne 0 -or -not $caso.Informe.Contains('TPM disponible: Si')) {
        throw 'Se esperaba un TPM confirmado sin consultar CIM.'
    }
}

Probar-Caso 'TPM: preparar recuperacion y guardar informe antes de activar' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
} 'Recuperacion,Informe,Cifrado con TPM,-status'

Probar-Caso 'TPM: avisar del reinicio pendiente tras manage-bde -on' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.TpmPendienteReinicio = $true
    Simular-Progreso 0 0
} 'Recuperacion,Informe,Cifrado con TPM,-status' -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'Cifrado pendiente de reinicio' -or
        $pantalla -notmatch 'prueba de hardware' -or $pantalla -notmatch 'Proteccion: Desactivada' -or
        $resumen -notmatch 'Windows acepto' -or $resumen -match 'Cifrado completado') {
        throw 'Se debio avisar del reinicio pendiente tras activar con TPM.'
    }
}

Probar-Caso 'TPM sin carpeta: mostrar la recuperacion en pantalla y activar tras confirmar' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('')
} 'Recuperacion,Cifrado con TPM,-status' -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'Clave de recuperacion: 000011-000022-' -or
        $pantalla -notmatch 'opcion \[8\]' -or
        ($caso.Prompts -join "`n") -notmatch 'Pulse ENTER para iniciar el cifrado' -or
        $caso.Informe.Count) {
        throw 'Con TPM y sin carpeta se debio mostrar la clave antes de activar.'
    }
}

Probar-Caso 'TPM sin carpeta: no activar si se cancela tras ver la clave' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('N')
} 'Recuperacion' -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Cifrado cancelado') {
        throw 'La cancelacion debio impedir la activacion con TPM.'
    }
}

Probar-Caso 'TPM: no iniciar el cifrado si no se puede guardar el informe' {
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.ErrorEn = 'Informe'
} 'Recuperacion,Informe' 'No se pudo guardar la recuperacion'

Probar-Caso 'TPM presente confirmado por CIM tras un fallo de Get-Tpm' {
    $caso.ErrorGetTpm = $true
    $caso.TpmCim = $true
    $caso.ActivarConTpm = $true
    $caso.NoPedirClave = $true
    $caso.Volumen.KeyProtector += $recuperacionFicticia
} 'Informe,Cifrado con TPM,-status' -Comprobar {
    if ($caso.ConsultasCim -ne 1 -or -not $caso.Informe.Contains('TPM disponible: Si')) {
        throw 'Se esperaba un TPM confirmado por CIM.'
    }
}

Probar-Caso 'CIM confirma ausencia tras una respuesta de Get-Tpm incompleta' {
    $caso.TpmPresent = $null
} 'Recuperacion,Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe,-status' -Comprobar {
    if ($caso.ConsultasCim -ne 1 -or -not $caso.Informe.Contains('TPM disponible: No')) {
        throw 'Se esperaba una consulta CIM que confirmase la ausencia del TPM.'
    }
}

Probar-Caso 'TPM indeterminado: cancelar sin pedir clave ni hacer cambios' {
    $caso.ErrorGetTpm = $true
    $caso.ErrorCim = $true
    $caso.NoPedirClave = $true
} '' 'no se pudo determinar si hay TPM. Get-Tpm: Fallo simulado de Get-Tpm.; CIM: Fallo simulado de CIM.'

Probar-Caso 'Opcion 8: registrar TPM indeterminado sin impedir la exportacion' {
    $caso.ErrorGetTpm = $true
    $caso.ErrorCim = $true
    $caso.Volumen.KeyProtector += $recuperacionFicticia
    $caso.Respuestas.Enqueue('1')
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.CarpetaEsperada = 'X:\Custodia'
} 'Informe' -Opcion $consultar -Comprobar {
    if (-not $caso.Informe.Contains('TPM disponible: No se pudo determinar')) {
        throw 'El informe debe identificar el estado indeterminado del TPM.'
    }
}

Probar-Caso 'Opcion 8: dejar los datos en pantalla para una foto sin guardar archivo' {
    $caso.Volumen.KeyProtector += $recuperacionFicticia
    $caso.Respuestas.Enqueue('0')
} '' -Opcion $consultar -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($resumen -notmatch 'Solo pantalla' -or $caso.Archivos.Count -or
        $pantalla -notmatch 'Clave de recuperacion: 000011-000022-' -or
        $pantalla -notmatch 'No se guardo ningun archivo') {
        throw 'La opcion 8 no mantuvo la clave en pantalla para la foto.'
    }
}

Probar-Caso 'Opcion 8: guardar junto al script si la unidad ya esta cifrada y usar la contrasena actual' {
    $caso.Volumen.VolumeStatus = 'FullyEncrypted'
    $caso.Volumen.ProtectionStatus = 'On'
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
    $caso.Respuestas.Enqueue('2')
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.ConsultasManageBde -ne 0 -or
        -not (($caso.Mensajes -join "`n") -match 'dentro de la unidad solo si ya esta cifrada')) {
        throw 'La opcion 8 no uso el informe junto al script ya cifrado.'
    }
    if (-not $caso.Informe.Contains('Contrasena de usuario: ValidaDePrueba') -or
        $caso.Informe.Contains('Contrasena de usuario: AntiguaDePrueba')) {
        throw 'El informe no usa la contrasena esperada.'
    }
    if ($resumen -notmatch 'TXT verificado' -or $resumen -notmatch 'CSV verificado') {
        throw 'El resumen debe confirmar ambos archivos.'
    }
}

Probar-Caso 'Opcion 8: no guardar junto al script si la unidad aun no esta cifrada' {
    $caso.Volumen.KeyProtector += $recuperacionFicticia
    $caso.Respuestas.Enqueue('2')
} '' -Opcion $consultar -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'No se puede guardar junto al script' -or
        $resumen -notmatch 'Destino no valido' -or $caso.Archivos.Count) {
        throw 'Se debio rechazar el informe dentro de una unidad sin cifrar.'
    }
}

Probar-Caso 'Opcion 8: buscar la contrasena en otra carpeta y mostrarla en pantalla' {
    $caso.Volumen.KeyProtector = @($recuperacionFicticia, [pscustomobject]@{
        KeyProtectorType = 'Password'
        KeyProtectorId = '{22222222-2222-2222-2222-222222222222}'
    })
    $caso.CarpetaInformeAlternativa = 'X:\Custodia'
    $caso.InformeAlternativo = @'
ID del protector de contrasena: {22222222-2222-2222-2222-222222222222}
Contrasena de usuario: ValidaDePrueba
'@
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.Respuestas.Enqueue('0')
} '' -Opcion $consultar -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'Contrasena de usuario \(segun informe\): ValidaDePrueba' -or
        $resumen -notmatch 'Solo pantalla') {
        throw 'No se mostro la contrasena encontrada en la carpeta indicada.'
    }
}

Probar-Caso 'Opcion 8: consultar el TXT de Windows si el empresarial no contiene el ID actual' {
    Simular-Datos -Modo ''
    $script:NombreEquipoEmpresa = 'Mesa 7'
    $caso.Volumen.KeyProtector = @($recuperacionFicticia, [pscustomobject]@{
        KeyProtectorType = 'Password'
        KeyProtectorId = '{22222222-2222-2222-2222-222222222222}'
    })
    $anterior = "ID del protector de contrasena: {22222222-2222-2222-2222-222222222222}`r`nContrasena de usuario: ValidaDePrueba"
    $otro = "ID del protector de contrasena: {33333333-3333-3333-3333-333333333333}`r`nContrasena de usuario: AntiguaDePrueba"
    $caso.Archivos["C:\Herramienta\BitLocker_$($env:COMPUTERNAME)_E.txt"] = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($anterior))
    $caso.Archivos['C:\Herramienta\BitLocker_Mesa 7_E.txt'] = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($otro))
    $caso.Respuestas.Enqueue('0')
} '' -Opcion $consultar -Comprobar {
    if ($caso.Mensajes -notcontains 'Contrasena de usuario (segun informe): ValidaDePrueba' -or
        $caso.Mensajes -match 'AntiguaDePrueba' -or $caso.Prompts.Count -ne 1) {
        throw 'No se localizo el informe anterior por el ID de contrasena vigente.'
    }
}

Probar-Caso 'Opcion 8: usar manage-bde si falla la consulta al volumen' {
    $caso.ErrorVolumen = $true
    $caso.RecuperacionPorManageBde = $true
    $caso.Respuestas.Enqueue('1')
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.CarpetaEsperada = 'X:\Custodia'
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.ConsultasVolumen -ne 1 -or $caso.ConsultasManageBde -ne 1) {
        throw 'Se esperaba un unico intento de consulta y una llamada de respaldo.'
    }
}

Probar-Caso 'Opcion 8: usar manage-bde si la consulta no devuelve la clave' {
    $caso.Volumen.KeyProtector = @([pscustomobject]@{ KeyProtectorType = 'RecoveryPassword' })
    $caso.RecuperacionPorManageBde = $true
    $caso.Respuestas.Enqueue('1')
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.CarpetaEsperada = 'X:\Custodia'
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.ConsultasVolumen -ne 1 -or $caso.ConsultasManageBde -ne 1) {
        throw 'Se esperaba una consulta al volumen y una llamada de respaldo.'
    }
}

Probar-Caso 'USB en equipo con TPM: espacio usado y recuperacion antes del cifrado' {
    Simular-Datos -Modo '1'
    $caso.TpmPresent = $true
} 'Recuperacion,Informe,Cifrado,Informe,-status' -Comprobar {
    if (-not $caso.SoloUsado -or $caso.PeticionesClave -ne 1 -or
        $caso.Informe -cnotcontains "Contrasena de usuario: $($caso.Clave)" -or
        $caso.FilasCsv[0].Contrasena -cne $caso.Clave -or
        ($caso.Mensajes -join "`n") -notmatch 'USB extraible \(BitLocker To Go\).*64 GB') {
        throw 'Faltan los datos del pendrive, la confirmacion de clave o el modo de espacio usado.'
    }
}

Probar-Caso 'USB identificado como fijo: cifrado completo incluso con TPM indeterminado' {
    Simular-Datos -Tipo 'Fixed'
    $caso.ErrorGetTpm = $true
    $caso.ErrorCim = $true
} 'Recuperacion,Informe,Cifrado,Informe,-status' -Comprobar {
    if ($caso.SoloUsado -or ($caso.Mensajes -join "`n") -notmatch 'Disco externo USB') {
        throw 'Se esperaba un disco externo USB y cifrado completo.'
    }
}

Probar-Caso 'USB: rectificar la contrasena y reutilizar la recuperacion' {
    Simular-Datos
    $caso.Volumen.VolumeType = 'RemovableData'
    $caso.Volumen.KeyProtector += $recuperacionFicticia
    $caso.ErrorEn = 'Rectificar'
} 'Informe,Cifrado,Informe,-status' -Comprobar {
    if ($caso.PeticionesClave -ne 2 -or $caso.FilasCsv[0].Contrasena -cne $caso.Clave -or
        $caso.Informe -match 'CorregirPrueba') { throw 'Se uso la contrasena anterior a la rectificacion.' }
}

Probar-Caso 'USB: cancelar desde el submenu sin pedir contrasena' {
    Simular-Datos -Modo '0'
    $caso.NoPedirClave = $true
} ''

Probar-Caso 'USB: rechazar la confirmacion sin pedir contrasena' {
    Simular-Datos
    $caso.Confirmar = $false
    $caso.NoPedirClave = $true
} ''

Probar-Caso 'USB: cancelar con contrasena vacia' {
    Simular-Datos
    $caso.Clave = ''
} ''

Probar-Caso 'USB: cancelar al revisar la contrasena' {
    Simular-Datos
    $caso.ErrorEn = 'CancelarClave'
} ''

Probar-Caso 'USB: no cifrar un volumen sustituido durante la seleccion' {
    Simular-Datos
    $caso.ErrorEn = 'Sustitucion'
} '' 'ha cambiado'

Probar-Caso 'USB: no cifrar un volumen sustituido al guardar la recuperacion' {
    Simular-Datos
    $caso.ErrorEn = 'SustitucionFinal'
} 'Recuperacion,Informe' 'ha cambiado'

Probar-Caso 'USB: no activar la letra reasignada antes de abrir el cifrado' {
    Simular-Datos -Modo ''
    $caso.IdMontado = 'Otra'
    $caso.NoPedirClave = $true
} '' 'ha cambiado'

Probar-Caso 'USB: guardar el protector vigente tras confirmar la contrasena' {
    Simular-Datos
    $caso.Volumen.KeyProtector += $recuperacionFicticia
    $caso.ErrorEn = 'RotacionRecuperacion'
} 'Informe,Cifrado,Informe,-status' -Comprobar {
    if (-not $caso.Informe.Contains("ID del protector de clave: $($recuperacionRenovada.KeyProtectorId)") -or
        $caso.Informe.Contains("Clave de recuperacion: $($recuperacionFicticia.RecoveryPassword)")) {
        throw 'El informe no debe guardar el protector sustituido durante las preguntas.'
    }
}

Probar-Caso 'USB: no iniciar el cifrado si la recuperacion cambia despues de guardarla' {
    Simular-Datos
    $caso.ErrorEn = 'RotacionTrasInforme'
} 'Recuperacion,Informe' 'La recuperacion de E: ha cambiado'

Probar-Caso 'USB: rechazar una unidad bloqueada' {
    Simular-Datos
    $caso.Volumen.LockStatus = 'Locked'
} '' 'desbloqueada'

Probar-Caso 'Rechazar tipo de volumen desconocido sin recurrir al TPM' {
    Simular-Datos
    $caso.Volumen.VolumeType = 'Unknown'
} '' 'No se reconoce el tipo'

Probar-Caso 'USB: pedir otra ubicacion fuera del dispositivo antes de cifrar' {
    Simular-Datos
    $caso.CarpetaScript = 'E:\Script'
    $caso.Respuestas.Enqueue('E:\Otra')
    $caso.Respuestas.Enqueue('F:\SegundaParticion')
    $caso.Respuestas.Enqueue('X:\Inexistente')
    $caso.Respuestas.Enqueue('"C:\Custodia de claves"')
    $caso.CarpetaEsperada = 'C:\Custodia de claves'
} 'Recuperacion,Informe,Cifrado,Informe,-status'

Probar-Caso 'USB sin carpeta: mostrar la recuperacion en pantalla y esperar antes de cifrar' {
    Simular-Datos
    $caso.CarpetaScript = 'E:\Script'
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('')
} 'Recuperacion,Cifrado,-status' -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'No se guardara archivo' -or
        $pantalla -notmatch 'Clave de recuperacion: 000011-000022-' -or
        $pantalla -notmatch 'opcion \[8\]' -or
        ($caso.Prompts -join "`n") -notmatch 'Pulse ENTER para iniciar el cifrado' -or
        $caso.Informe.Count) {
        throw 'El USB sin carpeta debio mostrar la clave y esperar confirmacion.'
    }
}

Probar-Caso 'USB sin carpeta: cancelar tras mostrar la clave no cifra' {
    Simular-Datos
    $caso.CarpetaScript = 'E:\Script'
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('N')
} 'Recuperacion' -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Cifrado cancelado') {
        throw 'La cancelacion debio impedir el cifrado del USB.'
    }
}

Probar-Caso 'USB: no cifrar sin verificar el protector de recuperacion' {
    Simular-Datos
    $caso.ErrorEn = 'Verificacion'
} 'Recuperacion' 'No se pudo verificar'

Probar-Caso 'USB: detener el cifrado si no se puede escribir el informe' {
    Simular-Datos
    $caso.ErrorEn = 'Informe'
} 'Recuperacion,Informe' 'No se pudo guardar la recuperacion'

Probar-Caso 'USB: propagar el error si Windows rechaza el cifrado tras guardar la clave' {
    Simular-Datos
    $caso.ErrorEn = 'Cifrado'
} 'Recuperacion,Informe,Cifrado' 'Fallo simulado al activar'

Probar-Caso 'Opcion 8: exportar la recuperacion fuera del USB' {
    Simular-Datos -Modo ''
    $caso.Volumen.KeyProtector = @($recuperacionFicticia, [pscustomobject]@{
        KeyProtectorType = 'Password'
        KeyProtectorId = '{22222222-2222-2222-2222-222222222222}'
    })
    $caso.CarpetaScript = 'E:\Script'
    $caso.Respuestas.Enqueue('')
    $caso.Respuestas.Enqueue('1')
    $caso.Respuestas.Enqueue('C:\Custodia')
    $caso.CarpetaEsperada = 'C:\Custodia'
} 'Informe' -Opcion $consultar

Probar-Caso 'Opcion 8: guardar dentro del USB si ya esta completamente cifrado' {
    Simular-Datos -Modo ''
    $caso.Volumen.VolumeStatus = 'FullyEncrypted'
    $caso.Volumen.ProtectionStatus = 'On'
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
    $caso.CarpetaScript = 'E:\Script'
    $caso.CarpetaEsperada = 'E:\Script'
    $caso.Respuestas.Enqueue('2')
} 'Informe' -Opcion $consultar -Comprobar {
    if ($resumen -notmatch 'CSV verificado' -or $caso.Informe.Count -eq 0) {
        throw 'Se debio guardar la copia dentro del USB ya cifrado.'
    }
}

Probar-Caso 'Opcion 8: no guardar dentro del USB si aun no esta cifrado' {
    Simular-Datos -Modo ''
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
    $caso.CarpetaScript = 'E:\Script'
    $caso.Respuestas.Enqueue('2')
} '' -Opcion $consultar -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'No se puede guardar junto al script' -or
        $resumen -notmatch 'Destino no valido' -or $caso.Archivos.Count) {
        throw 'Se debio rechazar el informe dentro de un USB sin cifrar.'
    }
}

Probar-Caso 'Opcion 1: mostrar cifrado pendiente de reinicio con TPM' {
    $caso.Volumen.KeyProtector = @(
        [pscustomobject]@{ KeyProtectorType = 'Tpm'; KeyProtectorId = '{33333333-3333-3333-3333-333333333333}' }
        $recuperacionFicticia
    )
    $caso.Refrescos = 0
    Simular-Progreso 0 0
} '-status' -Opcion $verEstado -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'Cifrado pendiente de reinicio \(0 % cifrado\)' -or
        $pantalla -notmatch 'prueba de hardware del TPM') {
        throw 'La vista debe distinguir el reinicio pendiente del cifrado terminado.'
    }
}

Probar-Caso 'Opcion 1: refrescar hasta pulsar una tecla y detener la vista al salir' {
    Simular-Datos -Modo ''
    $caso.Refrescos = 2
    Simular-Progreso 2 10
    Simular-Progreso 2 10
    Simular-Progreso 2 35
    Simular-Progreso 1 100
} '-status,-status,-status' -Opcion $verEstado -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch '10 % cifrado' -or $pantalla -notmatch '35 % cifrado' -or
        $pantalla -match '100 % cifrado' -or $caso.Esperas -ne 3 -or $caso.Estados.Count -ne 1) {
        throw 'El refresco no respeto la pulsacion.'
    }
}

Probar-Caso 'Opcion 1: mantener visible el descifrado hasta pulsar una tecla incluso al terminar' {
    $caso.Refrescos = 3
    Simular-Progreso 3 15
    Simular-Progreso 3 0
    Simular-Progreso 0 0
    Simular-Progreso 0 0
    Simular-Progreso 0 0
} '-status,-status,-status,-status' -Opcion $verEstado -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch 'Descifrado en curso \(0 % cifrado\)' -or
        $pantalla -notmatch 'Unidad descifrada' -or $caso.Esperas -ne 4) {
        throw 'La vista debe distinguir el redondeo al 0 % del final confirmado.'
    }
}

Probar-Caso 'Opcion 1: detener la vista si otro USB ocupa la misma letra' {
    Simular-Datos -Modo ''
    $caso.Refrescos = 1
    Simular-Progreso 4 25
    Simular-Progreso 1 100 'USB-2'
} '-status' 'ha cambiado' -Opcion $verEstado -Comprobar {
    if (($caso.Mensajes -join "`n") -match '100 % cifrado') {
        throw 'La vista mostro el progreso del USB sustituto.'
    }
}

Probar-Caso 'Opcion 1: conservar el estado de manage-bde si falta el progreso CIM' {} `
    '-status' -Opcion $verEstado -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Vista estatica' -or $caso.Esperas -ne 1) {
        throw 'Se esperaba una consulta estatica sin inventar el porcentaje.'
    }
}

Probar-Caso 'Resumen: cifrar el USB, pausar al 15 % y descifrar sin mezclar resultados' {
    Simular-Datos
    Simular-Progreso 2 0
    Simular-Progreso 4 15
    Simular-Progreso 3 15
} 'Recuperacion,Informe,Cifrado,Informe,-status,-pause,-off,-status' -Opcion {
    & $activar
    Ejecutar-OpcionUnidad $unidad '3' $caso.IdVolumen
    Ejecutar-OpcionUnidad $unidad '5' $caso.IdVolumen
} -Comprobar {
    $pantalla = $caso.Mensajes -join "`n"
    if ($pantalla -notmatch '(?s)Cifrado en curso.*CSV verificado.*Cifrado pausado \(15 % cifrado\).*Descifrado en curso' -or
        $resumen -notmatch 'Descifrar completamente' -or $resumen -match 'CSV|TXT|Pausar' -or
        @($caso.Mensajes -match 'RESULTADO DE LA OPERACION').Count -ne 3) {
        throw 'La secuencia del USB debe tener un resumen independiente por operacion.'
    }
}

Probar-Caso 'Resumen: el porcentaje redondeado no implica cifrado confirmado' {
    $caso.Refrescos = 1
    Simular-Progreso 2 100
    Simular-Progreso 1 100 -Proteccion 1
} '-resume,-status,-status' -Opcion {
    Ejecutar-OpcionUnidad $unidad '4' $caso.IdVolumen
} -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch '(?s)Cifrado en curso \(100 % cifrado\).*Proteccion: Desactivada.*Unidad cifrada.*Proteccion: Activa') {
        throw 'El porcentaje por si solo no confirma la finalizacion.'
    }
}

Probar-Caso 'Resumen: mostrar el mismo porcentaje decimal que la vista en directo' {
    Simular-Progreso 2 23 -Proteccion 1
    $caso.DetalleEstado = 'Porcentaje cifrado: 23,4 %'
} '-resume,-status' -Opcion {
    Ejecutar-OpcionUnidad $unidad '4' $caso.IdVolumen
} -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Cifrado en curso \(23,4 % cifrado\) \| Proteccion: Activa') {
        throw 'El resumen no coincide con el progreso de Windows.'
    }
}

Probar-Caso 'Resumen: desconexion del USB antes de completar el descifrado' {
    Simular-Datos
    $caso.Refrescos = 1
    Simular-Progreso 3 50
} '-off,-status,-status' -Opcion {
    Ejecutar-OpcionUnidad $unidad '5' $caso.IdVolumen
} -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Progreso y proteccion sin confirmar' -or $resumen -match 'completado') {
        throw 'No se debe dar por terminado el trabajo al desconectar el USB.'
    }
}

Probar-Caso 'Resumen: otro USB en la misma letra no confirma el descifrado' {
    Simular-Datos
    $caso.Refrescos = 1
    Simular-Progreso 3 25
    Simular-Progreso 0 0 'USB-2'
} '-off,-status' 'ha cambiado' -Opcion {
    Ejecutar-OpcionUnidad $unidad '5' $caso.IdVolumen
} -Comprobar {
    if ($resumen -notmatch 'Operacion incompleta' -or ($caso.Mensajes -join "`n") -match 'Unidad descifrada') {
        throw 'Se atribuyo al USB original el estado de su sustituto.'
    }
}

Probar-Caso 'Resumen: reconocer una conversion terminada de inmediato' {
    Simular-Progreso 0 0
} '-off,-status' -Opcion {
    Ejecutar-OpcionUnidad $unidad '5' $caso.IdVolumen
} -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Unidad descifrada \(0 % cifrado\) \| Proteccion: Desactivada') {
        throw 'Falta el estado de la unidad descifrada.'
    }
}

Probar-Caso 'Resumen: sin estado disponible no inventar progreso' {} '-pause' -Opcion {
    Ejecutar-OpcionUnidad $unidad '3' $caso.IdVolumen
} -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch 'Progreso y proteccion sin confirmar') { throw 'Se invento el estado de la unidad.' }
}

Probar-Caso 'Resumen: distinguir suspension y reactivacion de la proteccion' {} 'Suspender,Reactivar' -Opcion {
    Ejecutar-OpcionUnidad $unidad '6' $caso.IdVolumen
    Ejecutar-OpcionUnidad $unidad '7' $caso.IdVolumen
} -Comprobar {
    if (($caso.Mensajes -join "`n") -notmatch '(?s)Proteccion suspendida.*reactivacion de la proteccion') {
        throw 'Faltan cambios de proteccion.'
    }
}

Probar-Caso 'USB: suspender y reactivar proteccion sin contador de reinicios' {
    Simular-Datos -Modo ''
} 'Suspender,Reactivar' -Opcion {
    Ejecutar-OpcionUnidad $unidad '6' $caso.IdVolumen
    Ejecutar-OpcionUnidad $unidad '7' $caso.IdVolumen
}

foreach ($numero in '3', '4', '5', '6', '7') {
    Probar-Caso "USB: [${numero}] cancela si la unidad cambia al confirmar" {
        Simular-Datos -Modo ''
        $caso.ErrorEn = 'Sustitucion'
    } '' 'ha cambiado' -Opcion {
        Ejecutar-OpcionUnidad $unidad $numero $caso.IdVolumen
    }
}

Probar-Caso 'Resumen: cancelar no muestra una operacion ejecutada' {
    $caso.Confirmar = $false
} '' -Opcion {
    Ejecutar-OpcionUnidad $unidad '5' $caso.IdVolumen
} -Comprobar {
    if ($resumen -notmatch 'Operacion cancelada' -or $resumen -match '\[OK\]') { throw 'Se confirmo un descifrado cancelado.' }
}

Probar-Caso 'Resumen: indicar el fallo sin el contenido de la excepcion' {
    $caso.ErrorEn = 'BDE'
} '-off' 'Fallo simulado' -Opcion {
    Ejecutar-OpcionUnidad $unidad '5' $caso.IdVolumen
} -Comprobar {
    if ($resumen -notmatch '\[ERROR\]' -or $resumen -match '\[OK\]') { throw 'No se mostro el error correctamente.' }
}

foreach ($origen in 'Removable', 'Fixed') {
    Probar-Caso "Origen USB ($origen): detectar y guardar junto al lanzador en otro disco" {
        $caso.Origen = $origen
        $caso.Bus = 'USB'
        $caso.CarpetaScript = 'E:\Kit de soporte'
        $caso.CarpetaEsperada = $caso.CarpetaScript
        $caso.Respuestas.Enqueue('Mesa 5')
        $caso.NombreTxtEsperado = 'Mesa 5'
        $caso.Respuestas.Enqueue('C')
    } 'Recuperacion,Informe,EnableBDEWithNoTPM,UseAdvancedStartup,Cifrado,Informe,-status' -Opcion {
        $null = Seleccionar-Unidad
        & $activar
    } -Comprobar {
        $pantalla = $caso.Mensajes -join "`n"
        $fila = $caso.FilasCsv[0]
        if ($pantalla -notmatch 'Ejecucion: .*USB' -or $caso.Prompts -like 'Carpeta en otro*' -or
            $caso.RutaCsv -notlike 'E:\Kit de soporte\*.csv' -or $pantalla -notmatch 'Serie: 00123' -or
            $caso.Informe -notcontains 'Numero de serie: 00123' -or $fila.NumeroSerie -cne '00123' -or
            $fila.Fabricante -ne 'Fabricante ficticio' -or $fila.Modelo -ne 'Modelo de prueba' -or
            $fila.NombreEquipoEmpresa -ne 'Mesa 5' -or $caso.ConsultasEquipo -ne 1 -or $caso.ConsultasBios -ne 1) {
            throw 'Fallo la deteccion del USB o los datos del equipo no se reutilizaron en ambos informes.'
        }
    }
}

Probar-Caso 'Hardware: BIOS inaccesible y modelo de relleno no ocultan el fabricante' {
    $caso.ErrorEn = 'BIOS'
    $caso.Equipo.Model = 'To be filled by O.E.M.'
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
    $caso.Respuestas.Enqueue('1')
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.CarpetaEsperada = 'X:\Custodia'
} 'Informe' -Opcion $consultar -Comprobar {
    $fila = $caso.FilasCsv[0]
    if ($fila.NumeroSerie -ne 'No disponible' -or $fila.Modelo -ne 'No disponible' -or
        $fila.Fabricante -ne 'Fabricante ficticio' -or $caso.Informe -notcontains 'Numero de serie: No disponible') {
        throw 'Una consulta fallida no debe impedir la exportacion de los otros datos.'
    }
}

Probar-Caso 'Red: conservar el subdirectorio UNC del lanzador y usarlo como destino automatico' {
    $caso.CarpetaScript = 'Z:\Kit de soporte'
    $caso.CarpetaEsperada = '\\192.0.2.16\Tecnicos\Kit de soporte'
    $caso.TpmPresent = $true
    $caso.ActivarConTpm = $true
} 'Recuperacion,Informe,Cifrado con TPM,-status' -Opcion {
    $caso.Elevacion = Resolver-RutaRed 'Z:\Kit de soporte\bitlocker.ps1'
    $caso.Procedencia = Obtener-OrigenScript
    & $activar
} -Comprobar {
    if ($caso.Elevacion -ne '\\192.0.2.16\Tecnicos\Kit de soporte\bitlocker.ps1' -or
        $caso.Procedencia -ne 'Unidad de red' -or $caso.Prompts.Count -or
        $caso.RutaCsv -notlike '\\192.0.2.16\Tecnicos\Kit de soporte\*.csv' -or $caso.FilasCsv.Count -ne 1) {
        throw 'La unidad de red no se resolvio a UNC de forma automatica.'
    }
}

Probar-Caso 'Red: rechazar recursos del propio equipo y permitir un servidor remoto en [8]' {
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
    $caso.CarpetaEsperada = '\\192.0.2.16\Soporte'
    foreach ($ruta in '1', '\\localhost\Informes', '\\127.0.0.1\Informes', "\\$env:COMPUTERNAME\C$", $caso.CarpetaEsperada) {
        $caso.Respuestas.Enqueue($ruta)
    }
} 'Informe' -Opcion $consultar -Comprobar {
    if (@($caso.Mensajes -match 'debe estar en otro equipo').Count -ne 3 -or $caso.Archivos.Count -ne 2) {
        throw 'Una carpeta en el equipo local no debe contarse como copia en la red.'
    }
}

Probar-Caso 'Red de solo lectura: cambiar a un USB antes de activar y conservar el destino' {
    Simular-Datos
    $caso.CarpetaScript = 'Z:\Kit'
    $caso.ErrorEn = 'SoloLectura'
    $caso.CarpetaEsperada = 'X:\Custodia'
    $caso.Respuestas.Enqueue('X:\Custodia')
} 'Recuperacion,SoloLectura,Informe,Cifrado,Informe,-status' -Comprobar {
    if ($caso.PeticionesClave -ne 1 -or $caso.RutaCsv -notlike 'X:\Custodia\*.csv' -or
        $caso.FilasCsv[0].Contrasena -cne $caso.Clave -or $resumen -match '\[ERROR\]') {
        throw 'La contrasena y el CSV deben usar la nueva carpeta verificada.'
    }
}

Probar-Caso 'Contrasena: rechazar una corta antes de confirmar y respetar los espacios' {
    Simular-Datos
    $caso.ErrorEn = 'Corta'
    $caso.Clave = ' SoloPrueba '
} 'Recuperacion,Informe,Cifrado,Informe,-status' -Comprobar {
    if ($caso.PeticionesClave -ne 2 -or @($caso.Prompts -like '*Rectificar*').Count -ne 1 -or
        $caso.FilasCsv[0].Contrasena -cne ' SoloPrueba ' -or $caso.Informe -cnotcontains 'Contrasena de usuario:  SoloPrueba ') {
        throw 'Se acepto una clave corta o se recortaron los espacios.'
    }
}

Probar-Caso 'TXT: una relectura incorrecta impide activar incluso si la escritura no dio error' {
    Simular-Datos
    $caso.ErrorEn = 'LecturaTXT'
} 'Recuperacion,Informe' 'No se pudo guardar la recuperacion' -Comprobar {
    if ($resumen -notmatch 'TXT de recuperacion sin verificar' -or $resumen -match 'Windows acepto') {
        throw 'Se presento como valida una copia TXT no verificada.'
    }
}

Probar-Caso 'Informes: diez equipos en la misma carpeta generan diez TXT y un inventario' {
    $caso.CarpetaScript = 'X:\Custodia'
    $caso.CarpetaEsperada = $caso.CarpetaScript
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
} ('Informe,' * 10 + 'Informe') -Opcion {
    $equipoOriginal = $env:COMPUTERNAME
    try {
        # Mismo protector ficticio en todos los equipos. Repetir el primero al final.
        foreach ($numero in (1..10 + 1)) {
            $env:COMPUTERNAME = "PC$numero"
            $script:NombreEquipoEmpresa = if ($numero -le 5) { "Mesa $numero" } else { '' }
            $caso.NombreTxtEsperado = $script:NombreEquipoEmpresa
            $caso.Respuestas.Enqueue('2')
            & $consultar
        }
    }
    finally { $env:COMPUTERNAME = $equipoOriginal }
} -Comprobar {
    if ($caso.Archivos.Count -ne 11 -or $caso.FilasCsv.Count -ne 10 -or
        $caso.RutaCsv -ne 'X:\Custodia\BitLocker_Inventario.csv' -or
        -not $caso.Archivos.ContainsKey('X:\Custodia\BitLocker_Mesa 1_C.txt') -or
        -not $caso.Archivos.ContainsKey('X:\Custodia\BitLocker_PC10_C.txt') -or
        ($caso.FilasCsv.Equipo -join ',') -ne 'PC1,PC2,PC3,PC4,PC5,PC6,PC7,PC8,PC9,PC10' -or
        $resumen -notmatch 'Nuevas: 0, ya registradas: 1') {
        throw 'Se dividio el inventario, se mezclaron los TXT o se repitio un equipo.'
    }
}

Probar-Caso 'Informes: dos letras comparten inventario y los caracteres no validos solo se sustituyen en la ruta' {
    $caso.CarpetaScript = 'X:\Custodia'
    $caso.CarpetaEsperada = $caso.CarpetaScript
    $script:NombreEquipoEmpresa = 'Planta 1\Oficina: A/B*?'
    $caso.NombreTxtEsperado = 'Planta 1_Oficina_ A_B__'
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
    $caso.Respuestas.Enqueue('2')
    $caso.Respuestas.Enqueue('2')
} 'Informe,Informe' -Opcion {
    & $consultar
    $caso.Unidad = 'E:'
    $caso.Volumen.VolumeType = 'Data'
    Ejecutar-OpcionUnidad 'E:' '8' $caso.IdVolumen
} -Comprobar {
    if ($caso.Archivos.Count -ne 3 -or ($caso.FilasCsv.Unidad -join ',') -ne 'C:,E:' -or
        $caso.Informe -cnotcontains "Nombre asignado por la empresa: $script:NombreEquipoEmpresa" -or
        $caso.FilasCsv[1].NombreEquipoEmpresa -cne $script:NombreEquipoEmpresa) {
        throw 'Se perdio una unidad o se altero el nombre empresarial en el contenido.'
    }
}

Probar-Caso 'CSV: [2] y [8] no duplican filas y conservan la rotacion de la clave' {
    Simular-Datos
    $script:NombreEquipoEmpresa = 'Oficina; "Mesa 5"'
    $caso.NombreTxtEsperado = 'Oficina; _Mesa 5_'
    $caso.Respuestas.Enqueue('2')
    $caso.Respuestas.Enqueue('2')
} 'Recuperacion,Informe,Cifrado,Informe,-status,Informe,Informe' -Opcion {
    & $activar
    & $consultar
    $caso.SinCambios = $script:Resultado.CSV
    $caso.Volumen.KeyProtector += $recuperacionRenovada
    & $consultar
} -Comprobar {
    if ($caso.SinCambios -notmatch 'Nuevas: 0, ya registradas: 1' -or $caso.FilasCsv.Count -ne 2 -or
        $resumen -notmatch 'Nuevas: 1, ya registradas: 1' -or
        $caso.FilasCsv[0].ClaveRecuperacion -cne $recuperacionFicticia.RecoveryPassword -or
        $caso.FilasCsv[1].ClaveRecuperacion -cne $recuperacionRenovada.RecoveryPassword -or
        $caso.FilasCsv[1].NombreEquipoEmpresa -cne $script:NombreEquipoEmpresa -or
        $caso.FilasCsv[1].Contrasena -cne $caso.Clave) {
        throw 'Se duplico un protector o se perdio una rotacion.'
    }
}

Probar-Caso 'CSV: conservar el CSV individual anterior y evitar formulas y duplicados en el inventario' {
    $script:NombreEquipoEmpresa = '=1+2'
    $caso.NombreTxtEsperado = '=1+2'
    $caso.Volumen.KeyProtector = @($recuperacionFicticia, $recuperacionFicticia)
    $caso.Respuestas.Enqueue('1')
    $caso.Respuestas.Enqueue('X:\Custodia')
    $caso.CarpetaEsperada = 'X:\Custodia'
    $caso.RutaAnterior = "X:\Custodia\BitLocker_$($env:COMPUTERNAME)_C.csv"
    $caso.Anterior = '"Fecha";"Equipo";"NombreEquipoEmpresa";"Unidad"' + "`r`n" + '"Ayer";"PC";"Mesa 3";"C:"'
    $caso.Archivos[$caso.RutaAnterior] = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($caso.Anterior))
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.Archivos.Count -ne 3 -or (Leer-ArchivoSimulado $caso.RutaAnterior) -cne $caso.Anterior -or
        $caso.FilasCsv.Count -ne 1 -or $caso.FilasCsv[0].NombreEquipoEmpresa -cne "'=1+2" -or
        $caso.Informe -cnotcontains 'Nombre asignado por la empresa: =1+2') {
        throw 'Se modifico el historial anterior, se duplico la fila o se exporto una formula.'
    }
}

Probar-Caso 'CSV: una cabecera incompatible conserva el inventario sin crear otro CSV' {
    Simular-Datos -Modo ''
    $caso.Volumen.KeyProtector = @($recuperacionFicticia)
    $caso.Anterior = "Fecha;Equipo;Unidad`r`nAyer;PC;C:"
    $caso.Archivos['C:\Herramienta\BitLocker_Inventario.csv'] = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($caso.Anterior))
    $caso.Respuestas.Enqueue('2')
    $caso.Respuestas.Enqueue('M')
} 'Informe' -Opcion $consultar -Comprobar {
    if ($caso.Archivos.Count -ne 2 -or (Leer-ArchivoSimulado $caso.RutaCsv) -cne $caso.Anterior -or
        $resumen -notmatch 'CSV sin verificar' -or -not ($caso.Mensajes -match 'otras columnas')) {
        throw 'El inventario incompatible debe conservarse y mostrarse el error.'
    }
}

foreach ($respuestaCsv in 'R', 'C', 'M') {
    Probar-Caso "CSV ocupado: opcion $respuestaCsv sin repetir la activacion ni la escritura TXT" {
        Simular-Datos
        $caso.ErrorEn = 'CsvOcupado'
        $caso.Respuestas.Enqueue($respuestaCsv)
        if ($respuestaCsv -eq 'C') {
            $caso.Respuestas.Enqueue('F:\MismoDisco')
            $caso.Respuestas.Enqueue('Z:\Informes')
        }
    } 'Recuperacion,Informe,Cifrado,Informe,-status' -Comprobar {
        if ($resumen -notmatch 'Windows acepto' -or $resumen -notmatch 'TXT de recuperacion y contrasena verificado') {
            throw 'Un bloqueo del CSV oculto el resultado de la activacion.'
        }
        if ($respuestaCsv -eq 'M') {
            if ($caso.IntentosCsv -ne 1 -or $resumen -notmatch '\[ERROR\] CSV sin verificar') { throw 'Falta el aviso de CSV omitido.' }
        }
        elseif ($caso.IntentosCsv -ne 2 -or $caso.FilasCsv.Count -ne 1 -or $resumen -notmatch 'CSV verificado') {
            throw 'El reintento no genero exactamente una fila.'
        }
        if ($respuestaCsv -eq 'C' -and ($caso.RutaCsv -notlike '\\192.0.2.16\Tecnicos\Informes\*.csv' -or
            $caso.Respuestas.Count)) { throw 'No se valido la nueva carpeta del CSV.' }
    }
}

Probar-Caso 'CSV: una verificacion incorrecta no debe anunciar exito ni dejar una fila parcial' {
    Simular-Datos
    $caso.ErrorEn = 'LecturaCSV'
    $caso.Respuestas.Enqueue('M')
} 'Recuperacion,Informe,Cifrado,Informe,-status' -Comprobar {
    if ($caso.FilasCsv.Count -or $resumen -notmatch '\[ERROR\] CSV sin verificar' -or
        $resumen -notmatch 'Windows acepto' -or $resumen -match '\[OK\] CSV') {
        throw 'El fallo de relectura quedo oculto o dejo una fila parcial.'
    }
}
