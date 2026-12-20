# ==============================================
# ADMINISTRADOR DE BITLOCKER
# Ejecutar como administrador
# ==============================================

param([switch]$SolicitarElevacion)

# Usar la carpeta del .ps1 para guardar los informes junto al lanzador,
# independientemente del directorio desde el que se ejecute.
$CarpetaScript = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$script:YaMostroEstado = $false
$script:NombreEquipoEmpresa = $null
$script:HardwareEquipo = $null
$script:Resultado = [ordered]@{}

# Los titulos se comparten entre el menu y la pantalla de cada opcion.
$OpcionesMenu = @{
    '1' = 'Ver estado y progreso en directo'
    '2' = 'Activar cifrado de la unidad'
    '3' = 'Pausar cifrado o descifrado'
    '4' = 'Reanudar cifrado o descifrado'
    '5' = 'Descifrar unidad (quitar BitLocker)'
    '6' = 'Suspender proteccion'
    '7' = 'Reactivar proteccion'
    '8' = 'Ver o exportar la clave de recuperacion'
    '9' = 'Cambiar unidad de trabajo'
    '0' = 'Salir del programa'
}

function Mostrar-Pantalla {
    param([string]$Titulo, [string]$Unidad)

    Clear-Host
    Write-Host "BITLOCKER | $Titulo" -ForegroundColor Cyan
    if ($Unidad) {
        Write-Host "Unidad de trabajo: $Unidad" -ForegroundColor Yellow
    }
    Write-Host ""
}

function Mostrar-MenuPrincipal {
    param([string]$Unidad)

    Mostrar-Pantalla -Titulo 'Menu principal' -Unidad $Unidad
    $grupos = [ordered]@{
        'Estado' = '1'
        'Cifrado y descifrado' = '2', '3', '4', '5'
        'Proteccion' = '6', '7'
        'Recuperacion' = '8'
        'Unidades' = '9'
    }

    foreach ($grupo in $grupos.GetEnumerator()) {
        Write-Host "  $($grupo.Key)" -ForegroundColor Cyan
        foreach ($numero in $grupo.Value) {
            Write-Host ("  {0,4}  {1}" -f "[$numero]", $OpcionesMenu[$numero])
        }
        Write-Host ""
    }

    Write-Host ""
    Write-Host ("  {0,4}  {1}" -f '[0]', $OpcionesMenu['0'])
    Write-Host ""
}


# Un intento anterior sin -SkipHardwareTest puede dejar la unidad de
# Windows sin cifrar y con la proteccion desactivada hasta reiniciar para
# ejecutar la prueba de hardware. En ese estado ya existen los protectores
# TPM y de recuperacion.
function Test-PendienteReinicio {
    param([string]$IdVolumen, $Volumen)

    if (-not $PSBoundParameters.ContainsKey('Volumen')) {
        $Volumen = Consultar-VolumenBitLocker -IdVolumen $IdVolumen
    }
    if (-not $Volumen -or $Volumen.VolumeType -ne 'OperatingSystem' -or
        $Volumen.VolumeStatus -ne 'FullyDecrypted' -or $Volumen.ProtectionStatus -ne 'Off') {
        return $false
    }
    return [bool]($Volumen.KeyProtector | Where-Object { $_.KeyProtectorType -like 'Tpm*' })
}

