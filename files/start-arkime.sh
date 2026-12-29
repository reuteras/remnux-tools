#!/bin/bash

set -e

sudo systemctl start elasticsearch.service
echo "Waiting for Elasticsearch."
for _ in $(seq 60); do
    if curl -fsS http://localhost:9200/_cluster/health > /dev/null 2>&1; then
        break
    fi
    sleep 5
done
if ! curl -fsS http://localhost:9200/_cluster/health > /dev/null 2>&1; then
    echo "Elasticsearch didn't start within 5 minutes." >&2
    exit 1
fi

INTERFACE=$(ip route show default | awk '{print $5; exit}')
sudo sed -i -e "s/interface: eth0/interface: ${INTERFACE}/" /etc/suricata/suricata.yaml
sudo suricata-update update-sources > /dev/null 2>&1
sudo suricata-update > /dev/null 2>&1
sudo systemctl restart suricata.service
echo "Run 'sudo systemctl start arkimecapture.service' to start capture service."
# cont3xt exits if it was started before Elasticsearch.
sudo systemctl start arkimeviewer.service arkimecont3xt.service
