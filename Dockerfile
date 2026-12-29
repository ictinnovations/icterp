# ICTERP Community image: Odoo 19 Community with the ICTERP modules, OpenEduCat (education), OCA Payroll and
# Odoo Mates Accounting built in. PostgreSQL runs in its own container (see README, "Run the Docker image").
#   docker build -t icterp .

# The three outside module sets come from their own repositories at the commits pinned in tools/.
FROM debian:bookworm-slim AS vendor
RUN apt-get update && apt-get install -y --no-install-recommends bash ca-certificates git \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY tools/ tools/
COPY addons/icterp_education/static/img/ addons/icterp_education/static/img/
RUN bash tools/vendor-openeducat.sh /vendor/openeducat \
    && bash tools/fetch-oca-payroll.sh /vendor/payroll \
    && bash tools/fetch-odoomates-accounting.sh /vendor/accounting

FROM odoo:19.0
# Outside /mnt/extra-addons on purpose: that path is a volume in the Odoo image, and a volume left over from an
# older container would hide the modules of a newer image. /mnt/extra-addons stays on the path for your own modules.
COPY --from=vendor /vendor/ /opt/icterp/vendor/
COPY addons/ /opt/icterp/addons/
COPY docker/icterp.conf /etc/odoo/icterp.conf
COPY --chmod=755 docker/icterp-entrypoint.sh /usr/local/bin/icterp-entrypoint.sh

ENTRYPOINT ["/usr/local/bin/icterp-entrypoint.sh"]
CMD ["odoo"]
