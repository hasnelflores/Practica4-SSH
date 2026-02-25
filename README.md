# Práctica 4: Acceso Remoto SSH y Refactorización 

Este repositorio contiene los scripts de automatización para la configuración de servicios de red (DHCP y DNS) y la implementación de acceso remoto seguro mediante OpenSSH en entornos Linux (Alpine) y Windows Server. 

El objetivo principal de esta práctica es demostrar la capacidad de **refactorizar código lineal** hacia una arquitectura modular, así como asegurar la administración total de los servidores sin necesidad de interacción física o consola directa.

##  Objetivos del Proyecto y Entregables
1. **Implementación de SSH:** Instalación, configuración y arranque automático de OpenSSH Server en Alpine Linux (modificando `sshd_config` para permitir acceso root) y Windows Server (habilitando la característica y abriendo el puerto 22 en el Firewall de Windows).
2. **Refactorización de Código:** Migración de los scripts monolíticos desarrollados en las Prácticas 1, 2 y 3 hacia una arquitectura basada en funciones reutilizables.
3. **Control de Versiones:** Uso de Git para mantener un historial de cambios estructurado que demuestre el proceso de reingeniería de software (Commits: Init, Feat, Refactor y Fix).

##  Requisitos Previos del Entorno
* **Servidor Linux:** Alpine Linux con IP estática preconfigurada.
* **Servidor Windows:** Windows Server (con privilegios de Administrador) y PowerShell habilitado para la ejecución de scripts.
* **Cliente:** Máquina Windows/Linux en la misma red local con un cliente SSH instalado (Terminal nativa, PuTTY o MobaXterm).

##  Arquitectura de Archivos (Mapa del Repositorio)

La lógica del sistema fue reestructurada para separar el punto de entrada principal de las herramientas de configuración, cumpliendo con el estándar de modularización:

##  Instrucciones de Ejecución

**Para el entorno Linux (Alpine):**
1. Moverse a la carpeta donde están los scripts.
2. Otorgar permisos de ejecución al script principal: `chmod +x main.sh`
3. Ejecutar el script como superusuario (root): `./main.sh`

**Para el entorno Windows Server:**
1. Abrir la consola de PowerShell como Administrador.
2. Permitir la ejecución de scripts temporalmente (por si las políticas de Windows lo bloquean): `Set-ExecutionPolicy Bypass -Scope Process -Force`
3. Ejecutar el script principal: `.\main.ps1`

```text
📁 Tarea4Sis.Admin
 ┣ 📜 main.sh              (Script principal con menú interactivo - Entorno Linux)
 ┣ 📜 funciones_alpine.sh  (Biblioteca de funciones Bash - Instala y configura SSH, Kea DHCP, BIND9)
 ┣ 📜 main.ps1             (Script de ejecución principal - Entorno Windows)
 ┗ 📜 funciones.ps1        (Biblioteca de funciones PowerShell - Roles de Windows, OpenSSH y Firewall)


