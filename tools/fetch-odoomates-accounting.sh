#!/bin/bash
# Fetch Odoo Mates "Odoo 19 Accounting Community" (LGPL-3): om_account_accountant and the modules it needs,
# at the commit ICTERP is tested with. Adds full accounting (financial reports, bank reconciliation, assets,
# budgets, fiscal years, follow-ups) to Odoo Community.
#   bash tools/fetch-odoomates-accounting.sh <dest-dir>
set -e
PIN=20bbc771cc4f0568b1ccd74b2c92d84a26498e55   # odoomates/odooapps 19.0, 2026-12-23
MODULES="accounting_pdf_reports om_account_accountant om_account_asset om_account_bank_statement_import
om_account_budget om_account_cash_forecast om_account_check_printing om_account_daily_reports om_account_followup
om_account_reconcile om_currency_rate_update om_currency_revaluation om_fiscal_year om_print_journal_entry
om_recurring_payments om_spreadsheet_account om_spreadsheet_account_asset om_spreadsheet_account_budget
om_spreadsheet_account_followup"
DEST="${1:?usage: fetch-odoomates-accounting.sh <dest-dir>}"
TMP=$(mktemp -d)
git clone -q --filter=blob:none --no-checkout -b 19.0 https://github.com/odoomates/odooapps.git "$TMP"
git -C "$TMP" sparse-checkout set --no-cone $(for m in $MODULES; do printf '/%s/ ' "$m"; done) /LICENSE
git -C "$TMP" checkout -q $PIN
rm -rf "$DEST" && mkdir -p "$DEST"
for m in $MODULES; do mv "$TMP/$m" "$DEST/"; done
[ -f "$TMP/LICENSE" ] && mv "$TMP/LICENSE" "$DEST/"
rm -rf "$TMP"
echo "Odoo Mates accounting $PIN ($(echo $MODULES | wc -w) modules) -> $DEST"
