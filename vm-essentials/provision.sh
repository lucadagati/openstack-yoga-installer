#!/bin/bash
# Ricrea l'ambiente della VM 'OpenStack_Yoga' (Ubuntu 20.04.5 LTS). Eseguito da Vagrant come root.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
E=/vagrant
mkdir -p /opt/essenziali && tar xzf $E/essenziali.tar.gz -C /opt/essenziali
apt-get update && apt-get install -y ca-certificates curl gnupg apt-transport-https locales || true
locale-gen en_US.UTF-8 it_IT.UTF-8 >/dev/null 2>&1 || true
# repository apt e chiavi della VM originale (servono per i pacchetti di terze parti)
mkdir -p /opt/essenziali/etc && tar xzf /opt/essenziali/etc.tar.gz -C /opt/essenziali/etc 2>/dev/null || true
for d in sources.list.d trusted.gpg.d keyrings; do [ -d /opt/essenziali/etc/apt/$d ] && mkdir -p /etc/apt/$d && cp -an /opt/essenziali/etc/apt/$d/. /etc/apt/$d/; done
[ -f /opt/essenziali/etc/apt/trusted.gpg ] && cp -n /opt/essenziali/etc/apt/trusted.gpg /etc/apt/ || true
apt-get update || echo 'ATTENZIONE: qualche repository originale non risponde o manca la chiave'
MANCANTI=''
for p in chrony ubuntu-cloud-keyring python3-openstackclient mariadb-server python3-pymysql rabbitmq-server memcached python3-memcache keystone placement-api nova-api nova-conductor nova-novncproxy nova-scheduler nova-compute neutron-server neutron-plugin-ml2 neutron-linuxbridge-agent neutron-l3-agent neutron-dhcp-agent neutron-metadata-agent openstack-dashboard; do apt-get install -y $p || MANCANTI="$MANCANTI $p"; done   # pacchetti installati a mano nella VM originale
[ -n "$MANCANTI" ] && echo "PACCHETTI NON INSTALLATI:$MANCANTI" | tee /root/pacchetti_mancanti.txt || true
# configurazioni originali dei servizi (copia di sicurezza di quelle nuove in <dir>.nuova)
# proprietari: l'archivio ha solo uid/gid numerici della VM originale; si traducono per nome
fixown() { find "$1" -print0 | while IFS= read -r -d '' f; do u=$(stat -c %u "$f"); g=$(stat -c %g "$f"); un=$(awk -F: -v u=$u '$3==u{print $1}' /opt/essenziali/etc2/passwd); gn=$(awk -F: -v g=$g '$3==g{print $1}' /opt/essenziali/etc2/group); [ -n "$un" ] && chown -h "$un" "$f" 2>/dev/null; [ -n "$gn" ] && chgrp -h "$gn" "$f" 2>/dev/null; done; true; }
rm -rf /opt/essenziali/etc2 && mkdir -p /opt/essenziali/etc2 && tar xzf /opt/essenziali/etc.tar.gz -C /opt/essenziali/etc2   # riestratta ora che gli utenti dei servizi esistono (proprietari giusti)
for d in chrony keystone mariadb mariadb-server memcached neutron neutron-dhcp-agent neutron-l3-agent neutron-linuxbridge-agent neutron-metadata-agent neutron-plugin-ml2 neutron-server nova nova-api nova-compute nova-conductor nova-novncproxy nova-scheduler openstack openstack-dashboard placement placement-api python3-memcache python3-openstackclient python3-pymysql rabbitmq rabbitmq-server ubuntu-cloud-keyring; do if [ -d /opt/essenziali/etc2/$d ]; then [ -d /etc/$d ] && cp -a /etc/$d /etc/$d.nuova; mkdir -p /etc/$d && cp -a /opt/essenziali/etc2/$d/. /etc/$d/; fixown /etc/$d; fi; done
# dati MariaDB/MySQL originali (stessa versione del pacchetto installato)
if [ -d /var/lib/mysql ]; then systemctl stop mariadb mysql 2>/dev/null || service mysql stop 2>/dev/null || true; mv /var/lib/mysql /var/lib/mysql.nuova; mkdir -p /var/lib/mysql && tar xzf /opt/essenziali/var_lib_mysql.tar.gz -C /var/lib/mysql && chown -R mysql:mysql /var/lib/mysql; systemctl start mariadb mysql 2>/dev/null || service mysql start 2>/dev/null || true; fi
# home degli utenti originali (senza cache e ambienti virtuali)
mkdir -p /opt/essenziali/home && tar xzf /opt/essenziali/home.tar.gz -C /opt/essenziali/home 2>/dev/null || true
for u in $(ls /opt/essenziali/home 2>/dev/null); do id $u >/dev/null 2>&1 || useradd -m -s /bin/bash $u; cp -a /opt/essenziali/home/$u/. /home/$u/; chown -R $u:$u /home/$u; done
