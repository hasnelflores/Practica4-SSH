function Probar-IPv4([string]$Ip) {
    if ([string]::IsNullOrWhiteSpace($Ip)) { return $false }
    $addr = $null
    if (-not [System.Net.IPAddress]::TryParse($Ip, [ref]$addr)) { return $false }
    return ($addr.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork)
}

function Leer-IPv4([string]$Prompt) {
    while ($true) {
        $ip = (Read-Host $Prompt).Trim()
        if (Probar-IPv4 $ip) { return $ip }
        Write-Host "IP invalida." -ForegroundColor Red
    }
}

function Asegurar-SSH {
    Write-Host "`nVerificando SSH..." -ForegroundColor Cyan
    Set-Service sshd -StartupType Automatic
    Start-Service sshd -ErrorAction SilentlyContinue
    $regla = Get-NetFirewallRule -DisplayName "SSH22" -ErrorAction SilentlyContinue
    if (-not $regla) {
        New-NetFirewallRule -Name "SSH22" -DisplayName "SSH22" -Protocol TCP -LocalPort 22 -Direction Inbound -Action Allow
    }
    Write-Host "SSH listo." -ForegroundColor Green
}

# --- SECCION DHCP ---
function Verificar-DHCP {
    if ((Get-WindowsFeature -Name DHCP).Installed) {
        Write-Host "DHCP instalado." -ForegroundColor Green
    } else {
        Write-Host "DHCP NO instalado." -ForegroundColor Yellow
    }
}

function Configurar-DHCP {
    try {
        Write-Host "[*] Instalando/Verificando DHCP..." -ForegroundColor Yellow
        Install-WindowsFeature -Name DHCP -IncludeManagementTools -ErrorAction SilentlyContinue
        $adaptadores = Get-NetAdapter | Where-Object {$_.Status -eq "Up"}
        $adaptadores | Select-Object Name
        $iface = Read-Host "Seleccione la interfaz"
        $name = Read-Host "Nombre del ambito"
        $serverIP = Leer-IPv4 "IP del servidor"
        $end = Leer-IPv4 "IP Final del rango clientes"
        $gateway = Leer-IPv4 "Gateway"
        $dns1 = Leer-IPv4 "DNS Primario"
        $dns2 = Read-Host "DNS Secundario (opcional)"
        if ($dns2 -and -not (Probar-IPv4 $dns2)) { $dns2 = $null }
        $leaseSeconds = Read-Host "Tiempo de concesion en segundos"
        $leaseTime = New-TimeSpan -Seconds ([int]$leaseSeconds)
        Get-NetIPAddress -InterfaceAlias $iface -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false
        New-NetIPAddress -InterfaceAlias $iface -IPAddress $serverIP -PrefixLength 24 -AddressFamily IPv4
        $oct = $serverIP.Split('.')
        $startRange = "$($oct[0]).$($oct[1]).$($oct[2]).$([int]$oct[3] + 1)"
        Add-DhcpServerv4Scope -Name $name -StartRange $startRange -EndRange $end -SubnetMask 255.255.255.0 -LeaseDuration $leaseTime -State Active
        $scope = Get-DhcpServerv4Scope | Where-Object {$_.Name -eq $name}
        Set-DhcpServerv4OptionValue -ScopeId $scope.ScopeId -Router $gateway -DnsServer @($dns1, $dns2)
        Set-DhcpServerv4Binding -InterfaceAlias $iface -BindingState $true
        Restart-Service DHCPServer
        Write-Host "[OK] DHCP configurado completamente." -ForegroundColor Green
    } catch {
        Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    }
}

function Menu-DHCP {
    while ($true) {
        Clear-Host
        Write-Host "--- GESTOR DHCP ---" -ForegroundColor Cyan
        Write-Host "1. Verificar"
        Write-Host "2. Instalar y Configurar"
        Write-Host "3. Volver"
        $op = Read-Host "Seleccione"
        switch ($op) {
            "1" { Verificar-DHCP }
            "2" { Configurar-DHCP }
            "3" { return }
        }
        Read-Host "ENTER para continuar"
    }
}

