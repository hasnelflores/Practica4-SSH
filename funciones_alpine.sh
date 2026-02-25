
#!/bin/ash

# ==========================================
# VARIABLES GLOBALES
# ==========================================
KEA_PKG="kea-dhcp4"
KEA_SVC="kea-dhcp4"
KEA_CONF="/etc/kea/kea-dhcp4.conf"
KEA_LEASES="/var/lib/kea/kea-leases4.csv"
STATE_FILE="/etc/kea/kea_menu_state.env"
ZONES_DIR="/etc/bind/zones"
DNS_CONF="/etc/bind/named.conf"

# ==========================================
# UTILIDADES GENERALES
# ==========================================
pausa() { printf "\nPresiona Enter para continuar..." >&2; read -r _; }
existe_comando() { command -v "$1" >/dev/null 2>&1; }

# ==========================================
# 1. GESTION SSH
# ==========================================
gestionar_ssh() {
  echo "--- Instalando y Configurando SSH ---"
  apk add --no-cache openssh
  echo "PermitRootLogin yes" >> /etc/ssh/sshd_config
  rc-update add sshd default >/dev/null 2>&1
  rc-service sshd restart
  echo "SSH listo. Acceso root permitido por red."
  pausa
}

# ==========================================
# 2. GESTION DHCP (Avanzado - Sin pedir IP estatica)
# ==========================================
asegurar_herramientas_ip() {
  if ! existe_comando ip; then
    apk add --no-cache iproute2 >/dev/null 2>&1 || return 1
  fi
  return 0
}

ip_a_vars() {
  ip="$1"; pref="$2"
  IFS='.' read -r a b c d <<INNER_EOF
$ip
INNER_EOF
  eval "${pref}1=\${a:-}"; eval "${pref}2=\${b:-}"; eval "${pref}3=\${c:-}"; eval "${pref}4=\${d:-}"
}

es_octeto() {
  o="$1"
  echo "$o" | grep -Eq '^[0-9]+$' || return 1
  [ "$o" -ge 0 ] 2>/dev/null && [ "$o" -le 255 ] 2>/dev/null
}

es_ipv4_valida() {
  ip="$1"
  case "$ip" in
    0.0.0.0|255.255.255.255) return 1 ;;
  esac
  echo "$ip" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' || return 1
  ip_a_vars "$ip" "o"
  es_octeto "${o1:-}" && es_octeto "${o2:-}" && es_octeto "${o3:-}" && es_octeto "${o4:-}"
}

comparar_ip() {
  ip1="$1"; ip2="$2"
  ip_a_vars "$ip1" "a"; ip_a_vars "$ip2" "b"
  for k in 1 2 3 4; do
    eval x=\$a$k; eval y=\$b$k
    [ "$x" -lt "$y" ] && { echo -1; return; }
    [ "$x" -gt "$y" ] && { echo 1; return; }
  done
  echo 0
}

sumar_uno_ip() {
  ip="$1"; ip_a_vars "$ip" "t"
  a=${t1}; b=${t2}; c=${t3}; d=${t4}
  d=$((d+1))
  if [ "$d" -ge 256 ]; then d=0; c=$((c+1)); fi
  if [ "$c" -ge 256 ]; then c=0; b=$((b+1)); fi
  if [ "$b" -ge 256 ]; then b=0; a=$((a+1)); fi
  echo "$a.$b.$c.$d"
}

detectar_prefijo_por_ip() {
  ip="$1"; ip_a_vars "$ip" "h"
  a=${h1}; b=${h2}
  if [ "$a" -eq 10 ]; then echo 8; return; fi
  if [ "$a" -eq 172 ] && [ "$b" -ge 16 ] && [ "$b" -le 31 ]; then echo 12; return; fi
  if [ "$a" -eq 192 ] && [ "$b" -eq 168 ]; then echo 24; return; fi
  echo 24
}

prefijo_a_mascara() {
  p="$1"; o1=0; o2=0; o3=0; o4=0
  for idx in 1 2 3 4; do
    if [ "$p" -ge 8 ]; then oct=255; p=$((p-8))
    elif [ "$p" -gt 0 ]; then oct=$((256 - (1 << (8 - p)))); p=0
    else oct=0; fi
    eval o$idx=$oct
  done
  echo "$o1.$o2.$o3.$o4"
}

