Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Cargar biblioteca de funciones
. .\funciones.ps1

# Verificar privilegios de administrador
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p  = New-Object Security.Principal.WindowsPrincipal($id)

if (-not $p.IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)) {
    Write-Host "Ejecuta como ADMINISTRADOR." -ForegroundColor Red
    exit
}

do {
    Clear-Host
    Write-Host "==============================================="
    Write-Host "                MENU PRINCIPAL"
    Write-Host "==============================================="
    Write-Host "1. SSH"
    Write-Host "2. DHCP"
    Write-Host "3. DNS"
    Write-Host "4. Salir"
    Write-Host "==============================================="

    $op = (Read-Host "Seleccione una opcion").Trim()

    switch ($op) {
        "1" { Asegurar-SSH }
        "2" { Menu-DHCP }
        "3" { Menu-DNS }
        "4" { Write-Host "Cerrando sesion..."; break }
        Default { Write-Host "Opcion invalida." -ForegroundColor Red }
    }

    if ($op -ne "4") {
        Write-Host "`nPresione ENTER para continuar..."
        Read-Host | Out-Null
    }

} while ($op -ne "4")