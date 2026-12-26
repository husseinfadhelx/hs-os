#!/bin/sh
export PATH=/bin:/sbin:/usr/bin:/usr/sbin
while true; do
  MEMTOTAL=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
  MEMFREE=$(awk '/MemFree/ {print $2}' /proc/meminfo)
  MEMCACHED=$(awk '/^Cached/ {print $2}' /proc/meminfo)
  REAL_FREE=$((MEMFREE + MEMCACHED))
  USED_RAM=$((MEMTOTAL - REAL_FREE))
  
  DF_OUT=$(df -k / | tail -n 1)
  STOR_TOTAL=$(echo "$DF_OUT" | awk '{print $2}')
  STOR_USED=$(echo "$DF_OUT" | awk '{print $3}')
  
  UPTIME_SECONDS=$(awk '{print int($1)}' /proc/uptime)
  
  # Try wlan0, fallback to eth0, otherwise unknown
  IP_ADDR=$(ip -4 addr show wlan0 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1)
  if [ -z "$IP_ADDR" ]; then
    IP_ADDR=$(ip -4 addr show eth0 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1)
  fi
  if [ -z "$IP_ADDR" ]; then
    IP_ADDR="127.0.0.1"
  fi
  
  cat <<EOF > /var/www/localhost/htdocs/data.json
{
  "ramTotal": $MEMTOTAL,
  "ramUsed": $USED_RAM,
  "storTotal": $STOR_TOTAL,
  "storUsed": $STOR_USED,
  "uptime": $UPTIME_SECONDS,
  "ipAddress": "$IP_ADDR"
}
EOF
  sleep 3
done