direccion_red() {
  ip="$1"; mask="$2"
  ip_a_vars "$ip" "i"; ip_a_vars "$mask" "m"
  n1=$(( i1 & m1 )); n2=$(( i2 & m2 )); n3=$(( i3 & m3 )); n4=$(( i4 & m4 ))
  echo "$n1.$n2.$n3.$n4"
}

direccion_broadcast() {
  net="$1"; mask="$2"
  ip_a_vars "$net" "n"; ip_a_vars "$mask" "m"
  inv1=$((255 - m1)); inv2=$((255 - m2)); inv3=$((255 - m3)); inv4=$((255 - m4))
  b1=$(( n1 | inv1 )); b2=$(( n2 | inv2 )); b3=$(( n3 | inv3 )); b4=$(( n4 | inv4 ))
  echo "$b1.$b2.$b3.$b4"
}

misma_subred() {
  ip1="$1"; ip2="$2"; mask="$3"
  n1="$(direccion_red "$ip1" "$mask")"
  n2="$(direccion_red "$ip2" "$mask")"
  [ "$n1" = "$n2" ]
}

leer_requerido() {
  prompt="$1"
  while :; do
    printf "%s: " "$prompt" >&2; read -r v
    [ -n "${v:-}" ] && { echo "$v"; return; }
    echo "No puede ir vacio." >&2
  done
}

leer_ipv4_requerida() {
  prompt="$1"
  while :; do
    printf "%s: " "$prompt" >&2; read -r ip
    if es_ipv4_valida "${ip:-}"; then echo "$ip"; return; fi
    echo "IPv4 invalida." >&2
  done
}

leer_ipv4_opcional() {
  prompt="$1 (opcional)"
  while :; do
    printf "%s: " "$prompt" >&2; read -r ip
    [ -z "${ip:-}" ] && { echo ""; return; }
    if es_ipv4_valida "$ip"; then echo "$ip"; return; fi
    echo "IPv4 invalida." >&2
  done
}

elegir_interfaz() {
  asegurar_herramientas_ip || return 1
  echo "Interfaces disponibles:" >&2
  ifaces=$(ip -o link show | awk -F': ' '{print $2}' | sed 's/@.*//' | grep -v '^lo$')
  i=1
  for it in $ifaces; do
    printf "  %d) %s\n" "$i" "$it" >&2
    i=$((i+1))
  done
  while :; do
    printf "Elige el numero de la interfaz: " >&2; read -r n
    sel=$(echo "$ifaces" | awk -v n="$n" 'NR==n{print; exit}')
    [ -n "${sel:-}" ] && { echo "$sel"; return; }
    echo "Opcion invalida." >&2
  done
}

esta_instalado() { apk info -e "$KEA_PKG" >/dev/null 2>&1; }

opcion_1_verificar() {
  if esta_instalado; then echo "DHCPv4 ($KEA_PKG) esta INSTALADO."
  else echo " DHCPv4 ($KEA_PKG) NO esta instalado."; fi
  pausa
}

opcion_2_instalar() {
  apk add --no-cache "$KEA_PKG"
  rc-update add "$KEA_SVC" default >/dev/null 2>&1 || true
  rc-service "$KEA_SVC" start >/dev/null 2>&1 || true
  echo "Listo: DHCP instalado."; pausa
}

