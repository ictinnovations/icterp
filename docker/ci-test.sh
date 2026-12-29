#!/bin/bash
# Checks an ICTERP image before it is published (used by .github/workflows/docker.yml):
#  1. installs every ICTERP module and full accounting on a new database, with no ERROR or CRITICAL in the log
#  2. starts the server: sign-in page shows ICTERP, admin signs in, all modules report installed
#  3. deletes the container and starts a new one on the same volume: master password and data are kept
#   bash docker/ci-test.sh <image> [port]
set -euo pipefail
IMG=${1:?usage: ci-test.sh <image> [port]}
PORT=${2:-18069}
P=icterp-ci
URL=http://127.0.0.1:$PORT
MODULES=icterp_branding,icterp_home,icterp_website,icterp_education,icterp_edu_portal,icterp_edu_academics,icterp_edu_fee_challan,icterp_edu_datesheet,icterp_edu_admission,icterp_edu_obe,icterp_payroll,om_account_accountant
DB_ENV=(-e HOST=$P-db -e USER=odoo -e PASSWORD=ci-secret)
JAR=$(mktemp)

cleanup() {
    docker rm -f $P-app $P-db >/dev/null 2>&1 || true
    docker volume rm $P-data >/dev/null 2>&1 || true
    docker network rm $P >/dev/null 2>&1 || true
    rm -f "$JAR"
}
trap 'rc=$?; [ $rc -ne 0 ] && docker logs $P-app 2>&1 | tail -60; cleanup; exit $rc' EXIT
cleanup

docker network create $P >/dev/null
docker run -d --name $P-db --network $P -e POSTGRES_USER=odoo -e POSTGRES_PASSWORD=ci-secret \
    -e POSTGRES_DB=postgres postgres:16 >/dev/null
for i in $(seq 1 30); do docker exec $P-db pg_isready -U odoo -q 2>/dev/null && break; sleep 2; done

echo "== installing $MODULES"
if ! docker run --rm --network $P "${DB_ENV[@]}" -v $P-data:/var/lib/odoo "$IMG" \
    odoo -d ci -i $MODULES --stop-after-init >/tmp/icterp-init.log 2>&1; then
    tail -80 /tmp/icterp-init.log; echo "install exited with an error"; exit 1
fi
grep -E ' (WARNING|ERROR|CRITICAL) ' /tmp/icterp-init.log | cut -c1-300 | head -40 || true
if grep -E ' (ERROR|CRITICAL) |invalid module names' /tmp/icterp-init.log; then echo "install logged errors"; exit 1; fi

start_app() {
    docker run -d --name $P-app --network $P -p 127.0.0.1:$PORT:8069 "${DB_ENV[@]}" -v $P-data:/var/lib/odoo "$IMG" >/dev/null
    for i in $(seq 1 40); do
        curl -fsS "$URL/web/login?db=ci" -o /tmp/icterp-login.html 2>/dev/null && { echo "serving after $((i * 3))s"; return 0; }
        [ -n "$(docker ps -q -f name=^$P-app$ -f status=running)" ] || { echo "container stopped"; return 1; }
        sleep 3
    done
    echo "sign-in page never appeared"; return 1
}

rpc() { curl -fsS -b "$JAR" -c "$JAR" -H 'Content-Type: application/json' "$URL$1" -d "$2"; }

echo "== first start"
start_app
grep -q 'ICTERP' /tmp/icterp-login.html || { echo "sign-in page does not show ICTERP"; exit 1; }
uid=$(rpc /web/session/authenticate '{"jsonrpc":"2.0","params":{"db":"ci","login":"admin","password":"admin"}}' | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["uid"])')
echo "admin signed in, uid $uid"
want=$(echo $MODULES | tr ',' '\n' | wc -l)
names=$(echo $MODULES | sed 's/[^,]*/"&"/g')
got=$(rpc /web/dataset/call_kw '{"jsonrpc":"2.0","params":{"model":"ir.module.module","method":"search_count","args":[[["name","in",['"$names"']],["state","=","installed"]]],"kwargs":{}}}' \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"])')
[ "$got" -eq "$want" ] || { echo "only $got of $want modules installed"; exit 1; }
echo "$got of $want modules installed"

echo "== new container on the same volume"
before=$(docker exec $P-app md5sum /var/lib/odoo/.icterp-master-password)
docker rm -f $P-app >/dev/null
start_app
after=$(docker exec $P-app md5sum /var/lib/odoo/.icterp-master-password)
[ "$before" = "$after" ] || { echo "master password changed"; exit 1; }
rm -f "$JAR"; JAR=$(mktemp)
rpc /web/session/authenticate '{"jsonrpc":"2.0","params":{"db":"ci","login":"admin","password":"admin"}}' | grep -q '"uid"' \
    || { echo "sign-in failed after recreate"; exit 1; }
echo "master password and data kept"
echo "ALL CHECKS PASSED"
