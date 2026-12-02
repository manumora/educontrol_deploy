#!/bin/bash

# Script de instalación del módulo Puppet educontrol_agent
# Autor: Manuel Mora Gordillo
# Fecha: 2025

set -e  # Detener el script si hay algún error

# Colores para mensajes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # Sin color

# Función para mostrar mensajes
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[OK]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[ADVERTENCIA]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# ========================================
# 1. VERIFICAR USUARIO ROOT
# ========================================
log_info "Verificando permisos de usuario..."
if [ "$EUID" -ne 0 ]; then 
    log_error "Este script debe ejecutarse como root"
    log_warning "Por favor, ejecuta: sudo $0"
    exit 1
fi
log_success "Usuario root verificado"

# ========================================
# 2. VERIFICAR DIRECTORIOS REQUERIDOS
# ========================================
log_info "Verificando directorios de Puppet..."
PUPPET_MODULES_DIR="/etc/puppetlabs/code/environments/production/modules"

if [ ! -d "$PUPPET_MODULES_DIR" ]; then
    log_error "No se encontró el directorio de módulos de Puppet"
    log_error "Ruta esperada: $PUPPET_MODULES_DIR"
    exit 1
fi
log_success "Directorio de módulos encontrado"

# ========================================
# 3. DESCARGAR ARCHIVO
# ========================================
log_info "Descargando archivo educontrol_agent.zip..."
DOWNLOAD_URL="https://github.com/manumora/educontrol_deploy/raw/refs/heads/main/agent/educontrol_agent.zip"
ZIP_FILE="/tmp/educontrol_agent.zip"

if ! curl -fsSL -o "$ZIP_FILE" "$DOWNLOAD_URL"; then
    log_error "Error al descargar el archivo"
    exit 1
fi

if [ ! -f "$ZIP_FILE" ]; then
    log_error "El archivo no se descargó correctamente"
    exit 1
fi

log_success "Archivo descargado correctamente en $ZIP_FILE"

# ========================================
# 4. VERIFICAR DISPONIBILIDAD DE UNZIP
# ========================================
log_info "Verificando disponibilidad de unzip..."
if ! command -v unzip &> /dev/null; then
    log_error "unzip no está instalado"
    log_info "Por favor, instala unzip primero:"
    log_info "  En Debian/Ubuntu: apt-get install unzip"
    exit 1
fi
log_success "unzip está disponible"

# ========================================
# 5. DESCOMPRIMIR ARCHIVO
# ========================================
log_info "Descomprimiendo archivo en $PUPPET_MODULES_DIR..."

# Respaldar agent_config.json si existe
CONFIG_FILE="$PUPPET_MODULES_DIR/educontrol_agent/files/agent_config.json"
BACKUP_CONFIG="/tmp/agent_config_backup.json"

if [ -f "$CONFIG_FILE" ]; then
    log_info "Se encontró configuración existente, respaldando..."
    cp "$CONFIG_FILE" "$BACKUP_CONFIG"
fi

rm -rf "$PUPPET_MODULES_DIR/educontrol_agent" || true

if ! unzip -o "$ZIP_FILE" -d "$PUPPET_MODULES_DIR"; then
    log_error "Error al descomprimir el archivo"
    exit 1
fi

# Restaurar agent_config.json si existía
if [ -f "$BACKUP_CONFIG" ]; then
    log_info "Restaurando configuración anterior..."
    cp "$BACKUP_CONFIG" "$CONFIG_FILE"
    rm -f "$BACKUP_CONFIG"
    log_success "Configuración anterior preservada"
fi

# Añadir parámetros nuevos que falten en agent_config.json (sin tocar los existentes)
if [ -f "$CONFIG_FILE" ]; then
    log_info "Comprobando parámetros de agent_config.json..."
    if ! command -v python3 &> /dev/null; then
        log_warning "python3 no está disponible: añade a mano \"show_assignment_on_login\": true en $CONFIG_FILE"
    elif RESULT=$(python3 - "$CONFIG_FILE" 2>/dev/null <<'EOF'
import json, sys
path = sys.argv[1]
with open(path, encoding='utf-8') as fh:
    config = json.load(fh)
if 'show_assignment_on_login' in config:
    print('present')
else:
    config['show_assignment_on_login'] = True
    with open(path, 'w', encoding='utf-8') as fh:
        json.dump(config, fh, indent=2, ensure_ascii=False)
        fh.write('\n')
    print('added')
EOF
    ); then
        if [ "$RESULT" = "added" ]; then
            log_success "Añadido \"show_assignment_on_login\": true a agent_config.json"
        else
            log_success "agent_config.json ya tiene \"show_assignment_on_login\""
        fi
    else
        log_warning "No se pudo leer $CONFIG_FILE (¿JSON no válido?): revisa el fichero y añade \"show_assignment_on_login\": true"
    fi
fi

log_success "Archivo descomprimido correctamente"

# ========================================
# 6. VERIFICAR INSTALACIÓN
# ========================================
log_info "Verificando la instalación del módulo..."
if [ ! -d "$PUPPET_MODULES_DIR/educontrol_agent" ]; then
    log_warning "El directorio educontrol_agent no se encontró después de la descompresión"
    log_info "Contenido del directorio de módulos:"
    ls -la "$PUPPET_MODULES_DIR/" | tail -10
else
    log_success "Módulo educontrol_agent instalado correctamente"
fi

# ========================================
# 7. LIMPIAR ARCHIVO DESCARGADO
# ========================================
log_info "Limpiando archivos temporales..."
rm -f "$ZIP_FILE"
log_success "Archivos temporales eliminados"

# ========================================
# 8. MOSTRAR INFORMACIÓN AL USUARIO
# ========================================
echo ""
echo "=========================================="
echo "INSTALACIÓN COMPLETADA"
echo "=========================================="
echo ""
log_success "El módulo educontrol_agent ha sido instalado correctamente"
echo ""
echo "PRÓXIMOS PASOS:"
echo "==============="
echo ""
echo "1. Añade la siguiente línea a la configuración de tus nodos:"
echo -e "   ${YELLOW}include educontrol_agent${NC}"
echo ""
echo "2. Reinicia el servidor Puppet para que cargue el nuevo módulo:"
echo -e "   ${YELLOW}systemctl restart puppetserver${NC}"
echo ""
echo "3. Aplica los cambios en el cliente Puppet:"
echo -e "   ${YELLOW}puppet agent -t${NC}"
echo ""
echo "4. Verifica los logs si hay algún problema:"
echo -e "   ${YELLOW}puppet agent -t --debug${NC}"
echo ""
echo "=========================================="
echo ""
log_success "Script de instalación finalizado"