opcion_3_configurar() {
  echo "== Configurar ambito =="
  IFACE="$(elegir_interfaz)" || return
  SCOPE_NAME="$(leer_requerido "Nombre del ambito")"
  
  # AQUI ESTA LA MAGIA: Pides Rango Inicial y se vuelve la IP del server
  START_IP="$(leer_ipv4_requerida "Rango inicial (Sera la IP del Servidor)")"
  PREFIX="$(detectar_prefijo_por_ip "$START_IP")"
  MASK="$(prefijo_a_mascara "$PREFIX")"
  NET="$(direccion_red "$START_IP" "$MASK")"
  SUBNET_CIDR="$NET/$PREFIX"

  END_IP="$(leer_ipv4_requerida "Rango final")"
  POOL_START_IP="$(sumar_uno_ip "$START_IP")" # El pool empieza una IP despues

  GATEWAY="$(leer_ipv4_opcional "Gateway")"
  DNS1="$(leer_ipv4_opcional "DNS primario")"
  
  printf "Tiempo concesion (seg): " >&2; read -r LEASE_SEC

  # Configurar IP estatica automaticamente
  ip addr flush dev "$IFACE" scope global >/dev/null 2>&1 || true
  ip addr add "$START_IP/$PREFIX" dev "$IFACE"
  ip link set "$IFACE" up >/dev/null 2>&1 || true

  mkdir -p /etc/kea /var/lib/kea >/dev/null 2>&1
  
  OPTS=""
  SEP=""
  if [ -n "${GATEWAY:-}" ]; then OPTS="${OPTS}${SEP}{ \"name\": \"routers\", \"data\": \"${GATEWAY}\" }"; SEP=", "; fi
  if [ -n "${DNS1:-}" ]; then OPTS="${OPTS}${SEP}{ \"name\": \"domain-name-servers\", \"data\": \"${DNS1}\" }"; fi

  cat > "$KEA_CONF" <<INNER_EOF
{
  "Dhcp4": {
    "interfaces-config": { "interfaces": [ "$IFACE" ] },
    "lease-database": { "type": "memfile", "persist": true, "name": "$KEA_LEASES" },
    "valid-lifetime": $LEASE_SEC,
    "subnet4": [
      {
        "id": 1,
        "subnet": "$SUBNET_CIDR",
        "pools": [ { "pool": "$POOL_START_IP - $END_IP" } ],
        "option-data": [ $OPTS ]
      }
    ]
  }
}
INNER_EOF

  rc-service "$KEA_SVC" restart >/dev/null 2>&1 || true
  echo "Configuracion aplicada exitosamente."
  echo "Servidor IP estatica: $START_IP/$PREFIX"
  echo "Pool DHCP: $POOL_START_IP - $END_IP"
  pausa
}

gestionar_dhcp() {
  while :; do
    clear
    echo "--------------------------------------"
    echo "              Menu DHCP (KEA)         "
    echo "--------------------------------------"
    echo "1) Verificar si DHCP esta instalado"
    echo "2) Instalar DHCP "
    echo "3) Configurar ambito (Automatico)"
    echo "4) Volver al Menu Principal"
    echo "--------------------------------------"
    printf "Elige una opcion: "
    read -r opt
    case "${opt:-}" in
      1) opcion_1_verificar ;;
      2) opcion_2_instalar ;;
      3) opcion_3_configurar ;;
      4) return 0 ;;
    esac
  done
}

# ==========================================
# 3. GESTION DNS (BIND9)
# ==========================================
actualizar_named_conf() {
    cat << 'INNER_EOF' > "$DNS_CONF"
options { 
    directory "/var/bind"; 
    listen-on { any; }; 
    allow-query { any; }; 
    recursion yes; 
};
INNER_EOF
    for zona in "$ZONES_DIR"/db.*; do
        if [ -f "$zona" ]; then
            dom=$(basename "$zona" | sed 's/db\.//')
            echo "zone \"$dom\" { type master; file \"$zona\"; };" >> "$DNS_CONF"
        fi
    done
    rc-service named restart > /dev/null 2>&1
}

gestionar_dns() {
  mkdir -p "$ZONES_DIR"
  while :; do
    clear
    echo "======================================"
    echo "          SUBMENU DNS (BIND9)         "
    echo "======================================"
    echo "1) Instalar Servidor DNS"
    echo "2) Agregar Dominio (Zona Directa)"
    echo "3) Eliminar Dominio"
    echo "4) Listar Dominios Activos"
    echo "5) Volver al Menu Principal"
    echo "======================================"
    printf "Seleccione una opcion: " ; read -r opt
    case "$opt" in
      1)
        apk add --no-cache bind
        rc-update add named default >/dev/null 2>&1
        actualizar_named_conf
        echo "DNS Instalado." ; pausa ;;
      2)
        printf "Nombre del dominio (ej. abc.com): " ; read -r dominio
        printf "IP para este dominio: " ; read -r ip_dom
        cat << INNER_EOF > "$ZONES_DIR/db.$dominio"
\$TTL 604800
@ IN SOA ns1.$dominio. root.$dominio. ( 3 604800 86400 2419200 604800 )
@ IN NS ns1.$dominio.
@ IN A $ip_dom
ns1 IN A $ip_dom
www IN A $ip_dom
INNER_EOF
        actualizar_named_conf
        echo "Dominio $dominio creado." ; pausa ;;
      3)
        printf "Dominio a eliminar: " ; read -r dom_del
        rm -f "$ZONES_DIR/db.$dom_del"
        actualizar_named_conf
        echo "Dominio eliminado." ; pausa ;;
      4)
        echo "--- Dominios en el servidor ---"
        ls "$ZONES_DIR" | sed 's/db\.//'
        pausa ;;
      5) return 0 ;;
    esac
  done
}
 
