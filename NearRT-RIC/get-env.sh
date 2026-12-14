#!/bin/sh

# Assign before exporting so a failed lookup reaches the installer.
E2TERM_SCTP=$(kubectl -n ricplt get svc service-ricplt-e2term-sctp-alpha -o jsonpath='{.spec.clusterIP}')
E2MGR_HTTP=$(kubectl -n ricplt get svc service-ricplt-e2mgr-http -o jsonpath='{.spec.clusterIP}')
KONG_PROXY=$(kubectl -n ricplt get svc -l app.kubernetes.io/name=kong -o jsonpath='{.items[0].spec.clusterIP}')
APPMGR_HTTP=$(kubectl -n ricplt get svc service-ricplt-appmgr-http -o jsonpath='{.spec.clusterIP}')
DBAAS_IP=$(kubectl -n ricplt get pods/statefulset-ricplt-dbaas-server-0 -o jsonpath='{.status.podIP}')
export E2TERM_SCTP E2MGR_HTTP KONG_PROXY APPMGR_HTTP DBAAS_IP

# NexRAN and its own InfluxDB are optional on a RIC-only installation.
NEXRAN_XAPP=$(kubectl -n ricxapp get svc service-ricxapp-nexran-nbi --ignore-not-found -o jsonpath='{.spec.clusterIP}')
if [ -z "$NEXRAN_XAPP" ]; then
  NEXRAN_XAPP=$(kubectl -n ricxapp get svc service-ricxapp-nexran-rmr --ignore-not-found -o jsonpath='{.spec.clusterIP}')
fi
INFLUXDB_IP=$(kubectl -n ricxapp-nexran get svc influxdb --ignore-not-found -o jsonpath='{.spec.clusterIP}')
INFLUXDB_USER=""
INFLUXDB_PASS=""
INFLUXDB_URL=""
if [ -n "$INFLUXDB_IP" ]; then
  INFLUXDB_USER=$(kubectl -n ricxapp-nexran get secret custom-influxdb-secret --ignore-not-found -o jsonpath='{.data.influxdb-user}' | base64 --decode)
  INFLUXDB_PASS=$(kubectl -n ricxapp-nexran get secret custom-influxdb-secret --ignore-not-found -o jsonpath='{.data.influxdb-password}' | base64 --decode)
  IARGS=""
  if [ -n "$INFLUXDB_USER" ]; then
    IARGS="${INFLUXDB_USER}${INFLUXDB_PASS:+:$INFLUXDB_PASS}@"
  fi
  INFLUXDB_URL="http://${IARGS}${INFLUXDB_IP}:8086/"
fi
export NEXRAN_XAPP INFLUXDB_IP INFLUXDB_URL

printf 'E2TERM_SCTP=%s\nE2MGR_HTTP=%s\nKONG_PROXY=%s\nAPPMGR_HTTP=%s\n' \
  "$E2TERM_SCTP" "$E2MGR_HTTP" "$KONG_PROXY" "$APPMGR_HTTP"
if [ -n "$INFLUXDB_IP" ]; then
  # Keep credentials in the exported URL and out of the installation log.
  printf 'INFLUXDB_IP=%s\nINFLUXDB_URL=http://%s:8086/\n' "$INFLUXDB_IP" "$INFLUXDB_IP"
fi
printf 'DBAAS_IP=%s\n' "$DBAAS_IP"
