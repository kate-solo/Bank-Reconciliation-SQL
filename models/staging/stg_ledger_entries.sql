-- One row per open item in the ledger: what we expected to receive (+) or pay (-).
select * from {{ source('raw', 'ledger_entries') }}
