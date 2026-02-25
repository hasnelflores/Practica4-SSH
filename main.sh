
#!/bin/ash

# Cargamos las funciones modulares (Requerimiento de la Rubrica)
. ./funciones_alpine.sh

while true; do
    clear
    echo "==============================================="
    echo "        MENU PRINCIPAL - ALPINE LINUX"
    echo "==============================================="
    echo "1. Configurar SSH"
    echo "2. Gestionar DHCP"
    echo "3. Gestionar DNS"
    echo "4. Salir"
    echo "==============================================="
    read -p "Seleccione una opcion: " op

    case $op in
        1) gestionar_ssh ;;
        2) gestionar_dhcp ;;
        3) gestionar_dns ;;
        4) exit 0 ;;
        *) echo "Opcion Invalida" ; sleep 1 ;;
    esac
done
