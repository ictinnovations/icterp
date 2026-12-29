#!/bin/bash
# ICTERP start-up: write the Odoo config with the master password (the one the database manager asks for),
# then hand over to the Odoo image's own entrypoint, which waits for PostgreSQL and starts Odoo.
#  - MASTER_PASSWORD set: that password is used and saved.
#  - not set: a random one is made on the first start, saved on the data volume and printed in the log.
set -e
DATA=/var/lib/odoo
PWFILE=$DATA/.icterp-master-password
CONF=$DATA/icterp.conf

if [ -n "$MASTER_PASSWORD" ]; then
    printf '%s' "$MASTER_PASSWORD" > "$PWFILE"
elif [ ! -s "$PWFILE" ]; then
    head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20 > "$PWFILE"
    echo "ICTERP master password (database manager): $(cat "$PWFILE")"
    echo "It is saved in $PWFILE on the data volume."
fi
chmod 600 "$PWFILE"

# Rebuilt on every start, so a newer image brings its own module paths.
{ cat /etc/odoo/icterp.conf; printf 'admin_passwd = %s\n' "$(cat "$PWFILE")"; } > "$CONF"
chmod 600 "$CONF"
export ODOO_RC=$CONF

exec /entrypoint.sh "$@"
