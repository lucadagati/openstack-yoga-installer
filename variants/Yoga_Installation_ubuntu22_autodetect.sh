#!/bin/bash

# Script di Installazione OpenStack Yoga su Ubuntu 22.04
# Esegui questo script come utente root o con sudo

# **ATTENZIONE:**
# Questo script distruggerà il database esistente e rimuoverà le installazioni precedenti di OpenStack.
# Assicurati di avere un backup dei dati se necessario.

# **Configurazione**

    echo "Rilevamento automatico delle impostazioni di rete..."

    # Rileva l'interfaccia primaria connessa (non lo, non docker, ecc.)
    provider_interface_name=$(ip route | grep default | awk '{print $5}' | head -n 1)
    if [[ -z "$provider_interface_name" ]]; then
        echo "Errore: Impossibile rilevare l'interfaccia di rete principale."
        exit 1
    fi
    echo "Interfaccia rilevata: $provider_interface_name"

    # Rileva l'indirizzo IP del controller
    controller_ip=$(ip -4 addr show $provider_interface_name | grep -oP '(?<=inet\s)\d+(\.\d+){3}')
    if [[ -z "$controller_ip" ]]; then
        echo "Errore: Impossibile rilevare l'indirizzo IP del controller sull'interfaccia $provider_interface_name."
        exit 1
    fi
    echo "Indirizzo IP rilevato: $controller_ip"

# Nome dell'host
hostname="controller"

# Funzione per generare password sicure
function generate_password() {
    tr -dc A-Za-z0-9 </dev/urandom | head -c 16
}

# Impostazione delle password
maria_db_root_password=$(generate_password)
keystone_db_password=$(generate_password)
glance_db_password=$(generate_password)
placement_db_password=$(generate_password)
nova_db_password=$(generate_password)
neutron_db_password=$(generate_password)
cinder_db_password=$(generate_password)
zun_db_password=$(generate_password)
magnum_db_password=$(generate_password)
iotronic_db_password=$(generate_password)
rabbitmq_password=$(generate_password)
keystone_admin_password="REDACTED"
glance_service_password=$(generate_password)
placement_service_password=$(generate_password)
nova_service_password=$(generate_password)
neutron_service_password=$(generate_password)
cinder_service_password=$(generate_password)
zun_service_password=$(generate_password)
magnum_service_password=$(generate_password)
iotronic_service_password=$(generate_password)
magnum_domain_admin_password=$(generate_password)
metadata_secret=$(generate_password)

# Salvataggio delle password in un file per riferimento futuro
output_file="./passwords-openstack.env"
cat <<EOF > $output_file
MARIA_DB_ROOT_PASSWORD=$maria_db_root_password
KEYSTONE_DB_PASSWORD=$keystone_db_password
GLANCE_DB_PASSWORD=$glance_db_password
PLACEMENT_DB_PASSWORD=$placement_db_password
NOVA_DB_PASSWORD=$nova_db_password
NEUTRON_DB_PASSWORD=$neutron_db_password
CINDER_DB_PASSWORD=$cinder_db_password
ZUN_DB_PASSWORD=$zun_db_password
MAGNUM_DB_PASSWORD=$magnum_db_password
IOTRONIC_DB_PASSWORD=$iotronic_db_password
RABBITMQ_PASSWORD=$rabbitmq_password
KEYSTONE_ADMIN_PASSWORD="REDACTED"
GLANCE_SERVICE_PASSWORD=$glance_service_password
PLACEMENT_SERVICE_PASSWORD=$placement_service_password
NOVA_SERVICE_PASSWORD=$nova_service_password
NEUTRON_SERVICE_PASSWORD=$neutron_service_password
CINDER_SERVICE_PASSWORD=$cinder_service_password
ZUN_SERVICE_PASSWORD=$zun_service_password
MAGNUM_SERVICE_PASSWORD=$magnum_service_password
IOTRONIC_SERVICE_PASSWORD=$iotronic_service_password
MAGNUM_DOMAIN_ADMIN_PASSWORD=$magnum_domain_admin_password
METADATA_SECRET=$metadata_secret
EOF

echo "Password salvate nel file: $output_file"

