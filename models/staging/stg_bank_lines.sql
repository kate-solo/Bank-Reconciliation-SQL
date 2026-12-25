-- One row per bank line; the free text is split into an invoice reference and a payer name.
select
    line_id,
    account,
    value_date,
    amount,
    description,
    'INV-' || nullif(regexp_extract(description, 'INV[- ]?(\d+)', 1), '') as reference,
    nullif(trim(regexp_replace(
        description, '^(SEPA CT|TRANSFER|PAYMENT|PART PAYMENT|BATCH|COLLECTIVE PAYMENT|REVERSAL|BANK CHARGES|INTEREST)|INV[- ]?\d+', '', 'g'
    )), '') as payer,
    description like 'REVERSAL%' as is_reversal,
    description in ('BANK CHARGES', 'INTEREST') as is_bank_own_booking
from {{ source('raw', 'bank_lines') }}