# --- SECCION DNS CON ABC DE DOMINIOS ---
function Verificar-DNS {
    if ((Get-WindowsFeature -Name DNS).Installed) {
        Write-Host "DNS instalado." -ForegroundColor Green
    } else {
        Write-Host "DNS NO instalado." -ForegroundColor Yellow
    }
}

function Instalar-DNS {
    Write-Host "Instalando DNS..." -ForegroundColor Cyan
    Install-WindowsFeature -Name DNS -IncludeManagementTools
    Start-Service DNS
    Write-Host "DNS instalado." -ForegroundColor Green
}

function Configurar-DNS {
    $forward = Leer-IPv4 "IP Forwarder (ej: 8.8.8.8)"
    Set-DnsServerForwarder -IPAddress $forward -PassThru -ErrorAction SilentlyContinue
    Restart-Service DNS
    Write-Host "Forwarder configurado." -ForegroundColor Green
}

function Listar-Dominios {
    Write-Host "`n=== DOMINIOS CONFIGURADOS ===" -ForegroundColor Yellow
    Get-DnsServerZone | Where-Object { $_.IsAutoCreated -eq $false } | Select-Object ZoneName, ZoneType
}

function Agregar-Dominio {
    $dom = Read-Host "Nombre dominio (ej: midominio.local)"
    $ip = Leer-IPv4 "Introduce la IP para este dominio"
    $www = Read-Host "Agregar www? (s/n)"
    Write-Host "Creando zona para $dom apuntando a $ip..." -ForegroundColor Cyan
    Add-DnsServerPrimaryZone -Name $dom -ZoneFile "$dom.dns"
    Add-DnsServerResourceRecordA -Name "@" -ZoneName $dom -IPv4Address $ip
    Add-DnsServerResourceRecordA -Name "ns" -ZoneName $dom -IPv4Address $ip
    if ($www.ToLower() -eq "s") {
        Add-DnsServerResourceRecordA -Name "www" -ZoneName $dom -IPv4Address $ip
    }
    Restart-Service DNS
    Write-Host "Dominio agregado con exito!" -ForegroundColor Green
}

function Borrar-Dominio {
    $dom = Read-Host "Dominio a eliminar"
    Remove-DnsServerZone -Name $dom -Force
    Restart-Service DNS
    Write-Host "Dominio eliminado" -ForegroundColor Red
}

function Consultar-DNS {
    $dom = Read-Host "Dominio a consultar"
    Resolve-DnsName $dom
}

function Menu-DNS {
    while ($true) {
        Clear-Host
        Write-Host "Menu de configuracion del servicio DNS" -ForegroundColor Magenta
        Write-Host "1. Verificar Instalacion"
        Write-Host "2. Instalar"
        Write-Host "3. Configurar"
        Write-Host "4. Menu de dominios"
        Write-Host "5. Volver"

        $op = Read-Host "Seleccione"

        switch ($op) {
            "1" { Verificar-DNS }
            "2" { Instalar-DNS }
            "3" { Configurar-DNS }
            "4" {
                while ($true) {
                    Clear-Host
                    Write-Host " ABC de dominios" -ForegroundColor Cyan
                    Write-Host "------------------------"
                    Write-Host "1. Ver Todos los dominios"
                    Write-Host "2. Crear"
                    Write-Host "3. Eliminar"
                    Write-Host "4. Buscar"
                    Write-Host "5. Regresar"

                    $sub = Read-Host "Opcion"
                    switch ($sub) {
                        "1" { Listar-Dominios }
                        "2" { Agregar-Dominio }
                        "3" { Borrar-Dominio }
                        "4" { Consultar-DNS }
                        "5" { break }
                    }
                    if ($sub -eq "5") { break }
                    Read-Host "`nENTER para continuar..."
                }
            }
            "5" { return }
        }
        if ($op -ne "4" -and $op -ne "5") { Read-Host "ENTER para continuar" }
    }
}