# Funzione per rimuovere completamente OpenStack
function remove_all() {
    echo "Rimozione di tutte le componenti OpenStack..."
#    apt purge -y keystone glance placement-api nova-api nova-conductor nova-novncproxy nova-scheduler nova-compute neutron-server neutron-plugin-ml2 neutron-openvswitch-agent neutron-dhcp-agent neutron-metadata-agent neutron-l3-agent openstack-dashboard cinder-api cinder-scheduler cinder-volume lvm2 thin-provisioning-tools magnum-api magnum-conductor zun-api zun-wsproxy rabbitmq-server memcached python3-memcache apache2
    apt purge -y mariadb-server python3-pymysql 
    apt autoremove --purge -y
    apt clean

    rm -rf /var/lib/mysql/*
    rm -rf /etc/mysql/
#    rm -rf /etc/keystone/
#    rm -rf /etc/glance/
#    rm -rf /etc/placement/
#    rm -rf /etc/nova/
#    rm -rf /etc/neutron/
#    rm -rf /etc/cinder/
#    rm -rf /etc/magnum/
#    rm -rf /etc/zun/
#    rm -rf /etc/iotronic/
#    rm -rf /etc/openstack-dashboard/
#    rm -rf /var/lib/keystone/
#    rm -rf /var/lib/glance/
#    rm -rf /var/lib/nova/
#    rm -rf /var/lib/neutron/
#    rm -rf /var/lib/cinder/
#    rm -rf /var/lib/magnum/
#    rm -rf /var/lib/zun/
#    rm -rf /var/lib/iotronic/
#    rm -rf /var/log/mysql/
#    rm -rf /var/log/keystone/
#    rm -rf /var/log/glance/
#    rm -rf /var/log/nova/
#    rm -rf /var/log/neutron/
#    rm -rf /var/log/cinder/
#    rm -rf /var/log/magnum/
#    rm -rf /var/log/zun/
#    rm -rf /var/log/iotronic/
}

# Funzione per impostare il nome dell'host e aggiornare /etc/hosts
function setup_hostname() {
    echo "Impostazione del nome dell'host..."
    hostnamectl set-hostname $hostname

    echo "Aggiornamento del file /etc/hosts..."
    cat <<EOF >/etc/hosts
127.0.0.1       localhost
$controller_ip  $hostname
EOF
}

# Funzione per installare i pacchetti di base e aggiornare i repository
function install_base_packages() {
    echo "Installazione dei pacchetti base e aggiornamento dei repository..."

    apt update
    apt -y upgrade

    apt -y install software-properties-common

    add-apt-repository -y cloud-archive:yoga

    apt update && apt -y upgrade

    apt -y install python3-openstackclient

    apt -y install chrony crudini
}

# Funzione per configurare NTP con Chrony
function configure_chrony() {
    echo "Configurazione di NTP con Chrony..."

    cat <<EOF >/etc/chrony/chrony.conf
server ntp.ubuntu.com iburst

allow $controller_ip/24

local stratum 10

log measurements statistics tracking
logdir /var/log/chrony
EOF

    systemctl restart chrony
}

# Funzione per installare e configurare MariaDB
function install_configure_mariadb() {
    echo "Installazione e configurazione di MariaDB..."

    # Installazione del server MariaDB e del driver Python
    apt -y install mariadb-server python3-pymysql

    # Configurazione di MariaDB
    echo "Configurazione di MariaDB..."
    cat <<EOF >/etc/mysql/mariadb.conf.d/99-openstack.cnf
[mysqld]
bind-address = 0.0.0.0  # Permette connessioni da qualsiasi IP
default-storage-engine = innodb
innodb_file_per_table = on
max_connections = 4096
collation-server = utf8mb4_general_ci
character-set-server = utf8mb4
EOF

    # Riavvio del servizio MariaDB per applicare le modifiche
    systemctl restart mariadb

    # Impostazione della password root di MariaDB
    echo "Impostazione della password di root..."
    mysql -u root <<EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$maria_db_root_password';
FLUSH PRIVILEGES;
EOF

    # Rimozione dell'utente anonimo e del database di test per migliorare la sicurezza
    echo "Rimozione degli utenti anonimi e database di test..."
    mysql -u root -p"$maria_db_root_password" <<EOF
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
EOF

    # Creazione dei database richiesti da OpenStack
    echo "Creazione dei database e configurazione degli utenti..."
    mysql -u root -p"$maria_db_root_password" <<EOF
-- Creazione dei database
CREATE DATABASE IF NOT EXISTS keystone;
CREATE DATABASE IF NOT EXISTS glance;
CREATE DATABASE IF NOT EXISTS placement;
CREATE DATABASE IF NOT EXISTS nova_api;
CREATE DATABASE IF NOT EXISTS nova;
CREATE DATABASE IF NOT EXISTS nova_cell0;
CREATE DATABASE IF NOT EXISTS neutron;
CREATE DATABASE IF NOT EXISTS cinder;
CREATE DATABASE IF NOT EXISTS zun;
CREATE DATABASE IF NOT EXISTS magnum;
CREATE DATABASE IF NOT EXISTS iotronic;

-- Creazione degli utenti e assegnazione dei permessi
GRANT ALL PRIVILEGES ON keystone.* TO 'keystone'@'%' IDENTIFIED BY '$keystone_db_password';
GRANT ALL PRIVILEGES ON keystone.* TO 'keystone'@'localhost' IDENTIFIED BY '$keystone_db_password';

GRANT ALL PRIVILEGES ON glance.* TO 'glance'@'%' IDENTIFIED BY '$glance_db_password';
GRANT ALL PRIVILEGES ON glance.* TO 'glance'@'localhost' IDENTIFIED BY '$glance_db_password';

GRANT ALL PRIVILEGES ON placement.* TO 'placement'@'%' IDENTIFIED BY '$placement_db_password';
GRANT ALL PRIVILEGES ON placement.* TO 'placement'@'localhost' IDENTIFIED BY '$placement_db_password';

GRANT ALL PRIVILEGES ON nova_api.* TO 'nova'@'%' IDENTIFIED BY '$nova_db_password';
GRANT ALL PRIVILEGES ON nova_api.* TO 'nova'@'localhost' IDENTIFIED BY '$nova_db_password';

GRANT ALL PRIVILEGES ON nova.* TO 'nova'@'%' IDENTIFIED BY '$nova_db_password';
GRANT ALL PRIVILEGES ON nova.* TO 'nova'@'localhost' IDENTIFIED BY '$nova_db_password';

GRANT ALL PRIVILEGES ON nova_cell0.* TO 'nova'@'%' IDENTIFIED BY '$nova_db_password';
GRANT ALL PRIVILEGES ON nova_cell0.* TO 'nova'@'localhost' IDENTIFIED BY '$nova_db_password';

GRANT ALL PRIVILEGES ON neutron.* TO 'neutron'@'%' IDENTIFIED BY '$neutron_db_password';
GRANT ALL PRIVILEGES ON neutron.* TO 'neutron'@'localhost' IDENTIFIED BY '$neutron_db_password';

GRANT ALL PRIVILEGES ON cinder.* TO 'cinder'@'%' IDENTIFIED BY '$cinder_db_password';
GRANT ALL PRIVILEGES ON cinder.* TO 'cinder'@'localhost' IDENTIFIED BY '$cinder_db_password';

GRANT ALL PRIVILEGES ON zun.* TO 'zun'@'%' IDENTIFIED BY '$zun_db_password';
GRANT ALL PRIVILEGES ON zun.* TO 'zun'@'localhost' IDENTIFIED BY '$zun_db_password';

GRANT ALL PRIVILEGES ON magnum.* TO 'magnum'@'%' IDENTIFIED BY '$magnum_db_password';
GRANT ALL PRIVILEGES ON magnum.* TO 'magnum'@'localhost' IDENTIFIED BY '$magnum_db_password';

GRANT ALL PRIVILEGES ON iotronic.* TO 'iotronic'@'%' IDENTIFIED BY '$iotronic_db_password';
GRANT ALL PRIVILEGES ON iotronic.* TO 'iotronic'@'localhost' IDENTIFIED BY '$iotronic_db_password';

-- Applicazione delle modifiche
FLUSH PRIVILEGES;
EOF

    echo "Installazione e configurazione di MariaDB completate."
}


# Funzione per installare e configurare RabbitMQ
function install_configure_rabbitmq() {
    echo "Installazione e configurazione di RabbitMQ..."

    # Installazione del server RabbitMQ
    apt update && apt -y install rabbitmq-server

    # Assicurati che il servizio RabbitMQ sia in esecuzione
    systemctl enable rabbitmq-server
    systemctl start rabbitmq-server

    # Rimuove gli utenti esistenti ad eccezione di 'guest'
    echo "Rimozione dei vecchi utenti RabbitMQ..."
    for user in $(rabbitmqctl list_users | awk '{print $1}' | tail -n +2); do
        if [[ "$user" != "guest" ]]; then
            echo "Rimuovo l'utente: $user"
            rabbitmqctl delete_user "$user"
        fi
    done

    # Creazione dell'utente openstack
    echo "Creazione dell'utente RabbitMQ per OpenStack..."
    rabbitmqctl add_user openstack "$rabbitmq_password"

    # Impostazione dei permessi per l'utente openstack
    rabbitmqctl set_permissions openstack ".*" ".*" ".*"

    # Conferma dell'utente e dei permessi
    echo "Verifica degli utenti RabbitMQ:"
    rabbitmqctl list_users

    echo "Installazione e configurazione di RabbitMQ completate."
}


# Funzione per installare e configurare Memcached
function install_configure_memcached() {
    echo "Installazione e configurazione di Memcached..."

    # Installazione del pacchetto Memcached e del driver Python
    apt -y install memcached python3-memcache

    # Configurazione di Memcached per ascoltare solo sugli indirizzi autorizzati
    echo "Configurazione di Memcached per ascoltare su $controller_ip..."
    sed -i "s/^-l 127.0.0.1/-l $controller_ip/" /etc/memcached.conf

    # Opzionalmente, puoi configurare altre impostazioni nel file di configurazione:
    # - Limita il massimo utilizzo di memoria (default: 64MB)
    # - Abilita il logging dettagliato
    sed -i "/^-m /c\-m 256" /etc/memcached.conf  # Imposta memoria a 256 MB
    sed -i "/^-vv/d" /etc/memcached.conf  # Abilita il verbose logging, se necessario
    echo "-vv" >> /etc/memcached.conf  # Log dettagliati (opzionale)

    # Riavvia il servizio per applicare le modifiche
    echo "Riavvio di Memcached..."
    systemctl restart memcached
    systemctl enable memcached

    # Verifica dello stato di Memcached
    echo "Verifica dello stato di Memcached:"
    systemctl status memcached | grep "Active"
}

# Funzione per installare e configurare Keystone
function install_configure_keystone() {
    echo "Installazione e configurazione di Keystone..."

    apt -y install keystone apache2 libapache2-mod-wsgi-py3

    # Abilita il modulo WSGI di Apache
    a2enmod wsgi

    # Configurazione del file /etc/keystone/keystone.conf
    crudini --set /etc/keystone/keystone.conf database connection mysql+pymysql://keystone:$keystone_db_password@$controller_ip/keystone
    crudini --set /etc/keystone/keystone.conf token provider fernet

    # Sincronizzazione del database
    su -s /bin/sh -c "keystone-manage db_sync" keystone

    # Inizializzazione delle chiavi
    keystone-manage fernet_setup --keystone-user keystone --keystone-group keystone
    keystone-manage credential_setup --keystone-user keystone --keystone-group keystone

    # Bootstrap del servizio
    keystone-manage bootstrap --bootstrap-password $keystone_admin_password \
      --bootstrap-admin-url http://$controller_ip:5000/v3/ \
      --bootstrap-internal-url http://$controller_ip:5000/v3/ \
      --bootstrap-public-url http://$controller_ip:5000/v3/ \
      --bootstrap-region-id RegionOne

    # Configurazione di Apache HTTP Server
    echo "ServerName $controller_ip" >> /etc/apache2/apache2.conf

    # Riavvio di Apache per applicare le modifiche
    systemctl restart apache2

    # Creazione del file admin-openrc
    cat <<EOF >/root/admin-openrc
export OS_PROJECT_DOMAIN_NAME=Default
export OS_USER_DOMAIN_NAME=Default
export OS_PROJECT_NAME=admin
export OS_USERNAME=admin
export OS_PASSWORD=$keystone_admin_password
export OS_AUTH_URL=http://$controller_ip:5000/v3
export OS_IDENTITY_API_VERSION=3
export OS_IMAGE_API_VERSION=2
EOF

    source /root/admin-openrc

    # Creazione del progetto di servizio
    openstack project create --domain default --description "Service Project" service

    # Creazione del progetto demo
    demo_user_password=$(generate_password)
    openstack project create --domain default --description "Demo Project" demo
    openstack user create --domain default --password $demo_user_password demo

    # Creazione del ruolo user
    openstack role create user

    # Aggiunta del ruolo user all'utente demo
    openstack role add --project demo --user demo user

    # Zun Service User and Endpoints
    openstack user create --domain default --password $zun_service_password zun
    openstack role add --project service --user zun admin

    openstack service create --name zun --description "Container Service" container

    openstack endpoint create --region RegionOne container public http://$controller_ip:9517/v1
    openstack endpoint create --region RegionOne container internal http://$controller_ip:9517/v1
    openstack endpoint create --region RegionOne container admin http://$controller_ip:9517/v1

    # Magnum Service User and Endpoints
    openstack user create --domain default --password $magnum_service_password magnum
    openstack role add --project service --user magnum admin

    openstack service create --name magnum --description "Container Infrastructure Management Service" container-infra

    openstack endpoint create --region RegionOne container-infra public http://$controller_ip:9511/v1
    openstack endpoint create --region RegionOne container-infra internal http://$controller_ip:9511/v1
    openstack endpoint create --region RegionOne container-infra admin http://$controller_ip:9511/v1

    # Magnum domain for trusts
    openstack domain create --description "Owns users and projects created by magnum" magnum
    openstack user create --domain magnum --password $magnum_domain_admin_password magnum_domain_admin
    openstack role add --domain magnum --user-domain magnum --user magnum_domain_admin admin

    # Iotronic Service User and Endpoints
    openstack user create --domain default --password $iotronic_service_password iotronic
    openstack role add --project service --user iotronic admin

    openstack service create --name iotronic --description "OpenStack Iotronic Service" iot

    openstack endpoint create --region RegionOne iot public http://$controller_ip:8812
    openstack endpoint create --region RegionOne iot internal http://$controller_ip:8812
    openstack endpoint create --region RegionOne iot admin http://$controller_ip:8812

    # Iotronic roles
    openstack role create admin_iot_project
    openstack role create manager_iot_project
    openstack role create user_iot
    openstack role add --project service --user iotronic admin_iot_project
}

function install_configure_glance() {
    echo "Installazione e configurazione di Glance..."

    # Installazione di Glance
    apt -y install glance crudini || { echo "Errore nell'installazione di Glance"; exit 1; }

    # Configurazione del file /etc/glance/glance-api.conf
    crudini --set /etc/glance/glance-api.conf database connection mysql+pymysql://glance:$glance_db_password@$controller_ip/glance
    crudini --set /etc/glance/glance-api.conf keystone_authtoken www_authenticate_uri http://$controller_ip:5000
    crudini --set /etc/glance/glance-api.conf keystone_authtoken auth_url http://$controller_ip:5000
    crudini --set /etc/glance/glance-api.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/glance/glance-api.conf keystone_authtoken auth_type password
    crudini --set /etc/glance/glance-api.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/glance/glance-api.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/glance/glance-api.conf keystone_authtoken project_name service
    crudini --set /etc/glance/glance-api.conf keystone_authtoken username glance
    crudini --set /etc/glance/glance-api.conf keystone_authtoken password $glance_service_password
    crudini --set /etc/glance/glance-api.conf paste_deploy flavor keystone
    crudini --set /etc/glance/glance-api.conf glance_store stores file,http
    crudini --set /etc/glance/glance-api.conf glance_store default_store file
    crudini --set /etc/glance/glance-api.conf glance_store filesystem_store_datadir /var/lib/glance/images/

    # Creazione dell'utente glance
    openstack user create --domain default --password $glance_service_password glance || echo "Utente glance già esistente."
    openstack role add --project service --user glance admin

    # Creazione del servizio glance
    openstack service create --name glance --description "OpenStack Image" image || echo "Servizio glance già esistente."

    # Creazione degli endpoint
    openstack endpoint create --region RegionOne image public http://$controller_ip:9292 || echo "Endpoint public già esistente."
    openstack endpoint create --region RegionOne image internal http://$controller_ip:9292 || echo "Endpoint internal già esistente."
    openstack endpoint create --region RegionOne image admin http://$controller_ip:9292 || echo "Endpoint admin già esistente."

    # Sincronizzazione del database
    su -s /bin/sh -c "glance-manage db_sync" glance || { echo "Errore durante la sincronizzazione del database"; exit 1; }

    # Riavvio del servizio
    systemctl restart glance-api

    # Scaricamento e caricamento dell'immagine di prova
    wget -q -O /tmp/cirros-0.5.2-x86_64-disk.img https://download.cirros-cloud.net/0.5.2/cirros-0.5.2-x86_64-disk.img || { echo "Errore nel download dell'immagine CirrOS"; exit 1; }
    openstack image create "cirros" --file /tmp/cirros-0.5.2-x86_64-disk.img --disk-format qcow2 --container-format bare --public || { echo "Errore nel caricamento dell'immagine"; exit 1; }
    rm -f /tmp/cirros-0.5.2-x86_64-disk.img

    openstack image list
    echo "Installazione e configurazione di Glance completata con successo."
}


function install_configure_placement() {
    echo "Installazione e configurazione di Placement..."

    # Installazione del pacchetto Placement API
    apt -y install placement-api crudini || { echo "Errore durante l'installazione di Placement API"; exit 1; }

    # Abilitazione del modulo WSGI
    if ! apache2ctl -M | grep -q wsgi; then
        a2enmod wsgi
    fi

    # Configurazione del file /etc/placement/placement.conf
    crudini --set /etc/placement/placement.conf placement_database connection mysql+pymysql://placement:$placement_db_password@$controller_ip/placement
    crudini --set /etc/placement/placement.conf api auth_strategy keystone
    crudini --set /etc/placement/placement.conf keystone_authtoken www_authenticate_uri http://$controller_ip:5000
    crudini --set /etc/placement/placement.conf keystone_authtoken auth_url http://$controller_ip:5000
    crudini --set /etc/placement/placement.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/placement/placement.conf keystone_authtoken auth_type password
    crudini --set /etc/placement/placement.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/placement/placement.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/placement/placement.conf keystone_authtoken project_name service
    crudini --set /etc/placement/placement.conf keystone_authtoken username placement
    crudini --set /etc/placement/placement.conf keystone_authtoken password $placement_service_password

    # Creazione dell'utente Placement
    openstack user show placement &>/dev/null || openstack user create --domain default --password $placement_service_password placement
    openstack role add --project service --user placement admin || echo "Ruolo admin già assegnato all'utente placement."

    # Creazione del servizio Placement
    openstack service show placement &>/dev/null || openstack service create --name placement --description "OpenStack Placement" placement

    # Creazione degli endpoint Placement
    openstack endpoint list | grep -q http://$controller_ip:8778 || {
        openstack endpoint create --region RegionOne placement public http://$controller_ip:8778
        openstack endpoint create --region RegionOne placement internal http://$controller_ip:8778
        openstack endpoint create --region RegionOne placement admin http://$controller_ip:8778
    }

    # Sincronizzazione del database Placement
    su -s /bin/sh -c "placement-manage db sync" placement || { echo "Errore durante la sincronizzazione del database Placement"; exit 1; }

    # Riavvio del servizio Apache2
    systemctl restart apache2 || { echo "Errore durante il riavvio di Apache2"; exit 1; }

    echo "Installazione e configurazione di Placement completata con successo."
}


function install_configure_nova() {
    echo "Installazione e configurazione di Nova..."

    # Installazione dei pacchetti
    apt -y install nova-api nova-conductor nova-novncproxy nova-scheduler || { echo "Errore durante l'installazione dei pacchetti Nova"; exit 1; }

    # Creazione dell'utente Nova
    openstack user show nova &>/dev/null || openstack user create --domain default --password $nova_service_password nova
    openstack role add --project service --user nova admin || echo "Ruolo admin già assegnato all'utente nova."

    # Creazione del servizio compute
    openstack service show compute &>/dev/null || openstack service create --name nova --description "OpenStack Compute" compute

    # Creazione degli endpoint
    openstack endpoint list | grep -q http://$controller_ip:8774/v2.1 || {
        openstack endpoint create --region RegionOne compute public http://$controller_ip:8774/v2.1
        openstack endpoint create --region RegionOne compute internal http://$controller_ip:8774/v2.1
        openstack endpoint create --region RegionOne compute admin http://$controller_ip:8774/v2.1
    }

    # Configurazione del file /etc/nova/nova.conf
    crudini --set /etc/nova/nova.conf DEFAULT enabled_apis osapi_compute,metadata
    crudini --set /etc/nova/nova.conf DEFAULT transport_url rabbit://openstack:$rabbitmq_password@$controller_ip
    crudini --set /etc/nova/nova.conf DEFAULT my_ip $controller_ip
    crudini --set /etc/nova/nova.conf DEFAULT use_neutron True
    crudini --set /etc/nova/nova.conf DEFAULT firewall_driver nova.virt.firewall.NoopFirewallDriver

    crudini --set /etc/nova/nova.conf api auth_strategy keystone

    crudini --set /etc/nova/nova.conf keystone_authtoken www_authenticate_uri http://$controller_ip:5000/
    crudini --set /etc/nova/nova.conf keystone_authtoken auth_url http://$controller_ip:5000/
    crudini --set /etc/nova/nova.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/nova/nova.conf keystone_authtoken auth_type password
    crudini --set /etc/nova/nova.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/nova/nova.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/nova/nova.conf keystone_authtoken project_name service
    crudini --set /etc/nova/nova.conf keystone_authtoken username nova
    crudini --set /etc/nova/nova.conf keystone_authtoken password $nova_service_password

    crudini --set /etc/nova/nova.conf database connection mysql+pymysql://nova:$nova_db_password@$controller_ip/nova
    crudini --set /etc/nova/nova.conf api_database connection mysql+pymysql://nova:$nova_db_password@$controller_ip/nova_api

    crudini --set /etc/nova/nova.conf vnc enabled true
    crudini --set /etc/nova/nova.conf vnc server_listen 0.0.0.0
    crudini --set /etc/nova/nova.conf vnc server_proxyclient_address \$my_ip
    crudini --set /etc/nova/nova.conf vnc novncproxy_base_url http://$controller_ip:6080/vnc_auto.html

    crudini --set /etc/nova/nova.conf glance api_servers http://$controller_ip:9292

    crudini --set /etc/nova/nova.conf oslo_concurrency lock_path /var/lib/nova/tmp

    crudini --set /etc/nova/nova.conf placement region_name RegionOne
    crudini --set /etc/nova/nova.conf placement project_domain_name Default
    crudini --set /etc/nova/nova.conf placement project_name service
    crudini --set /etc/nova/nova.conf placement auth_type password
    crudini --set /etc/nova/nova.conf placement user_domain_name Default
    crudini --set /etc/nova/nova.conf placement auth_url http://$controller_ip:5000/v3
    crudini --set /etc/nova/nova.conf placement username placement
    crudini --set /etc/nova/nova.conf placement password $placement_service_password

    crudini --set /etc/nova/nova.conf scheduler discover_hosts_in_cells_interval 300

    # Sincronizzazione dei database
    su -s /bin/sh -c "nova-manage api_db sync" nova || { echo "Errore durante la sincronizzazione del database api_db"; exit 1; }
    su -s /bin/sh -c "nova-manage cell_v2 map_cell0" nova || { echo "Errore durante la mappatura di cell0"; exit 1; }
    su -s /bin/sh -c "nova-manage db sync" nova || { echo "Errore durante la sincronizzazione del database Nova"; exit 1; }
    su -s /bin/sh -c "nova-manage cell_v2 create_cell --name cell1 --verbose" nova || { echo "Errore durante la creazione di cell1"; exit 1; }

    # Riavvio dei servizi
    systemctl restart nova-api nova-scheduler nova-conductor nova-novncproxy || { echo "Errore durante il riavvio dei servizi Nova"; exit 1; }

    # Scoperta degli host compute
    su -s /bin/sh -c "nova-manage cell_v2 discover_hosts --verbose" nova || { echo "Errore durante la scoperta degli host"; exit 1; }

    echo "Installazione e configurazione di Nova completata con successo. Adesso fermo i servizi"

    systemctl stop nova-api nova-scheduler nova-conductor nova-novncproxy

}

function install_configure_neutron() {
    echo "Installazione e configurazione di Neutron..."

    # Installazione dei pacchetti necessari
    apt -y install neutron-server neutron-plugin-ml2 neutron-openvswitch-agent neutron-dhcp-agent neutron-metadata-agent || { echo "Errore durante l'installazione dei pacchetti Neutron"; exit 1; }

    # Creazione dell'utente neutron
    openstack user show neutron &>/dev/null || openstack user create --domain default --password $neutron_service_password neutron
    openstack role add --project service --user neutron admin || echo "Ruolo admin già assegnato all'utente neutron."

    # Creazione del servizio network
    openstack service show network &>/dev/null || openstack service create --name neutron --description "OpenStack Networking" network

    # Creazione degli endpoint
    openstack endpoint list | grep -q "http://$controller_ip:9696" || {
        openstack endpoint create --region RegionOne network public http://$controller_ip:9696
        openstack endpoint create --region RegionOne network internal http://$controller_ip:9696
        openstack endpoint create --region RegionOne network admin http://$controller_ip:9696
    }

    # Configurazione di neutron.conf
    crudini --set /etc/neutron/neutron.conf database connection mysql+pymysql://neutron:$neutron_db_password@$controller_ip/neutron
    crudini --set /etc/neutron/neutron.conf DEFAULT core_plugin ml2
    crudini --set /etc/neutron/neutron.conf DEFAULT service_plugins router
    crudini --set /etc/neutron/neutron.conf DEFAULT allow_overlapping_ips true
    crudini --set /etc/neutron/neutron.conf DEFAULT transport_url rabbit://openstack:$rabbitmq_password@$controller_ip
    crudini --set /etc/neutron/neutron.conf DEFAULT auth_strategy keystone
    crudini --set /etc/neutron/neutron.conf DEFAULT notify_nova_on_port_status_changes true
    crudini --set /etc/neutron/neutron.conf DEFAULT notify_nova_on_port_data_changes true

    # Keystone
    crudini --set /etc/neutron/neutron.conf keystone_authtoken www_authenticate_uri http://$controller_ip:5000
    crudini --set /etc/neutron/neutron.conf keystone_authtoken auth_url http://$controller_ip:5000
    crudini --set /etc/neutron/neutron.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/neutron/neutron.conf keystone_authtoken auth_type password
    crudini --set /etc/neutron/neutron.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/neutron/neutron.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/neutron/neutron.conf keystone_authtoken project_name service
    crudini --set /etc/neutron/neutron.conf keystone_authtoken username neutron
    crudini --set /etc/neutron/neutron.conf keystone_authtoken password $neutron_service_password
    crudini --set /etc/neutron/neutron.conf oslo_concurrency lock_path /var/lib/neutron/tmp

    # Configurazione ml2_conf.ini
    crudini --set /etc/neutron/plugins/ml2/ml2_conf.ini ml2 type_drivers flat,vlan,vxlan
    crudini --set /etc/neutron/plugins/ml2/ml2_conf.ini ml2 tenant_network_types vxlan
    crudini --set /etc/neutron/plugins/ml2/ml2_conf.ini ml2 mechanism_drivers openvswitch
    crudini --set /etc/neutron/plugins/ml2/ml2_conf.ini ml2 extension_drivers port_security
    crudini --set /etc/neutron/plugins/ml2/ml2_conf.ini ml2_type_flat flat_networks provider
    crudini --set /etc/neutron/plugins/ml2/ml2_conf.ini securitygroup enable_security_group true

    # Configurazione openvswitch_agent.ini
    crudini --set /etc/neutron/plugins/ml2/openvswitch_agent.ini ovs bridge_mappings provider:br-provider
    crudini --set /etc/neutron/plugins/ml2/openvswitch_agent.ini securitygroup firewall_driver openvswitch
    crudini --set /etc/neutron/plugins/ml2/openvswitch_agent.ini securitygroup enable_security_group true

    # Configurazione dhcp_agent.ini
    crudini --set /etc/neutron/dhcp_agent.ini DEFAULT interface_driver openvswitch
    crudini --set /etc/neutron/dhcp_agent.ini DEFAULT dhcp_driver neutron.agent.linux.dhcp.Dnsmasq
    crudini --set /etc/neutron/dhcp_agent.ini DEFAULT enable_isolated_metadata true

    # Configurazione metadata_agent.ini
    crudini --set /etc/neutron/metadata_agent.ini DEFAULT nova_metadata_host $controller_ip
    crudini --set /etc/neutron/metadata_agent.ini DEFAULT metadata_proxy_shared_secret $metadata_secret

    # Configurazione Nova
    crudini --set /etc/nova/nova.conf neutron url http://$controller_ip:9696
    crudini --set /etc/nova/nova.conf neutron auth_url http://$controller_ip:5000
    crudini --set /etc/nova/nova.conf neutron auth_type password
    crudini --set /etc/nova/nova.conf neutron project_domain_name Default
    crudini --set /etc/nova/nova.conf neutron user_domain_name Default
    crudini --set /etc/nova/nova.conf neutron region_name RegionOne
    crudini --set /etc/nova/nova.conf neutron project_name service
    crudini --set /etc/nova/nova.conf neutron username neutron
    crudini --set /etc/nova/nova.conf neutron password $neutron_service_password
    crudini --set /etc/nova/nova.conf neutron service_metadata_proxy true
    crudini --set /etc/nova/nova.conf neutron metadata_proxy_shared_secret $metadata_secret

    # Sincronizzazione database
    su -s /bin/sh -c "neutron-db-manage upgrade heads" neutron || { echo "Errore durante la sincronizzazione del database Neutron"; exit 1; }

    # Rileva rete attuale per configurazione dinamica
    local current_ip=$(ip -4 addr show $provider_interface_name | grep -oP '(?<=inet\s)\d+(\.\d+){3}')
    local current_cidr=$(ip -4 addr show $provider_interface_name | grep -oP '(?<=inet\s)\d+(\.\d+){3}/\d+')
    local current_gateway=$(ip route | grep default | grep $provider_interface_name | awk '{print $3}')

    if [[ -z "$current_ip" || -z "$current_gateway" ]]; then
        echo "Errore: impossibile rilevare la rete attuale sull'interfaccia $provider_interface_name"
        exit 1
    fi

    echo "Rete rilevata: IP=$current_ip, CIDR=$current_cidr, Gateway=$current_gateway"

    # Configurazione del bridge con Netplan
    netplan_config_file="/etc/netplan/50-br-provider.yaml"
    cat <<EOF > $netplan_config_file
network:
  version: 2
  ethernets:
    $provider_interface_name:
      dhcp4: false
  bridges:
    br-provider:
      interfaces: [$provider_interface_name]
      dhcp4: false
      addresses:
        - $current_cidr
      routes:
        - to: 0.0.0.0/0
          via: $current_gateway
      nameservers:
        addresses:
          - 8.8.8.8
          - 8.8.4.4
EOF

    # Applica la configurazione di rete
    netplan apply || { echo "Errore durante l'applicazione della configurazione Netplan"; exit 1; }

    # Riavvio dei servizi Neutron
    systemctl restart neutron-server neutron-openvswitch-agent neutron-dhcp-agent neutron-metadata-agent

    # Abilitazione IP forwarding
    sysctl -w net.ipv4.ip_forward=1

    echo "Installazione e configurazione di Neutron completata con successo."

}


function install_configure_horizon() {
    echo "Installazione e configurazione di Horizon..."

    # Installazione del pacchetto Horizon
    apt -y install openstack-dashboard || { echo "Errore durante l'installazione di Horizon"; exit 1; }

    # Configurazione del file /etc/openstack-dashboard/local_settings.py
    CONFIG_FILE="/etc/openstack-dashboard/local_settings.py"

    # Configurazioni principali
    sed -i "s/OPENSTACK_HOST = \"127.0.0.1\"/OPENSTACK_HOST = \"$controller_ip\"/" $CONFIG_FILE
    sed -i "s/ALLOWED_HOSTS = \['horizon.example.com', \]/ALLOWED_HOSTS = ['*']/" $CONFIG_FILE
    sed -i "s/#SESSION_ENGINE = 'django.contrib.sessions.backends.cache'/SESSION_ENGINE = 'django.contrib.sessions.backends.cache'/" $CONFIG_FILE
    sed -i "s/OPENSTACK_KEYSTONE_DEFAULT_ROLE = \"_member_\"/OPENSTACK_KEYSTONE_DEFAULT_ROLE = \"user\"/" $CONFIG_FILE

    # Configurazione del caching con Memcached
    sed -i "s/'BACKEND': 'django.core.cache.backends.locmem.LocMemCache',/'BACKEND': 'django.core.cache.backends.memcached.MemcachedCache',/" $CONFIG_FILE
    sed -i "/'BACKEND': 'django.core.cache.backends.memcached.MemcachedCache',/a \        'LOCATION': '$controller_ip:11211'," $CONFIG_FILE

    # Abilitazione supporto API v3 di Keystone
    sed -i "s|OPENSTACK_KEYSTONE_URL = \"http://%s:5000/v2.0\" % OPENSTACK_HOST|OPENSTACK_KEYSTONE_URL = \"http://%s:5000/identity/v3\" % OPENSTACK_HOST|" $CONFIG_FILE
    sed -i "/OPENSTACK_API_VERSIONS = {/a \    \"identity\": 3,\n    \"image\": 2,\n    \"volume\": 3," $CONFIG_FILE

    # Abilitazione del supporto multidominio
    sed -i "s/#OPENSTACK_KEYSTONE_MULTIDOMAIN_SUPPORT = False/OPENSTACK_KEYSTONE_MULTIDOMAIN_SUPPORT = True/" $CONFIG_FILE

    # Configurazione del dominio predefinito
    sed -i "s/#OPENSTACK_KEYSTONE_DEFAULT_DOMAIN = \"Default\"/OPENSTACK_KEYSTONE_DEFAULT_DOMAIN = \"Default\"/" $CONFIG_FILE

    # Opzione per networking senza router (opzionale, se necessario)
    sed -i "/OPENSTACK_NEUTRON_NETWORK = {/a \    'enable_router': False,\n    'enable_quotas': False,\n    'enable_ipv6': False,\n    'enable_distributed_router': False,\n    'enable_ha_router': False,\n    'enable_fip_topology_check': False," $CONFIG_FILE

    # Configurazione del fuso orario
    sed -i "s|TIME_ZONE = \"UTC\"|TIME_ZONE = \"Europe/Rome\"|" $CONFIG_FILE

    # Aggiunta di WSGIApplicationGroup %{GLOBAL} al file di configurazione di Apache (se mancante)
    APACHE_CONF="/etc/apache2/conf-available/openstack-dashboard.conf"
    if ! grep -q "WSGIApplicationGroup %{GLOBAL}" $APACHE_CONF; then
        echo "WSGIApplicationGroup %{GLOBAL}" >> $APACHE_CONF
    fi

    # Riavvio di Apache
    systemctl reload apache2 || { echo "Errore durante il riavvio di Apache"; exit 1; }

    echo "Installazione e configurazione di Horizon completata con successo."
}

function install_configure_cinder() {
    echo "Installazione e configurazione di Cinder..."

    # Installazione dei pacchetti necessari
    apt -y install cinder-api cinder-scheduler || { echo "Errore durante l'installazione di Cinder"; exit 1; }

    # Creazione dell'utente Cinder
    openstack user show cinder &>/dev/null || openstack user create --domain default --password $cinder_service_password cinder
    openstack role add --project service --user cinder admin || echo "Ruolo admin già assegnato all'utente cinder."

    # Creazione del servizio volume
    openstack service show volumev3 &>/dev/null || openstack service create --name cinderv3 --description "OpenStack Block Storage" volumev3

    # Creazione degli endpoint
    openstack endpoint list | grep -q "http://$controller_ip:8776/v3/%(project_id)s" || {
        openstack endpoint create --region RegionOne volumev3 public http://$controller_ip:8776/v3/%\(project_id\)s
        openstack endpoint create --region RegionOne volumev3 internal http://$controller_ip:8776/v3/%\(project_id\)s
        openstack endpoint create --region RegionOne volumev3 admin http://$controller_ip:8776/v3/%\(project_id\)s
    }

    # Configurazione del file /etc/cinder/cinder.conf
    crudini --set /etc/cinder/cinder.conf database connection mysql+pymysql://cinder:$cinder_db_password@$controller_ip/cinder

    crudini --set /etc/cinder/cinder.conf DEFAULT transport_url rabbit://openstack:$rabbitmq_password@$controller_ip
    crudini --set /etc/cinder/cinder.conf DEFAULT auth_strategy keystone
    crudini --set /etc/cinder/cinder.conf DEFAULT my_ip $controller_ip

    crudini --set /etc/cinder/cinder.conf keystone_authtoken www_authenticate_uri http://$controller_ip:5000
    crudini --set /etc/cinder/cinder.conf keystone_authtoken auth_url http://$controller_ip:5000
    crudini --set /etc/cinder/cinder.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/cinder/cinder.conf keystone_authtoken auth_type password
    crudini --set /etc/cinder/cinder.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/cinder/cinder.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/cinder/cinder.conf keystone_authtoken project_name service
    crudini --set /etc/cinder/cinder.conf keystone_authtoken username cinder
    crudini --set /etc/cinder/cinder.conf keystone_authtoken password $cinder_service_password

    crudini --set /etc/cinder/cinder.conf oslo_concurrency lock_path /var/lib/cinder/tmp

    # Sincronizzazione del database
    su -s /bin/sh -c "cinder-manage db sync" cinder || { echo "Errore durante la sincronizzazione del database Cinder"; exit 1; }

    # Configurazione di Nova per Cinder
    crudini --set /etc/nova/nova.conf cinder os_region_name RegionOne

    # Riavvio dei servizi
    systemctl restart cinder-scheduler || { echo "Errore durante il riavvio di cinder-scheduler"; exit 1; }
    systemctl restart apache2 || { echo "Errore durante il riavvio di Apache"; exit 1; }
    systemctl restart nova-api || { echo "Errore durante il riavvio di nova-api"; exit 1; }

    echo "Installazione e configurazione di Cinder completata con successo."

    systemctl stop nova-api nova-scheduler nova-conductor nova-novncproxy cinder-scheduler

}

function install_configure_zun() {
    echo "Installazione e configurazione di Zun..."

    # Verifica delle variabili
    if [[ -z "$zun_service_password" || -z "$rabbitmq_password" || -z "$zun_db_password" || -z "$controller_ip" ]]; then
        echo "Errore: una o più variabili richieste non sono definite. Verifica zun_service_password, rabbitmq_password, zun_db_password e controller_ip."
        exit 1
    fi

    # Installazione dei pacchetti necessari
    apt -y install zun-api zun-wsproxy || { echo "Errore durante l'installazione dei pacchetti Zun"; exit 1; }

    # Creazione dell'utente e configurazione del database
    openstack user show zun &>/dev/null || openstack user create --domain default --password "$zun_service_password" zun
    openstack role add --project service --user zun admin || echo "Ruolo admin già assegnato all'utente Zun."

    openstack service show container &>/dev/null || openstack service create --name zun --description "Container Service" container

    openstack endpoint list | grep -q "http://$controller_ip:9517/v1" || {
        openstack endpoint create --region RegionOne container public http://$controller_ip:9517/v1
        openstack endpoint create --region RegionOne container internal http://$controller_ip:9517/v1
        openstack endpoint create --region RegionOne container admin http://$controller_ip:9517/v1
    }

    # Configurazione del file /etc/zun/zun.conf
    mkdir -p /etc/zun
    chown zun:zun /etc/zun
    cat <<EOF > /etc/zun/zun.conf
[DEFAULT]
transport_url = rabbit://openstack:$rabbitmq_password@$controller_ip
state_path = /var/lib/zun
etcd_host = $controller_ip

[database]
connection = mysql+pymysql://zun:$zun_db_password@$controller_ip/zun

[keystone_authtoken]
www_authenticate_uri = http://$controller_ip:5000
auth_url = http://$controller_ip:5000
memcached_servers = $controller_ip:11211
auth_type = password
project_domain_name = Default
user_domain_name = Default
project_name = service
username = zun
password = $zun_service_password

[oslo_concurrency]
lock_path = /var/lib/zun/tmp

[websocket_proxy]
wsproxy_host = $controller_ip
wsproxy_port = 6784
base_url = ws://$controller_ip:6784/
EOF

    # Configurazione dei permessi sul file di configurazione
    chown zun:zun /etc/zun/zun.conf

    # Sincronizzazione del database
    id zun &>/dev/null || useradd --system --home-dir /var/lib/zun --create-home --shell /bin/false zun
    mkdir -p /var/lib/zun/tmp
    chown -R zun:zun /var/lib/zun

    su -s /bin/sh -c "zun-db-manage upgrade" zun || { echo "Errore durante la sincronizzazione del database Zun"; exit 1; }

    # Creazione dei servizi di sistema
    cat <<EOF > /etc/systemd/system/zun-api.service
[Unit]
Description=OpenStack Container Service API
After=network.target

[Service]
ExecStart=/usr/bin/zun-api
User=zun
Group=zun
Restart=always

[Install]
WantedBy=multi-user.target
EOF

    cat <<EOF > /etc/systemd/system/zun-wsproxy.service
[Unit]
Description=OpenStack Container Service Websocket Proxy
After=network.target

[Service]
ExecStart=/usr/bin/zun-wsproxy
User=zun
Group=zun
Restart=always

[Install]
WantedBy=multi-user.target
EOF

    # Attivazione e avvio dei servizi
    systemctl daemon-reload
    systemctl enable zun-api zun-wsproxy
    systemctl restart zun-api zun-wsproxy || { echo "Errore durante il riavvio dei servizi Zun"; exit 1; }

    echo "Installazione e configurazione di Zun completata con successo."

    # Arresto di altri servizi per verifiche (opzionale)
    systemctl stop nova-api nova-scheduler nova-conductor nova-novncproxy cinder-scheduler zun-api zun-wsproxy 
}


# Funzione per installare e configurare Magnum
function install_configure_magnum() {
    echo "Installazione e configurazione di Magnum..."

    # Installazione dei pacchetti necessari
    apt -y install magnum-api magnum-conductor python3-magnumclient

    # Configurazione del file /etc/magnum/magnum.conf
    echo "Configurazione del file /etc/magnum/magnum.conf..."
    crudini --set /etc/magnum/magnum.conf api host $controller_ip

    crudini --set /etc/magnum/magnum.conf certificates cert_manager_type x509keypair

    crudini --set /etc/magnum/magnum.conf cinder_client region_name RegionOne

    crudini --set /etc/magnum/magnum.conf database connection mysql+pymysql://magnum:$magnum_db_password@$controller_ip/magnum

    crudini --set /etc/magnum/magnum.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/magnum/magnum.conf keystone_authtoken www_authenticate_uri http://$controller_ip:5000/v3
    crudini --set /etc/magnum/magnum.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/magnum/magnum.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/magnum/magnum.conf keystone_authtoken project_name service
    crudini --set /etc/magnum/magnum.conf keystone_authtoken username magnum
    crudini --set /etc/magnum/magnum.conf keystone_authtoken password $magnum_service_password
    crudini --set /etc/magnum/magnum.conf keystone_authtoken auth_url http://$controller_ip:5000
    crudini --set /etc/magnum/magnum.conf keystone_authtoken auth_type password

    crudini --set /etc/magnum/magnum.conf trust trustee_domain_name magnum
    crudini --set /etc/magnum/magnum.conf trust trustee_domain_admin_name magnum_domain_admin
    crudini --set /etc/magnum/magnum.conf trust trustee_domain_admin_password $magnum_domain_admin_password
    crudini --set /etc/magnum/magnum.conf trust trustee_keystone_interface public

    crudini --set /etc/magnum/magnum.conf oslo_messaging_notifications driver messaging

    crudini --set /etc/magnum/magnum.conf DEFAULT transport_url rabbit://openstack:$rabbitmq_password@$controller_ip

    # Sincronizzazione del database di Magnum
    echo "Sincronizzazione del database di Magnum..."
    su -s /bin/sh -c "magnum-db-manage upgrade" magnum
    if [[ $? -ne 0 ]]; then
        echo "Errore durante la sincronizzazione del database Magnum. Controlla i log per maggiori dettagli." >&2
        exit 1
    fi

    # Riavvio dei servizi di Magnum
    echo "Riavvio dei servizi di Magnum..."
    systemctl restart magnum-api
    systemctl restart magnum-conductor

    # Verifica dello stato dei servizi
    echo "Verifica dello stato dei servizi di Magnum..."
    if systemctl is-active --quiet magnum-api && systemctl is-active --quiet magnum-conductor; then
        echo "Magnum è stato installato e configurato con successo."
    else
        echo "Errore: uno o più servizi di Magnum non sono attivi. Controlla i log per maggiori dettagli." >&2
        exit 1
    fi
    
}


# Funzione per installare e configurare Iotronic
function install_configure_iotronic() {
    echo "Installazione e configurazione di Iotronic..."

    # Installazione delle dipendenze
    apt -y install python3-pip libsnappy-dev libssl-dev libffi-dev python3-dev git apache2 libapache2-mod-wsgi-py3

    # Configurazione di Crossbar con Docker
    echo "Configurazione di Crossbar in container Docker..."
    apt -y install docker.io
    mkdir -p /etc/crossbar
    if [ ! -f /etc/crossbar/config.json ]; then
        cat <<EOF >/etc/crossbar/config.json
{
   "version": 2,
   "controller": {
   },
   "workers": [
      {
         "type": "router",
         "realms": [
            {
               "name": "s4t",
               "roles": [
                  {
                     "name": "anonymous",
                     "permissions": [
                        {
                           "uri": "*",
                           "allow": {
                                "publish": true,
                                "subscribe": true,
                                "call": true,
                                "register": true
                            }
                        }
                     ]
                  }
               ]
            }
         ],
         "transports": [
            {
                "type": "websocket",
                "endpoint": {
                  "type": "tcp",
                  "port": 8181
                },
                "debug":true,
                "options":{
                  "enable_webstatus":true,
                  "fail_by_drop": true,
                  "open_handshake_timeout": 2500,
                  "close_handshake_timeout": 1000,
                  "auto_ping_interval": 10000,
                  "auto_ping_timeout": 5000,
                  "auto_ping_size": 4
                }
            }
         ]
      }
   ]
}
EOF
    fi

    docker run -d --name crossbar --restart unless-stopped -v /etc/crossbar:/node/.crossbar -p 8181:8181 crossbario/crossbar

    # Installazione di Iotronic
    useradd -m -d /var/lib/iotronic iotronic
    if [ ! -d /opt/iotronic ]; then
        git clone https://opendev.org/x/iotronic.git /opt/iotronic
    fi
    cd /opt/iotronic
    pip3 install -r requirements.txt
    python3 setup.py install

    mkdir -p /var/log/iotronic
    chown -R iotronic:iotronic /var/log/iotronic

    # Copia e configurazione di iotronic.conf
    if [ ! -f /etc/iotronic/iotronic.conf ]; then
        cp etc/iotronic/iotronic.conf.sample /etc/iotronic/iotronic.conf
    fi

    # Configurazione di iotronic.conf
    crudini --set /etc/iotronic/iotronic.conf DEFAULT register_agent True
    crudini --set /etc/iotronic/iotronic.conf database connection mysql+pymysql://iotronic:$iotronic_db_password@$controller_ip/iotronic

    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken auth_url http://$controller_ip:5000
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken memcached_servers $controller_ip:11211
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken auth_type password
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken project_domain_name Default
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken user_domain_name Default
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken project_name service
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken username iotronic
    crudini --set /etc/iotronic/iotronic.conf keystone_authtoken password $iotronic_service_password

    # Popolamento del database
    su -s /bin/sh -c "iotronic-dbsync" iotronic

    # Configurazione di Apache per Iotronic API
    touch /var/log/iotronic/iotronic-api_error.log
    touch /var/log/iotronic/iotronic-api_access.log
    chown -R iotronic:iotronic /var/log/iotronic/

    # Creazione del file di configurazione di Apache per Iotronic
    if [ ! -f /etc/apache2/sites-available/iotronic.conf ]; then
        cat <<EOF >/etc/apache2/sites-available/iotronic.conf
<VirtualHost *:8812>
    WSGIDaemonProcess iotronic-api processes=5 threads=1 user=iotronic display-name=%{GROUP}
    WSGIProcessGroup iotronic-api
    WSGIScriptAlias / /usr/local/bin/iotronic-api
    WSGIApplicationGroup %{GLOBAL}
    ErrorLog /var/log/iotronic/iotronic-api_error.log
    CustomLog /var/log/iotronic/iotronic-api_access.log combined
</VirtualHost>
EOF
    fi

    a2ensite iotronic.conf
    systemctl restart apache2

    # Avvio dei servizi Iotronic
    # Creazione del servizio systemd per iotronic-wamp-agent
    if [ ! -f /etc/systemd/system/iotronic-wamp-agent.service ]; then
        cat <<EOF >/etc/systemd/system/iotronic-wamp-agent.service
[Unit]
Description=Iotronic WAMP Agent
After=network.target

[Service]
Type=simple
User=root
Group=root
ExecStart=/usr/local/bin/iotronic-wamp-agent
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
    fi

    # Creazione del servizio systemd per iotronic-conductor
    if [ ! -f /etc/systemd/system/iotronic-conductor.service ]; then
        cat <<EOF >/etc/systemd/system/iotronic-conductor.service
[Unit]
Description=Iotronic Conductor
After=network.target

[Service]
Type=simple
User=root
Group=root
ExecStart=/usr/local/bin/iotronic-conductor
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
    fi

    systemctl daemon-reload
    systemctl enable iotronic-wamp-agent
    systemctl start iotronic-wamp-agent

    systemctl enable iotronic-conductor
    systemctl start iotronic-conductor
}


# Funzione principale per eseguire tutte le altre funzioni
function main() {
    remove_all
    setup_hostname
    install_base_packages
    configure_chrony
    install_configure_mariadb
    install_configure_rabbitmq
    install_configure_memcached
    install_configure_keystone
    install_configure_glance
    install_configure_placement
    install_configure_nova
    install_configure_neutron
    install_configure_horizon
    install_configure_cinder
    install_configure_zun
    #install_configure_magnum
    install_configure_iotronic
    systemctl start nova-api nova-scheduler nova-conductor nova-novncproxy cinder-scheduler zun-api zun-wsproxy 

    
}

# Esecuzione della funzione principale
main