# GetConversionStatus consulta solo el progreso. El porcentaje se redondea:
# incluso al 0 % o al 100 % la conversion puede seguir en curso.
function Obtener-ProgresoConversion {
    param([string]$Unidad)

    try {
        $volumen = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' `
            -ClassName Win32_EncryptableVolume -Filter "DriveLetter = '$Unidad'" -ErrorAction Stop
        if (-not $volumen.DeviceID) { return }
        $estado = Invoke-CimMethod -InputObject $volumen -MethodName GetConversionStatus `
            -Arguments @{ PrecisionFactor = [uint32]0 } -ErrorAction Stop
        if ($estado.ReturnValue -ne 0 -or $estado.ConversionStatus -notin 0..5 -or
            $null -eq $estado.EncryptionPercentage -or $estado.EncryptionPercentage -gt 100) { return }
        $pendiente = $false
        if ($estado.ConversionStatus -eq 0 -and $volumen.ProtectionStatus -eq 0) {
            $pendiente = Test-PendienteReinicio -IdVolumen $volumen.DeviceID
        }
        return [pscustomobject]@{
            Id = $volumen.DeviceID
            Codigo = [int]$estado.ConversionStatus
            Porcentaje = [int]$estado.EncryptionPercentage
            Proteccion = $volumen.ProtectionStatus
            PendienteReinicio = $pendiente
        }
    }
    catch {
        # La consulta auxiliar no debe interrumpir una operacion de BitLocker.
        return
    }
}

function Formatear-Progreso {
    param($Progreso)

    if ($Progreso.PendienteReinicio) {
        return "Cifrado pendiente de reinicio ($($Progreso.Porcentaje) % cifrado)"
    }
    $estado = @('Unidad descifrada', 'Unidad cifrada', 'Cifrado en curso',
        'Descifrado en curso', 'Cifrado pausado', 'Descifrado pausado')[$Progreso.Codigo]
    return "$estado ($($Progreso.Porcentaje) % cifrado)"
}

# Solo guardar en el resumen los pasos confirmados, nunca claves ni contrasenas.
function Mostrar-Resumen {
    param([string]$Unidad, $Progreso, [string]$TextoProgreso)

    $equipo = $env:COMPUTERNAME
    if ($script:NombreEquipoEmpresa) { $equipo += " ($script:NombreEquipoEmpresa)" }
    Write-Host "`nRESULTADO DE LA OPERACION | $equipo | $Unidad" -ForegroundColor Cyan
    foreach ($linea in $script:Resultado.Values) {
        $color = if ($linea.StartsWith('[OK]')) { 'Green' }
                 elseif ($linea.StartsWith('[ERROR]')) { 'Red' }
                 else { 'Yellow' }
        Write-Host $linea -ForegroundColor $color
    }
    if ($Progreso) {
        $proteccion = switch ($Progreso.Proteccion) {
            1 { 'Activa' }
            0 { 'Desactivada' }
            default { 'Desconocida' }
        }
        if (-not $TextoProgreso) { $TextoProgreso = Formatear-Progreso $Progreso }
        Write-Host "$TextoProgreso | Proteccion: $proteccion"
    }
    else {
        Write-Host "Progreso y proteccion sin confirmar. Consulte [1]." -ForegroundColor Yellow
    }
}

# Algunos fabricantes no rellenan todos los campos de la BIOS. Un fallo
# de una consulta no debe ocultar el resto ni impedir el uso del programa.
function Obtener-HardwareEquipo {
    if ($script:HardwareEquipo) { return $script:HardwareEquipo }

    try { $pc = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop }
    catch { $pc = $null }
    try { $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop }
    catch { $bios = $null }

    $campos = [ordered]@{
        Fabricante = $pc.Manufacturer
        Modelo = $pc.Model
        NumeroSerie = $bios.SerialNumber
    }
    foreach ($campo in @($campos.Keys)) {
        $valor = ([string]$campos[$campo]).Trim() -replace '[\r\n]+', ' '
        if ($valor -match '^(|unknown|none|default string|system serial number|to be filled by o\.e\.m\.|0+)$') {
            $valor = 'No disponible'
        }
        $campos[$campo] = $valor
    }
    $script:HardwareEquipo = [pscustomobject]$campos
    return $script:HardwareEquipo
}

# Tras el UAC puede desaparecer la letra de una unidad de red. Conservar
# la ruta UNC real, incluido el subdirectorio, antes de pedir la elevacion.
function Resolver-RutaRed {
    param([string]$Ruta)

    if ($Ruta -match '^([A-Z]):[\\/]') {
        $drive = Get-PSDrive -Name $Matches[1] -PSProvider FileSystem -ErrorAction SilentlyContinue
        $raiz = if ($drive.DisplayRoot) { $drive.DisplayRoot } else { $drive.Root }
        if ($raiz -like '\\*') {
            return [IO.Path]::Combine($raiz, $Ruta.Substring(3).TrimStart('\', '/'))
        }
    }
    return $Ruta
}

function Obtener-OrigenScript {
    $ruta = Resolver-RutaRed $CarpetaScript
    if ($ruta -like '\\*') { return 'Unidad de red' }
    try {
        $volumen = Get-Volume -FilePath $ruta -ErrorAction Stop
        if ($volumen.DriveType -eq 'Removable') { return 'USB / extraible' }
        $numero = (Get-Partition -Volume $volumen -ErrorAction Stop).DiskNumber
        if ($null -ne $numero -and (Get-Disk -Number $numero -ErrorAction Stop).BusType -eq 'USB') {
            return 'Disco USB'
        }
        return 'Disco local'
    }
    catch { return 'Tipo no disponible' }
}

# Usar el nombre de CIM: ProductName del registro puede decir Windows 10
# incluso en Windows 11. El registro aporta la version visible (p. ej. 25H2).
function Obtener-InfoEquipo {
    try {
        $sistema = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    }
    catch {
        $sistema = $null
    }

    try {
        $registro = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' `
            -ErrorAction Stop
    }
    catch {
        $registro = $null
    }

    # Home usa EditionID Core, CoreN, CoreSingleLanguage, etc. Los SKU
    # de CIM permiten reconocer esas ediciones si no se lee el registro.
    $esHome = $registro.EditionID -like 'Core*' -or $sistema.OperatingSystemSKU -in 98, 99, 100, 101
    $descripcion = @(
        if ($sistema.Caption) { ($sistema.Caption -replace '^Microsoft\s+', '').Trim() }
        elseif ($esHome) { 'Windows Home' }
        elseif ($registro.EditionID) { "Windows ($($registro.EditionID))" }
        else { 'Windows (edicion no determinada)' }

        if ($registro.DisplayVersion) { "version $($registro.DisplayVersion)" }
        if ($sistema.BuildNumber) { "compilacion $($sistema.BuildNumber)" }
        elseif ($registro.CurrentBuildNumber) { "compilacion $($registro.CurrentBuildNumber)" }
    )

    $motivo = if ($esHome) {
        'Windows Home no permite activar BitLocker desde este administrador.'
    } else {
        $requeridos = 'Get-Volume', 'Get-BitLockerVolume', 'Enable-BitLocker', 'Add-BitLockerKeyProtector', 'manage-bde.exe'
        $comandos = Get-Command -Name $requeridos -ErrorAction SilentlyContinue
        $faltantes = $requeridos | Where-Object { $_ -notin $comandos.Name }
        if ($faltantes) {
            "Faltan herramientas de BitLocker: $($faltantes -join ', ')."
        }
    }

    return [pscustomobject]@{
        Windows = $descripcion -join ' | '
        Hardware = Obtener-HardwareEquipo
        Origen = Obtener-OrigenScript
        TPM = switch ((Obtener-EstadoTPM).Estado) {
            'Si' { 'Presente' }
            'No' { 'Ausente' }
            default { 'No se pudo determinar' }
        }
        Motivo = $motivo
    }
}

# El diagnostico se muestra solo en la seleccion inicial de unidad.
function Seleccionar-Unidad {
    param([string]$UnidadActual)

    $equipo = if (-not $UnidadActual) { Obtener-InfoEquipo }
    $titulo = if ($UnidadActual) { "[9] $($OpcionesMenu['9'])" } else { 'Seleccionar unidad de trabajo' }
    do {
        Mostrar-Pantalla -Titulo $titulo -Unidad $UnidadActual
        if ($equipo) {
            Write-Host "Equipo: $env:COMPUTERNAME | Serie: $($equipo.Hardware.NumeroSerie)"
            Write-Host "Fabricante: $($equipo.Hardware.Fabricante) | Modelo: $($equipo.Hardware.Modelo)"
            Write-Host $equipo.Windows
            Write-Host "TPM: $($equipo.TPM)"
            Write-Host "Ejecucion: $($equipo.Origen) | $CarpetaScript"
        }

        try {
            if ($equipo -and $equipo.Motivo) { throw $equipo.Motivo }

            # Un fallo en una unidad no debe ocultar las que si se pueden listar.
            $volumenes = @(Get-BitLockerVolume -ErrorAction SilentlyContinue -ErrorVariable erroresVolumen |
                Where-Object { $_ })
            if (-not $volumenes.Count) {
                if ($erroresVolumen) {
                    throw "No se pudieron consultar las unidades: $($erroresVolumen[0].Exception.Message)"
                }
                throw 'Windows no devolvio ninguna unidad que BitLocker pueda administrar.'
            }
        }
        catch {
            if ($UnidadActual) { throw }

            Write-Host ""
            Write-Host $_.Exception.Message -ForegroundColor Red
            Write-Host ""
            Write-Host "Pulse cualquier tecla para salir." -ForegroundColor Yellow
            $null = Esperar-Tecla -SinRefresco -Accion 'salir'
            return
        }

        if ($equipo) {
            Write-Host "BitLocker: herramientas disponibles."
            Write-Host ""
        }
        Write-Host "Unidades disponibles:" -ForegroundColor Cyan

        $volumenes |
            Format-Table MountPoint, VolumeType, CapacityGB, VolumeStatus,
            ProtectionStatus, EncryptionPercentage -AutoSize |
            Out-Host

        # El nombre pertenece al equipo, no a la unidad. Una cadena vacia
        # significa que ya se pulso ENTER, incluso si hay que repetir la letra.
        if (-not $UnidadActual -and $null -eq $script:NombreEquipoEmpresa) {
            $pregunta = "Nombre asignado por la empresa al equipo $env:COMPUTERNAME (ENTER para omitir)"
            $script:NombreEquipoEmpresa = ([string](Read-Host $pregunta)).Trim()
        }

        $u = (Read-Host "Introduzca la unidad (C, D, E...)").Trim().ToUpper()

        if ($u -match '^[A-Z]:?$') {
            $u = $u.TrimEnd(':') + ':'

            try {
                $id = (Get-Volume -DriveLetter $u[0] -ErrorAction Stop).UniqueId
                if (-not $id -or -not (Get-BitLockerVolume -MountPoint $id -ErrorAction Stop)) {
                    throw "No se pudo identificar la unidad $u."
                }
                return [pscustomobject]@{ Letra = $u; IdVolumen = $id }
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
    Write-Host ""

    return ($respuesta -eq "S")
}

# Windows indica comandos de manage-bde para continuar (ver el estado,
# reanudar, etc.). Sustituirlos por la opcion del menu equivalente.
function Traducir-IndicacionesBDE {
    param([string[]]$Lineas)

    $indicaciones = @(
        @{ Patron = 'manage-bde(\.exe)?\b.*-protectors\b.*-disable\b'
           Texto = 'Para suspender la proteccion, use la opcion [6] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-protectors\b.*-enable\b'
           Texto = 'Para reactivar la proteccion, use la opcion [7] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-protectors\b.*-get\b'
           Texto = 'Para ver la clave de recuperacion, use la opcion [8] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-status\b'
           Texto = 'Para ver el estado y el progreso, use la opcion [1] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-resume\b'
           Texto = 'Para reanudar el cifrado o descifrado, use la opcion [4] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-pause\b'
           Texto = 'Para pausar el cifrado o descifrado, use la opcion [3] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-off\b'
           Texto = 'Para descifrar la unidad, use la opcion [5] del menu.' }
        @{ Patron = 'manage-bde(\.exe)?\b.*-on\b'
           Texto = 'Para activar el cifrado, use la opcion [2] del menu.' }
    )

    $resultado = @()
    foreach ($linea in $Lineas) {
        $traducida = $null
        foreach ($indicacion in $indicaciones) {
            if ($linea -match $indicacion.Patron) {
                $traducida = $indicacion.Texto
                break
            }
        }
        if ($traducida) {
            if ($traducida -notin $resultado) { $resultado += $traducida }
        }
        elseif ($linea -match 'manage-bde') {
            $generica = 'Para continuar, use las opciones del menu.'
            if ($generica -notin $resultado) { $resultado += $generica }
        }
        else {
            $resultado += $linea
        }
    }
    return $resultado
}

# Funcion para ejecutar manage-bde
function Ejecutar-BDE {
    param([string[]]$Argumentos)

    $salida = @(& manage-bde.exe @Argumentos)
    $codigo = $LASTEXITCODE

    # Omitir la cabecera repetida solo si se reconocen la version y el
    # copyright. Conservar los mensajes de estado y error de Windows.
    if ($salida.Count -ge 2 -and $salida[0] -match '\bBitLocker\b.*\s\d+(?:\.\d+){2,3}\s*$' -and
        $salida[1] -match '^\s*Copyright \(C\) \d{4} Microsoft\b') {
        $salida = $salida | Select-Object -Skip 2
    }

    $salida = @(Traducir-IndicacionesBDE -Lineas $salida)
    $detalle = ($salida -join [Environment]::NewLine).Trim("`r", "`n")
    if ($detalle) { Write-Output $detalle }
    if ($codigo -ne 0) {
        throw "Windows devolvio el error $codigo al ejecutar la operacion."
    }
}

# Comprobar el teclado cada 100 ms y consumir la tecla sin mostrarla ni
# pasarla al menu. Sin refresco, esperar directamente a la pulsacion.
# Usar RawUI del host de PowerShell: mezclar Read-Host con
# [Console]::KeyAvailable/ReadKey puede dejar la espera bloqueada y
# detener el refresco de la pantalla de estado.
function Esperar-Tecla {
    param([switch]$SinRefresco, [string]$Accion = 'volver al menu')

    try {
        if (-not $SinRefresco) {
            for ($i = 0; $i -lt 10; $i++) {
                if ($Host.UI.RawUI.KeyAvailable) { break }
                Start-Sleep -Milliseconds 100
            }
            if (-not $Host.UI.RawUI.KeyAvailable) { return $false }
        }
        $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
    }
    catch {
        # Algunos hosts de PowerShell no ofrecen un teclado de consola.
        Read-Host "Pulse ENTER para $Accion" | Out-Null
    }
    return $true
}

function Mostrar-EstadoEnDirecto {
    param([string]$Unidad, [string]$IdVolumen, [switch]$ConResumen)

    $titulo = "[1] $($OpcionesMenu['1'])"
    Mostrar-Pantalla -Titulo $titulo -Unidad $Unidad
    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen

    # Descartar teclas pendientes (por ejemplo, el ENTER del menu) para
    # que no salgan de esta pantalla ni bloqueen su refresco.
    try { $Host.UI.RawUI.FlushInputBuffer() } catch { }

    $anterior = $null
    $detalleAnterior = $null
    $primeraVez = $true
    do {
        $progreso = Obtener-ProgresoConversion -Unidad $Unidad
        if ($progreso -and $progreso.Id -ne $IdVolumen) {
            throw "La unidad $Unidad no esta disponible o ha cambiado. Vuelva a seleccionarla con [9]."
        }

        # Consultar el detalle de Windows en cada refresco y redibujar si
        # cambia cualquier dato: el porcentaje de manage-bde lleva un
        # decimal, asi que la pantalla se mueve antes que el entero de
        # la consulta auxiliar. Preparar el texto antes de borrar la
        # pantalla evita parpadeos durante la consulta.
        $detalle = Ejecutar-BDE -Argumentos @('-status', $IdVolumen)
        $cambio = $primeraVez -or $detalle -ne $detalleAnterior -or
            [bool]$progreso -ne [bool]$anterior -or
            ($progreso -and $anterior -and
                ($progreso.Codigo -ne $anterior.Codigo -or
                 $progreso.Porcentaje -ne $anterior.Porcentaje -or
                 $progreso.Proteccion -ne $anterior.Proteccion -or
                 $progreso.PendienteReinicio -ne $anterior.PendienteReinicio))

        if ($cambio) {
            if (-not $primeraVez) {
                Mostrar-Pantalla -Titulo $titulo -Unidad $Unidad
            }
            if ($progreso) {
                $textoProgreso = Formatear-Progreso $progreso
                $porcentaje = [double]$progreso.Porcentaje
                if ($detalle -match '(\d+)[.,](\d+)\s*%') {
                    $porcentajeTexto = "$($Matches[1]),$($Matches[2])"
                    $porcentaje = [double]("$($Matches[1]).$($Matches[2])")
                    $textoProgreso = $textoProgreso -replace '\(\d+ % cifrado\)',
                        "($porcentajeTexto % cifrado)"
                }
                $bloques = [math]::Floor($porcentaje / 5)
                $barra = ('#' * $bloques).PadRight(20, '-')
                Write-Host "[$barra] $textoProgreso" -ForegroundColor Cyan
                if ($progreso.PendienteReinicio) {
                    Write-Host "BitLocker espera un reinicio para la prueba de hardware del TPM; el cifrado comenzara despues." -ForegroundColor Yellow
                }
            }
            else {
                Write-Host "Vista estatica: Windows no devolvio el progreso en directo." -ForegroundColor Yellow
            }
            Write-Host ""
            Write-Host $detalle
            if ($ConResumen) { Mostrar-Resumen -Unidad $Unidad -Progreso $progreso -TextoProgreso $textoProgreso }

            Write-Host ""
            $detalleAnterior = $detalle
        }

        $anterior = $progreso
        $primeraVez = $false
        Write-Host ("`r{0:HH:mm:ss} | Pulse cualquier tecla para volver al menu." -f (Get-Date)) `
            -NoNewline -ForegroundColor Yellow
    } until (Esperar-Tecla)
}

# Al iniciar o reanudar una conversion, ir directamente a la pantalla
# de estado en directo en vez de indicar que se pulse la opcion [1].
function Mostrar-ProcesoEnDirecto {
    param([string]$Unidad, [string]$IdVolumen)

    Mostrar-EstadoEnDirecto -Unidad $Unidad -IdVolumen $IdVolumen -ConResumen
    $script:YaMostroEstado = $true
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

# Revisar la entrada visible sin volver a escribirla. Solo se recorta la
# respuesta a la pregunta, nunca los espacios de la propia contrasena.
function Pedir-ClaveUsuario {
    Write-Host ""
    Write-Host "Minimo 8 caracteres. Dejela vacia para cancelar."

    do {
        $clave = Read-Host "Introduzca la contrasena de BitLocker"
        if (-not $clave.Length) { return }
        if ($clave.Length -lt 8) {
            Write-Host "La contrasena debe tener al menos 8 caracteres." -ForegroundColor Red
            continue
        }

        Write-Host "Contrasena elegida: $clave" -ForegroundColor Yellow
        do {
            $respuesta = ([string](Read-Host "[ENTER] Aceptar   [R] Rectificar   [N] Cancelar")).Trim()
        } until ($respuesta -in '', 'R', 'N')
        if ($respuesta -eq 'N') { return }
        if ($respuesta -eq '') { return $clave }
    } while ($true)
}

# Una letra se puede reasignar durante la confirmacion. Usar el ID que
# se guardo al seleccionar la unidad, no el del volumen que llegue despues.
function Obtener-VolumenSeleccionado {
    param([string]$Unidad, [string]$IdVolumen)

    $volumen = Get-Volume -DriveLetter $Unidad[0] -ErrorAction SilentlyContinue
    if (-not $IdVolumen -or $volumen.UniqueId -ne $IdVolumen) {
        throw "La unidad $Unidad no esta disponible o ha cambiado. Vuelva a seleccionarla con [9]."
    }
    return $volumen
}

# La consulta puede fallar; manage-bde aun puede ofrecer datos de recuperacion.
function Consultar-VolumenBitLocker {
    param([string]$IdVolumen)

    try {
        return Get-BitLockerVolume -MountPoint $IdVolumen -ErrorAction Stop
    }
    catch {
        return $null
    }
}

# BitLocker puede indicar simplemente "Data" incluso en un pendrive.
# Algunos discos USB se presentan como fijos: comprobar tambien el bus.
function Obtener-InfoAlmacenamiento {
    param([string]$Unidad, [string]$IdVolumen, [switch]$EsSistema)

    $volumen = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen

    $extraible = $volumen.DriveType -eq 'Removable'
    $numeroDisco = $null
    $usb = $false
    try {
        $numeroDisco = (Get-Partition -Volume $volumen -ErrorAction Stop).DiskNumber
        if (-not $EsSistema -and $null -ne $numeroDisco) {
            $usb = (Get-Disk -Number $numeroDisco -ErrorAction Stop).BusType -eq 'USB'
        }
    }
    catch {
        # Los volumenes virtuales pueden carecer de un disco fisico asociado.
    }

    $tipo = if ($EsSistema) { 'Unidad de Windows' }
             elseif ($extraible -and $usb) { 'USB extraible (BitLocker To Go)' }
            elseif ($extraible) { 'Extraible (BitLocker To Go)' }
            elseif ($usb) { 'Disco externo USB' }
            elseif ($volumen.DriveType -eq 'Fixed') { 'Disco fijo de datos' }
            else { 'Unidad de datos' }

    return [pscustomobject]@{
        Tipo = $tipo
        EsSistema = [bool]$EsSistema
        IdVolumen = $volumen.UniqueId
        DiscosExcluidos = $numeroDisco
        CapacidadGB = [math]::Round($volumen.Size / 1GB, 2)
    }
}

function Test-UnidadCompletamenteCifrada {
    param([string]$IdVolumen, $Volumen)

    if (-not $PSBoundParameters.ContainsKey('Volumen')) {
        $Volumen = Consultar-VolumenBitLocker -IdVolumen $IdVolumen
    }
    return [bool]($Volumen -and $Volumen.VolumeStatus -eq 'FullyEncrypted' -and
        $Volumen.LockStatus -eq 'Unlocked')
}

# Una ruta UNC al propio equipo (tambien por IP o alias DNS) no garantiza
# una copia externa. Si no se puede comprobar el servidor, pedir otro destino.
function Comprobar-ServidorRemoto {
    param([string]$Servidor)

    $servidor = $Servidor.TrimEnd('.')
    if (-not $servidor -or $servidor -in '?', 'localhost', $env:COMPUTERNAME) {
        throw 'El recurso de red debe estar en otro equipo.'
    }
    $direcciones = [Net.Dns]::GetHostAddresses($servidor)
    $locales = foreach ($interfaz in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        $interfaz.GetIPProperties().UnicastAddresses.Address
    }
    if (-not $direcciones -or -not $locales) { throw 'No se pudo verificar el servidor de red.' }
    foreach ($ip in $direcciones) {
        if ($ip.IsIPv4MappedToIPv6) { $ip = $ip.MapToIPv4() }
        if ([Net.IPAddress]::IsLoopback($ip) -or $ip -in $locales -or
            $ip -eq [Net.IPAddress]::Any -or $ip -eq [Net.IPAddress]::IPv6Any) {
            throw 'El recurso de red debe estar en otro equipo.'
        }
    }
}

# Evitar que la unica copia de recuperacion quede en la unidad que desbloquea.
# Se excluye el volumen protegido y su disco fisico completo. Solo se permite
# guardar dentro si la unidad ya esta completamente cifrada y desbloqueada,
# porque entonces no se esta iniciando ningun cifrado.
function Validar-CarpetaInforme {
    param([string]$Ruta, [string]$Unidad, $Datos, [switch]$PermitirDentro)

    $carpeta = Get-Item -LiteralPath (Resolver-RutaRed $Ruta) -ErrorAction Stop
    if (-not $carpeta.PSIsContainer -or $carpeta.PSProvider.Name -ne 'FileSystem') {
        throw "Seleccione una carpeta del sistema de archivos."
    }
    $rutaDestino = Resolver-RutaRed $carpeta.FullName
    if ($rutaDestino -like '\\*') {
        if ($rutaDestino -notmatch '^\\\\([^\\]+)\\[^\\]+') { throw 'Ruta de red no valida.' }
        Comprobar-ServidorRemoto -Servidor $Matches[1]
        return $rutaDestino
    }

    $destino = Get-Volume -FilePath $rutaDestino -ErrorAction Stop
    if (-not $destino.UniqueId) { throw 'No se pudo identificar la unidad de destino.' }
    $dentro = $destino.UniqueId -eq $Datos.IdVolumen
    if (-not $dentro) {
        if ($null -eq $Datos.DiscosExcluidos) {
            throw "No se pudo identificar el disco fisico de $Unidad; no se puede verificar un destino seguro."
        }
        $discoDestino = (Get-Partition -Volume $destino -ErrorAction Stop).DiskNumber
        if ($null -eq $discoDestino) {
            throw "No se pudo verificar que el destino este en otro disco fisico que $Unidad."
        }
        $dentro = @($discoDestino | Where-Object { $_ -in $Datos.DiscosExcluidos }).Count -gt 0
    }

    if ($dentro) {
        if ($PermitirDentro) {
            if (Test-UnidadCompletamenteCifrada -IdVolumen $Datos.IdVolumen) {
                return $rutaDestino
            }
            throw "$Unidad debe estar completamente cifrada y desbloqueada para guardar el informe dentro de ella."
        }
        throw "El informe debe guardarse en otro disco fisico que el de $Unidad."
    }
    return $rutaDestino
}

function Seleccionar-CarpetaInforme {
    param([string]$Unidad, $Datos, [switch]$OtraCarpeta)

    $ruta = if (-not $OtraCarpeta) { $CarpetaScript }
    do {
        if ($ruta) {
            try {
                return (Validar-CarpetaInforme -Ruta $ruta -Unidad $Unidad -Datos $Datos)
            }
            catch {
                Write-Host "Destino de recuperacion no valido: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        $omitir = if ($OtraCarpeta) { 'cancelar' } else { 'mostrar los codigos en pantalla' }
        $ruta = ([string](Read-Host "Carpeta en otro disco, USB o red (\\servidor\recurso; ENTER para $omitir)")).Trim().Trim('"')
    } while ($ruta -and $ruta -ne '0')

    if (-not $OtraCarpeta) {
        Write-Host "No se guardara archivo: los codigos de recuperacion se mostraran en pantalla antes de iniciar el cifrado." -ForegroundColor Yellow
    }
}

# Obtener los protectores de recuperacion (ID + clave) a partir de la consulta.
function Obtener-Protectores-Recuperacion {
    param([string]$IdVolumen, $Volumen)

    $protectores = @(
        $Volumen.KeyProtector | Where-Object {
            $_.KeyProtectorType -eq "RecoveryPassword" -and $_.KeyProtectorId -and $_.RecoveryPassword
        }
    )

    if ($protectores.Count -gt 0) {
        return $protectores
    }

    # Respaldo: leer la salida de manage-bde -protectors -get
    $salida = & manage-bde.exe "-protectors" "-get" $IdVolumen 2>$null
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

# ID del protector de contrasena de inicio o de una unidad de datos.
function Obtener-Protector-ClaveUsuario {
    param($Volumen)

    $protector = $Volumen.KeyProtector |
        Where-Object { $_.KeyProtectorType -eq "Password" } |
        Select-Object -First 1
    return $protector.KeyProtectorId
}

function Obtener-RutaInforme {
    param([string]$Unidad, [string]$Carpeta, [string]$NombreEmpresa = $script:NombreEquipoEmpresa)

    # Solo adaptar el nombre del archivo. El TXT y el CSV conservan el dato original.
    $equipo = if ([string]::IsNullOrWhiteSpace($NombreEmpresa)) {
        $env:COMPUTERNAME
    } else {
        $NombreEmpresa.Split([IO.Path]::GetInvalidFileNameChars()) -join '_'
    }
    $nombre = "BitLocker_{0}_{1}.txt" -f $equipo, $Unidad[0]
    return [IO.Path]::Combine($Carpeta, $nombre)
}

# Mantener el bloqueo desde la lectura hasta la verificacion. Asi dos
# tecnicos no pueden decidir a la vez que falta la misma fila en la red.
function Abrir-ArchivoInforme {
    param([string]$Ruta)

    if ([IO.File]::Exists($Ruta) -and
        ([IO.File]::GetAttributes($Ruta) -band [IO.FileAttributes]::ReparsePoint)) {
        throw "El archivo de destino es un enlace: $Ruta"
    }
    try {
        return [IO.File]::Open($Ruta, 'OpenOrCreate', 'ReadWrite', 'None')
    }
    catch {
        if (($_.Exception.GetBaseException().HResult -band 0xffff) -in 32, 33) {
            throw "Archivo en uso: $Ruta. Cierre Excel o el programa que lo tenga abierto."
        }
        throw
    }
}

function Leer-TextoInforme {
    param([IO.Stream]$Archivo, [long]$Posicion = 0)

    $Archivo.Position = $Posicion
    $lector = [IO.StreamReader]::new($Archivo, [Text.UTF8Encoding]::new($false, $true), $true, 4096, $true)
    try { return $lector.ReadToEnd() }
    finally { $lector.Dispose() }
}

# UTF-8 con BOM en archivos nuevos. Verificar el bloque completo antes de
# dar por guardada la copia; si falla, conservar los registros anteriores.
function Agregar-TextoVerificado {
    param([IO.Stream]$Archivo, [string]$Texto)

    $inicio = $Archivo.Length
    $Archivo.Position = $inicio
    try {
        $escritor = [IO.StreamWriter]::new($Archivo, [Text.UTF8Encoding]::new($true, $true), 4096, $true)
        try { $escritor.Write($Texto) }
        finally { $escritor.Dispose() }
        if ($Archivo -is [IO.FileStream]) { $Archivo.Flush($true) }
        $leido = Leer-TextoInforme -Archivo $Archivo -Posicion $inicio
        if (-not [string]::Equals($Texto, $leido, [StringComparison]::Ordinal)) {
            throw 'El contenido leido no coincide con los datos escritos.'
        }
    }
    catch {
        try { $Archivo.SetLength($inicio) } catch { }
        throw
    }
}

# Las opciones [2] y [8] anaden bloques al informe por equipo y unidad.
# Revalidar la carpeta justo antes de escribir en ella.
function Escribir-InformeBitLocker {
    param(
        [string]$Unidad,
        [object[]]$Protectores,
        [string]$EstadoTPM,
        [string]$TipoProteccion,
        [string]$IdClaveUsuario,
        [string]$ClaveUsuario = $null,
        [string]$Carpeta,
        $Datos,
        [switch]$PermitirDentro
    )

    $carpeta = Validar-CarpetaInforme -Ruta $Carpeta -Unidad $Unidad -Datos $Datos `
        -PermitirDentro:$PermitirDentro
    $rutaArchivo = Obtener-RutaInforme -Unidad $Unidad -Carpeta $carpeta
    $hardware = Obtener-HardwareEquipo

    $lineas = @(
        "========================================"
        "BitLocker - Clave de recuperacion"
        "Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
        "Equipo: $env:COMPUTERNAME"
        if ($script:NombreEquipoEmpresa) { "Nombre asignado por la empresa: $script:NombreEquipoEmpresa" }
        "Fabricante: $($hardware.Fabricante)"
        "Modelo: $($hardware.Modelo)"
        "Numero de serie: $($hardware.NumeroSerie)"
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

    $archivo = Abrir-ArchivoInforme -Ruta $rutaArchivo
    try { Agregar-TextoVerificado -Archivo $archivo -Texto (($lineas -join "`r`n") + "`r`n") }
    finally { $archivo.Dispose() }
    return $rutaArchivo
}

function Convertir-TextoExcel {
    param([string]$Valor)

    # Evitar que Excel ejecute como formula un campo introducido por el usuario.
    if ($Valor -match '^\s*[=+@-]') { return "'$Valor" }
    return $Valor
}

# Una consulta con [8] no duplica la activacion de [2] por tener otra fecha
# u otro texto descriptivo. Una rotacion o datos nuevos si se conservan.
function Test-FilaRegistrada {
    param($Fila, [object[]]$Guardadas)

    foreach ($previa in $Guardadas) {
        if ($previa.Equipo -ne $Fila.Equipo -or $previa.Unidad -ne $Fila.Unidad -or
            $previa.IDProtectorRecuperacion -ne $Fila.IDProtectorRecuperacion -or
            $previa.ClaveRecuperacion -cne $Fila.ClaveRecuperacion) { continue }
        if ($Fila.IDProtectorContrasena -and $previa.IDProtectorContrasena -ne $Fila.IDProtectorContrasena) { continue }
        if ($Fila.Contrasena -and -not [string]::Equals($previa.Contrasena, $Fila.Contrasena, [StringComparison]::Ordinal)) { continue }
        if ($Fila.NombreEquipoEmpresa -and $previa.NombreEquipoEmpresa -cne $Fila.NombreEquipoEmpresa) { continue }
        if ($Fila.NumeroSerie -ne 'No disponible' -and $previa.NumeroSerie -ne $Fila.NumeroSerie) { continue }
        return $true
    }
    return $false
}

function Escribir-CsvBitLocker {
    param(
        [string]$Unidad,
        [string]$Carpeta,
        [object[]]$Protectores,
        [string]$EstadoTPM,
        [string]$TipoProteccion,
        [string]$IdClaveUsuario,
        [string]$ClaveUsuario,
        $Datos,
        [switch]$PermitirDentro
    )

    $hardware = Obtener-HardwareEquipo
    $fecha = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    if (-not $Protectores) {
        if (-not $IdClaveUsuario) { throw 'No hay protectores para exportar.' }
        $Protectores = @([pscustomobject]@{ KeyProtectorId = ''; RecoveryPassword = '' })
    }
    $filas = @(foreach ($protector in $Protectores) {
        [pscustomobject][ordered]@{
            Fecha = $fecha
            Equipo = $env:COMPUTERNAME
            NombreEquipoEmpresa = Convertir-TextoExcel $script:NombreEquipoEmpresa
            Fabricante = Convertir-TextoExcel $hardware.Fabricante
            Modelo = Convertir-TextoExcel $hardware.Modelo
            NumeroSerie = Convertir-TextoExcel $hardware.NumeroSerie
            Unidad = $Unidad
            TPM = $EstadoTPM
            TipoProteccion = $TipoProteccion
            IDProtectorRecuperacion = $protector.KeyProtectorId
            ClaveRecuperacion = $protector.RecoveryPassword
            IDProtectorContrasena = $IdClaveUsuario
            Contrasena = Convertir-TextoExcel $ClaveUsuario
        }
    })

    $cabecera = $filas[0].PSObject.Properties.Name -join ';'
    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $Datos.IdVolumen
    $carpeta = Validar-CarpetaInforme -Ruta $Carpeta -Unidad $Unidad -Datos $Datos -PermitirDentro:$PermitirDentro

    # Un inventario por carpeta para todos los equipos y unidades.
    $ruta = [IO.Path]::Combine($carpeta, 'BitLocker_Inventario.csv')
    $archivo = Abrir-ArchivoInforme -Ruta $ruta
    try {
        $texto = Leer-TextoInforme -Archivo $archivo
        # Excel puede quitar las comillas de los nombres al volver a guardar.
        if ($texto -and $texto.Split("`n", 2)[0].TrimEnd("`r").Replace('"', '') -cne $cabecera) {
            throw "El inventario tiene otras columnas: $ruta. Revise la cabecera o elija otra carpeta."
        }
        $guardadas = @(if ($texto) { ConvertFrom-Csv -InputObject $texto -Delimiter ';' -ErrorAction Stop })
        $nuevas = @()
        foreach ($fila in $filas) {
            if (-not (Test-FilaRegistrada -Fila $fila -Guardadas ($guardadas + $nuevas))) {
                $nuevas += $fila
            }
        }
        if ($nuevas.Count) {
            $lineas = @($nuevas | ConvertTo-Csv -Delimiter ';' -NoTypeInformation)
            if ($texto) { $lineas = $lineas | Select-Object -Skip 1 }
            $bloque = ($lineas -join "`r`n") + "`r`n"
            if ($texto -and -not $texto.EndsWith("`n")) { $bloque = "`r`n" + $bloque }
            Agregar-TextoVerificado -Archivo $archivo -Texto $bloque
        }
        return [pscustomobject]@{
            Ruta = $ruta
            Nuevas = $nuevas.Count
            Existentes = $filas.Count - $nuevas.Count
        }
    }
    finally { $archivo.Dispose() }
}

# El reintento solo repite el CSV. La recuperacion y, en [2], la solicitud
# de cifrado ya se completaron antes de llegar aqui.
function Exportar-CsvInforme {
    param([hashtable]$Informe)

    do {
        try {
            $csv = Escribir-CsvBitLocker @Informe
            $script:Resultado.CSV = "[OK] CSV verificado: $($csv.Ruta) | Nuevas: $($csv.Nuevas), ya registradas: $($csv.Existentes)"
            return
        }
        catch {
            $script:Resultado.CSV = '[ERROR] CSV sin verificar. Puede volver a exportar con [8].'
            Write-Host "No se pudo guardar o verificar el CSV: $($_.Exception.Message)" -ForegroundColor Red
        }
        do {
            $accion = ([string](Read-Host '[R] Reintentar   [C] Cambiar carpeta   [M] Mantener solo el TXT')).Trim()
        } until ($accion -in 'R', 'C', 'M')
        if ($accion -eq 'M') { return }
        if ($accion -eq 'C') {
            $otra = Seleccionar-CarpetaInforme -Unidad $Informe.Unidad -Datos $Informe.Datos -OtraCarpeta
            if (-not $otra) { return }
            $Informe.Carpeta = $otra
            $Informe.PermitirDentro = $false
        }
    } while ($true)
}

# BitLocker no devuelve la contrasena de inicio. Solo leerla de un bloque
# que corresponda al ID del protector de contrasena actual.
function Leer-ContrasenaInforme {
    param([string]$Unidad, [string]$Carpeta, [string]$IdClaveUsuario)

    # Los informes anteriores y los creados al omitir el nombre usan el de Windows.
    $rutaActual = Obtener-RutaInforme -Unidad $Unidad -Carpeta $Carpeta
    $rutaWindows = Obtener-RutaInforme -Unidad $Unidad -Carpeta $Carpeta -NombreEmpresa ''
    $idEscapado = [regex]::Escape($IdClaveUsuario)
    $patron = "(?im)^ID del protector de contrasena: $idEscapado\r?\nContrasena de usuario: ([^\r\n]+)"
    foreach ($ruta in ($rutaActual, $rutaWindows | Select-Object -Unique)) {
        $contenido = Get-Content -LiteralPath $ruta -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        if (-not $contenido) { continue }
        $coincidencia = [regex]::Matches([string]$contenido, $patron) | Select-Object -Last 1
        if ($coincidencia) { return $coincidencia.Groups[1].Value }
    }
}

# Funcion para mostrar en pantalla el ID y la clave de recuperacion
function Mostrar-Id-Clave {
    param([string]$Unidad, [string]$IdVolumen)

    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
    $volumen = Consultar-VolumenBitLocker -IdVolumen $IdVolumen
    $esSistema = $volumen.VolumeType -eq 'OperatingSystem' -or
        ($null -eq $volumen -and $Unidad -eq $env:SystemDrive)
    $estadoTPM = if ($esSistema) { (Obtener-EstadoTPM).Estado } else { 'No aplica (datos)' }
    Write-Host "TPM disponible: $estadoTPM"

    $protectores = @(Obtener-Protectores-Recuperacion -IdVolumen $IdVolumen -Volumen $volumen)
    $idClaveUsuario = Obtener-Protector-ClaveUsuario -Volumen $volumen

    if ($protectores.Count -eq 0 -and -not $idClaveUsuario) {
        $script:Resultado.Recuperacion = '[AVISO] No hay protectores de recuperacion disponibles.'
        Write-Host "No se encontro ninguna clave de recuperacion en $Unidad." -ForegroundColor Yellow
        Write-Host "Active BitLocker primero con la opcion [2]."
        return
    }

    $script:Resultado.Recuperacion = if ($protectores.Count) {
        "[OK] Protectores de recuperacion leidos: $($protectores.Count)"
    } else { '[AVISO] Solo se encontro el protector de contrasena.' }
    foreach ($protector in $protectores) {
        Write-Host ""
        Write-Host "ID del protector: $($protector.KeyProtectorId)"
        Write-Host "Clave de recuperacion: $($protector.RecoveryPassword)" -ForegroundColor Yellow
    }

    $claveEnInforme = $null
    if ($idClaveUsuario) {
        Write-Host ""
        Write-Host "ID del protector de contrasena: $idClaveUsuario"
        $claveEnInforme = Leer-ContrasenaInforme -Unidad $Unidad -Carpeta $CarpetaScript -IdClaveUsuario $idClaveUsuario
        if (-not $claveEnInforme) {
            $rutaInforme = ([string](Read-Host "Carpeta donde este el informe (ENTER para omitir)")).Trim().Trim('"')
            if ($rutaInforme) {
                try {
                    $carpetaInforme = Get-Item -LiteralPath (Resolver-RutaRed $rutaInforme) -ErrorAction Stop
                    if (-not $carpetaInforme.PSIsContainer) { throw "No es una carpeta." }
                    $claveEnInforme = Leer-ContrasenaInforme -Unidad $Unidad `
                        -Carpeta $carpetaInforme.FullName -IdClaveUsuario $idClaveUsuario
                }
                catch {
                    Write-Host "No se pudo leer esa carpeta: $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }
        }
        if ($claveEnInforme) {
            Write-Host "Contrasena de usuario (segun informe): $claveEnInforme" -ForegroundColor Yellow
        }
        else {
            Write-Host "Contrasena de usuario: no consta en un informe accesible." -ForegroundColor Yellow
        }
    }

    Write-Host ""
    Write-Host "Que desea hacer con estos datos?" -ForegroundColor Cyan
    Write-Host "  [1] Elegir una carpeta en otro disco, USB o red"
    Write-Host "  [2] Guardar junto al script (dentro de la unidad solo si ya esta cifrada)"
    Write-Host "      $CarpetaScript"
    Write-Host "  [0] No guardar archivo; dejar los datos en pantalla para una foto o anotacion"
    Write-Host ""
    do {
        $accion = ([string](Read-Host "Seleccione 1, 2 o 0")).Trim()
    } until ($accion -in '0', '1', '2')

    if ($accion -eq '0') {
        $script:Resultado.Archivos = '[--] Solo pantalla. Sin archivos TXT ni CSV.'
        Write-Host "No se guardo ningun archivo. Los datos quedan en pantalla; pulse ENTER al terminar." -ForegroundColor Yellow
        return
    }

    $datos = Obtener-InfoAlmacenamiento -Unidad $Unidad -IdVolumen $IdVolumen -EsSistema:$esSistema
    $permitirDentro = $false
    if ($accion -eq '1') {
        $carpeta = Seleccionar-CarpetaInforme -Unidad $Unidad -Datos $datos -OtraCarpeta
        if (-not $carpeta) {
            $script:Resultado.Archivos = '[--] Exportacion cancelada.'
            return
        }
    }
    else {
        $carpeta = $CarpetaScript
        try {
            $carpeta = Validar-CarpetaInforme -Ruta $carpeta -Unidad $Unidad -Datos $datos -PermitirDentro
        }
        catch {
            $script:Resultado.Archivos = '[ERROR] Destino no valido. Sin archivos TXT ni CSV.'
            Write-Host "No se puede guardar junto al script: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "Elija [1] para guardar en otra unidad o [0] para hacer una foto." -ForegroundColor Yellow
            return
        }
        $permitirDentro = $true
    }

    if ($idClaveUsuario -and -not $claveEnInforme -and $carpeta -ne $CarpetaScript) {
        $claveEnInforme = Leer-ContrasenaInforme -Unidad $Unidad -Carpeta $carpeta -IdClaveUsuario $idClaveUsuario
    }
    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
    $informe = @{
        Unidad = $Unidad; Carpeta = $carpeta; Datos = $datos; PermitirDentro = $permitirDentro
        Protectores = $protectores; EstadoTPM = $estadoTPM; TipoProteccion = 'Exportado con [8]'
        IdClaveUsuario = $idClaveUsuario; ClaveUsuario = $claveEnInforme
    }
    $rutaArchivo = Escribir-InformeBitLocker @informe
    $script:Resultado.TXT = "[OK] TXT verificado: $rutaArchivo"
    Exportar-CsvInforme -Informe $informe
}

function Obtener-VolumenParaActivar {
    param([string]$Unidad, [string]$IdVolumen)

    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
    $volumen = Get-BitLockerVolume -MountPoint $IdVolumen -ErrorAction Stop
    if ($volumen.LockStatus -eq 'Locked' -or $volumen.VolumeStatus -ne 'FullyDecrypted' -or
        $volumen.ProtectionStatus -ne 'Off') {
        throw "$Unidad debe estar desbloqueada, totalmente descifrada y sin proteccion."
    }
    if ($volumen.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'Password' }) {
        throw "$Unidad ya tiene un protector de contrasena. Revise los protectores existentes antes de continuar."
    }
    return $volumen
}

# La recuperacion se configura por separado del protector de contrasena.
function Preparar-Recuperacion {
    param([string]$Unidad, [string]$IdVolumen)

    # Leer de nuevo tras las preguntas: un protector anterior puede haberse
    # cambiado o eliminado mientras se elegia la carpeta o la contrasena.
    $volumen = Obtener-VolumenParaActivar -Unidad $Unidad -IdVolumen $IdVolumen

    # Si un intento anterior preparo la recuperacion pero no llego a cifrar,
    # reutilizar su protector evita crear otra clave en cada reintento.
    if (-not ($Volumen.KeyProtector | Where-Object { $_.KeyProtectorType -eq "RecoveryPassword" })) {
        $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
        Add-BitLockerKeyProtector -MountPoint $IdVolumen -RecoveryPasswordProtector `
            -Confirm:$false -ErrorAction Stop | Out-Null
        $volumen = Consultar-VolumenBitLocker -IdVolumen $IdVolumen
    }

    $recuperacion = @(Obtener-Protectores-Recuperacion -IdVolumen $IdVolumen -Volumen $volumen)
    if ($recuperacion.Count -eq 0) {
        throw "No se pudo verificar el protector de recuperacion en $Unidad. No se inicio el cifrado."
    }
    return $recuperacion
}

# La escritura del informe no garantiza que el protector siga vigente.
function Comprobar-RecuperacionVigente {
    param([string]$Unidad, [string]$IdVolumen, [object[]]$Protectores)

    $volumen = Obtener-VolumenParaActivar -Unidad $Unidad -IdVolumen $IdVolumen
    $vigentes = @(Obtener-Protectores-Recuperacion -IdVolumen $IdVolumen -Volumen $volumen)
    foreach ($protector in $Protectores) {
        if (-not ($vigentes | Where-Object {
            $_.KeyProtectorId -eq $protector.KeyProtectorId -and $_.RecoveryPassword -ceq $protector.RecoveryPassword
        })) {
            throw "La recuperacion de $Unidad ha cambiado. No se inicio el cifrado; vuelva a ejecutar la opcion [2]."
        }
    }
    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
    $script:Resultado.Recuperacion = "[OK] Protectores de recuperacion verificados: $($Protectores.Count)"
}

# Sin carpeta de destino, la recuperacion se muestra en pantalla para copiarla
# o fotografiarla. [8] puede volver a leer la clave mientras Windows y la unidad
# sean accesibles, pero no si Windows no arranca o el disco queda bloqueado.
function Mostrar-RecuperacionEnPantalla {
    param([string]$Unidad, [object[]]$Protectores, [string]$ClaveUsuario)

    Write-Host ""
    Write-Host "No se guardara ningun archivo de recuperacion." -ForegroundColor Yellow
    Write-Host "Copie o fotografie ahora estos datos: sin ellos no podra recuperar $Unidad si no puede desbloquearla (por ejemplo, si Windows no arranca o el disco queda bloqueado)." -ForegroundColor Yellow
    Write-Host "La opcion [8] puede volver a mostrar la clave de recuperacion mientras Windows funcione y la unidad este accesible, pero no estara disponible si Windows no arranca." -ForegroundColor Yellow
    foreach ($protector in $Protectores) {
        Write-Host ""
        Write-Host "ID del protector de clave: $($protector.KeyProtectorId)"
        Write-Host "Clave de recuperacion: $($protector.RecoveryPassword)" -ForegroundColor Yellow
    }
    if ($ClaveUsuario) {
        Write-Host ""
        Write-Host "Contrasena de usuario: $ClaveUsuario" -ForegroundColor Yellow
        Write-Host "Guarde tambien esta contrasena: BitLocker no puede volver a mostrarla y [8] no la recupera si no hay un informe guardado." -ForegroundColor Yellow
    }
    Write-Host ""
    do {
        $respuesta = ([string](Read-Host "Pulse ENTER para iniciar el cifrado (escriba N para cancelar)")).Trim()
    } until ($respuesta -in '', 'N', 'NO')
    return ($respuesta -eq '')
}

# Preparar el protector y guardar su clave fuera del disco protegido antes
# de solicitar el cifrado. Si no hay carpeta, se muestra en pantalla y se
# espera confirmacion. Conservar el destino verificado para el resto de [2].
function Preparar-InformeRecuperacion {
    param(
        [string]$Unidad,
        [string]$IdVolumen,
        [string]$Carpeta,
        $Datos,
        [string]$EstadoTPM,
        [string]$TipoProteccion,
        [string]$ClaveUsuario
    )

    $informe = @{
        Unidad = $Unidad; Carpeta = $Carpeta; Datos = $Datos
        EstadoTPM = $EstadoTPM; TipoProteccion = $TipoProteccion
        Protectores = @(Preparar-Recuperacion -Unidad $Unidad -IdVolumen $IdVolumen)
    }
    if (-not $Carpeta) {
        $script:Resultado.Archivos = '[--] Recuperacion en pantalla. Sin archivos TXT ni CSV.'
        if (-not (Mostrar-RecuperacionEnPantalla -Unidad $Unidad -Protectores $informe.Protectores -ClaveUsuario $ClaveUsuario)) {
            $script:Resultado.Windows = '[--] Cifrado cancelado.'
            Write-Host "Cifrado cancelado. El protector de recuperacion ya creado se conserva para un proximo intento." -ForegroundColor Yellow
            return $null
        }
        return $informe
    }

    # El kit puede estar en un recurso de solo lectura. Permitir elegir
    # otro destino sin volver a crear el protector ni pedir la contrasena.
    while ($informe.Carpeta) {
        $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
        try {
            $ruta = Escribir-InformeBitLocker @informe
            $script:Resultado.TXT = "[OK] TXT de recuperacion verificado: $ruta"
            Write-Host $script:Resultado.TXT -ForegroundColor Green
            return $informe
        }
        catch {
            $script:Resultado.TXT = '[ERROR] TXT de recuperacion sin verificar.'
            Write-Host "No se pudo guardar o verificar el TXT: $($_.Exception.Message)" -ForegroundColor Red
            $informe.Carpeta = Seleccionar-CarpetaInforme -Unidad $Unidad -Datos $Datos -OtraCarpeta
        }
    }
    throw 'No se pudo guardar la recuperacion o verificar su escritura. No se inicio el cifrado.'
}

# En datos, elegir el alcance y custodiar la recuperacion antes de cifrar.
function Activar-BitLocker-Datos {
    param([string]$Unidad, [string]$IdVolumen)

    $datos = Obtener-InfoAlmacenamiento -Unidad $Unidad -IdVolumen $IdVolumen
    Write-Host "Tipo: $($datos.Tipo)    Capacidad: $($datos.CapacidadGB) GB"
    Write-Host "Proteccion: contrasena + clave de recuperacion"
    Write-Host ""
    Write-Host "Alcance del cifrado" -ForegroundColor Cyan
    Write-Host "  [1] Cifrar solo el espacio utilizado (unidades nuevas)"
    Write-Host "  [2] Cifrar toda la unidad (recomendado si ya se ha utilizado)"
    Write-Host ""
    Write-Host "  [0] Cancelar"
    Write-Host ""
    do {
        $opcionDatos = (Read-Host "Seleccione 1, 2 o 0").Trim()
    } until ($opcionDatos -in '0', '1', '2')
    if ($opcionDatos -eq '0') { return }

    $soloUsado = $opcionDatos -eq '1'
    $alcance = if ($soloUsado) { 'solo espacio utilizado' } else { 'unidad completa' }
    $carpeta = Seleccionar-CarpetaInforme -Unidad $Unidad -Datos $datos
    if ($carpeta) {
        Write-Host "La clave de recuperacion y la contrasena se guardaran en texto plano en: $carpeta" -ForegroundColor Yellow
    }
    if (-not (Confirmar-Operacion "Activar cifrado en $Unidad ($alcance)")) { return }

    $clave = Pedir-ClaveUsuario
    if (-not $clave) { return }
    $tipo = "Contrasena y recuperacion ($($datos.Tipo), $alcance)"
    $informe = Preparar-InformeRecuperacion -Unidad $Unidad -IdVolumen $IdVolumen `
        -Carpeta $carpeta -Datos $datos -EstadoTPM 'No aplica (datos)' `
        -TipoProteccion "Prevista: $tipo" -ClaveUsuario $clave
    if (-not $informe) { return }
    Comprobar-RecuperacionVigente -Unidad $Unidad -IdVolumen $IdVolumen -Protectores $informe.Protectores
    $claveSegura = ConvertTo-SecureString $clave -AsPlainText -Force
    try {
        Enable-BitLocker -MountPoint $IdVolumen -PasswordProtector -Password $claveSegura `
            -UsedSpaceOnly:$soloUsado -Confirm:$false -ErrorAction Stop | Out-Null
    }
    finally {
        $claveSegura.Dispose()
    }
    $informe.TipoProteccion = $tipo
    Finalizar-Activacion -Informe $informe -ClaveUsuario $clave
}

# Los tres tipos de activacion usan la misma recuperacion ya verificada.
# Solo despues de la aceptacion se conoce el ID del protector de contrasena.
function Finalizar-Activacion {
    param([hashtable]$Informe, [string]$ClaveUsuario)

    $unidad = $Informe.Unidad
    $idVolumen = $Informe.Datos.IdVolumen
    $script:Resultado.Windows = '[OK] Windows acepto la solicitud de cifrado.'
    if ($Informe.Carpeta) {
        if ($ClaveUsuario) {
            try {
                for ($i = 1; $i -le 5; $i++) {
                    $volumen = Consultar-VolumenBitLocker -IdVolumen $IdVolumen
                    $id = Obtener-Protector-ClaveUsuario -Volumen $volumen
                    if ($id) { break }
                    if ($i -lt 5) { Start-Sleep -Seconds 2 }
                }
                if (-not $id) { throw "No se pudo identificar el protector de contrasena en $Unidad." }
                $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
                $Informe.IdClaveUsuario = $id
                $Informe.ClaveUsuario = $ClaveUsuario
                $bloqueClave = $Informe.Clone()
                $bloqueClave.Protectores = @()
                $ruta = Escribir-InformeBitLocker @bloqueClave
                $script:Resultado.TXT = "[OK] TXT de recuperacion y contrasena verificado: $ruta"
            }
            catch {
                $script:Resultado.Contrasena = '[ERROR] No se pudo completar el informe con la contrasena. Conservela por separado.'
                Write-Host "$($script:Resultado.Contrasena) $($_.Exception.Message)" -ForegroundColor Red
            }
        }
        Exportar-CsvInforme -Informe $Informe
    }
    Mostrar-ProcesoEnDirecto -Unidad $Unidad -IdVolumen $IdVolumen
}

function Activar-BitLocker-SinTPM {
    param(
        [string]$Unidad,
        [string]$IdVolumen,
        [string]$ClaveUsuario,
        [string]$Carpeta,
        $Datos
    )

    $informe = Preparar-InformeRecuperacion -Unidad $Unidad -IdVolumen $IdVolumen `
        -Carpeta $Carpeta -Datos $Datos -EstadoTPM 'No' -TipoProteccion 'Contrasena (sin TPM)' `
        -ClaveUsuario $ClaveUsuario
    if (-not $informe) { return }
    Habilitar-BitLocker-SinTPM

    $claveSegura = ConvertTo-SecureString $ClaveUsuario -AsPlainText -Force
    try {
        # Enable-BitLocker no admite el protector de contrasena y el de
        # recuperacion en la misma llamada. La recuperacion ya esta preparada.
        Comprobar-RecuperacionVigente -Unidad $Unidad -IdVolumen $IdVolumen -Protectores $informe.Protectores
        Enable-BitLocker -MountPoint $IdVolumen -PasswordProtector `
            -Password $claveSegura -SkipHardwareTest -Confirm:$false -ErrorAction Stop | Out-Null
    }
    finally {
        $claveSegura.Dispose()
    }

    Finalizar-Activacion -Informe $informe -ClaveUsuario $ClaveUsuario
}

function Activar-BitLocker-ConTPM {
    param(
        [string]$Unidad,
        [string]$IdVolumen,
        [string]$Carpeta,
        $Datos,
        [string]$EstadoTPM
    )

    $informe = Preparar-InformeRecuperacion -Unidad $Unidad -IdVolumen $IdVolumen `
        -Carpeta $Carpeta -Datos $Datos -EstadoTPM $EstadoTPM -TipoProteccion 'TPM'
    if (-not $informe) { return }
    Comprobar-RecuperacionVigente -Unidad $Unidad -IdVolumen $IdVolumen -Protectores $informe.Protectores
    # La recuperacion ya existe; -on usa el TPM sin crear otra clave.
    # -SkipHardwareTest evita la prueba de hardware y el reinicio previo.
    Ejecutar-BDE -Argumentos @("-on", $IdVolumen, "-SkipHardwareTest")
    Finalizar-Activacion -Informe $informe
}

# Flujo de activacion de la opcion [2], independiente del bucle del menu.
function Activar-BitLocker-EnUnidad {
    param([string]$Unidad, [string]$IdVolumen)

    $volumen = Obtener-VolumenParaActivar -Unidad $Unidad -IdVolumen $IdVolumen

    # El TPM del equipo solo interviene en la unidad de arranque.
    if ($volumen.VolumeType -in 'Data', 'FixedData', 'RemovableData') {
        Activar-BitLocker-Datos -Unidad $Unidad -IdVolumen $IdVolumen
        return
    }
    if ($volumen.VolumeType -ne 'OperatingSystem') {
        throw "No se reconoce el tipo de la unidad $Unidad. Se cancelo la activacion."
    }

    $tpm = Obtener-EstadoTPM
    if ($tpm.Estado -notin 'Si', 'No') {
        throw "Activacion cancelada: no se pudo determinar si hay TPM. $($tpm.Detalle)"
    }

    # La recuperacion debe guardarse fuera del disco de Windows antes de
    # activar BitLocker, tanto con TPM como sin el.
    $datos = Obtener-InfoAlmacenamiento -Unidad $Unidad -IdVolumen $IdVolumen -EsSistema
    $carpeta = Seleccionar-CarpetaInforme -Unidad $Unidad -Datos $datos
    if ($carpeta) {
        if ($tpm.Estado -eq 'Si') {
            Write-Host "La clave de recuperacion se guardara en texto plano en: $carpeta" -ForegroundColor Yellow
        }
        else {
            Write-Host "La clave de recuperacion y la contrasena se guardaran en texto plano en: $carpeta" -ForegroundColor Yellow
        }
    }

    if (-not (Confirmar-Operacion "Activar cifrado en $Unidad")) { return }
    if ($tpm.Estado -eq 'Si') {
        Write-Host "TPM detectado: se activara BitLocker con TPM, sin pedir contrasena." -ForegroundColor Green
        Activar-BitLocker-ConTPM -Unidad $Unidad -IdVolumen $IdVolumen -Carpeta $carpeta `
            -Datos $datos -EstadoTPM $tpm.Estado
    }
    else {
        Write-Host "No se detecto TPM en este equipo." -ForegroundColor Yellow
        $claveUsuario = Pedir-ClaveUsuario
        if (-not $claveUsuario) {
            Write-Host "Activacion cancelada: no se introdujo ninguna contrasena." -ForegroundColor Yellow
            return
        }
        Activar-BitLocker-SinTPM -Unidad $Unidad -IdVolumen $IdVolumen -ClaveUsuario $claveUsuario `
            -Carpeta $carpeta -Datos $datos
    }
}

function Solicitar-Conversion {
    param(
        [string]$Unidad,
        [string]$IdVolumen,
        [string]$Accion,
        [string]$Comando
    )

    if (-not (Confirmar-Operacion "$Accion $Unidad")) { return }
    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
    Ejecutar-BDE -Argumentos @($Comando, $IdVolumen)
    $script:Resultado.Windows = "[OK] Windows acepto la solicitud: $Accion $Unidad."
    if ($Comando -in '-resume', '-off') {
        Mostrar-ProcesoEnDirecto -Unidad $Unidad -IdVolumen $IdVolumen
    }
}

# El resumen pertenece solo a la operacion actual. Si se abre la vista en
# directo se dibuja alli en cada refresco, para que no se borre al entrar.
function Ejecutar-OpcionUnidad {
    param([string]$Unidad, [string]$Opcion, [string]$IdVolumen)

    $script:Resultado = [ordered]@{}
    $script:YaMostroEstado = $false
    try {
        switch ($Opcion) {
            '1' {
                Mostrar-EstadoEnDirecto -Unidad $Unidad -IdVolumen $IdVolumen
            }
            '2' {
                Activar-BitLocker-EnUnidad -Unidad $Unidad -IdVolumen $IdVolumen
            }
            '3' {
                Solicitar-Conversion -Unidad $Unidad -IdVolumen $IdVolumen `
                    -Accion 'Pausar cifrado o descifrado de' -Comando '-pause'
            }
            '4' {
                Solicitar-Conversion -Unidad $Unidad -IdVolumen $IdVolumen `
                    -Accion 'Reanudar cifrado o descifrado de' -Comando '-resume'
            }
            '5' {
                Write-Host "ATENCION: La unidad quedara sin cifrar al finalizar." -ForegroundColor Red
                Solicitar-Conversion -Unidad $Unidad -IdVolumen $IdVolumen `
                    -Accion 'Descifrar completamente' -Comando '-off'
            }
            '6' {
                Write-Host "La proteccion quedara suspendida hasta su reactivacion manual." -ForegroundColor Yellow
                if (Confirmar-Operacion "Suspender proteccion de $Unidad") {
                    $volumen = Get-BitLockerVolume -MountPoint $IdVolumen -ErrorAction Stop
                    if (-not $volumen.VolumeType) { throw "No se pudo determinar el tipo de unidad de $Unidad." }
                    $parametros = @{ MountPoint = $IdVolumen; ErrorAction = 'Stop' }
                    # El contador de reinicios solo es valido para la unidad de Windows.
                    if ($volumen.VolumeType -eq 'OperatingSystem') { $parametros.RebootCount = 0 }

                    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
                    Suspend-BitLocker @parametros
                    $script:Resultado.Windows = '[OK] Proteccion suspendida. Reactive con [7].'
                }
            }
            '7' {
                if (Confirmar-Operacion "Reactivar proteccion de $Unidad") {
                    $null = Obtener-VolumenSeleccionado -Unidad $Unidad -IdVolumen $IdVolumen
                    Resume-BitLocker -MountPoint $IdVolumen -ErrorAction Stop
                    $script:Resultado.Windows = '[OK] Windows acepto la reactivacion de la proteccion.'
                }
            }
            '8' {
                Mostrar-Id-Clave -Unidad $Unidad -IdVolumen $IdVolumen
            }
            default {
                Write-Host "Seleccione un numero del 0 al 9." -ForegroundColor Yellow
            }
        }
    }
    catch {
        $script:Resultado.Error = '[ERROR] Operacion incompleta. Revise el detalle del error.'
        throw
    }
    finally {
        if ($Opcion -in '2', '3', '4', '5', '6', '7', '8' -and -not $script:YaMostroEstado) {
            if (-not $script:Resultado.Count) { $script:Resultado.Estado = '[--] Operacion cancelada.' }
            $progreso = Obtener-ProgresoConversion -Unidad $Unidad
            if ($progreso.Id -ne $IdVolumen) { $progreso = $null }
            Mostrar-Resumen -Unidad $Unidad -Progreso $progreso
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
    Mostrar-Pantalla -Titulo 'Comprobacion del equipo'
    if ($SolicitarElevacion) {
        try {
            # Pasar la ruta como argumento de -File, sin convertirla en
            # codigo. El proceso elevado ya no vuelve a solicitar elevacion.
            $archivo = Resolver-RutaRed $PSCommandPath
            $argumentos = '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $archivo)
            Write-Host "Solicitando permisos de administrador..." -ForegroundColor Yellow
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $argumentos `
                -WorkingDirectory $PSHOME -Verb RunAs -ErrorAction Stop
            exit
        }
        catch {
            Write-Host "No se pudo ejecutar como administrador: $($_.Exception.Message)" -ForegroundColor Red
        }
    }
    else {
        Write-Host "Ejecute Ejecutar-BitLocker-Admin.bat para abrir el menu como administrador." -ForegroundColor Red
    }
    Write-Host ""
    Write-Host "Pulse cualquier tecla para salir." -ForegroundColor Yellow
    $null = Esperar-Tecla -SinRefresco -Accion 'salir'
    exit 1
}

$CarpetaScript = Resolver-RutaRed $CarpetaScript

# Seleccionar unidad inicial
$seleccion = Seleccionar-Unidad
if (-not $seleccion) { exit 1 }

# Menu principal
do {
    $unidad = $seleccion.Letra
    Mostrar-MenuPrincipal -Unidad $unidad
    $opcion = ([string](Read-Host "Seleccione una opcion")).Trim()
    $script:YaMostroEstado = $false

    try {
        # Estado y cambio de unidad dibujan su propia cabecera al refrescar.
        if ($opcion -notin '1', '9') {
            $titulo = if ($OpcionesMenu.ContainsKey($opcion)) {
                "[$opcion] $($OpcionesMenu[$opcion])"
            } else {
                'Opcion no valida'
            }
            Mostrar-Pantalla -Titulo $titulo -Unidad $unidad
        }

        switch ($opcion) {
            "9" {
                $seleccion = Seleccionar-Unidad -UnidadActual $unidad
            }

            "0" {
                Write-Host "Saliendo del programa..." -ForegroundColor Cyan
            }

            default {
                Ejecutar-OpcionUnidad -Unidad $unidad -Opcion $opcion -IdVolumen $seleccion.IdVolumen
            }
        }
    }
    catch {
        Write-Host ""
        Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
        if ($opcion -in '1', '9') {
            Write-Host "Pulse cualquier tecla para volver al menu." -ForegroundColor Yellow
            $null = Esperar-Tecla -SinRefresco
        }
    }

    if ($opcion -notin '0', '1', '9' -and -not $script:YaMostroEstado) {
        Write-Host ""
        Read-Host "Pulse ENTER para volver al menu" | Out-Null
    }

} while ($opcion -ne "0")
